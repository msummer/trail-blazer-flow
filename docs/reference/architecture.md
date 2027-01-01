# Architecture and repository layout

> Part of the [reference documentation](README.md). A quoted section name such as "Safety model"
> or "The CLAUDE.md contract" refers to a heading in this reference set or in the top-level
> [README](../../README.md) — the [index](README.md#where-each-section-lives) says which file holds it.

## What's in here

```
.
├── CLAUDE.md                     # this repo's OWN harness contract — governs work on the harness itself
├── CHANGELOG.md                  # per-PR history (not governance, not a spec)
├── .claude-plugin/
│   ├── plugin.json               # plugin manifest (semver version field — bump it to publish an update)
│   └── marketplace.json          # this repo doubles as its own marketplace
├── agents/
│   ├── planner.md                # read-only planning subagent (Opus 5.6)
│   ├── implementer.md            # code-writing subagent (Sonnet 5.6); no git, gh, glab or forge.sh, mechanically enforced (hooks/agent-boundary.sh)
│   └── verifier.md               # plan-conformance reviewer (Opus 5.6); fresh context; restores anything it mutates; read-only git only, no gh, glab or forge.sh, mechanically enforced
├── skills/
│   ├── project-kickoff/SKILL.md  # greenfield on-ramp: interview → brief + CLAUDE.md + repo + backlog
│   ├── project-kickoff/references/dependencies.md  # recording the backlog's dependencies: native links on GitHub, a body line on GitLab (read on demand)
│   ├── project-kickoff/references/gitlab.md  # kickoff on GitLab (read on demand)
│   ├── harness-setup/SKILL.md    # one-time repo onboarding: doctor + CLAUDE.md audit + baseline
│   ├── harness-setup/references/integration-branch.md  # setting up an integration branch, on a person's request (read on demand, #761)
│   ├── issue-planner/SKILL.md    # orchestrates planning (answers → revision → policy auto-approval)
│   ├── issue-implementer/SKILL.md # orchestrates implementation → verification → PR (+ CI fix)
│   ├── issue-implementer/references/worktree-mode.md  # worktree-parallel procedure (read on demand)
│   ├── issue-implementer/references/wording-fast-path.md  # verifier wording-only fix round (read on demand)
│   ├── issue-cycle/SKILL.md      # steady-state loop: cleanup → plan → implement → status report
│   ├── issue-cycle/references/full-auto.md  # one-run full-auto procedure (read on demand)
│   ├── issue-cycle/references/cycle-note.md  # opt-in tracker cycle note push procedure (read on demand, #650)
│   ├── issue-cycle/references/red-main.md  # a red default branch filed as a `red-main` fix issue, opt-in (read on demand, #788)
│   ├── issue-cycle/references/integration-branch.md  # a run on an integration branch, and the sync and final pull requests (read on demand, #761)
│   ├── test-ratchet/SKILL.md     # optional, policy-gated: files coverage-increasing issues (never implements)
│   ├── tracker/SKILL.md          # optional live tracker: creates the artifact page and syncs it; orchestrating session only (#622)
│   └── tracker/references/narrative.md  # opt-in narrative refresh procedure (read on demand)
├── bin/                          # on the Bash PATH when the plugin is enabled, on Claude Code — never on Codex (#408, ADR 0002 P5)
│   ├── check-harness.sh           # mechanical preflight ("doctor"); safe to re-run any time
│   ├── check-decision-record.sh   # scoped-autonomy: checks an issue body against a declared decision record
│   ├── find-planning-work.sh
│   ├── forge.sh                   # the forge layer's dispatcher: validates a verb, chooses the backend, runs it (ADR 0003, #689) — see forge.md
│   ├── forge-github.sh            # the GitHub backend, run only by forge.sh from its own directory; never granted or gated by itself (#689)
│   ├── forge-gitlab.sh            # the GitLab backend (experimental): read verbs, repo create and list, the issue and label write verbs, and merge request create, edit, update-branch and merge, through `glab api` (and `git` for update-branch), run only by forge.sh; never granted or gated by itself (#720, #721, #723, #724)
│   ├── setup-labels.sh            # creates the workflow labels (run once per repo)
│   ├── find-implementation-work.sh
│   ├── harness-status.sh          # who acts next: harness queues vs. items waiting on the human
│   ├── reconcile-ledger.sh        # reconciles a cycle's dispatch ledger against live state
│   ├── harness-lock.sh            # single-flight lock: at most one active cycle per checkout
│   ├── harness-scratch.sh         # one marked scratch root per run for throwaway copies, removed on a clean end and, for a kept one, by a later run after three days (#742)
│   ├── harness-version.sh         # prints the installed plugin's "<version> <sha>", one line
│   ├── harness-stop.sh            # read-only maintainer stop switch: GitHub label or local file (#310)
│   ├── governance-paths.sh        # merge floor's governance-path classifier + doctor's --check validator + tracker's --paths display read (#331)
│   ├── merge-floor.sh             # read-only, fail-closed merge floor for one PR: every mechanical check of the issue-cycle merge pass, one verdict + evidence (#550)
│   ├── full-auto-order.sh         # fail-closed full-auto order check (ADR 0004, #702): `check` is read-only; `consume` writes only the consumption comment and the close, after a full pass; `issue-cycle`'s full-auto order route calls `consume` only
│   ├── plan-overlap.sh            # read-only comparison of two or more pending or approved plans' Affected areas: disjoint or the shared entries per pair, failing closed (#756)
│   ├── integration-base.sh        # the only reader of CLAUDE.md's "Integration branches" section: the declaration at the default branch's tip, each issue's base branch and whether a branch is ready, failing closed (#761)
│   ├── integration-setup.sh       # on a person's request only: creates integration/<name> at the default tip when origin lacks it and opens the pull request declaring it, with create-only pushes (#761)
│   ├── reserve-paths.sh           # read-only Autonomy reserve matcher: the diff's reserved paths for the verifier, and the doctor's --check validator + schema-path scan (#552)
│   ├── tracker-sync.sh            # read-only projection of issue state, PRs, milestones and dependencies into one snapshot file for the tracker skill, and a cycle note document from the dispatch ledger (#622, #650)
│   ├── changelog-merge.sh         # full auto's changelog route: reads the "Append-only changelog" section, and builds a merge-from-base commit (git objects only) that settles a lane's one inserted changelog block (#631)
│   ├── codex-setup.sh             # installs the Codex compatibility layer into a repo: agent TOMLs, rules, contract loading (#408)
│   ├── codex-scheduled-run.sh     # launchd-driven codex exec wrapper: preflight, timeout, local run records (#427), a deduplicated needs-human tracking issue on failure (#428)
│   └── cleanup-after-merge.sh     # post-merge sync + branch/label hygiene (--fix repairs labels)
├── hooks/                        # plugin-shipped Claude Code hooks — never on the Bash PATH, never invoked by the model
│   ├── hooks.json                 # registers the five PreToolUse hooks below
│   ├── git-c-guard.sh             # approves only the exact git -C <worktree> <subcommand> forms worktree-parallel mode issues
│   ├── agent-boundary.sh          # mechanically denies git, gh, glab and forge.sh (and backend) Bash commands, a Bash write into .claude/, and a deploy or cloud CLI, for the implementer/verifier subagents (#235, #340, #387, #551, #694)
│   ├── push-guard.sh              # mechanically denies any git push whose destination is the default branch, every session (#260), or an integration/ branch in a repository that declares integration branches (#761), or whose target repository it can't resolve (#292), or that it cannot finish analysing within its time budget (#435), or that carries command-line git config (#439), or that runs a git alias that may push (#448)
│   ├── claude-dir-guard.sh        # mechanically denies an implementer/verifier Edit, Write, apply_patch, or apply_patch-shaped Bash call into any .claude/.codex path (#327, #407)
│   └── planner-guard.sh           # mechanically enforces the planner subagent's read-only boundary (allowlist; fails closed) (#407)
├── dev/
│   ├── selfcheck.sh              # this repo's OWN verification gate — see "Working on the harness itself"
│   ├── selfcheck-tests.sh        # the gate's own negative-test harness (not run by the gate itself)
│   ├── doctor-tests.sh           # fixture-based negative-test harness for bin/check-harness.sh, bin/governance-paths.sh, bin/reserve-paths.sh, bin/codex-setup.sh, bin/codex-scheduled-run.sh, AND bin/changelog-merge.sh (not run by the gate)
│   ├── hook-tests.sh             # fixture-based negative-test harness for all five hooks/*.sh scripts, including Codex-shaped payload fixtures (#407) (not run by the gate)
│   ├── cleanup-tests.sh          # fixture-based negative-test harness for bin/cleanup-after-merge.sh (not run by the gate)
│   ├── planning-tests.sh         # fixture-based negative-test harness for bin/find-planning-work.sh, bin/find-implementation-work.sh, bin/harness-status.sh, bin/merge-floor.sh, bin/tracker-sync.sh, bin/plan-overlap.sh, bin/integration-base.sh, bin/integration-setup.sh AND the forge layer, bin/forge.sh, bin/forge-github.sh and bin/forge-gitlab.sh, plus the refusals of dev/live/gitlab-read.sh (not run by the gate)
│   ├── lock-tests.sh             # fixture-based negative-test harness for bin/harness-lock.sh and bin/harness-scratch.sh (not run by the gate)
│   ├── stop-tests.sh             # fixture-based negative-test harness for bin/harness-stop.sh (not run by the gate)
│   ├── repeat-cases.sh           # runs the test cases a change adds or edits many times in parallel, the selfcheck-repeat job (#789) (not run by the gate)
│   ├── repeat-cases-tests.sh     # fixture-based negative-test harness for dev/repeat-cases.sh, every suite's =<name> filter and the local suite log, dev/local/run-log.sh (not run by the gate)
│   ├── mutant-driver.sh          # checked-in mutant driver: applies dev/mutants/*.json's recorded edits to a scratch copy and re-runs each record's suite (#359)
│   ├── mutant-driver-tests.sh    # the driver's own negative-test harness, over synthetic targets/suites (not run by the gate)
│   ├── local/                    # run-log.sh: sourced by the gate, its harnesses and the mutant driver to record each local run in a machine-local file; run directly, it summarizes that file (#826)
│   ├── live/                     # checks against a real host, never run in CI: gitlab-read.sh, the opt-in suite for the GitLab verbs and probes (#720, #723), and gitlab-end-to-end.md, the run sheet for the two end-to-end runs (#726)
│   └── mutants/                  # machine-readable mutant registries the driver reads — {name,target,suite,filter,edits,expect_fail} per record, plus suite-deps.txt, the change-based selection dependency map (#464), and group-costs.txt, the slow groups' costs that balance the shards (#768)
├── docs/
│   ├── reference/                # the detailed spec: workflow, CLAUDE.md contract, settings, safety model
│   ├── proposals/                # dated proposals that have not been adopted, with the data each one counts
│   └── adr/                      # architecture decision records: direction the spec doesn't cover yet
├── .github/
│   ├── workflows/selfcheck.yml # CI: the required check `selfcheck` is a gate job over five part jobs and the driver job on ubuntu-latest, run on every PR, post-merge, nightly and on dispatch (#728); a push skips the driver job, and the gate accepts that skip (#825). The parts are `selfcheck-suites` (the gate, then the negative-test harnesses of the doctor and the mutant driver), `selfcheck-suites-2` (the negative-test harnesses of the hooks, the cleanup script, the lock script, the stop switch and the repeat script) (#813), `selfcheck-gate-tests` (the gate's negative-test harness, three shards), `selfcheck-repeat` (repeats the test cases a pull request adds or edits; no case on other events) (#789) and `selfcheck-planning` (the planning suite, six shards); the same eleven commands run on macos-latest nightly and on dispatch, pinned to Apple's bash 3.2 (#365, #581), in `selfcheck-macos-gate-tests` (two shards), `selfcheck-macos-planning` (three shards) and `selfcheck-macos` (the other nine) (#753); the mutant driver runs in its own sharded jobs (#526, #753): `selfcheck-driver` on ubuntu-latest (twelve shards) on pull requests, nightly and on dispatch, `selfcheck-macos-driver` on macos-latest (eight shards) weekly and on dispatch only (#471, #581)
│   └── dependabot.yml          # weekly github-actions update PRs, so the workflow's SHA pins don't age out
└── templates/
    ├── repo-settings.json        # thin per-repo .claude/settings.json (permissions + marketplace + enabledPlugins)
    ├── codex.rules                # Codex rules template bin/codex-setup.sh installs per repo (#408)
    └── tracker/index.html         # the generic, db-driven tracker page the tracker skill publishes (#622)
```

Skills are invoked with the plugin namespace (`/trail-blazer-flow:issue-planner`, …) or by natural
language ("plan issue 14"). On Claude Code, the `bin/` scripts are plain commands on the
session's PATH — that is why the per-repo permission entries are portable bare names
(`Bash(check-harness.sh:*)`) rather than machine-specific plugin-cache paths. Codex has no such
PATH (#408, ADR 0002 P5): `bin/codex-setup.sh` gates each script that reaches `gh` (through
`forge.sh` or `harness-status.sh`) or writes `.git` by its absolute install path instead — `forge.sh`
per verb (never its merge verb, which is forbidden), and never a `forge-*.sh` backend, which only
`forge.sh` runs, from its own directory — except
`bin/codex-scheduled-run.sh` (#427), which the installed rules file `forbidden`s outright rather
than gating: a scheduled Codex run must never be launched from inside a session — and
`bin/full-auto-order.sh` and `bin/integration-setup.sh`, which it forbids too — see
`docs/reference/codex.md`.

**The forge layer.** Only `bin/forge.sh` runs a backend (`bin/forge-*.sh`), and only a backend runs
the code host's own CLI; every other script and instruction goes through `forge.sh`. Gate assertion
1.11 checks `bin/`, `hooks/`, `agents/` and `skills/` for a command that skips it — see
[forge.md](forge.md), which also lists what the check does not catch.

## The model tiering (deliberate design)

Three capability tiers, each placed where it pays:

| Role | Model | Why |
|------|-------|-----|
| **Orchestrator** (the main session) | most capable available | judgment calls: proposing answers to open questions, verifying premises with measurements, reconciling staged files vs. reports, deciding when something is a blocker |
| **planner** subagent | Opus 5.6 | codebase research and design; one dispatch per issue, read-only |
| **implementer** subagent | Sonnet 5.6 | execution of a fully-resolved plan; cheap enough to run often (and in parallel) |
| **verifier** subagent | Opus 5.6 | adversarial plan-conformance review of the diff with fresh context — the generator/critic split; judgment-heavy, so it gets the stronger model |

Two consequences are baked into the skills:
1. **Ambiguity is resolved top-down, before execution.** Plans classify questions
   BLOCKING/ADVISORY; the orchestrator proposes answers; the implementer receives only
   `RESOLVED:` decisions — it should never exercise design judgment.
2. **Research flows down as "Verified facts".** The planner writes down every codebase fact it
   confirmed (exact names, signatures, fixture contracts, ordering constraints), so every
   downstream dispatch — the implementer, the verifier, retries, parallel runs — works from one
   written account instead of re-deriving it: research gets paid for once, not per dispatch, and
   the implementer's context stays on the change instead of the exploration.

## Distribution

This repo **is the plugin and its own marketplace** (`.claude-plugin/plugin.json` +
`marketplace.json`): skills + agents versioned together, installable per-project, with the
agent model pins (`planner: claude-opus-5-6`, `implementer: claude-sonnet-5-6`, `verifier: claude-opus-5-6`) travelling with
the plugin. Install/update flow is in the README's [Getting started](../../README.md#getting-started)
and [Updating](../../README.md#updating).

Project-side files that never live in this repo: `LESSONS.md`, `BASELINE.md`,
`settings.local.json`, and the label setup (per-repo, via `setup-labels.sh`). This repo does
carry its own root `CLAUDE.md` — see the README's "Working on the harness itself" — but that file
governs work *on* the harness itself, not on a project that consumes it; a consumer repo's own
`CLAUDE.md` (conventions, verification commands) is a separate, project-owned file that never
lives here. Nothing in the skills/agents should reference a specific project — if you find such
a reference, that content belongs in the target repo's `CLAUDE.md` or `LESSONS.md` instead.
