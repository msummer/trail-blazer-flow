# The per-repo settings file

> Part of the [reference documentation](README.md). A quoted section name such as "Safety model"
> or "The CLAUDE.md contract" refers to a heading in this reference set or in the top-level
> [README](../../README.md) — the [index](README.md#where-each-section-lives) says which file holds it.

Plugins cannot ship permission rules, so each target repo keeps a thin, checked-in
`.claude/settings.json` — start from `templates/repo-settings.json`. It pre-allows the harness
scripts (bare names — `bin/` is on the PATH; `forge.sh` one verb at a time, never as a
blanket `Bash(forge.sh:*)` entry, and no entry for a `forge-*.sh` backend — see
[forge.md](forge.md#permissions); `Bash(full-auto-order.sh consume:*)` covers the full-auto order check's `consume` mode, the one
mode a skill runs: it writes one comment and closes the order, after every check has passed, and
the read-only `check` mode has no entry), the `git` commands the orchestrator runs,
Edit/Write, the build/test runners, carries the deny-list (no merge, no force-push, no
`reset --hard`) and an `ask` list of one entry, `Bash(integration-setup.sh:*)`. Its code-host calls are all `forge.sh` entries; it allows no host CLI command.
The two merge denies, `Bash(gh pr merge:*)` and `Bash(forge.sh change merge:*)`, are the
merge-autonomy off-switch: they ship on, and lifting them (both) is a human edit reserved for repos
that define a CLAUDE.md merge autonomy policy. The orchestrator merges with `forge.sh change
merge`, which also refuses by itself, with exit 5, while a settings file it reads denies either
spelling — see [forge.md](forge.md#change-merge-and-the-settings-check) for which files, and its
limits.
`Bash(codex-scheduled-run.sh:*)` (#427) sits in both lists: the allow entry exists only for the
`bin/` bijection, and the deny, which takes precedence (see "Safety model"), keeps any Claude Code
session from launching a scheduled Codex run.
`Bash(integration-setup.sh:*)` (#761, ADR 0005) also sits in two lists. The script creates an
integration branch and opens the pull request declaring it, only when a person asks. Its pushes are
made inside the script, where the push guard does not judge them, so the `ask` entry makes Claude
Code ask the person before each call, whatever the allow entry says; under
`--permission-prompts none` that prompt is a denial. The doctor WARNs when either entry is
missing. Nothing mechanical proves that a person typed the request: the script's refusal while a
run holds the lock, this confirmation and the skills' rule are what keep a run from calling it.
`Bash(forge.sh change edit:*)` lets the orchestrator refresh a PR body it already opened — writing
in filed follow-up issue numbers, and replacing the verifier status line and mutation-probe line
with a fresh verdict's after a CI-fix round; the layer has no verb that comments on a PR — the
verifier's verdict is archived on the *issue* instead (`Bash(forge.sh issue comment:*)`), which is
also where the merge floor reads it back with one issue read.
`Bash(forge.sh ci runs:*)` is used by the serial merge train's post-merge CI watch (item 13; an
Autonomy-mode train or a full-auto run) and, with item 13's `on-red: issue`, by `issue-cycle`'s
step 0 checks of the default branch's tip and of its newest scheduled run; it is read-only, and
without it the watch stops the run naming the grant (the step 0 checks report it and continue).
`Bash(forge.sh ci rerun:*)` is used only by the scheduled-run check, to rerun once the failed jobs
of a run that failed on its first attempt. It starts CI jobs with the workflow's own
rights; without it the rerun is prompted for or denied, and is reported.
`Bash(forge.sh change update-branch:*)` is used by the serial merge train's update-branch fallback
(item 9; a full-auto run reuses it) and, on a person's request, once on the sync pull request of an
integration branch (#761). It merges the change's base branch (the default branch, or an integration
branch) into the pull request's own branch (the verb takes no `--rebase`), never touches the base
branch itself, and is refused for a change whose head is an integration branch.
`Bash(changelog-merge.sh:*)` is used by that fallback's changelog route (item 12): the
script builds the merge-from-base commit, and the orchestrator pushes it with the existing
`Bash(git push:*)` grant, never forced. `Bash(plan-overlap.sh:*)` is used by the planner's overlap
flag and auto-approval check (#784), the implementer's worktree-parallel eligibility check and a
full-auto run's waves (#756; see [workflow.md](workflow.md), "Overlap check"). It is read-only and
reads the "Append-only changelog" declaration by running `changelog-merge.sh` itself. Without the
grant a run builds sequentially, and auto-approves no plan while another is pending; in a full-auto
run that applies while a plan outside the scope is pending.
`Bash(integration-base.sh:*)` (#761) covers the reader of the "Integration branches" section
(item 16). It writes nothing in the working tree or on the forge; the one change it makes is the
remote-tracking update of the ref it fetches. In a repository with the section, a run calls it to
choose its base and to leave out the issues of other bases; the merge floor runs it from its own
directory. The same
file also carries the non-permission keys a clone needs to bootstrap
the plugin — `extraKnownMarketplaces` (auto-registering + auto-updating the marketplace) and
`enabledPlugins` — covered in the README's [Getting started](../../README.md#getting-started). Four grants exist solely for the
resilience mechanism (see "Resilience: checkpointing, retries, and the dispatch ledger"):
`Bash(sleep:*)` (the retry ladder's backoff waits), `Bash(date:*)` (duration reporting in the
summary table — advisory only, its absence just costs `duration: unknown`),
`Bash(git reset --soft:*)` and `Bash(git merge-base:*)` (collapsing a run's WIP checkpoints into
one clean commit before the PR — `git reset --soft` never touches the working tree, only where
HEAD points; see "Safety model"). Worktree-parallel mode's `git -C <worktree> <subcommand>`
commands (see the `issue-implementer` skill's `references/worktree-mode.md`) are approved by a
plugin-shipped `PreToolUse` hook instead of a permission grant — through v2.3.0 the template
shipped nine `Bash(git -C * <sub> *)` allow entries for this, but a `*` before the subcommand
also matches any option inserted at that position (`-c core.pager=…`, `--exec-path=…`) and
approves it without a prompt, which Claude Code 2.1.246 started warning about at startup, and no
rewrite of the rule closes the gap — there is no "exactly one token" rule syntax. `hooks/`
ships a guard script instead (see "Safety model" for its contract and the fail-safe design).
Separately, the seven bare `git` deny entries above each gained a
`git -C * …` mirror, so a worktree-mode command can't slip past a guard the bare form already
stops — see "Safety model" for why the mirror matters. Two of those seven bare denies
(`branch -D main` and `push origin main`) name the default branch literally, so they guard
nothing on a repo whose default branch isn't `main` (`master`, `trunk`, `develop`, ...);
`check-harness.sh` derives the guarded operations from the template itself, checks them against
this repo's actual default branch, and — when coverage is missing — names the exact bare and
`-C` deny entries to add. The template allows `pnpm`, `npm`,
`yarn`, and `pytest`; if your repo uses a
different toolchain, add it — the doctor warns when it detects a toolchain no settings file's
allow-list covers — e.g.:

```json
"Bash(make:*)", "Bash(cargo:*)", "Bash(go:*)", "Bash(just:*)"
```

That bare-name check is a regex match prefix-anchored at `^Bash(` against the allow-list entries
across all three settings files (the same three-file union named in "The CLAUDE.md contract" item
5 above) — a grant
in `.claude/settings.local.json` or your user-level settings file counts too, not just
`.claude/settings.json` — and doesn't cover a *path-qualified* verification interpreter (e.g.
`api/.venv/bin/python`, as worktree-parallel mode's per-checkout virtualenvs require) — those need
their own literal-path allow entry (`Bash(<repo>/api/.venv/bin/python:*)`) instead of, or in
addition to, the bare `Bash(python:*)` form. When CLAUDE.md's verification scope names such a
path, `check-harness.sh` looks for a matching literal-path grant across all three settings files
and WARNs with the exact entry to add if none exists — the shell resolves an absolute venv path
just fine, but Claude Code's permission match is a literal prefix test, so a bare-name grant can't
produce a false reassurance for a path-qualified interpreter it doesn't actually cover.

`check-harness.sh` reads these files exclusively with `jq`, matching literal entries in the
`permissions.allow`/`permissions.deny`/`permissions.ask` arrays it parses out — never a raw-text search of a whole
file, which could be fooled by a rule merely mentioned in an unrelated string (a comment, an
`env` value) or by a deny-side entry that a whole-file search can't tell apart from an allow-side
one. Every check here — the harness-script sentinel, template drift, the stale-`-C`-allow WARN,
and default-branch guard coverage — stays scoped to `.claude/settings.json` by design: they judge
the shared, checked-in file, not effective permission. The exceptions need *effective* state
across all three files: the toolchain bare-name check above, the path-qualified interpreter
probe, the merge-autonomy verdict (see "The CLAUDE.md contract" item 5), the post-merge
allow-entry check, the `disableAllHooks` WARN, and (#311, only in "Autonomy mode" item 9's
autonomous mode) the informational `permissions.defaultMode` report, which reads a SANITISED
bare word from all three files, including the user-level one, and never prints an allow/deny
entry from any of them. `settings.local.json` is machine-local (may hold
secrets) — never commit it.
