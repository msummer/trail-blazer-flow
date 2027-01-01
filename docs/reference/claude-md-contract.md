# The project-side contract: CLAUDE.md, LESSONS.md, BASELINE.md

> Part of the [reference documentation](README.md). A quoted section name such as "Safety model"
> or "The CLAUDE.md contract" refers to a heading in this reference set or in the top-level
> [README](../../README.md) — the [index](README.md#where-each-section-lives) says which file holds it.

## The CLAUDE.md contract (required)

These skills assume the repo has a **`CLAUDE.md`**, committed under exactly that name (the
base-tree reads of items 7 and 10 take only an entry named exactly `CLAUDE.md`, and
`check-harness.sh`, on either provider, FAILs a contract that git tracks under another case, such as `claude.md`, which
a case-insensitive filesystem still opens as `CLAUDE.md`), documenting the project-specifics the
generic subagents need:

1. **Conventions & architecture** — stack, code style, patterns, security/data rules.
2. **Verification commands** — the checks that define "done" (typecheck/lint/tests/build or the
   project's equivalent), ideally under a clearly labelled "Verification" section.
3. **Setup command** (optional) — how to install dependencies.
4. **Plan auto-approval policy** (optional) — a section titled exactly "Plan auto-approval
   policy" stating, in plain language, which plans the planner may approve on your behalf,
   e.g.:

   ```markdown
   ## Plan auto-approval policy
   Auto-approve plans that are size S, with no data/schema impact and no
   security-sensitive risks. Everything under `payments/` requires manual approval.
   ```

   The hard floor always applies on top (no BLOCKING questions — none answered by the
   orchestrator itself, except a granted issue's record-citing answer, see item 8 below — not
   stale, no overlap (a full-auto run narrows that to overlap with a plan outside its scope, on a path other than
   a declared changelog, item 12),
   schema/security work only if explicitly opted in, the issue's author is
   a maintainer, and the code host lets a label stand for a trusted decision: on GitLab,
   `counts.labels_unproven`, every auto-approval is refused), every auto-approval is audited with an issue comment, and the `no-auto-approve`
   label opts any issue out. **No section means no auto-approval** — this is a trust decision that
   belongs in your file, not the plugin's (or "Autonomy mode", item 9, which reads a missing
   section as present with no conditions beyond the hard floor above, or a full-auto grant for one
   run, typed by a human or ordered by the repo's controller, see [workflow.md](workflow.md) and
   item 15).

5. **Merge autonomy policy** (optional) — a section titled exactly "Merge autonomy policy"
   stating which PRs the `issue-cycle` merge pass may merge on your behalf, e.g.:

   ```markdown
   ## Merge autonomy policy
   The cycle may merge harness PRs whose plan was approved, whose verifier verdict
   is pass, and whose CI is green — plus Dependabot patch/minor updates with green
   CI. Never: anything touching `db/`, auth, CI/CD, or dependency majors.
   ```

   Activation is a **double opt-in**: the section alone does nothing until you also remove both
   merge denies, `Bash(gh pr merge:*)` and `Bash(forge.sh change merge:*)`, from the deny list (and
   add `Bash(forge.sh change merge:*)`, the command the merge pass runs, to the allow list, or
   unattended runs stall on the permission prompt). Edit `.claude/settings.json` to activate for everyone, or
   `.claude/settings.local.json` (machine-local, gitignored, never committed) to activate on
   one machine only — settings.local.json is the first-class way to do that. A deny in
   *either* file — or in your user-level settings file — wins over an allow anywhere else.
   Both edits are yours, never an agent's. The merge pass's hard floor always applies on
   top (standard-flow PRs only, the PR body carrying the verifier's own `outcome=pass` status
   line — not prose — checked mechanically and cross-checked against the dispatch ledger *and*
   against the verifier's verdict archived verbatim as an issue comment for that PR's head
   branch, *and* against the approval covering the specific plan comment implemented — the PR
   body carrying one of a fresh `find-implementation-work.sh` run's `approval.approved_at_history[]`
   `binding_line` values verbatim, newest first, so a body written under an earlier approval of the
   same plan still qualifies (#174, extended #213) — all of these mechanical checks are run by
   `bin/merge-floor.sh`, a read-only, fail-closed script whose header is the contract, and each of
   these reads (the PR read, the archive read, the discovery run, `gh pr checks`, the
   default-branch lookup, the open `red-main` issues with their authors, and the up-to-date rail's two fetches of `origin`, which answer by
   exiting 0 with their output unread, so any non-zero exit is the transient failure), like the skill's
   merge-landed read, gets one bounded retry on transient failure before the PR is held, never on
   a determinate answer — pending or failing checks, no checks, a base mismatch, and any
   non-`MERGED` state all count as an answer, never retried; the script's other reads
   (`harness-stop.sh`, `git rev-parse`, `git for-each-ref`, `git merge-base`,
   `governance-paths.sh`, `integration-base.sh` and the two lessons reads) are not retried by the
   script (`harness-stop.sh` retries its own query once, and `integration-base.sh` its issue read)
   (#245, #277, #287, #300, #319) — CI
   green on the head commit, its head mechanically checked to contain the base branch's
   current tip (`git merge-base --is-ancestor`) immediately before each PR's own merge attempt,
   otherwise held with "PR is behind `<base>` at `<short-sha>` — update the branch and let CI
   re-run" (the base is the default branch, or the integration branch a run passes as `--base`,
   item 16; the floor also holds a PR whose base, the run's base and the base declared for its
   issue differ, or whose head carries another integration branch's commits; and while a
   maintainer's issue labelled `red-main` is open, it holds every PR into the default branch but
   the one whose issue that is, #788, item 13) (#234, review F4 — because merges are sequential, every PR queued behind the first one
   in a pass holds this way by construction, expected rather than an error, outside the serial
   merge train — item 9's "Autonomy mode" runs the update-branch fallback there instead) — each
   merge pinned to the head OID that rail compared (`forge.sh change merge … --match-head-commit`,
   and `gh pr merge --match-head-commit` in the hand-off command printed for a refused merge), so a
   commit pushed after evaluation makes
   GitHub refuse the merge and the PR is held as "head moved" until the next cycle re-evaluates
   it — never
   the governance surface, read mechanically per PR by
   `governance-paths.sh` (item 10 below) — CLAUDE.md, `.claude/`, policy/ADR docs, CI config, and
   any path this repo's own CLAUDE.md declares (harness PRs get
   one narrow, audited exception: a PR whose only
   governance-surface change is an end-of-file append to `.claude/LESSONS.md`, at most 40 lines,
   with no deletions, no changed lines, and no `<!--`, and whose added lines the orchestrator
   judges as recording only a project gotcha — any doubt holds — is not held on that account
   alone — see "The LESSONS.md contract" below) — nothing flagged for human decision, including, read from that
   same fresh `find-implementation-work.sh --issue <n>` run, any trusted post-plan comment the
   approval does not cover (`covered_by_approval` not `true`), so a maintainer's late objection
   parks the PR for you instead of merging past it (#206) — one merge at a time with
   re-verification between, every merge audited in the cycle report). **No section means no
   autonomous merges** — behavior is exactly the
   pre-1.5 default — UNLESS a full-auto grant, typed or ordered, covers the PR (see
   [workflow.md](workflow.md) and item 15), or "Autonomy mode" (item 9) declares `mode: autonomous`, in which case a
   missing section here is read as present for harness PRs only (never Dependabot, never an
   opt-in for a repo with no CI). **"No checks configured" is not green.** A repo with no CI wired up gets a
   "no checks configured" result from `gh pr checks`, and the hard floor above treats that the
   same as red: no PR qualifies for the merge pass unless your "Merge autonomy policy" section
   explicitly opts a no-CI repo in. Absent that opt-in, the PR simply waits, with the reason
   recorded in the cycle report. Recommended pairing: branch protection with required status
   checks, so the policy has a technical rail under it, not just prompt adherence — once merge
   autonomy is effectively active (a "Merge autonomy policy" section present, or "Autonomy mode"
   implying it), `check-harness.sh` reads the protection document
   itself and WARNs (never FAILs) when `required_status_checks.strict` isn't exactly `true`, when
   zero status check contexts are required, and reports informationally whether required PR
   reviews are configured (#234). When the classic endpoint call fails, the doctor falls back to
   the branch's effective ruleset rules; a ruleset counts as protection only via a qualifying
   `pull_request`, `required_status_checks` or `update` rule, and the same three signals then come
   from those rules — strict if any `required_status_checks` rule is strict, contexts as their
   unique union, and reviews "configured" when a `pull_request` rule exists (#418).
   `check-harness.sh` judges activation from *effective* merge-permission state — across
   `.claude/settings.json`, `.claude/settings.local.json`, and your user-level settings file —
   and reports off, active (with a note when no `.github/workflows` file is found, naming the
   same no-checks-configured precondition), or (the trap it exists to catch) half-activated: a
   "Merge autonomy policy" section present (or "Autonomy mode" implying it) while either merge deny,
   `Bash(gh pr merge:*)` or `Bash(forge.sh change merge:*)`, still stands in one of
   those files, which the doctor WARNs on by naming each standing entry and its file, because it
   leaves the cycle reporting `verified, merge blocked` on every run. An allow for the host CLI's
   merge does not count: the doctor looks for the `forge.sh change merge` one. Once merge autonomy is effectively active,
   `check-harness.sh` also WARNs on any `uses:` ref in `.github/workflows/*.yml`/`*.yaml` and in
   any `action.yml`/`action.yaml` anywhere in the repo (so a local composite action gets its own
   refs checked no matter where it lives, not only under `.github/actions/`) — local (`./…`,
   `../…`) and `docker://` refs excepted in both — that isn't pinned to a full 40-hex commit
   SHA — under merge autonomy the cycle merges on "CI green", and a mutable tag lets its owner
   repoint what CI runs with no diff visible in this repo. An action metadata file inside a
   pruned `.git/` or `node_modules/` tree, a symlinked action directory whose target lies outside
   the repo, and the body of a reusable workflow owned by another repo (its ref is still checked,
   just not its contents) are not scanned.

   **Post-merge verification** (optional, nested under this same section) — a sub-heading titled
   exactly "Post-merge verification" (any `#` depth) followed by a fenced block of read-only
   commands, one per line, run in order from the repo root after a merge is confirmed, so a repo
   whose default branch auto-deploys stops reporting "done" when only "merged" is true, e.g.:

   ````markdown
   ## Merge autonomy policy
   The cycle may merge harness PRs whose plan was approved, whose verifier verdict
   is pass, and whose CI is green.

   ### Post-merge verification
   Wait: 10 minutes
   ```
   railway status --service api --json
   curl -fsS https://api.example.com/readyz
   ```
   ````

   An optional `Wait: <N> minutes` line before the fence sets the poll budget (default 10,
   clamped to a non-configurable 30-minute ceiling, beyond which the pass hands off rather than
   waiting longer). The `issue-cycle` merge pass runs exactly the declared commands — never one
   it synthesizes, adapts, or extends — and records the outcome as a trailing `deploy=` field on
   the merge stage's ledger row and status line: `verified` (every command exited 0 within the
   budget), `pending` (budget spent with no conclusive result, or a permission/`sleep` problem),
   or `failed` (a command exited non-zero — which additionally stops the merge pass for the rest
   of the run); `pending`/`failed` surface loudly in the cycle report with the command output's
   last lines. **No sub-block means the merge pass behaves exactly as it does today** — no extra
   step, no `deploy=` field. These commands are reads only: the harness never approves, promotes,
   or redeploys anything — see "Safety model". `check-harness.sh` reports the declaration state as
   part of the merge-autonomy verdict — declared (with a count of fenced command lines), heading
   present but no fenced commands, or not declared at all — without ever executing, eval'ing, or
   otherwise looking up any of the declared commands themselves. When declared, it additionally
   reports whether each declared command's first token has a matching `Bash(<token>:*)` allow entry
   in the same three-file union the merge-autonomy verdict reads (`.claude/settings.json`,
   `.claude/settings.local.json`, and the user-level settings file) — a literal string comparison
   only, never a lookup or an execution — WARNing (never failing) and naming the exact entry to add
   when one is missing, so an unattended cycle doesn't discover the missing grant only after a
   merge. Because the dispatch ledger lives in each run's context only, the next run's merge pass
   re-runs these same commands once, immediately before its first merge, and stops before merging
   anything if that recheck comes back anything but `verified`. A run on an integration base (item
   16) runs neither.

6. **Test-suite ratchet policy** (optional) — a section titled exactly "Test-suite ratchet
   policy" stating the measurement command the `test-ratchet` skill (standalone, and as the
   `issue-cycle` ratchet pass) runs to find coverage gaps, e.g.:

   ```markdown
   ## Test-suite ratchet policy
   Measure with `pytest --cov=app --cov-report=term-missing`. Propose coverage work for
   `app/` only — never `app/migrations/`, generated clients, or `scripts/`. At most 1 issue
   per run; target 80% per file.
   ```

   A non-configurable hard floor always applies on top: test-only (adds or extends tests,
   nothing else), monotonic (never deletes, skips, or weakens an existing test, assertion, or
   threshold), evidence-backed (every issue quotes the command, the commit, and a verbatim
   output excerpt), capped at 3 issues per run and 5 open `test-ratchet` issues, and never the
   governance surface (`CLAUDE.md`, `.claude/`, policy/ADR docs, CI config). **No section means
   the ratchet never runs.** Every filed issue carries `test-ratchet`, which the planner's
   auto-approval hard floor refuses outright and the harness never removes, so plan
   review always stays human (a human's own manual approval is unaffected); closing a ratchet
   issue as *not planned* vetoes that gap permanently.
   `check-harness.sh` reports whether the section exists and, if it does, whether it names a
   backtick-quoted measurement command that resolves on the PATH — it never runs that command
   itself; only the `harness-setup` skill does, once, at onboarding, with a human present.

7. **Autonomy reserve** (optional) — a section titled exactly "Autonomy reserve" declaring a
   fenced block of path globs, one per line, naming paths a scoped-autonomy grant must never be
   treated as authorizing, e.g.:

   ````markdown
   ## Autonomy reserve
   ```
   CLAUDE.md
   .claude/**
   docs/adr/**
   # our CI enforces the schema rules, so migrations stay out on purpose:
   not reserved: db/migrations/
   ```
   ````

   Only the section's first fenced block is read; blank lines and `#`-prefixed lines in it are
   skipped, and every other line is one entry. The globs are matched mechanically, never in
   prose, by `bin/reserve-paths.sh`, which reads the section from CLAUDE.md **at the base tip**
   (the merge base), so a PR cannot loosen the rule it is checked against. A `CLAUDE.md` that is a
   symlink in that base tree (e.g. `CLAUDE.md -> AGENTS.md`, also written `./AGENTS.md`) is
   followed one hop, to a plain relative path inside the same tree (leading `./` segments are
   dropped); a link that is absolute, escapes, has an inner `.` segment, is missing, goes through a
   symlinked directory, differs in case from its target, or names another symlink or a directory
   is an error, never a silent "no reserve". Only an entry named exactly `CLAUDE.md` is read: a
   file tracked as `claude.md` gives "no reserve" (the doctor FAILs such a repo, below).
   **The dialect:**
   matching ignores case; a glob matches from the start of any path segment to the end of a
   segment, at any depth, so `migrations/**` reserves `db/migrations/0001.sql` and `CLAUDE.md`
   reserves `pkg/sub/Claude.md`, while `docs/adr` does not reserve `docs/adr-notes/x.md`; `*`
   matches any run of characters, `/` included; a match covers everything beneath it (one
   trailing `/`, then one trailing `/**`, then one leading `**/` are dropped, so `docs/adr/`,
   `docs/adr/**` and `**/docs/adr` mean the same); `[` and `]` are literal, never a character
   class, in a route-parameter group (`[id]`, `[...slug]`, `[[id]]`, `[[...slug]]`, a name being
   letters, digits and `_`, not starting with a digit), so `app/api/[...slug]/` reserves
   `app/api/[...slug]/route.ts`; and a rename out of a reserved directory reports the old path.
   **Anything outside the dialect is unreadable**: a character other than letters, digits and
   `. _ - / * @ + ( ) [ ] $` (a space, `?`, `{`, `}`, `\`, `!`, `#`, a backtick or any non-ASCII
   character), a `[` or `]` outside a route-parameter group (`[0-9]`, `[a-z]`), a `**` anywhere
   but a leading `**/` or trailing `/**`, and an empty, `.` or `..` segment (a leading `/` or
   `./`, `//`, `..`). One unreadable entry makes the whole section malformed, and a malformed
   section fails closed: the implementer orchestrator stops before the verifier dispatch with a
   `needs-human` escalation (stage `2e`, reason `reserve-unreadable`) instead of guessing, and
   `check-harness.sh` names the entry in a WARN. A `not reserved: <glob>` line in the same block
   (the same dialect) marks a schema path this repo leaves out of the reserve on purpose; it
   never makes a path reserved, and it only silences the doctor's schema WARN below.

   The planner adds a "Reserve touch list" section to every plan when this section exists: every
   "Affected areas" entry matching a declared glob (naming the glob it matched), or "None". A
   non-empty Reserve touch list blocks auto-approval (item 4's hard floor) unless the "Plan
   auto-approval policy" section explicitly opts reserve-touching work in. Before every `verifier`
   dispatch the orchestrator runs `reserve-paths.sh <merge-base> <head>` and pastes its stdout (a
   `reserved: <path>` line for each reserved changed path, then `verdict=reserved`,
   `verdict=none` or `verdict=absent`) into the verifier's prompt; the verifier compares those
   paths with the plan's Reserve touch list and never matches globs itself (see "Implementation"
   step 4 above). A reserved path the plan's list never named is a `blocker` finding, whether or
   not the plan was auto-approved, and so is a prompt without the block. **No section means the
   harness never populates a Reserve touch list, the hard floor's reserve bullet is inert, and the
   verifier's reserve check is inert (`verdict=absent`).** What counts as reserved, and what a
   grant may override, stays this repo's decision.

   On both providers, `check-harness.sh` validates the section with `reserve-paths.sh --check`: a
   malformed section is a WARN naming the reason and the entry, never a FAIL. Two contract-file
   checks run on both providers, and a finding of either skips this check on both (and item 10's,
   on Claude Code), so it never reports the section as declared while the
   implementer reads none. When HEAD's tree records `CLAUDE.md` as a symlink, the doctor reads it
   the one-hop way, through `reserve-paths.sh`'s diff mode run on HEAD, and FAILs a link that read
   rejects, naming the link text and the reason (a probe that cannot conclude is a WARN); a link
   that is only uncommitted or staged is not checked. When git tracks the contract only under
   another case, such as a `claude.md` that a case-insensitive filesystem still opens as
   `CLAUDE.md`, the doctor FAILs, naming `git mv claude.md CLAUDE.md`; an untracked `CLAUDE.md` is
   not reported.
   While plan auto-approval is active (a
   "Plan auto-approval policy" section, or, on Claude Code only, item 9's `mode: autonomous`) it also WARNs about tracked
   schema paths (`migrations`, `alembic/versions`, `prisma/schema.prisma`, `*.sql`, as `git`
   lists them) that no reserve glob covers, whether or not a reserve is declared; a path a
   `not reserved:` line covers is reported as a PASS instead. The WARN is advice only.

8. **Autonomy decision record** (optional) — a section titled exactly "Autonomy decision record"
   declaring a fenced block of `key: value` lines describing the record a human-applied grant
   label requires an issue's body to carry, e.g.:

   ````markdown
   ## Autonomy decision record
   ```
   grant-label: scoped-autonomy
   record-section: Binding decisions
   element: Escalation triggers
   element: Migration posture
   element: Worked example
   ```
   ````

   `grant-label:` (required) names the label a human applies to an issue to grant it whatever
   autonomy this repo's own policy defines. `record-section:` (optional, default "Binding
   decisions") names the heading the issue body's record lives under. Each `element:` line (at
   least one required) names a required sub-heading under that section. When an issue this run
   carries the declared label, the `issue-planner` skill runs `check-decision-record.sh <n>` — a
   read-only script that fetches the issue body and checks it for the record-section heading
   (presence only) and, for each declared element, a heading nested under the record-section
   heading (strictly deeper, before the next same-or-shallower heading outside a fence — a
   same-depth heading is NOT nested) that has at least one non-blank line of content in its span
   — printing a PASS/FAIL line per check, with a distinct message for "heading absent" versus
   "heading found outside the record section" versus "heading found, no content under it" — and
   reports a `grant: will deliver` / `grant: will not deliver` verdict in its summary before
   implementation. The body scan recognises backtick- and tilde-fenced blocks of any matching
   length, indented up to 3 spaces, closing only on a same-character run at least as long
   followed by nothing but whitespace. A non-zero exit on a grant-labelled issue also joins item
   4's hard floor. **The harness never applies, removes, or creates the grant label** — that
   stays a human action — and never judges whether the record's *content* is any good, only
   whether each declared element's heading is nested under the record section, outside a fenced
   block, and has something written under it. **No 'Autonomy decision record' section means the
   check never runs and no grant is ever evaluated.** `check-harness.sh` reports
   `scoped autonomy: off` only when neither this section nor item 7's "Autonomy reserve" is
   declared; a repo that declares
   "Autonomy reserve" alone gets a WARN instead (no grant label is declared, so
   `check-decision-record.sh` never runs).

   **The body-hash grant pattern (documented convention, not harness behaviour).** A repo that
   wants its grant label to be tamper-evident against a re-label that skips a genuine re-review
   can adopt this convention in its own `CLAUDE.md`: when granting, the human posts a comment
   `grant: <sha256 of issue body>`. The canonical recipe, run as two plain commands (no allow rule
   approves a command containing command substitution — see "Safety model"):

   ```bash
   gh issue view <n> --json body --jq .body | tr -d '\r' > /tmp/body.txt
   shasum -a 256 /tmp/body.txt        # macOS/BSD
   sha256sum /tmp/body.txt            # Linux
   ```

   Both sides must use the same recipe or the digests won't match. **The harness computes and
   verifies nothing here** — a repo that wants a subagent to recompute the hash must say so in
   its own `CLAUDE.md` and add `Bash(gh issue view:*)` and `Bash(shasum:*)` / `Bash(sha256sum:*)`
   to its allow-list; the template ships none of these grants.

9. **Autonomy mode** (optional) — a section titled exactly "Autonomy mode" declaring a fenced
   block of `key: value` lines that turns on several of the policies above together, as one
   combination, instead of requiring each declared separately (ADR 0001), e.g.:

   ````markdown
   ## Autonomy mode
   ```
   mode: autonomous
   kickback-budget: 2
   ```
   ````

   `mode: autonomous` (required) is the only recognised value — anything else, or the section's
   absence, leaves the mode off; a section present with no `mode: autonomous` line is **inert**,
   same as absent. `kickback-budget:` (optional) is an integer from 0 to 3, default 2 — any other
   value falls back to the default, with a WARN from `check-harness.sh` naming the bad value; the
   budget is never exceeded.

   In autonomous mode:
   - A missing "Plan auto-approval policy" section (item 4) is read as present with no conditions
     beyond item 4's own hard floor — that floor alone decides, so schema, security, and
     reserve-touching work are never opted in by the mode alone.
   - A missing "Merge autonomy policy" section (item 5) is read as present for harness PRs
     only — never Dependabot, and never an opt-in for a repo with no CI wired up (item 5's own
     "no checks configured is not green" hard floor still applies).
   - A section this repo DOES declare still applies in full, exactly as items 4/5 describe — the
     mode can only narrow what it allows, never widen a policy this repo wrote narrower.
   - The "Test-suite ratchet policy" (item 6), "Autonomy reserve" (item 7), and "Autonomy decision
     record" (item 8) sections stay separate opt-ins; the mode implies none of them.
   - Lifting the two merge denies stays a manual, human edit to `.claude/settings.json`
     or `.claude/settings.local.json` (item 5's own double opt-in) — the mode never lifts either and
     never edits a settings file itself.
   - Every hard floor named in items 4 through 8 is unchanged; the mode only widens *which*
     section is read as present, never *what* a present section is allowed to authorize.
   - The kickback budget (see "Implementation" step 4 above) bounds how many times the verifier's
     fail finding re-dispatches the implementer before the run takes the blocked path. One
     wording fast-path round (every finding `wording`) sits outside it, once per issue per run. The
     orchestrator never writes the fix itself; a spent budget always takes the blocked path,
     exactly like the fixed limit does without this section.
   - Auto-approval (item 4) is also evaluated on every run for each `plan-proposed` plan posted in
     an EARLIER run, not just one posted or revised this run (ADR 0001 decision 6), as long as its
     latest plan has no newer maintainer feedback. The same hard floor and the same approval
     binding (item 4's own plan-comment binding) apply — nothing is loosened for a carry-over
     candidate. A plan whose `plan-approved` label was added or removed after it was posted is
     never re-approved by the harness this way (a withdrawal is honoured); post new feedback or
     re-add the label yourself to get it reconsidered. A carry-over candidate that fails the floor
     gets no comment and no label — it is only reported in that run's summary.
   - **Serial merge train** (ADR 0001 decision 7, folds in #257): whenever this mode is on AND
     the merge pass's activation (1) holds, the `issue-cycle` skill runs its implementation and
     merge passes as one serial train instead of implementing everything first and merging after
     — see `skills/issue-cycle/references/serial-train.md` for the full procedure. It drains any
     open harness PRs left over from earlier passes first, then carries each ready issue through
     implement → verify → PR → CI → the merge floor → merge → post-merge re-verification before
     the next branch is cut; worktree-parallel mode is never entered inside the train (a full-auto run's waves aside — see [workflow.md](workflow.md)'s "Full auto"). A held PR
     moves the train on to the next issue; a merge-halting event (e.g. a merge denial or an
     unconfirmed merge) makes the rest of the run implement-only, opening PRs but attempting no
     further merge; a train-stopping event (a red baseline after a merge, a non-green post-merge CI result when item 13 is declared, or a stop-switch stop)
     dispatches no further issue. While a `red-main` issue by a maintainer is open, the merge floor
     holds every other PR into the default branch. With item 13's `on-red: issue`, the PR that fixes
     it may also merge onto the red base tip. For a PR whose only hold is the up-to-date rail ("behind"),
     the train tries `forge.sh change update-branch <pr>` once (merge-from-base, never a rebase, skipped
     when the repo's merge method is rebase), waits a bounded time for CI, then re-evaluates the
     whole merge floor from the top on the new head (pinning the merge to the head that re-run
     compared); a conflict or a further failure leaves the
     PR held, named, with the old → new head recorded in the report — except that a conflict
     confined to the changelog section item 12 declares is settled by the train's changelog route
     (`bin/changelog-merge.sh`, one script-built merge-from-base commit pushed without force; see
     `skills/issue-cycle/references/serial-train.md`). Activation (1) does not
     require the merge denies to be lifted, so until a merge is confirmed in a run the train
     applies at most one update-branch (and its CI wait) — with the deny still in place, guard
     (c)'s denial then stops merging for the run.
     Outside this mode, the
     merge pass is unchanged: one merge per pass, no update-branch — except in a full-auto run, which runs this train with its own differences (see [workflow.md](workflow.md)'s "Full auto").

   `check-harness.sh` prints exactly one verdict line whenever `CLAUDE.md` exists — off (no
   section), autonomous (naming the effective kickback budget), or inert (section present, no
   `mode: autonomous` line) — and, in autonomous mode, widens the merge-autonomy, CI-pinning, and
   branch-protection checks (item 5's own WARN stems, unchanged) to fire from the implied
   activation too, even with no "Merge autonomy policy" section declared. Only in autonomous mode
   it also prints one informational line reporting each settings file's `permissions.defaultMode`
   value (a validated bare word, or `(unset)`/`(unrecognised value)` otherwise) —
   `.claude/settings.json`, `.claude/settings.local.json`, and the user-level settings file
   included — never an allow/deny entry from any of them.

   **Recommended headless invocation**, once this section is on:

   ```bash
   CLAUDE_CODE_PRINT_BG_WAIT_CEILING_MS=0 claude -p --permission-mode auto --permission-prompts none "run the cycle"
   ```

   `CLAUDE_CODE_PRINT_BG_WAIT_CEILING_MS` is the variable Claude Code's own exit message names (it
   is present in the CLI binary as of Claude Code 2.1.354; there is no flag for it). In a
   headless run, background work still running after the last turn is stopped once the ceiling
   passes and the CLI exits: after 10 minutes and with exit code 0 in the run reported in #681, which then ended
   with no closing report, a lock still held by the dead process and an issue labelled
   `building`. `=0` makes the CLI wait indefinitely instead. The skills' foreground rule (the
   `issue-implementer` skill's "Foreground dispatch") removes the cause on its own, but it is
   prompt-enforced and nothing mechanical checks it, so the variable covers an older plugin
   install. The next run reclaims the dead holder's lock and resumes the `wip: interrupted run`
   branch; a scheduler that refuses any held lock needs `harness-lock.sh release --force` first.
   The trade-off of `=0`: a hung background task now keeps the session, and its live-pid lock,
   alive until killed, so pair it with a wall-clock timeout in the caller.

   Under `--permission-prompts none`, a would-be permission prompt becomes a denial instead of
   stalling unattended. The skills already escalate a denial durably (see "Durable escalation"
   under "Implementation") and never route around it, so this changes nothing about how a denial
   is handled. The plugin's `PreToolUse` hooks (see "Safety model") still run and still deny
   exactly what they deny today; `--permission-mode auto` and `--permission-prompts none` change
   the CLI's own prompting behavior, never the hooks'.

10. **Governance paths** (optional) — a section titled exactly "Governance paths" declaring extra
    path globs the merge pass's governance-path read (item 5 above) treats as governance,
    on top of the built-in rules below, e.g.:

    ````markdown
    ## Governance paths
    ```
    docs/policies/
    .circleci/
    Jenkinsfile
    renovate.json
    ```
    ````

    Read mechanically by `bin/governance-paths.sh` — the same script `bin/merge-floor.sh` calls
    for item 5's read, the one `check-harness.sh` calls (in a validation-only mode, never to
    compute a verdict), and the one `bin/tracker-sync.sh` calls (its display-only `--paths` mode,
    for the tracker's governance-path reason, never to decide a merge) — from the section's first fenced code block only; blank lines and
    `#`-prefixed lines inside it are ignored, and every other line is trimmed and treated as one
    glob. **Built-in rules** (case-insensitive, always active whether or not this section exists):
    any path segment equal to `.claude`, `.github` (all of it, not only workflow files), `.gitlab`,
    `adr`, or `adrs`; or a final segment equal to `CLAUDE.md`, `action.yml`, `action.yaml`, or
    `.gitlab-ci.yml`. The two GitLab rules hold on every host. A GitLab project with a custom CI file
    path, or a `.gitlab-ci.yml` that includes files from other paths, declares those paths here: the
    built-in rules do not see them. **Declared
    globs only ever ADD holds** — the result is the built-in test OR the declared test, never a
    replacement or a narrowing. **Glob dialect:** matching is case-insensitive; a glob with no `/`
    matches the path's final segment at any depth (`Jenkinsfile` also catches `ci/Jenkinsfile`); a
    glob with a `/` matches the whole repo-relative path, anchored at the repo root; a trailing
    `/` means "everything beneath" (`docs/policies/` becomes `docs/policies/*`); `*` and `?`
    follow plain shell `case`-pattern (fnmatch) semantics, and `*` crosses `/` (so `**` is no
    different from `*`); `[` and `]` are literal, never a character class, but only in a
    route-parameter group (`[id]`, `[...slug]`, `[[id]]`, `[[...slug]]`, a name being letters,
    digits and `_`, not starting with a digit), so `app/api/[...slug]/` matches
    `app/api/[...slug]/route.ts`; a `[` or `]` anywhere else (`[0-9]`, `[a-z]`, `[!x]`, an
    unbalanced one) or a backslash in an entry that holds a bracket (`pages/\[id].tsx`) makes the
    WHOLE section malformed, as does a line starting `!` (negation) or `/` or `./` (a leading
    slash) — fail-closed, rather than silently matching nothing forever.
    The merge pass reads the **base tip's** CLAUDE.md only — never the PR head, never the working
    tree, so a PR can't loosen the rule it's held against by editing this section in the same PR;
    the tracker's display-only read uses the working tree and never decides a merge. When the PR
    and the base tip have a single merge base, the paths classified are the PR's own: the diff
    starts at that merge base (the base tip itself whenever the PR is up to date), so a
    governance change that reached the base branch after the PR branched does not hold it. The base
    tip is the run's base branch's (the default branch's, or an integration branch's, item 16), so a
    rule added on the default branch applies on an integration branch only once it is synced.
    With no single merge base (unrelated histories, or a criss-cross with several), the diff
    starts at the base tip instead, so it also lists the base's own changes and can hold the PR
    on them; the floor holds such a PR as `behind` anyway. A
    `CLAUDE.md` that is a symlink in that base tree (e.g. `CLAUDE.md -> AGENTS.md`, also written
    `./AGENTS.md`) is followed one hop, to a plain relative path inside the same tree (leading `./`
    segments are dropped); a link that is absolute, escapes, has an inner `.` segment, is missing,
    goes through a symlinked directory, differs in case from its target, or names another symlink
    or a directory is an error (`verdict=error`), never "no section". No section, or no entry
    named exactly `CLAUDE.md` at the base tip, means only the built-in rules apply — not an
    error. A malformed section, or such a link, means the merge pass holds every PR
    (`verdict=error`, the reason in the hold message) until a human fixes it; `check-harness.sh`
    WARNs, never FAILs, on a malformed section (the Claude Code doctor only; the Codex doctor
    never validates this section), naming the malformed reason (`no-fence`,
    `unterminated-fence`, `no-globs`, `negation`, `leading-slash`, or `bracket`) — or, with no
    section at all, PASSes `governance paths: none declared`, or, with a well-formed section,
    PASSes `governance paths: <n> declared glob(s)`. A `CLAUDE.md` symlink in HEAD's tree that the
    one-hop rule cannot follow gets no PASS: the doctor FAILs it, naming the link text and the
    reason (item 7), and prints no `governance paths:` line, because the merge pass fails closed on
    it; an uncommitted link is not checked. A contract that git tracks only under another case,
    such as a `claude.md` that a case-insensitive filesystem still opens as `CLAUDE.md`, gets no
    PASS either: the doctor FAILs, naming `git mv claude.md CLAUDE.md`, and prints no
    `governance paths:` line, because the merge pass reads no section from that repo (an untracked
    `CLAUDE.md` is not reported). The rule's own
    words apply beyond any explicit list too — a policy/ADR document or CI/build config under a name
    these rules don't match, and **any doubt holds**. Only the merge pass's governance-path read (item 5), the doctor's
    validation and the tracker's display-only read ever read this section; nothing else in the
    harness does.

11. **Tracker** (optional) — a section titled exactly "Tracker" whose first fenced block holds one
    `url: https://...` line, the address of this repo's live tracker artifact, and optionally up to
    eight `section: <id> <path>#<heading>` lines, each naming a committed `.md` file whose table
    or list under that heading the sync projects onto the page, and optionally up to eight
    `label-state: <label>=<state>` lines mapping one of the repo's own labels to `parked`,
    `external` or `held`, and optionally one `cycle-note: on|off` line and one
    `narrative: on|off` line (blank lines and `#`
    comment lines are allowed; any other line is an unknown key). It is read by
    `bin/tracker-sync.sh` and the `tracker` skill only: no section means no tracker, never an
    error. A malformed section (`no-fence`, `unknown-key`, `no-url`, `multiple-urls`, `bad-url`,
    `bad-section`, `bad-label-state`, `bad-cycle-note` or `bad-narrative`) makes each sync report `tracker=malformed` and skip. The doctor does not validate it. See
    [tracker.md](tracker.md) for the page, the snapshot and the limits.

12. **Append-only changelog** (optional) — a section titled exactly "Append-only changelog" at any
    heading depth, whose first fenced block names the one changelog file and the one section of it
    that changes only by insertion:

        ## Append-only changelog

        ```
        file: CHANGELOG.md
        section: ## Unreleased
        ```

    Blank lines and `#` comment lines are allowed; any other line is an unknown key. `file:` is a
    repo-relative path of letters, digits and `. _ - /` with no leading `/` and no empty, `.` or
    `..` segment; `section:` is the full Markdown heading line the section starts with (one to six
    `#`, a space, printable text). It is read only by `bin/changelog-merge.sh`; no section means
    nothing is declared, never an error, and the doctor does not validate it. A malformed section
    reports one token: `no-fence`, `unknown-key`, `no-file`, `multiple-files`, `bad-file`,
    `no-section`, `multiple-sections`, `bad-section`, or `claude-md-not-a-file` (an entry named
    `CLAUDE.md` that is a symlink or anything other than a plain file).

    What the declaration changes: in a full-auto run (see [workflow.md](workflow.md)'s "Full
    auto"), the approval overlap clause, wave planning and rule (c) leave the declared file out of
    the overlap test, so lanes
    that share only that changelog build in parallel; and wherever the serial train's
    update-branch fallback runs (item 9's Autonomy mode, or a full-auto run), it gains a changelog
    route for the conflict that sharing creates. `changelog-merge.sh <base-tip>
    <head-oid> <head-branch>` reads the declaration from the **base tip's** tree (a lane that adds
    or removes the section cannot change what is settled), refuses unless the fetched
    `origin/<branch>` ref is exactly the head, and writes a merge commit — first parent the head, second the base tip —
    that is the base tip's tree, plus every path the lane changed at the lane's version, plus the
    declared file rebuilt as the base's own text with the lane's inserted block placed at the same
    edge of the section. It writes git objects only: no ref, no working-tree file, not the repo's
    own index. The caller pushes that commit without force, and CI plus the full merge floor still
    gate the merge. Every other case is a hold with a named reason, and the PR stays for a human
    (the list is not exhaustive): a path other than
    the declared file changed on both sides (a submodule pointer included, and a file against a
    directory of the same name), a path holding a control character, a lane change outside the
    section, a lane edit or deletion of an existing line in it, an insertion that is not at the top
    or bottom edge of the section's body, the section heading missing or repeated, a changelog that
    is not a plain file, holds a NUL byte or lacks a final newline, a new tree that differs from
    the base tip or the head in an unexpected path, a malformed or unreadable declaration, a failed
    git or build step, no single merge base, a moved or missing origin branch. Only a single contiguous insertion is settled; a changelog organised in subsections
    (Keep a Changelog's `### Added`) holds whenever the lane's bullet is not at an edge. The heading
    must already be there, exactly once, when a lane is cut: before it rebuilds the file, the script
    looks for it in the merge base, the lane's head and the base tip, so a release that retitles the
    heading should leave a fresh, empty one in the same commit, or the next full-auto wave can merge
    one PR that adds an entry and hold the others with `reason=section-missing`.

13. **Post-merge CI** (optional) — a section titled exactly "Post-merge CI" at any heading depth,
    whose first fenced block names the workflows whose push run the serial merge train waits for
    after each merge (item 9's Autonomy mode, or a full-auto run), for a repo whose PR checks do
    not run every suite:

        ## Post-merge CI

        ```
        workflow: selfcheck
        wait: 45
        on-red: issue
        ```

    `workflow:` appears one or more times, each a workflow `name:` of letters, digits, spaces and
    `. _ -`, 1 to 100 characters. `wait:` is optional, whole minutes from 1 to 60, default 30.
    `on-red:` is optional, at most once, `report` (the default) or `issue`. Blank lines and `#`
    comment lines are allowed; any other line, a bad value, a repeated `wait:` or `on-red:`, no
    `workflow:` line, or no fence makes the section malformed. It is read by the serial merge train
    (`skills/issue-cycle/references/serial-train.md`'s "Post-merge CI watch") and, for
    `on-red: issue`, by `issue-cycle`'s step 0 (`references/red-main.md`), both on Claude Code and
    never on Codex; no section means no watch, never an error, a malformed one stops a run that
    reaches the train (at the train's start in Autonomy mode, at the start of a full-auto run), and
    the doctor does not validate it. It needs the `Bash(forge.sh ci runs:*)` grant in
    `templates/repo-settings.json`; `on-red: issue` also uses that file's `ci run-log`,
    `ci rerun`, `issue list` and `issue create` grants.

    What the declaration changes: each merge waits, up to `wait` minutes, for the declared
    workflows' push run on the merge commit, so merges serialise at CI pace, and before the run's
    first merge the base tip's push run is checked the same way. In Autonomy mode a red,
    still-pending or unreadable result stops the train before any further merge or dispatch, and
    the run reports and releases its lock. With the default `on-red: report` it adds no label and
    files no issue. Only a full-auto run fixes a red forward, once, on a merge whose parent commit
    was green (see [workflow.md](workflow.md)'s "Full auto"); it ignores `on-red:`, and in it a
    run still pending when the wait is spent, any other result, a non-green base tip, or a failed
    query stops the run with a report. One exception to the base-tip stop, on the default branch:
    a `red` tip does not stop the PR that fixes an in-scope `red-main` issue (#806), which may
    merge onto it.

    With `on-red: issue`, on Claude Code, outside a full-auto run and on the default branch, a
    `red` push run is filed as one `red-main` issue without `no-plan`, so the planner takes it in
    the normal way. `issue-cycle` looks at the default branch's tip at its step 0, and the train's
    two checks file too. Both discovery scripts list such an issue first. In the serial merge
    train the PR that fixes it may merge although the base tip is `red` (`pending` and `unknown`
    still stop). A new fix issue is also labelled `needs-human` when a closed `red-main` issue's
    title carries today's or yesterday's UTC date. The label approves nothing and passes no floor
    check. Filing and the exception are prompt-enforced
    (`skills/issue-cycle/references/red-main.md`).

    The same step 0 also reads the newest scheduled run of each declared workflow (GitHub only; on
    GitLab it is reported as not supported). A first failed attempt is rerun once, its failed jobs
    and their dependencies, and a later cycle reads the result; a run that is still `failure` on a
    later attempt is filed as a `red-main` issue, as a red push run is. A first failed attempt whose
    preceding run failed on a later attempt is filed at once. So the harness may rerun
    failed jobs of a declared workflow: do not declare a workflow that deploys together with
    `on-red: issue`. A `cancelled` or `timed_out` run is neither rerun nor filed, and a run older
    than 14 days is ignored. The check is skipped while a maintainer's `red-main` issue is open.

    While a `red-main` issue by a maintainer is open, `merge-floor.sh` holds every PR into the
    default branch but the one whose issue it is (`fail=red-main`), Dependabot PRs included. The
    script reads the label and not this section, so the hold applies with or without
    `on-red: issue` and in a full-auto run too; a run on an integration base is not held. The
    serial merge train also does not evaluate or update the held PRs. An issue filed for a
    scheduled run holds them the same way. Removing the `red-main` label releases them.
14. **Forge** (optional) — a section titled exactly "Forge" at any heading depth, whose first
    fenced block holds one `host: github` (or `host: gitlab`) line naming the code forge this repo
    lives on, for a repo whose `origin` host `forge.sh` does not recognise (GitHub Enterprise, a
    self-managed GitLab, an SSH host alias). `host:` appears exactly once; blank lines and `#`
    comment lines are allowed, and a heading inside another section's fenced block is not a
    heading. Any other line (an unknown key), a block with no `host:` line, two `host:` lines, a
    host that is neither name, or a heading with no fenced block makes the section malformed
    (`unknown-key`, `no-host`, `multiple-hosts`, `bad-host` or `no-fence`), which stops every
    forge call with exit 3 and never falls through to the `origin` host. No section means the `origin` host decides, and the
    `HARNESS_FORGE` environment variable, when set to `github` or `gitlab`, wins over both. It is
    read by `bin/forge.sh` only (see [forge.md](forge.md)); the doctor reaches it through
    `forge.sh backend`, so a malformed section or an unrecognised `origin` host is a doctor
    `FAIL` naming the cause, and for a usable backend the doctor's `PASS` line names the
    backend and what chose it (on the experimental GitLab backend the doctor also checks four project
    settings; see "The GitLab mapping" in [forge.md](forge.md)). This repo's own `CLAUDE.md` needs
    none: its `origin` is on github.com.
15. **Full auto orders** (optional) — a section titled exactly "Full auto orders" at any heading
    depth, whose first fenced block (a backtick fence opened at column 0) names the app logins
    that may order a full-auto run and may declare how old an order can be (#702, ADR 0004):

        ```
        issuer: orders-app[bot]
        max-age-hours: 24
        ```

    `issuer:` appears one or more times, each a bot login: it starts with a letter or digit, then
    letters, digits, `. _ -`, 1 to 100 characters in all, then the literal suffix `[bot]` (a plain user login is malformed, so a user account
    of an app's slug can never be listed). `max-age-hours:` is optional, at most once, a whole
    number from 1 to 168, default 24. Blank lines and `#` comment lines are allowed; any other line
    (`unknown-key`), no `issuer:` line (`no-issuer`), an `issuer:` of another shape (`bad-issuer`),
    a `max-age-hours:` out of range or not a number (`bad-max-age`), two of them
    (`multiple-max-age`), or a heading with no such fenced block (`no-fence`) makes the section
    malformed, and every order run then reports `full auto: not applied` with that token. No
    section means no order is ever honoured, never an error. The doctor does not validate it. The
    heading and its block count only where the reader is sure of the markup: text inside an HTML
    comment, and inside a tilde fence or an indented or longer backtick fence, never opts the repo
    in, so commenting the section out revokes it. Put the section near the top of `CLAUDE.md`:
    a line above it that the reader cannot be sure of (a line starting with an HTML tag, an inline
    or indented fence, a fence behind a list marker, an unclosed `<!--`, or a control character
    other than a tab, such as a form feed, a lone carriage return or a NUL byte) makes the section
    `section-malformed` with `detail=ambiguous-markup` and `line=<n>` naming the first such
    line, or `not-opted-in` when no line from there on has the section's heading shape; a
    doubtful line after the section's block changes nothing.

    The section is read by `bin/full-auto-order.sh` only (the run's `references/full-auto.md`
    "When it applies" is where a run calls it), from `CLAUDE.md` at the default branch's tip on
    `origin`, by the commit's sha, after the script fetches that one ref. A working-tree edit, a
    local branch or a stale remote-tracking ref never supplies the issuer list. `CLAUDE.md` is a
    built-in governance path (item 10), so only the owner merges the section, and the owner's merge
    of it is the owner's delegation to the controller. It needs the `Bash(full-auto-order.sh
    consume:*)` grant in `templates/repo-settings.json`; Codex does not run the script, and its
    rules file forbids it.

    An order is an open issue that the controller creates with the app's installation token, so
    its author is the app's bot login (`<slug>[bot]`) and a bot account. It carries the label
    `no-plan` (so planning never picks it up) and a body of exactly this shape; the marker is
    line 1, and `repo:` and `scope:` are single column-0 lines:

        <!-- harness-full-auto-order -->
        repo: acme/widgets
        scope: milestone:v3.9.0

    Free text after those lines is allowed and never read. `repo:` names the repository as the
    forge spells it (`owner/name`, compared without regard to case), so an order is honoured only
    in the repository it was issued for. `scope:` is
    `milestone:<title>` (words of letters, digits, `. _ -` separated by single spaces, at most 100
    characters) or `#<n>` tokens separated by single spaces; it must equal the run's scope
    byte for byte. A `milestone:` scope leaves out, for the whole run, the issues on hold (`no-plan`)
    when it is resolved (see [workflow.md](workflow.md)'s "Full auto"). The controller then
    launches a headless run whose invocation names both, for example
    `run the cycle full-auto milestone:v3.9.0 order:812`.

    What the script checks before a run holds the grant (it stops at the first failure, and
    `full-auto.md` quotes its reason): the section, the order's author (not the run's own login,
    a bot, and listed), that it is an open issue of this repository (its url ends in
    `/<owner>/<name>/issues/<n>`) never closed before, carrying no consumption comment, labelled
    `no-plan`, never edited, with the marker and exactly one `repo:` and one `scope:` line, that the
    scope matches, and that it is no older than `max-age-hours` and not dated more than five
    minutes in the future. Only the
    script's `consume` mode grants: it posts a `<!-- harness-audit -->` consumption comment, closes
    the order and confirms its comment is the earliest. An order is single use. If the comment
    succeeds and the close fails, the order is burned and grants nothing; the controller issues a
    new one. A run records the grant as `full-auto order #<n> (<scope as ordered>)` with the
    order's url, issuer and creation date (see `references/full-auto.md` "Audit").

    **The honest limit.** The check is only as strong as the separation of the app's private key
    from the machine the run executes on: a run whose permissions reach the controller's secrets
    can forge an order, so those permissions must not include a tool that can read them. Anyone
    who can comment on an order can burn it, which is a denial of service and never a grant. Not
    verified live: the REST spelling of an app-authored issue's login, the app applying `no-plan`
    when it creates the order, and whether deleting a body edit from GitHub's edit history clears
    the last-edit time. The order binds to the repository the forge CLI resolves (`GH_REPO` can
    point it elsewhere than `origin`).

16. **Integration branches** (optional) — a section titled exactly "Integration branches" at any
    heading depth, the heading starting in column 0, whose first fenced block (a backtick fence
    opened at column 0) maps milestone titles to long-lived branches (#761,
    [ADR 0005](../adr/0005-integration-branches.md)):

        ```
        milestone: v5.0.0 = integration/v5.0.0
        ```

    **Running on a declared branch.** A run takes its base from its own invocation,
    `integration:<milestone title>` or plain words, once, at its step 0: `list` must hold the title
    and `ready` must pass, or the run stops (`reason=preflight`). That run cuts each issue's branch
    from the base, opens its PRs against it (`forge.sh change create --base`) and merges into it
    under the same floor (`merge-floor.sh <pr> --base <branch>`), and handles only the issues
    mapped to it. A run that names no base works on the default branch and leaves the mapped issues
    out, reporting each by number and branch. The procedure is
    `skills/issue-cycle/references/integration-branch.md`. The forge closes no issue on a merge into
    another branch, so `cleanup-after-merge.sh --fix` closes it from the PR's closing keyword. A
    full-auto run takes its base from its scope instead (a declared `milestone:` title, or the one
    base every `#<n>` issue is mapped to). The final pull request into the default branch is a
    person's: its head is `integration/<name>`, which the floor holds and `forge.sh change merge`
    refuses.

    **Creating a branch.** Only when a person asks, `integration-setup.sh --milestone <title>
    --branch integration/<name>` (run by the `harness-setup` skill) creates the branch at the
    default branch's tip and opens the pull request that adds the line here; a person merges it. No
    run calls it and no grant covers it. It needs the `Bash(integration-setup.sh:*)` entry in both
    the `allow` and `ask` lists of the settings template, and the Codex rules forbid it. A sync pull
    request (`claude/sync-<name>` into the branch) and the final one are opened only on a person's
    request too.

    Each line of the block is `milestone: <title> = <branch>`. Blank lines and lines starting with
    `#` are ignored. `<title>` is 1 to 100 characters, words of letters, digits, `.`, `_` and `-`
    separated by single spaces. `<branch>` is `integration/` and one segment that starts with a
    letter or digit and holds only letters, digits, `.`, `_` and `-`, at most 100 characters in
    all, with no `..` and no trailing `.` or `.lock`. Each title and each branch appears once.
    A section that breaks these rules is malformed, with one token: `no-fence`, `unknown-key`,
    `no-entries`, `bad-title`, `bad-branch`, `duplicate-title`, `duplicate-branch`,
    `repeated-section` or `ambiguous-markup`.

    The heading counts only where the reader is sure of the markup, and a section that is there but
    doubtful is malformed, never absent. A section wholly inside a closed HTML comment or a closed
    fence, with no doubtful line in it, is absent, so commenting it out removes it. A line the reader
    cannot be sure of (the same shapes as for item 15) makes the section `ambiguous-markup` when a
    heading-shaped line is at or after it, when it is inside the section before the block closes, or
    when it is met inside a comment or fence that already holds a heading-shaped line. So does a
    comment or fence that is never closed around a heading-shaped line.

    The only reader is `bin/integration-base.sh`. `list` reads `CLAUDE.md` from the default
    branch's tip on `origin`, by the commit's sha, after fetching that one ref, so a working-tree
    edit, a local branch or a tag never supplies the section; a `CLAUDE.md` symlink is followed one
    hop, as in item 10. It prints `integration=none`, `declared` with one `map: <branch> <title>`
    line per entry, `malformed` or `unreadable`. `for-issues <n>...` prints each issue's branch: the
    one mapped to its milestone's title, else the default branch. `ready <branch>` says whether the
    branch is on `origin` and its own `CLAUDE.md` reads as declared. `--check <file>` parses a
    plain file. The script's header holds the full grammar of arguments, output and exit codes. It
    needs the `Bash(integration-base.sh:*)` grant in `templates/repo-settings.json`.

    **The push guard** treats every `integration/*` destination like the default branch in a
    repository that has the heading (see [safety-model.md](safety-model.md)). **The doctor**
    reports each declared branch: whether it is on `origin`, whether its own `CLAUDE.md` holds the
    section, whether CI runs on pull requests against it (from the `on:` triggers in
    `.github/workflows`: yes, no or could not tell; always the last on GitLab) and whether it is
    protected (a WARN on Claude Code and a FAIL on Codex when it is not). A malformed section is one
    WARN naming the token; with no section the doctor prints nothing about it.
    `check-harness.sh --integration-branch integration/<name>` prints that report for one branch,
    declared or not. Protect each integration branch as you protect the default branch: branch
    protection is what stops a push the hook does not see.

The subagents read `CLAUDE.md` at the start of every task — it is the real input that makes
the harness work well in a given repo. Too little and they're guessing; too much and the
contract above drowns in restatement of what the file system, manifests, and linter config
already say. The items above are the floor, not a template to pad: leave out directory
tours, framework defaults, and formatter-enforced style, and keep the non-obvious — invariants,
why-this-way decisions, traps a fresh reader would hit — instead. `check-harness.sh` turns "too
much" into a mechanical proxy: it WARNs once `CLAUDE.md` passes 300 lines or 20,000 bytes,
pointing at the harness-setup skill's leanness audit — not at the contract items themselves.

## The LESSONS.md contract (project-owned)

`.claude/LESSONS.md` holds project-specific traps — CI quirks, fixture contracts, naming
conventions — that subagents repeatedly trip over. The skills inject relevant entries into every
subagent prompt and append new entries when a failure traces to a gotcha. **The file belongs to
the project, not this toolset**: each project keeps its own `LESSONS.md` (the doctor script
seeds an empty one on install). Format: 1–3 lines per entry, dated, written as an instruction
to a future agent. Because the harness appends lessons mid-run but never commits to the default
branch, uncommitted `LESSONS.md` changes are treated as benign everywhere the skills check for
a dirty tree, and ride along with the next harness commit — but a change that appears while an
implementer or verifier subagent dispatch is in flight is the subagent's, not the harness's, and
blocks the issue instead (the LESSONS.md dispatch guard, #323) —
unless the file already existed untracked before that dispatch started, in which case the guard
has no baseline to take and says so instead of blocking. Since #327, this untracked-baseline gap
no longer applies to an `Edit` or `Write` of `.claude/LESSONS.md` specifically: the
`hooks/claude-dir-guard.sh` `PreToolUse` hook denies that call outright for both roles, tracked or
not, with no orchestrator compare required. Since #340, `hooks/agent-boundary.sh` also denies an
implementer/verifier Bash redirection, `tee`, `cp`, `mv`, `cd`/`pushd`, or in-place `sed` that
targets a `.claude` path segment; since #387, it also denies a Bash call whose command word is an
interpreter or one-step writer (`python`, `perl`, `dd`, `install`, `ln`, and the rest of
`CLAUDE_CMDLINE_WRITE_COMMANDS`) when that same command text names a `.claude` path segment
anywhere — closing most of the Bash-issued write route into `.claude/LESSONS.md` for those two
roles specifically. The dispatch guard above is still the only control on the remaining Bash
writers (a writer outside that vocabulary, a script file whose own contents name the path, or a
variable-built or glob path), and still carries the untracked-baseline gap for those.

Under a Merge autonomy policy (#307, ADR 0001 decision 9), a harness PR that carries a lesson
this way is not automatically held by the *Never the governance surface* rule just because it
touches `.claude/`: `skills/issue-cycle/SKILL.md`'s *Lesson-append carve-out* releases it only
when `bin/merge-floor.sh`'s governance-path read (#324) establishes `.claude/LESSONS.md` as the
PR's sole governance-surface path, the diff is a pure
end-of-file append (no deleted or changed lines) of at most 40 added lines with no `<!--` in
them, and the added lines, read as data, judge as only a project gotcha — any doubt holds the
PR. Editing, reordering, or deleting an existing entry still holds it, as does any other
`.claude/` change, exactly as before. Every carve-out merge is quoted word for word in the cycle
report and in a durable `<!-- harness-audit -->` issue comment, so a released lesson is never
merged silently.

## The BASELINE.md contract (machine-local)

`.claude/BASELINE.md` records the last **known-green** run of the verification commands on one
branch, the default branch or a run's integration base (item 16): the full commit SHA it ran on
(`- commit:`), the branch (`- branch:`, read as the default branch when the line is missing), the
date, and each command's outcome ("pytest: 631 passed"). It is what makes "the suite was green at N before my change" a checkable fact
across sessions rather than a memory of one chat. Written by `harness-setup`, refreshed
automatically by the implementer/cycle pre-flight whenever the run's base branch has moved past
the recorded commit or is another branch than the recorded one (green → new baseline; red → the
run stops, because a broken base makes every
failure unattributable — that's also the mechanical "two green PRs can still compose badly"
check — except that a full-auto run fixes forward one red it can pin on its own merge,
[workflow.md](workflow.md)'s "Full auto"). It is **machine-local state, not a project document**: keep it gitignored
(`harness-setup` adds the entry; the doctor warns if it's missing or tracked), and never edit
it by hand. `harness-setup` and the implementer/cycle refresh both always write the full SHA; the
doctor's compare against it, with the recorded branch's tip on `origin`, tolerates an
abbreviated recorded value of 7 or more hex characters as a prefix of that tip.
