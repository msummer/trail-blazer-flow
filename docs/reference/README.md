# Reference documentation

The top-level [README](../../README.md) is the guide: what the harness is, how to get started, the
day-to-day recipes, and how to turn on autonomous mode. This directory is the detailed spec behind
it: every mechanism, guarantee, and honest limit, stated precisely enough to check against the
code. Read the README first; come here when you need the exact rule.

| File | What it covers |
|---|---|
| [workflow.md](workflow.md) | Every stage in detail: kickoff, planning, approval, implementation, resilience, post-merge cleanup, the cycle, full auto, the test ratchet, working from the phone, the stop switch, and the full label lifecycle |
| [claude-md-contract.md](claude-md-contract.md) | The sections your repo's `CLAUDE.md` can declare (items 1–16, including every autonomy policy and its hard floor, the "Forge" section, the "Full auto orders" section and the "Integration branches" section), plus `LESSONS.md` and `BASELINE.md` |
| [forge.md](forge.md) | The forge layer (ADR 0003): `forge.sh`, its verbs and their arguments and output shapes, exit codes, how the backend is chosen, the GitHub mapping, the GitLab mapping, and the permission model |
| [gitlab.md](gitlab.md) | The GitLab setup guide: what is supported, sign-in, the project settings, running the doctor, the token, and known limits |
| [settings.md](settings.md) | The per-repo `.claude/settings.json`: every grant and deny, and what the doctor checks |
| [safety-model.md](safety-model.md) | The permission model, the five `PreToolUse` hooks, verdict and approval provenance, trust gates on comments and issue authors, and the single-flight lock |
| [architecture.md](architecture.md) | Repository layout, the model tiering, and the plugin/consumer boundary |
| [tracker.md](tracker.md) | The opt-in live tracker: the page, the "Tracker" section, `tracker-sync.sh`, the snapshot schema, hand-written sections, the narrative, where it runs, and its limits |
| [codex.md](codex.md) | Installing and running this plugin on the Codex CLI: `codex-setup.sh`, the rules file, contract loading, `--check` drift, the lock's Codex owner contract, how the skills run on Codex (scripts, the lock, dispatch, the hook canary, git writes), the support matrix, scheduling unattended runs (`bin/codex-scheduled-run.sh`, macOS), removing the Codex layer, and the honest limits (per the v3.0.0 release gate and the unattended-runs live gate, ADR 0002 amendments (3) and (5)) |

Decisions about where the harness is heading, rather than how it behaves today, are recorded as
ADRs in [`docs/adr/`](../adr/README.md). Per-PR history lives in [`CHANGELOG.md`](../../CHANGELOG.md).

## Where each section lives

Text in these files often points at another section by its quoted name. This table maps each name
to its file.

| Section | File |
|---|---|
| "Starting a new project", "Planning", "Approval", "Implementation", "Resilience: checkpointing, retries, and the dispatch ledger", "After the human merges", "The steady state, as one command", "Full auto (one run, a named scope)", "Integration branches", "The test-suite ratchet", "Working the human gates from the phone" (with its "Returning to a laptop" and "Stopping a cycle" paragraphs), "Label lifecycle" | [workflow.md](workflow.md) |
| "The CLAUDE.md contract" (items 1–16: "Plan auto-approval policy", "Merge autonomy policy", "Post-merge verification", "Test-suite ratchet policy", "Autonomy reserve", "Autonomy decision record", "Autonomy mode", "Governance paths", "Tracker", "Append-only changelog", "Post-merge CI", "Forge", "Full auto orders", "Integration branches"), "The LESSONS.md contract", "The BASELINE.md contract" | [claude-md-contract.md](claude-md-contract.md) |
| "The forge layer" (with its verbs, arguments, output, exit codes, backend choice, GitHub mapping, GitLab mapping, and permissions) | [forge.md](forge.md) |
| "GitLab" (with its "Status", "What is supported", "Set up", "What stays the same", "The token" and "Known limits" sections) | [gitlab.md](gitlab.md) |
| "The per-repo settings file" | [settings.md](settings.md) |
| "Safety model" (with its "Five PreToolUse hooks", "Known gaps", "Known over-blocks", "Live-probe record", "Verdict provenance", "Approval provenance", and "One active cycle per checkout" paragraphs) | [safety-model.md](safety-model.md) |
| "What's in here", "The model tiering", "Distribution" | [architecture.md](architecture.md) |
| "Support matrix", "Setup", "What `codex-setup.sh` writes", "Rules", "Contract loading", "Upgrades and `--check`", "The doctor on Codex", "Lock owner on Codex", "Trust steps", "Scheduling unattended runs (macOS)", "Removing the Codex layer", "Running the skills on Codex", "Honest limits" (Codex) | [codex.md](codex.md) |
| "Prerequisites", "Windows", "Getting started", "Updating", "Working on the harness itself" | the top-level [README](../../README.md) |
| "Durable escalation", "Resilient dispatch" | [`skills/issue-implementer/SKILL.md`](../../skills/issue-implementer/SKILL.md) |
