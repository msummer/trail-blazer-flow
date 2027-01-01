#!/usr/bin/env bash
#
# forge-gitlab.sh — the GitLab backend of the forge layer (ADR 0003, docs/reference/forge.md,
# "The GitLab mapping"). Only bin/forge.sh runs this script, from its own directory, after it has
# validated the verb and its arguments; it is never granted a permission entry of its own and never
# invoked by name from a skill. `--host` never reaches it: forge.sh consumes it.
#
# The implemented verbs are the ones listed below. Each reaches GitLab's REST API (`issue
# comment-updated` its GraphQL API) with `glab api` and `jq`, never with another `glab` command,
# so no default of a wrapped command matters; `change update-branch` also fetches, merges and pushes
# with `git`. A read is `api <path> --method GET [--paginate]`,
# except the GraphQL query of `issue comment-updated`, a POST with the query and its variable as JSON
# on stdin. A write (below, "Writes") is one JSON request on stdin. The only files this script itself
# writes are the role cache's; the git commands of `change update-branch` add objects to the
# repository and move remote-tracking refs, and `repo create` adds the `origin` remote. The whole answer is built before it is printed, and a
# call that cannot be read fails the whole verb with nothing on stdout. `glab`'s own stderr passes
# through; the body of a failed call is never printed.
#
#   auth check                   GET user; requires a numeric id and prints `gitlab: signed in`,
#                                never the user document (exit 127 when glab is not installed)
#   repo info --json F [--jq J]  GET projects/:id. nameWithOwner is path_with_namespace, url is
#                                web_url, defaultBranchRef is {name: default_branch or ""};
#                                mergeMethod, squashOption, autocloseIssues, pipelinesMustSucceed and
#                                ciConfigPath are merge_method, squash_option,
#                                autoclose_referenced_issues, only_allow_merge_if_pipeline_succeeds
#                                and ci_config_path, each null when GitLab does not return it
#   repo create NAME V           V is --private, --public or --internal; NAME a name, owner/name or a
#                                nested path. Refused unless the directory is in a git repository with
#                                no `origin` and one of GITLAB_HOST, GITLAB_URI and GITLAB_URL is set
#                                (no default host). GET user, whose web_url must be on that host; with
#                                an owner, GET namespaces/<owner, URL-encoded>, whose full_path must be
#                                the owner asked for (ignoring case), because GitLab reads an owner of
#                                digits as an id; then one POST projects {name, path, visibility,
#                                merge_method: ff, squash_option: default_on,
#                                autoclose_referenced_issues: true, and namespace_id with an owner}.
#                                The answer must have the path and visibility asked for, on that host;
#                                then `git remote add origin <web_url>.git` and print web_url. A merge
#                                setting the answer does not confirm is a stderr line, exit 0.
#   repo list                    needs no `origin` either: GET user, as above, then GET
#                                projects?membership=true&order_by=created_at&sort=desc&per_page=30,
#                                one page. Prints "<path_with_namespace><TAB><web_url>" per project,
#                                every one on the expected host.
#   repo protection P B          GET projects/:id, whose path must be P (ignoring case), then
#                                projects/:id/protected_branches?per_page=100, paged (below)
#   label list --json F [--limit N] [--jq J]
#                                GET projects/:id, for its host, then
#                                projects/:id/labels?per_page=100, paged, parent groups' labels
#                                included, cut to --limit (30 when absent; 0 is refused). F is name,
#                                color (six hex digits, no `#`, or ""), description
#   milestone list P             GET projects/:id, whose path must be P (ignoring case), then
#                                projects/:id/milestones?state=active&per_page=100, one page. Each is
#                                {number: iid, title, description, state: "open", due_on, html_url:
#                                web_url or null}, with no issue counts
#   issue list --state open [--label X]... [--without-label X]... --json F [--limit N] [--jq J]
#                                GET projects/:id/issues?scope=all&state=opened
#                                &order_by=created_at&sort=desc&per_page=100, then &labels=A,B,
#                                then &not[labels]=C,D, paged to the end
#   issue list --direct [--milestone T] --state S [--label X]... --json F [--limit N] [--jq J]
#                                the same, with state=opened, closed or all, and
#                                &milestone=<T, URL-encoded> last
#   issue view N --json F [--jq J]
#                                GET projects/:id/issues/N
#   issue authors                the plain open list, then one line per issue:
#                                "<iid> <association> <username>" (association MISSING for an
#                                author with no usable id; username `unknown` unless it is wholly
#                                [A-Za-z0-9._-])
#   issue label-events N LABEL   GET projects/:id/issues/N/resource_label_events: "<time>
#                                added|removed <actor> <association>" for each add or remove of
#                                LABEL. An event whose label is null (a deleted label) fails the
#                                verb: "cannot tell" is not "no event".
#   issue label-events N LABEL --added-and-closed
#                                "labeled <time> <actor> <association>" for each add of LABEL, and
#                                "closed <time> <actor>" for each closed event of projects/:id/
#                                issues/N/resource_state_events, merged by time. An event whose
#                                label is null is skipped: a deleted label is on no issue, so it
#                                is not an addition of the label the issue carries now.
#   change list --state open|all|merged --json F [--limit N]
#                                GET projects/:id/merge_requests?scope=all&state=<opened|all|merged>
#                                &order_by=created_at&sort=desc&per_page=<N>, one page; with N over
#                                100, per_page=100 paged to the end. An element in another state than
#                                the one asked for fails the verb.
#   change view N --json F [--jq J]
#                                GET projects/:id/merge_requests/N
#   change view --branch B --json F [--jq J]
#                                the list with state=all&source_branch=<B, URL-encoded>, paged; the
#                                newest open match, else the newest, among the merge requests of
#                                branch B whose source project is the target project; exit 1 when
#                                there is none
#   change checks N --json F     the head pipeline and its jobs (below); `none` for no pipeline
#   change checks N --text       the same as name, bucket and link lines; exit 0, 8 pending, 1 failed
#                                or canceled, the lines on stderr when not 0
#   change checks --branch B --watch [--commit SHA]
#                                reads every 10 seconds until the pipeline row is not pending, then
#                                prints the lines; exit 0 when every row is pass or skipping, else 1.
#                                No pipeline is read again up to 6 times, 10 seconds apart, before
#                                it counts as no checks (exit 1, a message on stderr). With --commit,
#                                a read is judged only when the merge request's sha is SHA; any other
#                                read is followed by a 2-second wait, at most 30 of them over the
#                                whole watch, then exit 1, stdout empty, `head-not-shown:` on stderr.
#                                30 times 2 seconds is the choice `change update-branch` makes, not a
#                                measurement. Without --commit the head shown is the one judged
#   ci runs --workflow W --commit SHA --event push --limit N --json F [--jq J]
#                                GET projects/:id/pipelines?sha=SHA&source=push&order_by=id&sort=desc
#                                &per_page=100, paged. W is not used: GitLab has no named workflows.
#   ci run-log ID                the jobs of pipeline ID, then projects/:id/jobs/<job>/trace for each
#                                failed one, under a line naming it
#   issue create --title T (--body B | --body-file P) [--label L]... [--milestone M]
#                                GET projects/:id; with a label, the labels; with a milestone,
#                                projects/:id/milestones?state=active&per_page=100, paged, for the id
#                                of the one titled M; then POST projects/:id/issues. Prints
#                                <project web_url>/-/issues/<iid>
#   change create --title T --body-file P [--head B] [--base C]
#                                GET projects/:id, for its host and the default branch; then POST
#                                projects/:id/merge_requests {title, description, source_branch,
#                                target_branch}, the source being B or else the current branch and
#                                the target C or else the default branch. Prints the answer's
#                                web_url.
#   change edit [--branch B] --body-file P
#                                the merge request of branch B, or of the current branch, found as by
#                                `change view --branch`; then PUT it {description}
#   change update-branch N       GET projects/:id/merge_requests/N, which must be open and from a
#                                branch of this project; then GET projects/:id, whose default branch
#                                must not be that source branch (a project that cannot be read, or
#                                has no default branch, refuses too); `git fetch` of its source and
#                                target branch from origin; the source tip there must be the merge
#                                request's sha. When the target tip is not in it yet: `git merge-tree
#                                --write-tree` and `git commit-tree` (parents: the source tip, then
#                                the target tip), `git push --no-follow-tags origin` of that commit
#                                to the source branch, never forced, so push.followTags sends no tag
#                                along; then the merge request is read until its sha is that commit:
#                                at most 30 reads, 2 seconds apart. A conflict names the files and
#                                pushes nothing. No working-tree file, index or local branch changes.
#                                The push is this script's own, so the plugin's push guard hook,
#                                which reads Bash commands, does not judge it.
#   change merge N --squash --match-head-commit SHA
#                                GET projects/:id/merge_requests/N, which must be open, at SHA and
#                                `mergeable`; then PUT .../merge {sha: SHA, squash: true}, with no
#                                auto-merge key. While detailed_merge_status reads unchecked,
#                                checking, preparing or approvals_syncing it is read again, at most
#                                12 times, 5 seconds apart, each read checking the state and the head
#                                again. The PUT counts when its answer is that merge request, merged
#                                at SHA; otherwise the merge request is read once more: merged at SHA
#                                exits 0 with a stderr note, another head is reported as moved,
#                                anything else is explained by its state and detailed_merge_status,
#                                and an unreadable one says the merge may have been made. Nothing is
#                                decided from glab's error text, and the PUT is never repeated. The
#                                project's squash setting and merge method are not read here: the
#                                doctor checks them. `--merge` and `--rebase` are not supported.
#   issue comment-updated ID     POST graphql: Query.note, with the global id of comment ID as a
#                                variable. Prints when the comment was created, if it was never
#                                edited, else when it was last edited, as UTC whole seconds with a Z:
#                                lastEditedAt when lastEditedBy is set; else createdAt, unless
#                                lastEditedAt is set and differs from updatedAt, then lastEditedAt.
#                                (GitLab answers updatedAt as the lastEditedAt of a comment with no
#                                stored edit time, and a reaction moves updatedAt.) Fails on an
#                                `errors` entry, no note, an id that is not comment ID's (a reply in
#                                a thread is a DiscussionNote), a url on another host, an author.id
#                                that is not a user's global id (a fine-grained token that may not
#                                read users gets null for the author and the editor, with no
#                                `errors` entry, so an edit could be hidden), an answer without
#                                lastEditedBy, an editor without an edit time, and an unreadable
#                                time. find-implementation-work.sh asks this verb only about a url
#                                holding #issuecomment-, or, off GitHub, #note_. It takes a comment
#                                as an approval only when this prints the comment's createdAt.
#   issue comment N (--body B | --body-file P)
#                                GET the issue, then POST projects/:id/issues/N/notes. Prints
#                                <issue web_url>#note_<id>, the url `issue view` gives that comment.
#                                A text whose first word is `approve` or `approved`, in any case, is
#                                not posted: exit 2, no call. An approval is to be a person's comment.
#   issue block N M[,M]...       GET the issue and each M; then PUT the issue {description} with the
#                                blocked-by line (below) holding the old numbers and every M, and
#                                {lock_version} when the read gave one. No PUT when the one line
#                                there holds them already. A number that is 0 or over 10 digits, or N
#                                itself among the M, is refused: exit 2, no call.
#   issue label-add N L          GET the issue and the labels, then PUT the issue {add_labels}
#   issue label-remove N L       GET the issue, then PUT the issue {remove_labels}
#   issue close N                GET the issue; PUT {state_event: close} unless it is closed already
#   label ensure NAME --color C --description D
#                                GET projects/:id and the labels; POST projects/:id/labels when no
#                                label has that exact name, else PUT projects/:id/labels/<id>. A label
#                                of a parent group is left as it is, with one stderr line, exit 0
#
# Writes: exactly `api <path> --method POST|PUT --header 'Content-Type: application/json'
# --input -`, the JSON on stdin, so no title, body or description is an argument of glab. Before any
# write, a read of the issue, the project or the merge request has shown a web_url on the expected
# host; `repo create`, which has no project yet, reads the signed-in user for it. No write is
# retried. (The GraphQL query has the same request shape and writes nothing.) A
# label that does not exist fails `issue label-add` and `issue create` before the write, because
# GitLab would create it. The answer is checked before success is reported, so a request the server
# accepts while dropping a label, a milestone, the blocked-by line, the close, a merge, or a merge
# request's description or branches still fails the verb. When the POST of `issue comment`, `issue
# create`, `change create` or `repo create` fails, or its answer cannot be read, the verb says the
# write may have been made: look before repeating it. `change merge` reads the merge request again
# instead (above).
#
# Text for a description or a note goes through safe_text: every carriage return is deleted and one
# space is put before each line that starts with `/`, so quoted text cannot run as a GitLab quick
# action with the token's rights. Nothing else in the text is changed. `issue block` sends the whole
# description back through it, lines that others wrote included.
#
# Blocked-by line: GitLab's blocking links are a paid feature, so the links of an issue are a line
# `Harness-blocked-by: 12,34` of its description. It is read, carriage returns deleted, as a whole
# line: numbers of 1 to 10 digits without a leading zero, separated by commas alone, trailing spaces
# allowed, in a code block too. The numbers of every such line are read together, ascending; any
# other line is ignored and left as it is. `issue block` puts the result on the last such line and
# deletes the others, or, with none, appends it after a blank line. Whoever may edit the description
# can write the line, so nothing may be approved, skipped, held or merged because of it.
#
# Every `snapshot` verb, `repo protection --rules`, `change merge` with `--merge` or `--rebase`,
# `ci runs` with `--event schedule` and `ci rerun` are not supported here: exit 6, one stderr line,
# before any tool check and without a call. Any other verb not listed above exits 2 the same way.
# On this backend a failed or unreadable call exits 1, never 2.
#
# Branch protection: the rules matching B, by exact name or `*` wildcard, case-sensitively; none
# exits 1. Over all matching rules the answer is {required_status_checks: {strict, contexts},
# allow_force_pushes: {enabled}, push_access_levels, merge_access_levels}: strict is true for the
# merge methods ff and rebase_merge, contexts is ["Pipelines must succeed"] when that project setting
# is on, else [], enabled is true when any matching rule allows a force push, and each level list is
# the distinct access_level values of all of them, null (a user, group or deploy key) kept. There is
# no required_pull_request_reviews: approval rules are paid.
#
# Change fields accepted by --json, and no other: number, title, body, url, state, headRefName,
# headRefOid, baseRefName, author, mergeStateStatus, statusCheckRollup, mergedAt, mergeCommit,
# files, changedFiles.
#   number        the merge request's iid
#   state         opened and locked are OPEN, closed is CLOSED, merged is MERGED
#   author        {login}, with no is_bot key
#   mergeStateStatus
#                 from detailed_merge_status: mergeable CLEAN, conflict DIRTY, need_rebase BEHIND,
#                 unchecked, checking, preparing and approvals_syncing UNKNOWN, every other word
#                 BLOCKED; absent fails the verb
#   statusCheckRollup
#                 the head pipeline alone, as {name, status, conclusion}, or []
#   mergeCommit   {oid} for a merged change (merge_commit_sha, else squash_commit_sha, else sha)
#   files         [{path, changeType, additions, deletions}] from .../diffs; the counts are null for
#                 an empty, collapsed or too large diff, and GitLab's diff limits can leave the list
#                 shorter than changedFiles
#   changedFiles  changes_count as a number, or null when it is absent or not plain digits
# A list element carries no head_pipeline or changes_count, so asking for mergeStateStatus,
# statusCheckRollup or changedFiles costs one read per listed merge request.
#
# Head pipeline: the merge request's head_pipeline is used when its sha is the head commit, or when
# its ref is refs/merge-requests/N/merge and the head commit is a parent of that commit (merged
# results). Any other sha reads as one pending row. A null head_pipeline means no checks only when
# the merge request's pipeline list has none for the head commit; with one listed it is pending. A
# missing key fails the verb: GitLab leaves it out for a user who may not view the pipelines.
#
# Check rows: first one named `pipeline`, then one per job. success is pass; failed fail; canceled
# cancel; skipped skipping; a failed, canceled or manual job with allow_failure is skipping; every
# other status, an unknown one too, is pending.
#
# Issue fields accepted by --json, and no other: number, title, body, url, state, stateReason,
# author, labels, comments, blockedBy, contentEdits, milestone.
#   number        the issue's iid (for `issue view`, it must be the number asked for)
#   title, body   title; description, or ""
#   url           web_url
#   state         opened is OPEN, closed is CLOSED; anything else fails the verb
#   stateReason   closed: COMPLETED when the last `closed` state event names a merge request or a
#                 commit, else NOT_PLANNED. Open: REOPENED when the last state event is
#                 `reopened`, else "". Read from resource_state_events, one call per issue.
#   author        {login: author.username, or null}
#   labels        [{name}]
#   blockedBy     {nodes: [{number}], totalCount}, from the blocked-by lines of the description, with
#                 no further call
#   comments      the issue's notes that are not system notes, oldest first, read from
#                 projects/:id/issues/N/notes, one call per issue. Each is {author:{login},
#                 authorAssociation, body, createdAt, url}: body byte for byte, url
#                 <web_url>#note_<id>. There is deliberately NO includesCreatedEdit key:
#                 bin/find-implementation-work.sh reads `false` there as "never edited", and with
#                 the key absent it asks `issue comment-updated` about the comment.
#   contentEdits  who changed the title or description: one {author:{login}, authorAssociation,
#                 createdAt, what} per system note that records it, oldest first (time, then note
#                 id), what `title` or `description`. From the same notes read as comments. A note
#                 counts when its text, lower-cased and after whitespace and one optional `<p>`,
#                 starts `changed title from ` (title), or `changed the description`, `marked the
#                 checklist item ` or `marked the task ` (description). A checklist note counts
#                 because GitLab writes no separate note for other text changed in the same edit.
#                 login is the username when it is only letters, digits, `.`, `_` and `-`, else
#                 `unknown`. No note text is printed. GitHub's backend has no such field.
#   milestone     null, or {number, title} of the issue's milestone, number being its iid. Asked for,
#                 a milestone of any other shape, or an answer with no `milestone` key, fails the
#                 verb; not asked for, it is not judged.
#
# After paging, `issue list` filters again here (state, every --label present, no --without-label
# present, an exact milestone title), then cuts to --limit (30 when absent; 0 is refused). A label
# or milestone spelled `none` or `any`, in any case, is refused: GitLab gives those words a meaning.
#
# authorAssociation comes from the author's access level on the project, read from
# projects/:id/members/all?per_page=100&user_ids[]=…, at most 50 ids per call, and matched on the
# user id. Levels match exactly: 50 is OWNER, 40 is MEMBER, 30 is COLLABORATOR, everything else is
# NONE. So is a user absent from the answer, one whose state is not `active`, and one whose
# membership_state is present and not `active`; an id listed twice takes the lower level.
#
# Label events: <association> is the role of the event's user, matched as for a comment author but
# always read from the member list, never from the role cache: OWNER, MEMBER, COLLABORATOR or NONE,
# or MISSING when the event has no usable user id. It is the role held now, not at the time of the
# event. No member call is made when no printed event has a user id. A failed or unreadable member
# call fails the verb.
# A trusted association is necessary for an approval, never proof of one: a label event names the
# label's PRESENT name, and whoever may edit labels can rename one, so an event can read as
# plan-approved although its user added another label. So bin/find-implementation-work.sh takes the
# approval on this backend from a comment, not from the label.
#
# Role cache: off unless the caller sets HARNESS_FORGE_CACHE_DIR to a directory it owns
# (bin/harness-status.sh does, for one run). Without it every verb reads the roles afresh. One file
# per user, gitlab-role-<id>.json, holds {scope, id, role, read_at}: scope is the project url (the
# part of the issues' web_url before /-/), read_at is jq's `now` taken just before the member
# lookup starts, one value for every entry of that lookup, so a slow answer or a late write does
# not make a role look newer; when it cannot be taken, nothing is stored. Only roles from a
# successful, validated member answer are written, NONE for an id it did not list included, each
# through a temporary file and mv. The role is read fresh instead when:
#   - the directory is not an absolute path to a directory of this user, is a symlink, or `ls -ld`
#     does not report drwx------ for it (a trailing @ or . allowed, + not). One stderr line.
#   - the file is not a regular file, is a symlink, or does not hold one object
#   - scope or id differs, or role is not one of the four words
#   - the age is not 0 to 900 seconds (a future time is ignored)
#   - the issues of one answer do not all give the same, non-empty scope
# A cache that cannot be read or written never fails a verb.
#
# Timestamps: only YYYY-MM-DDTHH:MM:SS, an optional fraction, then Z or ±HH:MM is accepted, and it
# is printed as UTC whole seconds with a Z, the form callers compare as strings.
#
# Host: glab falls back to gitlab.com when it has no signed-in host for the directory, which would
# reach a same-named project there. So every web_url checked must be an http(s) url on the expected
# host: the first non-empty of GITLAB_HOST, GITLAB_URI and GITLAB_URL, else the host of the origin
# remote. The project, issue, comment, merge request, run and job answers are checked. An empty list
# carries no url, so for `issue list`, `issue authors`, `change list`, `change view --branch`,
# `ci runs` and `ci run-log` it costs one more read, of projects/:id, whose web_url is checked.
# `label list`, `milestone list`, `repo protection`, `issue create`, `label ensure` and `change
# create` read that project on every call, `change edit`, `change update-branch` and `change merge`
# read their merge request (`change update-branch` the project too), `repo create` and `repo list`
# read the signed-in user, and the other writes read their issue. `issue label-events`, and the diffs,
# pipelines and commit read after a checked merge request, are not checked.
#
# --jq J runs `jq -rc` over the answer, a null result printing an empty line.
#
# Exit codes: 0 the answer is on stdout, or the write was made or was not needed; 1 a call or a git
# command failed or returned something unreadable, a label or milestone to be set does not exist, an
# answer does not show the change, there is no merge request for a branch, HEAD is detached where a
# branch is needed, a needed default branch is missing, `change update-branch` found the merge request
# not open, from another project, from the default branch or moved, found a conflict, or did not see
# its push shown, `change merge` did not merge (not open, moved, not mergeable, or a PUT that left it
# unmerged or unreadable), `repo create` found no git repository or an `origin` already, got another
# namespace, lost or could not read its POST, got another path or visibility back, or could not set
# `origin`, `change checks --text` or `--watch` saw a failed or canceled check, or `--watch --commit`
# did not see that commit shown as the head;
# 2 a usage error, an unsupported field, a verb not implemented, an approval text given to `issue
# comment`, or a number `issue block` does not take; 6 a verb or merge method not supported on this
# backend; 8 `change checks --text` with a check pending; 127 `auth check` without glab.
# Requires: glab (signed in to the project's host), jq, and git for the origin remote, the current
# branch and `repo create`; git 2.38 or newer, with push access to origin, and tr for `change update-branch`; sleep for
# --watch, that verb and `change merge`; mktemp, ls, mv and rm when a cache directory is set.
set -uo pipefail
export LC_ALL=C
# With this set, glab prints the HTTP requests and responses, headers included, to stderr.
unset GLAB_DEBUG_HTTP

# die MESSAGE: a usage error, an unsupported field or verb, a text that is not posted, or a number
# `issue block` does not take.
die() {
  echo "forge-gitlab.sh: $1" >&2
  exit 2
}

# fail MESSAGE: a call failed or was unreadable. Inside $( ) this leaves only the subshell, so
# every capture of a function that can fail is followed by `|| exit 1`.
fail() {
  echo "forge-gitlab.sh: $1" >&2
  exit 1
}

# The jq definitions the verbs share. JSON documents reach jq on stdin, never as an argument: a long
# comment thread can exceed the argument limit.
JQ_DEFS='
def posint: type == "number" and . >= 1 and . == floor;
def plain_name: type == "string" and length > 0 and (explode | all(.[]; (. >= 48 and . <= 57) or (. >= 65 and . <= 90) or (. >= 97 and . <= 122) or . == 45 or . == 46 or . == 95));
def username: (.username? // null) | if plain_name then . else "unknown" end;
def body_lines: (. // "") | split("\r") | add // "" | split("\n");
def blocked_line: test("\\AHarness-blocked-by: [1-9][0-9]{0,9}(,[1-9][0-9]{0,9})* *\\z");
def blocked_numbers: [ body_lines[] | select(blocked_line) | scan("[0-9]+") | tonumber ] | unique;
def edit_kind:
  ascii_downcase | sub("\\A\\s*(<p>)?"; "")
  | if startswith("changed title from ") then "title"
    elif startswith("changed the description") or startswith("marked the checklist item ") or startswith("marked the task ") then "description"
    else null end;
def author_key: if (.author | type) == "object" and (.author.id | posint) then (.author.id | floor | tostring) else "" end;
def user_key: if (.user | type) == "object" and (.user.id | posint) then (.user.id | floor | tostring) else "" end;
def association($roles): user_key as $k | if $k == "" then "MISSING" else ($roles[$k] // "NONE") end;
def urlhost:
  if type != "string" then ""
  else ascii_downcase
    | (if startswith("https://") then .[8:] elif startswith("http://") then .[7:] else "" end)
    | (split("/")[0] // "") | (split("@")[-1] // "")
    | if startswith("[") then (split("]")[0] + "]") else (split(":")[0] // "") end
  end;
def ghtime:
  if type == "string" and test("\\A[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}(\\.[0-9]+)?(Z|[+-][0-9]{2}:[0-9]{2})\\z")
  then (.[0:19] + "Z" | fromdateiso8601) as $t
    | (if endswith("Z") then 0
       else .[-6:] as $o
         | (($o[1:3] | tonumber) * 3600 + ($o[4:6] | tonumber) * 60) * (if $o[0:1] == "-" then -1 else 1 end)
       end) as $off
    | ($t - $off) | todate
  else error("unreadable timestamp") end;
'

# one_object TEXT: TEXT as one JSON object, or status 1 when it is anything else.
one_object() {
  jq -c -s 'if length == 1 and (.[0] | type) == "object" then .[0] else error("not one object") end' <<<"$1" 2>/dev/null
}

# api_one PATH: one GET that returns one JSON object. Prints it, or fails the verb.
api_one() {
  local out
  out="$(glab api "$1" --method GET </dev/null)" || fail "GET $1 failed"
  one_object "$out" || fail "GET $1 did not return one JSON object"
}

# api_list PATH: a GET returning a JSON array of objects, paged to the end. One merged array and one
# array per page are both accepted. Empty output is a failure, never an empty list.
api_list() {
  local out
  out="$(glab api "$1" --method GET --paginate </dev/null)" || fail "GET $1 failed"
  jq -c -s 'if length > 0 and all(.[]; type == "array") and all(.[][]; type == "object") then add else error("not an array of objects") end' <<<"$out" 2>/dev/null \
    || fail "GET $1 did not return a JSON array of objects"
}

# api_page PATH: one unpaged GET returning a JSON array of objects, so the first page only.
api_page() {
  local path="$1" out
  out="$(glab api "$path" --method GET </dev/null)" || fail "GET $path failed"
  jq -c -s 'if length == 1 and (.[0] | type) == "array" and all(.[0][]; type == "object") then .[0] else error("not an array of objects") end' <<<"$out" 2>/dev/null \
    || fail "GET $path did not return a JSON array of objects"
}

# api_text PATH: one GET that returns plain text, passed on unchanged.
api_text() {
  local path="$1"
  glab api "$path" --method GET </dev/null || fail "GET $path failed"
}

# api_write METHOD PATH JSON: the one request with a body, the JSON on stdin, for every write and for
# the GraphQL query. Prints the answer, one JSON object.
# Returns 1, saying nothing, when the call fails or the answer is anything else, so the caller can
# say what a lost answer leaves open. Never retried.
api_write() {
  local out
  out="$(glab api "$2" --method "$1" --header 'Content-Type: application/json' --input - <<<"$3")" || return 1
  one_object "$out"
}

# safe_text: reads text on stdin and prints it as one JSON string that runs no GitLab quick action.
# Carriage returns go first, because GitLab deletes them, which can bring a `/` to the start of a
# line. Then each line starting with `/` gets one space in front. There is no list of commands and
# no Markdown parsing, so a line in a code block is changed too.
safe_text() {
  jq -R -s -c 'split("\r") | join("") | split("\n") | map(if startswith("/") then " " + . else . end) | join("\n")'
}

# body_text FLAG VALUE: the text of `--body VALUE` or of the file `--body-file VALUE`, through
# safe_text.
body_text() {
  if [ "$1" = "--body-file" ]; then
    safe_text <"$2"
  else
    printf '%s' "$2" | safe_text
  fi
}

# plain_number DIGITS: without leading zeros.
plain_number() {
  local n="$1"
  while [ "${n#0}" != "$n" ]; do n="${n#0}"; done
  printf '%s' "${n:-0}"
}

# host_of URL: the host, lower-cased, without scheme, user, port or path. An scp-style
# user@host:path reads the same way.
host_of() {
  local u="$1"
  case "$u" in
    *://*) u="${u#*://}" ;;
  esac
  u="${u%%/*}"
  u="${u##*@}"
  case "$u" in
    "["*) u="${u%%]*}]" ;;
    *) u="${u%%:*}" ;;
  esac
  printf '%s' "$u" | tr 'A-Z' 'a-z'
}

# need_host: sets expected_host, or fails the verb. Call it in the current shell.
expected_host=""
need_host() {
  local url="${GITLAB_HOST:-${GITLAB_URI:-${GITLAB_URL:-}}}"
  if [ -z "$url" ]; then
    url="$(git remote get-url origin 2>/dev/null)" || url=""
  fi
  expected_host="$(host_of "$url")"
  [ -n "$expected_host" ] || fail "cannot tell which GitLab host this repository is on — set GITLAB_HOST to the project's host"
}

wrong_host() {
  fail "an answer's web_url is not on the expected GitLab host — set GITLAB_HOST to the project's host"
}

# check_hosts ARRAY: every element's web_url is on the expected host.
check_hosts() {
  jq -e --arg host "$expected_host" "$JQ_DEFS"'all(.[]; (.web_url | urlhost) == $host)' <<<"$1" >/dev/null 2>&1 || wrong_host
}

# read_project: GET projects/:id, checked for its shape and its host. Prints it.
read_project() {
  local project
  project="$(api_one "projects/:id")" || exit 1
  jq -e '(.path_with_namespace | type) == "string" and ((.default_branch | type) == "string" or .default_branch == null)' \
    <<<"$project" >/dev/null 2>&1 || fail "GitLab returned a project this backend cannot read"
  jq -e --arg host "$expected_host" "$JQ_DEFS"'(.web_url | urlhost) == $host' <<<"$project" >/dev/null 2>&1 || wrong_host
  printf '%s\n' "$project"
}

# check_empty ARRAY: an empty list carries no web_url, so the project itself is read and its host
# compared. Give it the answer as GitLab sent it, before any filter of this script.
check_empty() {
  jq -e 'length == 0' <<<"$1" >/dev/null 2>&1 || return 0
  read_project >/dev/null
}

# check_issues ARRAY: every raw issue has the shape the mapping reads, and is on the expected host.
check_issues() {
  jq -e "$JQ_DEFS"'
    all(.[]; (.iid | posint) and (.title | type) == "string"
             and ((.description | type) == "string" or .description == null)
             and (.state == "opened" or .state == "closed")
             and (.labels | type) == "array" and all(.labels[]; type == "string"))' <<<"$1" >/dev/null 2>&1 \
    || fail "GitLab returned an issue this backend cannot read"
  check_hosts "$1"
}

# read_roles IDS: IDS is one user id per line (digits). Prints {"<id>": "<role>"} for every
# member the server returned; an id it did not return is absent, and the reader takes NONE.
read_roles() {
  local id chunk="" n=0 page members=""
  for id in $1; do
    chunk="$chunk&user_ids[]=$id"
    n=$((n + 1))
    if [ "$n" -eq 50 ]; then
      page="$(api_list "projects/:id/members/all?per_page=100$chunk")" || exit 1
      members="$members$page
"
      chunk=""
      n=0
    fi
  done
  if [ "$n" -gt 0 ]; then
    page="$(api_list "projects/:id/members/all?per_page=100$chunk")" || exit 1
    members="$members$page
"
  fi
  jq -c -s '
    def rank:
      if .state != "active" then 0
      elif has("membership_state") and .membership_state != "active" then 0
      elif .access_level == 50 then 50
      elif .access_level == 40 then 40
      elif .access_level == 30 then 30
      else 0 end;
    (add // [])
    | if all(.[]; (.id | type) == "number" and (.access_level | type) == "number") then . else error("member") end
    | map({key: (.id | tostring), rank: rank})
    | group_by(.key)
    | map({key: .[0].key,
           value: (map(.rank) | min
                   | if . == 50 then "OWNER" elif . == 40 then "MEMBER" elif . == 30 then "COLLABORATOR" else "NONE" end)})
    | from_entries' <<<"$members" 2>/dev/null || fail "the member list is not readable"
}

ROLE_CACHE_TTL=900

# usable_cache_dir: prints HARNESS_FORGE_CACHE_DIR when its entries can be trusted, else fails.
usable_cache_dir() {
  local dir="$HARNESS_FORGE_CACHE_DIR" mode
  # With a trailing / or /. the symlink test and ls would look at the link's target.
  while :; do
    case "$dir" in
      ?*/) dir="${dir%/}" ;;
      ?*/.) dir="${dir%/.}" ;;
      *) break ;;
    esac
  done
  case "$dir" in
    /*) ;;
    *) return 1 ;;
  esac
  [ ! -L "$dir" ] && [ -O "$dir" ] || return 1
  mode="$(ls -ld "$dir" 2>/dev/null)" || return 1
  # The leading d is what makes this a directory.
  case "${mode%% *}" in
    drwx------|drwx------@|drwx------.) printf '%s' "$dir" ;;
    *) return 1 ;;
  esac
}

# scope_of ISSUES: the project url that every issue's web_url starts with (the part before /-/),
# or nothing when they do not all give the same one.
scope_of() {
  jq -r '[.[].web_url | if contains("/-/") then split("/-/")[0] else "" end] | unique
    | if length == 1 then .[0] else "" end' <<<"$1" 2>/dev/null | tr -d '\r'
}

# cached_role FILE SCOPE ID: prints the role of a usable entry, or nothing.
cached_role() {
  [ ! -L "$1" ] && [ -f "$1" ] || return 0
  jq -r -s --arg scope "$2" --arg id "$3" --argjson ttl "$ROLE_CACHE_TTL" '
    (if length == 1 then .[0] else empty end)
    | select(.scope == $scope and .id == ($id | tonumber))
    | select(.role == "OWNER" or .role == "MEMBER" or .role == "COLLABORATOR" or .role == "NONE")
    | (now - .read_at) as $age
    | select($age >= 0 and $age <= $ttl)
    | .role' "$1" 2>/dev/null | tr -d '\r'
}

# store_role DIR SCOPE ID ROLE READ_AT: writes one entry through a temporary file and mv. Best
# effort.
store_role() {
  local target="$1/gitlab-role-$3.json" tmp
  # mv would move the file into a directory, or through a link to one, instead of replacing it.
  [ ! -d "$target" ] || return 0
  tmp="$(mktemp "$1/.role.XXXXXX" 2>/dev/null)" || return 0
  { jq -n -c --arg scope "$2" --arg id "$3" --arg role "$4" --argjson at "$5" \
      '{scope: $scope, id: ($id | tonumber), role: $role, read_at: $at}' >"$tmp" 2>/dev/null \
    && mv -f "$tmp" "$target" 2>/dev/null; } || rm -f "$tmp"
}

# lookup_roles IDS ISSUES: IDS as for read_roles, ISSUES the raw issues the answer is built from.
# Prints {"<id>": "<role>"}, taking what it can from the role cache and reading the rest.
lookup_roles() {
  local id role dir="" scope="" hits="" ask="" fresh at=""
  if [ -n "$1" ] && [ -n "${HARNESS_FORGE_CACHE_DIR:-}" ]; then
    if dir="$(usable_cache_dir)"; then
      scope="$(scope_of "$2")" || scope=""
      [ -n "$scope" ] || dir=""
    else
      dir=""
      echo "forge-gitlab.sh: HARNESS_FORGE_CACHE_DIR is not a private directory of this user, so no role is cached" >&2
    fi
  fi
  for id in $1; do
    role=""
    if [ -n "$dir" ]; then
      role="$(cached_role "$dir/gitlab-role-$id.json" "$scope" "$id")" || role=""
    fi
    if [ -n "$role" ]; then
      hits="$hits{\"$id\":\"$role\"}
"
    else
      ask="$ask$id
"
    fi
  done
  # Before the calls: the entries written below age from here.
  if [ -n "$dir" ]; then at="$(jq -n now 2>/dev/null | tr -d '\r')" || at=""; fi
  fresh="$(read_roles "$ask")" || exit 1
  if [ -n "$dir" ] && [ -n "$at" ]; then
    for id in $ask; do
      role="$(jq -r --arg id "$id" '.[$id] // "NONE"' <<<"$fresh" | tr -d '\r')" \
        && store_role "$dir" "$scope" "$id" "$role" "$at"
    done
  fi
  jq -c -s 'add // {}' <<<"$hits$fresh" || fail "could not build the role list"
}

# wants FIELDS NAME: NAME is among the comma-separated FIELDS.
wants() {
  case ",$1," in
    *",$2,"*) return 0 ;;
  esac
  return 1
}

# check_fields VERB FIELDS ALLOWED: every name in FIELDS is one of the space-separated ALLOWED.
check_fields() {
  local f rest="$2,"
  while [ -n "$rest" ]; do
    f="${rest%%,*}"
    rest="${rest#*,}"
    case " $3 " in
      *" $f "*) ;;
      *) die "$1: unknown JSON field '$f' (the GitLab backend knows: $3)" ;;
    esac
  done
}

ISSUE_FIELDS="number title body url state stateReason author labels comments blockedBy contentEdits milestone"

# render_issues ARRAY FIELDS: the raw issues as the contract's issue objects, cut to FIELDS. Notes
# and state events are read only when a field needs them, and only for the issues in ARRAY.
# `comments` and `contentEdits` come from one notes read, and roles are looked up only for the
# authors of the parts asked for.
render_issues() {
  local raw="$1" fields="$2" numbers n answer line stream="" ids roles="{}"
  # A milestone is judged only when it is asked for: null, or an object with an iid and a title. An
  # answer with no milestone key is unreadable too, since it would read as "no milestone".
  if wants "$fields" milestone; then
    jq -e "$JQ_DEFS"'all(.[]; has("milestone") and (.milestone == null or ((.milestone | type) == "object"
          and (.milestone.iid | posint) and (.milestone.title | type) == "string")))' <<<"$raw" >/dev/null 2>&1 \
      || fail "GitLab returned an issue milestone this backend cannot read"
  fi
  if wants "$fields" comments || wants "$fields" contentEdits || wants "$fields" stateReason; then
    numbers="$(jq -r '.[].iid | floor' <<<"$raw" | tr -d '\r')" || fail "could not read the issue numbers"
    for n in $numbers; do
      if wants "$fields" comments || wants "$fields" contentEdits; then
        answer="$(api_list "projects/:id/issues/$n/notes?order_by=created_at&sort=asc&per_page=100")" || exit 1
        line="$(jq -c --argjson n "$n" "$JQ_DEFS"'
          if all(.[]; (.id | type) == "number" and (.body | type) == "string"
                      and (.created_at | type) == "string" and (.system | type) == "boolean")
          then {iid: $n, notes: [.[] | select(.system == false)]}
               + {edits: [.[] | select(.system == true) | select((.body | edit_kind) != null)]}
          else error("note") end' <<<"$answer" 2>/dev/null)" || fail "the notes of issue $n are not readable"
        stream="$stream$line
"
      fi
      if wants "$fields" stateReason; then
        answer="$(api_list "projects/:id/issues/$n/resource_state_events?per_page=100")" || exit 1
        line="$(jq -c --argjson n "$n" '
          if all(.[]; (.id | type) == "number" and (.state | type) == "string" and (.created_at | type) == "string")
          then {iid: $n, events: .}
          else error("event") end' <<<"$answer" 2>/dev/null)" || fail "the state events of issue $n are not readable"
        stream="$stream$line
"
      fi
    done
  fi
  if wants "$fields" comments || wants "$fields" contentEdits; then
    ids="$(jq -r -n --arg fields "$fields" "$JQ_DEFS"'
      ($fields | split(",")) as $f
      | [ inputs
          | (if ($f | index("comments")) != null then .notes? // [] else [] end)
            + (if ($f | index("contentEdits")) != null then .edits? // [] else [] end)
          | .[] | author_key | select(. != "") ]
      | unique | .[]' <<<"$stream" | tr -d '\r')" \
      || fail "could not read the note authors"
    roles="$(lookup_roles "$ids" "$raw")" || exit 1
  fi
  jq -n -c --arg fields "$fields" "$JQ_DEFS"'
    def reason($state; $events):
      ($events | sort_by([(.created_at | ghtime), .id])) as $ev
      | if $state == "opened" then (if ($ev | last | .state) == "reopened" then "REOPENED" else "" end)
        else ([ $ev[] | select(.state == "closed") ] | last) as $c
          | (if $c != null and ($c.source_merge_request_id != null or $c.source_commit != null)
             then "COMPLETED" else "NOT_PLANNED" end)
        end;
    def comments($web; $roles):
      [ .[] | {t: (.created_at | ghtime), id: .id, n: .} ]
      | sort_by([.t, .id])
      | map({author: {login: (.n.author.username? // null)},
             authorAssociation: ($roles[(.n | author_key)] // "NONE"),
             body: .n.body,
             createdAt: .t,
             url: ($web + "#note_" + (.id | tostring))});
    def content_edits($roles):
      [ .[] | {t: (.created_at | ghtime), id: .id, n: .} ]
      | sort_by([.t, .id])
      | map({author: {login: (.n.author | username)},
             authorAssociation: ($roles[(.n | author_key)] // "NONE"),
             createdAt: .t,
             what: (.n.body | edit_kind)});
    input as $issues | input as $roles
    | [inputs] as $extra
    | ($fields | split(",")) as $f
    # A map is empty when its field is not asked for, so the other part of the notes is not judged.
    | (if ($f | index("comments")) == null then {}
       else $extra | map(select(has("notes")) | {key: (.iid | tostring), value: .notes}) | from_entries end) as $notes
    | (if ($f | index("contentEdits")) == null then {}
       else $extra | map(select(has("edits")) | {key: (.iid | tostring), value: .edits}) | from_entries end) as $edits
    | ($extra | map(select(has("events")) | {key: (.iid | tostring), value: .events}) | from_entries) as $events
    | [ $issues[]
        | (.iid | floor | tostring) as $k
        | { number: (.iid | floor),
            title: .title,
            body: (.description // ""),
            url: .web_url,
            state: (if .state == "opened" then "OPEN" else "CLOSED" end),
            stateReason: reason(.state; $events[$k] // []),
            author: {login: (.author.username? // null)},
            labels: [ .labels[] | {name: .} ],
            blockedBy: (.description | blocked_numbers | {nodes: map({number: .}), totalCount: length}),
            comments: (.web_url as $web | $notes[$k] // [] | comments($web; $roles)),
            contentEdits: ($edits[$k] // [] | content_edits($roles)),
            # Built for every issue, asked for or not, so it must yield one value for any shape.
            milestone: (.milestone | if type == "object" then {number: (.iid | if type == "number" then floor else null end), title: .title} else null end) }
        | with_entries(select(.key as $x | $f | index($x))) ]' <<<"$raw
$roles
$stream" 2>/dev/null || fail "could not build the answer (an unreadable timestamp, for one)"
}

# emit DOC JQ_GIVEN FILTER: prints the answer, or what FILTER makes of it. The newline before the
# closing parenthesis keeps a filter ending in a comment from swallowing it.
emit() {
  local out
  if [ "$2" -eq 0 ]; then
    printf '%s\n' "$1"
    return 0
  fi
  out="$(jq -rc "($3
) | if . == null then \"\" else . end" <<<"$1" && printf x)" || fail "the --jq filter failed"
  printf '%s' "${out%x}"
}

# not_reserved FLAG VALUE: GitLab reads the label or milestone `none` and `any` as "no value" and
# "any value".
not_reserved() {
  case "$2" in
    [Nn][Oo][Nn][Ee]|[Aa][Nn][Yy]) die "issue list: $1 '$2' is a reserved word on GitLab" ;;
  esac
}

issue_list() {
  local direct=0 state="" json="" limit=30 jqf="" have_jq=0 milestone="" have_milestone=0 with="" without=""
  local path encoded all issues rendered
  while [ "$#" -gt 0 ]; do
    if [ "$1" = "--direct" ]; then
      direct=1
      shift
      continue
    fi
    [ "$#" -ge 2 ] || die "issue list: $1 needs a value"
    case "$1" in
      --state) state="$2" ;;
      --label) not_reserved "$1" "$2"; with="$with${with:+,}$2" ;;
      --without-label) not_reserved "$1" "$2"; without="$without${without:+,}$2" ;;
      --milestone) not_reserved "$1" "$2"; milestone="$2"; have_milestone=1 ;;
      --json) json="$2" ;;
      --limit) limit="$2" ;;
      --jq) jqf="$2"; have_jq=1 ;;
      *) die "issue list: unknown argument '$1'" ;;
    esac
    shift 2
  done
  case "$state" in
    open) state="opened" ;;
    closed|all) [ "$direct" -eq 1 ] || die "issue list: --state $state is not supported" ;;
    *) die "issue list: --state $state is not supported" ;;
  esac
  case "$limit" in
    ""|*[!0-9]*) die "issue list: --limit must be a number" ;;
  esac
  while [ "${limit#0}" != "$limit" ]; do limit="${limit#0}"; done
  [ -n "$limit" ] || die "issue list: --limit 0 is not supported"
  check_fields "issue list" "$json" "$ISSUE_FIELDS"
  need_host

  path="projects/:id/issues?scope=all&state=$state&order_by=created_at&sort=desc&per_page=100"
  [ -z "$with" ] || path="$path&labels=$with"
  [ -z "$without" ] || path="$path&not[labels]=$without"
  if [ "$have_milestone" -eq 1 ]; then
    encoded="$(jq -rn --arg t "$milestone" '$t | @uri' | tr -d '\r')" || fail "could not encode the milestone title"
    path="$path&milestone=$encoded"
  fi
  all="$(api_list "$path")" || exit 1
  check_empty "$all"
  check_issues "$all"
  # The same filters again, so a server that ignores or reinterprets one cannot widen the answer.
  issues="$(jq -c --arg state "$state" --arg with "$with" --arg without "$without" \
    --arg milestone "$milestone" --argjson have_milestone "$have_milestone" --arg limit "$limit" '
    [ .[]
      | select($state == "all" or .state == $state)
      | .labels as $l
      | select(all($with | split(",")[]; . as $w | $l | index($w) != null))
      | select(all($without | split(",")[]; . as $w | $l | index($w) == null))
      | select($have_milestone == 0 or (.milestone.title? == $milestone)) ]
    | .[0:($limit | tonumber)]' <<<"$all" 2>/dev/null)" || fail "could not filter the issue list"
  rendered="$(render_issues "$issues" "$json")" || exit 1
  emit "$rendered" "$have_jq" "$jqf"
}

# read_issue NUMBER: the issue, checked for its shape, its host and its number. Prints it. Every
# write to an issue starts here.
read_issue() {
  local number="$1" issue
  issue="$(api_one "projects/:id/issues/$number")" || exit 1
  check_issues "[$issue]"
  jq -e --arg n "$number" '.iid == ($n | tonumber)' <<<"$issue" >/dev/null 2>&1 \
    || fail "GitLab answered for a different issue than number $number"
  printf '%s\n' "$issue"
}

issue_view() {
  [ "$#" -ge 1 ] || die "issue view: an issue number is required"
  local number="$1" json="" jqf="" have_jq=0 issue rendered doc
  shift
  while [ "$#" -gt 0 ]; do
    [ "$#" -ge 2 ] || die "issue view: $1 needs a value"
    case "$1" in
      --json) json="$2" ;;
      --jq) jqf="$2"; have_jq=1 ;;
      *) die "issue view: unknown argument '$1'" ;;
    esac
    shift 2
  done
  case "$number" in
    ""|*[!0-9]*) die "issue view: '$number' is not an issue number" ;;
  esac
  while [ "${number#0}" != "$number" ]; do number="${number#0}"; done
  [ -n "$number" ] || number=0
  check_fields "issue view" "$json" "$ISSUE_FIELDS"
  need_host

  issue="$(read_issue "$number")" || exit 1
  rendered="$(render_issues "[$issue]" "$json")" || exit 1
  doc="$(jq -c '.[0]' <<<"$rendered")" || fail "could not build issue $number"
  emit "$doc" "$have_jq" "$jqf"
}

issue_authors() {
  [ "$#" -eq 0 ] || die "issue authors takes no arguments"
  local all open ids roles lines
  need_host
  all="$(api_list "projects/:id/issues?scope=all&state=opened&order_by=created_at&sort=desc&per_page=100")" || exit 1
  check_empty "$all"
  check_issues "$all"
  open="$(jq -c '[.[] | select(.state == "opened")]' <<<"$all")" || fail "could not filter the issue list"
  ids="$(jq -r "$JQ_DEFS"'[.[] | author_key | select(. != "")] | unique | .[]' <<<"$open" | tr -d '\r')" \
    || fail "could not read the issue authors"
  roles="$(lookup_roles "$ids" "$open")" || exit 1
  lines="$(jq -r -n "$JQ_DEFS"'
    input as $issues | input as $roles
    | $issues[]
    | author_key as $k
    | "\(.iid | floor) \(if $k == "" then "MISSING" else ($roles[$k] // "NONE") end) \(.author | username)"' <<<"$open
$roles" | tr -d '\r')" || fail "could not build the author list"
  [ -z "$lines" ] || printf '%s\n' "$lines"
}

issue_label_events() {
  [ "$#" -ge 2 ] || die "issue label-events: a number and a label are required"
  local number="$1" label="$2" both=0 events states ids roles lines
  if [ "$#" -eq 3 ] && [ "$3" = "--added-and-closed" ]; then
    both=1
  elif [ "$#" -ne 2 ]; then
    die "issue label-events: unknown argument '$3'"
  fi
  case "$number" in
    ""|*[!0-9]*) die "issue label-events: '$number' is not an issue number" ;;
  esac

  events="$(api_list "projects/:id/issues/$number/resource_label_events?per_page=100")" || exit 1
  jq -e 'all(.[]; (.id | type) == "number" and (.created_at | type) == "string" and (.action == "add" or .action == "remove"))' \
    <<<"$events" >/dev/null 2>&1 || fail "the label events of issue $number are not readable"
  if [ "$both" -eq 1 ]; then
    states="$(api_list "projects/:id/issues/$number/resource_state_events?per_page=100")" || exit 1
    jq -e 'all(.[]; (.id | type) == "number" and (.state | type) == "string" and (.created_at | type) == "string")' \
      <<<"$states" >/dev/null 2>&1 || fail "the state events of issue $number are not readable"
  fi
  # The users of the events that will be printed. read_roles, not lookup_roles: these roles decide
  # an approval, so no cache is read or written.
  ids="$(jq -r --arg label "$label" --argjson both "$both" "$JQ_DEFS"'
    [ .[] | select((.label | type) == "object" and .label.name == $label)
      | select($both == 0 or .action == "add") | user_key | select(. != "") ] | unique | .[]' <<<"$events" 2>/dev/null | tr -d '\r')" \
    || fail "could not read the users of the label events of issue $number"
  roles="$(read_roles "$ids")" || exit 1
  if [ "$both" -eq 0 ]; then
    lines="$(jq -r -n --arg label "$label" "$JQ_DEFS"'
      input as $labels | input as $roles
      | $labels
      | if any(.[]; (.label | type) != "object" or (.label.name | type) != "string") then error("unnamed label") else . end
      | [ .[] | select(.label.name == $label)
          | {t: (.created_at | ghtime), id, what: (if .action == "add" then "added" else "removed" end),
             who: (.user | username), role: association($roles)} ]
      | sort_by([.t, .id]) | .[] | "\(.t) \(.what) \(.who) \(.role)"' <<<"$events
$roles" 2>/dev/null | tr -d '\r')" \
      || fail "an event of issue $number names no label or has an unreadable time, so its label history cannot be told"
  else
    lines="$(jq -r -n --arg label "$label" "$JQ_DEFS"'
      input as $labels | input as $states | input as $roles
      | [ ($labels[] | select(.action == "add" and (.label | type) == "object" and .label.name == $label)
           | {e: "labeled", t: (.created_at | ghtime), id, who: (.user | username), role: association($roles)}),
          ($states[] | select(.state == "closed")
           | {e: "closed", t: (.created_at | ghtime), id, who: (.user | username), role: null}) ]
      | sort_by([.t, .id]) | .[] | "\(.e) \(.t) \(.who)" + (if .role == null then "" else " " + .role end)' <<<"$events
$states
$roles" 2>/dev/null | tr -d '\r')" || fail "an event of issue $number has an unreadable time"
  fi
  [ -z "$lines" ] || printf '%s\n' "$lines"
}

repo_info() {
  local json="" jqf="" have_jq=0 project doc
  while [ "$#" -gt 0 ]; do
    [ "$#" -ge 2 ] || die "repo info: $1 needs a value"
    case "$1" in
      --json) json="$2" ;;
      --jq) jqf="$2"; have_jq=1 ;;
      *) die "repo info: unknown argument '$1'" ;;
    esac
    shift 2
  done
  check_fields "repo info" "$json" "nameWithOwner url defaultBranchRef mergeMethod squashOption autocloseIssues pipelinesMustSucceed ciConfigPath"
  need_host

  project="$(read_project)" || exit 1
  doc="$(jq -c --arg fields "$json" '
    ($fields | split(",")) as $f
    | {nameWithOwner: .path_with_namespace, url: .web_url, defaultBranchRef: {name: (.default_branch // "")},
       mergeMethod: .merge_method, squashOption: .squash_option, autocloseIssues: .autoclose_referenced_issues,
       pipelinesMustSucceed: .only_allow_merge_if_pipeline_succeeds, ciConfigPath: .ci_config_path}
    | with_entries(select(.key as $x | $f | index($x)))' <<<"$project")" || fail "could not build the answer"
  emit "$doc" "$have_jq" "$jqf"
}

# project_at PATH: the project of this directory, which must be PATH, ignoring case. Prints it.
project_at() {
  local found
  found="$(read_project)" || exit 1
  jq -e --arg want "$1" '(.path_with_namespace | ascii_downcase) == ($want | ascii_downcase)' <<<"$found" >/dev/null 2>&1 \
    || fail "the project of this directory is not '$1'"
  printf '%s\n' "$found"
}

# project_labels: every label of the project and of its parent groups, paged.
project_labels() {
  api_list "projects/:id/labels?per_page=100"
}

label_list() {
  local json="" jqf="" have_jq=0 limit=30 all doc
  # forge.sh has checked the arguments: flag and value pairs.
  while [ "$#" -gt 0 ]; do
    case "$1" in
      --json) json="$2" ;;
      --limit) limit="$2" ;;
      --jq) jqf="$2"; have_jq=1 ;;
    esac
    shift 2
  done
  while [ "${limit#0}" != "$limit" ]; do limit="${limit#0}"; done
  [ -n "$limit" ] || die "label list: --limit 0 is not supported"
  check_fields "label list" "$json" "name color description"
  need_host

  # A label carries no url, so the host is checked on the project.
  read_project >/dev/null
  all="$(project_labels)" || exit 1
  jq -e 'all(.[]; (.name | type) == "string" and ((.description | type) == "string" or .description == null))' <<<"$all" >/dev/null 2>&1 \
    || fail "GitLab returned a label this backend cannot read"
  # No caller reads the colour, so an odd one is left out, not a failure.
  doc="$(jq -c --arg limit "$limit" --arg fields "$json" '
    ($fields | split(",")) as $f
    | .[0:($limit | tonumber)]
    | map({name: .name,
           color: (.color | if type == "string" then ltrimstr("#") else "" end
                   | if test("\\A[0-9A-Fa-f]{6}\\z") then . else "" end),
           description: (.description // "")}
        | with_entries(select(.key as $x | $f | index($x))))' <<<"$all")" || fail "could not build the label list"
  emit "$doc" "$have_jq" "$jqf"
}

milestone_list() {
  local all doc
  need_host
  project_at "$1" >/dev/null
  all="$(api_page "projects/:id/milestones?state=active&per_page=100")" || exit 1
  jq -e "$JQ_DEFS"'all(.[]; (.iid | posint) and (.title | type) == "string" and (.state | type) == "string"
        and (.due_date == null or ((.due_date | type) == "string" and (.due_date | test("\\A[0-9]{4}-[0-9]{2}-[0-9]{2}\\z")))))' <<<"$all" >/dev/null 2>&1 \
    || fail "GitLab returned a milestone this backend cannot read"
  # The state filter again, so a server that ignores it cannot report a closed milestone as open.
  doc="$(jq -c '
    [ .[] | select(.state == "active")
      | {number: (.iid | floor),
         title: .title,
         description: .description,
         state: "open",
         due_on: (if .due_date == null then null else .due_date + "T00:00:00Z" end),
         html_url: (.web_url | if type == "string" then . else null end)} ]' <<<"$all")" || fail "could not build the milestone list"
  printf '%s\n' "$doc"
}

# repo protection PATH BRANCH: the protected branch rules that match BRANCH, as one document.
repo_protection() {
  local branch="$2" project rules doc
  need_host
  project="$(project_at "$1")" || exit 1
  jq -e '(.merge_method | type) == "string" and (.only_allow_merge_if_pipeline_succeeds | type) == "boolean"' <<<"$project" >/dev/null 2>&1 \
    || fail "GitLab gave no merge method or pipeline setting for the project"
  rules="$(api_list "projects/:id/protected_branches?per_page=100")" || exit 1
  jq -e '
    def levels: type == "array" and all(.[]; type == "object" and (.access_level == null or (.access_level | type) == "number"));
    all(.[]; (.name | type) == "string" and (.allow_force_push | type) == "boolean"
             and (.push_access_levels | levels) and (.merge_access_levels | levels))' <<<"$rules" >/dev/null 2>&1 \
    || fail "GitLab returned a protected branch this backend cannot read"
  # A rule's name is a literal in which only `*` is a wildcard; every rule that matches counts, and
  # an exact name does not override a wildcard.
  doc="$(jq -c -n --arg branch "$branch" '
    input as $p | input as $rules
    | [ $rules[]
        | select(("\\A" + ([ .name | split("*")[] | gsub("(?<c>[\\\\^$.|?+(){}\\[\\]])"; "\\" + .c) ] | join(".*")) + "\\z") as $re
                 | $branch | test($re)) ] as $m
    | if ($m | length) == 0 then empty
      else {required_status_checks: {strict: ($p.merge_method == "ff" or $p.merge_method == "rebase_merge"),
                                     contexts: (if $p.only_allow_merge_if_pipeline_succeeds then ["Pipelines must succeed"] else [] end)},
            allow_force_pushes: {enabled: any($m[]; .allow_force_push)},
            push_access_levels: ([ $m[].push_access_levels[].access_level ] | unique),
            merge_access_levels: ([ $m[].merge_access_levels[].access_level ] | unique)}
      end' <<<"$project
$rules")" || fail "could not build the protection document"
  [ -n "$doc" ] || fail "'$branch' is not a protected branch"
  printf '%s\n' "$doc"
}

CHANGE_FIELDS="number title body url state headRefName headRefOid baseRefName author mergeStateStatus statusCheckRollup mergedAt mergeCommit files changedFiles"

# The jq definitions of the change and CI verbs: the two mapping tables, the file list, and the
# cleaning of a name or link printed as text.
CHANGE_DEFS='
def change_state: if . == "opened" or . == "locked" then "OPEN" elif . == "closed" then "CLOSED" else "MERGED" end;
def merge_state:
  if . == "mergeable" then "CLEAN"
  elif . == "conflict" then "DIRTY"
  elif . == "need_rebase" then "BEHIND"
  elif . == "unchecked" or . == "checking" or . == "preparing" or . == "approvals_syncing" then "UNKNOWN"
  else "BLOCKED" end;
def check_state($status; $allowed):
  if $status == "success" then "SUCCESS"
  elif $allowed and ($status == "failed" or $status == "canceled") then "NEUTRAL"
  elif $status == "failed" then "FAILURE"
  elif $status == "canceled" then "CANCELLED"
  elif $status == "skipped" or ($allowed and $status == "manual") then "SKIPPED"
  elif $status == "running" or $status == "canceling" then "IN_PROGRESS"
  else "PENDING" end;
def bucket:
  if . == "SUCCESS" then "pass"
  elif . == "FAILURE" then "fail"
  elif . == "CANCELLED" then "cancel"
  elif . == "NEUTRAL" or . == "SKIPPED" then "skipping"
  else "pending" end;
def rollup_entry:
  check_state(.status; false) as $s
  | if $s == "IN_PROGRESS" or $s == "PENDING" then {name: "pipeline", status: $s, conclusion: ""}
    else {name: "pipeline", status: "COMPLETED", conclusion: $s} end;
def diff_files:
  if all(.[]; (.new_path | type) == "string" and (.diff | type) == "string"
              and (.new_file | type) == "boolean" and (.deleted_file | type) == "boolean" and (.renamed_file | type) == "boolean")
  then map((.diff == "" or .collapsed == true or .too_large == true) as $unread
    | (.diff | split("\n")) as $l
    | ([ range(0; $l | length) | select($l[.] | startswith("@@")) ][0]) as $h
    | (if $h == null then [] else $l[$h + 1:] end) as $body
    | {path: .new_path,
       changeType: (if .new_file then "ADDED" elif .deleted_file then "DELETED" elif .renamed_file then "RENAMED" else "MODIFIED" end),
       additions: (if $unread then null else ([ $body[] | select(startswith("+")) ] | length) end),
       deletions: (if $unread then null else ([ $body[] | select(startswith("-")) ] | length) end)})
  else error("diff") end;
def printable: explode | map(if . < 32 or (. >= 127 and . < 160) then 63 else . end) | implode;
'

# The row of a change whose head commit has no pipeline that can be shown yet.
PENDING_PIPELINE='{"id":null,"status":"pending","url":""}'

# check_changes ARRAY: every raw merge request has the shape the mapping reads, and is on the
# expected host.
check_changes() {
  jq -e "$JQ_DEFS"'
    all(.[]; (.iid | posint) and (.title | type) == "string"
             and ((.description | type) == "string" or .description == null)
             and (.state == "opened" or .state == "locked" or .state == "closed" or .state == "merged")
             and (.source_branch | type) == "string" and (.target_branch | type) == "string"
             and (.sha | type) == "string")' <<<"$1" >/dev/null 2>&1 \
    || fail "GitLab returned a merge request this backend cannot read"
  check_hosts "$1"
}

# read_change NUMBER: the single merge request, checked. Prints it.
read_change() {
  local change
  change="$(api_one "projects/:id/merge_requests/$1")" || exit 1
  check_changes "[$change]"
  jq -e --arg want "$1" '.iid == ($want | tonumber)' <<<"$change" >/dev/null 2>&1 \
    || fail "GitLab answered for a different merge request than number $1"
  printf '%s\n' "$change"
}

# branch_change BRANCH: the merge request of BRANCH, as the list gives it: the newest open one, else
# the newest. One from another project (a fork) never counts.
branch_change() {
  local encoded all chosen
  encoded="$(jq -rn --arg t "$1" '$t | @uri' | tr -d '\r')" || fail "could not encode the branch name"
  all="$(api_list "projects/:id/merge_requests?scope=all&state=all&order_by=created_at&sort=desc&per_page=100&source_branch=$encoded")" || exit 1
  check_empty "$all"
  check_changes "$all"
  chosen="$(jq -c --arg b "$1" "$JQ_DEFS"'
    [ .[] | select(.source_branch == $b
                   and (.source_project_id | type) == "number" and (.target_project_id | type) == "number"
                   and .source_project_id == .target_project_id) ]
    | sort_by([(.created_at | ghtime), .iid])
    | ((map(select(.state == "opened" or .state == "locked")) | last) // last) // empty' <<<"$all" 2>/dev/null)" \
    || fail "the merge requests of branch '$1' are not readable"
  [ -n "$chosen" ] || fail "no merge request of this project has the branch '$1'"
  printf '%s\n' "$chosen"
}

# head_pipeline CHANGE NUMBER: the pipeline the change is judged by, as {id, status, url}; the same
# with a null id when it reads as pending with no pipeline to show; `null` when it has no checks.
# CHANGE is the single merge request.
head_pipeline() {
  local change="$1" number="$2" listed sha commit
  jq -e 'has("head_pipeline")' <<<"$change" >/dev/null 2>&1 \
    || fail "GitLab gave no head_pipeline for merge request $number: it leaves the key out for a user who may not view this project's pipelines"
  if jq -e '.head_pipeline == null' <<<"$change" >/dev/null 2>&1; then
    listed="$(api_list "projects/:id/merge_requests/$number/pipelines?per_page=100")" || exit 1
    jq -e 'all(.[]; (.sha | type) == "string")' <<<"$listed" >/dev/null 2>&1 \
      || fail "the pipelines of merge request $number are not readable"
    # The list has no documented order, so any entry for the head commit counts.
    if jq -e -n 'input as $c | input | any(.[]; .sha == $c.sha)' <<<"$change
$listed" >/dev/null 2>&1; then
      echo "$PENDING_PIPELINE"
    else
      echo null
    fi
    return 0
  fi
  jq -e "$JQ_DEFS"'.head_pipeline | (.id | posint) and (.sha | type) == "string" and (.sha | test("\\A[0-9a-f]+\\z")) and (.status | type) == "string"' \
    <<<"$change" >/dev/null 2>&1 || fail "the head pipeline of merge request $number is not readable"
  if ! jq -e '.head_pipeline.sha == .sha' <<<"$change" >/dev/null 2>&1; then
    if ! jq -e --arg ref "refs/merge-requests/$number/merge" '.head_pipeline.ref == $ref' <<<"$change" >/dev/null 2>&1; then
      echo "$PENDING_PIPELINE"
      return 0
    fi
    sha="$(jq -r '.head_pipeline.sha' <<<"$change" | tr -d '\r')"
    commit="$(api_one "projects/:id/repository/commits/$sha")" || exit 1
    if ! jq -e -n 'input as $c | input | any(.parent_ids[]?; . == $c.sha)' <<<"$change
$commit" >/dev/null 2>&1; then
      echo "$PENDING_PIPELINE"
      return 0
    fi
  fi
  jq -c '.head_pipeline | {id, status, url: (.web_url // "")}' <<<"$change" || fail "could not build the pipeline"
}

# pipeline_jobs ID: the jobs of one pipeline, checked. GitLab leaves retried jobs out.
pipeline_jobs() {
  local jobs
  jobs="$(api_list "projects/:id/pipelines/$1/jobs?per_page=100")" || exit 1
  jq -e "$JQ_DEFS"'all(.[]; (.id | posint) and (.name | type) == "string" and (.status | type) == "string")' <<<"$jobs" >/dev/null 2>&1 \
    || fail "the jobs of pipeline $1 are not readable"
  check_hosts "$jobs"
  printf '%s\n' "$jobs"
}

# change_rows CHANGE NUMBER: the check rows [{name, state, bucket, link}], or the word `none`. The
# first row is the pipeline itself, so the verdict does not depend on which jobs the job list holds.
change_rows() {
  local head id jobs="[]"
  head="$(head_pipeline "$1" "$2")" || exit 1
  if [ "$head" = "null" ]; then
    echo none
    return 0
  fi
  id="$(jq -r '.id // ""' <<<"$head" | tr -d '\r')"
  if [ -n "$id" ]; then
    jobs="$(pipeline_jobs "$id")" || exit 1
  fi
  jq -c -n "$CHANGE_DEFS"'
    input as $p | input as $jobs
    | [ {name: "pipeline", status: $p.status, link: $p.url, allowed: false},
        ($jobs[] | {name, status, link: (.web_url // ""), allowed: (.allow_failure == true)}) ]
    | map(check_state(.status; .allowed) as $s | {name, state: $s, bucket: ($s | bucket), link})' <<<"$head
$jobs" || fail "could not build the check list"
}

# text_rows ROWS: one line per check: name, bucket and link, separated by tabs.
text_rows() {
  jq -r "$CHANGE_DEFS"'.[] | "\(.name | printable)\t\(.bucket)\t\(.link | printable)"' <<<"$1" | tr -d '\r'
}

# needs_single FIELDS: a list element carries no head_pipeline or changes_count, and its merge status
# may be out of date, so these fields need the single read.
needs_single() {
  wants "$1" mergeStateStatus || wants "$1" statusCheckRollup || wants "$1" changedFiles
}

# render_change CHANGE FIELDS: the raw merge request as the contract's change object, cut to FIELDS.
# CHANGE is the single read whenever needs_single says so.
render_change() {
  local change="$1" fields="$2" number diffs head files="null" rollup="null"
  number="$(jq -r '.iid | floor' <<<"$change" | tr -d '\r')" || fail "could not read the merge request number"
  if wants "$fields" mergeStateStatus; then
    jq -e '(.detailed_merge_status | type) == "string"' <<<"$change" >/dev/null 2>&1 \
      || fail "GitLab gave no detailed_merge_status for merge request $number"
  fi
  if wants "$fields" files; then
    diffs="$(api_list "projects/:id/merge_requests/$number/diffs?per_page=100")" || exit 1
    files="$(jq -c "$CHANGE_DEFS"'diff_files' <<<"$diffs" 2>/dev/null)" || fail "the diffs of merge request $number are not readable"
  fi
  if wants "$fields" statusCheckRollup; then
    head="$(head_pipeline "$change" "$number")" || exit 1
    rollup="$(jq -c "$CHANGE_DEFS"'if . == null then [] else [rollup_entry] end' <<<"$head")" || fail "could not build the check rollup"
  fi
  jq -c -n --arg fields "$fields" "$JQ_DEFS$CHANGE_DEFS"'
    input as $c | input as $files | input as $rollup
    | ($fields | split(",")) as $f
    | { number: ($c.iid | floor),
        title: $c.title,
        body: ($c.description // ""),
        url: $c.web_url,
        state: ($c.state | change_state),
        headRefName: $c.source_branch,
        headRefOid: $c.sha,
        baseRefName: $c.target_branch,
        author: {login: ($c.author.username? // null)},
        mergeStateStatus: ($c.detailed_merge_status | merge_state),
        statusCheckRollup: $rollup,
        mergedAt: (if $c.merged_at == null then null else ($c.merged_at | ghtime) end),
        mergeCommit: (if $c.state == "merged" then {oid: ($c.merge_commit_sha // $c.squash_commit_sha // $c.sha)} else null end),
        files: $files,
        changedFiles: ($c.changes_count | if type == "string" and test("\\A[0-9]+\\z") then tonumber else null end) }
    | with_entries(select(.key as $x | $f | index($x)))' <<<"$change
$files
$rollup" 2>/dev/null || fail "could not build merge request $number (an unreadable timestamp, for one)"
}

change_list() {
  local state="" want="" json="" limit=30 path all lines line number doc stream=""
  # forge.sh has checked the arguments: flag and value pairs.
  while [ "$#" -gt 0 ]; do
    case "$1" in
      --state) state="$2" ;;
      --json) json="$2" ;;
      --limit) limit="$2" ;;
    esac
    shift 2
  done
  case "$state" in
    open) state="opened"; want="OPEN" ;;
    merged) want="MERGED" ;;
  esac
  while [ "${limit#0}" != "$limit" ]; do limit="${limit#0}"; done
  [ -n "$limit" ] || die "change list: --limit 0 is not supported"
  check_fields "change list" "$json" "$CHANGE_FIELDS"
  need_host

  path="projects/:id/merge_requests?scope=all&state=$state&order_by=created_at&sort=desc"
  if [ "$limit" -gt 100 ]; then
    all="$(api_list "$path&per_page=100")" || exit 1
  else
    all="$(api_page "$path&per_page=$limit")" || exit 1
  fi
  check_empty "$all"
  check_changes "$all"
  jq -e --arg want "$want" "$CHANGE_DEFS"'$want == "" or all(.[]; (.state | change_state) == $want)' <<<"$all" >/dev/null 2>&1 \
    || fail "GitLab listed a merge request in another state than the one asked for"
  lines="$(jq -c --arg n "$limit" '.[0:($n | tonumber)][]' <<<"$all")" || fail "could not cut the list"
  while IFS= read -r line; do
    [ -n "$line" ] || continue
    if needs_single "$json"; then
      number="$(jq -r '.iid | floor' <<<"$line" | tr -d '\r')"
      line="$(read_change "$number")" || exit 1
    fi
    doc="$(render_change "$line" "$json")" || exit 1
    stream="$stream$doc
"
  done <<<"$lines"
  doc="$(jq -c -s '.' <<<"$stream")" || fail "could not build the list"
  printf '%s\n' "$doc"
}

change_view() {
  local number="" branch="" json="" jqf="" have_jq=0 change doc
  if [ "$1" = "--branch" ]; then
    branch="$2"
    shift 2
  else
    number="$1"
    shift
  fi
  while [ "$#" -gt 0 ]; do
    case "$1" in
      --json) json="$2" ;;
      --jq) jqf="$2"; have_jq=1 ;;
    esac
    shift 2
  done
  check_fields "change view" "$json" "$CHANGE_FIELDS"
  need_host

  if [ -n "$branch" ]; then
    change="$(branch_change "$branch")" || exit 1
    if needs_single "$json"; then
      number="$(jq -r '.iid | floor' <<<"$change" | tr -d '\r')"
      change="$(read_change "$number")" || exit 1
    fi
  else
    change="$(read_change "$number")" || exit 1
  fi
  doc="$(render_change "$change" "$json")" || exit 1
  emit "$doc" "$have_jq" "$jqf"
}

# watch_checks BRANCH [SHA]: reads the change of BRANCH until its pipeline row is not pending.
# GitLab may not have made the pipeline of a new merge request yet, so no pipeline is read again up
# to 6 times, 10 seconds apart, before it counts as no checks. A read that shows a pipeline starts
# that count again. A pending pipeline has no limit. 6 is a choice, not a measurement.
# GitLab can also still show the old head just after a push, so with SHA no read is judged, the
# first or a later one, unless its .sha is SHA. Each other read is followed by a 2-second wait, at
# most 30 over the whole watch; the count never starts again. 30 times 2 seconds is the choice
# `change update-branch` makes, not a measurement.
watch_checks() {
  local branch="$1" want="${2:-}" change number rows shown nones=0 hidden=0
  need_host
  change="$(branch_change "$branch")" || exit 1
  number="$(jq -r '.iid | floor' <<<"$change" | tr -d '\r')"
  while :; do
    change="$(read_change "$number")" || exit 1
    if [ -n "$want" ] && ! jq -e --arg sha "$want" '.sha == $sha' <<<"$change" >/dev/null 2>&1; then
      shown="$(jq -r "$CHANGE_DEFS"'.sha | printable' <<<"$change" | tr -d '\r')"
      [ "$hidden" -lt 30 ] || fail "head-not-shown: merge request $number shows $shown as its head, not $want, after 30 more reads"
      hidden=$((hidden + 1))
      sleep 2 || fail "could not wait for the next read"
      continue
    fi
    rows="$(change_rows "$change" "$number")" || exit 1
    if [ "$rows" = "none" ]; then
      [ "$nones" -lt 6 ] || fail "no checks reported on the '$branch' branch"
      nones=$((nones + 1))
    else
      if jq -e '.[0].bucket != "pending"' <<<"$rows" >/dev/null 2>&1; then break; fi
      nones=0
    fi
    sleep 10 || fail "could not wait for the next read"
  done
  text_rows "$rows"
  jq -e 'all(.[]; .bucket == "pass" or .bucket == "skipping")' <<<"$rows" >/dev/null 2>&1 || exit 1
}

change_checks() {
  local number fields="" change rows rc out
  if [ "$1" = "--branch" ]; then
    watch_checks "$2" "${5:-}"
    return 0
  fi
  number="$1"
  if [ "$2" = "--json" ]; then
    fields="$3"
    check_fields "change checks" "$fields" "name state bucket link"
  fi
  need_host
  change="$(read_change "$number")" || exit 1
  rows="$(change_rows "$change" "$number")" || exit 1
  if [ "$rows" = "none" ]; then
    echo none
    return 0
  fi
  if [ -n "$fields" ]; then
    out="$(jq -c --arg fields "$fields" '($fields | split(",")) as $f | map(with_entries(select(.key as $x | $f | index($x))))' <<<"$rows")" \
      || fail "could not build the answer"
    printf '%s\n' "$out"
    return 0
  fi
  out="$(text_rows "$rows")" || fail "could not build the answer"
  rc="$(jq -r 'if any(.[]; .bucket == "fail" or .bucket == "cancel") then 1 elif any(.[]; .bucket == "pending") then 8 else 0 end' <<<"$rows" | tr -d '\r')" \
    || fail "could not judge the checks"
  if [ "$rc" = "0" ]; then
    printf '%s\n' "$out"
    return 0
  fi
  printf '%s\n' "$out" >&2
  exit "$rc"
}

ci_runs() {
  local sha="" limit="" json="" jqf="" have_jq=0 all doc
  # forge.sh has checked the arguments, their order included. --workflow is not read.
  while [ "$#" -gt 0 ]; do
    case "$1" in
      --commit) sha="$2" ;;
      --limit) limit="$2" ;;
      --json) json="$2" ;;
      --jq) jqf="$2"; have_jq=1 ;;
    esac
    shift 2
  done
  while [ "${limit#0}" != "$limit" ]; do limit="${limit#0}"; done
  [ -n "$limit" ] || die "ci runs: --limit 0 is not supported"
  check_fields "ci runs" "$json" "databaseId status conclusion url"
  need_host

  all="$(api_list "projects/:id/pipelines?sha=$sha&source=push&order_by=id&sort=desc&per_page=100")" || exit 1
  check_empty "$all"
  jq -e "$JQ_DEFS"'all(.[]; (.id | posint) and (.sha | type) == "string" and (.source | type) == "string" and (.status | type) == "string")' <<<"$all" >/dev/null 2>&1 \
    || fail "GitLab returned a pipeline this backend cannot read"
  check_hosts "$all"
  # The same filters again, so a server that ignores one cannot report another commit or source.
  doc="$(jq -c --arg sha "$sha" --arg limit "$limit" --arg fields "$json" '
    ($fields | split(",")) as $f
    | [ .[] | select(.sha == $sha and .source == "push") ]
    | .[0:($limit | tonumber)]
    | map(.status as $s
        | { databaseId: (.id | floor),
            status: (if $s == "success" or $s == "failed" or $s == "canceled" or $s == "skipped" then "completed"
                     elif $s == "running" or $s == "canceling" then "in_progress"
                     elif $s == "manual" then "waiting"
                     else "queued" end),
            conclusion: (if $s == "success" then "success"
                         elif $s == "failed" then "failure"
                         elif $s == "canceled" then "cancelled"
                         elif $s == "skipped" then "skipped"
                         else "" end),
            url: .web_url }
        | with_entries(select(.key as $x | $f | index($x))))' <<<"$all")" || fail "could not build the run list"
  emit "$doc" "$have_jq" "$jqf"
}

# ci run-log ID: the trace of each failed job of pipeline ID, all read before any is printed.
ci_run_log() {
  local jobs failed job name trace out=""
  need_host
  jobs="$(pipeline_jobs "$1")" || exit 1
  # The one job list not read after a checked merge request.
  check_empty "$jobs"
  failed="$(jq -r "$CHANGE_DEFS"'.[] | select(.status == "failed") | "\(.id | floor)\t\(.name | printable)"' <<<"$jobs" | tr -d '\r')" \
    || fail "could not read the failed jobs"
  if [ -z "$failed" ]; then
    echo "forge-gitlab.sh: pipeline $1 has no failed job" >&2
    return 0
  fi
  while IFS=$'\t' read -r job name; do
    # The x keeps the trailing newlines of the trace.
    trace="$(api_text "projects/:id/jobs/$job/trace" && printf x)" || exit 1
    trace="${trace%x}"
    case "$trace" in
      ""|*$'\n') ;;
      *) trace="$trace"$'\n' ;;
    esac
    out="$out==== job $name ($job) ===="$'\n'"$trace"
  done <<<"$failed"
  printf '%s' "$out"
}

auth_check() {
  [ "$#" -eq 0 ] || die "auth check takes no arguments"
  local user
  user="$(api_one "user")" || exit 1
  jq -e '(.id | type) == "number"' <<<"$user" >/dev/null 2>&1 || fail "the signed-in user has no numeric id"
  echo "gitlab: signed in"
}

# signed_in_user: GET user, which must name a user and show a web_url on the expected host. It is
# the read that proves the host where there is no project to read. Prints it. Call need_host first.
signed_in_user() {
  local user
  user="$(api_one "user")" || exit 1
  jq -e --arg host "$expected_host" "$JQ_DEFS"'(.web_url | urlhost) == $host' <<<"$user" >/dev/null 2>&1 || wrong_host
  jq -e '(.username | type) == "string" and .username != ""' <<<"$user" >/dev/null 2>&1 \
    || fail "the signed-in user has no username"
  printf '%s\n' "$user"
}

repo_create() {
  # forge.sh has checked the arguments: a name, an owner/name or a nested path, then the visibility.
  local path="$1" visibility="${2#--}" owner="" name user want encoded space ns="null" payload answer web made unsure
  name="${path##*/}"
  [ "$name" = "$path" ] || owner="${path%/*}"
  git rev-parse --git-dir >/dev/null 2>&1 \
    || fail "this directory is not in a git repository, so nothing was created: run git init first"
  ! git remote get-url origin >/dev/null 2>&1 || fail "origin is already set, so nothing was created"
  # With no origin, only GITLAB_HOST, GITLAB_URI or GITLAB_URL can name the host.
  need_host
  user="$(signed_in_user)" || exit 1
  if [ -n "$owner" ]; then
    encoded="$(jq -rn --arg t "$owner" '$t | @uri' | tr -d '\r')" || fail "could not encode the namespace"
    space="$(api_one "namespaces/$encoded")" || exit 1
    # The full path is compared too, because GitLab reads an owner of digits as an id.
    ns="$(jq -c --arg want "$owner" "$JQ_DEFS"'
      if (.id | posint) and (.full_path | type) == "string" and (.full_path | ascii_downcase) == ($want | ascii_downcase)
      then (.id | floor) else error("namespace") end' <<<"$space" 2>/dev/null | tr -d '\r')" \
      || fail "GitLab did not answer with the namespace '$owner', so nothing was created"
    want="$path"
  else
    want="$(jq -r '.username' <<<"$user" | tr -d '\r')/$name" || fail "could not read the username"
  fi
  payload="$(jq -n -c --arg name "$name" --arg visibility "$visibility" --argjson ns "$ns" '
    {name: $name, path: $name, visibility: $visibility,
     merge_method: "ff", squash_option: "default_on", autoclose_referenced_issues: true}
    + (if $ns == null then {} else {namespace_id: $ns} end)')" || fail "could not build the project"

  unsure="the project '$want' may have been created, so look for it before repeating: origin was not set"
  answer="$(api_write POST "projects" "$payload")" || fail "POST projects failed or its answer is unreadable: $unsure"
  jq -e '(.path_with_namespace | type) == "string" and (.web_url | type) == "string" and (.visibility | type) == "string"' \
    <<<"$answer" >/dev/null 2>&1 || fail "GitLab's answer to POST projects is unreadable: $unsure"
  jq -e --arg host "$expected_host" "$JQ_DEFS"'(.web_url | urlhost) == $host' <<<"$answer" >/dev/null 2>&1 \
    || fail "GitLab's answer to POST projects has a web_url that is not on the expected host: $unsure"
  web="$(jq -r "$CHANGE_DEFS"'.web_url | printable' <<<"$answer" | tr -d '\r')" || fail "could not read the url: $unsure"
  web="${web%/}"
  made="$(jq -r "$CHANGE_DEFS"'"\(.path_with_namespace | printable) (\(.visibility | printable))"' <<<"$answer" | tr -d '\r')" \
    || fail "could not read the answer: $unsure"
  jq -e --arg want "$want" --arg visibility "$visibility" \
    '(.path_with_namespace | ascii_downcase) == ($want | ascii_downcase) and .visibility == $visibility' \
    <<<"$answer" >/dev/null 2>&1 \
    || fail "GitLab created $made at $web, not the $visibility project '$want' that was asked for: origin was not set"
  jq -e '.merge_method == "ff" and .squash_option == "default_on" and .autoclose_referenced_issues == true' \
    <<<"$answer" >/dev/null 2>&1 \
    || echo "forge-gitlab.sh: the project was created, but GitLab did not confirm every merge setting (fast-forward merges, squash, auto-close): check-harness.sh names the ones to change" >&2
  git remote add origin "$web.git" || fail "the project was created at $web, but origin could not be set to $web.git"
  printf '%s\n' "$web"
}

# repo list: the projects the signed-in user is a member of, newest first, one page.
repo_list() {
  local all lines
  need_host
  signed_in_user >/dev/null
  all="$(api_page "projects?membership=true&order_by=created_at&sort=desc&per_page=30")" || exit 1
  check_hosts "$all"
  jq -e 'all(.[]; (.path_with_namespace | type) == "string")' <<<"$all" >/dev/null 2>&1 \
    || fail "GitLab returned a project this backend cannot read"
  lines="$(jq -r "$CHANGE_DEFS"'.[] | "\(.path_with_namespace | printable)\t\(.web_url | printable)"' <<<"$all" | tr -d '\r')" \
    || fail "could not build the project list"
  [ -z "$lines" ] || printf '%s\n' "$lines"
}

# need_labels NAMES: every one of the comma-separated NAMES is a label of the project or of a parent
# group, or the verb fails naming the first that is not. GitLab would create it without a word.
need_labels() {
  local all missing
  all="$(project_labels)" || exit 1
  missing="$(jq -r --arg want "$1" '
    if all(.[]; (.name | type) == "string") then . else error("label") end
    | [ .[].name ] as $have
    | [ $want | split(",")[] | select(. as $w | $have | index($w) == null) ] | .[0] // ""' <<<"$all" 2>/dev/null | tr -d '\r')" \
    || fail "GitLab returned a label this backend cannot read"
  [ -z "$missing" ] || fail "there is no label '$missing' on this project, and nothing was written"
}

# milestone_id TITLE: the global id of the project's active milestone with exactly that title.
milestone_id() {
  local all id
  all="$(api_list "projects/:id/milestones?state=active&per_page=100")" || exit 1
  jq -e "$JQ_DEFS"'all(.[]; (.id | posint) and (.title | type) == "string" and (.state | type) == "string")' <<<"$all" >/dev/null 2>&1 \
    || fail "GitLab returned a milestone this backend cannot read"
  id="$(jq -r --arg t "$1" '[ .[] | select(.state == "active" and .title == $t) | .id | floor ] | .[0] // ""' <<<"$all" | tr -d '\r')" \
    || fail "could not look up the milestone"
  [ -n "$id" ] || fail "there is no active milestone '$1' on this project, and nothing was written"
  printf '%s' "$id"
}

issue_create() {
  # forge.sh has checked the arguments and their order.
  local title="$2" flag="$3" value="$4" labels="" milestone="" mid="null"
  local about web text payload answer iid url unsure
  shift 4
  while [ "$#" -gt 0 ]; do
    case "$1" in
      --label) labels="$labels${labels:+,}$2" ;;
      --milestone) milestone="$2" ;;
    esac
    shift 2
  done
  need_host

  about="$(read_project)" || exit 1
  web="$(jq -r '.web_url' <<<"$about" | tr -d '\r')" || fail "could not read the project's url"
  [ -z "$labels" ] || need_labels "$labels"
  if [ -n "$milestone" ]; then mid="$(milestone_id "$milestone")" || exit 1; fi
  text="$(body_text "$flag" "$value")" || fail "could not read the issue body"
  payload="$(jq -c --arg title "$title" --arg labels "$labels" --argjson mid "$mid" '
    {title: $title, description: .}
    + (if $labels == "" then {} else {labels: $labels} end)
    + (if $mid == null then {} else {milestone_id: $mid} end)' <<<"$text")" || fail "could not build the issue"
  unsure="the issue may have been created: the POST failed or its answer is unreadable, so look at the project's issues before repeating it"
  answer="$(api_write POST "projects/:id/issues" "$payload")" || fail "$unsure"
  iid="$(jq -r "$JQ_DEFS"'if (.iid | posint) then (.iid | floor) else error("iid") end' <<<"$answer" 2>/dev/null | tr -d '\r')" \
    || fail "$unsure"
  jq -e --arg host "$expected_host" "$JQ_DEFS"'(.web_url | urlhost) == $host' <<<"$answer" >/dev/null 2>&1 || fail "$unsure"
  # Built from the project's url: GitLab may give the new issue a url of another form.
  url="${web%/}/-/issues/$iid"
  if [ -n "$labels" ]; then
    jq -e --arg want "$labels" '(.labels | arrays) as $l | all($want | split(",")[]; . as $w | $l | index($w) != null)' \
      <<<"$answer" >/dev/null 2>&1 || fail "$url was created without a label that was asked for"
  fi
  if [ -n "$milestone" ]; then
    jq -e --argjson mid "$mid" '.milestone.id? == $mid' <<<"$answer" >/dev/null 2>&1 \
      || fail "$url was created without the milestone that was asked for"
  fi
  printf '%s\n' "$url"
}

# comment_updated ID: the time the header states for `issue comment-updated`.
comment_updated() {
  local number query payload answer found
  number="$(plain_number "$1")"
  need_host
  query='query($id: NoteID!) { note(id: $id) { id url createdAt updatedAt lastEditedAt lastEditedBy { id } author { id } } }'
  payload="$(jq -n -c --arg q "$query" --arg id "gid://gitlab/Note/$number" '{query: $q, variables: {id: $id}}')" \
    || fail "could not build the query"
  answer="$(api_write POST graphql "$payload")" || fail "the query for comment $number failed or its answer is unreadable"
  jq -e 'has("errors") | not' <<<"$answer" >/dev/null 2>&1 || fail "GitLab answered the query for comment $number with an error"
  jq -e --arg n "$number" '.data.note.id | . == "gid://gitlab/Note/" + $n or . == "gid://gitlab/DiscussionNote/" + $n' \
    <<<"$answer" >/dev/null 2>&1 || fail "GitLab returned no comment $number, or another one"
  jq -e --arg host "$expected_host" "$JQ_DEFS"'(.data.note.url | urlhost) == $host' <<<"$answer" >/dev/null 2>&1 || wrong_host
  # A token that may not read users gets null for the editor too, with no error: ask for the author.
  jq -e '.data.note.author.id? | strings | startswith("gid://gitlab/User/")' <<<"$answer" >/dev/null 2>&1 \
    || fail "the token cannot read users, so an edit of comment $number could be hidden"
  found="$(jq -r "$JQ_DEFS"'.data.note
    | if has("lastEditedBy") then . else error("no editor key") end
    | (.createdAt | ghtime) as $created
    | (.updatedAt | ghtime) as $updated
    | (if .lastEditedAt == null then null else (.lastEditedAt | ghtime) end) as $edited
    | if .lastEditedBy != null then ($edited // error("no edit time"))
      elif .lastEditedAt != null and .lastEditedAt != .updatedAt then $edited
      else $created end' <<<"$answer" 2>/dev/null | tr -d '\r')" \
    || fail "the times of comment $number cannot be read"
  printf '%s\n' "$found"
}

issue_comment() {
  local number issue web text payload answer id unsure
  number="$(plain_number "$1")"
  text="$(body_text "$2" "$3")" || fail "could not read the comment body"
  # The text as it would be posted. This script posts with the harness's token, so quoted words must
  # not become an approval from its account.
  jq -e 'test("\\A\\s*approved?(\\s|\\z)"; "i") | not' <<<"$text" >/dev/null 2>&1 \
    || die "issue comment: not posted: a comment whose first word is approve or approved must be written by a person"
  need_host
  issue="$(read_issue "$number")" || exit 1
  web="$(jq -r '.web_url' <<<"$issue" | tr -d '\r')" || fail "could not read the issue's url"
  payload="$(jq -c '{body: .}' <<<"$text")" || fail "could not build the comment"
  unsure="the comment on issue $number may have been posted: the POST failed or its answer is unreadable, so look at the issue before repeating it"
  answer="$(api_write POST "projects/:id/issues/$number/notes" "$payload")" || fail "$unsure"
  id="$(jq -r "$JQ_DEFS"'if (.id | posint) then (.id | floor) else error("id") end' <<<"$answer" 2>/dev/null | tr -d '\r')" \
    || fail "$unsure"
  printf '%s#note_%s\n' "$web" "$id"
}

# issue_label add|remove NUMBER LABEL
issue_label() {
  local how="$1" label="$3" number payload answer
  number="$(plain_number "$2")"
  need_host
  read_issue "$number" >/dev/null
  [ "$how" != "add" ] || need_labels "$label"
  payload="$(jq -n -c --arg key "${how}_labels" --arg l "$label" '{($key): $l}')" || fail "could not build the change"
  answer="$(api_write PUT "projects/:id/issues/$number" "$payload")" \
    || fail "PUT projects/:id/issues/$number failed or its answer is unreadable"
  jq -e --arg how "$how" --arg l "$label" '(.labels | arrays) as $have | ($have | index($l) != null) == ($how == "add")' \
    <<<"$answer" >/dev/null 2>&1 \
    || fail "GitLab accepted the request, but the labels of issue $number do not show the change (the token's role may not allow it)"
}

issue_close() {
  local number issue answer
  number="$(plain_number "$1")"
  need_host
  issue="$(read_issue "$number")" || exit 1
  if jq -e '.state == "closed"' <<<"$issue" >/dev/null 2>&1; then return 0; fi
  answer="$(api_write PUT "projects/:id/issues/$number" '{"state_event":"close"}')" \
    || fail "PUT projects/:id/issues/$number failed or its answer is unreadable"
  jq -e '.state == "closed"' <<<"$answer" >/dev/null 2>&1 \
    || fail "GitLab accepted the request, but issue $number is not closed (the token's role may not allow it)"
}

# blockable N: `issue block` takes N, which has no leading zero: above 0, at most 10 digits.
blockable() {
  [ "$1" != "0" ] && [ "${#1}" -le 10 ] || die "issue block: '$1' is not an issue number of 1 to 10 digits above 0"
}

# issue block N M[,M]...: the blocked-by line of issue N holds what it held and every M.
issue_block() {
  # forge.sh has checked that these are a number and a comma-separated list of numbers.
  local number rest="$2," n blockers="" issue plan text lock payload answer
  number="$(plain_number "$1")"
  blockable "$number"
  while [ -n "$rest" ]; do
    n="$(plain_number "${rest%%,*}")"
    rest="${rest#*,}"
    blockable "$n"
    [ "$n" != "$number" ] || die "issue block: issue $number cannot block itself"
    blockers="$blockers $n"
  done
  need_host
  issue="$(read_issue "$number")" || exit 1
  # Every blocker is read before the write, so an unknown one writes nothing.
  for n in $blockers; do
    read_issue "$n" >/dev/null
  done
  # `same` when the one line there is right already, its trailing spaces apart.
  plan="$(jq -c --arg add "$blockers" "$JQ_DEFS"'
    (.description | body_lines) as $l
    | ((.description | blocked_numbers) + ($add | [scan("[0-9]+") | tonumber]) | unique) as $want
    | ("Harness-blocked-by: " + ($want | map(tostring) | join(","))) as $line
    | [ range(0; $l | length) | select($l[.] | blocked_line) ] as $at
    | {want: $want,
       same: (($at | length) == 1 and ($l[$at[0]] | sub(" +\\z"; "")) == $line),
       text: (if ($at | length) == 0
              then $l | join("\n") | sub("\n+\\z"; "") | if . == "" then $line else . + "\n\n" + $line end
              else [ range(0; $l | length) as $i
                     | if $i == $at[-1] then $line elif any($at[]; . == $i) then empty else $l[$i] end ]
                   | join("\n")
              end)}' <<<"$issue")" || fail "could not build the blocked-by line of issue $number"
  if jq -e '.same' <<<"$plan" >/dev/null 2>&1; then return 0; fi
  # The whole description goes back, so all of it goes through safe_text: a command that someone
  # else left in it must not run with the token's rights.
  text="$(jq -j '.text' <<<"$plan" | safe_text)" || fail "could not build the description of issue $number"
  lock="$(jq -c '.lock_version' <<<"$issue" | tr -d '\r')" || fail "could not read issue $number"
  payload="$(jq -c --argjson lock "$lock" '{description: .} + (if $lock == null then {} else {lock_version: $lock} end)' <<<"$text")" \
    || fail "could not build the description of issue $number"
  answer="$(api_write PUT "projects/:id/issues/$number" "$payload")" \
    || fail "PUT projects/:id/issues/$number failed or its answer is unreadable"
  jq -e -n "$JQ_DEFS"'input as $p | input | (.description | strings | blocked_numbers) == $p.want' <<<"$plan
$answer" >/dev/null 2>&1 \
    || fail "GitLab accepted the request, but the description of issue $number does not hold the blocked-by line (the token's role may not allow it)"
}

label_ensure() {
  # forge.sh has checked the arguments and their order.
  local name="$1" color="$3" desc="$5" all found method path payload answer
  need_host
  read_project >/dev/null
  all="$(project_labels)" || exit 1
  jq -e "$JQ_DEFS"'all(.[]; (.name | type) == "string" and (.id | posint))' <<<"$all" >/dev/null 2>&1 \
    || fail "GitLab returned a label this backend cannot read"
  # The id of the project's own label of that name, `inherited` for a parent group's, else nothing.
  found="$(jq -r --arg n "$name" '
    [ .[] | select(.name == $n) ]
    | if length == 0 then ""
      else ([ .[] | select(.is_project_label != false) ][0]) as $own
        | if $own == null then "inherited" else ($own.id | floor | tostring) end
      end' <<<"$all" | tr -d '\r')" || fail "could not look up the label"
  case "$found" in
    inherited)
      echo "forge-gitlab.sh: label '$name' is inherited from a parent group, so it is left unchanged" >&2
      return 0
      ;;
    "")
      method="POST"
      path="projects/:id/labels"
      payload="$(jq -n -c --arg n "$name" --arg c "#$color" --arg d "$desc" '{name: $n, color: $c, description: $d}')" \
        || fail "could not build the label"
      ;;
    *)
      method="PUT"
      path="projects/:id/labels/$found"
      payload="$(jq -n -c --arg c "#$color" --arg d "$desc" '{color: $c, description: $d}')" || fail "could not build the label"
      ;;
  esac
  answer="$(api_write "$method" "$path" "$payload")" || fail "$method $path failed or its answer is unreadable"
  jq -e --arg n "$name" '.name == $n' <<<"$answer" >/dev/null 2>&1 || fail "the answer to $method $path is not the label '$name'"
}

# current_branch: the branch HEAD is on, or the verb fails when HEAD is detached. The full ref is
# read: the short form is heads/<name> for a branch whose name a tag shares.
current_branch() {
  local ref
  ref="$(git symbolic-ref --quiet HEAD)" || ref=""
  case "$ref" in
    refs/heads/*) printf '%s' "${ref#refs/heads/}" ;;
    *) fail "HEAD is not on a branch and none was named, so nothing was written" ;;
  esac
}

# keeps_description PAYLOAD ANSWER: ANSWER holds the description that PAYLOAD sent, trailing
# whitespace apart.
keeps_description() {
  jq -e -n 'def body: (. // "") | sub("\\s+\\z"; "");
    input as $sent | input
    | has("description") and (.description | body) == ($sent.description | body)' <<<"$1
$2" >/dev/null 2>&1
}

change_create() {
  # forge.sh has checked the arguments and their order.
  local title="$2" file="$4" head="" base="" repo target text payload answer made unsure
  shift 4
  while [ "$#" -gt 1 ]; do
    case "$1" in
      --head) head="$2" ;;
      --base) base="$2" ;;
    esac
    shift 2
  done
  need_host
  repo="$(read_project)" || exit 1
  target="$base"
  if [ -z "$target" ]; then
    target="$(jq -r '.default_branch // ""' <<<"$repo" | tr -d '\r')" || fail "could not read the default branch"
  fi
  [ -n "$target" ] || fail "the project has no default branch to merge into, so nothing was written"
  if [ -z "$head" ]; then head="$(current_branch)" || exit 1; fi
  text="$(body_text --body-file "$file")" || fail "could not read the merge request body"
  payload="$(jq -c --arg title "$title" --arg head "$head" --arg target "$target" \
    '{title: $title, description: ., source_branch: $head, target_branch: $target}' <<<"$text")" \
    || fail "could not build the merge request"
  unsure="the merge request may have been created: the POST failed or its answer is unreadable, so look at the project's merge requests before repeating it"
  answer="$(api_write POST "projects/:id/merge_requests" "$payload")" || fail "$unsure"
  jq -e --arg host "$expected_host" "$JQ_DEFS"'(.iid | posint) and (.web_url | urlhost) == $host' <<<"$answer" >/dev/null 2>&1 \
    || fail "$unsure"
  made="$(jq -r '.web_url' <<<"$answer" | tr -d '\r')" || fail "$unsure"
  jq -e -n 'input as $sent | input
    | .source_branch == $sent.source_branch and .target_branch == $sent.target_branch' <<<"$payload
$answer" >/dev/null 2>&1 || fail "$made was created, but not with the source and target branch that were asked for"
  keeps_description "$payload" "$answer" || fail "$made was created, but GitLab's answer does not hold the description that was sent"
  printf '%s\n' "$made"
}

change_edit() {
  # forge.sh has checked the arguments and their order.
  local branch="" file change number text payload answer
  if [ "$1" = "--branch" ]; then
    branch="$2"
    shift 2
  fi
  file="$2"
  need_host
  if [ -z "$branch" ]; then branch="$(current_branch)" || exit 1; fi
  change="$(branch_change "$branch")" || exit 1
  number="$(jq -r '.iid | floor' <<<"$change" | tr -d '\r')" || fail "could not read the merge request number"
  text="$(body_text --body-file "$file")" || fail "could not read the new description"
  payload="$(jq -c '{description: .}' <<<"$text")" || fail "could not build the change"
  answer="$(api_write PUT "projects/:id/merge_requests/$number" "$payload")" \
    || fail "PUT projects/:id/merge_requests/$number failed or its answer is unreadable"
  keeps_description "$payload" "$answer" \
    || fail "GitLab accepted the request, but its answer does not hold the new description of merge request $number"
}

# remote_git ARGS...: a git call that reaches origin. It cannot wait for a typed password, and its
# stdout goes to stderr: a verb's stdout is its answer.
remote_git() {
  GIT_TERMINAL_PROMPT=0 git "$@" </dev/null >&2
}

# change update-branch N: the merge of the target branch into the source branch, made from git
# objects alone and pushed. No working-tree file, index or local branch is touched.
change_update_branch() {
  local number change source target shown name info default head_tip base_tip out rc names new reads
  number="$(plain_number "$1")"
  need_host
  change="$(read_change "$number")" || exit 1
  jq -e '.state == "opened"' <<<"$change" >/dev/null 2>&1 \
    || fail "merge request $number is not open, so nothing was pushed"
  jq -e '(.source_project_id | type) == "number" and (.target_project_id | type) == "number"
         and .source_project_id == .target_project_id' <<<"$change" >/dev/null 2>&1 \
    || fail "the source branch of merge request $number is not in this project, so nothing was pushed"
  source="$(jq -r '.source_branch' <<<"$change" | tr -d '\r')" || fail "could not read merge request $number"
  target="$(jq -r '.target_branch' <<<"$change" | tr -d '\r')" || fail "could not read merge request $number"
  shown="$(jq -r '.sha' <<<"$change" | tr -d '\r')" || fail "could not read merge request $number"
  for name in "$source" "$target"; do
    git check-ref-format "refs/heads/$name" \
      || fail "merge request $number names a branch that git does not accept, so nothing was pushed"
  done
  # The default branch is never pushed to. A project that cannot be read, or has none, refuses too.
  info="$(read_project)" || exit 1
  default="$(jq -r '.default_branch // ""' <<<"$info" | tr -d '\r')" || fail "could not read the default branch"
  [ -n "$default" ] \
    || fail "the project has no default branch, so '$source' cannot be ruled out as it, and nothing was pushed"
  [ "$source" != "$default" ] \
    || fail "the source branch of merge request $number is the project's default branch '$default', so nothing was pushed"

  # --refmap= keeps a configured fetch refspec from moving any other ref.
  remote_git fetch --no-tags --refmap= origin "+refs/heads/$source:refs/remotes/origin/$source" \
    "+refs/heads/$target:refs/remotes/origin/$target" \
    || fail "could not fetch '$source' and '$target' from origin, so nothing was pushed"
  # By their full names: a local branch or tag may be called origin/<name>.
  head_tip="$(git rev-parse --verify --quiet "refs/remotes/origin/$source^{commit}")" \
    || fail "'$source' on origin is not a commit, so nothing was pushed"
  base_tip="$(git rev-parse --verify --quiet "refs/remotes/origin/$target^{commit}")" \
    || fail "'$target' on origin is not a commit, so nothing was pushed"
  [ "$head_tip" = "$shown" ] \
    || fail "'$source' on origin is at $head_tip, not at the head GitLab shows for merge request $number ($shown), so nothing was pushed"
  rc=0
  git merge-base --is-ancestor "$base_tip" "$head_tip" || rc=$?
  case "$rc" in
    0) return 0 ;;
    1) ;;
    *) fail "could not compare '$source' with '$target', so nothing was pushed" ;;
  esac

  # The tree of the merge, then the conflicted files, one a line; a newline in a name reads as `?`.
  rc=0
  out="$(git merge-tree --write-tree --name-only --no-messages -z "$head_tip" "$base_tip" | tr '\n\000' '?\n')" || rc=$?
  if [ "$rc" -eq 1 ]; then
    names="$(jq -R -s -r "$CHANGE_DEFS"'split("\n") | .[1:] | map(select(length > 0) | printable) | join(", ")' <<<"$out" | tr -d '\r')"
    fail "merging '$target' into '$source' conflicts in: $names (nothing was pushed)"
  fi
  [ "$rc" -eq 0 ] || fail "git merge-tree failed (status $rc), so nothing was pushed. This verb needs git 2.38 or newer"
  if ! git var GIT_AUTHOR_IDENT >/dev/null 2>&1 || ! git var GIT_COMMITTER_IDENT >/dev/null 2>&1; then
    export GIT_AUTHOR_NAME="forge-gitlab.sh" GIT_AUTHOR_EMAIL="forge-gitlab@localhost.invalid"
    export GIT_COMMITTER_NAME="forge-gitlab.sh" GIT_COMMITTER_EMAIL="forge-gitlab@localhost.invalid"
  fi
  new="$(git commit-tree "${out%%$'\n'*}" -p "$head_tip" -p "$base_tip" -m "Merge branch '$target' into '$source'")" \
    || fail "could not make the merge commit, so nothing was pushed"
  # --no-follow-tags, so a user's push.followTags sends no tag along.
  remote_git push --no-follow-tags origin "$new:refs/heads/$source" \
    || fail "the push of the merge commit $new to '$source' on origin failed"

  # GitLab takes a moment to show a pushed commit as the head, and the caller reads the head next.
  reads=0
  while :; do
    reads=$((reads + 1))
    if change="$(read_change "$number")" && jq -e --arg sha "$new" '.sha == $sha' <<<"$change" >/dev/null 2>&1; then
      return 0
    fi
    [ "$reads" -lt 30 ] || break
    sleep 2 || break
  done
  fail "$new was pushed to '$source', but GitLab did not show it as the head of merge request $number after $reads read(s)"
}

# merge_hold CHANGE NUMBER SHA: `ok` when CHANGE is open at SHA and reads as mergeable, else why it
# is not one to merge: a moved head, a state, or its detailed_merge_status.
merge_hold() {
  jq -r --arg n "$2" --arg sha "$3" "$CHANGE_DEFS"'
    (.detailed_merge_status // "absent" | tostring | printable) as $status
    | if .sha != $sha then "the head of merge request \($n) moved: it is \(.sha | printable), not \($sha)"
      elif .state != "opened" then "merge request \($n) is not open: it is \(.state) (detailed_merge_status \($status))"
      elif .detailed_merge_status != "mergeable" then "merge request \($n) has detailed_merge_status \($status)"
      else "ok" end' <<<"$1" | tr -d '\r'
}

# merged_at CHANGE NUMBER SHA: CHANGE is merge request NUMBER, merged, at head SHA.
merged_at() {
  jq -e --arg n "$2" --arg sha "$3" '.iid == ($n | tonumber) and .state == "merged" and .sha == $sha' <<<"$1" >/dev/null 2>&1
}

# change merge N --squash --match-head-commit SHA: one PUT of exactly {sha, squash}, so GitLab merges
# that head or nothing, and no auto-merge is scheduled. The PUT is never repeated, and nothing is
# decided from glab's error text.
change_merge() {
  # forge.sh has checked the arguments and their order.
  local number sha="$4" change why payload answer waits=0
  number="$(plain_number "$1")"
  need_host
  # The floor lets an unsettled merge status pass, so the wait for it is here.
  while :; do
    change="$(read_change "$number")" || exit 1
    why="$(merge_hold "$change" "$number" "$sha")" || fail "could not judge merge request $number, so nothing was merged"
    [ "$why" != "ok" ] || break
    jq -e --arg sha "$sha" "$CHANGE_DEFS"'.sha == $sha and .state == "opened" and (.detailed_merge_status | merge_state) == "UNKNOWN"' \
      <<<"$change" >/dev/null 2>&1 || fail "$why, so nothing was merged"
    [ "$waits" -lt 12 ] || fail "$why after $waits more reads, so nothing was merged"
    waits=$((waits + 1))
    sleep 5 || fail "$why, and the wait failed, so nothing was merged"
  done
  payload="$(jq -n -c --arg sha "$sha" '{sha: $sha, squash: true}')" || fail "could not build the merge"
  if answer="$(api_write PUT "projects/:id/merge_requests/$number/merge" "$payload")" \
      && merged_at "$answer" "$number" "$sha"; then
    return 0
  fi
  change="$(read_change "$number")" \
    || fail "the merge of merge request $number may have been made: the PUT failed or its answer is unreadable, and so is the merge request, so look at it before repeating"
  if merged_at "$change" "$number" "$sha"; then
    echo "forge-gitlab.sh: the PUT failed or its answer is unreadable, but merge request $number is merged at $sha" >&2
    return 0
  fi
  why="$(merge_hold "$change" "$number" "$sha")" || fail "the merge of merge request $number may have been made: look at it before repeating"
  [ "$why" != "ok" ] || why="GitLab still reads it as mergeable, so the reason is not known"
  fail "the PUT to merge merge request $number failed or did not merge it: $why"
}

# unsupported WHAT: what GitLab has no counterpart here for, with its own exit status.
unsupported() {
  echo "forge-gitlab.sh: '$1' is not supported on this backend" >&2
  exit 6
}

group="${1:-}"
verb="${2:-}"
[ "$group" != "snapshot" ] || unsupported "snapshot $verb"
if [ "$group $verb" = "repo protection" ] && [ "${5:-}" = "--rules" ]; then
  unsupported "repo protection --rules"
fi
# A scheduled run is not read here and no run is rerun. ${8} is the --event value, in the argument
# order forge.sh requires.
if [ "$group $verb" = "ci runs" ] && [ "${8:-}" = "schedule" ]; then
  unsupported "ci runs --event schedule"
fi
[ "$group $verb" != "ci rerun" ] || unsupported "ci rerun"
# A merge here lands as one commit, so no other method is offered.
if [ "$group $verb" = "change merge" ] && [ "${4:-}" != "--squash" ]; then
  unsupported "change merge ${4:-}"
fi
case "$group $verb" in
  "auth check"|"repo info"|"issue list"|"issue view"|"issue authors"|"issue label-events") ;;
  "repo protection"|"label list"|"milestone list") ;;
  "change list"|"change view"|"change checks"|"ci runs"|"ci run-log") ;;
  "issue comment-updated") ;;
  "issue create"|"issue comment"|"issue label-add"|"issue label-remove"|"issue close"|"label ensure") ;;
  "issue block") ;;
  "change create"|"change edit"|"change update-branch"|"change merge") ;;
  "repo create"|"repo list") ;;
  *) die "'$group $verb' is not implemented for GitLab yet (#684)" ;;
esac
shift 2
if [ "$group $verb" = "auth check" ] && ! command -v glab >/dev/null 2>&1; then
  echo "forge-gitlab.sh: glab (GitLab CLI) is not installed" >&2
  exit 127
fi
command -v jq >/dev/null 2>&1 || fail "jq is not installed"
command -v glab >/dev/null 2>&1 || fail "glab (GitLab CLI) is not installed"

case "$group $verb" in
  "auth check") auth_check "$@" ;;
  "repo info") repo_info "$@" ;;
  "repo protection") repo_protection "$@" ;;
  "label list") label_list "$@" ;;
  "milestone list") milestone_list "$@" ;;
  "issue list") issue_list "$@" ;;
  "issue view") issue_view "$@" ;;
  "issue authors") issue_authors "$@" ;;
  "issue label-events") issue_label_events "$@" ;;
  "issue comment-updated") comment_updated "$@" ;;
  "change list") change_list "$@" ;;
  "change view") change_view "$@" ;;
  "change checks") change_checks "$@" ;;
  "ci runs") ci_runs "$@" ;;
  "ci run-log") ci_run_log "$@" ;;
  "issue create") issue_create "$@" ;;
  "issue comment") issue_comment "$@" ;;
  "issue label-add") issue_label add "$@" ;;
  "issue label-remove") issue_label remove "$@" ;;
  "issue close") issue_close "$@" ;;
  "issue block") issue_block "$@" ;;
  "label ensure") label_ensure "$@" ;;
  "change create") change_create "$@" ;;
  "change edit") change_edit "$@" ;;
  "change update-branch") change_update_branch "$@" ;;
  "change merge") change_merge "$@" ;;
  "repo create") repo_create "$@" ;;
  "repo list") repo_list "$@" ;;
esac
