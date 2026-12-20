#!/usr/bin/env bash
#
# forge.sh
# USAGE: forge.sh <group> <verb> [arguments...]
#        forge.sh -h | --help
#
# The one entry point for calls to the code host (the "forge"). A caller names what it wants (a
# verb and its filters) and this script hands the call to the backend for the host the repo lives
# on. The backend, not the caller, knows the host's command line.
#
# SPIKE (#684): this file carries only the four read verbs bin/find-planning-work.sh needs. It
# exists to test whether the layer can be introduced with no change in behavior, and whether its
# interface can carry a second backend. It is not the full verb set of ADR 0003. There are two
# backends: forge-github.sh and forge-gitlab.sh.
#
# Verbs:
#   issue list --state open [--label L]... [--without-label L]... --json FIELDS --limit N [--jq EXPR]
#       Open issues that carry every --label and none of the --without-label labels. Prints a
#       JSON array whose items hold FIELDS (comma-separated, GitHub's field names: number, title,
#       url, author, comments, ...). With --jq, prints the result of EXPR applied to that array.
#   issue view <number> --json FIELDS
#       One issue as a JSON object holding FIELDS.
#   issue authors --state open
#       One line per open issue: "<number> <association> <login>". The association is OWNER,
#       MEMBER, COLLABORATOR or another value of GitHub's authorAssociation vocabulary, or the
#       word MISSING when the host reports none. On GitLab it is the author's access level on
#       the project, mapped to the same words (see forge-gitlab.sh).
#   issue label-events <number> --label L
#       One line per event that added or removed label L on the issue: the event's timestamp
#       (ISO 8601, UTC), oldest first.
# Every timestamp a verb prints is UTC with whole seconds and a Z (2026-01-31T12:00:00Z), on
# every backend, because callers compare timestamps as strings.
#
# Backend choice, first match wins:
#   1. HARNESS_FORGE in the environment: github or gitlab.
#   2. The host of the origin remote: github.com is GitHub, gitlab.com is GitLab.
# Anything else stops here with exit 2 and a message on stderr. This script never guesses a
# backend. (ADR 0003 also names a "## Forge" section in the consumer's CLAUDE.md, between the
# two. The spike leaves it out.)
#
# The backend is always the file forge-<backend>.sh next to this script, never one found on the
# PATH, so a same-named file elsewhere can never stand in for it.
#
# Environment: this script sets no locale and changes no variable, so the backend's command line
# tool runs with exactly the environment the caller had.
#
# Exit codes:
#   2      usage error, unknown verb, or no backend could be chosen (message on stderr, no stdout)
#   other  the backend's own exit status. For the GitHub backend that is gh's exit status, and
#          stdout and stderr are gh's, untouched. The GitLab backend exits 1 when an API call
#          fails, with nothing on stdout.
#
# Requires: git (only when HARNESS_FORGE is unset), plus what the backend needs.
set -uo pipefail

script_dir="$(cd "$(dirname "$0")" && pwd)"
[ -n "$script_dir" ] || { echo "forge.sh: could not resolve its own directory" >&2; exit 2; }

usage() {
  cat <<'EOF'
usage: forge.sh <group> <verb> [arguments...]

  issue list --state open --json FIELDS --limit N
      optional: --label L and --without-label L (each repeatable), --jq EXPR
  issue view <number> --json FIELDS
  issue authors --state open
  issue label-events <number> --label L

Backend: HARNESS_FORGE=github|gitlab, else the host of the origin remote.
EOF
}

case "${1:-}" in
  -h|--help) usage; exit 0 ;;
esac
if [ "$#" -lt 2 ]; then
  usage >&2
  exit 2
fi

case "$1 $2" in
  "issue list"|"issue view"|"issue authors"|"issue label-events") ;;
  *) echo "forge.sh: unknown verb '$1 $2'" >&2; usage >&2; exit 2 ;;
esac

# remote_host URL: prints the lowercased host of a git remote URL, or nothing when the URL has no
# host (a local path). Handles scheme://[user@]host[:port]/path and the scp-like [user@]host:path.
# The alphabet is spelled out and the usage text above avoids bracketed flag names, so this script
# holds no bracket range and needs no locale setting of its own (gate assertion 1.10).
remote_host() {
  local url="$1" host=""
  case "$url" in
    *://*)
      host="${url#*://}"
      host="${host%%/*}"
      host="${host##*@}"
      host="${host%%:*}"
      ;;
    /*|./*|../*) host="" ;;
    *:*)
      host="${url%%:*}"
      host="${host##*@}"
      ;;
  esac
  printf '%s' "$host" | tr ABCDEFGHIJKLMNOPQRSTUVWXYZ abcdefghijklmnopqrstuvwxyz
}

backend=""
case "${HARNESS_FORGE-}" in
  "") ;;
  github|gitlab) backend="$HARNESS_FORGE" ;;
  *)
    echo "forge.sh: HARNESS_FORGE must be 'github' or 'gitlab', got '$HARNESS_FORGE'" >&2
    exit 2
    ;;
esac
if [ -z "$backend" ]; then
  origin_url="$(git remote get-url origin 2>/dev/null)" || origin_url=""
  origin_host="$(remote_host "$origin_url")"
  case "$origin_host" in
    github.com) backend="github" ;;
    gitlab.com) backend="gitlab" ;;
    "")
      echo "forge.sh: cannot tell which code host this repo uses: no origin remote with a host name. Set HARNESS_FORGE=github or HARNESS_FORGE=gitlab." >&2
      exit 2
      ;;
    *)
      echo "forge.sh: cannot tell which code host '$origin_host' is (the origin remote). Set HARNESS_FORGE=github or HARNESS_FORGE=gitlab." >&2
      exit 2
      ;;
  esac
fi

backend_script="$script_dir/forge-$backend.sh"
if [ ! -f "$backend_script" ]; then
  echo "forge.sh: the '$backend' backend is not available (no $backend_script)" >&2
  exit 2
fi
exec "$backend_script" "$@"
