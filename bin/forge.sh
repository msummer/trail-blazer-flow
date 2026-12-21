#!/usr/bin/env bash
#
# forge.sh — the forge layer's dispatcher (ADR 0003, docs/reference/forge.md): the one command a
# harness script runs to read from the code forge, instead of calling a forge CLI itself.
#
# Usage:
#   forge.sh issue list --state open [--label <name>]... [--without-label <name>]...
#                       --json <fields> [--limit <n>] [--jq <filter>]
#   forge.sh issue view <number> --json <fields>
#   forge.sh issue authors
#   forge.sh issue label-events <number> <label>
#   forge.sh backend
#
# This script validates the verb and its arguments (anything else exits 2 with a reason on stderr
# and nothing on stdout), chooses the backend, and runs forge-<backend>.sh — found in THIS script's
# own directory, never on PATH — with the arguments unchanged, so the backend's stdout, stderr and
# exit status are the caller's. `backend` prints the chosen backend's name and runs nothing else.
#
# Exit codes: 0 success; 2 usage error; 3 no usable backend (a bad HARNESS_FORGE value, a malformed
# `## Forge` section, an unknown or absent origin host, or a backend file that is not installed);
# any other status is the backend's own.
#
# Backend choice, first rung that answers wins:
#   1. HARNESS_FORGE — exactly `github` or `gitlab`; empty counts as unset.
#   2. the `## Forge` section of the repository's CLAUDE.md — the first fenced block under a
#      `Forge` heading (any `#` depth), holding exactly one `host: github|gitlab` line. A section
#      that is present but malformed exits 3 and never falls through to rung 3.
#   3. the host of the `origin` remote, compared exactly and case-insensitively: github.com is
#      `github`, gitlab.com is `gitlab`.
#
# Nothing read from CLAUDE.md or the origin URL is executed: each only picks between two fixed
# names. This script writes no file. See docs/reference/forge.md.
set -euo pipefail
export LC_ALL=C

script_dir="$(cd "$(dirname "$0")" && pwd)"

usage_err() {
  echo "forge.sh: $1" >&2
  echo "forge.sh: usage: forge.sh issue list|view|authors|label-events ... | forge.sh backend (see docs/reference/forge.md)" >&2
  exit 2
}

# valid_name VALUE — a label name: [A-Za-z0-9][A-Za-z0-9._-]* (no space, colon, quote or leading dash,
# so it can neither widen a search query nor break out of a jq filter).
valid_name() {
  case "$1" in
    ""|[!A-Za-z0-9]*|*[!A-Za-z0-9._-]*) return 1 ;;
  esac
  return 0
}

valid_number() {
  case "$1" in
    ""|*[!0-9]*) return 1 ;;
  esac
  return 0
}

valid_fields() {
  case "$1" in
    ""|*[!A-Za-z0-9_,]*) return 1 ;;
  esac
  return 0
}

# validate_list ARGS... — the arguments after `issue list`.
validate_list() {
  local flag val seen_state=0 seen_json=0 seen_limit=0 seen_jq=0
  while [ "$#" -gt 0 ]; do
    flag="$1"
    case "$flag" in
      --state|--label|--without-label|--json|--limit|--jq) ;;
      *) usage_err "issue list: unknown argument '$flag'" ;;
    esac
    [ "$#" -ge 2 ] || usage_err "issue list: $flag needs a value"
    val="$2"
    case "$flag" in
      --state)
        [ "$seen_state" -eq 0 ] || usage_err "issue list: --state given more than once"
        seen_state=1
        [ "$val" = "open" ] || usage_err "issue list: --state must be open"
        ;;
      --label|--without-label)
        valid_name "$val" || usage_err "issue list: $flag value '$val' is not a label name ([A-Za-z0-9][A-Za-z0-9._-]*)"
        ;;
      --json)
        [ "$seen_json" -eq 0 ] || usage_err "issue list: --json given more than once"
        seen_json=1
        valid_fields "$val" || usage_err "issue list: --json value '$val' is not a comma-separated field list"
        ;;
      --limit)
        [ "$seen_limit" -eq 0 ] || usage_err "issue list: --limit given more than once"
        seen_limit=1
        valid_number "$val" || usage_err "issue list: --limit value '$val' is not a number"
        ;;
      --jq)
        [ "$seen_jq" -eq 0 ] || usage_err "issue list: --jq given more than once"
        seen_jq=1
        ;;
    esac
    shift 2
  done
  [ "$seen_state" -eq 1 ] || usage_err "issue list: --state open is required"
  [ "$seen_json" -eq 1 ] || usage_err "issue list: --json is required"
}

if [ "$#" -eq 0 ]; then
  usage_err "no arguments"
fi

group="$1"
verb=""
case "$group" in
  backend)
    [ "$#" -eq 1 ] || usage_err "backend takes no arguments"
    ;;
  issue)
    [ "$#" -ge 2 ] || usage_err "issue needs a verb"
    verb="$2"
    case "$verb" in
      list)
        shift 2
        validate_list "$@"
        set -- issue list "$@"
        ;;
      view)
        [ "$#" -eq 5 ] || usage_err "issue view <number> --json <fields>"
        valid_number "$3" || usage_err "issue view: '$3' is not an issue number"
        [ "$4" = "--json" ] || usage_err "issue view: expected --json after the number"
        valid_fields "$5" || usage_err "issue view: --json value '$5' is not a comma-separated field list"
        ;;
      authors)
        [ "$#" -eq 2 ] || usage_err "issue authors takes no arguments"
        ;;
      label-events)
        [ "$#" -eq 4 ] || usage_err "issue label-events <number> <label>"
        valid_number "$3" || usage_err "issue label-events: '$3' is not an issue number"
        valid_name "$4" || usage_err "issue label-events: '$4' is not a label name ([A-Za-z0-9][A-Za-z0-9._-]*)"
        ;;
      *) usage_err "unknown issue verb '$verb'" ;;
    esac
    ;;
  *) usage_err "unknown command '$group'" ;;
esac

# --- backend choice -------------------------------------------------------------------------

no_backend() {
  echo "forge.sh: no usable forge backend — $1" >&2
  echo "forge.sh: origin host seen: ${host_seen:-none}. Fix one of: set HARNESS_FORGE=github|gitlab; add a '## Forge' section with 'host: github|gitlab' to CLAUDE.md; or use an origin remote on github.com or gitlab.com. See docs/reference/forge.md." >&2
  exit 3
}

host_seen=""
backend=""

if [ -n "${HARNESS_FORGE:-}" ]; then
  case "$HARNESS_FORGE" in
    github|gitlab) backend="$HARNESS_FORGE" ;;
    *) no_backend "HARNESS_FORGE is '$HARNESS_FORGE', not github or gitlab" ;;
  esac
fi

if [ -z "$backend" ]; then
  top="$(git rev-parse --show-toplevel 2>/dev/null || true)"
  cm=""
  if [ -n "$top" ] && [ -f "$top/CLAUDE.md" ]; then
    cm="$top/CLAUDE.md"
  fi
  section=""
  if [ -n "$cm" ]; then
    # Fence-aware: a heading inside a fenced block neither starts the section nor ends it. The
    # first output line is a marker proving the heading was found.
    section="$(awk '
      {
        if (!inx) {
          if ($0 ~ /^```/) { tf = !tf; next }
          if (!tf && $0 ~ /^#+[[:space:]]+Forge[[:space:]]*$/) {
            print "SECTION"; inx = 1; match($0, /^#+/); d = RLENGTH
          }
          next
        }
        if ($0 ~ /^```/) { infence = !infence }
        if (!infence && $0 ~ /^#+[[:space:]]/) { match($0, /^#+/); if (RLENGTH <= d) exit }
        print
      }' "$cm")"
  fi
  if [ -n "$section" ]; then
    fence="$(awk '
      /^```/ { if (!f) { f = 1; print "FENCE"; next } else { exit } }
      f { print }' <<<"$section")"
    case "$fence" in
      FENCE*) : ;;
      *) no_backend "the '## Forge' section of CLAUDE.md has no fenced block (no-fence)" ;;
    esac
    hosts=0
    host_val=""
    while IFS= read -r line; do
      line="${line%$'\r'}"
      [ "$line" = "FENCE" ] && continue
      v="${line#"${line%%[![:space:]]*}"}"
      case "$v" in
        ""|"#"*) continue ;;
        host:*)
          v="${v#host:}"
          v="${v#"${v%%[![:space:]]*}"}"
          v="${v%"${v##*[![:space:]]}"}"
          hosts=$((hosts + 1))
          host_val="$v"
          ;;
        *) no_backend "the '## Forge' section of CLAUDE.md has an unknown key (unknown-key)" ;;
      esac
    done <<<"$fence"
    if [ "$hosts" -eq 0 ]; then
      no_backend "the '## Forge' section of CLAUDE.md has no host line (no-host)"
    fi
    if [ "$hosts" -gt 1 ]; then
      no_backend "the '## Forge' section of CLAUDE.md has more than one host line (multiple-hosts)"
    fi
    case "$host_val" in
      github|gitlab) backend="$host_val" ;;
      *) no_backend "the '## Forge' section of CLAUDE.md names host '$host_val', not github or gitlab (bad-host)" ;;
    esac
  fi
fi

if [ -z "$backend" ]; then
  url="$(git remote get-url origin 2>/dev/null || true)"
  case "$url" in
    *://*)
      rest="${url#*://}"
      rest="${rest%%/*}"
      rest="${rest##*@}"
      host_seen="${rest%%:*}"
      ;;
    *)
      rest="${url##*@}"
      case "$rest" in
        *:*) host_seen="${rest%%:*}" ;;
        *) host_seen="$rest" ;;
      esac
      ;;
  esac
  host_seen="$(printf '%s' "$host_seen" | tr 'A-Z' 'a-z')"
  case "$host_seen" in
    github.com) backend="github" ;;
    gitlab.com) backend="gitlab" ;;
    "") no_backend "no HARNESS_FORGE, no '## Forge' section, and no origin remote to read a host from" ;;
    *) no_backend "no HARNESS_FORGE, no '## Forge' section, and the origin host is not github.com or gitlab.com" ;;
  esac
fi

backend_file="$script_dir/forge-$backend.sh"
if [ ! -f "$backend_file" ] || [ ! -x "$backend_file" ]; then
  no_backend "backend '$backend' is not installed (no executable forge-$backend.sh beside forge.sh)"
fi

if [ "$group" = "backend" ]; then
  printf '%s\n' "$backend"
  exit 0
fi

exec "$backend_file" "$@"
