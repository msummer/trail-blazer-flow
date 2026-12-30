# Worktree-parallel mode (optional)

This file is the full worktree-parallel dispatch procedure for the issue-implementer skill.
Eligibility for this mode is decided in `SKILL.md`, not here — read this file only after
`SKILL.md` has told you to enter the mode. Every budget, vocabulary, and contract this file
references (the retry ladder, the WIP checkpoint vocabulary, the resume cap, the kickback limit)
is defined in `SKILL.md`'s "Resilient dispatch" and is unchanged by the fan-out.

**Concurrency bound: at most 4 implementer dispatches in flight at once.** Two to four
small/medium disjoint issues is the sweet spot; a fifth eligible issue waits for a free slot
rather than widening the fan-out — beyond 4, queue depth beats fan-out. Only implementer
dispatches fan out. The mechanical checks, the verifier dispatch, the commit/push/PR sequence
and the blocked path all stay **serialized**, one worktree at a time: they share the main
checkout's toolchain (the issue-implementer skill's step 2d) and your own git/`forge.sh` hands. All of
a swarm's worktrees share the single lock `SKILL.md`'s step 0 acquired for the main checkout
(`harness-lock.sh` resolves the same `<git-common-dir>` from any worktree) — one run is one
holder, acquired once before the fan-out and released once after it, never per worktree.

## Supervisor loop

There is no separate coordinator process — **you are the supervisor**. Keep a **worktree table**
in context for the life of the swarm, one row per issue: issue number, worktree path, branch,
current stage (`implementer` → `checks` → `verifier` → `pr` → `ci` → terminal), dispatch attempt
`k`, kickbacks used (of the budget), resume relaunches used (of 2), last WIP SHA, and whether a dispatch
is in flight. Every budget in the issue-implementer skill's "Resilient dispatch" is **per
issue**: a ladder retry or a resume relaunch in one worktree never consumes another's.

Work in **batch-synchronous rounds.** A round is: launch every currently-launchable dispatch as
one batch of foreground calls in one message (the issue-implementer skill's "Foreground
dispatch"; never exceeding the concurrency bound in flight), which returns when its last dispatch
returns, then take the returned reports **one at a time**, carrying that worktree's serial work
(Swarm procedure step e, below) through to its PR or its blocked commit before picking up the
next report. No dispatch is in flight while you do that serial work, and the turn never ends
with one running. Whatever the round produces — kickbacks, resume relaunches, ladder retries,
newly freed slots — becomes the next round's batch.

**Stop check before every new launch.** Before any round that would start an issue not yet started
(the first batch included), run `SKILL.md` step 2's per-issue stop check (`harness-stop.sh`) once,
ahead of that issue's step b; one check covers the whole batch. A round of only relaunches,
kickbacks, ladder retries, resume relaunches or CI-fix re-dispatches into existing worktrees needs
none. On stop, take step 2's stop path with "the issue currently in flight" read as every worktree
already launched: launch no further new issue for the rest of the run, never re-check to resume,
and let each launched worktree finish under the rules below until it is terminal (step f). Exit
codes follow the `issue-cycle` skill's *Stop switch* section (stop, `unknown` and an undocumented
exit all stop; exit 2 or a missing command reports loudly and keeps going).

Three rules keep one sick worktree from stalling the swarm:

- **Checkpoint in the worktree before every re-dispatch into it** — ladder retry, resume
  relaunch, or kickback. For a death that is `git -C <worktree> add -A && git -C <worktree>
  commit -m "wip: implementer died (#<n>)"` (skip if nothing changed); otherwise the
  stage-appropriate message from the issue-implementer skill's "WIP checkpoint vocabulary".
  This is the one place the swarm does *more* than sequential mode, deliberately. The commit is
  a no-op when nothing changed, so the vocabulary and the classification rule are untouched.
- **Backoff waits go last.** Run the ladder's `sleep` for a dead worktree only after every other
  worktree's ready work in that round is drained — a 240s wait must never be why another
  worktree's PR is late.
- **Defer the CI watch.** `forge.sh change checks --branch <branch> --watch --commit <sha>` blocks
  for as long as CI takes (`<sha>` is the literal output of `git -C <worktree> rev-parse HEAD`,
  taken after that worktree's push); run inline it
  would serialize the whole swarm behind one repo's slowest check. Open the PR, record the watch
  as pending, and drain the pending watches one at a time once no implementer dispatch is in
  flight (the round's batch has returned and its reports are handled) — each with its single bounded CI-fix attempt exactly per the issue-implementer skill's
  step 2e, re-dispatching the implementer into that issue's worktree. A worktree stays alive
  until its watch is drained.

**Relaunch is always into the same worktree on the same branch.** Never recreate the worktree,
never re-cut the branch, never `git worktree add -b` twice for one issue: after step b (below)
the branch exists and already carries the work, so a resumed dispatch is exactly the
issue-implementer skill's step 2c's relaunch with `-C <worktree>` in front of the git commands.

**Every worktree reaches a terminal state before the swarm ends** — PR open with a CI outcome
recorded, `impl-blocked` via the issue-implementer skill's step 2f, a stage escalated as failed
after the ladder, or held on an unknown approval-binding verdict per the issue-implementer
skill's step 2e (#219, a `wip: checkpoint binding-recheck` commit with `plan-approved` untouched,
not a stage failure) — each clears `building` (step f below), and every one leaves a status line
and a ledger record. Exhausting the
ladder or the resume cap in one worktree routes that issue to the blocked path and leaves the
rest of the swarm running; it never ends the swarm. A worktree you launched and never accounted
for is exactly the failure this loop exists to prevent.

**Ledger and status lines are unchanged by the fan-out.** One worktree = one issue = one ledger
row: each dispatch's status line is its record, with the same `stage`/`outcome`/`retries`
vocabulary, and you emit the line yourself for any worktree stage that died with no usable
report. Records land out of issue order as completions interleave — harmless:
`reconcile-ledger.sh` sorts by issue and keeps the last record per issue+stage, so a swarm run
reconciles exactly like a sequential one. The run journal is unchanged too: journal calls run from
the main checkout with the run's own id, and `harness-lock.sh` resolves the shared common dir
from any worktree.

## Swarm procedure

**Scratch root (#742):** every lane shares the run's one root, and each dispatch makes its own
folder under it. Lane worktrees are not scratch copies: they stay siblings of the repo.

a. **Stale worktrees are already swept.** The issue-implementer skill's step 0 pre-flight does
   it once per run, before any issue work and in both modes — nothing to repeat here. If a
   straggler survives it, step b's last bullet (below) routes back to that rule.

b. **Create one worktree per issue** (siblings of the repo, never nested inside it), a queued
   issue's only when it takes a slot, after the round's stop check. The branch
   may already exist — resume-not-restart makes leftover wip branches routine — so classify
   before you create:
```bash
git branch --list "claude/<number>-*"      # this issue's existing branch, if any
```
   - **No such branch** → create branch and worktree together:
```bash
git worktree add "../<repo-dirname>-wt-<number>" -b "claude/<number>-<slug>" <default-branch>
```
   - **A `claude/<number>-*` branch exists** → work with its **actual** name (never a freshly
     built slug — the issue title may have changed since), and decide by what is on it
     (`git log <default-branch>..<branch> --format=%s`) using the classification rule from the
     issue-implementer skill's "Resilient dispatch". Same three cases as its step 2b, same
     rules, different plumbing:
     - **Reset fresh** (blocked attempt) → `git branch -D <branch>`, then the `-b` form above.
       Carry the blocked attempt's findings from the issue's comments into the dispatch, as in
       step 2b.
     - **Resume** → attach the existing branch — no `-b`, no base argument — so the worktree
       checks out that branch at its own tip:
```bash
git worktree add "../<repo-dirname>-wt-<number>" "<branch>"
```
       Never reset it onto the default branch. Capture the WIP SHA (`git -C <worktree> rev-parse
       HEAD`), build the resume brief per "Resilient dispatch", and carry the issue's
       prior-attempt comments into the dispatch alongside it — same as step 2b.
     - **Any non-wip commit** → a Durable escalation, stage `2b`, exactly as step 2b's own
       procedure: reason `branch-has-open-pr` if an open PR exists, otherwise
       `branch-has-committed-work`.
   - **`git worktree add` refuses because the branch is already checked out in another
     worktree** → the issue-implementer skill's step 0 sweep missed one whose directory still
     exists. Re-read `git worktree list --porcelain`, apply that sweep's rule to that path, and
     retry. If it instead refuses because the *path* exists but is not registered, stop and tell
     the human — never delete a directory to clear the way (`rm -rf` is deny-listed, and for
     good reason).

c. **Dispatch the implementers as one batch** (up to the concurrency bound), as foreground
   calls in one message (the issue-implementer skill's "Foreground dispatch"); they run
   concurrently. Each prompt is exactly as in the issue-implementer skill's step 2c —
   including the dispatch attempt number, and the resume brief plus verbatim relaunch
   instruction wherever step b resumed a branch — PLUS: *"Work EXCLUSIVELY inside <absolute
   worktree path>. Every file you read, write, or edit and every command you run must use that
   path — never the main repository checkout."* A dispatch that fails is retried per the
   issue-implementer skill's "Resilient dispatch" ladder, same as step 2c. Include the worktree
   path when stating verification commands. On Windows, write every path you embed in a prompt
   or command with **forward slashes** (`C:/Users/...` or `/c/Users/...`) — commands run under
   Git Bash, where backslash paths get mangled by quoting. Also name the sibling issues'
   affected files as explicitly out of scope ("issues <n>, <m> are being implemented
   concurrently — do NOT touch <their files>") so a subagent that discovers adjacent work
   doesn't drift into a concurrent issue's territory. Leave out of that list the one changelog
   file a full-auto run exempted from its overlap test (`issue-cycle`'s `references/full-auto.md`):
   each lane adds its own bullet there, and the changelog route settles the merge. Before that issue's step b the round's
   stop check has run (Supervisor loop above); immediately before each issue's first
   dispatch in the batch (never a relaunch or kickback), `forge.sh issue label-add <number>
   building` — best effort, per the skill's "Labels involved".

d. **Dependency caveat (critical):** ignored files don't exist in a fresh worktree — virtualenvs,
   `node_modules`, `.env`. Tell each subagent how to verify without reinstalling: e.g. for a
   Python project, run the MAIN checkout's venv interpreter against the worktree's tests
   (`cd <worktree>/api && <main-repo>/api/.venv/bin/python -m pytest` — on Windows the venv's
   interpreter is `.venv/Scripts/python.exe`, not `.venv/bin/python`; state the exact path in
   the prompt — the subagent works only inside its worktree and cannot discover the main
   checkout's layout). This composite splits per constituent: `cd` needs no allow entry (probe
   A8/A9), so don't contort the command to avoid it. The interpreter is the sole ungranted part —
   a path-qualified binary matches neither `Bash(pytest:*)` nor a bare `Bash(python:*)`, because
   prefix matching is literal (probe A10/A11, #79/#80) — so a Python consumer running only on the
   template's grants gets a permission prompt (or, headless, a recorded denial) at this step
   every time. The fix is to grant the interpreter by its literal path:
   `Bash(<main-repo>/api/.venv/bin/python:*)`, or on Windows
   `Bash(<main-repo>/api/.venv/Scripts/python.exe:*)`. That entry belongs in
   `.claude/settings.local.json` (machine-local — effective permission is the union across
   `.claude/settings.json`, `.claude/settings.local.json`, and the user-level settings file), or
   in the checked-in `.claude/settings.json` where every clone sits at the same path.
   `templates/repo-settings.json` cannot ship this entry because the path is machine-specific; a
   repo-only extra entry like this is not template drift — the doctor's template-diff never flags
   repo-only extras. If the project has a launcher invoked by bare name (`uv`, `tox`, `poetry`),
   preferring it over the raw interpreter lets a normal `Bash(<name>:*)` entry cover the command
   instead of a path grant. A permission prompt on the interpreter (or, headless, a recorded
   denial) means the grant is absent — finish that issue sequentially instead and tell the human
   the exact entry to add. If a plan touches UI and needs `npm install`/`npm run build` per
   worktree, prefer sequential mode for that issue instead of duplicating installs.

e. **When the batch returns, for each implementer's report in turn, run the issue-implementer skill's steps 2d–2e for that
   worktree** (mechanical checks with the main venv as above, then the verifier — its prompt
   must also carry the worktree path), one worktree at a time. Everything in the sequential
   pipeline applies verbatim; what changes is only where it runs. **Worktree-specific:**
   - **every git command takes `-C <worktree>`** — the verifier's diff is `git -C <worktree> diff
     <default-branch>...HEAD --stat` (three-dot, matching sequential mode now that checkpoints
     make it non-empty here too); the reserve match's two SHAs come from `git -C <worktree>
     merge-base <default-branch> HEAD` and `git -C <worktree> rev-parse HEAD`, and
     `reserve-paths.sh` itself runs from the main checkout (a linked worktree shares its object
     store); checkpoints are `git -C <worktree> add -A && git -C <worktree>
     commit -m "wip: checkpoint <stage> (#<n>)"`, and the pre-final-commit collapse follows the
     issue-implementer skill's "Hard rules" — never inline the merge base — as two separate
     calls: `git -C <worktree> merge-base <default-branch> HEAD`, read the SHA from that call's
     result, then `git -C <worktree> reset --soft <sha>` with the SHA pasted in as a literal. The
     merge base is computed per worktree, which is what makes a resumed branch collapse
     correctly, and the verifier's commit-message evidence is `git -C <worktree> log
     <default-branch>..HEAD --format=%s`. These forms are covered by the plugin's `git -C` guard
     hook (a PreToolUse hook shipped in `hooks/`, not a permission grant — see the README's
     "Safety model"), which approves only these ten exact forms against a
     `<repo-dirname>-wt-<number>` path and stays silent otherwise; a permission prompt on any of
     them means the plugin is disabled, out of date, or a settings file has `disableAllHooks:
     true` — finish that issue sequentially instead and tell the human what `check-harness.sh`
     reports. The verifier's two `-C` reads above (`diff`, `log`) also clear the second plugin
     hook, `hooks/agent-boundary.sh` (#235, the implementer/verifier git and code-host boundary — see the
     README's "Safety model"), since both are on its read-only list; an outright **block** (exit
     2, with a stderr line naming the boundary) on any of these `-C` commands has a different
     cause than the three listed above — it means the agent-boundary hook correctly denied a
     command outside the issuing role's allowed set (e.g. a verifier attempting one of the
     mutating forms, which are the orchestrator's own job, never the verifier's) — and is not
     itself a sign of a broken installation; a **third** possible cause, specific to the `-C push`
     form only, is `hooks/push-guard.sh` (#260, the default-branch push guard — see the README's
     "Safety model"), which denies any push whose destination resolves to the repo's default
     branch (and, in a repo that declares integration branches, to an `integration/*` branch), main
     session included. Since #269, this guard resolves the `-C <worktree>` target
     itself (the same `<repo-dirname>-wt-<number>` path the guard hook above validates) and
     judges THAT push against the **worktree's own** checkout — its own current branch and
     REPO-LOCAL `.git/config` routes (since #290, a GLOBAL git config — `$GIT_CONFIG_GLOBAL`,
     `$XDG_CONFIG_HOME/git/config` or its default, `$HOME/.gitconfig` — is read identically for
     both the main checkout and the worktree, so a global `push.default`/`remote.<name>.push`
     route applies to either regardless of this per-checkout split), with the default-branch deny
     set unioned from both the worktree's checkout and the main checkout's own default (a sibling
     worktree shares the main checkout's default branch and config already, so only the current
     branch differs in practice). The worktree push below targets `claude/<number>-<slug>`,
     never the default branch, so this cause should not fire for a conforming worktree branch
     name — if it does, the destination is not what you expect it to be, not a broken
     installation;
   - **the LESSONS.md dispatch guard (#323) also takes `-C <worktree>`** — snapshot `git -C
     <worktree> add -u -- .claude/LESSONS.md` immediately before each dispatch into the worktree,
     compare `git -C <worktree> diff --name-only -- .claude/LESSONS.md` (absent baseline: `git -C
     <worktree> status --porcelain --ignored -- .claude/LESSONS.md`) on its return, death, or
     `incomplete` exit, judged against that worktree's own copy exactly as in sequential mode's
     "Resilient dispatch" guard block;
   - **your own lesson goes to the MAIN checkout's `.claude/LESSONS.md`, never a worktree's
     copy** (#328) — snapshot the main checkout's copy (`git add -u -- .claude/LESSONS.md`, no
     `-C`) once on entering the swarm, before step c's first batch, and again right after each of
     your own appends; the distill's pre-append compare (`git diff --name-only --
     .claude/LESSONS.md`, or its absent-baseline form) runs there too. A worktree's copy is only
     ever touched by its per-dispatch guard above, so step f's plain `git worktree remove` never
     meets a lesson-dirty tree;
   - **the checkpoint lands in the worktree, not the main checkout**, which stays on the base
     branch (the default branch, or the run's integration base), untouched apart from your own
     `.claude/LESSONS.md` lesson, for the whole swarm;
   - **the worktree path travels in every prompt** (the verifier's included) and in every
     verification command you quote.
   Kickbacks re-dispatch the implementer into the same worktree as part of the next round's
   batch, counting against the concurrency bound; the checks, the verifier, and your own git/forge work
   stay serialized. Then commit/push/PR, with push as
   `git -C <worktree> push -u origin "claude/<number>-<slug>"`.
   `forge.sh` runs from the main checkout, which stays on the base branch, so it must be told
   the branch: open the PR with `forge.sh change create --title "<concise title> (#<number>)"
   --body-file <tempfile> --head "claude/<number>-<slug>"`, adding `--base <base>` last on an
   integration base, and every later body refresh (the
   follow-ups and CI-fix ones) is `forge.sh change edit --branch "claude/<number>-<slug>"
   --body-file <tempfile>`.

f. **Clean up each worktree once its issue is terminal** — its PR is open *and* its deferred CI
   watch (plus any CI-fix attempt) has drained, it took the blocked path and its `wip:` commit
   exists, or it held on an unknown approval-binding verdict and its `wip: checkpoint
   binding-recheck` commit exists (#219). Removing it earlier breaks the CI-fix attempt, which
   re-dispatches into it. First, if this run added `building` to the issue and step e didn't
   already remove it at PR open, `forge.sh issue label-remove <number> building` (best effort).
   The branch lives on in the repo:
```bash
git worktree remove "../<repo-dirname>-wt-<number>"
```

g. Everything else is unchanged: same labels, same PR contract, same CI-fix budget, same summary
   table — add a worktree/parallel column so the human knows which mode ran, and note per issue
   whether its branch was created fresh, resumed, or reset, and whether the issue-implementer
   skill's step 0 pre-flight sweep swept a stale worktree for it.
   If a stop check stopped the swarm, the summary names the stop, pastes its `route=`/`clear=`/
   `reason=` lines exactly as printed, and lists each queued issue never launched as not
   dispatched because of the stop (no worktree, branch or `building` label for it).
