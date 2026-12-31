#!/usr/bin/env bash
#
# merge-floor.sh — the issue-cycle merge pass's mechanical hard floor for ONE pull request (#550),
# as a read-only, fail-closed script. skills/issue-cycle/SKILL.md step 3 calls it once per PR and
# keeps only what needs judgment: activation, the repo's own policy, the ledger cross-check, the
# content reviews, and merge guards (b)-(e).
#
# USAGE: merge-floor.sh <pr> [--allow-no-ci] [--dependabot] [--base integration/<name>]
#        (flags in any order; -h/--help)
#   <pr>           the pull request number, digits only.
#   --allow-no-ci  a PR whose head commit has no checks at all passes the CI check. Passed only when
#                  a declared "Merge autonomy policy" opts a no-CI repo in; this script never reads
#                  policy prose.
#   --dependabot   Dependabot mode: skips the harness-only checks (provenance, archive, binding,
#                  post-approval, lessons carve-out), refuses a claude/ head branch, and requires
#                  the PR's author to be Dependabot itself (the author check).
#   --base         the run's base branch (#761): an integration branch, by bin/integration-base.sh's
#                  grammar. Without it the run's base is the default branch. Not with --dependabot.
#
# EXIT CODES: 0 = floor=pass; 1 = floor=hold; 3 = floor=stop; 2 = usage/environment error (a bad
# argument; jq, git or the chosen backend's command, gh or glab, missing; not inside a git
# repository; no usable forge backend) with a stderr reason and no stdout.
# Any other status is a crash, and a crash is a hold.
#
# STDOUT, printed once at the end (line 1 is always the verdict):
#   floor=pass|hold|stop
#   fail=<check> <reason>      one line per failed check, in check order; none on a pass
#   evidence, in this fixed order, each line only when its value was obtained: pr=, mode=,
#     head-branch=, pr-author=, issue=, default-branch=, run-base= (only with --base), base-ref=,
#     base-tip= (the run's base's tip), head-oid=, merge-state=,
#     ancestry-rc=, ci=, check| <name,state,bucket as a JSON array>, verifier-line=, archive-url=,
#     approved-at=, approved-by=, the governance:/changed: lines governance-paths.sh printed,
#     governance=<none|lessons-only|hold>, lessons-files=, added| <LESSONS.md added line>,
#     red-main=<none|this-issue|open>, red-main-ignored=<issue numbers> (both absent with --base),
#     stop-check=install-fault exit=<rc>
# A pass needs no fail= line AND every check its mode requires recorded a pass, so a skipped or
# forgotten check can never read as a pass. Untrusted text appears only behind a fixed prefix, and
# is cleaned per line type: fail=, governance:, changed: and the key= evidence lines that carry it
# (head-branch=, pr-author=, verifier-line=, approved-by=, ...) have every control character, TAB included,
# replaced by "?"; a check| line is one JSON array, so the controls are JSON-escaped; an added| line
# has every control character except TAB replaced by "?". The governance-paths.sh verdict line is
# never echoed, only re-emitted as governance=. Untrusted values reach jq only through --arg, never
# spliced into program text; nothing is eval'd.
# floor=stop (exit 3) prints harness-stop.sh's stdout verbatim after line 1 and nothing else.
#
# CHECKS, in this order. A check whose prerequisite failed is skipped (the prerequisite's own fail=
# line is the reason); every independent check still runs, so one run reports every hold.
#   stop           harness-stop.sh first, before the forge backend check and any forge or git remote
#                  read. Exit 0 passes; exit 2 or 127 (an install fault) passes and adds
#                  stop-check=install-fault; any other status (3, 4, 126, ...) is floor=stop.
#                  harness-stop.sh retries its own query. Then the backend check: an unusable backend
#                  exits 2 (no stdout), before any query. (forge.sh backend also runs before the
#                  tool checks, to name the command they look for: gh or glab, or neither when no
#                  backend is usable.)
#   default branch forge.sh repo info --json defaultBranchRef (retried)            fail=read
#   fetch          git fetch origin, then git fetch origin of
#                  +refs/heads/integration/*:refs/remotes/origin/integration/* (one retried
#                  attempt; never fetches pull refs)                                fail=fetch
#   rail           git rev-parse refs/remotes/origin/<default>^{commit}, and with --base the same
#                  for <base> -> base-tip= is the run's base's tip                  fail=rail
#   PR read        one forge.sh change view (retried): head branch/OID, base, body, merge state, author
#                                                                                   fail=read
#   branch         the head branch is claude/<n>-<rest>, <rest> only [A-Za-z0-9._/-] with no "..",
#                  "//" or "/." and no trailing "/", "." or ".lock" (valid_branch, the same rule
#                  changelog-merge.sh applies), so a head-branch= value is always safe to paste into
#                  a shell line (<n> never taken from body prose)                   fail=branch
#   author         Dependabot mode only: the PR author is Dependabot (is_bot, login app/dependabot or
#                  dependabot[bot]). Harness mode binds the author inside the archive check
#                                                                                   fail=author
#   provenance     the PR body carries the verifier's outcome=pass status line for issue <n> and
#                  not an outcome=fail one                                         fail=provenance
#   archive        the newest verifier-verdict comment keyed to this head branch AND posted by this
#                  PR's own author with a trusted authorAssociation (TRUSTED_ASSOCIATIONS) exists,
#                  its status line starts as expected, and the PR body contains it (retried read).
#                  A verdict comment from anyone else is ignored, never matched    fail=archive
#   binding        find-implementation-work.sh --issue <n> (retried): covers_plan is true and the PR
#                  body contains a binding line of an approved_at_history entry, newest first
#                                                                                   fail=binding
#   post-approval  every trusted_post_plan entry is covered_by_approval == true, read from the same
#                  final discovery run as binding                                   fail=post-approval
#   ci             forge.sh change checks <pr> --json name,state,bucket (retried): fail/cancel is
#                  failing; else pending; else green iff every bucket is pass or skipping and at
#                  least one is pass; any other bucket value, or all-skipped, holds. A stdout of
#                  exactly `none` is no-checks: a hold unless --allow-no-ci          fail=ci
#   ancestry       git merge-base --is-ancestor <base-tip> <head-oid>; any non-zero exit holds, and
#                  ancestry-rc= records which                                       fail=behind
#   merge-state    mergeStateStatus DIRTY or BLOCKED holds                          fail=merge-state
#   governance     governance-paths.sh <base-tip> <head-oid> (not retried)          fail=governance
#   lessons-files  harness mode, governance=lessons-only: the PR file list is a LESSONS.md append
#   lessons-eof    ... and its diff is an end-of-file append with no "<!--"  fail=lessons-files/-eof
#   base           three things, each its own fail=base line: the PR's base branch is the run's
#                  base; in harness mode integration-base.sh for-issues <n>, read at the default
#                  branch's tip, gives "none" (with no --base) or the run's base for the issue, and
#                  any other answer holds; and, for every origin/integration/* ref but the run's
#                  base, each commit of git merge-base --all <head> <ref> is an ancestor of
#                  base-tip (a git error holds)                                     fail=base
#   red-main       (#788) no open red-main issue by a trusted author stands in the way: forge.sh
#                  issue list --direct --label red-main, then forge.sh issue authors only when that
#                  list is not empty (one retried attempt; a listed number the authors answer does
#                  not name fails it, fail=read). It passes when no listed issue has a trusted
#                  author (red-main=none) or when the PR's own issue <n> is one of those that have
#                  (red-main=this-issue); otherwise every PR holds, a Dependabot one and one whose
#                  <n> is unknown included (red-main=open). A listed issue by anyone else holds
#                  nothing and is named on red-main-ignored=. With --base it passes with no call:
#                  a red-main issue is about the default branch                    fail=red-main
# The skill still reviews what a script cannot decide: the changed: paths on governance=none, the
# added| lines of a lessons carve-out, the ledger cross-check, and the repo's policy.
#
# RETRY RULE: each read marked "retried" is attempted at most twice with one sleep 30 between. An
# attempt is its call or calls PLUS their shape validation; a failed attempt's output is discarded, so every
# value comes from one attempt. A determinate answer (CI pending, failing or no checks,
# covers_plan false, no archive, an archive mismatch) is read once and never retried. Not retried:
# harness-stop.sh, git rev-parse, git for-each-ref, git merge-base, governance-paths.sh,
# integration-base.sh (which retries its own issue read), and the two lessons reads.
#
# TRUST (#788): the red-main label counts only on an issue whose author association is in
# TRUSTED_ASSOCIATIONS. The label is read whatever the "Post-merge CI" section says, and nothing
# checks who added it.
#
# TRUST (v3.7.1): a verdict comment counts only when its author is the PR's own author and its
# authorAssociation is OWNER, MEMBER or COLLABORATOR. The implementer opens the PR and archives the
# verdict from one gh identity in one run, so both always match on the standard flow; an outside
# commenter's comment (CONTRIBUTOR, NONE, ...) or a trusted user's verdict on someone else's PR
# releases nothing. The PR author is therefore a trusted account whenever archive passes.
#
# READ-ONLY: the only forge reads (through forge.sh) are change view, change checks, issue view,
# issue list, issue authors and repo info; the only git calls of its own are rev-parse, the two fetches above (remote-tracking
# updates), for-each-ref, merge-base (--is-ancestor and --all) and diff. It writes no file and never
# merges or edits a label or comment: the merge stays the model-issued, head-pinned call in the
# skill's guard (b), gated by the human's deny.
#
# SIBLINGS (harness-stop.sh, find-implementation-work.sh, governance-paths.sh, integration-base.sh,
# forge.sh) are resolved from this script's own directory only, never by PATH lookup, so a planted
# copy earlier on PATH cannot forge a pass.
#
# WALL CLOCK: worst case is about nine 30-second backoffs (default branch, fetch, PR read, archive,
# discovery, checks, integration-base.sh's issue read, the red-main read, plus harness-stop.sh's
# own), longer than a default Bash timeout. A killed run is a hold in the skill, so this fails closed.
#
# HONEST LIMITS:
#   - No-checks is the contract value `none` that forge.sh change checks prints; the GitHub backend
#     (bin/forge-github.sh, NO_CHECKS_STEM) owns recognising gh's own wording. If gh rewords it, an
#     --allow-no-ci repo holds every PR: fail closed, and loud.
#   - The end-of-file check leaves GIT_DIFF_OPTS alone. A width-0 value renders no leading context
#     line, so even a genuine append holds.
#   - A fork PR reusing a harness branch name is held only because git fetch origin does not fetch
#     fork commits, so the ancestry check errors. Neither fetch above may take pull refs.
#   - The foreign-commit check sees the integration branches origin has, plus any remote-tracking ref
#     left for a deleted one (nothing is pruned), so it can hold on a stale ref: fail closed.
#   - A PR opened by one account and verified (verdict archived) by another holds on archive, by
#     design: re-run the verifier from the PR author's account, or merge by hand.
#   - A label list can trail a label edit by several seconds, so the red-main hold can miss a label
#     added moments earlier, and can last moments after the fix issue closes or loses the label.
#   - The red-main list is cut at 100 open issues before authors are checked; one beyond the cut is
#     not seen. Where an issue form sets red-main, outsiders who open enough such issues can push a
#     maintainer's issue out of the list, which lifts the hold.
#   - Dependabot is recognised by the login gh prints for it (app/dependabot, or the REST spelling
#     dependabot[bot]) with is_bot true. If gh changes that spelling, every Dependabot PR holds on
#     fail=author: fail closed, and loud.
set -uo pipefail
export LC_ALL=C

RETRY_SLEEP=30
# The authorAssociation values the archive and red-main checks trust — the same set as the two
# discovery scripts and cleanup-after-merge.sh (gate assertion 4.26 pins all four together).
TRUSTED_ASSOCIATIONS="OWNER MEMBER COLLABORATOR"
# RED_MAIN_LABEL (#788) — the label of an issue about a failed push run on the default branch.
RED_MAIN_LABEL="red-main"
# The jq programs below are single-quoted one-liners so dev/selfcheck.sh can extract and run them
# offline (assertions 5.5-5.9, 5.15). Untrusted values arrive as --arg n/outcome/branch/author/needle
# and --argjson listed.
PROVENANCE_JQ='(.body // "") | contains("<!-- harness-status: stage=verifier issue=" + $n + " outcome=" + $outcome + " ")'
ARCHIVE_JQ='[.comments[] | select((.body | contains("<!-- verifier-verdict -->")) and (.body | contains("<!-- verifier-verdict-branch: " + $branch + " -->")) and ($author != "") and ((.author.login // "") == $author) and (((.authorAssociation // "") | ascii_upcase) as $a | ($trusted | split(" ") | index($a)) != null))] | sort_by(.createdAt) | last | ((.url // "none"), ((.body // "") | split("\n") | map(select(startswith("<!-- harness-status:"))) | last // "none"))'
BODY_CONTAINS_JQ='(.body // "") | contains($needle)'
LESSONS_FILES_JQ='[.files[] | select(.path | ascii_downcase | startswith(".claude/"))] as $c | if (.files | length) != .changedFiles then "incomplete" elif ([.files[] | select(.changeType == "RENAMED")] | length) > 0 then "renamed" elif ($c | length) != 1 or $c[0].path != ".claude/LESSONS.md" then "not-lessons-only" elif (["ADDED","MODIFIED"] | index($c[0].changeType)) == null or $c[0].deletions != 0 or $c[0].additions < 1 then "not-add-only" elif $c[0].additions > 40 then "too-large" else "lessons-append" end'
CI_JQ='if type != "array" or length == 0 or any(.[]; type != "object") then "invalid" else (map(.bucket)) as $b | if any($b[]; . == "fail" or . == "cancel") then "failing" elif any($b[]; . == "pending") then "pending" elif all($b[]; . == "pass" or . == "skipping") then (if any($b[]; . == "pass") then "green" else "skipped" end) else "failing" end end'
# RED_LIST_JQ reads the red-main list (with -s, so an empty or doubled answer fails like a
# non-array) into its issue numbers. RED_SPLIT_JQ reads the issue authors lines (with -R -s) and
# prints the listed numbers with a trusted author on one line, then the others on the next.
RED_LIST_JQ='if length == 1 and (.[0] | type) == "array" and all(.[0][]; type == "object" and (.number | type) == "number") then [.[0][].number] else error("not a list of issues") end'
RED_SPLIT_JQ='(split("\n") | map(rtrimstr("\r") | split(" ") | select(length >= 3)) | map({key: .[0], value: (.[1] | ascii_upcase)}) | from_entries) as $role | ($trusted | split(" ")) as $ok | if any($listed[]; $role[tostring] == null) then error("an issue without an author") else . end | ([$listed[] | select($role[tostring] as $r | ($ok | index($r)) != null) | tostring] | join(" ")), ([$listed[] | select($role[tostring] as $r | ($ok | index($r)) == null) | tostring] | join(" "))'
POST_APPROVAL_JQ='.plan_selection[0].trusted_post_plan[] | select(.covered_by_approval != true) | (if (.url | type) == "string" and (.url | length) > 0 then .url else (((.author // "unknown") | tostring) + " " + ((.createdAt // "unknown") | tostring)) end)'

script_dir="$(cd "$(dirname "$0")" && pwd)"
[ -n "$script_dir" ] || { echo "merge-floor.sh: could not resolve its own directory" >&2; exit 2; }
# FORGE — every read from the code forge goes through bin/forge.sh (ADR 0003), resolved from THIS
# script's own directory only, never from PATH.
FORGE="$script_dir/forge.sh"
usage_line="usage: merge-floor.sh <pr> [--allow-no-ci] [--dependabot] [--base integration/<name>]"
# The integration branches' remote-tracking refs, fetched beside the plain fetch so a single-branch
# clone has them too. A wildcard that matches no branch on origin fetches nothing and succeeds.
INTEGRATION_REFSPEC='+refs/heads/integration/*:refs/remotes/origin/integration/*'
# bin/integration-base.sh's branch grammar.
INTEGRATION_RE='^integration/[A-Za-z0-9][A-Za-z0-9._-]*$'

die_usage() {
  echo "merge-floor.sh: $1" >&2
  echo "$usage_line" >&2
  exit 2
}

valid_integration_branch() {
  [ "${#1}" -le 100 ] || return 1
  [[ "$1" =~ $INTEGRATION_RE ]] || return 1
  case "$1" in
    *..*|*.|*.lock) return 1 ;;
  esac
  return 0
}

pr=""
allow_no_ci=false
dependabot=false
base_arg=""
have_base=false
while [ "$#" -gt 0 ]; do
  case "$1" in
    -h|--help)
      echo "$usage_line"
      echo "Read-only merge floor for one PR. Exit 0 = floor=pass, 1 = floor=hold, 3 = floor=stop,"
      echo "2 = usage/environment error. See this script's header for the checks and the output."
      exit 0
      ;;
    --allow-no-ci) allow_no_ci=true ;;
    --dependabot) dependabot=true ;;
    --base)
      [ "$#" -ge 2 ] || die_usage "--base needs a branch name"
      $have_base && die_usage "--base given more than once"
      valid_integration_branch "$2" || die_usage "--base must be integration/<name>"
      base_arg="$2"
      have_base=true
      shift
      ;;
    -*) die_usage "unknown option: $1" ;;
    *)
      [ -z "$pr" ] || die_usage "more than one pull request number"
      pr="$1"
      ;;
  esac
  shift
done
case "$pr" in
  '') die_usage "missing pull request number" ;;
  *[!0-9]*) die_usage "pull request number must be digits only, got '$pr'" ;;
esac
if $have_base && $dependabot; then die_usage "--base cannot be combined with --dependabot"; fi

# The command the chosen backend needs, as forge.sh backend names it. With no usable backend none
# is asked for: the check after the stop block ends the run.
case "$("$FORGE" backend 2>/dev/null)" in
  github) forge_cli="gh" ;;
  gitlab) forge_cli="glab" ;;
  *) forge_cli="" ;;
esac
for tool in jq ${forge_cli:+"$forge_cli"} git; do
  command -v "$tool" >/dev/null 2>&1 || { echo "merge-floor.sh: $tool not found on PATH" >&2; exit 2; }
done
toplevel="$(git rev-parse --show-toplevel 2>/dev/null)"
[ -n "$toplevel" ] || { echo "merge-floor.sh: not inside a git repository" >&2; exit 2; }
cd "$toplevel" 2>/dev/null || { echo "merge-floor.sh: could not cd to the repo toplevel: $toplevel" >&2; exit 2; }

# ---- helpers -------------------------------------------------------------------------------------

FAILS=""
PASSED=" "
add_fail() { FAILS="${FAILS}fail=$1 $2"$'\n'; }
add_pass() { PASSED="${PASSED}$1 "; }
has_passed() { case "$PASSED" in *" $1 "*) return 0 ;; esac; return 1; }

# c VALUE — VALUE with every control character (newline and CR included) replaced by "?", so an
# untrusted value cannot start a line of its own.
c() { printf '%s' "$1" | tr '[:cntrl:]' '?'; }

is_hex() {
  case "$1" in *[!0-9a-f]*) return 1 ;; esac
  case "${#1}" in 40|64) return 0 ;; esac
  return 1
}

# valid_branch S — `claude/<digits>-<rest>`, <rest> only [A-Za-z0-9._/-], no `..`, `//` or `/.`, and
# not ending in `/`, `.` or `.lock`. A copy of bin/changelog-merge.sh's own valid_branch: the floor
# applies it so a branch that rule refuses never reaches a pass, and never reaches the changelog
# route's shell lines either (skills/issue-cycle/references/serial-train.md).
valid_branch() {
  local b digits after rest
  case "$1" in
    claude/*) b="${1#claude/}" ;;
    *) return 1 ;;
  esac
  digits="${b%%[!0-9]*}"
  [ -n "$digits" ] || return 1
  after="${b#"$digits"}"
  case "$after" in
    -?*) rest="${after#-}" ;;
    *) return 1 ;;
  esac
  case "$rest" in
    *[!A-Za-z0-9._/-]*) return 1 ;;
    *..*|*//*|*/.*|*.lock/*|*/|*.|*.lock) return 1 ;;
  esac
  return 0
}

# retry_read ATTEMPT_FN — the attempt (the call plus its shape validation) returns 0 on success and
# sets its result variables only then; on failure it sets ATTEMPT_ERR to a fixed phrase. One retry
# after RETRY_SLEEP seconds.
ATTEMPT_ERR=""
retry_read() {
  ATTEMPT_ERR=""
  "$1" && return 0
  sleep "$RETRY_SLEEP" || true
  ATTEMPT_ERR=""
  "$1"
}

attempt_default() {
  local out name
  if ! out="$("$FORGE" repo info --json defaultBranchRef)"; then ATTEMPT_ERR="gh repo view failed"; return 1; fi
  name="$(printf '%s' "$out" | jq -r 'if (.defaultBranchRef.name | type) == "string" then .defaultBranchRef.name else "" end' 2>/dev/null | tr -d '\r')"
  case "$name" in
    ''|*[[:space:]]*|*[[:cntrl:]]*) ATTEMPT_ERR="no usable default branch name"; return 1 ;;
  esac
  default_branch="$name"
  return 0
}

attempt_fetch() {
  git fetch origin >/dev/null 2>&1 || { ATTEMPT_ERR="git fetch origin failed"; return 1; }
  git fetch origin "$INTEGRATION_REFSPEC" >/dev/null 2>&1 \
    || { ATTEMPT_ERR="git fetch of the integration branches failed"; return 1; }
  return 0
}

attempt_pr() {
  local out oid login
  if ! out="$("$FORGE" change view "$pr" --json headRefName,baseRefName,body,headRefOid,mergeStateStatus,author)"; then
    ATTEMPT_ERR="gh pr view failed"; return 1
  fi
  if ! printf '%s' "$out" | jq -e 'type == "object" and (.headRefName | type) == "string" and (.baseRefName | type) == "string" and (.mergeStateStatus | type) == "string" and ((.body | type) == "string" or .body == null) and (.headRefOid | type) == "string" and (.author | type) == "object" and (.author.login | type) == "string"' >/dev/null 2>&1; then
    ATTEMPT_ERR="unexpected response shape"; return 1
  fi
  login="$(printf '%s' "$out" | jq -r '.author.login' 2>/dev/null | tr -d '\r')"
  case "$login" in
    ''|*[[:space:]]*|*[[:cntrl:]]*) ATTEMPT_ERR="no usable PR author login"; return 1 ;;
  esac
  oid="$(printf '%s' "$out" | jq -r '.headRefOid' 2>/dev/null | tr -d '\r')"
  is_hex "$oid" || { ATTEMPT_ERR="headRefOid is not a 40- or 64-character hex id"; return 1; }
  pr_json="$out"
  head_oid="$oid"
  head_branch="$(printf '%s' "$out" | jq -r '.headRefName' | tr -d '\r')"
  base_ref="$(printf '%s' "$out" | jq -r '.baseRefName' | tr -d '\r')"
  merge_state="$(printf '%s' "$out" | jq -r '.mergeStateStatus' | tr -d '\r')"
  pr_author="$login"
  pr_author_bot="$(printf '%s' "$out" | jq -r 'if .author.is_bot == true then "true" else "false" end' 2>/dev/null | tr -d '\r')"
  return 0
}

attempt_archive() {
  local out res
  if ! out="$("$FORGE" issue view "$issue_n" --json comments)"; then ATTEMPT_ERR="gh issue view failed"; return 1; fi
  if ! printf '%s' "$out" | jq -e 'type == "object" and (.comments | type) == "array"' >/dev/null 2>&1; then
    ATTEMPT_ERR="unexpected response shape"; return 1
  fi
  if ! res="$(printf '%s' "$out" | jq -r --arg branch "$head_branch" --arg author "$pr_author" --arg trusted "$TRUSTED_ASSOCIATIONS" "$ARCHIVE_JQ" 2>/dev/null)"; then
    ATTEMPT_ERR="the archive program failed"; return 1
  fi
  res="$(printf '%s' "$res" | tr -d '\r')"
  if [ "$(printf '%s\n' "$res" | wc -l | tr -d ' ')" != "2" ]; then ATTEMPT_ERR="the archive program printed an unexpected shape"; return 1; fi
  archive_url="$(printf '%s\n' "$res" | sed -n '1p')"
  archive_line="$(printf '%s\n' "$res" | sed -n '2p')"
  return 0
}

# attempt_binding — impl_json keeps the LAST run's output whenever it carried plan_selection[0], so
# the binding and post-approval checks read one run; a pass needs covers_plan to be a boolean.
attempt_binding() {
  local out rc cov reason
  impl_json=""
  out="$("$script_dir/find-implementation-work.sh" --issue "$issue_n")"; rc=$?
  if [ "$rc" -ne 0 ]; then ATTEMPT_ERR="discovery exited $rc"; return 1; fi
  if ! printf '%s' "$out" | jq -e 'type == "object"' >/dev/null 2>&1; then ATTEMPT_ERR="discovery printed no JSON object"; return 1; fi
  if ! printf '%s' "$out" | jq -e '(.plan_selection | type) == "array" and (.plan_selection[0] | type) == "object"' >/dev/null 2>&1; then
    ATTEMPT_ERR="no plan_selection entry"; return 1
  fi
  impl_json="$out"
  cov="$(printf '%s' "$out" | jq -r '.plan_selection[0].approval.covers_plan | if type == "boolean" then tostring else "unknown" end' 2>/dev/null)"
  case "$cov" in
    true|false) impl_cov="$cov"; return 0 ;;
  esac
  reason="$(printf '%s' "$out" | jq -r '.plan_selection[0].approval.reason | if type == "string" then . else "" end' 2>/dev/null | tr -d '\r')"
  ATTEMPT_ERR="${reason:-covers_plan unknown}"
  return 1
}

# attempt_ci — success means the forge answered; ci_kind is green|pending|failing|skipped|none. A
# determinate answer is a success, so it is never retried. forge.sh prints exactly `none` for a
# change with no checks; any other non-zero status is an unread answer.
attempt_ci() {
  local out rc kind
  out="$("$FORGE" change checks "$pr" --json name,state,bucket 2>/dev/null)"; rc=$?
  out="$(printf '%s' "$out" | tr -d '\r')"
  if [ "$rc" -ne 0 ]; then
    ATTEMPT_ERR="gh pr checks exited $rc"; return 1
  fi
  if [ "$out" = "none" ]; then
    ci_kind="none"; ci_lines=""; return 0
  fi
  kind="$(printf '%s' "$out" | jq -r "$CI_JQ" 2>/dev/null)"
  case "$kind" in
    green|pending|failing|skipped)
      ci_kind="$kind"
      ci_lines="$(printf '%s' "$out" | jq -r '.[] | "check| " + ([.name, .state, .bucket] | @json)' 2>/dev/null)"
      return 0
      ;;
  esac
  ATTEMPT_ERR="gh pr checks printed no usable check list"; return 1
}

# attempt_red_main — the open red-main issues and, only when there are any, who opened each.
# Success sets red_trusted and red_untrusted, space-separated issue numbers.
attempt_red_main() {
  local out listed authors split
  if ! out="$("$FORGE" issue list --direct --state open --label "$RED_MAIN_LABEL" --json number --limit 100)"; then
    ATTEMPT_ERR="gh issue list failed"; return 1
  fi
  if ! listed="$(printf '%s' "$out" | jq -s -c "$RED_LIST_JQ" 2>/dev/null | tr -d '\r')"; then
    ATTEMPT_ERR="unexpected response shape"; return 1
  fi
  if [ "$listed" = "[]" ]; then
    red_trusted=""
    red_untrusted=""
    return 0
  fi
  if ! authors="$("$FORGE" issue authors)"; then ATTEMPT_ERR="the issue authors read failed"; return 1; fi
  if ! split="$(printf '%s\n' "$authors" | jq -R -s -r --argjson listed "$listed" --arg trusted "$TRUSTED_ASSOCIATIONS" "$RED_SPLIT_JQ" 2>/dev/null | tr -d '\r')"; then
    ATTEMPT_ERR="the issue authors answer does not name every red-main issue"; return 1
  fi
  red_trusted="$(printf '%s\n' "$split" | sed -n '1p')"
  red_untrusted="$(printf '%s\n' "$split" | sed -n '2p')"
  return 0
}

# issue_refs NUMBERS — "12 13" as "#12, #13".
issue_refs() {
  local out="" n
  for n in $1; do out="${out:+$out, }#$n"; done
  printf '%s' "$out"
}

# lessons_eof — the end-of-file check over the LESSONS.md diff, one awk state machine. Lines before
# the first @@ are headers, every later line is hunk body. Prints "ok" plus each added line as
# "added| <line>", or "fail <rule>"; the caller reads the first line.
lessons_eof() {
  local d rc
  d="$(git diff --no-color --no-ext-diff --no-textconv -U3 "$base_tip" "$head_oid" -- .claude/LESSONS.md)"; rc=$?
  if [ "$rc" -ne 0 ]; then printf 'fail git diff exited %s\n' "$rc"; return 0; fi
  printf '%s\n' "$d" | awk '
    function bail(msg) { bad = msg; exit 1 }
    BEGIN { inhunk = 0; newfile = 0; lead = 0; plus = 0; seenplus = 0; after = 0; bad = "" }
    !inhunk {
      if ($0 ~ /^@@ /) {
        if ($0 !~ /^@@ -[0-9]+(,[0-9]+)? [+][0-9]+(,[0-9]+)? @@/) bail("malformed hunk header")
        o = $2; n = $3; sub(/^-/, "", o); sub(/^[+]/, "", n)
        k = split(o, op, ","); a = op[1] + 0; b = (k > 1) ? op[2] + 0 : 1
        k = split(n, np, ","); cc = np[1] + 0; d = (k > 1) ? np[2] + 0 : 1
        inhunk = 1; next
      }
      if ($0 == "new file mode 100644") { newfile = 1; next }
      if ($0 ~ /^new file mode /) bail("new file mode other than 100644")
      if ($0 ~ /^(old mode|new mode|deleted file mode) /) bail("mode change or deletion")
      if ($0 ~ /^index / && $NF == "120000") bail("symlink")
      next
    }
    {
      if ($0 ~ /^\\/) next
      ch = substr($0, 1, 1)
      if ($0 == "" || ch == " ") {
        if (newfile) bail("context line in a new-file hunk")
        if (seenplus) after++; else lead++
        next
      }
      if (ch == "+") {
        plus++; seenplus = 1; after = 0
        if (index($0, "<!--") > 0) bail("an added line contains <!--")
        added[plus] = "added| " substr($0, 2)
        next
      }
      if (ch == "-") bail("a removed line")
      bail("an unexpected line in the hunk")
    }
    END {
      if (bad == "") {
        if (!inhunk) bad = "no hunk"
        else if (plus == 0) bad = "no added line"
        else if (newfile) {
          if (!(a == 0 && b == 0 && cc == 1 && d == plus)) bad = "new-file hunk header does not match the added lines"
        } else if (lead < 1) bad = "no context line before the first added line"
        else if (after > 0) bad = "context line after the last added line"
        else if (b != lead) bad = "hunk old count does not match the leading context"
        else if (d != b + plus) bad = "hunk new count does not match the added lines"
      }
      if (bad != "") { print "fail " bad; exit 0 }
      print "ok"
      for (i = 1; i <= plus; i++) print added[i]
    }'
}

# declared_base_check — harness mode: the base branch bin/integration-base.sh gives the issue must
# be the run's. It reads the section at the default branch's tip, by sha, with no fetch of its own.
# Returns 1 with a fail=base line added.
declared_base_check() {
  local out rc verdict reason mapped
  out="$("$script_dir/integration-base.sh" for-issues "$issue_n" --at "$default_branch" "$default_tip")"; rc=$?
  verdict="$(printf '%s\n' "$out" | sed -n '1p')"
  case "$rc $verdict" in
    "0 integration=none"|"0 integration=declared") ;;
    *)
      reason="$(printf '%s\n' "$out" | sed -n 's/^reason=//p' | sed -n '1p')"
      add_fail base "the base declared for issue $issue_n could not be established: integration-base.sh answered $(c "${verdict:-nothing}")${reason:+ reason=$(c "$reason")} (exit $rc)"
      return 1
      ;;
  esac
  # With no section every issue is on the default branch.
  if [ "$verdict" = "integration=none" ] && ! $have_base; then return 0; fi
  mapped="$(printf '%s\n' "$out" | sed -n "s/^issue: $issue_n //p" | sed -n '1p')"
  [ "$mapped" != "$run_base" ] || return 0
  add_fail base "issue $issue_n is on base branch $(c "${mapped:-unknown}"), not the run's base branch $(c "$run_base")"
  return 1
}

# foreign_commit_check — the head carries no commit of another origin/integration/* branch that the
# run's base does not already hold, so unfinished work cannot reach another base through a changed
# milestone or a removed declaration. It goes by the branch prefix and needs no declaration. A branch
# with no commit in common with the head (merge-base exit 1) carries nothing into it. Returns 1 with
# a fail=base line added; any git error holds.
foreign_commit_check() {
  local refs ref name shared m rc held=0
  if ! refs="$(git for-each-ref --format='%(refname)' refs/remotes/origin/integration/)"; then
    add_fail base "could not list the origin/integration/* branches"
    return 1
  fi
  while IFS= read -r ref; do
    [ -n "$ref" ] || continue
    [ "$ref" != "refs/remotes/origin/$run_base" ] || continue
    name="${ref#refs/remotes/}"
    shared="$(git merge-base --all "$head_oid" "$ref" 2>/dev/null)"; rc=$?
    if [ "$rc" -eq 1 ] && [ -z "$shared" ]; then continue; fi
    if [ "$rc" -ne 0 ]; then
      add_fail base "could not compare the head with $(c "$name") (git merge-base exit $rc)"
      held=1
      continue
    fi
    while IFS= read -r m; do
      [ -n "$m" ] || continue
      git merge-base --is-ancestor "$m" "$base_tip" >/dev/null 2>&1; rc=$?
      [ "$rc" -ne 0 ] || continue
      if [ "$rc" -eq 1 ]; then
        add_fail base "the head carries commits of $(c "$name") that are not on $(c "$run_base")"
      else
        add_fail base "could not compare the head with $(c "$name") (git merge-base exit $rc)"
      fi
      held=1
      break
    done <<<"$shared"
  done <<<"$refs"
  return "$held"
}

# ---- 1. stop -------------------------------------------------------------------------------------

stop_check=""
stop_out="$("$script_dir/harness-stop.sh")"; stop_rc=$?
case "$stop_rc" in
  0) add_pass stop ;;
  2|127) add_pass stop; stop_check="install-fault exit=$stop_rc" ;;
  *)
    printf 'floor=stop\n'
    [ -z "$stop_out" ] || printf '%s\n' "$stop_out"
    exit 3
    ;;
esac

# The forge backend is checked once, after the stop check (a set stop switch still reads as
# floor=stop) and before the first query, so an unusable backend ends the run with forge.sh's own
# message instead of being absorbed by the retry blocks below and reported as a failed read.
if ! "$FORGE" backend >/dev/null; then
  echo "merge-floor.sh: no usable forge backend — see the forge.sh message above; nothing was queried" >&2
  exit 2
fi

# ---- 2-5. default branch, fetch, rail, PR read ---------------------------------------------------

default_branch=""
default_ok=false
if retry_read attempt_default; then
  default_ok=true
else
  add_fail read "default-branch: could not read the default branch after one retry ($ATTEMPT_ERR)"
fi

run_base="${base_arg:-$default_branch}"

fetch_ok=false
if retry_read attempt_fetch; then
  fetch_ok=true
  add_pass fetch
else
  add_fail fetch "could not fetch origin — not comparing against a stale ${run_base:-default branch} tip"
fi

# default_tip is where the integration section is read; base_tip is the run's base's, the same
# commit without --base.
default_tip=""
base_tip=""
rail_ok=false
if $default_ok && $fetch_ok; then
  # The full ref name: given the short origin/<default>, git takes a tag or a local branch of that
  # name before the remote-tracking branch.
  default_tip="$(git rev-parse --verify --quiet "refs/remotes/origin/$default_branch^{commit}" 2>/dev/null)" || default_tip=""
  is_hex "$default_tip" || default_tip=""
  if $have_base; then
    base_tip="$(git rev-parse --verify --quiet "refs/remotes/origin/$base_arg^{commit}" 2>/dev/null)" || base_tip=""
  else
    base_tip="$default_tip"
  fi
  if is_hex "$base_tip"; then
    rail_ok=true
    add_pass rail
  else
    base_tip=""
    add_fail rail "could not resolve origin/$(c "$run_base")"
  fi
fi

pr_json=""
head_oid=""
head_branch=""
base_ref=""
merge_state=""
pr_author=""
pr_author_bot=""
pr_ok=false
if retry_read attempt_pr; then
  pr_ok=true
else
  add_fail read "pr: could not read pull request #$pr after one retry ($ATTEMPT_ERR)"
fi

# ---- 6-10. branch, provenance, archive, binding, post-approval -----------------------------------

issue_n=""
harness_ok=false
if $pr_ok; then
  if $dependabot; then
    case "$head_branch" in
      claude/*) add_fail branch "--dependabot given for the claude/ head branch $(c "$head_branch") — not a Dependabot PR" ;;
      *) add_pass branch ;;
    esac
    case "$pr_author_bot $pr_author" in
      "true app/dependabot"|"true dependabot[bot]") add_pass author ;;
      *) add_fail author "PR author $(c "$pr_author") is not Dependabot — --dependabot releases Dependabot's own PRs only" ;;
    esac
  else
    n=""
    if valid_branch "$head_branch"; then
      rest="${head_branch#claude/}"
      n="${rest%%-*}"
    fi
    if [ -n "$n" ]; then
      issue_n="$n"
      harness_ok=true
      add_pass branch
    else
      add_fail branch "head branch $(c "$head_branch") is not claude/<n>-… — not a standard-flow PR"
    fi
  fi
fi

archive_url=""
archive_line=""
approved_at=""
approved_by=""
impl_json=""
impl_cov=""
if $harness_ok; then
  vp_pass="$(printf '%s' "$pr_json" | jq -r --arg n "$issue_n" --arg outcome pass "$PROVENANCE_JQ" 2>/dev/null | tr -d '\r')"
  vp_fail="$(printf '%s' "$pr_json" | jq -r --arg n "$issue_n" --arg outcome fail "$PROVENANCE_JQ" 2>/dev/null | tr -d '\r')"
  if [ "$vp_pass" != "true" ]; then
    add_fail provenance "PR body lacks the verifier's outcome=pass status line for issue $issue_n"
  elif [ "$vp_fail" != "false" ]; then
    add_fail provenance "PR body carries an outcome=fail verifier status line for issue $issue_n"
  else
    add_pass provenance
  fi

  if retry_read attempt_archive; then
    case "$archive_line" in
      "<!-- harness-status: stage=verifier issue=$issue_n outcome=pass "*)
        m="$(printf '%s' "$pr_json" | jq -r --arg needle "$archive_line" "$BODY_CONTAINS_JQ" 2>/dev/null | tr -d '\r')"
        if [ "$m" = "true" ]; then
          add_pass archive
        else
          add_fail archive "the PR body's verifier line does not match the verdict archived for head branch $(c "$head_branch")"
        fi
        ;;
      *)
        archive_url=""
        archive_line=""
        add_fail archive "no archived verifier verdict for head branch $(c "$head_branch") posted by the PR's author $(c "$pr_author") as OWNER, MEMBER or COLLABORATOR"
        ;;
    esac
  else
    add_fail read "archive: could not read the verifier-verdict archive for issue $issue_n after one retry ($ATTEMPT_ERR)"
  fi

  if retry_read attempt_binding; then
    if [ "$impl_cov" = "true" ]; then
      hist_n="$(printf '%s' "$impl_json" | jq -r '.plan_selection[0].approval.approved_at_history | if type == "array" then length else 0 end' 2>/dev/null)"
      case "$hist_n" in ''|*[!0-9]*) hist_n=0 ;; esac
      i=0
      matched=false
      while [ "$i" -lt "$hist_n" ]; do
        bl="$(printf '%s' "$impl_json" | jq -r --argjson i "$i" '.plan_selection[0].approval.approved_at_history[$i].binding_line | if type == "string" and length > 0 then . else "" end' 2>/dev/null)"
        if [ -n "$bl" ]; then
          m="$(printf '%s' "$pr_json" | jq -r --arg needle "$bl" "$BODY_CONTAINS_JQ" 2>/dev/null | tr -d '\r')"
          if [ "$m" = "true" ]; then
            approved_at="$(printf '%s' "$impl_json" | jq -r --argjson i "$i" '.plan_selection[0].approval.approved_at_history[$i].approved_at | if type == "string" then . else "" end' 2>/dev/null | tr -d '\r')"
            approved_by="$(printf '%s' "$impl_json" | jq -r --argjson i "$i" '.plan_selection[0].approval.approved_at_history[$i].approved_by | if type == "string" then . else "" end' 2>/dev/null | tr -d '\r')"
            matched=true
            break
          fi
        fi
        i=$((i + 1))
      done
      if $matched; then
        add_pass binding
      else
        add_fail binding "the PR body's binding line matches no plan-approved event for this plan — re-approve that plan to release it"
      fi
    else
      reason="$(printf '%s' "$impl_json" | jq -r '.plan_selection[0].approval.reason | if type == "string" then . else "" end' 2>/dev/null | tr -d '\r')"
      add_fail binding "plan binding: $(c "$reason")"
    fi
  else
    add_fail binding "plan binding unknown after one retry: $(c "$ATTEMPT_ERR")"
  fi

  if [ -n "$impl_json" ]; then
    if printf '%s' "$impl_json" | jq -e '(.plan_selection[0].trusted_post_plan | type) == "array"' >/dev/null 2>&1; then
      pa_out="$(printf '%s' "$impl_json" | jq -r "$POST_APPROVAL_JQ" 2>/dev/null)"; pa_rc=$?
      if [ "$pa_rc" -ne 0 ]; then
        add_fail post-approval "trusted_post_plan could not be read — not confirming the post-approval comments are covered"
      elif [ -z "$pa_out" ]; then
        add_pass post-approval
      else
        while IFS= read -r pa_line; do
          add_fail post-approval "post-approval comment not covered by the approval: $(c "$pa_line")"
        done <<<"$pa_out"
      fi
    else
      add_fail post-approval "trusted_post_plan is not a list — not confirming the post-approval comments are covered"
    fi
  fi
fi

# ---- 11. ci --------------------------------------------------------------------------------------

ci_kind=""
ci_lines=""
ci_ev=""
if retry_read attempt_ci; then
  case "$ci_kind" in
    green) add_pass ci; ci_ev="green" ;;
    pending) add_fail ci "CI pending on the head commit"; ci_ev="pending" ;;
    failing) add_fail ci "CI failing on the head commit"; ci_ev="failing" ;;
    skipped) add_fail ci "no check passed on the head commit — every check was skipped"; ci_ev="skipped" ;;
    none)
      if $allow_no_ci; then
        add_pass ci
        ci_ev="none-allowed"
      else
        add_fail ci "no checks configured — not green without an explicit no-CI opt-in"
        ci_ev="none"
      fi
      ;;
  esac
else
  add_fail read "checks: could not read the CI result after one retry ($ATTEMPT_ERR)"
fi

# ---- 12-13. ancestry, merge-state, governance ----------------------------------------------------

ancestry_rc=""
gov_lines=""
governance=""
if $rail_ok && $pr_ok; then
  anc_err="$(git merge-base --is-ancestor "$base_tip" "$head_oid" 2>&1)"; ancestry_rc=$?
  if [ "$ancestry_rc" -eq 0 ]; then
    add_pass ancestry
  else
    msg="PR is behind $(c "$run_base") at $(printf '%s' "$base_tip" | cut -c1-12) — update the branch and let CI re-run"
    if [ "$ancestry_rc" -ne 1 ]; then
      msg="$msg; git: $(c "$(printf '%s\n' "$anc_err" | sed -n '1p')")"
    fi
    add_fail behind "$msg"
  fi

  case "$merge_state" in
    DIRTY|BLOCKED) add_fail merge-state "mergeStateStatus is $merge_state" ;;
    *) add_pass merge-state ;;
  esac

  gov_out="$("$script_dir/governance-paths.sh" "$base_tip" "$head_oid" 2>&1)"; gov_rc=$?
  gov_last="$(printf '%s\n' "$gov_out" | tail -n 1)"
  gov_token=""
  if [ "$gov_rc" -eq 0 ]; then
    case "$gov_last" in
      verdict=none) gov_token="none" ;;
      verdict=lessons-only) gov_token="lessons-only" ;;
      verdict=hold) gov_token="hold" ;;
    esac
  fi
  if [ -z "$gov_token" ]; then
    gov_msg=""
    while IFS= read -r gl; do
      case "$gl" in verdict=*) continue ;; esac
      gov_msg="$gl"
      break
    done <<<"$gov_out"
    add_fail governance "governance-paths.sh failed: $(c "$gov_msg")"
  else
    governance="$gov_token"
    gov_paths=""
    while IFS= read -r gl; do
      case "$gl" in
        "governance: "*) gov_lines="${gov_lines}$(c "$gl")"$'\n'; gov_paths="${gov_paths:+$gov_paths, }$(c "${gl#governance: }")" ;;
        "changed: "*) gov_lines="${gov_lines}$(c "$gl")"$'\n' ;;
      esac
    done <<<"$gov_out"
    case "$gov_token" in
      none) add_pass governance ;;
      hold) add_fail governance "governance path(s): $gov_paths" ;;
      lessons-only)
        if $dependabot; then
          add_fail governance ".claude/LESSONS.md — the lesson-append carve-out releases harness PRs only"
        else
          add_pass governance
        fi
        ;;
    esac
  fi
fi

# ---- 14-15. lessons carve-out reads (harness mode, governance=lessons-only) ----------------------

lessons_files_ev=""
added_lines=""
if [ "$governance" = "lessons-only" ] && $harness_ok; then
  lf_out="$("$FORGE" change view "$pr" --json changedFiles,files)"; lf_rc=$?
  lf_token=""
  if [ "$lf_rc" -eq 0 ]; then
    lf_token="$(printf '%s' "$lf_out" | jq -r "$LESSONS_FILES_JQ" 2>/dev/null | tr -d '\r')"
  fi
  if [ -z "$lf_token" ]; then
    add_fail lessons-files "could not read the PR file list"
  else
    lessons_files_ev="$(c "$lf_token")"
    if [ "$lf_token" = "lessons-append" ]; then
      add_pass lessons-files
      eof="$(lessons_eof)"
      eof_first="$(printf '%s\n' "$eof" | sed -n '1p')"
      if [ "$eof_first" = "ok" ]; then
        add_pass lessons-eof
        added_lines="$(printf '%s\n' "$eof" | sed -n '2,$p' | tr '\000-\010\013-\037\177' '?')"
      else
        add_fail lessons-eof "end-of-file check failed: $(c "${eof_first#fail }")"
      fi
    else
      add_fail lessons-files "$(c "$lf_token")"
    fi
  fi
fi

# ---- 16. base ------------------------------------------------------------------------------------

# Three bases agree: the run's, the PR's and the one declared for the issue. With an unresolved tip
# the rail has failed already, so the two checks that need one are skipped.
if $default_ok && $fetch_ok && $pr_ok; then
  base_held=false
  if [ "$base_ref" != "$run_base" ]; then
    base_held=true
    if $have_base; then
      add_fail base "base branch $(c "$base_ref") is not the run's base branch $(c "$run_base")"
    else
      add_fail base "base branch $(c "$base_ref") is not the default branch $(c "$default_branch")"
    fi
  fi
  if $harness_ok; then
    if [ -n "$default_tip" ]; then
      declared_base_check || base_held=true
    elif $have_base; then
      base_held=true
      add_fail base "could not resolve origin/$(c "$default_branch"), where the integration branches are declared"
    fi
  fi
  if $rail_ok; then
    foreign_commit_check || base_held=true
  fi
  if ! $base_held; then
    add_pass base
  fi
fi

# ---- 17. red-main --------------------------------------------------------------------------------

# It needs no other check's result: an unknown <n> (Dependabot, an unread PR) matches no issue.
red_main_ev=""
red_trusted=""
red_untrusted=""
if $have_base; then
  add_pass red-main
elif retry_read attempt_red_main; then
  if [ -z "$red_trusted" ]; then
    add_pass red-main
    red_main_ev="none"
  elif [ -n "$issue_n" ] && [[ " $red_trusted " == *" $issue_n "* ]]; then
    add_pass red-main
    red_main_ev="this-issue"
  else
    red_main_ev="open"
    add_fail red-main "red-main issue(s) open: $(issue_refs "$red_trusted") — only the PR that fixes one may merge; this clears when none is open with the $RED_MAIN_LABEL label"
  fi
else
  add_fail read "red-main: could not read the open red-main issues after one retry ($ATTEMPT_ERR)"
fi

# ---- verdict and output --------------------------------------------------------------------------

if $dependabot; then
  required="stop branch author ci fetch rail ancestry merge-state governance base red-main"
  mode="dependabot"
else
  required="stop branch provenance archive binding post-approval ci fetch rail ancestry merge-state governance base red-main"
  mode="harness"
  [ "$governance" = "lessons-only" ] && required="$required lessons-files lessons-eof"
fi
verdict="pass"
[ -z "$FAILS" ] || verdict="hold"
for req in $required; do
  has_passed "$req" || verdict="hold"
done

out="floor=$verdict"$'\n'"$FAILS"
ev() { [ -z "$2" ] || out="${out}$1=$2"$'\n'; }
ev pr "$pr"
ev mode "$mode"
ev head-branch "$(c "$head_branch")"
ev pr-author "$(c "$pr_author")"
ev issue "$issue_n"
ev default-branch "$(c "$default_branch")"
ev run-base "$base_arg"
ev base-ref "$(c "$base_ref")"
ev base-tip "$base_tip"
ev head-oid "$head_oid"
ev merge-state "$(c "$merge_state")"
ev ancestry-rc "$ancestry_rc"
ev ci "$ci_ev"
[ -z "$ci_lines" ] || out="${out}${ci_lines}"$'\n'
ev verifier-line "$(c "$archive_line")"
ev archive-url "$(c "$archive_url")"
ev approved-at "$(c "$approved_at")"
ev approved-by "$(c "$approved_by")"
[ -z "$gov_lines" ] || out="${out}${gov_lines}"
ev governance "$governance"
ev lessons-files "$lessons_files_ev"
[ -z "$added_lines" ] || out="${out}${added_lines}"$'\n'
ev red-main "$red_main_ev"
ev red-main-ignored "$(c "$(issue_refs "$red_untrusted")")"
ev stop-check "$stop_check"

printf '%s' "$out"
[ "$verdict" = "pass" ] && exit 0
exit 1
