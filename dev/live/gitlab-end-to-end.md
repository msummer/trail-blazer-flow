# GitLab end-to-end runs: the run sheet

A run sheet for the maintainer. It takes one issue from open to merged on a GitLab project, twice:
first on GitLab.com (Run 1), then on a self-managed instance (Run 2). A *self-managed instance* is a
GitLab that you or your company run. **The self-managed run is the release gate.** It passed on
2026-12-28. The GitLab.com run has not passed yet. ADR 0003 has the record.

You can follow this sheet without reading the code. Setup is in
[the GitLab setup guide](../../docs/reference/gitlab.md). A *merge request* is GitLab's name for a
pull request.

## Before you start

**Names used below.**

- *Harness checkout*: a clone of this repository on `main`, up to date. `<harness>` is its path.
- *Probe project*: a throwaway GitLab project for Steps A and B.
- *Run project*: a second throwaway GitLab project, for Step C.
- *Project checkout*: your clone of one of those two projects.
- `<host>` is the GitLab host name, `<group>/<project>` a project's path, and `<n>` an issue or merge
  request number.

Use both projects on each instance. Do not use one project for both, because the live suite leaves
commits on the default branch.

**What counts as a manual step.** A run passes only with no manual step outside the normal approvals.
These are allowed:

- writing the issue
- approving the plan (the comment and the label)
- merging, if the merge is not delegated to the cycle
- saying "Run the cycle" again

Anything else fails the run. Examples: a hand edit, a label repair, a command you run to unblock the
cycle, or answering a permission prompt. The rule applies from Step C row 10 on. The rows before it
set the project up. A command that only reads, to check a result, does not count.

In this sheet the merge is delegated to the cycle, so you do not merge.

**Rules.**

- Use your own sign-in. The harness holds no token for you.
- Record the GitLab version, the edition, the harness commit and the results.
- Never record the host, the project path, a user name or a token. This covers pasted output too.

## The plugin under test

The installed plugin follows the version field on `main`, and that field changes only at a release.
So an installed copy can be older than `main`. Start every session for these runs from your harness
checkout:

1. Go to the project checkout.
2. Run `claude --plugin-dir <harness>`.
3. In the session, say "Run harness-version.sh". It prints a version and a commit.
4. In a second terminal, run `git -C <harness> rev-parse --short HEAD`.
5. Stop unless the two commits are the same. A `-` in place of the commit means the installed plugin
   answered, not your checkout.

## Step A: record the version

1. Sign in to the instance, as step 2 of [the setup guide](../../docs/reference/gitlab.md#2-sign-in)
   says.
2. Create the probe project with a README, so that the default branch has a commit.
3. Run `git clone` with the project's address.
4. Go to that project checkout.
5. Run `glab api version | jq -r .version`.
6. Record the value.
7. Record the edition (Community or Enterprise) and the tier. Read them from the instance's Help page.

`glab api version` answered on GitLab 19.7.0 and on GitLab.com. If it
fails, read the version from the Help page. That failure is not a failed run.

**If the version is older than 19.7.0, Step B is required.** 19.7.0 is the version the probes were run
on. Otherwise Step B is optional.

## Step B: the live suite and probes P1 to P6

The probes are the questions in [ADR 0003](../../docs/adr/0003-forge-layer.md), "Probes". The live
suite, [`gitlab-read.sh`](gitlab-read.sh), answers some of them. You answer the rest by hand. Use the
probe project only: **some steps below can merge.**

### B1. Prepare the probe project

1. Set the merge method to "Fast-forward merge".
2. Allow squashing.
3. Turn on "Auto-close referenced issues on default branch".
4. Turn "Pipelines must succeed" off.
5. Give the project a runner.
6. Create an access token for your own account with the `api` scope. Your account needs at least the
   Developer role, and the right to push and to merge to the default branch.

Where the settings are is in [the setup guide](../../docs/reference/gitlab.md#set-up), "Set up".

### B2. Run the live suite

Run these in the harness checkout, in a terminal where `CI` is not set.

1. `export TBF_LIVE_GITLAB_HOST=<host>`
2. `export TBF_LIVE_GITLAB_PROJECT=<group>/<project>`
3. `export TBF_LIVE_GITLAB_CONFIRM=<group>/<project>`
4. For an instance served over plain HTTP only: `export TBF_LIVE_GITLAB_PROTOCOL=http`
5. `read -rs TBF_LIVE_GITLAB_TOKEN`, then paste the token and press Enter. Nothing is shown.
6. `export TBF_LIVE_GITLAB_TOKEN`
7. `TBF_LIVE_GITLAB_MERGE=1 bash dev/live/gitlab-read.sh`
8. `unset TBF_LIVE_GITLAB_TOKEN`

Expect the last line `gitlab live suite: every check passed`. The exit status is 0 for passed, 1 for
failed and 2 for not run. **Any `FAIL` stops the run.**

Record the last line, every `FAIL` line and every `note` line.

### B3. What covers each probe

| Probe | What it asks | Suite checks | By hand |
|---|---|---|---|
| P1 | Are `<!-- ... -->` markers kept byte for byte? | `issue-view`, `write-plan-comment`, `probe-q3-edit` | B4: a marker in an issue description |
| P2 | What does the merge API answer when it refuses, and under each squash setting? | `merge-stale-head-refused`, `merge-raw-stale-sha`, `merge-change-merge`, `merge-one-commit` | B5 and B6 |
| P3 | Can "closed by a merge" be told from "closed by hand"? | `state-reason-closed`, `merge-issue-closed` | Not repeated: `closed_by`, because no verb reads it |
| P4 | Does a local merge and a push leave the merge request mergeable, with a new pipeline? | `merge-update-branch`, then `merge-change-merge` | B7 |
| P5 | Are members through a group listed? | none | B8 |
| P6 | Does `glab api` behave as the backend expects? | `assumption-paging`, `assumption-not-found`, and every read | Not repeated: the wrapped `glab` commands, because the backend does not use them |

The merge commit method, part of P2 and P4, is not repeated either: the doctor requires fast-forward.

The steps in B4 to B8 use your own `glab` sign-in. Run them in the project checkout of the probe
project. In a `glab api` path, `:id` stands for that project. In a checkout with no `## Forge` section
in `CLAUDE.md`, put `HARNESS_FORGE=gitlab` in front of each command that runs `forge.sh`.

### B4. P1 by hand: a marker in an issue description

1. Write a file `marker.md` that holds one line: `text <!-- probe marker --> text`
2. Run `bash <harness>/bin/forge.sh issue create --title "marker probe" --body-file marker.md`. The
   number at the end of the printed URL is `<n>`.
3. Run `bash <harness>/bin/forge.sh issue view <n> --json body`.
4. Expect the line in `body`, unchanged. Record yes or no.

### B5. P2 by hand: the refusals

**Make a probe merge request** like this for each case:

1. `git fetch origin`
2. `git switch -c <branch> origin/<default branch>`
3. Add the file the case names.
4. `git add -A`
5. `git commit -m probe`
6. `git push origin <branch>`
7. Open a merge request from the branch in the page. Its number is `<n>`.

**Read the status**, then **send a raw merge call**:

1. `glab api "projects/:id/merge_requests/<n>" --method GET | jq -r '.detailed_merge_status, .sha'`
   prints the status word and the head commit, `<sha>`. If the word is `unchecked` or `checking`,
   read again.
2. **If the word is `mergeable`, do not send the call.** It would merge. Record the word.
3. `jq -n -c --arg s <sha> '{sha: $s, squash: true}' | glab api "projects/:id/merge_requests/<n>/merge" --method PUT --header 'Content-Type: application/json' --input -`
4. Expect the command to fail with status 405. Record the status word and the status code, not the
   whole output.

**Do these cases with "Pipelines must succeed" on.** Turn it on before you start them. GitLab's
documentation says that with it on, a merge request with no successful pipeline cannot merge. With it
off, the raw call may merge a change whose pipeline failed.

| Case | What the branch holds | Expected status word |
|---|---|---|
| No pipeline | A new text file, and no CI file | any word but `mergeable`; record it |
| Failed pipeline | A `.gitlab-ci.yml` with the job `probe: {script: ["exit 1"]}`; read after the job has failed | `ci_must_pass` |
| Running pipeline | A `.gitlab-ci.yml` with the job `probe: {script: ["sleep 600"]}`; read while the job runs | `ci_still_running` |

Then turn "Pipelines must succeed" off, and do these:

| Case | How to make it | Expected status word |
|---|---|---|
| Draft | A new text file; mark the merge request as draft | `draft_status` |
| Behind | A new text file; after opening the merge request, add a commit to the default branch | `need_rebase` |
| Already merged | A new text file; merge the merge request in the page, then read the status | `not_open` |

A moved head is not listed: the suite's `merge-raw-stale-sha` covers it.

### B6. P2 by hand: the squash settings

Keep "Pipelines must succeed" off.

1. Set the squash setting to "Do not allow".
2. Make a probe merge request with two commits and no CI file.
3. Run `git fetch origin`.
4. Run `git rev-parse origin/<default branch>`. This is the old tip.
5. Read the status until it is `mergeable`.
6. Send the raw merge call from B5, with `squash: true`.
7. Run `git fetch origin`.
8. Run `git log --oneline <old tip>..origin/<default branch>`.
9. Expect two commits: GitLab ignored `squash`. Record the count.
10. Set the squash setting to "Require".
11. Do steps 2 to 8 again on a new branch, with `squash: false` in the call.
12. Expect one commit: GitLab squashed anyway. Record the count.
13. Allow squashing again, without requiring it.

### B7. P4 by hand: update a branch

1. Make a probe merge request whose branch holds a `.gitlab-ci.yml` with the job
   `probe: {script: ["echo ok"]}`.
2. Add a commit to the default branch, so that the merge request is behind.
3. Run `bash <harness>/bin/forge.sh change update-branch <n>`.
4. Run `bash <harness>/bin/forge.sh change checks <n> --text`.
5. In the page, open the newest pipeline of the merge request. Its commit should be the new head of
   the branch.
6. Expect a pipeline on the new head. Record yes or no.

### B8. P5 by hand: members through a group

You need three more accounts: one that is a member only through a parent group, one only through an
invited group, and one with no access. **If you do not have them, record "not run".**

1. Note the numeric user ID of each account.
2. For each, run
   `glab api "projects/:id/members/all?per_page=100&user_ids[]=<id>" --method GET | jq -c 'map(.access_level)'`,
   with that ID as `<id>`.
3. Expect one access level for each of the two group members. An invited group's level caps it.
4. Expect `[]` for the account with no access. The backend reads a user who is missing from this
   answer as having no access. ADR 0003 recorded a 404 for the single-member path, which this
   command does not use.
5. Record the three results, without names or IDs.

## Step C: one issue from open to merged

Use the run project. Do the rows in order.

| # | Do | Expect | Record |
|---|---|---|---|
| 1 | Create a small project with one test, and a CI file that runs the test on merge requests (example below). | The default branch holds the test and the CI file. | nothing |
| 2 | Give the project a runner, the program that runs CI jobs. | The project can run jobs. | nothing |
| 3 | Clone it, and start a session as "The plugin under test" says. | The two commits are the same. | the harness commit |
| 4 | Follow [the setup guide](../../docs/reference/gitlab.md#set-up), "Set up", for this project. | The doctor ends with `0 fail`. | the doctor's summary line and each `WARN` |
| 5 | Add the merge autonomy section (below) to `CLAUDE.md`. | The file holds the section. | nothing |
| 6 | Lift both merge denies, as step 3 of [the README's steps](../../README.md#turn-it-on-step-by-step) says. A deny in your user-level settings file also blocks the merge. | No settings file denies a merge, and the merge command is allowed. | nothing |
| 7 | Commit and push the changed files from a plain terminal. | The default branch holds them. | nothing |
| 8 | Start a new session, and run `check-harness.sh`. | `0 fail`, and a line that starts `merge autonomy: active`. | the summary line |
| 9 | Write one small issue. It must not ask for a change to a governance path: a file whose change always waits for a person, such as `.gitlab-ci.yml`, `.gitlab/` or `CLAUDE.md`. | The issue is open. | its number |
| 10 | Say "Run the cycle". | A plan comment on the issue, and the label `plan-proposed`. | pass or fail |
| 11 | In the page, copy the plan comment's link with "Copy link". | You have the link. | nothing |
| 12 | Post a comment that holds only `approve ` and the link. | The comment is posted. | which editor you used: plain text or rich text |
| 13 | Add the label `plan-approved`. | The issue carries it. | nothing |
| 14 | Say "Run the cycle". | A `claude/<n>-…` branch, a verifier pass, a merge request whose description holds `Closes #<n>`, and the label `pr-open`. If this pass also merged the merge request, the label is already gone, which is correct. | pass or fail; what the run said about CI |
| 15 | If the merge request is not merged yet, say "Run the cycle" again. | The cycle merges it, in the same pass as row 14 or in the next one. | how many passes it took |
| 16 | Run `git fetch origin`, then `git log --oneline -3 origin/<default branch>`. | One new commit on the default branch for the whole change. | pass or fail |
| 17 | Say "Run the cycle" once more. | The run cleans up after the merge. | pass or fail |
| 18 | Run `bash <harness>/bin/forge.sh issue view <n> --json state,stateReason,labels`. | `CLOSED`, `COMPLETED`, and no `pr-open`. | the three values |
| 19 | Run `git branch --list 'claude/*'`. | The issue's branch is gone. | pass or fail |

Row 12 also tries probe A7, how the page stores a pasted link. If the run says the approval does not
count, record the reason it gives.

After row 12, post no other comment on the issue. A comment from you there after the approval holds
the merge. A comment on the merge request does not hold it, but post none there either, so that the
run stays comparable.

An example CI file for row 1. Put your test command in place of `<test command>`:

```yaml
test:
  script: ["<test command>"]
  rules:
    - if: '$CI_PIPELINE_SOURCE == "merge_request_event"'
```

The section for row 5:

```markdown
## Merge autonomy policy
The cycle may merge harness PRs whose plan was approved, whose verifier verdict
is pass, and whose CI is green.
```

With "Pipelines must succeed" off, the doctor in row 8 can warn that no required status check is
configured. That is allowed.

### Known limits you may see

- **#748: `gh` is not on the PATH.** The stop switch answers `stop=unknown` with
  `reason=gh-not-found`, and the run halts. The doctor does not report it. Check `gh --version` before
  you start.
- **#747: the CI watch is early.** In row 14 the run can say there are no checks
  (`no checks reported on the '<branch>' branch`) although the project has CI. The merge can then
  come one pass later. This is not a failure.
- **#737: a wrong link in a cleanup comment.** A comment can name the merge request as `PR #<n>`, and
  GitLab links `#<n>` to an issue. This is not a failure.

## Verdict

A run **passes** when every row of Step C gave what it expects, the cycle did the merge, Step B passed
if it was required, and there was no manual step outside the normal approvals. A known limit above is
not a failure unless it made you take such a step. Otherwise the run **fails**.

Copy this block for each run, and fill it in:

```
instance: GitLab.com | self-managed
GitLab version:
edition and tier:
harness commit:
date:
Step B: not required | passed | failed
  P1:
  P2:
  P3:
  P4:
  P5:
  P6:
Step C:
  doctor (rows 4 and 8):
  plan (row 10):
  approval (rows 11 to 13, editor used):
  build (row 14):
  merge (rows 15 and 16, passes needed):
  cleanup (rows 17 to 19):
manual steps outside the normal approvals: none | list
verdict: pass | fail
```

## Run 1: GitLab.com

Follow this sheet as written. `<host>` is `gitlab.com`, so the projects need no `## Forge` section.
Use any runner the projects can reach.

## Run 2: self-managed (the release gate)

Follow this sheet again, with these differences:

- **The host.** `<host>` is your instance. Sign in to it, as the setup guide says.
- **The `## Forge` section.** Add it to the run project's `CLAUDE.md` before any harness script runs,
  as step 4 of the setup guide says.
- **The runner.** Register one for the projects if the instance has none they can use.

## After both runs pass

### 1. Remove the "experimental" marks

| File | Where |
|---|---|
| `README.md` | "Prerequisites", the GitLab line |
| `README.md` | "Path A", step 3 |
| `README.md` | "The CLAUDE.md contract", table row 14 |
| `README.md` | "Running on GitLab", the status line and the supported list |
| `docs/reference/gitlab.md` | "Status", and the first row of "What is supported" |
| `docs/reference/forge.md` | "The forge layer", the first paragraph |
| `docs/reference/forge.md` | "The GitLab mapping", the first paragraph about support |
| `docs/reference/architecture.md` | the `forge-gitlab.sh` line in the layout |
| `docs/reference/claude-md-contract.md` | item 14 |
| `docs/reference/safety-model.md` | the paragraph on the push that `change update-branch` makes |
| `docs/reference/safety-model.md` | "Approval on GitLab" |
| `docs/reference/workflow.md` | "Starting a new project", the sentence about GitLab |
| `docs/reference/workflow.md` | "Approving on GitLab" |
| `skills/project-kickoff/references/gitlab.md` | the first paragraph |

To check the list, run `grep -rni experimental README.md docs/reference skills`. One hit is not a
mark: the sentence in `forge.md` that says GitLab's own `Query.note` is marked experimental.

### 2. Change the sentences that say something was not run

Change only what the runs showed.

- `README.md`, "Running on GitLab": the whole cycle, and the versions and editions tried.
- `docs/reference/gitlab.md`, "Status" and the last row of "What is supported".
- `docs/reference/forge.md`, "What has been run live": the sentence on a whole harness cycle and the
  "Not run" paragraph.
- A7, only if the two runs used different editors and both approvals counted:
  `docs/reference/forge.md` ("Approving a plan" and the "Not run" paragraph) and the header of
  `dev/live/gitlab-read.sh`.
- `docs/adr/0003-forge-layer.md`, "Implementation": the sentence that starts "Neither end-to-end run".
- If Step B ran on another version: `docs/reference/forge.md`, "The open-to-merged case" (the last
  sentence), and the header of `dev/live/gitlab-read.sh` (the sentence that starts "Nothing here has
  been tried").
- This sheet: "Neither run has happened yet", and the note on `glab api version` if it ran.

### 3. Record the results in ADR 0003

Add a dated amendment with both filled-in blocks. Do not edit older amendments.

### 4. Cut the release

The release pull request does these, as in the README, "Releasing a new version". Removing the marks
can be part of it, or a pull request just before it.

1. Set `version` to `4.0.0` in `.claude-plugin/plugin.json`.
2. Retitle `## Unreleased` in `CHANGELOG.md` to `## v4.0.0`.
3. Add one sentence with the run results to the release introduction there.
4. After the merge, create the annotated tag `v4.0.0` and push it.
5. Close the milestone, once it has no open issues.
6. Publish the GitHub Release.
