# CLAUDE.md — trail-blazer-flow (the harness itself)

## Full auto orders

The harness honours a full-auto order in this repo only from the app listed here
(ADR 0004). An order is an open issue that trail-boss creates as that app. It
names this repo and one scope, is used once and expires. Removing this section, or commenting it
out, stops every order. Keep the section here, above everything else in this file.

```
issuer: trailbossongithub[bot]
max-age-hours: 24
```

This repo **is** the Claude Code plugin (the harness), not a project that consumes it. The
README (the user guide) and `docs/reference/` (the detailed rules behind it) are the canonical
spec; this file governs work **on** the harness's own code, docs, and scripts — not the contract
this harness expects of a *consumer* repo's `CLAUDE.md` (see the README's "The CLAUDE.md contract"
and `docs/reference/claude-md-contract.md` for that).

## Setup

Nothing to install. Requires `bash` and `jq` on the PATH. `gh` is only needed if you're running
the harness's own `bin/*.sh` scripts against a live GitHub repo — it is not required for the
verification gate below.

## Verification

The authoritative gate is one command, run from the repo root:

```bash
bash dev/selfcheck.sh
```

It prints a `PASS`/`FAIL` line per assertion (grouped and labelled in its own output) and a
`== summary: N pass, M fail ==` footer, and exits 0 iff nothing failed. The same command runs in
CI (`.github/workflows/selfcheck.yml`, eleven jobs — `selfcheck` on `ubuntu-latest`, the only
required check on every pull request, a gate that runs no command itself and passes only when each
of its five part jobs succeeded; the parts, on `ubuntu-latest`: `selfcheck-suites`
(`dev/selfcheck.sh`, `dev/doctor-tests.sh` and `dev/mutant-driver-tests.sh`, one after another),
`selfcheck-suites-2` (`dev/hook-tests.sh`, `dev/cleanup-tests.sh`, `dev/lock-tests.sh`,
`dev/stop-tests.sh` and `dev/repeat-cases-tests.sh`, one after another) (#813),
`selfcheck-gate-tests` (`dev/selfcheck-tests.sh`, a three-shard matrix),
`selfcheck-repeat` (`dev/repeat-cases.sh`, which runs cases only on a pull request) (#789)
and `selfcheck-planning` (`dev/planning-tests.sh`, a six-shard matrix) (#728);
the macOS suite jobs, on `macos-latest`: `selfcheck-macos` (nine commands),
`selfcheck-macos-gate-tests` (`dev/selfcheck-tests.sh`, a two-shard matrix) and
`selfcheck-macos-planning` (`dev/planning-tests.sh`, a three-shard matrix) (#753), which prepend `/bin`
to `PATH` so the same commands run under Apple's bash 3.2 instead of a newer bash, and which since
#365 and #581 run only nightly and on manual dispatch — never on a pull request or a push to
`main`, so those jobs' run time holds no merge: a pull request runs the same suites on ubuntu, and
a regression that only macOS or bash 3.2 shows is found on `main` within a day; and
`selfcheck-macos-driver`, also on `macos-latest` with the same `/bin` PATH pin, which
runs only `bash dev/mutant-driver.sh`, only on the workflow's weekly (Sunday) `schedule` entry and
on `workflow_dispatch`, in parallel with the three macOS suite jobs (the workflow's two `schedule`
entries split the week at the same time of day, so each of the other scheduled jobs still runs once
a night).
The driver (#359) runs as a matrix on each platform (#526, #753): twelve
ubuntu shards, the `selfcheck-driver` job, gated by `if: github.event_name != 'pull_request'`
and on a push running only the records the pushed range can affect (#464), and eight macOS shards,
`selfcheck-macos-driver`; each shard's `timeout-minutes` is sized for its own slice of a
*full* driver run. The five parts together run the other eleven commands on every event, and the
three macOS suite jobs together run the same eleven and never the driver. So a pull request runs
eleven commands on `ubuntu` only (driver-tests still runs; the driver itself, and every macOS job
entirely, never run on a pull request), a merge to `main` runs all twelve on `ubuntu` and nothing on
macOS, a Monday-to-Saturday nightly run runs twelve on `ubuntu` and eleven on macOS, and only the
Sunday (weekly) run and a dispatch run run all twelve on both platforms, the twelve on each split
across that platform's jobs. Outside a pull request `dev/repeat-cases.sh` has no base, so it runs
no case. A red check means one of the commands that ran
failed, or, for the `selfcheck` check, that a part job did not succeed (cancelled and skipped
included) — reproduce locally with `bash dev/selfcheck.sh`, `bash dev/selfcheck-tests.sh`, `bash dev/doctor-tests.sh`,
`bash dev/hook-tests.sh`, `bash dev/cleanup-tests.sh`, `bash dev/planning-tests.sh`,
`bash dev/lock-tests.sh`, `bash dev/stop-tests.sh`, `bash dev/repeat-cases-tests.sh`,
`bash dev/repeat-cases.sh --since main`, `bash dev/mutant-driver.sh`, and
`bash dev/mutant-driver-tests.sh` (to
reproduce a red macOS job, on a Mac, prefix the command with `PATH=/bin:$PATH` to match that job's
shell, e.g. `PATH=/bin:$PATH bash dev/selfcheck.sh`).
There is no test suite and no build step: this repo is Markdown instruction files, Bash scripts,
and JSON manifests. The gate prints what it checks — run it. A change existing checks can't catch
is closed by a new fixture or case in the relevant suite, not waived; a new gate assertion is the
exception, governed by the machine-parsed-artifacts convention below.

**Run what the change touches; pull request CI is the full run.** For this repo, "the verification
commands" in every skill and agent file means the set this rule selects from the paths the change
adds, edits or deletes. While iterating, narrow further with a suite's name filter: a substring of
case names, or `=<name>` for exactly one case. Run each selected command once, unfiltered, on the
final tree before reporting done.

- Always run `bash dev/selfcheck.sh`.
- Run each suite that has a pattern in `dev/mutants/suite-deps.txt` matching a changed path (the
  file's header gives the format). A bare `*` line does not count: it is there for the mutant
  driver. A suite with no line in the map runs on every change.
- The map does not carry three cases: a changed `dev/*-tests.sh` runs itself; a change to
  `.github/workflows/selfcheck.yml` runs `dev/selfcheck-tests.sh`; and a change to this file's
  "Append-only changelog" section, or to `CHANGELOG.md`'s `## Unreleased` heading line, runs
  `dev/doctor-tests.sh`.
- A path that selects no suite (`README.md` or a page under `docs/`, say) needs no command beyond
  the gate, unless the driver or full-set item in this list applies to it.
- **Driver.** No pull request job runs the mutant driver, so run it when a changed path is the
  `target` (`CHANGELOG.md` aside) or `suite` of a `dev/mutants/*.json` record, is under
  `dev/mutants/`, or matches a map pattern other than a bare `*`:
  `bash dev/mutant-driver.sh --changed-from <file listing the changed paths>`, or, once the work
  is committed, `MUTANT_DRIVER_SINCE=main bash dev/mutant-driver.sh`. It picks its own records
  from those paths and runs all of them only on one of its own fallbacks (see its header).
- Leave `dev/repeat-cases.sh` to its pull request job.
- **Full set.** It is `bash dev/selfcheck.sh` and its nine `dev/*-tests.sh` harnesses. It is
  required when a changed path under `bin/`, `hooks/`, `templates/`, `agents/`, `skills/` or
  `dev/` is not under `dev/mutants/` and is matched by no map pattern other than a bare `*`, and
  when a baseline refresh has no usable recorded commit.
- **Baseline refresh.** Apply this rule to the paths changed between the baseline's recorded
  commit and the base tip, carry the other suites' last results forward, and label each carried
  result with the commit it ran on. With no baseline, or a recorded commit that is not an ancestor
  of the tip, run the full set.
- A suite this rule does not select is checked by the pull request's CI, which runs every suite on
  ubuntu. A report names it as not run locally, never as passed.
- Local runs use the default `PATH`. The macOS CI jobs cover bash 3.2.

`dev/selfcheck-tests.sh` is the gate's own negative-test harness — a separate script, not part of
`dev/selfcheck.sh` itself, that copies this repo to a throwaway temp directory, applies one
documented perturbation per case, and asserts the gate fails with exactly the expected assertion
id(s). It runs in CI. Add a case for any assertion that parses structure out of a file, compares
two extracted sets, or exercises script behavior — a fixed-string or numeric-threshold assertion
may ship without one, listed in the harness's exempt comment with a one-line reason each. Cases run
concurrently by default, through a rolling pool sized from the host's core count (clamped at 16,
falling back to 2 when no probe answers) — a new case starts whenever a running one finishes,
never waiting for the rest of a batch to drain — overridable with `SELFCHECK_TESTS_JOBS=<n>` or
`-j <n>`, with `--serial` (`-j 1`) restoring one case at a time; the PASS/FAIL line sequence, the
totals, and the exit status always follow the cases' declared order regardless of completion
order, and a case whose child dies before reporting a verdict is counted as a FAIL naming the
case rather than silently dropped. The single-case/filter form
(`bash dev/selfcheck-tests.sh <case>`) is unchanged. `SELFCHECK_TESTS_SHARD=<i>/<n>` runs every
n-th matched case or self-test, starting at the i-th, so the n shards together run each exactly
once; a malformed value exits 2 before any case runs.

`dev/doctor-tests.sh` is a separate negative-test harness for the *consumer* doctor
(`bin/check-harness.sh`), its scoped-autonomy companion (`bin/check-decision-record.sh`), the
merge floor's governance-path classifier (`bin/governance-paths.sh`, #331), the Autonomy
reserve's path matcher (`bin/reserve-paths.sh`, #552), full auto's changelog merge
(`bin/changelog-merge.sh`, #631), the Codex
compatibility installer (`bin/codex-setup.sh`, #408 — its own `--check` drift mode is #410's
companion, hence living here rather than in a new suite), and the launchd-driven unattended
`codex exec` wrapper (`bin/codex-scheduled-run.sh`, #427): it
builds throwaway fixture repos under `mktemp` and pins each check's verdict (PASS/WARN/FAIL, by
ASCII stem) against a copy of the doctor script — settings-file grants, the template diff, the
test-suite ratchet, merge-autonomy activation, the default-branch guard, post-merge-verification
declarations, and branch-protection strictness among them — covering cases that would otherwise
only be hand-verified. It also runs `bin/harness-version.sh`'s own `.git`-presence guard
directly, not only through the doctor, `bin/governance-paths.sh`'s own floor mode and
`--check` mode directly, against fixture git repos it builds for that purpose, not only through
the doctor's own validation of it, `bin/reserve-paths.sh`'s own diff mode and `--check` mode the
same way (the written dialect, every unreadable entry failing closed, and the read-only
guarantee), `bin/changelog-merge.sh` directly (its `--declared` mode and its merge mode, against
fixture repos with a published lane branch: every hold reason, the declaration read at the base
tip only, and that it writes no ref, no working-tree file and not the repo's own index; one case
puts this repo's own `CLAUDE.md` and `CHANGELOG.md` into such a repo),
`bin/codex-setup.sh` directly against a fake Codex
plugin-cache install and fixture repos it builds for that purpose (write mode and its `--check`
twin alike — the generated agent TOMLs' byte-fidelity to `agents/*.md`, the installed rules
file's allow/forbidden/gated content, contract-loading into an `AGENTS.md` or a
`.codex/config.toml`, and every `--check` drift token), and `bin/codex-scheduled-run.sh` directly
against that same fake plugin install, a stub `codex`, and a stub `gh`: the `CLAUDE_PID` refusal,
the preflight order (unsafe-path, bad-timeout, missing-tool, `codex-setup.sh --check` drift,
`harness-stop.sh`'s stop/stop-unknown, `harness-lock.sh status`'s free/live-holder/stale-reclaim/
other-host/unreadable-holder), that every sibling
resolves from the wrapper's own directory only, the exact launch argv and its `/dev/null` stdin,
the watchdog's timeout/kill-grace with no orphan left behind, the outcome classification, and the
run-record pruning. Its time-bound fixtures (the wrapper runs that exercise a hang path) run under
an active deadline (`wait_deadline`/`kill_tree`, #463): an overrun kills the run's whole process
tree and fails the case at once, instead of waiting the hang out. Its cases run through the same
rolling pool `dev/selfcheck-tests.sh` uses — one child per case, sized from the host's core count
(clamped at 16, falling back to 2), overridable with `DOCTOR_TESTS_JOBS=<n>` or `-j <n>`, with
`--serial` (`-j 1`) restoring one case at a time — and print in declared order whatever order they
finish in, a child that dies before reporting counting as a FAIL naming the case; its time-bound
rows run in that pool like every other row. The suite runs in CI, but
it is not part of `dev/selfcheck.sh` itself.

`dev/hook-tests.sh` is a separate negative-test harness for all five plugin-shipped `PreToolUse`
hooks (`hooks/git-c-guard.sh`, `hooks/agent-boundary.sh`, `hooks/push-guard.sh`,
`hooks/claude-dir-guard.sh`, and `hooks/planner-guard.sh`, #407): it feeds fixture stdin JSON
straight into each real script and pins its verdict — allow, deny, or no opinion, per hook's own
documented contract — across every conforming and rejecting case each hook's own header
describes, including Codex-shaped payload fixtures (the full documented Codex key set, plus
`agent_type`/`agent_id` for a subagent, neither for the main session) alongside every existing
Claude-shaped fixture, and a `gh --version` canary denied for the implementer, verifier, and
planner roles. A booby-trapped `PATH` entry for the executables each hook would otherwise invoke
proves `hooks/git-c-guard.sh` (traps `git`/`rm`) and `hooks/agent-boundary.sh` (traps
`git`/`gh`/`rm`) never execute anything against the untrusted string they scan — sentinel-absence
only, no fixture-tree listing for either. `hooks/push-guard.sh` and `hooks/claude-dir-guard.sh`
(the latter trapping several more tools, across its `Edit`/`Write`, `apply_patch`, and Bash
apply_patch-shim routes alike) pair that same booby-trapped-`PATH` idiom with a byte-identical
fixture-tree listing on their own primary write surface, proving those two hooks also never write
anything there — for `hooks/claude-dir-guard.sh` that is its original `Edit`/`Write` route only;
its `apply_patch` and Bash apply_patch-shim routes carry the sentinel-absence check but not a
separate tree-listing comparison of their own. `hooks/planner-guard.sh`
traps `git`/`gh`/`rm`/`touch` with sentinel-absence only, the same as its first two siblings (its
own lexer legitimately uses `awk`, so that isn't in its trap set). `run_push_guard` isolates
`HOME`, `XDG_CONFIG_HOME`, and `GIT_CONFIG_GLOBAL` for every push-guard fixture, so no fixture can
read the developer's or CI runner's real global `git` config. Its time-bound cases use the same
active-deadline helpers as `dev/doctor-tests.sh`, and several of its flood cases (for example
`ab-lostscan-noop-flood`) size their deadlines from a same-run control measurement (#470). It runs
in CI, but it is not part of `dev/selfcheck.sh` itself.

`dev/cleanup-tests.sh` is a separate negative-test harness for `bin/cleanup-after-merge.sh`: it
builds throwaway fixture repos under `mktemp`, with a stub `gh` (and, where needed, a stub
`git`) on `PATH` and `HARNESS_FORGE=github` set, and runs the real script against each (it reaches
the stub through `bin/forge.sh` and its GitHub backend), pinning the multi-PR KEEP
behaviour, the best-effort treatment of both the script's pre-flight lookups and `--fix`'s own
mutating writes, the orphaned-follow-up quarantine sweep, and the closed-issue `pr-open` sweep.
The stub validates every `--json` field list the script sends against `gh`'s own live-probed
field sets, `GH_ISSUE_JSON_FIELDS` and `GH_PR_JSON_FIELDS` — its `repo)` arm stays deliberately
unvalidated, a third, unprobed field set. `GH_ISSUE_JSON_FIELDS` is a byte-identical copy shared by
`dev/cleanup-tests.sh`, `dev/planning-tests.sh`, and `dev/stop-tests.sh`. It runs in CI,
but it is not part of `dev/selfcheck.sh` itself.

`dev/planning-tests.sh` is a separate negative-test harness for both of this repo's discovery
scripts, `bin/find-planning-work.sh` and `bin/find-implementation-work.sh`, for their
consumer, `bin/harness-status.sh`, for the merge floor, `bin/merge-floor.sh`, for the tracker
projection, `bin/tracker-sync.sh`, for the full-auto order check, `bin/full-auto-order.sh`, for the
plan comparison, `bin/plan-overlap.sh`, for the "Integration branches" reader,
`bin/integration-base.sh`, for the integration-branch setup command, `bin/integration-setup.sh`,
and for the forge layer, `bin/forge.sh`, `bin/forge-github.sh`
(the route to `gh` of the planning script, the implementation script, `bin/harness-status.sh` and
the doctor) and `bin/forge-gitlab.sh`: it builds
throwaway fixture directories under `mktemp`, with a stub `gh` on `PATH`, and runs the real
script(s) against each, pinning the comment-
and issue-author trust gate, plan selection, plan-binding approval provenance,
`bin/harness-status.sh`'s own degraded-run reporting, and the merge floor's checks. Part 13 runs
both discovery scripts for
real, end to end; Part 14 exercises `bin/harness-status.sh`'s own `gh` call sites and its
stop check behind a canned `build_stub_discovery`/`build_stub_stop` stand-in for both discovery
scripts — so an in-place mutant to either discovery script is reachable only through Part 13's
own `run_status` fixtures, never Part 14's. Part 16 runs a copy of `bin/merge-floor.sh` beside
canned stand-ins for its four sibling scripts (decoy copies of them on `PATH` prove it resolves
siblings from its own directory only), with a stub `git` as well as a stub `gh`, one fixture per
check (passing, failing, failing closed), the retry-once rule, and a never-mutates case; three of
its cases run real `git` instead, two against repositories holding a local branch or tag named
`origin/main`, one against a single-branch clone for the integration-branch fetch and the
foreign-commit check. Part 17
runs the real `bin/tracker-sync.sh` against a stub `gh`, `git` and `date`: the "Tracker" section's
absent and malformed tokens, the snapshot's state precedence and schema, every query site failing
closed (a stale `state.json` removed), the size cap, and that it never writes to GitHub or the
tracked tree. Part 19 runs a copy of the real `bin/full-auto-order.sh` beside copies of `bin/forge.sh`
and `bin/forge-github.sh`, with a stub `gh` that applies the script's own `--jq` filters with real
`jq` to canned documents, a stub `git` that serves the section's file from a remote-tip fixture
different from the working tree, a stub `date` and `sleep`, and a decoy `forge.sh` on `PATH`: one
fixture per reject reason, per `detail` and `site` token, per section-grammar clause and per
consume-failed reason, the retry rule, the never-mutates case and the consume mode's write order,
the section's Markdown rules (HTML comments and tilde fences never opt in, and every shape the
reader cannot be sure of fails closed as `ambiguous-markup` with its `line=`), and a real-git
single-branch clone proving that a locally written remote-tracking ref never supplies the issuer
list.
Part 18 runs the real `bin/forge.sh` against small real git repos (with `HOME` and the
global git config isolated) and an argv-recording `gh` that shows argument boundaries: the backend
choice (`HARNESS_FORGE`, the `## Forge` section's malformed tokens, the `origin` host), the exact
`gh` argument list each verb maps to, every rejected shape, and that a decoy `forge.sh` or backend
on `PATH` never runs. Part 20 runs the real `bin/forge.sh` with the GitLab backend,
`bin/forge-gitlab.sh`, against a fake `glab` that filters, pages and takes writes like the server:
the read verbs, the issue, label and merge request write verbs with their protection against quick
actions (`change update-branch` and `change merge` against a real repository with a bare origin), who
counts as trusted and the failures that fail closed, the discovery scripts, the status script, the
stop switch, the merge floor, label setup, a planning pass and the post-merge cleanup end to end,
the decision record check, contract cases that run a verb on both backends (the full-auto milestone
scope query among them, read from `skills/issue-cycle/references/full-auto.md`), and the refusals,
silence, merge request probe, write checks and open-to-merged case of the opt-in live suite,
`dev/live/gitlab-read.sh`. That suite runs against a real GitLab project the maintainer names
in the environment, never in CI; it sits under `dev/live/` because assertion 4.9 requires every
`dev/*.sh` to be a CI step. Part 21 runs a copy of `bin/plan-overlap.sh` beside canned,
call-recording stand-ins for its three siblings, with decoys on `PATH` and a stub `sleep`: the
output grammar, the declared changelog, two forms of one path, the `path=` field, every unreadable
reason, plan selection by exact url, the retry rule and the argument and backend refusals; one case
runs the real siblings in a small git repo and one on the fake GitLab. Part 22 runs a copy of
`bin/integration-base.sh` beside copies of `bin/forge.sh` and `bin/forge-github.sh`: the section's
grammar, Markdown rules and every malformed token on plain files, and on real git repos (a bare
origin and a clone) each unreadable reason, the retry rule, the symlink rule, `for-issues` and
`ready`, a local branch and a tag named `origin/main` that supply nothing, and that it changes no
file of the tree. Part 23 runs a copy of `bin/integration-setup.sh` beside copies of
`bin/integration-base.sh`, `bin/forge.sh`, `bin/forge-github.sh` and the real `bin/harness-lock.sh`,
on real git repos with a stub host CLI and `sleep`: the first and a second declaration, each refusal,
where the new entry goes and that the file keeps its bytes and mode, the create-only pushes, a run
after each failed write, no second pull request, and that the clone's tree, index and local refs
are unchanged after every call; one case runs the real scripts on the fake GitLab. The `gh` stub
validates every `--json` field list a call
sends against `gh`'s own documented field set, a family of `reject-<site>(-once)` fixture
markers pins a bounded-retry-then-fail-closed shape at each script's batch `gh` call sites (the
implementer script's `--issue <n>` prefetch is deliberately not retried, pinned by its own
fixture), `bin/tracker-sync.sh` retries none of its queries (Part 17's `reject-<site>` markers pin
a fail-closed skip on the first failure), and a stub `sleep` keeps the suite's wall clock free of the real backoff wait.
`PLANNING_TESTS_SHARD=<i>/<n>` runs every n-th matched case, starting at the i-th, so the n shards
together run each exactly once; a malformed value exits 2 before any case runs. It runs
in CI, but it is not part of `dev/selfcheck.sh` itself. It reads the repository's own
`origin` host unless `HARNESS_FORGE` is set, so run it from a checkout whose origin is on
github.com, or with `HARNESS_FORGE=github` (the mutant driver sets it for every suite run).

`dev/lock-tests.sh` is a separate negative-test harness for `bin/harness-lock.sh`, the
single-flight lock that guards against two harness cycles running concurrently in one checkout:
it builds throwaway repos (and, for the shared-lock case, a worktree-added sibling) under
`mktemp`, with `CLAUDE_PID` and (#408) `TBF_OWNER_PID` set explicitly per fixture, and runs the
real script against them. It pins the six-file lock record (`run-id`, `pid`, `host`,
`started-at`, `harness-version`, `checkout-path`), refusal against a live same- or
different-host holder, reclaiming a same-host holder whose pid is no longer alive,
`release`/`release --force` semantics, that `status` always
exits 0, that a worktree of the same checkout shares one lock, that the recorded pid follows the
precedence `--owner-pid` > `TBF_OWNER_PID` > `${CLAUDE_PID:-$PPID}` (#408), and that `acquire`
refuses outright, before creating anything, when the resolved owner's own command line names a
Codex `app-server` daemon (#408). Its `scratch-` cases run `bin/harness-scratch.sh`, the per-run
scratch root (#742), against the same kind of fixtures: the lock requirement, the marker and record,
the checks that refuse a removal (a copied checkout and a root nested in another included; the owner
check has no fixture), when a root counts as gone, the age rule, the sweep, `status`, and that a
removal follows no link. It runs in CI, but it is not part of `dev/selfcheck.sh` itself.

`dev/stop-tests.sh` is a separate negative-test harness for `bin/harness-stop.sh`, the read-only
maintainer stop switch checked before each stage and before each merge: it builds throwaway repos
under `mktemp`, each with its own small `tbin/` directory that becomes the real script's entire
`PATH` (never a fallback to the developer's or CI runner's own PATH), including a stub `gh`
carrying the same `GH_ISSUE_JSON_FIELDS` copy `dev/cleanup-tests.sh` and
`dev/planning-tests.sh` use. It pins the union semantics across the GitHub-issue and local-file
stop routes, the stdout grammar, the one-bounded-retry `gh` query, and a
`never-mutates` case (a recording `git` wrapper plus a byte-identical fixture-tree
listing) proving the script only reads the tree it checks, never writes to it. It runs in CI,
but it is not part of `dev/selfcheck.sh` itself.

`dev/mutant-driver.sh` (#359) is a checked-in mutant driver: it reads every `dev/mutants/*.json`
registry file, and for each selected record applies the recorded exact-text `{from,to}` edits
(each required to match exactly once) to a scratch copy of the record's `target` file — never the
tracked tree — then runs the record's own `suite`, name-filtered by its own `filter`, from inside
that copy, and judges the observed failing-case set against the record's `expect_fail`, which is an
upper bound (#582): a mutant passes when its failing set is non-empty and every failing case is
named in `expect_fail`. An exact match prints the plain `PASS` line, a strict subset prints it
plus a `    recorded <set>` line, and a survivor (nothing fails) or a failing case outside the
recorded set is a `FAIL` with an `    expected <set>` line. Every suite run, baseline and mutant alike,
sets `HARNESS_FORGE=github`, because the scratch copy has no `.git` for `bin/forge.sh` to read an
origin host from. A baseline run (no edits) proves each
distinct `(suite, filter)` pair is clean before any dependent
mutant is trusted; a red baseline short-circuits every mutant that depends on it. It runs mutants
through a rolling pool of concurrent jobs — a new job starts whenever a running one finishes, and
no mutant starts before its own baseline has finished — and prints results in
declared order regardless of completion order, with its own `PASS <name> <total> <set>`/
`FAIL <name> <total|-> <set|->` grammar and a `== summary: N pass, M fail ==` footer. It runs in
CI as twelve parallel shards in the `selfcheck-driver` (ubuntu) job, post-merge on
`main`, nightly, and on manual dispatch, and as eight more in its own parallel
`selfcheck-macos-driver` job (#471), weekly and on manual dispatch only; never on a pull
request. Sharding (#526): `--shard <i>/<n>` (or `MUTANT_DRIVER_SHARD=<i>/<n>`; the flag wins)
partitions whatever set the run would otherwise run — after the name filter, any skip-self (below)
and any change-based selection — by estimated cost: each `(suite, filter)` group is cut into units
whose cap is a quarter of one shard's fair share, or 2 records if that is more, the units of the
groups `dev/mutants/group-costs.txt` lists are placed first, and each unit goes to the shard whose
estimated load is lowest after taking it, so every record runs in exactly one shard; units of one
group in one shard share a baseline, and a group whose units land in different shards runs its
baseline once in each (#753). A second shard line gives the shard's baseline count and estimated
cost. A malformed spec exits 2 before any suite runs. Group costs (#768): `dev/mutants/group-costs.txt` lists the slow
groups' seconds per suite run and a default for the rest; a listed group's jobs also launch first.
It changes only placement and launch order, never which records run or their verdicts, and a
malformed or duplicate line exits 2 before any suite runs. Every run that executes a job prints one
`time <runs> <seconds> <suite> [<filter>]` line per group, which is what the file is refreshed from.
Change-based selection (#464): a post-merge ubuntu run passes
`MUTANT_DRIVER_SINCE=<the pushed range's base>` (a `--changed-from <file>` flag, reading
repo-relative changed paths from a file, is also accepted and wins over the env var), and the
driver then runs only the records whose `target`, `suite`, or registry file a changed path names,
or that a `dev/mutants/suite-deps.txt` pattern claims for that record's own suite (an unmapped
suite matches any change); a changed path under `bin/`, `hooks/`, `templates/`, `agents/`,
`skills/` or `dev/` that nothing claims, a change to the driver itself, or an unusable base (a
leading `-`, an all-zero or unknown commit, or any other git-diff failure) instead forces a full
run. Manual-dispatch runs pass no base and run every record. A scheduled run (the ubuntu nightly
and the weekly macOS one) also passes no base, but sets `MUTANT_DRIVER_SKIP_SELF=1` (#582; env
only, the value must be `1` or empty, anything else exits 2), which drops every record whose
`target` is `dev/mutant-driver.sh` — the driver's own self-mutants — and prints a `skip-self`
line; under `--changed-from` or a non-empty `MUTANT_DRIVER_SINCE`, full-run fallbacks included,
it has no effect. The self-mutants therefore run when a push's selection picks them (a driver
change forces a full run, and a change to `dev/mutant-driver-tests.sh` or to
`dev/mutants/mutant-driver-tests.json` selects them), on any push full-run fallback, on manual
dispatch, and in local runs — never in a scheduled run. A record goes red when its mutant
survives or fails a case outside its recorded set (a recorded case it no longer fails leaves it
green). Such a record turns the post-merge ubuntu run red once some push selects it, and at the
latest at the following nightly run — never silently skipped forever — except a self-mutant,
which no scheduled run includes but every push that touches its inputs (the driver, its test
suite, their registry) selects. The ubuntu shards set `MUTANT_DRIVER_JOBS=8`, more jobs than the
runner has cores, because the suites
it runs spend most of their wall clock waiting rather than computing; the macOS shards set 4,
because an oversubscribed 3-core runner stretches the hook suite's timing cases past their
budgets (#527).

`dev/mutant-driver-tests.sh` is the driver's own negative-test harness: over synthetic targets and
suites built under `mktemp`, it pins the driver's registry validation (name/target/suite/edits/
expect_fail shape, each violation exiting 2 before any suite ever runs), the exactly-once edit
match, multi-edit sequencing, multi-line edits, the preserved executable bit, that the tracked
fixture tree is never touched, that a same-named decoy earlier on `PATH` is never invoked, the
`MUTANT_DRIVER_FAULT=die:<name>`/`slow:<name>` self-tests (mirroring
`dev/selfcheck-tests.sh`'s own), the rolling pool's refill and baseline gating, change-based
selection (`--changed-from`, `MUTANT_DRIVER_SINCE`, `dev/mutants/suite-deps.txt` validation and
matching, and each full-run fallback), sharding (the partition's union and balance, the cap on a
unit and the baselines a split group costs, spec validation, its composition with selection, and its
no-op default), group costs (placement by cost, the baseline surcharge, the second shard line and
cost-file validation), the launch order of listed groups, the `time` lines, the verdict (an exact match
and a non-empty strict subset of `expect_fail` pass, the latter with its `recorded` line; a
survivor and a failing case outside `expect_fail` fail), `MUTANT_DRIVER_SKIP_SELF` (which records
the skip drops and its count line, the exit 0 when nothing is left, its composition with the
shard, its no-op when unset, empty or under change-based selection, and the value check), that a
suite run sees `HARNESS_FORGE=github` even when the driver's own environment leaves it unset, and the
CLI (`-j <n>`/`--serial`/`MUTANT_DRIVER_JOBS`/an
unknown filter). It runs in CI in both the `selfcheck-suites` and `selfcheck-macos` jobs
(neither driver job runs it) — but since `selfcheck-macos`'s job-level `if:` (#365, #581) keeps
it off pull requests and pushes entirely, a pull request or a merge runs it only via the
`selfcheck-suites` (ubuntu) job; both jobs run it nightly and on manual dispatch. It is not part of
`dev/selfcheck.sh` itself.

`dev/repeat-cases.sh` (#789) runs the test cases a change adds or edits many times in parallel, so
that a case which fails only under load is caught before it merges. With a base (`--since <ref>` or
`REPEAT_CASES_SINCE`) it compares each `dev/*-tests.sh` from the merge base to the working tree. A
case is selected when its `cases=()` row is added or edited, or when a line inside its function is
added, edited or deleted; other changed lines in a suite are counted in a note and select nothing,
and the `harness-*` self-tests are never found this way. Each selected case runs as
`bash <suite> "=<name>"`, and no new run starts past the time budget; the run count, job count and
budget are the script's own defaults (see its header). Any failed run exits 1, and a base or a
changed suite it cannot read exits 2 with nothing run. `--case <suite> <name>` repeats one case. It
is the `selfcheck-repeat` job in CI, where only a pull request passes a base. It reads each suite's
table and column-0 function definitions, so a new suite keeps that shape.

`dev/repeat-cases-tests.sh` is its negative-test harness: over fixture git repos with a synthetic
suite it pins the selection, the exit codes, the failure report, the parallel and budget behaviour
(with a stub `date`) and the refusals; its `exact-*` cases pin the `=<name>` filter of every suite,
and one case selects from copies of the real suites. It runs in CI, but it is not part of
`dev/selfcheck.sh` itself.

Per-PR history of what each suite pins — the "Since #N, X gains…" narrative — lives in
`CHANGELOG.md`'s archive, not here; each suite's own header comment and fixture/case comments
state its current mechanism instead.

This repo deliberately does **not** aim to pass `bin/check-harness.sh` — that script is the
*consumer* doctor; see the README's "Working on the harness itself" for why.

## Conventions

- **Plugin/consumer boundary**: nothing project-specific belongs in `agents/` or `skills/` —
  that content belongs in a *consumer* repo's `CLAUDE.md`/`LESSONS.md` instead. See
  `docs/reference/architecture.md`'s "Distribution".
- `bin/` is on consumers' Bash PATH **on Claude Code**; every `bin/*.sh` except a forge backend
  (`bin/forge-*.sh`, ADR 0003) needs a matching allow entry in `templates/repo-settings.json` — a
  blanket `Bash(<name>.sh:*)`, or per-verb `Bash(<name>.sh <verb words>:*)` entries for a script
  like `bin/forge.sh` that must never be granted whole (the gate's bijection assertion checks
  this, and fails a script that has both forms). On Codex,
  `bin/` is never on the shell PATH (ADR 0002 P5) — `bin/codex-setup.sh` (#408) installs a rules
  file that gates each script that reaches `gh` (through `forge.sh` or
  `harness-status.sh`) or writes `.git`, by its absolute install path instead (see `docs/reference/codex.md`; `forge.sh`
  is gated per verb, never for `change merge`, and its backends never) — except
  `bin/codex-scheduled-run.sh` (#427), which the rules file forbids outright, never gates: a
  scheduled Codex run must never be launched from inside a session; `bin/full-auto-order.sh`
  (#702), which it forbids outright too, because full auto from an order is a Claude Code route;
  and `bin/integration-setup.sh` (#761), which it forbids outright too, because a person runs it
  from a terminal — and
  `bin/harness-status.sh` and `bin/reconcile-ledger.sh`
  resolve their own sibling scripts with PATH first, falling back to their own directory (but
  `bin/harness-status.sh` never looks `bin/forge.sh` up on PATH), while
  `bin/merge-floor.sh`, `bin/plan-overlap.sh`, `bin/integration-base.sh` and
  `bin/integration-setup.sh` resolve their siblings from their own directory only, and
  `bin/find-planning-work.sh`, `bin/find-implementation-work.sh`, `bin/harness-status.sh`,
  `bin/check-harness.sh` and `bin/cleanup-after-merge.sh` run `bin/forge.sh`, which runs its
  backend, from their own directory only. Scripts
  meant only for developing this repo (not for consumers) go in `dev/` instead. `hooks/*.sh` is a
  third case: invoked by Claude Code itself (via `hooks/hooks.json`), never by the model issuing
  a Bash command, so a hook script takes no permission allow entry and stays out of the `bin/`
  bijection — see `docs/reference/safety-model.md`.
- **Gate assertions compare machine-parsed artifacts only.** An assertion may only compare two
  mechanically extracted artifacts (JSON↔JSON, script↔script, script↔JSON, filename↔frontmatter);
  no assertion may parse or pin English prose. Duplicated spec text is resolved by **deleting a
  copy**, never by pinning both — pinning makes the duplication load-bearing and permanent.
  Default: no new gate assertion. A plan may add one only when its "Testing approach" names (a)
  the specific cross-artifact drift the assertion prevents — the two artifacts that must agree —
  and (b) why no existing gate assertion or `dev/*-tests.sh` fixture already catches it; a check a
  fixture suite already exercises (such as a stdout token vocabulary the fixtures themselves
  consume) does not qualify. The maintainer's plan approval is where that justification is judged;
  this is a review-level convention, and no gate assertion checks it.
- **Follow-ups must name a user-visible failure.** A follow-up issue filed from a PR must name a
  concrete failure a user of this plugin would experience; a verifier's "Notes for the PR
  reviewer" is not a finding and does not become a follow-up by default.
- `*.sh` files are LF-only (enforced by `.gitattributes`) and must stay portable across BSD
  (macOS) and Git-Bash userlands — no GNU-only flags (`sed -i` without a suffix, `grep -P`,
  `readlink -f`, `mapfile`/`readarray`, `declare -A`). Enforced mechanically on `bin/*.sh`
  (assertion 1.4); `dev/*.sh` follows the same rule by convention, and is exercised under
  BSD/bash 3.2 by the macOS suite CI jobs (`selfcheck-macos` and its two parts; nightly and on
  dispatch, not per PR or post-merge — #365, #581), and `dev/mutant-driver.sh` by the `selfcheck-macos-driver` shards
  (weekly and on dispatch).
- **No writer piped into `grep`'s quiet mode** (a `-q`/`-c`/`-x` flag cluster containing `q`, or
  `--quiet`) in `bin/*.sh`, `dev/*.sh`, or `hooks/*.sh`: every script in these three directories
  runs `set -uo pipefail`, under which that early-exit reader can send its upstream writer
  SIGPIPE and turn a genuine match into a reported pipeline failure (#255 — proven live,
  `dev/selfcheck-tests.sh`'s own `run_case`, CI run 34268473009). Use a here-string for a
  variable-fed site, or a capture-then-test for a command-fed one, instead. Enforced mechanically
  (assertion 1.7) for exactly that shape, including scanning `dev/*.sh` (unlike 1.4/1.5/1.6, which
  are `bin/`/`hooks/`-only by design) — a different early-exit reader (`awk ... exit`, `| head -N`)
  is not caught by this assertion.
- **A fixture harness's `expect`-family helper must refuse an empty needle.** `grep -qF -- ""`
  (or `-cF`) matches every line unconditionally, so an empty needle silently makes `expect ""`
  always pass and `expect_absent ""` always fail regardless of what was captured (#262).
  `dev/doctor-tests.sh`, `dev/cleanup-tests.sh`, `dev/lock-tests.sh`, `dev/planning-tests.sh`,
  `dev/stop-tests.sh`, and `dev/repeat-cases-tests.sh` each guard every needle-taking helper with a
  `needle_required` check that fails the case instead; `dev/hook-tests.sh`'s own substring tests hand-type the literal inline, never through a
  needle-taking helper, except `expect_push_deny_exact` (#435), which takes an exact-match LINE
  needle and refuses an empty one the same way.
- The README and `docs/reference/` are part of "done": every factual claim they make about this
  repo's behavior must be checkable against the code (the verifier's Documentation changes check
  applies to docs). The README stays a user guide — short recipes that link to `docs/reference/`
  for the full rules — so a new mechanism's detail goes in the matching `docs/reference/` file.
- **Per-PR history lives in `CHANGELOG.md`, never in CLAUDE.md, a `dev/*.sh` header, or a README
  migration note.** (1) A new entry goes under `CHANGELOG.md`'s `## Unreleased` heading;
  `CHANGELOG.md` is history — not governance, not a gate target (except the `## Unreleased`
  heading line: this file's "Append-only changelog" section names it, `bin/changelog-merge.sh`
  reads it and a `dev/doctor-tests.sh` case checks it), and never updated to track later
  behaviour. (2) CLAUDE.md's Verification paragraphs describe each suite in the present tense; a
  change edits one only when it becomes false. (3) A README migration note is one line per version
  hop unless the hop has a consumer step (a grant, label, script, settings entry, baseline step,
  one-time manual action, or upgrade precondition), in which case it states the step and nothing
  else. (4) A new fixture or case comment states its mechanism — what it pins, which mutant kills
  it — never a pass/fail figure or a failing-set enumeration; a mutant migrated into
  `dev/mutants/*.json` (#359) is replaced by one `# mutant:<name> — <mechanism>` comment (gate
  assertion 4.52 cross-checks the two). A newly measured mutant goes straight into a
  `dev/mutants/*.json` record with its `# mutant:` comment, never into prose. An existing prose
  figure in `dev/*-tests.sh` (a pass total, a mutant tally, a "killed N of M") that a change would
  make stale is deleted, keeping the mechanism sentence, never recounted. (5) This is a
  review-level convention; no gate assertion checks it.
- Every `uses:` step in `.github/workflows/` is pinned to a full 40-hex commit SHA, with the
  human-readable release tag in a trailing comment — a mutable tag ref would let the action's
  owner change what CI executes with no diff visible here, and this repo's CI is the gate's own
  merge condition. The SHA pin is enforced mechanically (assertion 4.24); the trailing tag
  comment is a review-level convention, not machine-checked. `.github/dependabot.yml` is the
  weekly bump mechanism for those pins; assertion 4.25 enforces mechanically only that the file
  is present and declares an uncommented `package-ecosystem: "github-actions"` update with an
  `interval:` line — not that Dependabot actually opens a PR, and not that a bump rewrites the
  trailing tag comment.
- Release ritual: a release is planned as a `vX.Y.Z` GitHub milestone, not a label. At release
  time, bump `version` in `.claude-plugin/plugin.json`, create the matching `vX.Y.Z` annotated
  tag, retitle `CHANGELOG.md`'s `## Unreleased` heading to `## vX.Y.Z`, and put a new, empty
  `## Unreleased` heading followed by a blank line above it, all in the same commit (the declared
  section must exist when a lane is cut, or the lane's changelog conflict is held). Then close the
  milestone — see the README's "Releasing a new version".
- **Fixture comment urls in `dev/planning-tests.sh` use GitHub's real shape**,
  `https://example.invalid/<issue>#issuecomment-<id>`, never the invented `...#c<n>` form —
  a future URL-parsing change could otherwise pass the whole fixture suite against a shape no
  real GitHub comment url has and fail closed on every live run (#220), with one deliberate,
  gate-required exception (the `impl-plan-comment-id-unparseable` fixture, documented in that
  file's header comment). Assertion 4.31 enforces this mechanically for the full-url literal
  values in that one file only; it does not check the id-allocation scheme (documented in the
  file's own header comment) or a bare `#c<n>` mention in prose.

## Plan auto-approval policy

Mark, 2026-12-19: auto-approve every plan, any size (S, M or L), including plans with data or
schema impact, security-sensitive changes, and changes to CI and release configuration. This
explicitly opts schema and security work in. The harness hard floor still applies (no unanswered
BLOCKING question, not stale, no overlap, maintainer-authored issue, no `no-auto-approve` label).

## Merge autonomy policy

Mark, 2026-12-19: the cycle may merge any harness PR whose plan was approved (by Mark or the
policy above), whose verifier verdict is pass, and whose CI is green on the head commit. The
harness merge floor still applies. PRs touching `CLAUDE.md`, `.claude/`, `.github/` or an ADR
always wait for Mark, and so does any PR touching a path in "Governance paths" below. Report
every autonomous merge (PR link and one line of evidence) in the cycle summary.

A merge here changes `main` only. A release is still cut by a person.

## Governance paths

The scripts and hooks that decide whether a PR may merge, whether a cycle may run, and what an
agent may touch. A PR that changes one of them waits for Mark.

```
bin/merge-floor.sh
bin/governance-paths.sh
bin/harness-lock.sh
bin/harness-stop.sh
bin/forge.sh
bin/forge-*.sh
bin/full-auto-order.sh
bin/integration-base.sh
bin/integration-setup.sh
skills/issue-cycle/references/full-auto.md
hooks/
```

## Autonomy mode

```
mode: autonomous
kickback-budget: 2
```

Mark, 2026-12-19: on, so that a cycle updates a PR branch that fell behind `main` and merges more
than one PR in a pass. The three sections above still apply in full.

## Tracker

This repo's live tracker (see `docs/reference/tracker.md`).

```
url: https://claude.ai/artifact/DLQDGQiuNLRZ6n9ewixAba
```

## Append-only changelog

Names the changelog that full auto leaves out of its overlap comparisons and whose insertions
`bin/changelog-merge.sh` joins (see `docs/reference/claude-md-contract.md`, item 12).

```
file: CHANGELOG.md
section: ## Unreleased
```

## Post-merge CI

Names the workflow whose push run the serial merge train waits for after each merge, because pull
request checks here do not run the mutant driver; outside full auto, a red run is filed as a
`red-main` issue (see `docs/reference/claude-md-contract.md`, item 13).

```
workflow: selfcheck
wait: 15
on-red: issue
```
