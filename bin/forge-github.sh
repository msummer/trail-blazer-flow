#!/usr/bin/env bash
#
# forge-github.sh
# USAGE: forge-github.sh <group> <verb> [arguments...]
#
# The GitHub backend of bin/forge.sh. Run by forge.sh only: no other script, skill or agent calls
# it. It takes the verbs and arguments documented in forge.sh's header and turns each into one
# `gh` command, which replaces this process (exec), so stdout, stderr and the exit status are
# gh's own.
#
# SPIKE (#684): only the four read verbs bin/find-planning-work.sh needs.
#
# The rule this file is held to: for every call bin/find-planning-work.sh makes, the `gh` argument
# list built here is the one that script passed to `gh` itself before the forge layer existed,
# argument for argument and byte for byte. The fake `gh` in dev/planning-tests.sh checks argument
# positions (for example --jq as the ninth argument of the candidates query, and the --jq program
# as the fifth argument of an `api` call), so each verb builds its arguments in one fixed order,
# whatever order the caller gave its flags in.
#
#   issue list          gh issue list --search "is:open is:issue[ label:L]...[ -label:L]..."
#                         --json FIELDS --limit N [--jq EXPR]
#   issue view          gh issue view <number> --json FIELDS
#   issue authors       gh api "repos/{owner}/{repo}/issues?state=open&per_page=100" --paginate
#                         --jq <program>
#   issue label-events  gh api "repos/{owner}/{repo}/issues/<number>/events?per_page=100"
#                         --paginate --jq <program>
#
# Like forge.sh, this script sets no locale and spells its character lists out (no bracket
# range), so gh runs with the caller's environment.
#
# Exit codes: 2 for a usage error (message on stderr, no stdout); otherwise gh's exit status.
#
# Requires: gh (authenticated). Run from anywhere inside the repo.
set -uo pipefail

die() {
  echo "forge-github.sh: $1" >&2
  exit 2
}

# need_value FLAG COUNT: a flag that takes a value must have one after it.
need_value() {
  [ "$2" -ge 2 ] || die "$1 needs a value"
}

# check_label VERB LABEL: a label goes into a search string or a jq string literal, so it must
# not be empty and must not hold a space, a double quote, a backslash or a line break.
check_label() {
  case "$2" in
    ""|*" "*|*'"'*|*"\\"*|*"
"*) die "$1: unsupported label name '$2'" ;;
  esac
}

# check_number VERB VALUE: an issue number that goes into an API path must be digits only.
check_number() {
  case "$2" in
    ""|*[!0123456789]*) die "$1: issue number must be digits, got '$2'" ;;
  esac
}

# issue list. The search string is GitHub's search syntax: "is:open is:issue", then one
# " label:L" or " -label:L" per label flag, in the order the caller gave them. A search, and not
# gh's own --label filter, because only a search can exclude a label.
issue_list() {
  local state="" labels="" json="" limit="" jq_expr="" have_jq=0
  while [ "$#" -gt 0 ]; do
    case "$1" in
      --state) need_value "$1" "$#"; state="$2"; shift 2 ;;
      --label) need_value "$1" "$#"; check_label "issue list" "$2"; labels="$labels label:$2"; shift 2 ;;
      --without-label) need_value "$1" "$#"; check_label "issue list" "$2"; labels="$labels -label:$2"; shift 2 ;;
      --json) need_value "$1" "$#"; json="$2"; shift 2 ;;
      --limit) need_value "$1" "$#"; limit="$2"; shift 2 ;;
      --jq) need_value "$1" "$#"; jq_expr="$2"; have_jq=1; shift 2 ;;
      *) die "issue list: unknown argument '$1'" ;;
    esac
  done
  [ "$state" = "open" ] || die "issue list: --state open is required (the only state this spike implements)"
  [ -n "$json" ] || die "issue list: --json FIELDS is required"
  [ -n "$limit" ] || die "issue list: --limit N is required"
  if [ "$have_jq" -eq 1 ]; then
    exec gh issue list \
      --search "is:open is:issue$labels" \
      --json "$json" \
      --limit "$limit" --jq "$jq_expr"
  fi
  exec gh issue list \
    --search "is:open is:issue$labels" \
    --json "$json" \
    --limit "$limit"
}

# issue view. The number is passed to gh as given, as the caller passed it before.
issue_view() {
  [ "$#" -ge 1 ] || die "issue view: an issue number is required"
  local number="$1" json=""
  shift
  while [ "$#" -gt 0 ]; do
    case "$1" in
      --json) need_value "$1" "$#"; json="$2"; shift 2 ;;
      *) die "issue view: unknown argument '$1'" ;;
    esac
  done
  [ -n "$number" ] || die "issue view: an issue number is required"
  [ -n "$json" ] || die "issue view: --json FIELDS is required"
  exec gh issue view "$number" --json "$json"
}

# issue authors. gh has no issue-level authorAssociation field in --json (#202), so this is the
# REST issues endpoint. The leading `.[] | ` in the program is load-bearing: `gh api --paginate
# --jq` applies the program to each page as ONE array, not once per element (#196). The program,
# its line breaks and its indentation are the bytes bin/find-planning-work.sh passed before.
issue_authors() {
  local state=""
  while [ "$#" -gt 0 ]; do
    case "$1" in
      --state) need_value "$1" "$#"; state="$2"; shift 2 ;;
      *) die "issue authors: unknown argument '$1'" ;;
    esac
  done
  [ "$state" = "open" ] || die "issue authors: --state open is required (the only state this spike implements)"
  exec gh api "repos/{owner}/{repo}/issues?state=open&per_page=100" --paginate --jq '
    .[] | select(.pull_request == null)
    | "\(.number) \(.author_association // "MISSING") \(.user.login // "unknown")"
  '
}

# issue label-events. GitHub's issue events feed, filtered to the events that added or removed
# one label. The label name is placed inside a jq string literal, which check_label makes safe.
# With --label plan-approved the program is, byte for byte, the one bin/find-planning-work.sh
# passed before.
issue_label_events() {
  [ "$#" -ge 1 ] || die "issue label-events: an issue number is required"
  local number="$1" label="" program
  shift
  while [ "$#" -gt 0 ]; do
    case "$1" in
      --label) need_value "$1" "$#"; label="$2"; shift 2 ;;
      *) die "issue label-events: unknown argument '$1'" ;;
    esac
  done
  check_number "issue label-events" "$number"
  check_label "issue label-events" "$label"
  program='
        .[] | select((.event == "labeled" or .event == "unlabeled") and .label.name == "'"$label"'")
        | .created_at
      '
  exec gh api "repos/{owner}/{repo}/issues/$number/events?per_page=100" --paginate --jq "$program"
}

[ "$#" -ge 2 ] || die "usage: forge-github.sh <group> <verb> [arguments...]"
verb="$1 $2"
shift 2
case "$verb" in
  "issue list") issue_list "$@" ;;
  "issue view") issue_view "$@" ;;
  "issue authors") issue_authors "$@" ;;
  "issue label-events") issue_label_events "$@" ;;
  *) die "unknown verb '$verb'" ;;
esac
