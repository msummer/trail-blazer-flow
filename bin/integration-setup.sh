#!/usr/bin/env bash
#
# integration-setup.sh — creates an integration branch and opens the pull request that declares it
# (#761, ADR 0005, docs/reference/claude-md-contract.md item 16). A person asks for it; no run of
# issue-cycle or full auto calls it, and no grant covers it. The harness-setup skill runs it on that
# request (skills/harness-setup/references/integration-branch.md); the settings template also asks a
# person to confirm each call, and the Codex rules forbid it.
#
# USAGE:
#   integration-setup.sh --milestone <title> --branch integration/<name>
#   integration-setup.sh -h|--help
#   <title>   1-100 characters: words of [A-Za-z0-9._-] separated by single spaces, the exact title
#             of an open milestone.
#   <name>    one segment [A-Za-z0-9][A-Za-z0-9._-]*; the whole branch at most 100 characters, with
#             no ".." and no trailing "." or ".lock".
#
# WHAT IT WRITES: at most two new branches on origin and one pull request.
#   - integration/<name>, at the default branch's tip, when origin has no such branch;
#   - claude/integration-<name>, one commit over that tip, whose only change is the new entry in the
#     contract file (CLAUDE.md, or the file a CLAUDE.md symlink names);
#   - a pull request from the second into the default branch, which a person merges.
# Both pushes are create-only (--force-with-lease with an empty expected value): a ref that exists is
# never moved. It changes no working-tree file, index, local branch, protection rule, workflow file
# or label, and never merges. Git objects and remote-tracking refs are its only local writes.
#
# THE PUSH AND THE PUSH GUARD: hooks/push-guard.sh judges the text of a Bash command, not what a
# script it names runs, so the command that runs this script gets no opinion from it, in a repository
# with no section and in one that already declares another branch. The checks below are what limit
# the push. No harness command updates an integration branch except by merging a pull request that
# passed the merge floor; this script alone may create one, once, while it is undeclared and absent
# from origin. One already there, at or behind the default tip, is left where it is.
#
# CHECKS, all before the first push, each with its own reason:
#   run-active               harness-lock.sh status does not print state=free (a stale lock
#                            included), or prints reclaim=held, or fails
#   section-malformed        the section at the default branch's tip is malformed
#   section-unreadable       integration-base.sh list could not read it
#   no-contract-file         that tree has no contract file
#   title-declared           the section already lists the title
#   branch-declared          the section already lists the branch
#   milestones-unreadable    the open milestones could not be read
#   milestone-not-open       no open milestone has exactly that title
#   branch-unreadable        origin's branches could not be read
#   branch-has-commits       integration/<name> is on origin with commits the default branch lacks
#   setup-branch-differs     claude/integration-<name> is on origin and is not one commit over the
#                            default tip whose only change is the contract file as this run would
#                            write it; a person deletes it
#   changes-unreadable       the open pull requests could not be read
#   cannot-place-entry       no edit reads back as exactly the old entries plus the new one; stderr
#                            then holds the text to add by hand
#   commit-failed            the commit could not be built
#
# THE EDIT: with a section, the entry is the last line of its block. Without one, a new section is
# tried at the end of the file, then before the second line starting "## ", then before the first.
# An edit is accepted only when integration-base.sh --check reads exactly the old entries plus the
# new one.
#
# STDOUT: setup=done|refused|incomplete, then reason=, then branch=created|exists (integration/<name>)
# tip=<the default branch's tip> and pr=<url>, each only when known.
#   done        reason=opened or already-open (a pull request from claude/integration-<name> at that
#               branch's commit was already open, so no second one was made)
#   refused     a check above failed; nothing was pushed and no pull request was opened
#   incomplete  a write failed partway: branch-push-failed, setup-branch-push-failed or
#               change-create-failed. Run it again: it finishes the missing steps.
# EXIT CODES: 0 done; 1 refused or incomplete; 2 usage or environment error (a bad argument, a
# missing tool, not inside a git repository, no usable forge backend) with a stderr reason and EMPTY
# stdout.
#
# RETRY RULE: a read is attempted at most twice with one sleep 30 between (integration-base.sh does
# its own). A write is never retried.
#
# Every sibling (forge.sh, integration-base.sh, harness-lock.sh) is run from this script's own
# directory, never by PATH lookup.
set -uo pipefail
export LC_ALL=C

RETRY_SLEEP=30
NL=$'\n'
CR=$'\r'
TITLE_RE='^[A-Za-z0-9._-]+( [A-Za-z0-9._-]+)*$'
BRANCH_RE='^integration/[A-Za-z0-9][A-Za-z0-9._-]*$'

case "$0" in
  */*) self_dir="${0%/*}" ;;
  *) self_dir="." ;;
esac
[ -n "$self_dir" ] || self_dir="/"
script_dir="$(cd "$self_dir" 2>/dev/null && pwd)"
[ -n "$script_dir" ] || { echo "integration-setup.sh: could not resolve its own directory" >&2; exit 2; }
FORGE="$script_dir/forge.sh"
BASE="$script_dir/integration-base.sh"
LOCK="$script_dir/harness-lock.sh"
usage_line="usage: integration-setup.sh --milestone <title> --branch integration/<name>"

env_error() {
  echo "integration-setup.sh: $1" >&2
  exit 2
}
die_usage() {
  echo "integration-setup.sh: $1" >&2
  echo "$usage_line" >&2
  exit 2
}

# printable TEXT — TEXT with every other character turned into "?", at most 200 characters.
printable() {
  local v="${1:0:200}"
  printf '%s' "${v//[![:print:]]/?}"
}

# first_line TEXT — git's or the forge's first line that says something: blank lines and the
# "To <url>" header of a push report are skipped.
first_line() {
  local line
  while IFS= read -r line; do
    case "$line" in
      ''|'To '*) continue ;;
    esac
    printable "$line"
    return 0
  done <<<"$1"
}

# ---- output ----------------------------------------------------------------------------------

branch_state=""
tip=""
pr=""

# finish VERDICT REASON CODE — the whole of stdout.
finish() {
  printf 'setup=%s\nreason=%s\n' "$1" "$2"
  [ -z "$branch_state" ] || printf 'branch=%s\n' "$branch_state"
  [ -z "$tip" ] || printf 'tip=%s\n' "$tip"
  [ -z "$pr" ] || printf 'pr=%s\n' "$pr"
  exit "$3"
}
refuse() {
  [ -z "${2:-}" ] || echo "integration-setup.sh: $2" >&2
  finish refused "$1" 1
}
incomplete() {
  echo "integration-setup.sh: $2" >&2
  finish incomplete "$1" 1
}

# ---- arguments -------------------------------------------------------------------------------

title="" branch="" have_title=0 have_branch=0
while [ "$#" -gt 0 ]; do
  case "$1" in
    -h|--help)
      echo "$usage_line"
      echo "Creates integration/<name> and opens the pull request that declares it."
      echo "Exit 0 = done; 1 = refused or incomplete; 2 = usage/environment error."
      echo "See this script's header for the checks and the output."
      exit 0
      ;;
    --milestone)
      [ "$#" -ge 2 ] || die_usage "--milestone needs a title"
      [ "$have_title" -eq 0 ] || die_usage "--milestone given more than once"
      title="$2" have_title=1
      shift 2
      ;;
    --branch)
      [ "$#" -ge 2 ] || die_usage "--branch needs a name"
      [ "$have_branch" -eq 0 ] || die_usage "--branch given more than once"
      branch="$2" have_branch=1
      shift 2
      ;;
    *) die_usage "unknown argument" ;;
  esac
done
[ "$have_title" -eq 1 ] && [ "$have_branch" -eq 1 ] || die_usage "--milestone and --branch are both required"
[ "${#title}" -le 100 ] && [[ "$title" =~ $TITLE_RE ]] || die_usage "the title must be words of letters, digits, dot, underscore and dash, separated by single spaces"
[ "${#branch}" -le 100 ] && [[ "$branch" =~ $BRANCH_RE ]] || die_usage "the branch must be integration/<name>"
case "$branch" in
  *..*|*.|*.lock) die_usage "the branch must be integration/<name>" ;;
esac
setup_branch="claude/integration-${branch#integration/}"

command -v git >/dev/null 2>&1 || env_error "git not found on PATH"
command -v jq >/dev/null 2>&1 || env_error "jq not found on PATH"
toplevel="$(git rev-parse --show-toplevel 2>/dev/null)"
[ -n "$toplevel" ] || env_error "not inside a git repository"
cd "$toplevel" 2>/dev/null || env_error "could not cd to the repo toplevel: $toplevel"
"$FORGE" backend >/dev/null 2>&1 || env_error "no usable forge backend (see docs/reference/forge.md)"

work="$(mktemp -d "${TMPDIR:-/tmp}/integration-setup.XXXXXX" 2>/dev/null)" || env_error "could not make a temporary directory"
trap 'rm -rf "$work"' EXIT

# ---- reads -----------------------------------------------------------------------------------

# retry_read ATTEMPT_FN ARGS... — one retry after RETRY_SLEEP seconds.
retry_read() {
  "$@" && return 0
  sleep "$RETRY_SLEEP" || true
  "$@"
}

is_sha() {
  case "$1" in
    ''|*[!0-9a-f]*) return 1 ;;
  esac
  case "${#1}" in
    40|64) return 0 ;;
  esac
  return 1
}

# attempt_remote_sha BRANCH — $remote_sha: origin's commit of exactly refs/heads/BRANCH, or empty
# when origin has no such branch.
attempt_remote_sha() {
  local out rc sha ref
  remote_sha=""
  out="$(git ls-remote --exit-code --heads origin "refs/heads/$1" 2>/dev/null)"
  rc=$?
  [ "$rc" -ne 2 ] || return 0
  [ "$rc" -eq 0 ] || return 1
  while read -r sha ref; do
    [ "$ref" != "refs/heads/$1" ] || remote_sha="$sha"
  done <<<"$out"
  [ -z "$remote_sha" ] || is_sha "$remote_sha"
}

attempt_fetch() {
  git fetch origin "+refs/heads/$1:refs/remotes/origin/$1" >/dev/null 2>&1
}

attempt_name() {
  local out
  out="$("$FORGE" repo info --json nameWithOwner 2>/dev/null)" || return 1
  nwo="$(printf '%s' "$out" | jq -r 'if (.nameWithOwner | type) == "string" then .nameWithOwner else "" end' 2>/dev/null | tr -d '\r')"
  [ -n "$nwo" ]
}

attempt_milestones() {
  local out
  out="$("$FORGE" milestone list "$nwo" 2>/dev/null)" || return 1
  printf '%s' "$out" | jq -e 'type == "array" and all(.[]; type == "object" and (.title | type) == "string")' >/dev/null 2>&1 || return 1
  milestones="$out"
}

attempt_changes() {
  local out
  out="$("$FORGE" change list --state open --json number,headRefName,headRefOid,url --limit 200 2>/dev/null)" || return 1
  printf '%s' "$out" | jq -e 'type == "array" and all(.[]; type == "object")' >/dev/null 2>&1 || return 1
  changes="$out"
}

# ---- check 1: no run holds the lock ----------------------------------------------------------

lock_out="$("$LOCK" status 2>/dev/null)" || lock_out=""
case "$lock_out$NL" in
  "state=free$NL"*) ;;
  *) refuse run-active "a run holds the lock, or its state could not be read (harness-lock.sh status); try again when no run is active" ;;
esac
case "$NL$lock_out$NL" in
  *"${NL}reclaim=held${NL}"*) refuse run-active "a reclaim marker is set on the run lock (harness-lock.sh status)" ;;
esac

# ---- check 2: the declaration at the default branch's tip ------------------------------------

list_out="$("$BASE" list 2>/dev/null)"
list_rc=$?
[ "$list_rc" -ne 2 ] || env_error "integration-base.sh list reported a usage or environment error"
verdict="${list_out%%"$NL"*}"
case "$list_rc $verdict" in
  "0 integration=none"|"0 integration=declared") ;;
  "1 integration=malformed") refuse section-malformed "the 'Integration branches' section is malformed (${list_out#*"$NL"}); fix it first" ;;
  *) refuse section-unreadable "could not read the 'Integration branches' section (${list_out//"$NL"/ })" ;;
esac
default_branch="" file="" fence_end="" maps="" map_count=0
while IFS= read -r line; do
  case "$line" in
    default-branch=*) default_branch="${line#default-branch=}" ;;
    tip=*) tip="${line#tip=}" ;;
    file=*) file="${line#file=}" ;;
    fence-end=*) fence_end="${line#fence-end=}" ;;
    "map: "*)
      entry="${line#map: }"
      [ "${entry#* }" != "$title" ] || refuse title-declared "the section already lists the milestone title '$title'"
      [ "${entry%% *}" != "$branch" ] || refuse branch-declared "the section already lists the branch $branch"
      maps="$maps$line$NL"
      map_count=$((map_count + 1))
      ;;
  esac
done <<<"$list_out"
[ -n "$default_branch" ] && is_sha "$tip" || refuse section-unreadable "integration-base.sh list named no default branch and tip"
[ -n "$file" ] || refuse no-contract-file "the default branch has no CLAUDE.md to hold the section"

# ---- check 3: the milestone is open ----------------------------------------------------------

nwo="" milestones=""
retry_read attempt_name && retry_read attempt_milestones || refuse milestones-unreadable "could not read the open milestones"
printf '%s' "$milestones" | jq -e --arg title "$title" 'any(.[]; .title == $title)' >/dev/null 2>&1 \
  || refuse milestone-not-open "no open milestone is titled exactly '$title'"

# ---- check 4: the integration branch ---------------------------------------------------------

remote_sha=""
retry_read attempt_remote_sha "$branch" || refuse branch-unreadable "could not ask origin about $branch"
if [ -n "$remote_sha" ]; then
  git merge-base --is-ancestor "$remote_sha" "$tip" 2>/dev/null \
    || refuse branch-has-commits "$branch is on origin with commits that $default_branch does not have"
  branch_state=exists
fi

# ---- the edit --------------------------------------------------------------------------------

tree_line="$(git --literal-pathspecs ls-tree "$tip" -- "$file" 2>/dev/null)"
mode="${tree_line%% *}"
blob="${tree_line#* blob }"
blob="${blob%%[[:space:]]*}"
case "$mode" in
  100644|100755) ;;
  *) refuse no-contract-file "$file is not a file at $default_branch's tip" ;;
esac
git cat-file blob "$blob" > "$work/old" 2>/dev/null || refuse section-unreadable "could not read $file"

eol=""
first=""
IFS= read -r first < "$work/old" || true
case "$first" in *"$CR") eol="$CR" ;; esac
entry_line="milestone: $title = $branch"

expected="declared $((map_count + 1))$NL${maps}map: $branch $title"
# accepted FILE — integration-base.sh --check reads exactly the old entries plus the new one.
accepted() {
  local out
  out="$("$BASE" --check "$1" 2>/dev/null)" || return 1
  [ "$out" = "$expected" ]
}

section_block() {
  local line
  for line in '## Integration branches' '' 'Each milestone listed here is built on its integration branch, not the default branch.' '' '```' "$entry_line" '```'; do
    printf '%s%s\n' "$line" "$eol"
  done
}

# insert_before LINE_NUMBER — the old file with the new section in front of that line.
insert_before() {
  # BSD head refuses a count of 0, so a heading on line 1 takes nothing before it.
  [ "$1" -le 1 ] || head -n "$(($1 - 1))" "$work/old"
  section_block
  printf '%s\n' "$eol"
  tail -n "+$1" "$work/old"
}

placed=no
if [ -n "$fence_end" ]; then
  {
    head -n "$((fence_end - 1))" "$work/old"
    printf '%s%s\n' "$entry_line" "$eol"
    tail -n "+$fence_end" "$work/old"
  } > "$work/new"
  ! accepted "$work/new" || placed=yes
else
  # The end of the file: its last line is closed first, then one blank line.
  {
    cat "$work/old"
    if [ -s "$work/old" ]; then
      [ -z "$(tail -c 1 "$work/old")" ] || printf '%s\n' "$eol"
      printf '%s\n' "$eol"
    fi
    section_block
  } > "$work/new"
  ! accepted "$work/new" || placed=yes
  for nth in 2 1; do
    [ "$placed" = no ] || break
    at="$(awk -v want="$nth" '/^## / { n++; if (n == want) { print NR; exit } }' "$work/old" 2>/dev/null)"
    [ -n "$at" ] || continue
    insert_before "$at" > "$work/new"
    ! accepted "$work/new" || placed=yes
  done
fi
if [ "$placed" = no ]; then
  {
    echo "integration-setup.sh: could not place the entry in $file so that it reads back; add it by hand:"
    if [ -n "$fence_end" ]; then
      printf '%s\n' "$entry_line"
    else
      section_block | tr -d '\r'
    fi
  } >&2
  finish refused cannot-place-entry 1
fi
new_blob="$(git hash-object --no-filters "$work/new" 2>/dev/null)"
is_sha "$new_blob" || refuse commit-failed "could not hash the edited file"

# ---- check 5: the setup branch and an open pull request --------------------------------------

retry_read attempt_remote_sha "$setup_branch" || refuse branch-unreadable "could not ask origin about $setup_branch"
setup_sha="$remote_sha"
if [ -n "$setup_sha" ]; then
  retry_read attempt_fetch "$setup_branch" || refuse branch-unreadable "could not fetch $setup_branch"
  differs="$setup_branch is on origin and is not the one commit this command makes; delete it (or merge its pull request) and run this again"
  [ "$(git rev-list --count "$tip..$setup_sha" 2>/dev/null)" = "1" ] || refuse setup-branch-differs "$differs"
  parents="$(git rev-list --parents -n 1 "$setup_sha" 2>/dev/null)"
  parent="${parents#* }"
  is_sha "$parent" || refuse setup-branch-differs "$differs"
  changed="$(git diff-tree -r -z --no-renames --name-only "$parent" "$setup_sha" 2>/dev/null | tr '\000' '\n')"
  [ "$changed" = "$file" ] || refuse setup-branch-differs "$differs"
  setup_line="$(git --literal-pathspecs ls-tree "$setup_sha" -- "$file" 2>/dev/null)"
  case "$setup_line" in
    "$mode blob $new_blob"[[:space:]]*) ;;
    *) refuse setup-branch-differs "$differs" ;;
  esac
fi
changes=""
retry_read attempt_changes || refuse changes-unreadable "could not read the open pull requests"
# Only the pull request whose head is that branch AT the commit on origin counts: a fork's branch of
# the same name has another one.
open_url="$(printf '%s' "$changes" | jq -r --arg head "$setup_branch" --arg oid "$setup_sha" \
  '[ .[] | select($oid != "" and .headRefName == $head and .headRefOid == $oid) | .url | select(type == "string") ] | .[0] // ""' 2>/dev/null | tr -d '\r')"

# ---- the commit, built before the first push -------------------------------------------------

subject="chore: declare $branch as the integration branch of $title"
commit=""
if [ -z "$setup_sha" ]; then
  git hash-object -w --no-filters "$work/new" >/dev/null 2>&1 || refuse commit-failed "could not write the edited file"
  GIT_INDEX_FILE="$work/index" git read-tree "$tip" 2>/dev/null || refuse commit-failed "could not read the tree"
  printf '%s %s\t%s\000' "$mode" "$new_blob" "$file" \
    | GIT_INDEX_FILE="$work/index" git update-index -z --index-info 2>/dev/null || refuse commit-failed "could not add the edited file"
  tree="$(GIT_INDEX_FILE="$work/index" git write-tree 2>/dev/null)" || refuse commit-failed "could not write the tree"
  if ! git var GIT_AUTHOR_IDENT >/dev/null 2>&1 || ! git var GIT_COMMITTER_IDENT >/dev/null 2>&1; then
    export GIT_AUTHOR_NAME="integration-setup.sh" GIT_AUTHOR_EMAIL="integration-setup@localhost.invalid"
    export GIT_COMMITTER_NAME="integration-setup.sh" GIT_COMMITTER_EMAIL="integration-setup@localhost.invalid"
  fi
  commit="$(git commit-tree "$tree" -p "$tip" -m "$subject" 2>/dev/null)" || refuse commit-failed "could not make the commit"
  is_sha "$commit" || refuse commit-failed "could not make the commit"
fi

# ---- writes, none retried --------------------------------------------------------------------

# create_ref SHA BRANCH — a create-only push: the empty expected value refuses a ref that exists, so
# nothing is ever moved. $push_err is git's report.
create_ref() {
  push_err="$(GIT_TERMINAL_PROMPT=0 git push --no-follow-tags "--force-with-lease=refs/heads/$2:" origin "$1:refs/heads/$2" 2>&1 </dev/null)"
}

if [ -z "$branch_state" ]; then
  create_ref "$tip" "$branch" \
    || incomplete branch-push-failed "the push of $branch failed: $(first_line "$push_err"). If a rule of the repository restricts creating integration branches, a person can create $branch from $default_branch and run this again."
  branch_state=created
fi

if [ -n "$commit" ]; then
  create_ref "$commit" "$setup_branch" \
    || incomplete setup-branch-push-failed "the push of $setup_branch failed: $(first_line "$push_err")"
fi

if [ -n "$open_url" ]; then
  pr="$(printable "$open_url")"
  finish done already-open 0
fi

{
  printf 'Declares `%s` as the integration branch of the milestone "%s", in `%s`.\n\n' "$branch" "$title" "$file"
  printf 'A person must merge this pull request. Until then no run builds on that branch.\n'
} > "$work/body"
made="$("$FORGE" change create --title "$subject" --body-file "$work/body" --head "$setup_branch" --base "$default_branch" 2>"$work/create-err")" \
  || incomplete change-create-failed "the pull request from $setup_branch was not opened: $(first_line "$(cat "$work/create-err" 2>/dev/null)")"
while IFS= read -r line; do
  [ -z "${line%"$CR"}" ] || pr="$(printable "${line%"$CR"}")"
done <<<"$made"
[ -n "$pr" ] || incomplete change-create-failed "the forge named no pull request; look at the open pull requests before running this again"
finish done opened 0
