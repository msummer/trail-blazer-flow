# CI and test review (January 2027)

Status: a proposal, written for issue #817. It describes commit `f48a326` as of 2027-01-01.
Nothing in it has been adopted, and it is not updated later.

The failures it counts are listed in [2027-01-ci-failures.tsv](2027-01-ci-failures.tsv). The other
data files named below were collected for this review and are not committed; the appendix says how
to collect them again.

## Summary

**Recommendation.** Keep every test. Change where and when two things run.

1. Make a failed nightly run visible, so that it gets fixed. Today the `red-main` check reads only
   push runs, and one real defect stayed red on four nights.
2. Narrow the local passes in a cycle to the suites the change touches, with CI as the full run.
3. After 1, run the change-selected mutant driver on pull requests and stop running it on pushes.
4. Do not cut documentation assertions for speed: the saving is a few seconds.
5. The nightly end-to-end cycle is Mark's decision: about 9 USD per run, 7 to 18 (estimate).

**Expected saving (estimates).** At most 534 to 1,390 seconds per pull request of the orchestrator's
local suite time, and 364 to 735 seconds of its local driver time once step 3 is done and those
local runs are dropped.
A push run ends sooner (median 45 seconds); a pull request run takes longer (median 55 seconds,
up to 203 in the six runs compared, and about 13 minutes when the whole driver has to run).

**What would stop being checked.** Before a merge, suites the change does not touch would no longer
run on macOS; the nightly run still runs them. After a merge, the mutant driver would not run on
the merged tree until the nightly run.

## The CI today

From `.github/workflows/selfcheck.yml` at `f48a326`.

| Event | What runs |
|---|---|
| Pull request | On ubuntu: the five part jobs and the `selfcheck` gate over them. `selfcheck-suites` (the gate script, doctor tests, mutant driver tests), `selfcheck-suites-2` (hook, cleanup, lock, stop and repeat-script tests), `selfcheck-gate-tests` (3 shards), `selfcheck-repeat` (repeats added or edited cases) and `selfcheck-planning` (6 shards). No driver, no macOS job. |
| Push to `main` | The same jobs (the repeat job has no base, so it runs no case), plus `selfcheck-driver` on ubuntu (12 shards), which runs the records the pushed range can affect, with full-run fallbacks. No macOS job. |
| Nightly, Monday to Saturday | The ubuntu jobs, with every driver record except the driver's own self-mutants, plus three macOS jobs: gate tests (2 shards), planning (3 shards) and the other nine commands. |
| Weekly, Sunday | The nightly set plus the macOS driver (8 shards), also without self-mutants. |
| Manual dispatch | Both platforms, the driver included, every record. |

### Where issue #817 differs from the code or the data

- "A mutant driver with 2,652 records, run in full on every push to `main`." A push run selects
  records by the pushed range. The six push runs after #813 selected 59 to 2,155 records
  (`driver-<id>.txt`, the `selected` lines).
- "Mutants for changed files also run on a pull request." The driver does not run on a pull
  request: the `selfcheck-driver` job has `if: github.event_name != 'pull_request'`. A pull request
  runs the driver's own test suite and repeats changed test cases.
- "2,652 records." That is the count at `a63b596`, printed by the driver in push run 53010044665.
  The next push run printed 2,657, and `f48a326` holds 2,702 (`jq '.mutants | length'` summed over
  `dev/mutants/*.json`).
- "The orchestrator's pass over the ten suites took 697 s on PR #815." The collected data holds no
  697-second pass. The machine-local baseline note records 528 seconds for the pass on `a63b596`,
  the merge of #815.
- "macOS copies of several jobs" is right, but they run only nightly, weekly or on dispatch.

The other statements hold: ten suites; about 2,900 cases (the baseline note's counts add to 2,884);
planning (966), hook (853) and doctor (351) are the largest by case count; and the repeat job's
default is 40 runs of each changed case (`dev/repeat-cases.sh`).

## Measurements in CI

"After #813" means a run whose job list holds `selfcheck-suites-2`: six pull request runs and six
push runs, all successful, all on 2026-12-31 (`after-813.txt`). No scheduled or dispatch run with
that layout existed at collection time, so there is **no nightly or macOS measurement after #813**.
Six runs per event are too few to show a trend.

Source for this section: `run-<id>.json` of those twelve runs. A duration is `completedAt` minus
`startedAt`, in seconds. For a sharded job or step, "slowest" takes the slowest shard of each run
and "sum" adds its shards; the median and maximum are then taken over the six runs.

### Time per job

| Job | PR slowest, median / max | PR sum, median / max | Push slowest, median / max | Push sum, median / max |
|---|---|---|---|---|
| `selfcheck-suites` | 179 / 188 | 179 / 188 | 169 / 183 | 169 / 183 |
| `selfcheck-suites-2` | 190 / 217 | 190 / 217 | 182.5 / 219 | 182.5 / 219 |
| `selfcheck-gate-tests` (3) | 195.5 / 203 | 491.5 / 560 | 199.5 / 206 | 509 / 558 |
| `selfcheck-planning` (6) | 192 / 207 | 917 / 993 | 191.5 / 211 | 947 / 1,057 |
| `selfcheck-repeat` | 27 / 108 | 27 / 108 | 5.5 / 7 | 5.5 / 7 |
| `selfcheck` (gate) | 3 / 4 | 3 / 4 | 2.5 / 5 | 2.5 / 5 |
| `selfcheck-driver` (12) | not run | not run | 253 / 411 | 1,661 / 4,083 |

### Time per suite step

| Step | PR slowest, median / max | PR sum, median / max | Push slowest, median / max | Push sum, median / max |
|---|---|---|---|---|
| `dev/selfcheck.sh` | 4 / 5 | 4 / 5 | 4 / 4 | 4 / 4 |
| `dev/selfcheck-tests.sh` | 192 / 196 | 480 / 540 | 195 / 201 | 495 / 546 |
| `dev/doctor-tests.sh` | 121.5 / 127 | 121.5 / 127 | 113 / 125 | 113 / 125 |
| `dev/hook-tests.sh` | 108 / 120 | 108 / 120 | 101.5 / 121 | 101.5 / 121 |
| `dev/cleanup-tests.sh` | 17.5 / 19 | 17.5 / 19 | 16 / 20 | 16 / 20 |
| `dev/planning-tests.sh` | 188.5 / 203 | 888 / 964 | 188.5 / 208 | 916 / 1,028 |
| `dev/lock-tests.sh` | 46 / 53 | 46 / 53 | 44 / 53 | 44 / 53 |
| `dev/stop-tests.sh` | 3 / 3 | 3 / 3 | 2.5 / 3 | 2.5 / 3 |
| `dev/mutant-driver-tests.sh` | 50 / 51 | 50 / 51 | 48 / 50 | 48 / 50 |
| `dev/repeat-cases-tests.sh` | 15.5 / 18 | 15.5 / 18 | 14.5 / 19 | 14.5 / 19 |
| `dev/repeat-cases.sh` | 21 / 103 | 21 / 103 | 0 / 1 | 0 / 1 |
| `dev/mutant-driver.sh` | not run | not run | 248 / 405 | 1,591.5 / 4,019 |

### Whole runs

| Figure, over six runs, median / max | Pull request | Push |
|---|---|---|
| Wall time: the slowest job of each run | 205 / 217 | 254 / 411 |
| First job start to last job end | 214.5 / 231 | 264.5 / 411 |
| Billed runner minutes (each job rounded up) | 37 / 41 | 69.5 / 111 |

## Measurements locally

The time spent on local suite and driver runs while pull requests #818, #819 and #820 were built.
Source: `local-runs.tsv` (start and length of each shell call that named a suite, the gate, the
driver or a wrapper around them). Rows of 2 seconds or less are treated as reads or edits of those
files, not runs: 28 of the 86 rows, 20 seconds in all. "Summed" adds the 58 remaining rows;
"elapsed" counts overlapping time once. All figures are seconds. These calls ran on one machine
that was also doing other work, so they are not comparable with the CI times.

| PR | Role | Summed | Elapsed | Of which calls naming the driver, elapsed |
|---|---|---|---|---|
| #818 | implementer | 990 | 983 | 875 |
| #818 | verifier | 1,084 | 489 | 363 |
| #818 | orchestrator | 2,139 | 2,119 | 735 |
| #818 | **total** | **4,213** | **3,153** | 1,973 |
| #819 | implementer | 1,498 | 976 | 489 |
| #819 | verifier | 711 | 386 | 63 |
| #819 | orchestrator | 1,853 | 1,630 | 364 |
| #819 | **total** | **4,062** | **2,593** | 916 |
| #820 | implementer | 38 | 34 | 0 |
| #820 | verifier | 119 | 119 | 0 |
| #820 | orchestrator | 1,827 | 1,177 | 644 |
| #820 | **total** | **1,984** | **1,212** | 644 |

A total's elapsed time is the union across roles, so it can be less than the sum of the roles.
#820 changed Markdown only.

## What has caught a real defect

### How this was counted

- Window: runs of the `selfcheck` workflow created from 2026-10-01 to 2026-12-31T23:14:28Z.
- 511 runs were listed (`runs.json`): 214 pull request, 182 push, 91 scheduled, 24 dispatch.
  182 pull requests were merged in the window (`prs.json`).
- 70 runs were viewed job by job (`view-list.txt`): every run that did not succeed or had a second
  attempt, and every run from 2026-12-31 on.
- 46 run attempts did not succeed (`fixes.tsv`).
- For 18 of them GitHub returned no failed-step log. All their jobs that did not pass were
  cancelled, so they are counted as infrastructure. No log command exited with an error.
- One row per failing case, or per failed job with no named case, per attempt: 94 rows.

Each row has one class, the first rule that matches:

1. **infrastructure**: the job ended with no failing case named.
2. **flaky**: the same case passed on the same commit in another attempt or run, or the fix changed
   only tests and its issue or pull request names timing, load or a race.
3. **real**: the case passed again only after a change outside the tests. A change to both product
   and test counts as real.
4. **stale-test**: the case passed again after a change to a test or mutant record only.
5. **unclear**: none of these can be shown.

Choices made where those rules leave room:

- A test-only change to a case whose own text calls it a timing pin counts as naming timing.
- "Passed on the same commit" means in the same job on the same platform. A green ubuntu run says
  nothing about a macOS failure.
- A mutant record that failed because one extra case failed, beside all the cases it expects, is
  flaky when the unmutated baseline in the same job passed that case on the same commit.
- A failed baseline is one row per failing case. The records it blocks (`reason baseline-red`) are
  not rows; the evidence column gives their number.
- A record whose edit matched no text is stale-test: the record was out of step with the code.
- The `selfcheck` gate job that failed only because a part failed is not a row (run 52858516757).
- `fixes.tsv` finds the next green run per run, not per job. A green run cited as a pass is taken
  to have run the job under the workflow of its date; most such runs were not viewed job by job.

### The count

"Never failed" means no row of the data file puts a failing case of that suite or job in this line.

| Line | Real | Stale test | Flaky | Infrastructure | Unclear | Never failed |
|---|---|---|---|---|---|---|
| `dev/selfcheck.sh` | 0 | 0 | 0 | 0 | 0 | yes |
| `dev/selfcheck-tests.sh` | 0 | 0 | 0 | 0 | 0 | yes |
| `dev/doctor-tests.sh` | 0 | 0 | 0 | 0 | 0 | yes |
| `dev/hook-tests.sh` | 1 | 0 | 1 | 0 | 0 | no |
| `dev/cleanup-tests.sh` | 0 | 0 | 0 | 0 | 0 | yes |
| `dev/planning-tests.sh` | 0 | 1 | 0 | 0 | 2 | no |
| `dev/lock-tests.sh` | 0 | 0 | 0 | 0 | 0 | yes |
| `dev/stop-tests.sh` | 0 | 0 | 0 | 0 | 0 | yes |
| `dev/mutant-driver-tests.sh` | 0 | 0 | 0 | 0 | 0 | yes |
| `dev/repeat-cases-tests.sh` | 0 | 0 | 1 | 0 | 0 | no |
| Mutant driver (both platforms) | 0 | 3 | 42 | 20 | 0 | no |
| Repeat job | 0 | 0 | 0 | 0 | 0 | yes |
| macOS suite jobs | 4 | 0 | 2 | 4 | 1 | no |
| Job cancelled, no suite named | 0 | 0 | 0 | 12 | 0 | no |
| **All (94 rows)** | **5** | **4** | **46** | **36** | **3** | |

The suite lines hold ubuntu suite jobs only. Every driver job row is in the driver line and every
macOS suite job row in the macOS line, so each data row is counted once. The seven macOS rows that
name a case are planning (4 real) and hook (2 flaky, 1 unclear).

### What the rows say

- **The five real rows are two defects.** One is a hook case that failed on a pull request's
  unfinished work (run 38489034593). The other is a locale defect that only macOS shows: the nightly
  run failed on four nights (runs 44119899851, 44337366518, 44557483189 and 44762680769) before
  #669 fixed it.
- **No mutant record caught a real regression in CI.** The driver's rows are flaky, stale-test or
  cancellations.
- **A flaky class can still be a product defect.** `plan-overlap-internal` failed at random in the
  push-run driver (six rows, runs 52555991272 and 52566591056), and #787 then fixed a race in
  `bin/plan-overlap.sh`. A repeat-script case (run 52858516757) failed on a race whose cause
  `CHANGELOG.md` later names again for `bin/harness-lock.sh` (#807, #809).
- **38 of the 46 flaky rows are timing or time-budget cases of the hook suite**, from runs of
  2026-10-05 to 2026-10-14. No hook case is classed flaky in a later run.
- **31 of the 36 infrastructure rows ran about 15, 25 or 35 minutes** (within 25 seconds), which
  matches a job time limit. That is an inference from the lengths.

### What this count cannot show

A failure that a local run catches before a push never reaches CI, and the local data records no
pass or fail. So "never failed in CI" does not mean "never catches anything", and no line above is
a reason by itself to remove a suite. Rows also reflect CI as it was on each date: jobs, shards and
time limits changed during the window.

## Option 1: run the full driver nightly only

**What exists already.** The nightly ubuntu run already runs every record except those whose target
is `dev/mutant-driver.sh` (91 of 2,702 in `dev/mutants/*.json`). What is missing is a consequence: the `red-main` check
polls `--event push` runs of one commit, and `forge.sh ci runs` refuses any other event. So a failed
nightly run is not seen.

The idea is three separate changes:

| Change | Effect | Cost or risk |
|---|---|---|
| Drop the driver from push runs | Push runs end sooner and use fewer minutes. | The merged tree is not mutation-tested until the nightly run. |
| Run the change-selected driver on pull requests | A dead or stale record shows before the merge. | Pull request runs take longer. A skipped job turns the `selfcheck` gate red, so this cannot simply be added to the gate's `needs:`; it needs its own job that pushes also satisfy. |
| File an issue when the nightly run is red | The blind spot closes. | It would also fire on flaky and cancelled runs. |

The figures below use the driver job times of the six push runs as a stand-in for the pull request
cost, because the selection rule would be the same. Each pull request run is paired with the push
run of its merge (`run-<id>.json`). All are estimates.

- **Pull request wait:** median +55 seconds, from 0 to +203. Formula: the larger of the pull
  request run's slowest job and the paired push run's slowest driver job, minus the former.
- **Push-run wait:** median -44.5 seconds, from 0 to -208. Formula: the push run's slowest job
  without the driver, minus its slowest job with it.
- **Local time per PR:** no change by itself. It makes the local driver runs droppable (option 2):
  the orchestrator's were 364 to 735 seconds elapsed.
- **Runner minutes:** about +6 per merged pull request. Formula: (214 / 182 - 1) x 33, where 33 is
  the median billed driver minutes of the six push runs and 214 / 182 is pull request runs per
  merged pull request in the window. Nightly minutes do not change. At the list price in option 4
  (0.006 USD per minute) that is under 0.04 USD, possibly zero for this public repository.
- **What stops being checked:** the driver on the merged tree right after a merge; the merge
  train's post-merge watch no longer sees driver results. Self-mutants would still run on a pull
  request that changes the driver or its tests, and on dispatch.
- **Size:** M for the two driver changes: `.github/workflows/selfcheck.yml`, the job list of
  assertion 4.9, `CLAUDE.md` and the architecture page. These touch no path in "Governance paths",
  but `.github/` and `CLAUDE.md` wait for Mark. Filing the nightly issue the recommended way is a
  further M, and changes `bin/forge.sh` and likely `bin/forge-gitlab.sh`, both governance paths.

A change to the driver, or to a watched path nothing claims, forces a full run. The last full
nightly run before #813 (`run-52981401104.json`, eight ubuntu shards) took 1,417 seconds in its slowest
shard and 9,619 seconds across shards. On twelve shards that is about 800 seconds if they split
evenly (estimate), so such a pull request would wait about 13 minutes.

**"Post-merge CI" `wait:`.** `wait: 15` is a ceiling of 15 polls, one a minute. Without the driver
the slowest job of the six push runs would have taken at most 219 seconds (411 with it), so the
watch could end up to about three polls sooner and `wait:` needs no change.

**Failures this cut would have missed or caught later** (push-run driver rows):

- Runs 38739572572 and 38745132229 (a stale record): the pull request that caused it changed
  `hooks/`, so a driver on the pull request would likely have shown it before the merge
  (inference).
- Runs 52555991272 and 52566591056 (the random plan-overlap failure): a pull request run might have
  shown it or not; at the latest the nightly run would, up to a day later.
- The cancelled push-run driver jobs would appear on pull request runs instead.

### Ways to file the issue

| Way | What it needs | Weakness |
|---|---|---|
| A workflow step creates the issue | `issues: write` on that job (the workflow has `contents: read` only) | The issue's author is a bot. Only an `OWNER`, `MEMBER` or `COLLABORATOR` issue holds other merges, and what GitHub reports for this bot was not checked. |
| The same step with a maintainer's token | A long-lived write credential stored in CI | A new secret to protect. |
| The cycle reads the nightly run (recommended) | `forge.sh ci runs` to accept a scheduled event, and the `red-main` rules to read it | Acts only when a cycle runs. Changes `bin/forge.sh` and likely `bin/forge-gitlab.sh`, both governance paths. |

In the window 12 scheduled attempts failed (the `schedule` rows of the data file): four held the
real defect, four held a flaky row and four were cancellations only. A `red-main` issue holds every
other merge, so whichever way is chosen should rerun the failed jobs once before filing, or file
without the hold.

## Option 2: limit local runs to what the change touches

Local runs are ordered in three places: the "Iterate narrow, finish full" paragraph of
`CLAUDE.md` (the full set once before reporting done, and on a Mac also under `PATH=/bin`), step 2d
of `skills/issue-implementer/SKILL.md` (the orchestrator re-runs the project's verification
commands), and the verifier's probe rules (`agents/verifier.md`), which already run a targeted
subset. The change belongs in this repo's `CLAUDE.md`, because the skill and agent files also serve
consumer repositories and take their commands from `CLAUDE.md`.

**The main thing lost** is macOS coverage before a merge: pull request CI runs on ubuntu only, and
`CLAUDE.md` justifies that with the local run under bash 3.2. The machine-local
`.claude/BASELINE.md` records a maintainer decision to run locally on the default `PATH` only, which
disagrees with that paragraph. Either way a local run on a Mac uses the macOS tools.

- **Pull request wait:** no change.
- **Push-run wait:** no change.
- **Local time per PR (estimate):** saving = the orchestrator's local suite time minus the time of
  the touched suites. Its upper bound, elapsed without calls naming the driver, was 1,390, 1,266
  and 534 seconds for #818, #819 and #820; the implementers' was 115, 487 and 34. The time of the
  touched suites was not measured locally.
- **Runner minutes:** no change.
- **What stops being checked:** untouched suites before the push, on macOS. All ten suites still
  run on ubuntu in the pull request, and on macOS nightly.
- **Size:** S. `CLAUDE.md` only, which waits for Mark. No governance path.

**Failures this cut would have missed or caught later:** none can be attributed. The data file
holds only failures that reached CI. The one macOS-only defect in it was found by the nightly run,
which this cut does not change.

## Option 3: reduce assertions that only repeat the docs

`dev/selfcheck.sh` prints 83 assertions. Each is in exactly one group here, by what it reads.

| Group | Count | Assertions |
|---|---|---|
| 1. Scripts, JSON, manifests and CI files only | 46 | 1.1, 1.2, 1.4 to 1.10, 2.1 to 2.7, 4.6, 4.9, 4.11, 4.24, 4.25, 4.26, 4.29, 4.31, 4.32, 4.35, 4.38, 4.40, 4.41, 4.42, 4.45, 4.46, 4.51, 4.52, 5.1 to 5.6, 5.8, 5.9, 5.13 to 5.16 |
| 2. Also reads skill or agent text, and no README or docs | 32 | 1.11, 3.1, 3.4, 3.7, 4.1, 4.2, 4.5, 4.13 to 4.16, 4.18, 4.19, 4.20, 4.21, 4.23, 4.27, 4.30, 4.33, 4.34, 4.36, 4.37, 4.39, 4.44, 4.48, 4.49, 4.50, 4.53, 4.54, 5.7, 5.11, 5.12 |
| 3. Reads `README.md` | 5 | 4.7, 4.8, 4.17, 4.22, 4.47 |

No assertion reads a file under `docs/`. Group 2 is behaviour, not documentation: an agent executes
that text, so a marker or command that drifts breaks a run. Cuts are considered in group 3 only.

| Assertion | What the README part checks | If cut | Recommendation |
|---|---|---|---|
| 4.7 | Every skill's folder name appears in the README | No replacement; nothing breaks at run time | Could go |
| 4.8 | Six policy section titles (the README half; the `harness-setup` half stays) | No replacement; a user copies these titles | Keep |
| 4.17 | The multi-PR marker (the script and skill halves stay) | No replacement; a user copies it | Keep |
| 4.22 | The "Post-merge verification" title, against the merge skill | No replacement; a mistyped title makes a guard silently inert | Keep |
| 4.47 | The orphan-notice marker, against the script | No replacement | Keep |

Tied to group 3: three `dev/selfcheck-tests.sh` cases (`4.17`, `4.22`, `4.47`) and no mutant record.
Tied to 4.7, the only cut that looks safe: no case and no record.

The figures below are for cutting all of group 3, as estimates.

- **Pull request wait:** about 2 seconds less. Formula: 3 cases x (480 / 259) seconds per gate-test
  case, spread over three shards. The whole `dev/selfcheck.sh` step is 4 seconds.
- **Push-run wait:** about 2 seconds less, by the same formula.
- **Local time per PR:** about 6 seconds less per full pass, by the same formula.
- **Runner minutes:** about 0.1 less per run.
- **What stops being checked:** the five README checks in the table above.
- **Size:** S. `dev/selfcheck.sh` and `dev/selfcheck-tests.sh`. No governance path.

**Failures this cut would have missed or caught later:** none. No row names `dev/selfcheck.sh` or
`dev/selfcheck-tests.sh`.

**Recommendation:** no follow-up. The saving does not pay for the change.

## Option 4: a nightly end-to-end cycle

Every automated test today runs scripts. None runs an agent following the skills, so a skill text
that an agent misreads is found by a person. For example, #681, a headless cycle that did not reach
its closing step, is in no row of the data file.

**What a run does**, from Step C of `dev/live/gitlab-end-to-end.md`, changed to GitHub:

1. Once, by hand: a sandbox repository with one test and a workflow that runs it on pull requests;
   the doctor at `0 fail`; merge denies lifted there.
2. Each night: open one small issue, start the cycle with this repo's `main` as the plugin, and run
   it again if the pull request is not merged yet.
3. Check the end state with a script: one new commit on the default branch, the issue closed as
   completed with no `pr-open` label, the `claude/` branch gone, and no permission prompt.

**Human approvals** are replaced by the sandbox's own `CLAUDE.md`: a "Plan auto-approval policy"
and a "Merge autonomy policy". The issue must still come from a trusted author.

**Secrets:** a model API key, and a token limited to the sandbox repository with write access to
contents, issues and pull requests. Running the job from the sandbox keeps both out of this repo.

**What a failure means.** Model output varies, so one red night is a signal, not a verdict. Judge
only the mechanical end state, rerun once, and have a person read two reds in a row. It should not
gate merges or file a `red-main` issue.

**Cost per run (estimate).** The token counts of the three measured cycle sessions (`tokens.tsv`),
each message counted once:

| Session | Input | Cache write | Cache read | Output | USD, 5-minute writes | USD, 1-hour writes |
|---|---|---|---|---|---|---|
| built #820 (orchestrator and three agents; Markdown-only issue) | 112 | 624,039 | 7,365,698 | 83,934 | 6.81 | 9.01 |
| built #818 (orchestrator and five agents, two of them plans for other issues) | 190 | 1,232,411 | 15,561,183 | 181,316 | 13.51 | 17.66 |
| built #819 (orchestrator and six agent runs, one a plan for another issue) | 218 | 1,464,087 | 17,937,225 | 205,990 | 14.11 | 18.44 |

Formula, per model: tokens of each kind times its price. Prices are list prices in USD per million
tokens, from <https://platform.claude.com/docs/en/about-claude/pricing>, read 2027-01-01
(input / 5-minute write / 1-hour write / cache read / output): Fable 5.2, the orchestrator,
8 / 10 / 16 / 0.20 / 40; Opus 5.6, planner and verifier, 4 / 5 / 8 / 0.20 / 20; Sonnet 5.6,
implementer, 2 / 2.50 / 4 / 0.10 / 10. UNVERIFIED: the page shows model names, not API ids, so the
mapping of `claude-fable-5-2`, `claude-opus-5-6` and `claude-sonnet-5-6` to these rows rests on the
names alone. The data does not split cache writes by lifetime, hence both columns.

- **Low:** 6.81 USD. **Expected:** about 9 USD (the smallest session at the higher write price; a
  sandbox issue should be no larger). **High:** 18.44 USD.
- At 30 runs a month: about 204 to 553 USD, 270 at the expected figure.

- **Pull request wait:** no change.
- **Push-run wait:** no change.
- **Local time per PR:** no change.
- **Runner minutes:** one more job a night; its length was not measured. List price is 0.006 USD
  per Linux minute
  (<https://docs.github.com/en/billing/reference/actions-runner-pricing>, read 2027-01-01).
  UNVERIFIED: that standard runners are free for a public repository.
- **What stops being checked:** nothing; it adds a check.
- **Size:** L (a repository, a workflow, two secrets and an end-state script). `.github/` if the job
  lives in this repo, which waits for Mark.

**Failures this would have missed or caught later:** none, since it cuts nothing.

**Switching it on is Mark's decision.** This work creates no workflow, secret or repository.

## What stays, and why

The starting assumption was that the merge floor, hook and lock tests and their mutant records
stay. Against the data:

| Tests | Records today | What the data shows | Verdict |
|---|---|---|---|
| Merge floor (in the planning and doctor suites) | 52 records target `bin/merge-floor.sh` | No row names a merge floor case. | Stay. It decides what merges, so a silent regression is the expensive kind. |
| Hook tests | 382 records use the suite | One real row; most of the flaky rows, all old. | Stay. The data argues against timing cases that depend on host speed, not against the suite; no later hook row is flaky. |
| Lock tests | 164 records use the suite | No row. | Stay. `bin/harness-lock.sh` had a defect (#809) that no lock row shows, so green history is not proof. |

No other suite is proposed for removal: a suite with no row has not been shown to catch nothing.
Record counts are from `dev/mutants/*.json` at `f48a326`.

## Recommended order

Follow-up issues to file once Mark has read this. **None has been filed.**

1. **The cycle notices a failed nightly run.** Read the newest scheduled run beside the push run,
   rerun failed jobs once, and file the `red-main` issue if still red.
   Size M. Depends on: nothing. Touches `bin/forge.sh` and likely `bin/forge-gitlab.sh`
   (governance paths). If not done: a red nightly run goes unread, as on the four nights of the
   locale defect.
2. **Narrow the local passes in a cycle.** State in `CLAUDE.md` which suites a change must run
   locally, with CI as the full run, and settle the bash 3.2 question in the same change.
   Size S. Depends on: nothing. Waits for Mark (`CLAUDE.md`). If not done: the orchestrator keeps
   spending 519 to 734 seconds per pull request on its longest ten-suite call alone.
3. **Run the change-selected driver on pull requests, not on pushes.** Add the job with the pull
   request's base, keep the gate green on both events, and drop the push-run selection.
   Size M. Depends on: 1. Waits for Mark (`.github/`, `CLAUDE.md`). If not done: stale records
   show only after the merge, and local driver runs stay necessary.
4. **A nightly end-to-end cycle, if Mark wants to pay for it.** Sandbox repository, workflow,
   end-state script. Size L. Depends on: Mark's decision. If not done: a skill change that an agent
   misreads is found by a user.

## Appendix: how the data was collected

All commands are read-only and ran from the repository checkout on 2027-01-01. GitHub deletes run
logs after its retention period, so a later collection may read fewer of them.

| File | Command or method |
|---|---|
| `runs.json` | `gh run list --workflow selfcheck --created ">=2026-10-01" --limit 1000 --json databaseId,attempt,event,headBranch,headSha,status,conclusion,createdAt,startedAt,updatedAt,url` |
| `view-list.txt` | From `runs.json`: conclusion not `success`, or attempt above 1, or created on or after 2026-12-31 |
| `run-<id>.json` | `gh run view <id> --json databaseId,attempt,event,headSha,headBranch,conclusion,createdAt,updatedAt,jobs`; earlier attempts with `--attempt <k>` |
| `log-<id>-<k>.txt` | `gh run view <id> --log-failed` (what `forge.sh ci run-log <id>` runs), and `gh run view <id> --attempt <k> --log-failed` |
| `after-813.txt` | The viewed runs whose job list holds `selfcheck-suites-2` |
| `driver-<id>.txt` | `gh run view <id> --log` for the push runs after #813, keeping the driver's selection, shard, summary and `time` lines |
| `prs.json` | `forge.sh change list --state merged --limit 500 --json number,title,mergedAt,headRefName,headRefOid,mergeCommit`, kept from 2026-10-01 |
| `fixes.tsv` | One row per attempt that did not succeed, with the next green run: the same commit first, then the same branch. For differing commits, `gh api "repos/msummer/trail-blazer-flow/compare/<failed sha>...<passing sha>" --jq '.files[].filename'` |
| `local-runs.tsv` | From the session records of the three cycle runs: each shell call naming a suite, the gate, the repeat script, the driver or a wrapper; times and script names only |
| `tokens.tsv` | From the same records: token counts per pull request, role and model, each message id once |
| `prices.md` | The two price pages named in option 4, and `gh repo view --json visibility` |
| `BASELINE.md` | A copy of the machine-local `.claude/BASELINE.md` |

Filters used on the logs: suite failures are `FAIL <case> —` lines; driver failures are
`FAIL <record>` and `FAIL baseline:<suite>:<filter>` lines with their `expected` or `reason` line.
The class rules and choices are under "How this was counted".
