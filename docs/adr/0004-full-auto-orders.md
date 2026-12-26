# ADR 0004: Full auto from an owner's order

- **Status:** Accepted, 2026-12-22; amended 2026-12-22 (#702, decisions 2, 3, 5, 9 and 10)
  and 2026-12-26 (#740, decision 4).
- **Verified against:** `main` at `d8ce6ba` (v3.8.1); the files cited in Context read at that
  commit. Statements about GitHub App behaviour are the maintainer's answer to the plan's
  question Q1 on #702 and are marked *to verify in the build*; nothing here was probed live.
- **Tracking issue:** #702. The build (PR 2) depends on #681.

## Context

Full auto (#623) builds a milestone's issues in parallel worktrees and merges them one at a time
under the usual floors. Today it needs a human's typed message in an interactive session.
`skills/issue-cycle/references/full-auto.md` ("When it applies") says it is active only when the
human's own message in this session invokes it, and "Never under `/loop`, a scheduled routine, a
headless `claude -p` run or `codex exec`". The Full auto paragraph of `skills/issue-cycle/SKILL.md`
says the same.

A repo that a fleet controller runs gets its cycles from headless launches of
`claude -p --permission-mode auto --permission-prompts none "run the cycle"` (README, headless
invocation; `docs/reference/claude-md-contract.md`). With `mode: autonomous` those cycles run the
serial train, and ADR 0001 decision 7 says "Worktree-parallel implementation isn't used in this
mode." So a controlled repo builds one issue at a time unless its owner opens a terminal and types
the full-auto invocation. #702 asks that the owner be able to order a full-auto run for a named
scope from the controller.

Four facts shape the decision.

- **The words in a prompt prove nothing.** Any scheduled routine can carry the same words as a
  controller's launch. `full-auto.md` "Honest limits" already says detecting an unattended run is
  prompt-enforced.
- **The identity problem.** `full-auto.md` "Honest limits" says approval identity is the
  session's own account. If the harness runs under the owner's forge account, a record "by the
  owner" cannot be told apart from one the run wrote itself.
- **Precedents for a recorded decision.** A consumer's `CLAUDE.md` is built-in governance
  (`bin/governance-paths.sh`, path segment `claude.md`), so a policy section merges only through
  the owner. The Autonomy decision record is a human-applied label plus a record that a read-only
  script (`bin/check-decision-record.sh`) checks. The stop switch (`bin/harness-stop.sh`) accepts
  any labeller, which is safe only because stopping fails safe; a "go" signal does not.
- **Headless limits.** A permission prompt becomes a recorded denial, and that issue finishes
  sequentially (`skills/issue-implementer/references/worktree-mode.md`, step d), and #681
  records that a headless run can exit early when a background subagent runs longer than 10
  minutes.

## Decision

1. **Opt-in.** A consumer's `CLAUDE.md` gains an optional section, "Full auto orders", that names
   the issuer logins allowed to issue orders and may declare a maximum order age. Absent the
   section, no order is ever honoured and nothing changes. The section is governance (built-in
   rule), so only the owner merges it, and the owner's merge of it is the owner's delegation to
   the controller.

2. **What makes an order the owner's own.** An order is an open issue whose body carries a fixed
   marker line and a `scope:` line, authored by a login listed in the section. The run quotes the
   order's URL. The issuer is a **GitHub App**, not a second user account: the controller posts
   the order with the app's installation token, so the author is the app's bot login (for example
   `<app-name>[bot]`). The section lists bot logins. The anti-forgery rule is mechanical: the
   order's author must differ from the run's own forge login, and the run fails closed when they
   match or when the author is not listed.
   - An app-authored issue has no OWNER, MEMBER or COLLABORATOR author association, so the check
     does not rely on association for the order. It relies on the listed login plus the
     distinct-account rule. *(To verify in the build: the exact author fields the forge returns
     for an app-authored issue.)*
   - Why an app: the controller and the runs use the same owner account today, so a second
     identity is needed, and an app provides one without a user account to maintain. The app's
     private key lives only with the controller and never on the machine where runs execute, so a
     run holding the owner's token cannot write an order that passes the check.
   - **The honest limit.** The check is only as strong as the separation of the app's key from
     the run's machine. A run's permissions should not include tools that can read the
     controller's secrets. If the key is reachable from the run's machine, the distinct-account
     rule no longer separates the owner's act from the run's own writes.
   - The design stays forge-neutral where it can: the section lists logins, and the check reads
     the order's author through `bin/forge.sh`. GitLab's equivalent is a project access token,
     which creates a bot user. *(To verify in the build, with the GitLab backend of ADR 0003.)*

3. **The bar.** Unchanged for `/loop`, scheduled routines without an order, and `codex exec`. Only
   a headless `claude -p` run on Claude Code that finds a valid order qualifies. A `/loop`
   iteration never qualifies, even with a valid order. The interactive typed rule is unchanged.
   Telling a headless run from a `/loop` iteration stays partly prompt-enforced (see
   Consequences).

4. **Scope binding.** The invocation's scope must equal the order's scope exactly, and is
   resolved as today (`milestone:<title>` or `#<n>` tokens). A mismatch means the order is not
   honoured and the run takes the normal cycle.

5. **Single use and expiry.** An order is consumed by the first run that acts on it: the run
   posts a `<!-- harness-audit -->` consumption comment and closes the order issue before step 1.
   The order also expires after a maximum age the section may declare (default 24 hours). This
   stops a scheduled routine from riding a live order.

6. **Merging is identical to a typed full-auto run.** The grant implies merge activation for
   in-scope harness PRs (never Dependabot, never `--allow-no-ci`), a declared Merge autonomy
   policy still narrows it, the merge deny must still be lifted by hand, and the Autonomy reserve
   check applies.

7. **What is recorded.** "The grant as typed" becomes `full-auto order <order-ref> (<scope as
   ordered>)`, plus the order's URL, the issuer login, the order's creation date, the run id and
   the date. This goes in (a) the approval audit comment, (b) the fix-forward issue body and (c)
   the step-5 report; the report also gives the invocation's scope as typed.

8. **Exclusions and hard floors unchanged.** Release, the governance surface, the Autonomy
   reserve, every merge-floor check, the lock, the stop switch and the lifted-deny requirement
   all apply exactly as in a typed full-auto run. An order never widens what a typed run may do.

9. **Where the check lives.** A read-only, fail-closed `bin/` script with a fixed stdout grammar,
   tested by fixtures, in the style of `bin/check-decision-record.sh`, not prompt-only reading.
   The script goes into this repo's "Governance paths", which is a maintainer edit to this repo's
   `CLAUDE.md`.

   *Amended 2026-12-22 (#702):* the script is `bin/full-auto-order.sh`, with a read-only `check`
   mode and a `consume` mode. `consume` first runs every check of `check`, and only after they all
   pass writes the consumption comment and closes the order (decision 5), never anything else. It
   exists because a skill is not granted `gh issue close`. Everything else in this decision
   stands: the script is fail-closed, with a fixed stdout grammar, tested by fixtures. Its
   governance paths also include `skills/issue-cycle/references/full-auto.md`, the file that will
   state the order route.

10. **Codex is out of scope.** `full-auto.md`'s Codex section does not change.

*Amended 2026-12-22 (#702, the wiring PR), after a review of the script as built. The accepted text
above stands; where it differs from this note, this note governs.*

- **Decision 9, the script.** Its opening "read-only" is superseded. `check` is read-only towards
  the forge and the working tree, but it runs `git fetch` of the default branch's own ref, which
  updates that remote-tracking ref. `consume` writes: the first amendment under decision 9 says
  what.
- **Decision 2, what makes an order the owner's own.** The script enforces rules this ADR did not
  list. The author must be a bot account, not only a listed login, and every `issuer:` line of the
  section must end in `[bot]`, so a plain user account of an app's slug cannot pass. The order
  must carry the `no-plan` label, its body must never have been edited, and body line 1 must be
  the marker. The body must also carry one `repo: <owner>/<name>` line that names the repository
  the forge resolves, so an order moved to another opted-in repository with the same scope string
  is not honoured there.
- **Decision 3, the bar.** An `order:<n>` token selects the order route in any session on Claude Code
  except a `/loop` iteration, never the typed route, and it can only narrow: a run that holds no
  grant keeps the normal cycle. The headless `claude -p` run stays the intended use.
- **Decision 5, single use.** If the consumption comment succeeds and the close fails, the order is
  burned and grants nothing. This is deliberate and fail-closed: the marker comment already makes
  every later run reject the order as consumed, the run takes the normal cycle, and the controller
  issues a new order.
- **Decision 10, Codex.** On Codex the rules file forbids `full-auto-order.sh` outright, as it does
  `codex-scheduled-run.sh`; it is not gated. `full-auto.md`'s Codex section gained one sentence
  saying an `order:` token is not honoured there.

*Amended 2026-12-26 (#740). The accepted text above stands; where it differs from this note, this
note governs.*

- **Decision 4, how a scope resolves.** A `milestone:<title>` scope leaves out every issue that
  carries `no-plan` when it resolves, and those issues stay out for the whole run, whatever their
  labels do later. A `#<n>` token scope is resolved as before: a token names its issue on purpose.
  Both routes resolve a scope this way.

## Consequences

- A new consumer-contract item (the "Full auto orders" section) joins the `CLAUDE.md` contract
  table, and the doctor may later check it.
- A new script needs its `templates/repo-settings.json` allow entry (the `bin/` bijection), a
  Codex rules gate if it calls the forge, and a fixture suite with one fixture per reject reason.
- A headless parallel run needs every grant that worktree mode needs; a missing grant makes
  that issue finish sequentially, as `worktree-mode.md` step d already says.
- Detection stays partly prompt-enforced: the script checks the order (listed author, distinct
  account, scope, age, unconsumed), but that the current run is a headless `claude -p` run and
  not a `/loop` iteration is still the agent's own determination, as in `full-auto.md` "Honest
  limits".
- The order's security rests on the app key's separation from the run's machine (Decision 2). The
  harness cannot verify that separation; the owner is responsible for it.
- This ADR and any later change to full-auto authority are governance: the maintainer merges them.

## Alternatives

- **Words in the prompt alone.** Rejected: any scheduled routine could carry the same words.
- **Orders as a governance change (option B on #702).** The `CLAUDE.md` section carries `order:`
  lines and the owner merges one PR per order. Strongest provenance with no new trust mechanism,
  but one owner merge per order defeats a controller-issued order.
- **A signed order (option C).** A signature checked against an allowed-signers key in the
  governed section. Strongest against same-account forgery, but the controller then holds signing
  material and the verification tooling is not verified in this repo.
- **A second user account as issuer.** Rejected by the maintainer in favour of a GitHub App: it
  needs no user account to maintain, and its key stays with the controller.
- **Only a declared Merge autonomy policy authorizes merges.** The narrower reading of the
  issue's wording; not chosen. Decision 6 matches a typed run.

## Implementation

PR 1 (this ADR) changes no behaviour. PR 2, the build, may not start until (a) this ADR's Status
reads `Accepted` on `main` and (b) #681 has merged. Its file list, to be fixed by a revised plan:

- `skills/issue-cycle/references/full-auto.md` ("When it applies", "Authority", the audit naming,
  the fix-forward body, the Report, "Honest limits") and the Full auto paragraph, front-matter
  description and Rules of `skills/issue-cycle/SKILL.md`, with the `issue-cycle` cap in
  `dev/selfcheck.sh`'s `budget_table` raised if the file grows.
- `skills/issue-planner/SKILL.md` (the audit naming), `skills/harness-setup/SKILL.md` and
  `skills/project-kickoff/SKILL.md` where their "in-session" wording becomes false.
- `docs/reference/workflow.md`, `docs/reference/claude-md-contract.md`,
  `docs/reference/safety-model.md` and the README "Full auto" section, plus a contract row for the
  new section.
- The order-check script under `bin/`, its `templates/repo-settings.json` allow entry, Codex rules
  if it calls the forge, a `dev/*-tests.sh` fixture set, and this repo's "Governance paths".
