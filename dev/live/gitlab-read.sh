#!/usr/bin/env bash
#
# gitlab-read.sh — the opt-in live suite for the GitLab verbs, reads and writes
# (docs/reference/forge.md, "The GitLab mapping"). It runs bin/forge.sh against a real GitLab project
# that you can throw away: it creates issues, notes, labels and label events, then a branch holding a
# CI file with a push job and a merge request job, and a merge request from it. It checks each verb
# and what the fake glab in dev/planning-tests.sh assumes about the server, then deletes the issues
# (or closes them when it may not delete), tries to delete the labels it made, cancels the pipelines,
# and removes the merge request (or closes it) and the branch. It never runs in CI, and no CI step
# names it. No runner is needed. It also reads the labels, the project settings the doctor checks and
# the protected branches with the token; `repo protection` itself is checked only when the default
# branch has a protection rule of its own name.
#
# With TBF_LIVE_GITLAB_MERGE=1 it also takes one change from open to merged, and LEAVES ITS COMMITS
# on the default branch (one file added by a commit of its own, two by the squashed change). The
# project must use the fast-forward merge method, allow squashing, auto-close referenced issues and
# have "Pipelines must succeed" off; each is a check, and any of them failing runs nothing of the
# case. The token's user also needs the right to push and to merge to the default branch, and git
# signs in with the same token. The case makes an issue and a branch with two commits, opens and edits
# a merge request (`change create`, `change edit`), commits to the default branch, runs `change
# update-branch`, checks that `change merge` and a raw merge call both refuse the old head, merges
# with `change merge`, and checks that the default branch gained one commit on its previous tip and
# that the issue reads CLOSED and COMPLETED. git gets the token from a credential helper in the
# suite's own git config. A merge request the token may not delete stays, merged. Without the
# variable it prints that the case was not run.
#
# With TBF_LIVE_GITLAB_CREATE=1 it also creates a private project <run label>-new with `repo create`,
# from a second scratch repository with no origin, in the token user's own namespace. It checks that
# origin is that project's address, that the three merge settings are set, that setup-labels.sh makes
# labels there and that `repo list` lists it. It then deletes that project and no other: it reads the
# project back by its own path and deletes by the id of an answer whose path ends in /<run label>-new.
# When it cannot read it back, or the delete fails, it prints a note with the project's name. GitLab
# may delay a deletion. Without the variable it prints that the case was not run. This case has NOT
# been run against a real GitLab.
#
# With TBF_LIVE_GITLAB_VERB_TOKEN set, the verbs (and the harness scripts the suite runs, which run
# verbs) use that token, and the suite's raw calls keep TBF_LIVE_GITLAB_TOKEN, apart from the one
# that reads the verb token's user: both tokens must be of one user, which is checked before anything
# is written. It is how the permissions in docs/reference/gitlab.md ("The token") can be tested: a
# token with those alone could not do the suite's own set-up. It has NOT been run with such a token.
#
# Result of the open-to-merged case (#724), at commit 3a3a818 on a local GitLab 19.7.0 (Free): a
# first run stopped at two preconditions, the merge commit method and "Pipelines must succeed", and
# attempted no merge. With both settings changed on the test project, every check passed: merge-method-ff,
# merge-squash-allowed, merge-autoclose-on, merge-no-required-pipeline, merge-issue, merge-branch,
# merge-change-create, merge-change-edit, merge-default-commit, merge-update-branch,
# merge-stale-head-refused, merge-raw-stale-sha (the server's answer names 409),
# merge-change-merge, merge-one-commit and merge-issue-closed.
#
# Through the verbs it posts a plan, edits it with a raw call, adds and removes a label and closes
# the issue. Q1 sends a quick action in a raw note; Q2 sends the same line through `issue comment` and
# `issue create`; Q3 is the plan's edit and label events; Q4 adds an unknown label with a raw call.
# B1 to B4 try the blocked-by line `Harness-blocked-by: 12,34`: written and read by API (B1), kept
# through an edit in the page's plain text editor (B2) and rich text editor (B3), and leaving no
# "mentioned in" note on the blocking issue (B4). B2 and B3 need a person: with
# TBF_LIVE_GITLAB_PAGE_EDIT=1 the suite names the issue by its title and waits for Enter, and when the
# line is not there unchanged it prints the lines it reads back from that issue; without it they are
# reported as not run. It also runs `issue block` on an issue of its own and reads blockedBy back.
#
# Results (#723), on a local GitLab 19.7.0 (Free): Q1 to Q4 passed at commit 42ca009; B1 and B4
# passed there and again at 0c04217; B2 passed and B3 failed at 0c04217. Those B probes tried the
# line `<!-- harness-blocked-by: 12,34 -->`. After the rich text editor did not keep it (how it
# changed the line is not known), the line became `Harness-blocked-by: 12,34`. On that line, B1, B4
# and the `issue block` check passed at fef4882, and B2 and B3 passed at 311d8bc; B2 and B3 were not
# repeated later.
#
# Probes A1 to A6 (#733) passed at fef4882 and again at 3a3a818, on a local GitLab 19.7.0 (Free),
# with A6 then expecting build-not-supported. A6 as written now, expecting covered, has NOT been
# run. They try the comment that approves a plan, `approve <plan comment url>`, on the plan issue, posted with raw
# calls because `issue comment` does not post such a text. A1: a comment nobody touched, one holding
# a link included, has no editor in GraphQL and `issue comment-updated` prints its creation time; it
# also notes whether REST's updated_at equals created_at. A2: a reaction leaves no editor. A3: an
# edit through the API sets an editor and a later edit time. A4: the approval reads back byte for
# byte. A5: with a /label line below, only the approval is stored and the label is added. A6, on an
# issue of its own: with plan-approved and an approval comment, find-implementation-work.sh reads
# covered, and after the comment is deleted approval-comment-missing. It makes the label
# plan-approved when the project has none, and then tries to delete it.
#
# A7 is not scripted and has NOT been run: it needs a person in the page. On an issue with a plan,
# copy the plan comment's link with "Copy link", post a comment that holds only `approve ` and the
# pasted link, once in the plain text editor and once in the rich text editor, and read each back
# with `bash bin/forge.sh issue view <n> --json comments`: the stored body should be the plain line.
# Another stored form is reported as a near miss by find-implementation-work.sh, and then belongs in
# the accepted lines.
#
# Probes E1 to E4 (#735) passed at fef4882 and again at 3a3a818, on a local GitLab 19.7.0 (Free).
# They try the system notes that the backend's contentEdits is built from, on an issue of its own, changed
# with raw calls. E1: a label change lists nothing, and a description change is listed at once, with
# the role of the token's user. E2: a title change is listed. E3: a change that ticks a checkbox and
# edits other text is listed as a description change. E4: the system note of an edit cannot be
# deleted, and the edit stays listed.
#
# E5 is not scripted and has NOT been run: it needs a person with a second account. A Planner or a
# Reporter edits the title and the description of an issue in the page, and
# `bash bin/forge.sh issue view <n> --json contentEdits` must then show NONE for both.
#
# The merge request pipeline probe prints the head pipeline's kind as one of branch, merge-request,
# merged-result, none or other; at 42ca009 it printed merge-request. Merged results pipelines are a
# Premium feature, so a Free instance can only show branch, merge-request or none, and the merged
# results path stays unmeasured. Nothing here has been tried on GitLab 16.0, or on any version other
# than 19.7.0.
#
# Usage:
#   TBF_LIVE_GITLAB_HOST=<host[:port]> TBF_LIVE_GITLAB_PROJECT=<group/project> \
#   TBF_LIVE_GITLAB_TOKEN=<token> TBF_LIVE_GITLAB_CONFIRM=<group/project> \
#     bash dev/live/gitlab-read.sh
# TBF_LIVE_GITLAB_CONFIRM must equal TBF_LIVE_GITLAB_PROJECT. TBF_LIVE_GITLAB_PROTOCOL is https
# (the default) or http. TBF_LIVE_GITLAB_TOKEN, which makes the raw calls, needs the `api` scope and
# at least the Developer role on the project. Optional: TBF_LIVE_GITLAB_VERB_TOKEN (the verbs' token,
# of the same user), TBF_LIVE_GITLAB_MERGE=1 (the open-to-merged case above),
# TBF_LIVE_GITLAB_CREATE=1 (the new project case above) and TBF_LIVE_GITLAB_PAGE_EDIT=1 (B2 and B3).
#
# Exit 0: every check passed. 1: a check failed. 2: not run (a variable unset or unusable, CI set,
# or a tool missing). A run that did nothing never exits 0.
#
# No value of the host, project or token variables is printed: after the checks on the variables,
# every command's output goes to files in a private temporary directory. The terminal gets only
# check names, PASS or FAIL, fixed reasons, notes (one can name the project the suite generated),
# requests to the person and, when the blocked-by line is not kept, the lines of the suite's own test
# issue, without any line that holds the host, the project or a token. Each token travels in the
# environment, never on a command line.
set -uo pipefail
export LC_ALL=C

not_run() {
  echo "gitlab live suite: not run: $1"
  exit 2
}

host="${TBF_LIVE_GITLAB_HOST:-}"
project="${TBF_LIVE_GITLAB_PROJECT:-}"
token="${TBF_LIVE_GITLAB_TOKEN:-}"
verb_token="${TBF_LIVE_GITLAB_VERB_TOKEN:-}"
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
made_approved=""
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
  for label in "$run_label" "$run_label-x" "$run_label-y" "$run_label-ev" "$run_label-q" "$run_label-w" "$run_label-u" "$run_label-v" "$run_label-a"; do
    glab api "projects/$enc/labels/$label" --method DELETE </dev/null >"$work/cleanup" 2>&1 || true
  done
  if [ -n "$made_approved" ]; then
    glab api "projects/$enc/labels/plan-approved" --method DELETE </dev/null >"$work/cleanup" 2>&1 || true
    made_approved=""
  fi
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
merge_branch=""
merge_iid=""
# remove_merge_case — what the open-to-merged case made: its merge request, which may stay once it
# is merged, and its branch.
remove_merge_case() {
  [ -n "$merge_branch" ] || return 0
  if [ -n "$merge_iid" ] && ! glab api "projects/$enc/merge_requests/$merge_iid" --method DELETE </dev/null >"$work/cleanup" 2>&1; then
    glab api "projects/$enc/merge_requests/$merge_iid" --method PUT -f state_event=close </dev/null >"$work/cleanup" 2>&1 || true
  fi
  # A project may delete the branch itself on a merge, so only a branch that is still there counts.
  if ! glab api "projects/$enc/repository/branches/$merge_branch" --method DELETE </dev/null >"$work/cleanup" 2>&1 \
      && get "projects/$enc/repository/branches/$merge_branch" "$work/cleanup"; then
    failed cleanup "the merged change's branch could not be removed"
  fi
  merge_branch=""
}
new_name=""
new_owner=""
# remove_project — deletes the project this run asked `repo create` for, and only that one: it is
# read back by its own path, and deleted by the id of an answer whose path ends in /<that name>.
remove_project() {
  local path id=""
  [ -n "$new_name" ] || return 0
  path="$(jq -rn --arg p "$new_owner/$new_name" '$p | @uri' | tr -d '\r')"
  if get "projects/$path" "$work/made-project"; then
    id="$(jq -r --arg end "/$new_name" 'select((.path_with_namespace | type) == "string" and (.path_with_namespace | endswith($end))) | .id | numbers | floor' "$work/made-project" | tr -d '\r')" || id=""
  fi
  case "$id" in
    ""|*[!0-9]*) say "  note  cleanup: the project $new_name was not read back, so nothing was deleted; delete it if it exists" ;;
    *) glab api "projects/$id" --method DELETE </dev/null >"$work/cleanup" 2>&1 \
         || say "  note  cleanup: the project $new_name could not be deleted; delete it by hand" ;;
  esac
  new_name=""
}
trap 'remove_merge_case; remove_change; remove_seeded; remove_project; rm -rf "$work"' EXIT
trap 'exit 1' INT TERM

finish() {
  remove_merge_case
  remove_change
  remove_seeded
  remove_project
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
# With TBF_LIVE_GITLAB_VERB_TOKEN the verbs run through a wrapper that takes that token from the
# environment, so it is in no file and on no command line, and names forge.sh by its full path.
if [ -n "$verb_token" ]; then
  printf 'GITLAB_TOKEN="$TBF_LIVE_GITLAB_VERB_TOKEN" exec bash %q "$@"\n' "$forge" >"$work/forge-verbs" \
    || { failed setup "could not write the wrapper for the verbs"; finish; }
  forge="$work/forge-verbs"
fi
# as_verbs CMD... — CMD, a script that runs forge.sh itself, with the verbs' token.
as_verbs() {
  GITLAB_TOKEN="${verb_token:-$token}" "$@"
}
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

# The checks compare what the verbs report with what the raw calls made, so one user must hold both.
same_user() {
  GITLAB_TOKEN="$verb_token" glab api user --method GET </dev/null >"$work/verb-user" \
    && [ -n "$me" ] && holds "$work/verb-user" --arg me "$me" '(.id | tostring) == $me'
}
if [ -n "$verb_token" ]; then
  if same_user; then
    passed verb-token-user
  else
    failed verb-token-user "the two tokens are not of one user, or a user could not be read; nothing was written"
    finish
  fi
fi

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

# --- the write verbs, and the probes Q1 to Q4 and B1 to B4 (#723, #734) --------------------------

# send METHOD PATH JSON — one raw write, the JSON on stdin as the backend sends it.
send() {
  glab api "$2" --method "$1" --header 'Content-Type: application/json' --input - <<<"$3" >"$work/sent"
}
raw_issue() {
  get "projects/$enc/issues/$1" "$work/raw"
}
has_label() {
  raw_issue "$1" && holds "$work/raw" --arg l "$2" '.labels | index($l) != null'
}
lacks_label() {
  raw_issue "$1" && holds "$work/raw" --arg l "$2" '.labels | index($l) == null'
}
# reads_back NUMBER REF BODY — the comment whose url is REF holds exactly BODY.
reads_back() {
  bash "$forge" issue view "$1" --json comments >"$work/view" \
    && holds "$work/view" --arg u "$2" --arg b "$3" 'any(.comments[]; .url == $u and .body == $b)'
}
# created TITLE BODYFILE — an issue made with `forge.sh issue create`, labelled $run_label. Sets
# new_issue to its number and remembers it for the cleanup.
new_issue=""
created() {
  local ref
  new_issue=""
  bash "$forge" issue create --title "$run_label $1" --body-file "$2" --label "$run_label" >"$work/ref" || return 1
  ref="$(cat "$work/ref")"
  case "$ref" in */-/issues/*) ;; *) return 1 ;; esac
  new_issue="${ref##*/}"
  case "$new_issue" in ""|*[!0-9]*) new_issue=""; return 1 ;; esac
  seeded="$seeded $new_issue"
}

# label_q is named by the probe commands, label_w is added and removed, label_u is made by a raw
# add, and label_v is never made.
label_q="$run_label-q"
label_w="$run_label-w"
label_u="$run_label-u"
label_v="$run_label-v"

labels_ensured() {
  bash "$forge" label ensure "$label_q" --color 0e8a16 --description "tbf live" \
    && bash "$forge" label ensure "$label_w" --color 0e8a16 --description "tbf live" \
    && bash "$forge" label ensure "$label_w" --color 1d76db --description "tbf live again" \
    && bash "$forge" label list --json name --limit 1000 >"$work/labels" \
    && holds "$work/labels" --arg q "$label_q" --arg w "$label_w" \
      '[.[].name] | index($q) != null and ([.[] | select(. == $w)] | length) == 1'
}

plan_issue=""
plan_body=""
plan_ref=""
plan_comment() {
  bash "$forge" issue comment "$plan_issue" --body-file "$work/plan" >"$work/ref" || return 1
  plan_ref="$(cat "$work/ref")"
  reads_back "$plan_issue" "$plan_ref" "$plan_body"
}
plan_edit() {
  local edited="$plan_body
edited"
  send PUT "projects/$enc/issues/$plan_issue/notes/${plan_ref##*note_}" "$(jq -n -c --arg b "$edited" '{body: $b}')" || return 1
  reads_back "$plan_issue" "$plan_ref" "$edited"
}
label_round() {
  bash "$forge" issue label-add "$plan_issue" "$label_w" \
    && bash "$forge" issue label-remove "$plan_issue" "$label_w"
}
label_both_events() {
  bash "$forge" issue label-events "$plan_issue" "$label_w" >"$work/events" \
    && grep -q ' added ' "$work/events" && grep -q ' removed ' "$work/events"
}
unknown_label_refused() {
  ! bash "$forge" issue label-add "$plan_issue" "$label_v" \
    && bash "$forge" label list --json name --limit 1000 >"$work/labels" \
    && holds "$work/labels" --arg v "$label_v" 'all(.[]; .name != $v)'
}
# Q1: the danger is real. A command in a raw note runs.
raw_command_runs() {
  send POST "projects/$enc/issues/$plan_issue/notes" "$(jq -n -c --arg b "/label ~$label_q" '{body: $b}')" || true
  has_label "$plan_issue" "$label_q"
}
q2_want=""
q2_comment() {
  bash "$forge" issue comment "$plan_issue" --body-file "$work/q2" >"$work/ref" || return 1
  reads_back "$plan_issue" "$(cat "$work/ref")" "$q2_want" && lacks_label "$plan_issue" "$label_q"
}
q2_create() {
  created q2 "$work/q2" || return 1
  raw_issue "$new_issue" \
    && holds "$work/raw" --arg b "$q2_want" --arg l "$label_q" '.description == $b and (.labels | index($l) == null)'
}
# Q4: GitLab creates a label that an add names, so the check before the write is needed.
unknown_label_created() {
  send PUT "projects/$enc/issues/$plan_issue" "$(jq -n -c --arg l "$label_u" '{add_labels: $l}')" || return 1
  bash "$forge" label list --json name --limit 1000 >"$work/labels" \
    && holds "$work/labels" --arg u "$label_u" 'any(.[]; .name == $u)'
}
closed_twice() {
  bash "$forge" issue close "$plan_issue" && bash "$forge" issue close "$plan_issue" \
    && bash "$forge" issue view "$plan_issue" --json state >"$work/view" && holds "$work/view" '.state == "CLOSED"'
}

write_checks() {
  local cmd upper
  check write-label-ensure "forge.sh label ensure did not create each label once and update one" labels_ensured
  printf 'live write\n' >"$work/body"
  if created write "$work/body"; then
    passed write-issue-create
  else
    failed write-issue-create "forge.sh issue create did not print the new issue's url"
    return 0
  fi
  plan_issue="$new_issue"
  plan_body="$(printf '<!-- planner-plan -->\n<!-- harness-version: live - -->\nlive plan \303\251\n\n<!-- harness-status: stage=planner issue=%s outcome=plan-posted -->' "$plan_issue")"
  printf '%s' "$plan_body" >"$work/plan"
  check write-plan-comment "the plan comment's reference or text did not come back unchanged" plan_comment
  check probe-q3-edit "a plan edited through the API did not keep its markers and url" plan_edit
  check write-label-add-remove "forge.sh issue label-add or label-remove failed" label_round
  check probe-q3-events "the label events did not list the add and the remove" label_both_events
  check write-unknown-label "forge.sh issue label-add accepted a label that did not exist" unknown_label_refused

  check probe-q1-raw-command "a raw note's command did not run, so the protection is untested: record the result" raw_command_runs
  send PUT "projects/$enc/issues/$plan_issue" "$(jq -n -c --arg l "$label_q" '{remove_labels: $l}')" || true
  # Q2: the same command through the verbs: the first line, a middle line, after a carriage return,
  # in a code fence and upper case.
  cmd="/label ~$label_q"
  upper="/LABEL ~$label_q"
  printf '%s\nmiddle\n%s\nreturn\n\r%s\n```\n%s\n```\n%s\nend' "$cmd" "$cmd" "$cmd" "$cmd" "$upper" >"$work/q2"
  q2_want="$(printf ' %s\nmiddle\n %s\nreturn\n %s\n```\n %s\n```\n %s\nend' "$cmd" "$cmd" "$cmd" "$cmd" "$upper")"
  check probe-q2-comment "a command posted with issue comment ran, or the text changed: do not merge" q2_comment
  check probe-q2-create "a command posted with issue create ran, or the text changed: do not merge" q2_create
  check probe-q4-unknown-label-created "a raw add of an unknown label did not create it" unknown_label_created
  check write-issue-close "forge.sh issue close did not leave the issue closed, or failed on a closed one" closed_twice
}
write_checks

# A1 to A5: what GitLab answers for a comment that approves a plan (#733). The approval comments are
# posted with raw calls, because `issue comment` does not post a text that starts with approve.
label_a="$run_label-a"
approve_line=""
approve_id=""
# post_note BODY — a raw comment on the plan's issue. Prints its id.
post_note() {
  local id
  send POST "projects/$enc/issues/$plan_issue/notes" "$(jq -n -c --arg b "$1" '{body: $b}')" || return 1
  id="$(jq -r '.id | floor' "$work/sent" | tr -d '\r')" || return 1
  printf '%s' "$id"
}
# gql_note ID — the comment as GraphQL answers it, into $work/gql.
gql_note() {
  send POST graphql "$(jq -n -c --arg id "gid://gitlab/Note/$1" \
    '{query: "query($id: NoteID!) { note(id: $id) { createdAt updatedAt lastEditedAt lastEditedBy { id } } }", variables: {id: $id}}')" \
    && cp "$work/sent" "$work/gql"
}
# updated ID FILE — the answer of `issue comment-updated`, into FILE.
updated() {
  bash "$forge" issue comment-updated "$1" >"$2"
}
approval_reads_back() {
  reads_back "$plan_issue" "${plan_ref%#*}#note_$approve_id" "$approve_line"
}
# A1: a comment nobody touched has no editor, with or without a link in it, and the verb prints its
# creation time.
never_edited() {
  local plain id
  plain="$(post_note "tbf live, no link")" || return 1
  # GitLab may work on a comment's links after the request.
  sleep 5
  for id in "$plain" "$approve_id"; do
    gql_note "$id" && holds "$work/gql" '.data.note.lastEditedBy == null' && updated "$id" "$work/updated" \
      && holds "$work/gql" --arg t "$(cat "$work/updated")" '.data.note.createdAt[0:19] == $t[0:19]' || return 1
  done
}
# The REST times of the same comment, for the record. Nothing depends on the answer.
rest_times() {
  local same=no
  if get "projects/$enc/issues/$plan_issue/notes/$approve_id" "$work/note"; then
    holds "$work/note" '.updated_at == .created_at' && same=yes
    say "  note  probe-a1: REST updated_at equals created_at: $same"
  else
    say "  note  probe-a1: the comment could not be read by REST"
  fi
}
# A2: a reaction leaves no editor, and the verb's answer stays.
reacted() {
  updated "$approve_id" "$work/before" || return 1
  send POST "projects/$enc/issues/$plan_issue/notes/$approve_id/award_emoji" '{"name":"thumbsup"}' || return 1
  sleep 2
  gql_note "$approve_id" && holds "$work/gql" '.data.note.lastEditedBy == null' \
    && updated "$approve_id" "$work/updated" && cmp -s "$work/before" "$work/updated"
}
# A3: an edit through the API sets an editor and a later edit time, which the verb prints.
edit_marked() {
  local before
  updated "$approve_id" "$work/before" || return 1
  before="$(cat "$work/before")"
  sleep 2
  send PUT "projects/$enc/issues/$plan_issue/notes/$approve_id" "$(jq -n -c --arg b "$approve_line edited" '{body: $b}')" || return 1
  gql_note "$approve_id" && holds "$work/gql" '.data.note.lastEditedBy != null' \
    && updated "$approve_id" "$work/updated" && [[ "$(cat "$work/updated")" > "$before" ]]
}
# A5: the approval with a /label line below stores the approval alone and adds the label.
with_label_line() {
  local id line="approve $plan_ref"
  bash "$forge" label ensure "$label_a" --color 0e8a16 --description "tbf live" || return 1
  id="$(post_note "$line
/label ~$label_a")" || return 1
  has_label "$plan_issue" "$label_a" || return 1
  bash "$forge" issue view "$plan_issue" --json comments >"$work/view" \
    && holds "$work/view" --arg u "${plan_ref%#*}#note_$id" --arg b "$line" \
      'any(.comments[]; .url == $u and (.body | sub("\\s+\\z"; "")) == $b)'
}

approve_post() {
  [ -n "$plan_ref" ] || return 1
  approve_line="approve $plan_ref"
  approve_id="$(post_note "$approve_line")" || { approve_id=""; return 1; }
}
if approve_post; then
  check probe-a4-approval-bytes "approve and the plan's link did not read back byte for byte" approval_reads_back
  check probe-a1-never-edited "a comment nobody edited has an editor, or comment-updated did not print its creation time" never_edited
  rest_times
  check probe-a2-reaction "a reaction gave the comment an editor, or changed the answer of comment-updated" reacted
  check probe-a3-edit "an edit set no editor or no later edit time: an edited approval would count, so do not merge" edit_marked
  check probe-a5-label-line "a /label line below the approval was stored, or added no label" with_label_line
else
  failed probes-a "the approval comment for the probes could not be posted"
fi

# A6: the approval rule itself, read by find-implementation-work.sh, on an issue of its own.
# gate_reads NUMBER REASON — the reason it gives for the issue.
gate_reads() {
  as_verbs bash "$repo_root/bin/find-implementation-work.sh" --issue "$1" >"$work/impl" \
    && holds "$work/impl" --arg r "$2" '.plan_selection[0].approval.reason == $r'
}
approval_gate() {
  local n ref id
  bash "$forge" label list --json name --limit 1000 >"$work/labels" || return 1
  if ! holds "$work/labels" 'any(.[]; .name == "plan-approved")'; then
    bash "$forge" label ensure plan-approved --color 0e8a16 --description "tbf live" || return 1
    made_approved=1
  fi
  printf 'live approval\n' >"$work/body"
  created a6 "$work/body" || return 1
  n="$new_issue"
  printf '<!-- planner-plan -->\nlive plan for the approval rule' >"$work/plan6"
  bash "$forge" issue comment "$n" --body-file "$work/plan6" >"$work/ref" || return 1
  ref="$(cat "$work/ref")"
  bash "$forge" issue label-add "$n" plan-approved || return 1
  # The approval must be later than the plan, in whole seconds.
  sleep 2
  send POST "projects/$enc/issues/$n/notes" "$(jq -n -c --arg b "approve $ref" '{body: $b}')" || return 1
  id="$(jq -r '.id | floor' "$work/sent" | tr -d '\r')" || return 1
  gate_reads "$n" covered || return 1
  glab api "projects/$enc/issues/$n/notes/$id" --method DELETE </dev/null >"$work/put" || return 1
  gate_reads "$n" approval-comment-missing
}
check probe-a6-approval-gate "an approval did not read covered, or still counted after its comment was deleted: do not merge" approval_gate

# E1 to E4: the record of a title or description change (#735), on an issue of its own, changed with
# raw calls. E5 needs a person in the page (see the header).
edits_issue=""
unseen="an edit would go unnoticed, so do not let GitLab build"
# edits — contentEdits of that issue, into $work/view.
edits() {
  bash "$forge" issue view "$edits_issue" --json contentEdits >"$work/view"
}
# count_edits WHAT — how many of the entries last read change WHAT.
count_edits() {
  jq -r --arg w "$1" '[.contentEdits[] | select(.what == $w)] | length' "$work/view" | tr -d '\r'
}
# put_issue JSON — a raw change of that issue.
put_issue() {
  send PUT "projects/$enc/issues/$edits_issue" "$1"
}
# A label change is no edit. A description change shows at once, with no wait, with the role of the
# token's user.
edit_description() {
  put_issue "$(jq -n -c --arg l "$label_w" '{add_labels: $l}')" || return 1
  edits && holds "$work/view" '.contentEdits == []' || return 1
  put_issue '{"description":"- [ ] a step\n\nchanged text"}' || return 1
  edits && holds "$work/view" '(.contentEdits | length) == 1 and (.contentEdits[0]
    | .what == "description" and (.authorAssociation | . == "OWNER" or . == "MEMBER" or . == "COLLABORATOR"))'
}
edit_title() {
  put_issue "$(jq -n -c --arg t "$run_label edits renamed" '{title: $t}')" || return 1
  edits && [ "$(count_edits title)" = "1" ]
}
edit_checklist() {
  local before
  edits || return 1
  before="$(count_edits description)"
  put_issue '{"description":"- [x] a step\n\nchanged text again"}' || return 1
  edits && [ "$(count_edits description)" -gt "$before" ]
}
# The server refuses to delete the record of an edit.
edit_kept() {
  local before id
  get "projects/$enc/issues/$edits_issue/notes?per_page=100" "$work/notes" || return 1
  id="$(jq -r '[.[] | select(.system == true and (.body | ascii_downcase | contains("changed the description")))][0].id // empty' "$work/notes" | tr -d '\r')"
  [ -n "$id" ] && edits || return 1
  before="$(jq -r '.contentEdits | length' "$work/view" | tr -d '\r')"
  ! glab api "projects/$enc/issues/$edits_issue/notes/$id" --method DELETE </dev/null >"$work/put" || return 1
  edits && [ "$(jq -r '.contentEdits | length' "$work/view" | tr -d '\r')" = "$before" ]
}
printf -- '- [ ] a step\n\nsome text\n' >"$work/body"
if created edits "$work/body"; then
  edits_issue="$new_issue"
  check probe-e1-description-edit "a label change read as an edit, or a description change was not listed with the token user's role: $unseen" edit_description
  check probe-e2-title-edit "a title change was not listed: $unseen" edit_title
  check probe-e3-checklist-edit "a change that ticks a box and edits other text was not listed: $unseen" edit_checklist
  check probe-e4-note-kept "the record of an edit could be deleted, or was no longer listed" edit_kept
else
  failed probes-e "the issue for the edit probes could not be made"
fi

# B1 to B4: the blocked-by line in an issue body.
blocked=""
blocked_line=""
blocked_body=""
body_identical() {
  send POST "projects/$enc/issues" "$(jq -n -c --arg t "$run_label blocked-by" --arg d "$blocked_body" --arg l "$run_label" \
    '{title: $t, description: $d, labels: $l}')" || return 1
  blocked="$(jq -r '.iid | floor' "$work/sent" | tr -d '\r')" || return 1
  case "$blocked" in ""|*[!0-9]*) blocked=""; return 1 ;; esac
  seeded="$seeded $blocked"
  raw_issue "$blocked" && holds "$work/raw" --arg d "$blocked_body" '.description == $d'
}
# has_line — the description last read holds the line unchanged.
has_line() {
  holds "$work/raw" --arg l "$blocked_line" '.description | split("\r") | join("") | split("\n") | any(.[]; . == $l)'
}
line_kept() {
  raw_issue "$blocked" && has_line
}
# read_back NAME — the description last read from the test issue, one quoted line each. A line that
# holds the host (with or without its port), the project or a token is not printed.
read_back() {
  local line
  jq -r '
    ([env.TBF_LIVE_GITLAB_HOST, (env.TBF_LIVE_GITLAB_HOST | split(":")[0]),
      env.TBF_LIVE_GITLAB_PROJECT, env.TBF_LIVE_GITLAB_TOKEN, env.TBF_LIVE_GITLAB_VERB_TOKEN]
     | map(select(. != null and . != ""))) as $hidden
    | (.description // "") | split("\n")[] | select(length > 0) | ascii_downcase as $low
    | if any($hidden[]; . as $v | $low | contains($v | ascii_downcase))
      then "(a line holding a variable\u0027s value, not printed)" else tojson end' "$work/raw" \
    | tr -d '\r' >"$work/back"
  while IFS= read -r line; do say "  note  $1 read back: $line"; done <"$work/back"
}
# page_edit NAME EDITOR — B2 and B3: a person edits the issue in the page, then the line is read.
page_edit() {
  local before reply
  raw_issue "$blocked" || { failed "$1" "the issue could not be read"; return 0; }
  before="$(jq -r '.description' "$work/raw")"
  say "  ask   open the issue titled \"$run_label blocked-by\", edit one other word of its description in the $2, save, then press Enter"
  IFS= read -r reply || { say "  note  $1 not run: no answer on standard input"; return 0; }
  raw_issue "$blocked" || { failed "$1" "the issue could not be read"; return 0; }
  if [ "$(jq -r '.description' "$work/raw")" = "$before" ]; then
    say "  note  $1 not run: the description did not change"
    return 0
  fi
  check "$1" "the line is not there unchanged after the edit" line_kept
  has_line || read_back "$1"
}
no_mention() {
  # GitLab writes its system notes after the request.
  sleep 5
  get "projects/$enc/issues/$blocker/notes?per_page=100" "$work/notes" --paginate \
    && jq -e -s 'length > 0 and all(.[]; type == "array") and (add | all(.[]; .body | contains("mentioned in") | not))' "$work/notes" >"$work/jq"
}

# block_verb — `issue block` on an issue of its own: the line is appended, a repeat succeeds, and
# blockedBy reads both blockers back.
block_verb() {
  local n
  created block "$work/body" || return 1
  n="$new_issue"
  bash "$forge" issue block "$n" "$blocker,$plan_issue" \
    && bash "$forge" issue block "$n" "$blocker" \
    && bash "$forge" issue view "$n" --json blockedBy >"$work/view" \
    && holds "$work/view" --argjson a "$plan_issue" --argjson b "$blocker" \
      '.blockedBy.totalCount == 2 and [.blockedBy.nodes[].number] == [$a, $b]'
}

printf 'blocker\n' >"$work/body"
if [ -n "$plan_issue" ] && created blocker "$work/body"; then
  blocker="$new_issue"
  blocked_line="Harness-blocked-by: $plan_issue,$blocker"
  blocked_body="Edit one word of this sentence.

$blocked_line"
  check probe-b1-body-line "a body holding the line did not come back identical" body_identical
  if [ -n "$blocked" ]; then
    if [ "${TBF_LIVE_GITLAB_PAGE_EDIT:-}" = "1" ]; then
      page_edit probe-b2-plain-editor "plain text editor"
      page_edit probe-b3-rich-editor "rich text editor"
    else
      say "  note  probes B2 and B3 not run: set TBF_LIVE_GITLAB_PAGE_EDIT=1 and edit the issue in the page when asked"
    fi
    check probe-b4-no-mention "the blocking issue has a \"mentioned in\" note, or its notes could not be read" no_mention
  fi
  check write-issue-block "forge.sh issue block did not leave both blockers on the issue" block_verb
else
  failed probes-b "the issues for the blocked-by probes could not be made"
fi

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

# --- one change from open to merged, only with TBF_LIVE_GITLAB_MERGE=1 ----------------------------

# step NAME REASON CMD... — check, with status 1 when it failed.
step() {
  local before="$fails"
  check "$@"
  [ "$fails" = "$before" ]
}
merge_issue=""
old_head=""
new_head=""
default_before=""
# The project settings a squash merge that closes its issue depends on, each a check of its own.
merge_preconditions() {
  local before="$fails"
  bash "$forge" repo info --json mergeMethod,squashOption,autocloseIssues,pipelinesMustSucceed >"$work/merge-settings" \
    || { failed merge-settings "the project's settings could not be read"; return 1; }
  check merge-method-ff "the merge method is not fast-forward" holds "$work/merge-settings" '.mergeMethod == "ff"'
  check merge-squash-allowed "the squash setting is \"Do not allow\", or cannot be read" \
    holds "$work/merge-settings" '(.squashOption | type) == "string" and .squashOption != "never"'
  check merge-autoclose-on "auto-close of referenced issues is not on" holds "$work/merge-settings" '.autocloseIssues == true'
  check merge-no-required-pipeline "\"Pipelines must succeed\" is on, or cannot be read" \
    holds "$work/merge-settings" '.pipelinesMustSucceed == false'
  [ "$fails" = "$before" ]
}
# git gets the token from a helper that reads it from the environment, so it is on no command line.
merge_git_setup() {
  git config --global credential.helper '!f() { echo username=oauth2; echo "password=$GITLAB_TOKEN"; }; f' \
    && git config --global user.name tbf-live && git config --global user.email tbf-live@example.invalid
}
# commit_file NAME — one commit that adds the file NAME.
commit_file() {
  printf '%s\n' "$1" >"$1" && git add -- "$1" && git commit -q -m "$1"
}
# default_tip — the commit the default branch is at on the server.
default_tip() {
  git fetch -q --no-tags origin "+refs/heads/$default_branch:refs/remotes/origin/$default_branch" \
    && git rev-parse --verify --quiet "refs/remotes/origin/$default_branch^{commit}"
}
two_commits() {
  local made="$run_label-merge"
  merge_git_setup && default_tip >"$work/tip" \
    && git checkout -q -b "$made" "refs/remotes/origin/$default_branch" \
    && commit_file "$run_label-first.txt" && commit_file "$run_label-second.txt" || return 1
  old_head="$(git rev-parse HEAD)" || return 1
  git push -q origin "refs/heads/$made:refs/heads/$made" || return 1
  merge_branch="$made"
}
merge_create() {
  local ref
  printf 'Closes #%s\n' "$merge_issue" >"$work/merge-body"
  bash "$forge" change create --title "$run_label merge (#$merge_issue)" --body-file "$work/merge-body" \
    --head "$merge_branch" >"$work/ref" || return 1
  ref="$(cat "$work/ref")"
  case "$ref" in */-/merge_requests/*) ;; *) return 1 ;; esac
  merge_iid="${ref##*/}"
  case "$merge_iid" in ""|*[!0-9]*) merge_iid=""; return 1 ;; esac
}
merge_edit() {
  printf 'Closes #%s\n\nEdited by the live suite.\n' "$merge_issue" >"$work/merge-body"
  bash "$forge" change edit --branch "$merge_branch" --body-file "$work/merge-body"
}
default_commit() {
  default_tip >"$work/tip" && git checkout -q --detach "refs/remotes/origin/$default_branch" \
    && commit_file "$run_label-default.txt" && git push -q origin "HEAD:refs/heads/$default_branch"
}
merge_update() {
  bash "$forge" change update-branch "$merge_iid" || return 1
  bash "$forge" change view "$merge_iid" --json headRefOid --jq .headRefOid >"$work/head" || return 1
  new_head="$(cat "$work/head")"
  [ "$new_head" != "$old_head" ]
}
merge_read() {
  get "projects/$enc/merge_requests/$merge_iid" "$work/merge-mr"
}
merge_open() {
  merge_read && holds "$work/merge-mr" '.state == "opened"'
}
# forge.sh refuses the old head itself, from the merge request it reads.
stale_refused() {
  local rc=0
  bash "$forge" change merge "$merge_iid" --squash --match-head-commit "$old_head" >"$work/out" 2>"$work/err" || rc=$?
  [ "$rc" -eq 1 ] && grep -qF -- "the head of merge request $merge_iid moved" "$work/err" && merge_open
}
# The server's own refusal of the old head (probe P2: 409). It is asked only once the merge request
# reads mergeable, so that another reason does not refuse it first.
raw_stale() {
  local tries=0 named=no
  until merge_read && holds "$work/merge-mr" '.detailed_merge_status == "mergeable"'; do
    tries=$((tries + 1))
    [ "$tries" -lt 20 ] || return 1
    sleep 3
  done
  ! send PUT "projects/$enc/merge_requests/$merge_iid/merge" \
    "$(jq -n -c --arg s "$old_head" '{sha: $s, squash: true}')" 2>"$work/err" || return 1
  if grep -qF -- 409 "$work/sent" "$work/err"; then named=yes; fi
  say "  note  raw merge with the old head: the answer names 409: $named"
  merge_open
}
merge_it() {
  default_before="$(default_tip)" || return 1
  bash "$forge" change merge "$merge_iid" --squash --match-head-commit "$new_head"
}
one_commit() {
  local after
  after="$(default_tip)" && [ "$(git log -1 --format=%P "$after")" = "$default_before" ]
}
# GitLab closes the issue after the merge, so read until it shows.
merge_closed() {
  local tries=0
  until bash "$forge" issue view "$merge_issue" --json state,stateReason >"$work/view" \
      && holds "$work/view" '.state == "CLOSED" and .stateReason == "COMPLETED"'; do
    tries=$((tries + 1))
    [ "$tries" -lt 20 ] || return 1
    sleep 3
  done
}
merge_case() {
  merge_preconditions || return 0
  printf 'the issue of the merged change\n' >"$work/body"
  step merge-issue "forge.sh issue create failed" created merge "$work/body" || return 0
  merge_issue="$new_issue"
  step merge-branch "the branch with two commits could not be pushed" two_commits || return 0
  step merge-change-create "forge.sh change create did not make the merge request" merge_create || return 0
  step merge-change-edit "forge.sh change edit failed" merge_edit || return 0
  step merge-default-commit "a commit could not be pushed to the default branch" default_commit || return 0
  step merge-update-branch "forge.sh change update-branch did not move the head" merge_update || return 0
  step merge-stale-head-refused "change merge at the old head was not refused as a moved head" stale_refused || return 0
  step merge-raw-stale-sha "a merge with the old sha was not refused with the change still open" raw_stale || return 0
  step merge-change-merge "forge.sh change merge did not merge the new head" merge_it || return 0
  step merge-one-commit "the default branch did not gain one commit on its previous tip" one_commit || return 0
  step merge-issue-closed "the issue did not read CLOSED and COMPLETED" merge_closed || return 0
}
if [ "${TBF_LIVE_GITLAB_MERGE:-}" = "1" ]; then
  merge_case
else
  say "  note  open-to-merged case not run: set TBF_LIVE_GITLAB_MERGE=1; it leaves commits on the default branch"
fi

# --- a project of its own, only with TBF_LIVE_GITLAB_CREATE=1 -------------------------------------

create_repo() {
  bash "$forge" repo create "$new_name" --private --host gitlab >"$work/made-url"
}
create_origin() {
  [ "$(git remote get-url origin)" = "$(cat "$work/made-url").git" ]
}
create_settings() {
  bash "$forge" repo info --json mergeMethod,squashOption,autocloseIssues >"$work/made-settings" \
    && holds "$work/made-settings" '.mergeMethod == "ff" and .squashOption == "default_on" and .autocloseIssues == true'
}
create_labels() {
  as_verbs bash "$repo_root/bin/setup-labels.sh" \
    && bash "$forge" label list --json name --limit 1000 >"$work/labels" \
    && holds "$work/labels" 'any(.[]; .name == "harness-stop")'
}
create_list() {
  bash "$forge" repo list --host gitlab >"$work/made-list" \
    && cut -f1 "$work/made-list" >"$work/made-paths" \
    && grep -qxF -- "$new_owner/$new_name" "$work/made-paths"
}
create_case() {
  mkdir -p "$work/newrepo" && git init -q "$work/newrepo" && cd "$work/newrepo" \
    || { failed create-scratch "could not make the second scratch repository"; return 0; }
  new_owner="$(jq -r '.username | strings' "$work/user" | tr -d '\r')"
  if [ -z "$new_owner" ]; then
    failed create-repo "the token user's name could not be read, so nothing was created"
  else
    # Set before the call: a POST whose answer is lost may still have made the project.
    new_name="$run_label-new"
    if step create-repo "forge.sh repo create did not create the project" create_repo; then
      check create-origin "origin is not the new project's address" create_origin
      check create-settings "the new project does not have the three merge settings" create_settings
      check create-labels "setup-labels.sh did not make the labels on the new project" create_labels
      check create-list "forge.sh repo list did not list the new project" create_list
    fi
  fi
  cd "$work/repo" || failed setup "could not return to the scratch repository"
}
if [ "${TBF_LIVE_GITLAB_CREATE:-}" = "1" ]; then
  create_case
else
  say "  note  create case not run: set TBF_LIVE_GITLAB_CREATE=1; it creates a private project and deletes it"
fi

finish
