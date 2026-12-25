#!/usr/bin/env bash
#
# gitlab-read.sh — the opt-in live suite for the GitLab read verbs (docs/reference/forge.md, "The
# GitLab mapping"). It runs bin/forge.sh against a real GitLab project that you can throw away: it
# creates two issues, a note and label events, then a branch holding a CI file with a push job and a
# merge request job, and a merge request from it. It checks each verb and what the fake glab in
# dev/planning-tests.sh assumes about the server, then deletes the issues (or closes them when it
# may not delete), tries to delete the labels it made, cancels the pipelines, and removes the merge
# request (or closes it) and the branch. It never runs in CI, and no CI step names it. No runner is
# needed. It also reads the labels, the project settings the doctor checks and the protected
# branches with the token; `repo protection` itself is checked only when the default branch has a
# protection rule of its own name.
#
# The merge request pipeline probe has NOT been run: no result of it is recorded anywhere. It prints
# the head pipeline's kind as one of branch, merge-request, merged-result, none or other. Merged
# results pipelines are a Premium feature, so a Free instance can only show branch, merge-request or
# none, and the merged results path stays unmeasured there.
#
# Usage:
#   TBF_LIVE_GITLAB_HOST=<host[:port]> TBF_LIVE_GITLAB_PROJECT=<group/project> \
#   TBF_LIVE_GITLAB_TOKEN=<token> TBF_LIVE_GITLAB_CONFIRM=<group/project> \
#     bash dev/live/gitlab-read.sh
# TBF_LIVE_GITLAB_CONFIRM must equal TBF_LIVE_GITLAB_PROJECT. TBF_LIVE_GITLAB_PROTOCOL is https
# (the default) or http. The token needs the `api` scope and at least the Developer role on the
# project.
#
# Exit 0: every check passed. 1: a check failed. 2: not run (a variable unset or unusable, CI set,
# or a tool missing). A run that did nothing never exits 0.
#
# No value of the host, project or token variable is printed: after the checks on the variables,
# every command's output goes to files in a private temporary directory, and only check names,
# PASS or FAIL and fixed reasons reach the terminal. The token travels in the environment, never
# on a command line.
set -uo pipefail
export LC_ALL=C

not_run() {
  echo "gitlab live suite: not run: $1"
  exit 2
}

host="${TBF_LIVE_GITLAB_HOST:-}"
project="${TBF_LIVE_GITLAB_PROJECT:-}"
token="${TBF_LIVE_GITLAB_TOKEN:-}"
confirm="${TBF_LIVE_GITLAB_CONFIRM:-}"
protocol="${TBF_LIVE_GITLAB_PROTOCOL:-https}"

missing=""
[ -n "$host" ] || missing="$missing TBF_LIVE_GITLAB_HOST"
[ -n "$project" ] || missing="$missing TBF_LIVE_GITLAB_PROJECT"
[ -n "$token" ] || missing="$missing TBF_LIVE_GITLAB_TOKEN"
[ -n "$confirm" ] || missing="$missing TBF_LIVE_GITLAB_CONFIRM"
[ -z "$missing" ] || not_run "unset:$missing"
[ "$confirm" = "$project" ] || not_run "TBF_LIVE_GITLAB_CONFIRM does not equal TBF_LIVE_GITLAB_PROJECT"
[ -z "${CI+x}" ] || not_run "CI is set, and this suite never runs in CI"
case "$protocol" in
  https|http) ;;
  *) not_run "TBF_LIVE_GITLAB_PROTOCOL is not https or http" ;;
esac
case "$host" in
  -*|*[!A-Za-z0-9.:-]*) not_run "TBF_LIVE_GITLAB_HOST is not a bare host name (no scheme, no path)" ;;
esac
case "$project" in
  -*|/*|*/|*[!A-Za-z0-9._/-]*) not_run "TBF_LIVE_GITLAB_PROJECT is not a group/project path" ;;
  */*) ;;
  *) not_run "TBF_LIVE_GITLAB_PROJECT is not a group/project path" ;;
esac
for tool in git jq glab; do
  command -v "$tool" >/dev/null 2>&1 || not_run "$tool is not installed"
done

repo_root="$(cd "$(dirname "$0")/../.." && pwd)"
forge="$repo_root/bin/forge.sh"
work="$(mktemp -d)" || not_run "could not create a temporary directory"
# From here on nothing reaches the terminal unless say sends it there.
exec 3>&1
exec >"$work/log" 2>&1

fails=0
seeded=""
run_label=""
say() { printf '%s\n' "$1" >&3; }
passed() { say "  PASS  $1"; }
failed() {
  say "  FAIL  $1 — $2"
  fails=$((fails + 1))
}
# check NAME REASON CMD... — PASS when CMD succeeds, else FAIL with the fixed REASON.
check() {
  local name="$1" reason="$2"
  shift 2
  if "$@"; then passed "$name"; else failed "$name" "$reason"; fi
}

# remove_seeded — deletes the issues this run created, or closes the ones it may not delete.
remove_seeded() {
  local n left=0 closed=0 label
  [ -n "$seeded" ] || return 0
  for n in $seeded; do
    if ! glab api "projects/$enc/issues/$n" --method DELETE </dev/null >"$work/cleanup" 2>&1; then
      if glab api "projects/$enc/issues/$n" --method PUT -f state_event=close </dev/null >"$work/cleanup" 2>&1; then
        closed=1
      else
        left=1
      fi
    fi
  done
  for label in "$run_label" "$run_label-x" "$run_label-y" "$run_label-ev"; do
    glab api "projects/$enc/labels/$label" --method DELETE </dev/null >"$work/cleanup" 2>&1 || true
  done
  seeded=""
  if [ "$left" -eq 1 ]; then
    failed cleanup "a seeded issue could be neither deleted nor closed"
  elif [ "$closed" -eq 1 ]; then
    say "  note  cleanup: the seeded issues could not all be deleted; those were closed"
  fi
}
mr_branch=""
mr_iid=""
# remove_change — cancels the probe's pipelines, then removes its merge request (or closes it) and
# its branch.
remove_change() {
  local id left=0
  [ -n "$mr_branch" ] || return 0
  : >"$work/ids"
  if get "projects/$enc/pipelines?ref=$mr_branch" "$work/cleanup"; then jq -r '.[].id' "$work/cleanup" >>"$work/ids"; fi
  if [ -n "$mr_iid" ] && get "projects/$enc/merge_requests/$mr_iid/pipelines" "$work/cleanup"; then
    jq -r '.[].id' "$work/cleanup" >>"$work/ids"
  fi
  for id in $(tr -d '\r' <"$work/ids"); do
    glab api "projects/$enc/pipelines/$id/cancel" --method POST </dev/null >"$work/cleanup" 2>&1 || true
  done
  if [ -n "$mr_iid" ] && ! glab api "projects/$enc/merge_requests/$mr_iid" --method DELETE </dev/null >"$work/cleanup" 2>&1; then
    glab api "projects/$enc/merge_requests/$mr_iid" --method PUT -f state_event=close </dev/null >"$work/cleanup" 2>&1 || left=1
  fi
  glab api "projects/$enc/repository/branches/$mr_branch" --method DELETE </dev/null >"$work/cleanup" 2>&1 || left=1
  mr_branch=""
  [ "$left" -eq 0 ] || failed cleanup "the probe's merge request or branch could not be removed"
}
trap 'remove_change; remove_seeded; rm -rf "$work"' EXIT
trap 'exit 1' INT TERM

finish() {
  remove_change
  remove_seeded
  if [ "$fails" -eq 0 ]; then
    say "gitlab live suite: every check passed"
    exit 0
  fi
  say "gitlab live suite: $fails check(s) failed"
  exit 1
}

mkdir -p "$work/home" "$work/glab" "$work/repo" || { failed setup "could not create the scratch directories"; finish; }
export HOME="$work/home" XDG_CONFIG_HOME="$work/home/.config" GLAB_CONFIG_DIR="$work/glab"
export GIT_CONFIG_GLOBAL="$work/home/.gitconfig" GIT_CONFIG_NOSYSTEM=1
export GITLAB_HOST="$host" GITLAB_TOKEN="$token" GLAB_API_PROTOCOL="$protocol"
export HARNESS_FORGE=gitlab
unset GITLAB_URI GITLAB_URL OAUTH_TOKEN GLAB_DEBUG_HTTP CLAUDE_CONFIG_DIR

git init -q "$work/repo" && git -C "$work/repo" remote add origin "$protocol://$host/$project.git" \
  || { failed setup "could not create the scratch repository"; finish; }
cd "$work/repo" || { failed setup "could not enter the scratch repository"; finish; }
enc="$(jq -rn --arg p "$project" '$p | @uri')" || { failed setup "could not encode the project path"; finish; }

# get PATH OUTFILE [--paginate] — one GET.
get() {
  glab api "$1" --method GET ${3:-} </dev/null >"$2"
}
# holds FILE JQ-ARGS... — jq -e over FILE.
holds() {
  local file="$1"
  shift
  jq -e "$@" "$file" >"$work/jq"
}

# Nothing is written until the server has answered for exactly the confirmed project.
is_confirmed_project() {
  get "projects/$enc" "$work/project" \
    && holds "$work/project" --arg p "$project" '(.path_with_namespace | ascii_downcase) == ($p | ascii_downcase)'
}
if is_confirmed_project; then
  passed project
else
  failed project "could not read the confirmed project; nothing was written"
  finish
fi

auth_check() {
  bash "$forge" auth check >"$work/auth" && [ "$(cat "$work/auth")" = "gitlab: signed in" ]
}
check auth-check "forge.sh auth check did not report a sign-in" auth_check

repo_info() {
  bash "$forge" repo info --json nameWithOwner,url,defaultBranchRef >"$work/info" \
    && holds "$work/info" --arg p "$project" '(.nameWithOwner | ascii_downcase) == ($p | ascii_downcase) and (.url | type) == "string" and (.defaultBranchRef.name | type) == "string"'
}
check repo-info "forge.sh repo info did not describe the project" repo_info

me=""
token_role() {
  get user "$work/user" || return 1
  me="$(jq -r '.id | floor' "$work/user" | tr -d '\r')" || return 1
  get "projects/$enc/members/all?per_page=100&user_ids[]=$me" "$work/me" || return 1
  holds "$work/me" --arg me "$me" 'any(.[]; (.id | tostring) == $me and .access_level >= 30)'
}
check token-role "the token user is not at least Developer on the project" token_role

user_ids_filter() {
  [ -n "$me" ] && holds "$work/me" --arg me "$me" 'length == 1 and (.[0].id | tostring) == $me'
}
check assumption-user-ids "members/all did not filter by user_ids[]" user_ids_filter

run_label="tbf-live-$$-$(date +%s)"
note_body="$(printf '<!-- planner-plan -->\nlive check \303\251\n\n<!-- harness-audit -->')"
issue_a=""
issue_b=""
note_id=""
create_issue() {
  glab api "projects/$enc/issues" --method POST -f "title=$run_label $1" -f "labels=$2" </dev/null >"$work/new" || return 1
  jq -r '.iid | floor' "$work/new" | tr -d '\r'
}
seed() {
  issue_a="$(create_issue a "$run_label,$run_label-x")" || return 1
  case "$issue_a" in ""|*[!0-9]*) return 1 ;; esac
  seeded="$issue_a"
  issue_b="$(create_issue b "$run_label,$run_label-y")" || return 1
  case "$issue_b" in ""|*[!0-9]*) return 1 ;; esac
  seeded="$seeded $issue_b"
  glab api "projects/$enc/issues/$issue_a/notes" --method POST -f "body=$note_body" </dev/null >"$work/note" || return 1
  note_id="$(jq -r '.id | floor' "$work/note" | tr -d '\r')" || return 1
  glab api "projects/$enc/issues/$issue_a" --method PUT -f "add_labels=$run_label-ev" </dev/null >"$work/put" || return 1
  glab api "projects/$enc/issues/$issue_a" --method PUT -f "remove_labels=$run_label-ev" </dev/null >"$work/put" || return 1
  glab api "projects/$enc/issues/$issue_a" --method PUT -f state_event=close </dev/null >"$work/put" || return 1
  glab api "projects/$enc/issues/$issue_a" --method PUT -f state_event=reopen </dev/null >"$work/put"
}
if seed; then
  passed seed
else
  failed seed "could not create the issues, note and label events"
  finish
fi

issue_list() {
  bash "$forge" issue list --state open --label "$run_label" --without-label "$run_label-x" \
    --json number,title,labels >"$work/list" \
    && holds "$work/list" --arg b "$issue_b" 'map(.number | tostring) == [$b]'
}
check issue-list "forge.sh issue list did not apply the label filters" issue_list

comment_bytes() {
  bash "$forge" issue view "$issue_a" --json comments >"$work/view" \
    && holds "$work/view" --arg body "$note_body" --arg end "#note_$note_id" \
      '(.comments | length) == 1 and .comments[0].body == $body and (.comments[0].url | endswith($end)) and .comments[0].authorAssociation != "NONE"'
}
check issue-view "the note did not come back byte for byte with its url and the token user's role" comment_bytes

authors() {
  bash "$forge" issue authors >"$work/authors" \
    && grep -Eq "^$issue_a (OWNER|MEMBER|COLLABORATOR) " "$work/authors"
}
check issue-authors "forge.sh issue authors did not list the token user's role" authors

# The token user added the label, so the add line ends in a trusted role.
trusted_role='(OWNER|MEMBER|COLLABORATOR)'
label_events() {
  bash "$forge" issue label-events "$issue_a" "$run_label-ev" >"$work/events" \
    && [ "$(wc -l <"$work/events" | tr -d ' ')" = "2" ] \
    && grep -Eq "^[^ ]+ added [^ ]+ $trusted_role\$" "$work/events"
}
check issue-label-events "forge.sh issue label-events did not report the add, with the token user's role, and the remove" label_events

added_and_closed() {
  bash "$forge" issue label-events "$issue_a" "$run_label-ev" --added-and-closed >"$work/both" \
    && [ "$(grep -Ec "^labeled [^ ]+ [^ ]+ $trusted_role\$" "$work/both")" = "1" ] \
    && [ "$(grep -c '^closed ' "$work/both")" = "1" ]
}
check issue-label-events-closed "the added-and-closed form did not report one of each, with the token user's role on the add" added_and_closed

reopened() {
  bash "$forge" issue view "$issue_a" --json state,stateReason >"$work/view" \
    && holds "$work/view" '.state == "OPEN" and .stateReason == "REOPENED"'
}
check state-reason-reopened "a reopened issue did not read REOPENED" reopened

closed_by_hand() {
  glab api "projects/$enc/issues/$issue_b" --method PUT -f state_event=close </dev/null >"$work/put" || return 1
  bash "$forge" issue list --direct --state closed --label "$run_label" --json number,state,stateReason >"$work/list" \
    && holds "$work/list" --arg b "$issue_b" 'map(.number | tostring) == [$b] and .[0].state == "CLOSED" and .[0].stateReason == "NOT_PLANNED"'
}
check state-reason-closed "an issue closed by hand did not read CLOSED and NOT_PLANNED" closed_by_hand

# --- labels, project settings and branch protection -----------------------------------------------

label_list() {
  bash "$forge" label list --json name,color,description --limit 1000 >"$work/labels" \
    && holds "$work/labels" --arg l "$run_label" 'any(.[]; .name == $l)'
}
check label-list "forge.sh label list did not list the seeded label" label_list

project_settings() {
  bash "$forge" repo info --json mergeMethod,squashOption,autocloseIssues,pipelinesMustSucceed,ciConfigPath >"$work/settings" \
    && holds "$work/settings" '(.mergeMethod | type) == "string" and (.squashOption | type) == "string" and (.autocloseIssues | type) == "boolean" and (.pipelinesMustSucceed | type) == "boolean"'
}
check project-settings "the token could not read every project setting the doctor checks" project_settings

protected_list() {
  get "projects/$enc/protected_branches" "$work/protected" --paginate \
    && jq -e -s 'length > 0 and all(.[]; type == "array")' "$work/protected" >"$work/jq"
}
check assumption-protected-branches "the token may not list the protected branches" protected_list

default_branch="$(jq -r '.default_branch' "$work/project" | tr -d '\r')"
repo_protection() {
  bash "$forge" repo protection "$project" "$default_branch" >"$work/protection" \
    && holds "$work/protection" '(.required_status_checks.strict | type) == "boolean" and (.allow_force_pushes.enabled | type) == "boolean"'
}
if jq -e -s --arg b "$default_branch" 'add | any(.[]; .name? == $b)' "$work/protected" >"$work/jq" 2>&1; then
  check repo-protection "forge.sh repo protection did not describe the default branch" repo_protection
else
  say "  note  repo protection: the default branch has no rule of its own name, so the verb was not checked"
fi

paging() {
  get "projects/$enc/issues?state=all&labels=$run_label&per_page=1" "$work/pages" --paginate \
    && jq -e -s 'all(.[]; type == "array") and (add | length) == 2' "$work/pages" >"$work/jq"
}
check assumption-paging "--paginate did not print JSON arrays holding every page" paging

not_labels() {
  get "projects/$enc/issues?state=all&labels=$run_label&not[labels]=$run_label-x,$run_label-y" "$work/pages" --paginate || return 1
  jq -e -s 'add == []' "$work/pages" >"$work/jq" || return 1
  get "projects/$enc/issues?state=all&labels=$run_label&not[labels]=$run_label-x" "$work/pages" --paginate \
    && jq -e -s --arg b "$issue_b" '(add | map(.iid | tostring)) == [$b]' "$work/pages" >"$work/jq"
}
check assumption-not-labels "not[labels] with several labels did not exclude each" not_labels

not_found() {
  ! get "projects/$enc/issues/999999999" "$work/missing"
}
check assumption-not-found "glab api exited 0 for an issue that does not exist" not_found

# --- the merge request and its pipelines ----------------------------------------------------------

cat >"$work/ci.yml" <<'EOF'
push-job:
  script: [echo push]
  rules:
    - if: '$CI_PIPELINE_SOURCE == "push"'
merge-request-job:
  script: [echo merge-request]
  rules:
    - if: '$CI_PIPELINE_SOURCE == "merge_request_event"'
EOF
# write_ci METHOD BASE — the CI file committed on the probe's branch, made from BASE.
write_ci() {
  glab api "projects/$enc/repository/files/.gitlab-ci.yml" --method "$1" -f "branch=$mr_branch" -f "start_branch=$2" \
    -f "content=$(cat "$work/ci.yml")" -f "commit_message=$run_label ci" </dev/null >"$work/put"
}
seed_change() {
  local base
  base="$(jq -r '.default_branch' "$work/project" | tr -d '\r')" || return 1
  mr_branch="$run_label-mr"
  # POST creates the file; a project that already has one needs PUT.
  write_ci POST "$base" || write_ci PUT "$base" || return 1
  glab api "projects/$enc/merge_requests" --method POST -f "source_branch=$mr_branch" -f "target_branch=$base" \
    -f "title=$run_label" </dev/null >"$work/new" || return 1
  mr_iid="$(jq -r '.iid | floor' "$work/new" | tr -d '\r')" || return 1
  case "$mr_iid" in ""|*[!0-9]*) mr_iid=""; return 1 ;; esac
}
if seed_change; then
  passed seed-change
else
  failed seed-change "could not create the branch and the merge request"
  finish
fi

# pipeline_kind — the kind of the head pipeline of the merge request in $work/mr, a fixed word.
pipeline_kind() {
  jq -r --arg branch "$mr_branch" --arg n "$mr_iid" '
    if (has("head_pipeline") | not) then "other"
    elif .head_pipeline == null then "none"
    else .head_pipeline.ref as $r
      | if $r == "refs/merge-requests/\($n)/head" then "merge-request"
        elif $r == "refs/merge-requests/\($n)/merge" then "merged-result"
        elif $r == $branch then "branch"
        else "other" end
    end' "$work/mr" | tr -d '\r'
}
# GitLab makes the pipelines after the merge request, so read until a merge request one shows.
kind=other
tries=0
while [ "$tries" -lt 10 ]; do
  tries=$((tries + 1))
  if get "projects/$enc/merge_requests/$mr_iid" "$work/mr"; then
    kind="$(pipeline_kind)" || kind=other
  fi
  case "$kind" in merge-request|merged-result) break ;; esac
  sleep 3
done
case "$kind" in
  branch|merge-request|merged-result|none) ;;
  *) kind=other ;;
esac
say "  note  probe merge-request-pipeline: the head pipeline kind is $kind"
say "  note  probe merge-request-pipeline: a Free instance can only show branch, merge-request or none, so merged-result stays unmeasured there"

head_sha="$(jq -r '.sha' "$work/mr" 2>/dev/null | tr -d '\r')"
case "$head_sha" in ""|*[!0-9a-f]*) head_sha=0000000000000000000000000000000000000000 ;; esac

head_sha_matches() {
  holds "$work/mr" '.head_pipeline.sha == .sha'
}
merged_result_parent() {
  local sha
  sha="$(jq -r '.head_pipeline.sha' "$work/mr" | tr -d '\r')" || return 1
  get "projects/$enc/repository/commits/$sha" "$work/commit" \
    && holds "$work/commit" --arg head "$head_sha" 'any(.parent_ids[]; . == $head)'
}
listed_for_head() {
  get "projects/$enc/merge_requests/$mr_iid/pipelines" "$work/mr-pipelines" --paginate \
    && jq -e -s --arg head "$head_sha" 'add | any(.[]; .sha == $head)' "$work/mr-pipelines" >"$work/jq"
}
case "$kind" in
  branch|merge-request)
    check assumption-head-sha "head_pipeline.sha is not the head commit" head_sha_matches
    check assumption-pipeline-list "the pipeline list has no entry for the head commit" listed_for_head
    ;;
  merged-result)
    check assumption-merged-result-parent "the head commit is not a parent of the pipeline's commit" merged_result_parent
    ;;
  *) say "  note  probe merge-request-pipeline: no head pipeline to compare with the head commit" ;;
esac

diffs_answer() {
  get "projects/$enc/merge_requests/$mr_iid/diffs" "$work/diffs" --paginate \
    && jq -e -s 'add | any(.[]; .new_path == ".gitlab-ci.yml")' "$work/diffs" >"$work/jq"
}
check assumption-diffs "the merge request diffs did not list the CI file" diffs_answer

change_list() {
  bash "$forge" change list --state open --json number,headRefName,mergeStateStatus,statusCheckRollup >"$work/changes" \
    && holds "$work/changes" --arg n "$mr_iid" --arg b "$mr_branch" 'any(.[]; (.number | tostring) == $n and .headRefName == $b)'
}
check change-list "forge.sh change list did not list the merge request" change_list

change_view() {
  bash "$forge" change view "$mr_iid" --json state,headRefOid,mergeStateStatus,files,changedFiles >"$work/change" \
    && holds "$work/change" '.state == "OPEN" and any(.files[]; .path == ".gitlab-ci.yml")'
}
check change-view "forge.sh change view did not describe the merge request" change_view

change_view_branch() {
  bash "$forge" change view --branch "$mr_branch" --json number >"$work/change" \
    && holds "$work/change" --arg n "$mr_iid" '(.number | tostring) == $n'
}
check change-view-branch "forge.sh change view --branch did not find the merge request" change_view_branch

change_checks() {
  bash "$forge" change checks "$mr_iid" --json name,state,bucket >"$work/checks" \
    && { [ "$(cat "$work/checks")" = "none" ] || holds "$work/checks" 'type == "array"'; }
}
check change-checks "forge.sh change checks could not be read" change_checks

ci_runs() {
  bash "$forge" ci runs --workflow probe --commit "$head_sha" --event push --limit 5 --json databaseId,status,conclusion,url >"$work/runs" \
    && holds "$work/runs" 'length >= 1'
}
check ci-runs "forge.sh ci runs did not list the branch's push pipeline" ci_runs

ci_run_log() {
  local id
  id="$(jq -r '.[0].databaseId' "$work/runs" | tr -d '\r')" || return 1
  bash "$forge" ci run-log "$id" >"$work/trace"
}
check ci-run-log "forge.sh ci run-log could not be read" ci_run_log

finish
