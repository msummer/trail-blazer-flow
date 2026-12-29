# ADR 0003: Forge layer and GitLab support

- **Status:** Accepted, 2026-12-20; amended 2026-12-23 (#694, decisions 2 and 6; #695, decisions 1
  and 2), 2026-12-24 (#720, decisions 3, 4 and 7), 2026-12-25 (#721, decision 7; #722, decisions
  4 and 7; #723, decisions 4 and 7; #733, decisions 4 and 7), 2026-12-26 (#723, decisions 4 and
  7; #724, decisions 4 and 7; #735, decisions 4 and 7; #725, decisions 4 and 7) and 2026-12-29
  (#750, decisions 4 and 7). Choices marked *pending probe* are settled by a live probe on a GitLab
  project and recorded by amending this ADR.
- **Verified against:** `main` at `b3a9599` (v3.8.1); `gh` call sites counted call by call and
  checked by a second pass; GitLab's public documentation (docs.gitlab.com, fetched 2026-12-20,
  which describes GitLab 19.x); `glab` 1.140.0 as installed.
- **Tracking issue:** #684. Implementation issues are filed once this ADR is accepted.

## Context

The harness runs on GitHub only. A consumer whose code lives on GitLab, including a self-managed
instance, cannot use it. This ADR decides how the harness gains a second code host without
putting the GitHub path at risk.

"Provider" already means the agent runtime in this repo (`check-harness.sh --provider
claude|codex`, ADR 0002). The code host is called the **forge** here, and that word is free: no
file in the repo uses it for anything else.

### Coupling at `b3a9599`

GitHub is reached only through the `gh` command. There is no direct REST call, no GraphQL, and no
token variable. The coupling is wide and has no seam:

| Where | What |
|---|---|
| `bin/` | 75 executable `gh` call sites in 11 of the 18 scripts: 57 read, 18 write. `cleanup-after-merge.sh` 21, `tracker-sync.sh` 13, `find-planning-work.sh` 8, `find-implementation-work.sh` 8, `check-harness.sh` 6, `harness-status.sh` 5, `merge-floor.sh` 5, `codex-scheduled-run.sh` 4, `setup-labels.sh` 3, `check-decision-record.sh` 1, `harness-stop.sh` 1. No script sources a shared library. |
| `skills/`, `agents/` | 62 binding instructions that tell the agent to run `gh`. |
| `templates/repo-settings.json` | 18 `Bash(gh ...)` allow entries and the `Bash(gh pr merge:*)` deny. `templates/codex.rules` mirrors both. |
| `hooks/agent-boundary.sh` | Blocks the literal commands `git` and `gh` for the implementer and verifier. |
| `bin/check-harness.sh` | Decides whether merge autonomy is on by finding the literal `Bash(gh pr merge` in the settings. |
| `dev/` suites | A generated fake `gh` on PATH. The stubs reject unknown `--json` fields and, in places, check argument positions and argument counts. |
| `dev/selfcheck.sh` | Assertions 1.9, 4.20, 4.48, 4.54, 5.11 and 5.12 match `gh` text in scripts and skills. 4.54 matches one line byte for byte. |

GitHub semantics that callers depend on beyond the command itself:

- Search syntax (`is:open is:issue label:X -label:Y`, `closed:>=DATE`) to find work.
- `authorAssociation` (`OWNER`, `MEMBER`, `COLLABORATOR`) as the trust gate for marker comments.
- The issue events feed, for who added or removed `plan-approved` and when.
- Comment ids parsed out of `#issuecomment-<id>` urls, and the issue number parsed from the last
  line `gh issue create` prints.
- `gh pr checks` exit code 1 together with a stderr stem, read as "no checks"
  (`bin/merge-floor.sh`), and gh's bucket vocabulary (`pass`, `fail`, `pending`, `skipping`,
  `cancel`).
- `statusCheckRollup`, `mergeStateStatus`, `stateReason`, `latestReviews`, `is_bot`.
- `Closes #N` in the pull request body, squash merge with `--match-head-commit`, and
  `gh pr update-branch` (merge update; the skills forbid a rebase).
- `gh issue edit --add-blocked-by` for issue dependencies.
- One number space for issues and pull requests, and `#N` for both.
- `.github` as a hard-coded governance path.

### What GitLab offers on the free tier

Checked against GitLab's documentation on 2026-12-20. Tier means self-managed Free unless noted.

| Need | GitLab | Tier | Difference that matters |
|---|---|---|---|
| Command line | `glab`, which takes the host from `GITLAB_HOST` or the git remote; `glab api` for REST | Free | JSON flag differs by command (`-O json` on `issue list`, `-F json` on `mr` commands). `glab api` switches to POST when fields are given. Supports GitLab 16.0 and later. |
| Find issues with and without labels | Issues API, `labels` and `not[labels]` | Free | State is `opened`. Lists are paged. |
| Label history | Resource label events per issue; resource state events for close and reopen | Free | Two endpoints in place of one feed. |
| Author trust | Project members API (`members/all/:user_id`), access levels 30 Developer, 40 Maintainer, 50 Owner | Free | No field on the comment. One lookup per author, by numeric user id. |
| Closing keywords | Same keywords in the merge request description, on merge to the default branch | Free | A project setting can turn this off. No documented equivalent of `stateReason`. |
| Squash merge at a pinned commit | Merge API with `squash=true` and `sha` | Free | `glab mr merge` schedules an auto-merge by default while a pipeline runs. A project setting can override squash. |
| Update a branch | Rebase API on the merge request | Free | Asynchronous, and it rewrites the branch. No documented call that merges the target into the source. |
| CI state and failed logs | Head pipeline of the merge request, its jobs, each job's trace | Free | Three calls. "No pipeline" is its own state. |
| Merge state | `detailed_merge_status` | Free | Different vocabulary (`ci_still_running`, `need_rebase`, `conflict`, `draft_status`, and more). |
| Branch protection | Protected branches API; "Pipelines must succeed" project setting | Free | Push rules, approval rules, Code Owners and per-user permissions are Premium. |
| Issue dependencies | Issue links API | Blocking links are Premium; `relates_to` is Free | The harness cannot rely on blocking links. |
| Milestones | Milestones API | Free | Addressed by global id, not the number in the page. |
| Numbering | `iid` per project; issues `#N`, merge requests `!N` | Free | Separate sequences. |
| Marker comments | Notes API | Free | The docs neither say HTML comments are stripped nor promise they are kept. |
| Tokens | Personal and project access tokens, scope `api` | Free on self-managed | Longest life 365 days. |

## Decision

### 1. One script owns every code-host call

A new script, `bin/forge.sh`, is the only place in the harness that runs `gh` or `glab`. Every
other script, every skill and every agent instruction goes through it. Each backend lives in one
file that only `forge.sh` runs (`bin/forge-github.sh`, later `bin/forge-gitlab.sh`).

A gate assertion fails when `gh` or `glab` appears at command position anywhere else in `bin/`,
`skills/` or `agents/`. CLAUDE.md's default is no new assertion; this one is justified because the
layer only holds while nothing bypasses it, and no existing check can see a bypass.

### 2. The backend is chosen from the repo, and an unknown host fails closed

`forge.sh` decides the backend in this order:

1. `HARNESS_FORGE` in the environment (`github` or `gitlab`), for tests and probes.
2. A `## Forge` section in the consumer's `CLAUDE.md` with `host: github` or `host: gitlab`. A
   self-managed instance whose host name says nothing needs this.
3. The host of the `origin` remote: `github.com` means GitHub, `gitlab.com` means GitLab.

Anything else stops with a message that names the three ways to set it. The doctor reports the
chosen backend.

### 3. Verbs name what the harness does

The 137 call sites fold into the verbs below. A pull or merge request is a **change**.

| Group | Verbs |
|---|---|
| Repo and auth | `auth check`, `repo info`, `repo protection`, `repo create`, `repo list` |
| Labels and milestones | `label list`, `label ensure`, `milestone list` |
| Issues | `issue list`, `issue view`, `issue label-events`, `issue create`, `issue comment`, `issue label-add`, `issue label-remove`, `issue close`, `issue block` |
| Changes | `change list`, `change view`, `change checks`, `change create`, `change edit`, `change update-branch`, `change merge` |
| CI and content | `ci runs`, `ci run-log`, `snapshot` (branch head, commit checks, tree, blob, for the tracker) |

Two reads that are separate calls today fold into existing verbs: the author association of open
issues becomes a field of `issue list`, and a comment's `updatedAt` becomes a field of
`issue view`.

### 4. The contract is today's output, written down

Each read verb prints JSON with the field names and value vocabularies the callers read today.
That is GitHub's shape: camel-case names, `OPEN`/`CLOSED`/`MERGED`, `OWNER`/`MEMBER`/
`COLLABORATOR`, the check buckets. The contract is recorded per verb in
`docs/reference/forge.md`, and from then on it belongs to the harness, not to `gh`.

Three places where callers read `gh`'s incidental behavior become explicit in the contract:

- `change checks` prints `none` when there are no checks. No caller reads an exit code together
  with stderr text.
- `issue create` returns the number as a field. No caller parses a printed url.
- A comment is named by an opaque reference that `forge.sh` hands out and takes back. No caller
  parses `#issuecomment-<id>`.

### 5. Stage 1 changes no behavior

Stage 1 introduces the layer with GitHub as its only backend. The GitHub backend issues the same
`gh` command lines as today, argument for argument, so the existing fake `gh` keeps testing it.

Acceptance for every stage 1 pull request: the existing suites pass with their expectations
unchanged. Two kinds of test edit are expected and allowed:

- A mutant record whose text quotes a source line moves with that line.
- A gate assertion that matches literal `gh` text in a skill or script is updated, in the same
  pull request, to match the `forge.sh` text that replaces it.

Any other edit to an expectation is a sign that behavior changed, and the pull request says why.

### 6. The permission model carries over verb by verb

- The settings template lists one allow entry per verb the skills use today
  (`Bash(forge.sh issue view:*)` and so on). There is no blanket `Bash(forge.sh:*)` entry, so
  `forge.sh` is a stated exception to assertion 2.4's one-entry-per-script rule.
- `Bash(forge.sh change merge:*)` is denied by default, and `templates/codex.rules` forbids the
  same prefix. Merge autonomy is granted by lifting that deny, as it is today for `gh pr merge`.
  The doctor looks for the new literal.
- `Bash(gh ...)` entries leave the template. A consumer's own settings may keep them.
- `hooks/agent-boundary.sh` blocks `forge.sh` and `glab` for the implementer and verifier, next to
  `git` and `gh`.
- `bin/forge.sh` and the backend files join "Governance paths". They decide what a merge call
  does.

A script's own calls to `forge.sh` run under that script's allow entry, as its `gh` calls do
today.

### 7. The GitLab backend uses free-tier features only

It reaches GitLab through `glab` and `glab api`, and it must work on a self-managed instance on
the Free tier, GitLab 16.0 or later. It maps to the contract as follows.

| Contract | GitLab backend | State |
|---|---|---|
| Find work by label | Issues API with `labels` and `not[labels]`, paged to the end | Decided |
| `authorAssociation` | Access level from `members/all`: Owner is `OWNER`, Maintainer is `MEMBER`, Developer is `COLLABORATOR`, anything lower is `NONE`. Cached per run. | Proposed; the threshold is the maintainer's call (see the 2026-12-24 amendment) |
| Label and close events | Resource label events and resource state events, merged by time | Decided |
| Numbers | `number` is the `iid`. Issues and changes are separate sequences, and `forge.sh` renders a reference (`#N` or `!N`). Branch names (`claude/<issue>-<slug>`) and the `(#<issue>)` title suffix stay. | Decided |
| Closing an issue from a change | The same keyword in the description. The doctor checks that the project has not turned auto-close off. | Decided |
| `stateReason` | Derived from the issue's last `closed` state event: one that names a merge request or a commit means `COMPLETED`, otherwise `NOT_PLANNED` | Decided (probe P3) |
| `change merge` | The merge API with `squash=true` and `sha`. Never `glab mr merge` defaults. A refusal is explained from `detailed_merge_status`, because the API answers 405 for every reason except a moved head (409). The doctor requires the fast-forward merge method and a squash setting other than "do not allow", so a merge lands as one commit. | Decided (probe P2) |
| `change update-branch` | The orchestrator merges the default branch into the change's branch with git and pushes. The rule against rebasing stays. After the push the merge status reads `unchecked` for a while, so the caller polls. | Decided (probe P4) |
| `change checks`, `ci runs`, `ci run-log` | Head pipeline, its jobs, failed jobs' traces. Job states map to the bucket vocabulary. No pipeline is `none`. With "Pipelines must succeed" on, GitLab refuses to merge a change that has no pipeline, so the doctor checks that the project has a CI file. | Decided; mapping table in the reference |
| `repo protection` | Protected branches (push and merge levels, force push) and "Pipelines must succeed". Paid rules are never required. | Decided |
| `issue block` | Not blocking links. A line in the issue body that `forge.sh` writes and reads. | Decided 2026-12-26: a visible line. Probed since: see the last amendment of 2026-12-26 |
| Marker comments | Notes, with the HTML comment markers unchanged | Decided (probe P1) |
| Governance paths | `.gitlab-ci.yml` and `.gitlab/` are added to the classifier, on every host | Decided |
| Sign-in | `glab auth` or `GITLAB_TOKEN`. A token never enters the repo, a log or an issue. | Decided |

### 8. Order of work

Both stages go to `main` in small pull requests. There is no long-lived feature branch. Fixes and
unrelated features keep going to `main` throughout, and a patch release can be cut between any two
pull requests of this work, because each leaves `main` working. A release is the only point at
which a consumer sees any of it.

- **Stage 1, the layer.** Read verbs first, then writes, then the skills and the permission
  files, then the bypass assertion. Released as a minor version.
- **Stage 2, GitLab.** The probes, then the read and plan path, then build and merge, then setup
  and docs. GitLab support is marked experimental until one issue has gone from open to merged on
  a GitLab project with no manual step outside the normal approvals. The first run on a
  self-managed instance is the release gate.

### 9. Out of scope

- The tracker on GitLab. `tracker-sync.sh` moves onto the layer in stage 1; its GitLab backend is
  a later slice.
- Codex together with GitLab. Each is supported on its own first.
- Other hosts. The layer does not rule them out, and nothing is planned.

## Probes

Each runs on a throwaway GitLab project before the code that depends on it is written. The
results below are from 2026-12-20, on a local self-managed GitLab Community Edition 19.7.0 (Free
tier) with one shell runner, and `glab` 1.140.0. The first run on an older instance repeats them.

| # | Question | Result |
|---|---|---|
| P1 | Does a note keep `<!-- ... -->` markers byte for byte through the API, including after an edit? | Yes. A note with single-line, inline and multi-line markers came back identical after create and after edit, and so did a marker in an issue description. A note has `created_at` and `updated_at`. |
| P2 | What does the merge API return for a moved head, a failed pipeline, a draft, and a project that requires or forbids squash? | A moved head is 409 with a message that names the real head. A failed pipeline, a running pipeline, no pipeline, a draft, a branch that needs a rebase and an already merged change are all 405 with no reason; the reason is in `detailed_merge_status` (`ci_must_pass`, `ci_still_running`, `draft_status`, `need_rebase`, `not_open`). The project's squash setting wins without an error: with squash forbidden, `squash=true` merges unsquashed, and with squash required, `squash=false` squashes. With the merge-commit method a squash merge adds two commits, the squash commit and a merge commit; with fast-forward it adds one. |
| P3 | Can closed-by-a-merged-change be told from closed-by-hand reliably, for `stateReason`? | Yes. The `closed` state event carries `source_merge_request_id` when a merge closed the issue and nothing when a person did. `issues/:iid/closed_by` lists the merge request as well. |
| P4 | Does a local merge of the default branch plus a push leave the merge request mergeable, with a fresh pipeline? | Yes, under both the merge-commit and the fast-forward method. A new pipeline ran on the pushed head, and the status went from `unchecked` to `mergeable` within seconds of the pipeline finishing. Under fast-forward, a change that was behind read `need_rebase` before the push and merged as one squashed commit after it. |
| P5 | Does `members/all` show a member who has access only through a parent group or an invited group? | Yes to both. A member of the parent group and a member of an invited group each appear with their effective level (the invited group's level caps it). A user with no access is a 404. The plain `members` endpoint lists direct members only. A note's author object carries no role. |
| P6 | Which `glab` commands print stable JSON, and where is `glab api` the safer call? | `glab api` returns the REST body unchanged, exits 1 on an HTTP error and pages with `--paginate`; the backend uses it for every read and for the merge. The wrapped commands print JSON under different flags (`-O json` on `issue list`, `-F json` on the rest), `glab ci status` has no JSON output and exits 1 for a failed pipeline, and `glab issue view --comments` adds a `Notes` key in a different case. `glab` assumes HTTPS unless `GLAB_API_PROTOCOL` or the host's `api_protocol` says otherwise. |

Not probed on 2026-12-20: the format of the blocked-by line, an instance older than 19.x, and merge
request pipelines (the probe project ran branch pipelines only). The amendment of 2026-12-26 records
what has been probed since.

## Spike

A draft pull request (#686, not for merge) put the layer under `bin/find-planning-work.sh` alone,
to test decision 5 before any of it is built. What it showed amends the decisions above.

- **Decision 5 holds for the commands.** All eight call sites issue the same `gh` argument lists
  as before, retries included, and no fake `gh` changed. Every suite passed except one planning
  case.
- **Decision 5 needs a third allowed edit: fixture setup.** A test that copies one script into a
  fixture directory has to copy the forge files with it. `find-implementation-work.sh` has a case
  of the same kind.
- **Suites that run outside a git checkout must set `HARNESS_FORGE`.** The mutant driver copies
  the tree without `.git`, so the backend lookup fails closed there and every mutant survives.
- **Decision 6 needs a change to assertion 2.4.** The assertion pairs each script with one allow
  entry and cannot see verb-level entries. The spike used a blanket allow entry plus deny
  entries, as `codex-scheduled-run.sh` does. The assertion changes before the write verbs move.
- **Decision 3 gains a verb.** The author association cannot fold into `issue list` while the
  commands stay identical, so it is `issue authors`. `issue label-events` has two output shapes.
- **Decision 2: an unknown host must not look like an outage.** Callers discard stderr and retry,
  so the layer checks the backend once, up front, with its own message. A GitHub Enterprise host
  is unknown under the current rule; `HARNESS_FORGE=github` or the `## Forge` section covers it.
- **The layer finds its backend in its own directory**, not on `PATH`, so an installed copy of
  the plugin cannot shadow the checkout under test.

A second draft (#687, not for merge) added a GitLab backend for the same read verbs and ran the
planning script against a local GitLab. Twelve constructed cases gave the expected result and
neither the verbs nor their arguments changed. It added three points.

- **Who may add a label differs.** A Reporter can label an issue on GitLab and maps to `NONE`
  here. The planning script reads label presence only, so stage 2 checks every place that treats
  `plan-approved` as an approval against the label event's author, before the build path moves.
- **A cycle makes more requests on GitLab.** The same planning pass took 11 `gh` commands and 29
  `glab api` calls, 23 with a per-run cache of member roles. The cache needs a directory the
  caller owns.
- **Timestamps are normalized** to UTC whole seconds, and a comment's URL is built from the issue
  URL, because a note carries none.

## Consequences

- Every skill changes its commands. A consumer who copied `templates/repo-settings.json` has to
  take the new allow entries when upgrading to the stage 1 release. The doctor names the missing
  entries.
- The layer adds one process per call. Calls that bundle several reads on GitHub become several
  requests on GitLab, so a cycle on GitLab makes more API calls.
- The contract freezes GitHub's field names as the harness's own. A later rename is a separate
  decision.
- The test suites keep their fake `gh` for the GitHub backend and gain a fake `glab` for the
  GitLab backend. Contract tests run each verb against both and compare shapes.
- Two governance files change during stage 1 (`bin/merge-floor.sh`, `bin/harness-stop.sh`) and the
  hooks change once, so those pull requests wait for the maintainer.

## Alternatives

- **A long-lived feature branch.** Stage 1 touches the same lines a fix would touch, so every fix
  on `main` would conflict with the branch, and a cycle branches from and merges to `main`. The
  one large merge at the end would be the riskiest moment for the GitHub path.
- **A fake `gh` that translates to GitLab.** No script changes, but the harness would stay tied to
  `gh`'s command line, and the real differences (two number spaces, access levels, pipelines)
  would be hidden where the callers cannot handle them.
- **A sourced shell library.** No script sources another today, and the skills cannot source a
  library. One script serves scripts and skills alike.
- **Calling GitLab's REST API with curl.** `glab` already handles hosts, sign-in and paging, and
  it keeps the token out of command lines.

## Implementation

Stage 1, the layer, tracked in #684:

| Part | Issue | Pull requests | What it did |
|---|---|---|---|
| 1 | #689 | #696 | Planning discovery moved onto the layer |
| 2 | #690 | #697 | Implementation discovery, `harness-status.sh` and the doctor |
| 3 | #691 | #699 | `merge-floor.sh` and `check-decision-record.sh` |
| 4 | #692 | #700 | `cleanup-after-merge.sh` |
| 5 | #693 | #703 | `tracker-sync.sh`, the Codex wrapper, label setup and the stop switch |
| 6 | #694 | #714, #715, #716 | The skills, agents, templates and permissions |
| 7 | #695 | the pull request that fills in this section | The bypass assertion, the doctor report and the docs |

Related: #698 (#713), which refuses `#`, `%` and `{` in a branch name that goes into an API path,
and #705 (#710), which added the layer's consumer steps to the v3.9.0 migration note.

Parts 1 to 5 shipped in v3.9.0, and parts 6 and 7 in v3.10.0.

Stage 2, GitLab, also tracked in #684:

| Part | Issue | Pull requests | Release | What it did |
|---|---|---|---|---|
| 1 | #720 | #727, #729 | v3.11.0 | The read and plan path: the GitLab read verbs |
| 2 | #721 | #730, #731 | v3.11.0 | Changes, CI, labels, protection and the doctor's checks |
| 3 | #722 | #732 | v3.11.0 | Who added an approval label |
| 4 | #723 | #736, #743 | v3.11.0 | The issue and label write verbs, and the blocked-by line |
| | #733 | #738, #739 | v3.11.0 | Related: a comment approves a plan |
| | #735 | #749 | not yet released | Related: an edit of an issue's title or description by someone below Developer voids an older plan |
| 5 | #724 | #745, #751, #754 | not yet released | The merge request verbs, the merge and the build path |
| 6 | #725 | #758, #759, #764 | not yet released | A new project on GitLab, host-neutral wording, consumer instructions and token permissions |
| 7 | #726 | the pull request that fills in this section | not yet released | The setup guide, the run sheet and the release notes |

The self-managed end-to-end run of decision 8 passed on 2026-12-28 (see the amendment of that date).
The GitLab.com run has not passed yet, so GitLab support stays marked experimental.
The run sheet is `dev/live/gitlab-end-to-end.md`.

## Amendment 2026-12-23: the skills' move onto the layer (#694)

**Decision 6, the merge denies.** The settings template keeps **both** merge denies,
`Bash(gh pr merge:*)` and `Bash(forge.sh change merge:*)`, and either one means no merging. Merge
autonomy takes lifting both and allowing `Bash(forge.sh change merge:*)`. `forge.sh change merge`
itself refuses, with exit 5, while a settings file it reads denies either spelling or it cannot
tell, and the doctor reads both denies. The other `Bash(gh ...)` entries, all of them allows, leave
the template as decided. The reason: the plugin updates on its own, so a consumer whose only merge
deny is the `gh` one would otherwise have stopped being blocked with no change to their settings.
The limit: only those two literal prefixes are recognised, so a broader deny such as
`Bash(gh pr:*)` no longer blocks a merge by itself.

**Decision 2, `--host`.** `auth check`, `repo create` and `repo list` also take
`--host github|gitlab`, which names the backend over every rung above: project kickoff runs them
before any `origin` remote exists.

## Amendment 2026-12-23: the bypass assertion and the doctor report (#695)

**Decision 1, the assertion.** It is `dev/selfcheck.sh` assertion 1.11, and it covers `hooks/` as
well as `bin/`, `skills/` and `agents/`. It also flags some calls handed to a wrapper, not only ones
at command position, and in Markdown it reads fenced blocks and inline code spans only. Five inline
spans are exempt, each in one named file and at most once: the `gh --version` hook canary in the
three agent files, and two commands printed for a human to run. It is a lint, not a proof;
`docs/reference/forge.md` lists what it does not catch.

**Decision 2, the doctor's report.** The doctor asks `forge.sh backend --how`, which prints the
backend's name and `env`, `section` or `origin`. Plain `forge.sh backend` prints the name alone, as
before.

## Amendment 2026-12-24: the GitLab backend's read verbs (#720)

The first part of stage 2 adds `bin/forge-gitlab.sh` with `auth check`, `repo info`, `issue list`,
`issue view`, `issue authors` and `issue label-events`. "The GitLab mapping" in
`docs/reference/forge.md` records the mapping; this amendment records where it settles or departs
from the decisions above.

**Decision 7, access levels.** The maintainer's call: a level is matched **exactly**. 50 is `OWNER`,
40 is `MEMBER`, 30 is `COLLABORATOR`, and every other value, a higher or in-between one included, is
`NONE`. So is a member who is not active. The levels are read with one `members/all` list call for
several user ids (`user_ids[]`, at most 50 a call), not one call per user, so a user with no access
is simply absent from the answer and no 404 body has to be interpreted.

**Decision 7, the per-run cache.** The roles are cached in a directory the caller owns, named by
`HARNESS_FORGE_CACHE_DIR`. The owner is `harness-status.sh`, which makes the directory for one run
and removes it; `find-planning-work.sh` is unchanged, so a planning run started directly, the one
auto-approval relies on, reads fresh roles unless its caller exports a directory. A cached role
counts for at most 900 seconds. Only a successful, validated answer is stored, and a directory or
entry that fails any check, or a failed write, means a fresh read, never a failed verb.
"The GitLab mapping" lists the checks.

**Decision 4, comments.** A comment's `url` is the issue's `web_url` plus `#note_<id>`, and a GitLab
comment carries no `includesCreatedEdit`. `find-implementation-work.sh` therefore cannot conclude
that an approval covers a plan: the build path stays closed on GitLab until who may approve is
settled (#722). That matters because a Reporter, whose role maps to `NONE`, can add labels on
GitLab, `plan-approved` among them.

**Label events.** An event whose label is `null` (a deleted label) fails the plain form of
`issue label-events`, which exists to withhold an approval, and is skipped by
`--added-and-closed`, which only grants one.

**The host.** `glab` uses `gitlab.com` when it has no signed-in host for the directory. Every
`web_url` in an answer must therefore be on the expected host (`GITLAB_HOST`, `GITLAB_URI` or
`GITLAB_URL`, else the `origin` remote's), or the verb fails.

**`auth check`** reads `user` through the API and prints one fixed line, `gitlab: signed in`,
instead of a CLI status report.

**Decision 3, verbs not yet implemented.** Every other verb exits 2 on this backend, the status the
contract already gives a backend that refuses a verb, and makes no call. A failed call exits 1.

**Other differences for a caller.** `issue list` and `issue view` accept nine fields only; a label or
milestone spelled `none` or `any` is refused, because GitLab gives those words a meaning; and an
answer is built from several calls, so the backend's process is not the host command's own.

**Probes.** Not confirmed against a live GitLab: the `user_ids[]` spelling, how a deleted label
appears in the events, `source_commit` on a close by commit, and GitLab 16.0. `dev/live/gitlab-read.sh`
checks the first. If one of the others is wrong, an older instance's answer fails the verb, a close by
commit reads `NOT_PLANNED`, or (a deleted label that keeps its name) nothing changes.

## Amendment 2026-12-25: the GitLab backend reads changes and CI (#721)

This part adds `change list`, `change view`, `change checks`, `ci runs` and `ci run-log` to
`bin/forge-gitlab.sh`. "The GitLab mapping" in `docs/reference/forge.md` holds the fields and the
status tables; this amendment records where they settle or depart from the decisions above.

**Decision 7, changes.** A change is a merge request and its number is the `iid`. Fifteen fields are
accepted and no other. `author` has no `is_bot`, `statusCheckRollup` is the head pipeline alone, and
`files` can be shorter than `changedFiles` under GitLab's diff limits, which a caller detects by
comparing the two. `change view --branch` counts only a merge request whose source project is the
target project, because the cleanup deletes a local branch on `MERGED`.

**Decision 7, checks.** The first check row is the pipeline itself, so the verdict does not depend on
whether the jobs list includes trigger jobs. A status that is not known reads `pending`, and a
merge status that is not known reads `BLOCKED`. A change has no checks only when `head_pipeline` is
`null` and the merge request's pipeline list has none for the head commit; a missing `head_pipeline`
key, which means the user may not view the pipelines, fails the verb.

**CI runs.** `ci runs` accepts `--workflow` and does not filter on it, because GitLab has no named
workflows.

**The host, empty lists.** An empty list carries no `web_url`, so for it the backend reads
`projects/:id` once and checks that project's host. This adds one read to an empty answer, the stop
switch's usual one.

**Probes.** Merge request pipelines: **not run**; `dev/live/gitlab-read.sh` has the probe. Merged
results pipelines are a Premium feature, so a Free instance cannot show that kind. Also not confirmed
against a live GitLab, each with what follows if the assumption is wrong:

| Assumption | If wrong |
|---|---|
| `glab api` prints a job trace (plain text) unchanged | `ci run-log` fails, or its text is altered; no script decides on it |
| a merged results commit has the head commit as a parent | the change reads `pending` for good |
| `head_pipeline.sha` is the head commit for a merge request pipeline | it reads `pending` |
| `merge_commit_sha` or `squash_commit_sha` is set under fast-forward with squash | `mergeCommit` names the source head, which is not on the default branch |
| `…/diffs` exists in GitLab 16.0 | any call asking for `files` fails |
| before GitLab 18.4 an excluded diff is an empty `diff` | counts could be too low, so a file could look add-only; the merge floor's own diff check of the lessons file still applies |
| a merge request carries numeric `source_project_id` and `target_project_id` | no branch matches, so the local branch is kept |


## Amendment 2026-12-25: labels, milestones, protection, references and the doctor (#721)

The second half of #721 adds `label list`, `milestone list` and `repo protection` to
`bin/forge-gitlab.sh`, the `issue ref` and `change ref` verbs, and the doctor's GitLab checks. "The
GitLab mapping" in `docs/reference/forge.md` holds the fields and tables; this amendment records
where they settle or depart from the decisions above.

**Decision 3, references.** `issue ref <n>` and `change ref <n>` are answered by `forge.sh` itself
after the backend choice: `#<n>`, and `!<n>` for a change on GitLab. The callers that write `PR #<n>`
by hand are not changed here.

**Decision 3, not supported.** What GitLab will not be given at all has its own exit code, 6: every
`snapshot` verb (the tracker on GitLab is out of scope, decision 9) and `repo protection --rules`. A
verb left for a later part still exits 2.

**Nested groups.** `repo protection`, `milestone list` and the `snapshot` verbs that take a project
accept a path of three or more parts on GitLab. On GitHub such a path is still refused with exit 2,
now after the backend choice.

**Labels and milestones.** Labels of parent groups are listed, because they can be put on the
project's issues. A colour that is not six hex digits is `""`. A milestone's number is its `iid`,
`html_url` is `null` when GitLab sends no `web_url`, there are no issue counts, and group milestones
are not listed.

**Decision 7, protection.** The document holds what the free tier has: `strict` from the merge method
(`ff` or `rebase_merge`), a `Pipelines must succeed` context from that setting, the force-push flag
and the push and merge access levels. There is no `required_pull_request_reviews`, because approval
rules are paid. A branch that Maintainers may push to is reported as protected like any other, with
the levels in the document.

**The doctor.** It reports the backend with the same `PASS` line form as for GitHub. A merge method
other than fast-forward and squash set to "do not allow" are a `FAIL`, as is "Pipelines must succeed"
with no CI file. Auto-close turned off is a `WARN`, and so is every setting it cannot read.

**Probes.** None of this part was measured against a live GitLab. Merge request pipelines stay **not
run**. Not confirmed, each with what follows if the assumption is wrong:

| Assumption | If wrong |
|---|---|
| the harness's token may list protected branches | `repo protection` fails, and the doctor reports no protection detected or no admin scope |
| `squash_option` is one of `never`, `always`, `default_on`, `default_off` | the doctor prints a `WARN` |
| a role that reads the project is given `merge_method`, `only_allow_merge_if_pipeline_succeeds` and the other three settings | `repo protection` fails without the first two, and the doctor's checks `WARN` |
| a `null` `access_level` marks a user, group or deploy-key entry | only the reported level is less precise; no caller reads it |

`dev/live/gitlab-read.sh` now reads the labels, those settings and the protected branches with the
token.

## Amendment 2026-12-25: who added an approval label (#722)

A GitLab Reporter, whose role maps to `NONE`, can add and remove labels. This part applies the
comments' trust rule to the `plan-approved` label and records what that rule cannot settle. It
supersedes the statement in the #720 amendment that the build path stays closed until who may
approve is settled: the path stays closed after this part too.

**Decision 7, the line format.** The GitLab `label-events` lines gain the role of the event's user:
`<time> added|removed <actor> <association>` in the plain form and `labeled <time> <actor>
<association>` in the other. The association is `OWNER`, `MEMBER`, `COLLABORATOR`, `NONE` or
`MISSING` (no usable user id). It is the role held when the verb runs, as for comments, and it is
never taken from the role cache. The GitHub backend and its lines are unchanged.

**The rule.** It is written once, in `find-implementation-work.sh`. An addition counts when its
association is trusted. With no association on the line it counts only when the backend is `github`:
GitHub itself lets only triage and above label an issue, and its backend reports no role. The newest
addition decides, a tie fails closed, and an uncounted one reads `approval-label-untrusted`.

**Skipped events.** This supersedes the #720 amendment's reason for skipping a deleted label's event
in `--added-and-closed`, that the form only grants: an untrusted addition now blocks, so a skipped
event can also have been a blocking one. The skip stays, because a deleted label is on no issue, so
its event is not an addition of the label the issue carries now.

**The rename finding.** A trusted association is necessary and not sufficient. GitLab's source shows
that a label event stores a link to its label and no name, so an event shows the label's present
name, and its permissions documentation gives label editing to Planner and above (Reporter before
17.7). Renaming `plan-proposed`, which the planner's trusted account adds after each plan, to
`plan-approved` therefore yields what reads as a trusted approval. Both facts were read on
2026-12-25; the behaviour was **not measured live**, and nothing decided here depends on measuring
it.

**Why a pinned label id fails.** Rename the real `plan-approved` to `plan-proposed`, wait for the
planner to add "plan-proposed" by name to a new plan, then rename both back. The event has the right
name, the pinned id, a trusted user and a time after the plan.

**Decision 4, the consequences.** The build path stays closed: a GitLab comment still carries no
edit time, and adding one would open the path on the strength of a label. Every auto-approval is
refused on GitLab (`counts.labels_unproven`), because a veto or grant label can be renamed away or in
without a removal event.

**What could open the path.** A proof of approval that is not a label: an unedited comment from a
trusted author that names the plan comment, which needs the note's `updated_at` for the edit check
and a rule for withdrawal. A label's last-changed time, if GitLab exposes one, could be compared
first. Neither is decided here.

## Amendment 2026-12-25: the GitLab backend writes issues and labels (#723, #734)

This part adds `issue create`, `issue comment`, `issue label-add`, `issue label-remove`,
`issue close` and `label ensure` to `bin/forge-gitlab.sh`. `issue block` follows once the format of
its line has been probed. "The GitLab mapping" in `docs/reference/forge.md` holds the calls and
rules; this amendment records where they settle or depart from the decisions above.

**Decision 4, the number.** "`issue create` returns the number as a field" is settled so: on both
backends `issue create` prints one line, the new issue's URL, whose last path part is its number.
There is no separate field. GitHub's line is `gh`'s own; GitLab's is built from the project's URL as
`<project web_url>/-/issues/<iid>`, whatever form the answer's `web_url` has.

**Decision 4, comments.** The reference of a new comment is `<issue web_url>#note_<id>`, the `url`
that `issue view` gives it. There is no verb that edits a comment: nothing in the harness edits one.

**Decision 7, writes.** One JSON request on stdin through `glab api`, after a read that shows the
issue or project on the expected host. No write is retried. A label that does not exist stops
`issue label-add` and `issue create` before the write, because GitLab creates a label an add names.
The answer is checked, since a server can accept a request and leave out part of it. A failed POST of
a comment or an issue says the write may have been made. A label inherited from a parent group is
left unchanged by `label ensure`, with a note: a second project label of the same name would make
later additions ambiguous.

**Quick actions.** GitLab runs a line such as `/label ~plan-approved` in a description or a comment
with the writer's rights, and the harness quotes text that others wrote. Every description and
comment is sent with its carriage returns deleted and one space before each line that starts with
`/`. No list of commands is matched and no Markdown is parsed, so a line in a code block gains the
space too.

**Probes.** **Q1 to Q4 and B1 to B4 have NOT been run**: no GitLab project, host or token had been
cleared for use. `dev/live/gitlab-read.sh` has them, B2 and B3 only with
`TBF_LIVE_GITLAB_PAGE_EDIT=1`. Q1 to Q4 test the quick actions, the plan's markers, its label events
and the creation of an unknown label. B1 to B4 test the candidate blocked-by line, so decision 7's
`issue block` stays *pending probe*. What GitLab does here comes from a reading of its documentation
and source. Unmeasured, each with what follows if the assumption is wrong:

| Assumption | If wrong |
|---|---|
| these routes accept JSON bodies | the verbs fail and nothing is posted |
| one leading space stops a command | a quoted line runs, which is what Q2 is for |
| the issue POST answers with `iid` and `labels` | without an iid the verb exits 1 although the issue exists, saying it may have been created; without labels, a create that asked for a label exits 1 naming the created issue |
| `is_project_label` exists in GitLab 16.0 | an inherited label makes `label ensure` fail loudly |

## Amendment 2026-12-25: a GitLab comment's edit time, and approval text (#733)

The maintainer chose the proof of approval that the #722 amendment left open: a trusted person's own
unedited comment that names the plan comment, not the label's last-changed time. A label's time would
not say which plan was approved, and no label time can repair a withdrawal hidden by a rename. This
part adds the edit time that proof needs and nothing that accepts one: the build path stays closed, because
`find-implementation-work.sh` asks for a comment's edit time only for a url holding
`#issuecomment-`.

**What this supersedes.** The #722 amendment said the proof needs the note's `updated_at`, and that
a GitLab comment carries no edit time. REST's `updated_at` is not used: a reaction moves it, so a
stranger's reaction to an approved plan would make the harness drop the approval. The `comments`
field still carries no edit time; `issue comment-updated` now reads one.

**Decision 4, the read.** `Query.note(id: NoteID!)` through `glab api graphql`, a JSON body on stdin,
with `gid://gitlab/Note/<id>` as a variable, never spliced into the query. It asks for `id`, `url`,
`createdAt`, `updatedAt`, `lastEditedAt`, `lastEditedBy` and `author`. The author must be a user,
because a fine-grained token that may not read users gets `null` for it and for `lastEditedBy` with
no `errors` entry, which would hide an edit (read in the GitLab 19.7.0 source, not exercised). The
query is a `POST` that writes nothing. `Query.note` is marked experimental in the GitLab 16.0 source, and still in 19.7.0: an
instance that lacks it fails the read, so the approval stays uncounted.

**Decision 7, the edit time.** With `lastEditedBy` set the verb prints `lastEditedAt`. Without it,
it prints `createdAt`, unless `lastEditedAt` is set and differs from `updatedAt`. A reply in a thread
is a `DiscussionNote`, and its global id names that type, so the answer's `id` may be
`gid://gitlab/DiscussionNote/<id>`; either type counts for the number asked. The id's type, the
fallback of `lastEditedAt` to `updatedAt`, and a reaction keeping a stored edit time were read in the
GitLab 19.7.0 source, not exercised.

**Decision 7, no approval from the harness.** The harness's own account is normally trusted and it
quotes other people's text, so GitLab's `issue comment` refuses, with exit 2 and no call, a text
whose first word is `approve` or `approved` in any case. It cannot stop a session that calls `glab`
itself, or a GitLab Duo session posting under a person's name.

**Probes.** **A1 to A5 have NOT been run**: no token for a sandbox project had been given.
`dev/live/gitlab-read.sh` has them. Each assumption, with what follows if it is wrong:

| Probe | Assumption | Result | If wrong |
|---|---|---|---|
| A1 | a never-touched note has no `lastEditedBy`, also when it holds a link (the probe also logs whether REST `updated_at` equals `created_at`) | not run | the edit test must change before an approval is accepted |
| A2 | a reaction leaves `lastEditedBy` null | not run | a reaction voids an approval, which must then be documented |
| A3 | an edit through the API sets `lastEditedBy` and a later `lastEditedAt` | not run | no approval may be accepted: an edited one would count |
| A4 | `approve <plan comment url>` reads back byte for byte | not run | an exact match fails; the accepted form must be adapted |
| A5 | the same with a `/label` line below stores only the first line and adds the label | not run | approving and adding the label stay two separate steps |

## Amendment 2026-12-25: on GitLab a comment approves a plan (#733)

The second part of #733. Off GitHub the approval is now a comment, by the rule in
`docs/reference/forge.md`, "Approving a plan": a trusted user's unedited comment, later than the
plan, whose whole text is `approve <plan comment url>`, with `plan-approved` still the queue signal
and its newest addition still trusted, and `withdraw` taking it back. The rule lives in
`find-implementation-work.sh`; `merge-floor.sh` is unchanged and reads its verdict. GitHub's rule,
calls and output are unchanged.

**What this supersedes.** The amendments above that call the build path closed for want of a proof:
a proof now exists. The path stays shut behind an explicit gate instead, `BUILD_BACKENDS` in
`find-implementation-work.sh`, so a plan that passes every check reads `build-not-supported`: GitLab
has no change verbs yet, and building could only fail at `change create`. #724 removes the gate. The
edit-time part of this decision said that script asks for a comment's edit time only for an
`#issuecomment-` url; it now reads `#note_` urls too, off GitHub.

**The other option.** A label's last-changed time would not say which plan was approved, and no
label time can repair a withdrawal hidden by a rename.

**Probes.** **A1 to A5 have still NOT been run**, and neither have the two added here: no token for a
sandbox project had been given. **Until A3 has passed, the gate must not be removed**: if an edit
through the API left no editor, an edited approval would count.

| Probe | Assumption | Result | If wrong |
|---|---|---|---|
| A6 (scripted) | an approval gives `build-not-supported`, and deleting it `approval-comment-missing` | not run | the rule does not work on a real GitLab; the gate stays |
| A7 (a person, in the page) | "Copy link" plus typing, in both editors, stores the plain line | not run | the approval is reported as `not-exact`; the stored form is added to the accepted lines |

A5 being unknown, the planner's footer keeps the comment and the label as two separate steps and
says nothing about a `/label` line in the same comment.

## Amendment 2026-12-26: the blocked-by line on GitLab, and the write probes (#723)

This part adds `issue block`, and the `blockedBy` field of `issue list` and `issue view`, to the
GitLab backend.

**The probes of 2026-12-25.** The results below come from two runs of `dev/live/gitlab-read.sh`
against a throwaway project on a local GitLab 19.7.0 (Free): at `42ca009` by the maintainer's
assistant, at the maintainer's request, and at `0c04217` by the maintainer, who also made the page
edits. These results supersede the statements in the amendments above that Q1 to Q4 and B1 to B4
have not been run.

| Probe | Result | At |
|---|---|---|
| Q1 | pass: a raw note with a quick action at column 0 does change the label, so the protection is needed | `42ca009` (PR #736) |
| Q2 | pass: the same line through `issue comment` and `issue create` changes no label | `42ca009` |
| Q3 | pass: the plan's markers survive a raw edit, and both label events are listed | `42ca009` |
| Q4 | pass: a raw add of an unknown label creates it, so the check before the write stays | `42ca009` |
| B1 | pass: the body line written by API reads back identical | `42ca009` and `0c04217` |
| B2 | pass: after an edit of another word in the plain text editor, the line is unchanged | `0c04217` |
| B3 | **fail**: after an edit of another word in the rich text editor, the line is no longer there unchanged | `0c04217` |
| B4 | pass: no "mentioned in" note on the blocking issue | `42ca009` and `0c04217` |

B1 to B4 tried the candidate line `<!-- harness-blocked-by: 12,34 -->`. It is not known how the rich
text editor changed it, removed or rewritten: the suite deleted the issue before anyone read the
stored description. An earlier run the same evening failed B2 as well; that one is void, because the
edit in the page may have touched the line itself. The merge request pipeline probe, run at
`42ca009`, reported the head pipeline's kind as `merge-request`; merged results stay unmeasured on a
Free instance. No result of A1 to A7 is recorded here. GitLab 16.0 was not tried.

**Decision 7, the line.** B3 failed, so the fallback the plan named is used: a visible line,
`Harness-blocked-by: 12,34`, a whole line of its own. The HTML comment form is neither written nor
read. The rules of reading and writing are in `docs/reference/forge.md`, under "The GitLab mapping".
**The visible line has NOT been probed**: B1 to B4 are still to be run on it, B2 and B3 by a person,
and `issue block` itself has not been run against a live GitLab.

**Decision 4, the contract.** `blockedBy` is `{nodes: [{number}], totalCount}`, as callers already
read it on GitHub. GitLab's `issue block` also refuses, with exit 2 and no call, a number that is 0
or over 10 digits, or the issue itself among its blockers. No verb removes a blocker. GitLab does not
know the line as a link: it shows no relation and holds nothing because of it. Anyone who can write
the body can write the line, so nothing may be approved, skipped, held or merged because of it.

**Writes.** `issue block` sends the whole description back through the quick-action protection, so a
command line that someone else left there gains a space rather than running with the harness's
rights. Unmeasured, each with what follows if the assumption is wrong:

| Assumption | If wrong |
|---|---|
| both editors keep the visible line | an edit in the page can lose the links, and a resumed kickoff sends them again |
| on 16.0 too, a description update runs only command lines of the text it is sent | a command left in a body runs when `issue block` writes it |
| `lock_version` is returned and honoured | a body edit made between the read and the write is overwritten |

## Amendment 2026-12-26: the GitLab backend opens, edits and updates merge requests (#724)

The first of three parts of #724 adds `change create`, `change edit` and `change update-branch` to the
GitLab backend. `change merge` is not implemented yet, and the build path stays shut behind
`BUILD_BACKENDS`. The calls and rules are in `docs/reference/forge.md`, under "The GitLab mapping";
this amendment records where they settle or depart from the decisions above.

**Decision 4, the number.** `change create` prints one line, the new merge request's URL, whose last
path part is its number, as the GitHub backend's `gh` output does.

**Decision 7, `change update-branch`.** The branch merged in is the merge request's own target branch,
where decision 7 above says the default branch. For the harness's changes the two are the same. The
merge is made with `git merge-tree --write-tree` (git 2.38 or newer) and `git commit-tree`, so no
working-tree file, index or local branch changes, and is pushed without force. The verb then waits for
GitLab to show the pushed commit as the head, at most 30 reads 2 seconds apart, because the caller
reads the head next.

**The push guard.** This is the one push a harness script makes itself. `hooks/push-guard.sh` judges
Bash commands, so it does not see it. The destination is the merge request's source branch, and a
protected branch is refused by the project's protection alone.

**Quick actions.** A merge request's description runs them as a comment does, so `change create` and
`change edit` send it through the same protection.

**Probes.** **None of the three verbs has been run against a live GitLab.** Unmeasured, each with what
follows if the assumption is wrong:

| Assumption | If wrong |
|---|---|
| a token with `api` scope can push over HTTPS | `change update-branch` fails at the push, with nothing pushed |
| a description is stored unchanged apart from trailing whitespace | `change create` and `change edit` exit 1 although the write was made |
| the merge request read shows a pushed commit as `sha` within the wait | `change update-branch` exits 1 although the push was made |
| the merge request POST answers with `iid`, `web_url`, both branches and the description | `change create` exits 1 although the merge request was made |

## Amendment 2026-12-26: an edit of a GitLab issue's title or description (#735)

A GitLab user below Developer may be able to rewrite a trusted person's issue, and the role that
counts for the issue is its author's. The rule and its limits are in `docs/reference/forge.md`,
under "The GitLab mapping", "Edits of the title and description"; this amendment records where they
settle or depart from the decisions above.

**Decision 4, the contract.** The GitLab backend's `issue view` and `issue list` gain the field
`contentEdits`, a list of `{author: {login}, authorAssociation, createdAt, what}`. GitHub's backend,
its calls and both discovery scripts' output on GitHub are unchanged.

**Decision 7, the source.** The changes are read from the issue's system notes, which the backend
already reads with the comments. GraphQL's `lastEditedBy` is not used: it names only the last
editor, so a later trusted edit would hide an earlier untrusted one, and it leaves out the title.

**The rule.** What is built was planned from a text no untrusted person has changed since, and any
earlier untrusted change was named in the plan the maintainer approved. An untrusted change is
measured from the plan comment, not from the approval: measured from the approval, a change made
between the two would reach a build without anyone having been told. `find-implementation-work.sh`
then reads `issue-edited-untrusted`, and the implementer returns the issue to review.

**Probes.** **None has been run.** The note texts come from GitLab's source at 16.0 and 19.7. E1 to
E3 must pass before `gitlab` is added to `BUILD_BACKENDS`.

| Probe | Assumption | Result | If wrong |
|---|---|---|---|
| E1 | a label change writes no note that reads as an edit, and a description change writes one at once, with the editor as its author | not run | an edit goes unnoticed, or a label change voids plans |
| E2 | a title change writes its note | not run | a title change goes unnoticed |
| E3 | a change that ticks a checkbox and edits other text writes a note that counts | not run | text changed with a ticked box goes unnoticed |
| E4 | a user cannot delete an edit's system note | not run | an editor could remove the record of the edit |
| E5 (a person with a second account) | a Planner or Reporter can edit another person's title and description, and the backend reads `NONE` for them | not run | if they cannot, the check has nothing to catch; another role in the answer means the rule misses them |

## Amendment 2026-12-26: the GitLab backend merges, and GitLab CI paths are governance (#724)

The second of three parts of #724 adds `change merge`. The build path stays shut behind
`BUILD_BACKENDS`, so the merge floor still cannot pass on GitLab. This amendment supersedes two
statements of the part 1 amendment above: `change merge` is now implemented, and the default branch
is no longer left to the project's branch protection. The calls and rules are in
`docs/reference/forge.md`, under "The GitLab mapping".

**Decision 4, the methods.** `change merge` takes `--squash` only. `--merge` and `--rebase` exit 6
with one stderr line and no call, because a change is to land as one commit.

**Decision 7, `change merge`.** One `PUT .../merge` with exactly `sha` and `squash: true`, never an
auto-merge key, never repeated. No PUT is sent for a merge request that is not open, has another head
or does not read `mergeable`. While the status is `unchecked`, `checking`, `preparing` or
`approvals_syncing`, the merge request is read again at most 12 times, 5 seconds apart, because the
merge floor lets those words pass. After a PUT that fails, or answers anything but the merge request
merged at `sha`, it is read once more: merged at `sha` is success, another head is a moved head,
anything else is explained by its state and `detailed_merge_status`, and an unreadable answer says the
merge may have been made. The verb does not read the merge method or the squash setting: the doctor
guarantees them, and a project that forbids squashing would land every commit (probe P2).

**`change update-branch`.** It now also refuses a merge request whose source branch is the project's
default branch, before any fetch, and refuses when the project cannot be read or has no default
branch. Its push passes `--no-follow-tags`, so `push.followTags` in a user's git configuration sends
no local annotated tag. Any other protected branch is still refused by the project's protection alone.

**Decision 7, governance paths.** `bin/governance-paths.sh` now applies the two rules this decision
names, on every host: any path with a `.gitlab` segment, or whose final segment is `.gitlab-ci.yml`,
in any case. A custom CI file path, and files that the CI file includes from elsewhere, are for the
project to declare under "Governance paths".

**Probes.** **`change merge` has not been run against a live GitLab, and the live suite's
open-to-merged case (`TBF_LIVE_GITLAB_MERGE=1`) has not been run.** Probe P2 above measured the 409
for a moved head and the 405 for the other refusals. Unmeasured, each with what follows if the
assumption is wrong:

| Assumption | If wrong |
|---|---|
| the merge API compares `sha` with the `sha` the merge request read shows | every `change merge` exits 1 with nothing merged |
| the merge PUT answers with the merge request, `merged`, at its head | `change merge` succeeds only on the second read, with a note |
| a merged merge request still reads the head it was merged at as `sha` | `change merge` exits 1 although the merge was made |
| a single read of the merge request settles `detailed_merge_status` within the wait, with no recheck asked for | `change merge` exits 1 naming the status |
| GitLab closes the issue named by a closing word soon after the merge | the issue stays open until `cleanup-after-merge.sh --fix` closes it as not planned |
| an `api`-scoped token can push over HTTPS through a git credential helper | the live case fails at its first push |

## Amendment 2026-12-26: the build path is open on GitLab, and the live results (#724)

The last of three parts of #724 adds `gitlab` to `BUILD_BACKENDS` in `find-implementation-work.sh`,
so a GitLab plan that passes every check reads `covered` and carries a binding line.
`merge-floor.sh` is unchanged. The list stays: a later backend has no change verbs until its own
part adds them, and until then its plans read `build-not-supported`.

**Probes and the open-to-merged case.** The maintainer ran `dev/live/gitlab-read.sh` against a local
test instance of GitLab 19.7.0 (Free).

| Probe | Result | At |
|---|---|---|
| A1 to A6 | pass; A6 then expected `build-not-supported` | `fef4882`, and again at `3a3a818` |
| E1 to E4 | pass | `fef4882`, and again at `3a3a818` |
| B1, B4 and the `issue block` check, on the visible line | pass | `fef4882` |
| B2, B3, on the visible line | pass | `311d8bc` |
| the open-to-merged case (`TBF_LIVE_GITLAB_MERGE=1`) | pass | `3a3a818` |
| A6 expecting `covered`, A7, E5, GitLab 16.0 | **not run** | |

A first run of the open-to-merged case stopped at two preconditions, the merge commit method and
"Pipelines must succeed", and attempted no merge. With both settings changed on the test project,
every check passed: `merge-method-ff`, `merge-squash-allowed`, `merge-autoclose-on`,
`merge-no-required-pipeline`, `merge-issue`, `merge-branch`, `merge-change-create`,
`merge-change-edit`, `merge-default-commit`, `merge-update-branch`, `merge-stale-head-refused`,
`merge-raw-stale-sha` (the server's answer names 409), `merge-change-merge`, `merge-one-commit` and
`merge-issue-closed`. The default branch gained one commit on its previous tip, and the issue read
`CLOSED` and `COMPLETED`.

This is one version and one edition. Merged results pipelines (Premium) and any other GitLab version
remain unmeasured. A whole harness cycle on a real GitLab project has not been run, so GitLab stays
marked experimental.

**What this supersedes.** In the amendments above: that probes A1 to A6 and E1 to E4 have not been
run; that the visible blocked-by line has not been probed and `issue block` has not been run; that
`change create`, `change edit`, `change update-branch`, `change merge` and the open-to-merged case
have not been run against a live GitLab; that the build path stays shut; and that the merge floor
cannot pass on GitLab. The conditions for removing the gate, A3 and then E1 to E3 passed, were met.
The assumption tables of the first and second parts of #724 are not graded again here: the case shows
that the verbs worked on one instance, not how each row behaved, and whether its push went over HTTPS
is not recorded.

**Two limits of the approval rule, both kept.**

- Any trusted comment that starts with `withdraw` blocks an approval. It fails toward a person and
  names its reason, and a narrower match could miss a real withdrawal.
- A decision comment edited into the exact approval line drops out of the decisions while a newer
  approval stands, so what is built lacks it. Only its author or a Maintainer can do that, the run
  lists the comment as `edited`, and deleting it has the same effect unseen. Closing this would let a
  harmless edit of an old approval void the plan.

## Amendment 2026-12-26: a project is created and listed on GitLab (#725)

Kickoff needs `repo create` and `repo list`, and the GitLab backend now has both. What differs from
the GitHub path:

- **The host must be named.** Before an `origin` remote exists, nothing says which GitLab is meant, so
  `GITLAB_HOST`, `GITLAB_URI` or `GITLAB_URL` is required, `gitlab.com` included. There is no default.
  The signed-in user's `web_url` must be on that host before anything is written: it is the read that
  proves the host, since there is no project to read yet.
- **`origin` is `<web_url>.git`**, over HTTPS, so that its host is the one that was checked.
- **Three settings are set at creation:** `merge_method: ff`, `squash_option: default_on` and
  `autoclose_referenced_issues: true`, so that a new project passes the doctor. "Pipelines must
  succeed" is left off, because a new project has no CI file.
- **A nested path** (`group/subgroup/name`) is accepted by `repo create` on GitLab only.
- **The output is the backend's own:** `repo create` prints the project's `web_url`, and `repo list`
  one line per project, the path, a tab and the `web_url`.

Neither verb has been run against a live GitLab, and GitLab's documentation does not list the fields
the project `POST` answers with. So an answer without the path, the visibility and a `web_url` on the
expected host fails the verb, saying the project may have been created.

## Amendment 2026-12-28: the self-managed end-to-end run passed

Decision 8 asks for two end-to-end runs, by the run sheet `dev/live/gitlab-end-to-end.md`. The
self-managed run, which is the release gate, passed. The GitLab.com run was not completed. v4.0.0 is
released on the gate, and GitLab support stays marked experimental until the GitLab.com run passes.

**Run 2, self-managed.**

```
instance: self-managed
GitLab version: 19.7.0
edition and tier: Community, Free
harness commit: 0e0c03d
date: 2026-12-28
Step B: not required
Step C:
  doctor (rows 4 and 8): row 4 "28 pass, 0 warn, 0 fail"; row 8 "30 pass, 2 warn, 0 fail",
    merge autonomy active. The warnings: the verification baseline was behind the default
    branch (the next run refreshed it), and no required status check ("Pipelines must
    succeed" was off).
  plan (row 10): pass
  approval (rows 11 to 13, editor used): neither editor. The comment and the label were
    posted through the API from a command line.
  build (row 14): pass. Verifier pass in the first round, CI green.
  merge (rows 15 and 16, passes needed): 1. The cycle merged in the same pass as the build.
    One new commit on the default branch.
  cleanup (rows 17 to 19): pass. CLOSED, COMPLETED, no pr-open. The issue's branch is gone.
manual steps outside the normal approvals: none
verdict: pass
```

Three things differ from the run sheet. The sessions were headless (`claude -p` with
`--permission-mode auto --permission-prompts none`), started from the harness checkout with
`--plugin-dir`, and the maintainer's assistant drove them at his request. The approval was posted
through the API, so probe A7 stays not run. The account was an administrator of the instance, and
the runner was an instance runner with the shell executor, so a Developer's rights and a container
runner were not tried.

**Run 1, GitLab.com: not completed.**

```
instance: GitLab.com
GitLab version: 19.8.0-pre
edition and tier: Enterprise; the project's tier was Free
harness commit: 0e0c03d
date: 2026-12-28
Step B: not required
Step C:
  doctor (rows 4 and 8): row 4 "28 pass, 0 warn, 0 fail"; row 8 "30 pass, 2 warn, 0 fail",
    merge autonomy active. The same two warnings.
  plan (row 10): pass
  approval (rows 11 to 13, editor used): neither editor, through the API.
  build (row 14): the branch, the verifier pass and the merge request were made. GitLab
    started no CI job: the account had not completed GitLab.com's identity verification.
  merge (rows 15 and 16, passes needed): not merged. The merge check held the merge request
    for failing CI, and the run labeled the issue needs-human with the reason.
  cleanup (rows 17 to 19): not reached
manual steps outside the normal approvals: none taken; the run was stopped here
verdict: fail (not completed)
```

No fault of the harness showed in Run 1: it refused to merge without green CI and said why. The run
is to be repeated with an account that can run CI jobs, or on another instance. Until then the
"experimental" marks stay, and so do the sentences that say what has not been run.

## Amendment 2026-12-29: an outside author's edit of a GitHub issue (#750)

On GitHub an issue's author can edit it with no role on the repository, so an outside author could
rewrite their own issue after its plan was approved. The rule and its limits are in
`docs/reference/safety-model.md`, "The issue's own text"; this amendment records where they settle or
depart from the decisions above. It supersedes the sentence of the #735 amendment that says GitHub's
backend, its calls and both discovery scripts' output on GitHub are unchanged: `forge-github.sh` has a
new verb, and `find-implementation-work.sh` calls it and publishes `untrusted_edits` on GitHub.
`find-planning-work.sh` is unchanged there.

**Decision 4, the contract.** A new read verb, `issue edits <number>`, GitHub only, prints the
changes of the title and description with a derived role for each editor. It is a verb and not a
`contentEdits` field of `issue view`, which would turn one plain `gh` command into merged calls.

**Decision 7, the source.** One GraphQL call reads `userContentEdits`, `lastEditedAt` and `editor`
for the description and the `RenamedTitleEvent` timeline items for the title. GitHub reports no role
for an editor: the issue's author keeps the issue's `authorAssociation`, an editor GitHub does not
name is `MISSING`, and any other named editor is `WRITE_ACCESS`, because GitHub lets only write
access edit another person's issue.

**The rule.** As on GitLab, an untrusted change is measured from the plan comment, not from the
approval. `issue-edited-untrusted` is read only for a plan that would otherwise be covered, and an
unreadable answer reads `issue-edit-unreadable`.

**Probes.** P1 to P4 were run on 2026-12-29, read-only, with the verb's query plus each edit's
`deletedAt`, which was null in every answer.

| Probe | Question | Result |
|---|---|---|
| P1 | what a never-edited issue answers | run (#571 of this repository): `lastEditedAt` and `editor` null, `userContentEdits.nodes` and the rename list empty, not null |
| P2 | the order and content of `userContentEdits` | run (#8 and #213): newest first; after a first edit the list also holds a creation record at the issue's `createdAt` with the author as editor; the newest entry's time equals `lastEditedAt` |
| P3 | a title rename with the body untouched | run (#63): the rename is listed with actor and time; `lastEditedAt` and the edit list did not move |
| P4 | an outside author's issue edited by someone else | run (rust-lang/rust#168157): `editor` and the newest entry name the other account; `authorAssociation` is still the author's, `NONE` |
| P5 (a person) | what deleting a revision from the edit history leaves | not run; recorded as a limit |
