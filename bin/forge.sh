#!/usr/bin/env bash
#
# forge.sh — the forge layer's dispatcher (ADR 0003, docs/reference/forge.md): the one command a
# harness script runs to read from, and write to, the code forge, instead of calling a forge CLI
# itself.
#
# Usage:
#   forge.sh issue list --state open [--label <name>]... [--without-label <name>]...
#                       --json <fields> [--limit <n>] [--jq <filter>]
#   forge.sh issue list --direct --state open|closed [--label <name>]...
#                       --json <fields> [--limit <n>] [--jq <filter>]
#   forge.sh issue view <number> --json <fields> [--jq <filter>]
#   forge.sh issue create --title <text> --body <text> [--label <name>]...
#   forge.sh issue authors
#   forge.sh issue label-events <number> <label> [--added-and-closed]
#   forge.sh issue comment-updated <comment-id>
#   forge.sh issue comment <number> --body <text>
#   forge.sh issue label-add <number> <label>
#   forge.sh issue label-remove <number> <label>
#   forge.sh issue close <number>
#   forge.sh issue provenance <number>
#   forge.sh issue body-edited <number>
#   forge.sh auth check
#   forge.sh auth whoami
#   forge.sh repo info --json <fields> [--jq <filter>]
#   forge.sh repo protection <owner/name> <branch> [--rules]
#   forge.sh label list --json <fields> [--limit <n>] [--jq <filter>]
#   forge.sh label ensure <name> --color <hex6> --description <text>
#   forge.sh milestone list <owner/name>
#   forge.sh snapshot branch <owner/name> <branch>
#   forge.sh snapshot checks|tree|blob <owner/name> <sha>
#   forge.sh snapshot issues --state open|closed [--milestone <n> | --closed-since <YYYY-MM-DD>]
#                            --limit <n> --json <fields>
#   forge.sh snapshot changes --state open|all --limit <n> --json <fields>
#   forge.sh change list --state open|all --json <fields> [--limit <n>]
#   forge.sh change view <number> --json <fields>
#   forge.sh change view --branch <branch> --json <fields> [--jq <filter>]
#   forge.sh change checks <number> --json <fields>
#   forge.sh backend
#
# This script validates the verb and its arguments (anything else exits 2 with a reason on stderr
# and nothing on stdout), chooses the backend, and runs forge-<backend>.sh — found in THIS script's
# own directory, never on PATH — with the arguments unchanged, so the backend's stdout, stderr and
# exit status are the caller's. `backend` prints the chosen backend's name and runs nothing else.
#
# Exit codes: 0 success; 2 usage error; 3 no usable backend (a bad HARNESS_FORGE value, a malformed
# `## Forge` section, an unknown or absent origin host, or a backend file that is not installed);
# any other status is the backend's own (`auth check` adds 127: the forge CLI is not installed).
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

# This script's own directory, by parameter expansion rather than `dirname`, so a caller whose PATH
# holds no `dirname` (bin/harness-stop.sh's never-mutates fixture traps it) can still run it.
case "$0" in
  */*) forge_dir="${0%/*}" ;;
  *) forge_dir="." ;;
esac
[ -n "$forge_dir" ] || forge_dir="/"
script_dir="$(cd "$forge_dir" && pwd)"

usage_err() {
  echo "forge.sh: $1" >&2
  echo "forge.sh: usage: forge.sh issue list|view|create|authors|label-events|comment-updated|comment|label-add|label-remove|close|provenance|body-edited ... | auth check|whoami | repo info|protection ... | label list|ensure ... | milestone list ... | snapshot branch|checks|tree|blob|issues|changes ... | change list|view|checks ... | backend (see docs/reference/forge.md)" >&2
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

# valid_slug VALUE — an <owner>/<name> repository slug: exactly two parts of [A-Za-z0-9._-]
# joined by one slash, neither part empty, `.` or `..`, so it cannot widen or redirect the API path
# it is spliced into.
valid_slug() {
  case "$1" in
    */*/*|/*|*/|*[!A-Za-z0-9._/-]*) return 1 ;;
    */*) ;;
    *) return 1 ;;
  esac
  case "/$1/" in
    */./*|*/../*) return 1 ;;
  esac
  return 0
}

# valid_branch VALUE — refuses an empty value, a leading dash, any whitespace or control character,
# any of ~ ^ : ? * [ and backslash, `..` and `@{`; accepts every other value.
valid_branch() {
  case "$1" in
    ""|-*|*..*|*"@{"*) return 1 ;;
    *[[:space:][:cntrl:]]*) return 1 ;;
    *"~"*|*"^"*|*":"*|*"?"*|*"*"*|*"["*|*"\\"*) return 1 ;;
  esac
  return 0
}

# valid_path_branch VALUE — valid_branch, for a branch that is spliced into an API path: it also
# refuses `#` (starts a URL fragment), `%` (starts an encoded sequence) and `{` (can start a
# `gh api` placeholder). A `/` is accepted.
valid_path_branch() {
  valid_branch "$1" || return 1
  case "$1" in
    *"#"*|*"%"*|*"{"*) return 1 ;;
  esac
  return 0
}

# valid_sha VALUE — a commit, tree or blob id: one or more lowercase hexadecimal digits, so it can
# neither widen nor redirect the API path it is spliced into.
valid_sha() {
  case "$1" in
    ""|*[!0-9a-f]*) return 1 ;;
  esac
  return 0
}

# valid_date VALUE — exactly YYYY-MM-DD, digits and two dashes.
valid_date() {
  case "$1" in
    [0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]) return 0 ;;
  esac
  return 1
}

# valid_color VALUE — exactly six hexadecimal digits, no leading `#`.
valid_color() {
  case "$1" in
    [0-9A-Fa-f][0-9A-Fa-f][0-9A-Fa-f][0-9A-Fa-f][0-9A-Fa-f][0-9A-Fa-f]) return 0 ;;
  esac
  return 1
}

# validate_snapshot_issues ARGS... — the arguments after `snapshot issues`, in this fixed order:
# --state open|closed, then at most ONE of --milestone <n> or --closed-since <date> (the latter only
# with --state closed), then --limit <n> and --json <fields>, and nothing after.
validate_snapshot_issues() {
  local state="" shape="snapshot issues --state open|closed [--milestone <n> | --closed-since <YYYY-MM-DD>] --limit <n> --json <fields>"
  [ "$#" -ge 6 ] || usage_err "$shape"
  [ "$1" = "--state" ] || usage_err "snapshot issues: expected --state first"
  state="$2"
  case "$state" in
    open|closed) ;;
    *) usage_err "snapshot issues: --state must be open or closed" ;;
  esac
  shift 2
  case "$1" in
    --milestone)
      valid_number "$2" || usage_err "snapshot issues: --milestone value '$2' is not a number"
      shift 2
      ;;
    --closed-since)
      [ "$state" = "closed" ] || usage_err "snapshot issues: --closed-since needs --state closed"
      valid_date "$2" || usage_err "snapshot issues: --closed-since value '$2' is not a YYYY-MM-DD date"
      shift 2
      ;;
  esac
  # Nothing else may follow: a second filter (a repeated flag, or the other one) leaves more than
  # the --limit and --json pairs here.
  [ "$#" -eq 4 ] || usage_err "$shape"
  [ "$1" = "--limit" ] || usage_err "snapshot issues: expected --limit after the state filters"
  valid_number "$2" || usage_err "snapshot issues: --limit value '$2' is not a number"
  [ "$3" = "--json" ] || usage_err "snapshot issues: expected --json after --limit"
  valid_fields "$4" || usage_err "snapshot issues: --json value '$4' is not a comma-separated field list"
}

# validate_snapshot_changes ARGS... — the arguments after `snapshot changes`: --state open|all,
# --limit <n>, --json <fields>, in that order and nothing else.
validate_snapshot_changes() {
  [ "$#" -eq 6 ] || usage_err "snapshot changes --state open|all --limit <n> --json <fields>"
  [ "$1" = "--state" ] || usage_err "snapshot changes: expected --state first"
  case "$2" in
    open|all) ;;
    *) usage_err "snapshot changes: --state must be open or all" ;;
  esac
  [ "$3" = "--limit" ] || usage_err "snapshot changes: expected --limit after --state"
  valid_number "$4" || usage_err "snapshot changes: --limit value '$4' is not a number"
  [ "$5" = "--json" ] || usage_err "snapshot changes: expected --json after --limit"
  valid_fields "$6" || usage_err "snapshot changes: --json value '$6' is not a comma-separated field list"
}

# validate_create ARGS... — the arguments after `issue create`: --title <text> --body <text> in that
# order, both non-empty, then any number of --label <name>.
validate_create() {
  [ "$#" -ge 4 ] || usage_err "issue create --title <text> --body <text> [--label <name>]..."
  [ "$1" = "--title" ] || usage_err "issue create: expected --title first"
  [ -n "$2" ] || usage_err "issue create: the title is empty"
  [ "$3" = "--body" ] || usage_err "issue create: expected --body after the title"
  [ -n "$4" ] || usage_err "issue create: the body is empty"
  shift 4
  while [ "$#" -gt 0 ]; do
    [ "$1" = "--label" ] || usage_err "issue create: unknown argument '$1'"
    [ "$#" -ge 2 ] || usage_err "issue create: --label needs a value"
    valid_name "$2" || usage_err "issue create: --label value '$2' is not a label name ([A-Za-z0-9][A-Za-z0-9._-]*)"
    shift 2
  done
}

# validate_read NAME ALLOWED NEED_STATE STATES ARGS... — the flags after a `repo info`, `label list`
# or `change list` verb. ALLOWED is a space-padded flag list; each flag takes one value and may be
# given once, in any order; --json is always required, --state (one of the space-padded STATES)
# when NEED_STATE is 1.
validate_read() {
  local name="$1" allowed="$2" need_state="$3" states="$4" seen=" " flag val
  shift 4
  while [ "$#" -gt 0 ]; do
    flag="$1"
    case "$allowed" in
      *" $flag "*) ;;
      *) usage_err "$name: unknown argument '$flag'" ;;
    esac
    [ "$#" -ge 2 ] || usage_err "$name: $flag needs a value"
    val="$2"
    case "$seen" in
      *" $flag "*) usage_err "$name: $flag given more than once" ;;
    esac
    seen="$seen$flag "
    case "$flag" in
      --state)
        case "$states" in
          *" $val "*) ;;
          *) usage_err "$name: --state must be one of${states% }" ;;
        esac
        ;;
      --json) valid_fields "$val" || usage_err "$name: --json value '$val' is not a comma-separated field list" ;;
      --limit) valid_number "$val" || usage_err "$name: --limit value '$val' is not a number" ;;
    esac
    shift 2
  done
  case "$seen" in
    *" --json "*) ;;
    *) usage_err "$name: --json is required" ;;
  esac
  if [ "$need_state" -eq 1 ]; then
    case "$seen" in
      *" --state "*) ;;
      *) usage_err "$name: --state is required" ;;
    esac
  fi
}

# validate_list ARGS... — the arguments after `issue list`. --direct is the one valueless flag: it
# asks for the host's own state and label filters instead of a search query, and is the only form
# that accepts --state closed; it cannot be combined with --without-label.
validate_list() {
  local flag val seen_state=0 seen_json=0 seen_limit=0 seen_jq=0 seen_direct=0 seen_without=0 state_val=""
  while [ "$#" -gt 0 ]; do
    flag="$1"
    if [ "$flag" = "--direct" ]; then
      [ "$seen_direct" -eq 0 ] || usage_err "issue list: --direct given more than once"
      seen_direct=1
      shift 1
      continue
    fi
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
        state_val="$val"
        ;;
      --label|--without-label)
        [ "$flag" != "--without-label" ] || seen_without=1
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
  [ "$seen_state" -eq 1 ] || usage_err "issue list: --state is required"
  case "$state_val" in
    open) ;;
    closed) [ "$seen_direct" -eq 1 ] || usage_err "issue list: --state must be open, or closed with --direct" ;;
    *) usage_err "issue list: --state must be open, or closed with --direct" ;;
  esac
  if [ "$seen_direct" -eq 1 ] && [ "$seen_without" -eq 1 ]; then
    usage_err "issue list: --without-label cannot be combined with --direct"
  fi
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
        [ "$#" -eq 5 ] || [ "$#" -eq 7 ] || usage_err "issue view <number> --json <fields> [--jq <filter>]"
        valid_number "$3" || usage_err "issue view: '$3' is not an issue number"
        [ "$4" = "--json" ] || usage_err "issue view: expected --json after the number"
        valid_fields "$5" || usage_err "issue view: --json value '$5' is not a comma-separated field list"
        if [ "$#" -eq 7 ]; then
          [ "$6" = "--jq" ] || usage_err "issue view: '$6' is not --jq"
          [ -n "$7" ] || usage_err "issue view: the --jq filter is empty"
        fi
        ;;
      create)
        shift 2
        validate_create "$@"
        set -- issue create "$@"
        ;;
      authors)
        [ "$#" -eq 2 ] || usage_err "issue authors takes no arguments"
        ;;
      label-events)
        [ "$#" -eq 4 ] || [ "$#" -eq 5 ] || usage_err "issue label-events <number> <label> [--added-and-closed]"
        valid_number "$3" || usage_err "issue label-events: '$3' is not an issue number"
        valid_name "$4" || usage_err "issue label-events: '$4' is not a label name ([A-Za-z0-9][A-Za-z0-9._-]*)"
        if [ "$#" -eq 5 ] && [ "$5" != "--added-and-closed" ]; then
          usage_err "issue label-events: '$5' is not --added-and-closed"
        fi
        ;;
      comment-updated)
        [ "$#" -eq 3 ] || usage_err "issue comment-updated <comment-id>"
        valid_number "$3" || usage_err "issue comment-updated: '$3' is not a comment id"
        ;;
      comment)
        [ "$#" -eq 5 ] || usage_err "issue comment <number> --body <text>"
        valid_number "$3" || usage_err "issue comment: '$3' is not an issue number"
        [ "$4" = "--body" ] || usage_err "issue comment: expected --body after the number"
        [ -n "$5" ] || usage_err "issue comment: the comment body is empty"
        ;;
      label-add|label-remove)
        [ "$#" -eq 4 ] || usage_err "issue $verb <number> <label>"
        valid_number "$3" || usage_err "issue $verb: '$3' is not an issue number"
        valid_name "$4" || usage_err "issue $verb: '$4' is not a label name ([A-Za-z0-9][A-Za-z0-9._-]*)"
        ;;
      close)
        [ "$#" -eq 3 ] || usage_err "issue close <number>"
        valid_number "$3" || usage_err "issue close: '$3' is not an issue number"
        ;;
      provenance|body-edited)
        [ "$#" -eq 3 ] || usage_err "issue $verb <number>"
        valid_number "$3" || usage_err "issue $verb needs an issue number, got '$3'"
        ;;
      *) usage_err "unknown issue verb '$verb'" ;;
    esac
    ;;
  auth)
    [ "$#" -eq 2 ] || usage_err "auth needs a verb (check or whoami) and takes no further arguments"
    case "$2" in
      check|whoami) ;;
      *) usage_err "unknown auth verb '$2'" ;;
    esac
    ;;
  repo)
    [ "$#" -ge 2 ] || usage_err "repo needs a verb"
    case "$2" in
      info) validate_read "repo info" " --json --jq " 0 "" "${@:3}" ;;
      protection)
        [ "$#" -eq 4 ] || [ "$#" -eq 5 ] || usage_err "repo protection <owner/name> <branch> [--rules]"
        valid_slug "$3" || usage_err "repo protection: '$3' is not an owner/name slug"
        valid_path_branch "$4" || usage_err "repo protection: '$4' is not an acceptable branch name"
        if [ "$#" -eq 5 ] && [ "$5" != "--rules" ]; then
          usage_err "repo protection: '$5' is not --rules"
        fi
        ;;
      *) usage_err "unknown repo verb '$2'" ;;
    esac
    ;;
  label)
    [ "$#" -ge 2 ] || usage_err "label needs a verb"
    case "$2" in
      list) validate_read "label list" " --json --limit --jq " 0 "" "${@:3}" ;;
      ensure)
        [ "$#" -eq 7 ] || usage_err "label ensure <name> --color <hex6> --description <text>"
        valid_name "$3" || usage_err "label ensure: '$3' is not a label name ([A-Za-z0-9][A-Za-z0-9._-]*)"
        [ "$4" = "--color" ] || usage_err "label ensure: expected --color after the name"
        valid_color "$5" || usage_err "label ensure: --color value '$5' is not six hexadecimal digits"
        [ "$6" = "--description" ] || usage_err "label ensure: expected --description after the colour"
        [ -n "$7" ] || usage_err "label ensure: the description is empty"
        ;;
      *) usage_err "unknown label verb '$2'" ;;
    esac
    ;;
  milestone)
    [ "$#" -ge 2 ] || usage_err "milestone needs a verb"
    case "$2" in
      list)
        [ "$#" -eq 3 ] || usage_err "milestone list <owner/name>"
        valid_slug "$3" || usage_err "milestone list: '$3' is not an owner/name slug"
        ;;
      *) usage_err "unknown milestone verb '$2'" ;;
    esac
    ;;
  snapshot)
    [ "$#" -ge 2 ] || usage_err "snapshot needs a verb"
    case "$2" in
      branch)
        [ "$#" -eq 4 ] || usage_err "snapshot branch <owner/name> <branch>"
        valid_slug "$3" || usage_err "snapshot branch: '$3' is not an owner/name slug"
        valid_path_branch "$4" || usage_err "snapshot branch: '$4' is not an acceptable branch name"
        ;;
      checks|tree|blob)
        [ "$#" -eq 4 ] || usage_err "snapshot $2 <owner/name> <sha>"
        valid_slug "$3" || usage_err "snapshot $2: '$3' is not an owner/name slug"
        valid_sha "$4" || usage_err "snapshot $2: '$4' is not a lowercase hexadecimal id"
        ;;
      issues) validate_snapshot_issues "${@:3}" ;;
      changes) validate_snapshot_changes "${@:3}" ;;
      *) usage_err "unknown snapshot verb '$2'" ;;
    esac
    ;;
  change)
    [ "$#" -ge 2 ] || usage_err "change needs a verb"
    case "$2" in
      list) validate_read "change list" " --state --json --limit " 1 " open all " "${@:3}" ;;
      view|checks)
        if [ "$2" = "view" ] && [ "$#" -ge 3 ] && [ "$3" = "--branch" ]; then
          [ "$#" -eq 6 ] || [ "$#" -eq 8 ] || usage_err "change view --branch <branch> --json <fields> [--jq <filter>]"
          valid_branch "$4" || usage_err "change view: '$4' is not an acceptable branch name"
          valid_number "$4" && usage_err "change view: '$4' is all digits, which names a change number, not a branch"
          [ "$5" = "--json" ] || usage_err "change view: expected --json after the branch"
          valid_fields "$6" || usage_err "change view: --json value '$6' is not a comma-separated field list"
          if [ "$#" -eq 8 ] && [ "$7" != "--jq" ]; then
            usage_err "change view: '$7' is not --jq"
          fi
        else
          [ "$#" -eq 5 ] || usage_err "change $2 <number> --json <fields>"
          valid_number "$3" || usage_err "change $2: '$3' is not a change number"
          [ "$4" = "--json" ] || usage_err "change $2: expected --json after the number"
          valid_fields "$5" || usage_err "change $2: --json value '$5' is not a comma-separated field list"
        fi
        ;;
      *) usage_err "unknown change verb '$2'" ;;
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
