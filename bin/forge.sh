#!/usr/bin/env bash
#
# forge.sh — the forge layer's dispatcher (ADR 0003, docs/reference/forge.md): the one command a
# harness script runs to read from, and write to, the code forge, instead of calling a forge CLI
# itself.
#
# Usage:
#   forge.sh issue list --state open [--label <name>]... [--without-label <name>]...
#                       --json <fields> [--limit <n>] [--jq <filter>]
#   forge.sh issue list --direct [--milestone <title>] --state open|closed|all [--label <name>]...
#                       --json <fields> [--limit <n>] [--jq <filter>]
#   forge.sh issue view <number> --json <fields> [--jq <filter>]
#   forge.sh issue create --title <text> (--body <text> | --body-file <path>) [--label <name>]...
#                         [--milestone <title>]
#   forge.sh issue authors
#   forge.sh issue label-events <number> <label> [--added-and-closed]
#   forge.sh issue comment-updated <comment-id>
#   forge.sh issue comment <number> (--body <text> | --body-file <path>)
#   forge.sh issue label-add <number> <label>
#   forge.sh issue label-remove <number> <label>
#   forge.sh issue block <number> <number>[,<number>]...
#   forge.sh issue close <number>
#   forge.sh issue provenance <number>
#   forge.sh issue body-edited <number>
#   forge.sh issue edits <number>
#   forge.sh issue ref <number>
#   forge.sh auth check [--host github|gitlab]
#   forge.sh auth whoami
#   forge.sh repo info --json <fields> [--jq <filter>]
#   forge.sh repo protection <owner/name> <branch> [--rules]
#   forge.sh repo create <name> --private|--public|--internal --host github|gitlab
#   forge.sh repo list --host github|gitlab
#   forge.sh label list --json <fields> [--limit <n>] [--jq <filter>]
#   forge.sh label ensure <name> --color <hex6> --description <text>
#   forge.sh milestone list <owner/name>
#   forge.sh snapshot branch <owner/name> <branch>
#   forge.sh snapshot checks|tree|blob <owner/name> <sha>
#   forge.sh snapshot issues --state open|closed [--milestone <n> | --closed-since <YYYY-MM-DD>]
#                            --limit <n> --json <fields>
#   forge.sh snapshot changes --state open|all --limit <n> --json <fields>
#   forge.sh change list --state open|all|merged --json <fields> [--limit <n>]
#   forge.sh change view <number> --json <fields> [--jq <filter>]
#   forge.sh change view --branch <branch> --json <fields> [--jq <filter>]
#   forge.sh change checks <number> --json <fields>
#   forge.sh change checks <number> --text
#   forge.sh change checks --branch <branch> --watch [--commit <sha>]
#   forge.sh change create --title <text> --body-file <path> [--head <branch>] [--base <branch>]
#   forge.sh change edit [--branch <branch>] --body-file <path>
#   forge.sh change update-branch <number>
#   forge.sh change merge <number> --squash|--merge|--rebase --match-head-commit <sha>
#   forge.sh change ref <number>
#   forge.sh ci runs --workflow <name> --commit <sha> --event push --limit <n> --json <fields>
#                    [--jq <filter>]
#   forge.sh ci runs --workflow <name> --branch <branch> --event schedule --limit <n>
#                    --json <fields> [--jq <filter>]
#   forge.sh ci run-log <run-id>
#   forge.sh ci rerun <run-id>
#   forge.sh backend [--how]
#
# This script validates the verb and its arguments (anything else exits 2 with a reason on stderr
# and nothing on stdout), chooses the backend, and runs forge-<backend>.sh — found in THIS script's
# own directory, never on PATH — with the arguments unchanged (except `--host` and its value,
# consumed here), so the backend's stdout, stderr and exit status are the caller's. `backend`
# prints the chosen backend's name and runs nothing else; `backend --how` prints the name, a space
# and the rung below that chose it: `env`, `section` or `origin`. `issue ref` and `change ref` are
# answered here too, after that choice, with no backend run: how a session writes a reference to
# that issue or change on this host (`#<n>`; a change on GitLab is `!<n>`).
#
# An <owner/name> is two parts. `repo create`, `repo protection`, `milestone list` and the
# `snapshot` verbs that take one also accept three or more (a project in a nested GitLab group);
# with any backend but gitlab that is refused after the backend choice, as a usage error.
#
# `change merge` also reads the Claude Code settings files and refuses (exit 5, the backend not
# run) while one of them denies merging, or when it cannot tell — see refuse_denied_merge below.
#
# `change update-branch` and `change merge` also refuse (exit 5, no write) a change whose head is an
# `integration/*` branch. Only a repository with an origin/integration/* ref is asked about the head,
# through the backend's `change view`; a head that cannot be read exits 1 with no write — see
# refuse_integration_head below.
#
# Exit codes: 0 success; 2 usage error; 3 no usable backend (a bad HARNESS_FORGE value, a malformed
# `## Forge` section, an unknown or absent origin host, or a backend file that is not installed);
# 5 `change merge` refused by the settings check, or `change merge` or `change update-branch` refused
# for an integration-branch head; any other status is the backend's own
# (`auth check` adds 127: the forge CLI is not installed; the GitLab backend exits 6 for a verb
# that is not supported on it).
#
# Backend choice, first rung that answers wins (`--host`, accepted by `auth check`, `repo create`
# and `repo list` only, names the backend itself and is tried before all three):
#   1. HARNESS_FORGE — exactly `github` or `gitlab`; empty counts as unset.
#   2. the `## Forge` section of the repository's CLAUDE.md — the first fenced block under a
#      `Forge` heading (any `#` depth), holding exactly one `host: github|gitlab` line. A section
#      that is present but malformed exits 3 and never falls through to rung 3.
#   3. the host of the `origin` remote, compared exactly and case-insensitively: github.com is
#      `github`, gitlab.com is `gitlab`.
#
# Nothing read from CLAUDE.md or the origin URL is executed: each only picks between two fixed
# names, and the settings files are only read. This script writes no file. See
# docs/reference/forge.md.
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
  echo "forge.sh: usage: forge.sh issue list|view|create|authors|label-events|comment-updated|comment|label-add|label-remove|block|close|provenance|body-edited|edits|ref ... | auth check|whoami | repo info|protection|create|list ... | label list|ensure ... | milestone list ... | snapshot branch|checks|tree|blob|issues|changes ... | change list|view|checks|create|edit|update-branch|merge|ref ... | ci runs|run-log|rerun ... | backend [--how] (see docs/reference/forge.md)" >&2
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

# valid_nested VALUE — three or more such parts, the path of a project in a nested group.
valid_nested() {
  case "$1" in
    /*|*/|*//*|*[!A-Za-z0-9._/-]*) return 1 ;;
    */*/*) ;;
    *) return 1 ;;
  esac
  case "/$1/" in
    */./*|*/../*) return 1 ;;
  esac
  return 0
}

# take_project VERB VALUE — an <owner/name> argument. A nested path is accepted here and its
# refusal kept in nested_refusal, for every backend but gitlab (below the backend choice).
take_project() {
  valid_slug "$2" && return 0
  valid_nested "$2" || usage_err "$1: '$2' is not an owner/name slug"
  nested_refusal="$1: '$2' is not an owner/name slug"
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

# valid_commit VALUE — a full commit id: exactly 40 or 64 lowercase hexadecimal digits.
valid_commit() {
  valid_sha "$1" || return 1
  [ "${#1}" -eq 40 ] || [ "${#1}" -eq 64 ]
}

# valid_number_list VALUE — one or more numbers joined by single commas, no empty element.
valid_number_list() {
  case "$1" in
    ""|*[!0-9,]*|,*|*,|*,,*) return 1 ;;
  esac
  return 0
}

# valid_body_file PATH — a readable regular file whose name does not start with `-` (so the CLI
# can read it neither as a flag nor as standard input). An empty value names no regular file.
valid_body_file() {
  case "$1" in
    -*) return 1 ;;
  esac
  [ -f "$1" ] && [ -r "$1" ]
}

# valid_title VALUE — a milestone title: not empty, no leading `-`, no control character. Spaces
# are accepted; the title is passed on as one argument.
valid_title() {
  case "$1" in
    ""|-*) return 1 ;;
    *[[:cntrl:]]*) return 1 ;;
  esac
  return 0
}

# valid_workflow VALUE — a CI workflow name, the grammar of the `## Post-merge CI` contract item:
# 1 to 100 letters, digits, spaces and `. _ -`; here a leading `-` is refused too.
valid_workflow() {
  case "$1" in
    ""|-*|*[!A-Za-z0-9\ ._-]*) return 1 ;;
  esac
  [ "${#1}" -le 100 ]
}

# take_host VERB VALUE — the value of a `--host` flag: `github` or `gitlab`, kept in host_flag for
# the backend choice below.
take_host() {
  case "$2" in
    github|gitlab) host_flag="$2" ;;
    *) usage_err "$1: --host must be github or gitlab" ;;
  esac
}

# validate_ci_runs ARGS... — the arguments after `ci runs`, in this fixed order: --workflow <name>,
# then --commit <sha> with --event push, or --branch <branch> with --event schedule, then
# --limit <n>, --json <fields> and optionally --jq <filter>.
validate_ci_runs() {
  [ "$#" -eq 10 ] || [ "$#" -eq 12 ] || usage_err "ci runs --workflow <name> --commit <sha> --event push|--branch <branch> --event schedule --limit <n> --json <fields> [--jq <filter>]"
  [ "$1" = "--workflow" ] || usage_err "ci runs: expected --workflow first"
  valid_workflow "$2" || usage_err "ci runs: --workflow value '$2' is not a workflow name (1-100 of [A-Za-z0-9 ._-], no leading dash)"
  if [ "$3" = "--branch" ]; then
    valid_branch "$4" || usage_err "ci runs: --branch value '$4' is not an acceptable branch name"
    [ "$5" = "--event" ] && [ "$6" = "schedule" ] || usage_err "ci runs: --branch takes --event schedule"
  else
    [ "$3" = "--commit" ] || usage_err "ci runs: expected --commit or --branch after the workflow"
    valid_commit "$4" || usage_err "ci runs: --commit value '$4' is not 40 or 64 lowercase hexadecimal digits"
    [ "$5" = "--event" ] || usage_err "ci runs: expected --event after the commit"
    [ "$6" = "push" ] || usage_err "ci runs: --event must be push"
  fi
  [ "$7" = "--limit" ] || usage_err "ci runs: expected --limit after the event"
  valid_number "$8" || usage_err "ci runs: --limit value '$8' is not a number"
  [ "$9" = "--json" ] || usage_err "ci runs: expected --json after --limit"
  valid_fields "${10}" || usage_err "ci runs: --json value '${10}' is not a comma-separated field list"
  if [ "$#" -eq 12 ]; then
    [ "${11}" = "--jq" ] || usage_err "ci runs: '${11}' is not --jq"
    [ -n "${12}" ] || usage_err "ci runs: the --jq filter is empty"
  fi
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

# validate_create ARGS... — the arguments after `issue create`, in this order: --title <text>, then
# --body <text> or --body-file <path>, then any number of --label <name>, then at most one
# --milestone <title>, last.
validate_create() {
  [ "$#" -ge 4 ] || usage_err "issue create --title <text> (--body <text> | --body-file <path>) [--label <name>]... [--milestone <title>]"
  [ "$1" = "--title" ] || usage_err "issue create: expected --title first"
  [ -n "$2" ] || usage_err "issue create: the title is empty"
  case "$3" in
    --body) [ -n "$4" ] || usage_err "issue create: the body is empty" ;;
    --body-file) valid_body_file "$4" || usage_err "issue create: --body-file '$4' is not a readable file" ;;
    *) usage_err "issue create: expected --body or --body-file after the title" ;;
  esac
  shift 4
  while [ "$#" -gt 0 ]; do
    case "$1" in
      --label)
        [ "$#" -ge 2 ] || usage_err "issue create: --label needs a value"
        valid_name "$2" || usage_err "issue create: --label value '$2' is not a label name ([A-Za-z0-9][A-Za-z0-9._-]*)"
        ;;
      --milestone)
        [ "$#" -eq 2 ] || usage_err "issue create: --milestone takes one title and comes last"
        valid_title "$2" || usage_err "issue create: --milestone value '$2' is not a milestone title"
        ;;
      *) usage_err "issue create: unknown argument '$1'" ;;
    esac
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
# that accepts --state closed or all, or --milestone <title>; it cannot be combined with
# --without-label.
validate_list() {
  local flag val seen_state=0 seen_json=0 seen_limit=0 seen_jq=0 seen_direct=0 seen_without=0 seen_milestone=0 state_val=""
  while [ "$#" -gt 0 ]; do
    flag="$1"
    if [ "$flag" = "--direct" ]; then
      [ "$seen_direct" -eq 0 ] || usage_err "issue list: --direct given more than once"
      seen_direct=1
      shift 1
      continue
    fi
    case "$flag" in
      --state|--label|--without-label|--json|--limit|--jq|--milestone) ;;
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
      --milestone)
        [ "$seen_milestone" -eq 0 ] || usage_err "issue list: --milestone given more than once"
        seen_milestone=1
        valid_title "$val" || usage_err "issue list: --milestone value '$val' is not a milestone title"
        ;;
    esac
    shift 2
  done
  [ "$seen_state" -eq 1 ] || usage_err "issue list: --state is required"
  case "$state_val" in
    open) ;;
    closed|all) [ "$seen_direct" -eq 1 ] || usage_err "issue list: --state must be open, or closed or all with --direct" ;;
    *) usage_err "issue list: --state must be open, or closed or all with --direct" ;;
  esac
  if [ "$seen_direct" -eq 1 ] && [ "$seen_without" -eq 1 ]; then
    usage_err "issue list: --without-label cannot be combined with --direct"
  fi
  if [ "$seen_milestone" -eq 1 ] && [ "$seen_direct" -eq 0 ]; then
    usage_err "issue list: --milestone needs --direct"
  fi
  [ "$seen_json" -eq 1 ] || usage_err "issue list: --json is required"
}

if [ "$#" -eq 0 ]; then
  usage_err "no arguments"
fi

group="$1"
verb=""
host_flag=""
nested_refusal=""
case "$group" in
  backend)
    [ "$#" -eq 1 ] || { [ "$#" -eq 2 ] && [ "$2" = "--how" ]; } || usage_err "backend takes no argument but --how"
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
        [ "$#" -eq 5 ] || usage_err "issue comment <number> (--body <text> | --body-file <path>)"
        valid_number "$3" || usage_err "issue comment: '$3' is not an issue number"
        case "$4" in
          --body) [ -n "$5" ] || usage_err "issue comment: the comment body is empty" ;;
          --body-file) valid_body_file "$5" || usage_err "issue comment: --body-file '$5' is not a readable file" ;;
          *) usage_err "issue comment: expected --body or --body-file after the number" ;;
        esac
        ;;
      block)
        [ "$#" -eq 4 ] || usage_err "issue block <number> <number>[,<number>]..."
        valid_number "$3" || usage_err "issue block: '$3' is not an issue number"
        valid_number_list "$4" || usage_err "issue block: '$4' is not a comma-separated list of issue numbers"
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
      provenance|body-edited|edits)
        [ "$#" -eq 3 ] || usage_err "issue $verb <number>"
        valid_number "$3" || usage_err "issue $verb needs an issue number, got '$3'"
        ;;
      ref)
        [ "$#" -eq 3 ] || usage_err "issue ref <number>"
        valid_number "$3" || usage_err "issue ref: '$3' is not an issue number"
        ;;
      *) usage_err "unknown issue verb '$verb'" ;;
    esac
    ;;
  auth)
    if [ "$#" -eq 4 ] && [ "$2" = "check" ] && [ "$3" = "--host" ]; then
      take_host "auth check" "$4"
      set -- auth check
    fi
    [ "$#" -eq 2 ] || usage_err "auth needs a verb: check [--host github|gitlab], or whoami with no further arguments"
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
        take_project "repo protection" "$3"
        valid_path_branch "$4" || usage_err "repo protection: '$4' is not an acceptable branch name"
        if [ "$#" -eq 5 ] && [ "$5" != "--rules" ]; then
          usage_err "repo protection: '$5' is not --rules"
        fi
        ;;
      create)
        [ "$#" -eq 6 ] || usage_err "repo create <name> --private|--public|--internal --host github|gitlab"
        case "$3" in
          -*) usage_err "repo create: '$3' starts with a dash" ;;
        esac
        # A nested path is a project in a nested GitLab group: its refusal is kept, as take_project's is.
        bad_name="repo create: '$3' is not a repository name or an owner/name slug"
        valid_name "$3" || valid_slug "$3" || { valid_nested "$3" || usage_err "$bad_name"; nested_refusal="$bad_name"; }
        case "$4" in
          --private|--public|--internal) ;;
          *) usage_err "repo create: '$4' is not --private, --public or --internal" ;;
        esac
        [ "$5" = "--host" ] || usage_err "repo create: expected --host after the visibility"
        take_host "repo create" "$6"
        set -- repo create "$3" "$4"
        ;;
      list)
        [ "$#" -eq 4 ] || usage_err "repo list --host github|gitlab"
        [ "$3" = "--host" ] || usage_err "repo list: expected --host"
        take_host "repo list" "$4"
        set -- repo list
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
        take_project "milestone list" "$3"
        ;;
      *) usage_err "unknown milestone verb '$2'" ;;
    esac
    ;;
  snapshot)
    [ "$#" -ge 2 ] || usage_err "snapshot needs a verb"
    case "$2" in
      branch)
        [ "$#" -eq 4 ] || usage_err "snapshot branch <owner/name> <branch>"
        take_project "snapshot branch" "$3"
        valid_path_branch "$4" || usage_err "snapshot branch: '$4' is not an acceptable branch name"
        ;;
      checks|tree|blob)
        [ "$#" -eq 4 ] || usage_err "snapshot $2 <owner/name> <sha>"
        take_project "snapshot $2" "$3"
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
      list) validate_read "change list" " --state --json --limit " 1 " open all merged " "${@:3}" ;;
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
        elif [ "$2" = "checks" ] && [ "$#" -ge 3 ] && [ "$3" = "--branch" ]; then
          [ "$#" -eq 5 ] || [ "$#" -eq 7 ] || usage_err "change checks --branch <branch> --watch [--commit <sha>]"
          valid_branch "$4" || usage_err "change checks: '$4' is not an acceptable branch name"
          valid_number "$4" && usage_err "change checks: '$4' is all digits, which names a change number, not a branch"
          [ "$5" = "--watch" ] || usage_err "change checks: expected --watch after the branch"
          if [ "$#" -eq 7 ]; then
            [ "$6" = "--commit" ] || usage_err "change checks: expected --commit after --watch"
            valid_commit "$7" || usage_err "change checks: --commit value '$7' is not 40 or 64 lowercase hexadecimal digits"
          fi
        elif [ "$2" = "checks" ] && [ "$#" -eq 4 ]; then
          valid_number "$3" || usage_err "change checks: '$3' is not a change number"
          [ "$4" = "--text" ] || usage_err "change checks: expected --text, or --json and a field list, after the number"
        else
          [ "$#" -eq 5 ] || { [ "$2" = "view" ] && [ "$#" -eq 7 ]; } || usage_err "change view <number> --json <fields> [--jq <filter>] | change checks <number> --json <fields>|--text"
          valid_number "$3" || usage_err "change $2: '$3' is not a change number"
          [ "$4" = "--json" ] || usage_err "change $2: expected --json after the number"
          valid_fields "$5" || usage_err "change $2: --json value '$5' is not a comma-separated field list"
          if [ "$#" -eq 7 ]; then
            [ "$6" = "--jq" ] || usage_err "change view: '$6' is not --jq"
            [ -n "$7" ] || usage_err "change view: the --jq filter is empty"
          fi
        fi
        ;;
      create)
        [ "$#" -eq 6 ] || [ "$#" -eq 8 ] || [ "$#" -eq 10 ] || usage_err "change create --title <text> --body-file <path> [--head <branch>] [--base <branch>]"
        [ "$3" = "--title" ] || usage_err "change create: expected --title first"
        [ -n "$4" ] || usage_err "change create: the title is empty"
        [ "$5" = "--body-file" ] || usage_err "change create: expected --body-file after the title"
        valid_body_file "$6" || usage_err "change create: --body-file '$6' is not a readable file"
        # The first pair is --head, or --base when it is the only one; --base comes last.
        if [ "$#" -ge 8 ]; then
          [ "$7" = "--head" ] || { [ "$#" -eq 8 ] && [ "$7" = "--base" ]; } || usage_err "change create: '$7' is not --head, or --base as the only pair left"
          valid_branch "$8" || usage_err "change create: '$8' is not an acceptable branch name"
        fi
        if [ "$#" -eq 10 ]; then
          [ "$9" = "--base" ] || usage_err "change create: '$9' is not --base"
          valid_branch "${10}" || usage_err "change create: '${10}' is not an acceptable branch name"
        fi
        ;;
      edit)
        if [ "$#" -eq 6 ] && [ "$3" = "--branch" ]; then
          valid_branch "$4" || usage_err "change edit: '$4' is not an acceptable branch name"
          valid_number "$4" && usage_err "change edit: '$4' is all digits, which names a change number, not a branch"
          [ "$5" = "--body-file" ] || usage_err "change edit: expected --body-file after the branch"
          valid_body_file "$6" || usage_err "change edit: --body-file '$6' is not a readable file"
        else
          [ "$#" -eq 4 ] || usage_err "change edit [--branch <branch>] --body-file <path>"
          [ "$3" = "--body-file" ] || usage_err "change edit: expected --body-file"
          valid_body_file "$4" || usage_err "change edit: --body-file '$4' is not a readable file"
        fi
        ;;
      update-branch)
        [ "$#" -eq 3 ] || usage_err "change update-branch <number>"
        valid_number "$3" || usage_err "change update-branch: '$3' is not a change number"
        ;;
      merge)
        [ "$#" -eq 6 ] || usage_err "change merge <number> --squash|--merge|--rebase --match-head-commit <sha>"
        valid_number "$3" || usage_err "change merge: '$3' is not a change number"
        case "$4" in
          --squash|--merge|--rebase) ;;
          *) usage_err "change merge: '$4' is not --squash, --merge or --rebase" ;;
        esac
        [ "$5" = "--match-head-commit" ] || usage_err "change merge: expected --match-head-commit after the merge method"
        valid_commit "$6" || usage_err "change merge: --match-head-commit value '$6' is not 40 or 64 lowercase hexadecimal digits"
        ;;
      ref)
        [ "$#" -eq 3 ] || usage_err "change ref <number>"
        valid_number "$3" || usage_err "change ref: '$3' is not a change number"
        ;;
      *) usage_err "unknown change verb '$2'" ;;
    esac
    ;;
  ci)
    [ "$#" -ge 2 ] || usage_err "ci needs a verb"
    case "$2" in
      runs) validate_ci_runs "${@:3}" ;;
      run-log)
        [ "$#" -eq 3 ] || usage_err "ci run-log <run-id>"
        valid_number "$3" || usage_err "ci run-log: '$3' is not a run id"
        ;;
      rerun)
        [ "$#" -eq 3 ] || usage_err "ci rerun <run-id>"
        valid_number "$3" || usage_err "ci rerun: '$3' is not a run id"
        ;;
      *) usage_err "unknown ci verb '$2'" ;;
    esac
    ;;
  *) usage_err "unknown command '$group'" ;;
esac

# --- the `change merge` settings check ------------------------------------------------------

merge_refused() {
  echo "forge.sh: change merge refused: $1" >&2
  exit 5
}

# check_merge_settings FILE — returns when the nearest existing ancestor of FILE is a directory that
# can be searched and FILE either does not exist, or holds no NUL byte and is exactly one JSON
# object whose permissions.deny (when present) is a list of strings, none starting with either merge
# literal. Anything else exits 5. The one stderr line names the file or that ancestor, and for a
# deny the literal or literals, never another entry's text.
check_merge_settings() {
  local file="$1" dir="$1" total kept verdict
  # Walk up to the nearest ancestor that exists, a dangling link included. `-e` is also false for a
  # file below a directory that cannot be searched, so "no such file" is believed only once that
  # ancestor proves to be a searchable directory. Each step shortens the path until `/` or `.`.
  while :; do
    case "$dir" in
      */*) dir="${dir%/*}"; [ -n "$dir" ] || dir="/" ;;
      *) dir="." ;;
    esac
    if [ -e "$dir" ] || [ -L "$dir" ] || [ "$dir" = "/" ] || [ "$dir" = "." ]; then break; fi
  done
  [ -d "$dir" ] && [ -x "$dir" ] || merge_refused "$dir cannot be searched as a directory, so $file cannot be read"
  [ -e "$file" ] || [ -L "$file" ] || return 0
  [ -f "$file" ] && [ -r "$file" ] || merge_refused "$file is not a readable file"
  # jq can silently drop what follows a NUL byte, so a file holding one is refused before jq reads
  # it: the byte count with the NULs deleted must equal the file's own. A count that fails, or is
  # not a number, refuses too. A shell variable cannot hold a NUL, so only counts are captured.
  total="$(wc -c 2>/dev/null <"$file")" || total=""
  kept="$(tr -d '\000' 2>/dev/null <"$file" | wc -c 2>/dev/null)" || kept=""
  total="${total//[[:space:]]/}"
  kept="${kept//[[:space:]]/}"
  valid_number "$total" && valid_number "$kept" \
    || merge_refused "$file could not be checked for a NUL byte"
  [ "$total" -eq "$kept" ] || merge_refused "$file holds a NUL byte"
  # -s reads every document into one array, so an empty file (length 0), which jq otherwise accepts
  # in silence, is as unusable as two documents.
  verdict="$(jq -r -s '
    if length != 1 then "bad"
    else .[0]
    | if type != "object" then "bad"
      elif .permissions == null then "ok"
      elif (.permissions | type) != "object" then "bad"
      elif .permissions.deny == null then "ok"
      elif (.permissions.deny | type) != "array" then "bad"
      elif ([.permissions.deny[] | select(type != "string")] | length) > 0 then "bad"
      else [ .permissions.deny[]
             | if startswith("Bash(gh pr merge") then "Bash(gh pr merge"
               elif startswith("Bash(forge.sh change merge") then "Bash(forge.sh change merge"
               else empty end ]
           | if length == 0 then "ok" else "deny " + (unique | join(" and ")) end
      end
    end' <"$file" 2>/dev/null)" || verdict="bad"
  verdict="${verdict%$'\r'}"
  case "$verdict" in
    ok) return 0 ;;
    "deny "*) merge_refused "$file has a permissions.deny entry starting ${verdict#deny }" ;;
    *) merge_refused "$file is not a JSON object whose permissions.deny, if any, is a list of strings" ;;
  esac
}

# refuse_denied_merge — exit 5 while the project's .claude/settings.json or
# .claude/settings.local.json (under the git toplevel; both skipped when git names none) or the
# user-level settings.json denies `gh pr merge` or `forge.sh change merge`, or when any of that
# cannot be established. Only those three files are read, and only for the two literal prefixes:
# a broader deny such as Bash(gh:*) is not recognised.
refuse_denied_merge() {
  local top
  command -v jq >/dev/null 2>&1 || merge_refused "jq is not installed, so the settings files cannot be read"
  [ -n "${CLAUDE_CONFIG_DIR:-}" ] || [ -n "${HOME:-}" ] \
    || merge_refused "neither CLAUDE_CONFIG_DIR nor HOME is set, so the user-level settings file cannot be located"
  top="$(git rev-parse --show-toplevel 2>/dev/null || true)"
  if [ -n "$top" ]; then
    check_merge_settings "$top/.claude/settings.json"
    check_merge_settings "$top/.claude/settings.local.json"
  fi
  check_merge_settings "${CLAUDE_CONFIG_DIR:-$HOME/.claude}/settings.json"
}

if [ "$group" = "change" ] && [ "$2" = "merge" ]; then
  refuse_denied_merge
fi

# --- backend choice -------------------------------------------------------------------------

no_backend() {
  echo "forge.sh: no usable forge backend — $1" >&2
  echo "forge.sh: origin host seen: ${host_seen:-none}. Fix one of: set HARNESS_FORGE=github|gitlab; add a '## Forge' section with 'host: github|gitlab' to CLAUDE.md; or use an origin remote on github.com or gitlab.com. See docs/reference/forge.md." >&2
  exit 3
}

host_seen=""
backend=""

if [ -n "$host_flag" ]; then
  backend="$host_flag"
elif [ -n "${HARNESS_FORGE:-}" ]; then
  case "$HARNESS_FORGE" in
    github|gitlab) backend="$HARNESS_FORGE" ;;
    *) no_backend "HARNESS_FORGE is '$HARNESS_FORGE', not github or gitlab" ;;
  esac
fi

# Which rung answered, for `backend --how` (--host never reaches `backend`).
how=""
[ -z "$backend" ] || how="env"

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

[ -n "$how" ] || [ -z "$backend" ] || how="section"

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

[ -z "$nested_refusal" ] || [ "$backend" = "gitlab" ] || usage_err "$nested_refusal"

backend_file="$script_dir/forge-$backend.sh"
if [ ! -f "$backend_file" ] || [ ! -x "$backend_file" ]; then
  no_backend "backend '$backend' is not installed (no executable forge-$backend.sh beside forge.sh)"
fi

[ -n "$how" ] || how="origin"

if [ "$group" = "backend" ] && [ "$#" -eq 2 ]; then
  printf '%s %s\n' "$backend" "$how"
  exit 0
fi

if [ "$group" = "backend" ]; then
  printf '%s\n' "$backend"
  exit 0
fi

# --- the integration-head check (#761) ------------------------------------------------------

# refuse_integration_head VERB NUMBER — exit 5, with nothing written, when the head branch of change
# NUMBER is an integration branch: bringing it up to date writes to that branch, and merging it takes
# unfinished work to another branch, so both are a person's. The head is read only where the clone
# has an origin/integration/* ref, or git could not say: with none, and outside a git repository, no
# forge call is added. A head that cannot be read exits 1.
refuse_integration_head() {
  local verb="$1" number="$2" refs head
  git rev-parse --git-dir >/dev/null 2>&1 || return 0
  if refs="$(git for-each-ref --count=1 refs/remotes/origin/integration/ 2>/dev/null)"; then
    [ -n "$refs" ] || return 0
  fi
  head="$("$backend_file" change view "$number" --json headRefName --jq .headRefName)" || head=""
  head="${head%$'\r'}"
  if [ -z "$head" ]; then
    echo "forge.sh: change $verb: could not read the head branch of change $number, so nothing was written" >&2
    exit 1
  fi
  case "$head" in
    integration/*)
      echo "forge.sh: change $verb refused: the head of change $number is an integration branch, which only a person updates or merges; nothing was written" >&2
      exit 5
      ;;
  esac
}

case "$group ${2:-}" in
  "change update-branch"|"change merge") refuse_integration_head "$2" "$3" ;;
  "issue ref")
    printf '#%s\n' "$3"
    exit 0
    ;;
  "change ref")
    if [ "$backend" = "gitlab" ]; then
      printf '!%s\n' "$3"
    else
      printf '#%s\n' "$3"
    fi
    exit 0
    ;;
esac

exec "$backend_file" "$@"
