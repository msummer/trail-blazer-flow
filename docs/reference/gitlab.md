# GitLab

> Part of the [reference documentation](README.md). A quoted section name such as "Safety model"
> or "The CLAUDE.md contract" refers to a heading in this reference set or in the top-level
> [README](../../README.md) — the [index](README.md#where-each-section-lives) says which file holds it.

This is the setup guide for a project on GitLab, either GitLab.com or a self-managed instance (a
GitLab that you or your company run). GitLab calls a pull request a *merge request*. How the harness
talks to GitLab, verb by verb, is in [forge.md](forge.md#the-gitlab-mapping), "The GitLab mapping".

## Status

GitLab support is **experimental**. On a local GitLab 19.7.0 (Free), the live suite's open-to-merged
case passed at commit `3a3a818`: one merge request went from open to merged and its issue was closed.
A whole harness cycle then ran on that instance at commit `0e0c03d`: one issue went from open to merged
with no manual step, and the cycle did the merge. The same run on GitLab.com was not completed,
because the test account could not start CI jobs. The steps below were followed once, for that
run. `repo create` and `repo list`, which project kickoff uses, have not been run
against a live GitLab.

## What is supported

| Surface | Status |
|---|---|
| Planning, building, verifying, opening a merge request, squash merging, post-merge cleanup, kickoff | experimental |
| Live tracker | not supported |
| The check of a scheduled pipeline for a `red-main` issue | not supported |
| Codex with GitLab | not supported |
| Plan auto-approval, in any mode | not supported |
| Full-auto orders | not supported |
| Merging bot-authored (Dependabot-style) requests | never; the floor holds them |
| Versions other than 19.7.0, other editions | not verified; written for 16.0 and newer |

The *floor* is the set of checks a merge request must pass before the harness merges it.

## Set up

You also need what the [README's prerequisites](../../README.md#prerequisites) list, except `gh`,
GitHub's command line tool, which is not needed on GitLab. In the steps below, `<host>` is your
GitLab host name, for example `gitlab.com`.

For a new project, do steps 1 and 2, then follow the README's
[Path A](../../README.md#path-a--start-a-brand-new-project), and approve plans as step 8 says. Kickoff
creates or selects the GitLab project and writes the files. A project it creates gets an HTTPS
`origin`, so pushing needs a git credential for that host.

For an existing project, do all the steps.

### 1. Install the tools

1. Install `glab`, GitLab's command line tool.
2. Install `jq`.
3. Install `git` 2.38 or newer.

### 2. Sign in

1. Run `glab auth login --hostname <host>`. For an instance served over plain HTTP, add
   `--api-protocol http`.
2. Run `glab auth status --hostname <host>`. It should say that you are signed in.

Instead of signing in, you can set `GITLAB_TOKEN` and `GITLAB_HOST` in the environment of the
session. For plain HTTP, set `GLAB_API_PROTOCOL` to `http` too. Do not type the token on a command
line, and do not put it in a file of the repository. See "The token" below for what a token needs.

### 3. Set up git access

1. Run `git ls-remote origin`. It must work without asking for anything.
2. If the SSH host of `origin` differs from the web host, set `GITLAB_HOST` to the web host in the
   environment of the session.

### 4. Name the host in `CLAUDE.md`

Skip this step when the host of `origin` is `gitlab.com`. Otherwise, add this section to
`CLAUDE.md` before any harness script runs:

````markdown
## Forge

```
host: gitlab
```
````

The rules are in [forge.md](forge.md#backend-choice), "Backend choice".

### 5. Set the project settings

The doctor checks these. A setting it cannot read is a `WARN`.

| Setting | Set it to | Where | The doctor, when it is not so |
|---|---|---|---|
| Merge method | "Fast-forward merge" | Settings > Merge requests | `FAIL` |
| Squashing | any choice but "Do not allow" | Settings > Merge requests | `FAIL` for "Do not allow" |
| "Auto-close referenced issues on default branch" | on | Settings > Repository | `WARN` |
| "Pipelines must succeed" | your choice; when it is on, the project needs a CI file | Settings > Merge requests, under "Merge checks" | `FAIL` when it is on and there is no CI file |
| Default branch protection | protected | Settings > Repository > Branch rules | `WARN` |

The CI file is `.gitlab-ci.yml`, or the file the project's CI settings name. The doctor's exact rules
are in [forge.md](forge.md#the-gitlab-mapping), "The doctor's settings checks".

GitLab protects the default branch by default, so the last row is usually only a check:

1. Open Settings > Repository.
2. Expand "Branch rules". An older instance shows "Protected branches" on the same page instead.
3. Look for a rule that covers the default branch.

### 6. Add the settings file

1. Do step 1 of the README's [Path B](../../README.md#path-b--add-the-harness-to-an-existing-repo).
   It adds `.claude/settings.json`. No `glab` entry is needed (see "What stays the same" below).

### 7. Run the doctor

1. Start a Claude Code session in the project.
2. Say "Run harness-setup". It runs the doctor, `check-harness.sh`, creates any missing labels,
   audits `CLAUDE.md` and records the test baseline.
3. To run the doctor alone later, run `check-harness.sh` in the session.

On a set-up project, expect a `PASS` line for each of these, among others:

- `forge backend: gitlab (chosen by …)`
- `glab installed and authenticated`
- the lifecycle labels
- `GitLab merge method: fast-forward`
- `GitLab squash setting: squashing is allowed`
- `GitLab auto-close: a merged merge request closes its issue`
- `GitLab CI file: …`
- `branch protection enabled on <branch>`

Some of the doctor's other lines still use GitHub wording, such as `gh not ready`.

### 8. Approve a plan

On GitLab the `plan-approved` label only queues the issue. Also post a comment that holds only
`approve <link to the plan comment>`. The full rule, and how to take an approval back, are in
[forge.md](forge.md#the-gitlab-mapping), "Approving a plan".

## What stays the same

- **`templates/repo-settings.json`** needs no `glab` entry. Of the scripts in `bin/`, only
  `forge-gitlab.sh` runs `glab`, and only `forge.sh` runs that backend, so the
  `Bash(forge.sh …)` entries are the ones that apply. `glab auth login` is yours to type, and so
  is the `glab api` command on the stop switch's `clear=` line (see
  [workflow.md](workflow.md), "Stopping a cycle").
- **The agent boundary** (`hooks/agent-boundary.sh`) keeps denying `glab` as a command word to the
  implementer and verifier subagents.
- **A token goes in no file of the repository, no log, no issue and no merge request.**

## The token

A fine-grained access token names its permissions one by one. The permission names and versions here
are from GitLab's documentation, read 2026-12-26, and **have not been run live**: no token holding
only these has been tried against a GitLab. Which call needs which permission is our own reading of
`bin/forge-gitlab.sh` and its callers, an inference in every row.

Fine-grained tokens are beta in GitLab 18.10 and generally available in 19.2. On an older instance,
use a legacy token with the `api` scope. That `api` is enough is our inference from the scope
descriptions.

**(a) For the cycle:**

| Permission | What uses it |
|---|---|
| User: Read | `auth check`, and the comment's author that `issue comment-updated` reads. Without it that verb fails on purpose, because an edit could be hidden |
| Project: Read | `projects/:id`: `repo info`, `repo protection` and the host and path checks |
| Member: Read | the role of an author or of a label event's user |
| Work Item: Read, Create, Update | Read: `issue list`, `issue view`, `issue authors`, `issue label-events`. Create: `issue create`. Update: `issue label-add`, `issue label-remove`, `issue block`, `issue close` |
| Label: Read, Create, Update | Read: `label list`, and the check that a label exists. Create and Update: `label ensure`, which only `setup-labels.sh` runs |
| Merge Request: Read, Create, Update, Merge | Read: `change list`, `change view`, `change checks`. Create: `change create`. Update: `change edit`. Merge: `change merge` |
| Pipeline: Read | `ci runs` and the pipelines of a merge request |
| Job: Read | the jobs of a pipeline, and the traces `ci run-log` prints |
| Commit: Read | the commit of a merged results pipeline |
| Protected Branch: Read | `repo protection` |
| Note: Read (GraphQL) | the query of `issue comment-updated` |
| Code: Download, Push | `git fetch` and `git push`, `change update-branch` included, when git signs in with this token |

`Repository: Read` is not needed, because no verb reads a repository file through the API.

Two kinds of call have no permission of their own in this list:

- **Notes and events over REST.** `issue view` reads comments, edit records and state events, `issue
  label-events` reads label events, and `issue comment` posts a note. The one note permission listed
  is the GraphQL one. We assume the `Work Item` permissions cover these calls.
- **Milestones.** `milestone list` (run by `tracker-sync.sh`) and `issue create --milestone` (full
  auto's fix-forward issue under a milestone scope) read `projects/:id/milestones`. This list names
  no permission for that read, so whether such a token may make it is not known.

**(b) Project kickoff adds:**

| Permission | What uses it |
|---|---|
| Project: Create (User) | `repo create` |
| Project: Read (User) | `repo list` |
| Namespace: Read (User) | `repo create` with a group in the name |

A token limited to named projects cannot name one that does not exist yet, so kickoff with a
fine-grained token needs one that covers the whole group or namespace (not verified), or an ordinary
`glab` sign-in.

**Testing these tables** takes two runs of the live suite (`dev/live/gitlab-read.sh`, described under
"The GitLab mapping" in [forge.md](forge.md#the-gitlab-mapping)), each with
`TBF_LIVE_GITLAB_VERB_TOKEN` holding the token under test: one holding (a), with
`TBF_LIVE_GITLAB_MERGE=1`, and one holding (a) and (b), with `TBF_LIVE_GITLAB_CREATE=1`. A pass
would still leave some rows untested: the suite creates its project under a bare name, so it reads no
namespace; it makes no milestone call; a Free instance has no merged results commit to read; a job
trace is read only for a failed job; and `repo protection` runs only when the default branch has a
rule of its own name.

## Known limits

- **A sync merge request of an integration branch must not be squashed.** A project that merges by
  fast-forward merges it without squashing: a squash loses the shared history, and the final merge
  request then shows conflicts already settled. With squashing set to "Require", change the setting
  before merging it. See [workflow.md](workflow.md#integration-branches).
- **The CI watch waits about a minute for a first pipeline.** It reads again 6 times, 10 seconds
  apart, before it says there are no checks (`no checks reported on the '<branch>' branch`). A project
  with no CI therefore waits that long on every merge request. A pipeline that takes longer to appear
  is still reported as no checks. How long GitLab takes has not been measured, so the length is a
  choice.
- **The CI watch can give up on a push that does not show.** Just after a push GitLab can still show
  the old head, so a watch that is given the pushed commit (`--commit`, as the implementer's is)
  waits for it to show: up to 30 more reads, 2 seconds apart. When it still does not show, the watch
  fails with `head-not-shown`. That says nothing about CI: watch again, or look at the merge request.
