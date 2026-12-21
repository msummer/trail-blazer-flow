# The forge layer

> Part of the [reference documentation](README.md). A quoted section name such as "Safety model"
> or "The CLAUDE.md contract" refers to a heading in this reference set or in the top-level
> [README](../../README.md) — the [index](README.md#where-each-section-lives) says which file holds it.

The forge layer is the one place the harness talks to the code host
([ADR 0003](../adr/0003-forge-layer.md)). A harness script runs `bin/forge.sh <group> <verb> …`
instead of calling `gh` itself; `forge.sh` validates the call, chooses the backend, and runs that
backend, `bin/forge-<name>.sh`, which turns the verb into the host's own command. Today there is one
backend, GitHub (`bin/forge-github.sh`), and one script on the layer, `bin/find-planning-work.sh`.
The GitHub backend issues the same `gh` argument lists the script used to issue inline, retries
included (the retries stay in the caller). A new verb, argument value or output shape is recorded
here in the same pull request that adds it.

## Invocation

```
forge.sh issue list --state open [--label <name>]... [--without-label <name>]...
                    --json <fields> [--limit <n>] [--jq <filter>]
forge.sh issue view <number> --json <fields>
forge.sh issue authors
forge.sh issue label-events <number> <label>
forge.sh backend
```

Anything else exits 2 (see "Exit codes"). On Claude Code `bin/` is on the PATH, so a script calls
`forge.sh`; a harness script that needs it resolves it from **its own directory** instead, never from
the PATH (see "Own-directory resolution").

## Verbs

| Verb | Arguments | stdout |
|---|---|---|
| `issue list` | `--state open` (required, once); `--label <name>` and `--without-label <name>` (each repeatable, any order); `--json <fields>` (required, once); `--limit <n>`; `--jq <filter>` (each at most once) | JSON array of issues with the requested fields; with `--jq`, whatever the filter prints, one line per output value |
| `issue view` | `<number>` then `--json <fields>` | one JSON object with the requested fields |
| `issue authors` | none | one line per open issue, pull requests excluded: `<number> <association> <login>` (association `MISSING`, login `unknown` when the forge omits it) |
| `issue label-events` | `<number> <label>` | one line per label event (the label added or removed) naming `<label>` on that issue: its timestamp |
| `backend` | none | the chosen backend's name, one line |

Argument rules, all checked by `forge.sh` before any backend runs:

- `<name>`, a label, matches `[A-Za-z0-9][A-Za-z0-9._-]*`. It is spliced into a search query and a
  filter, so a space, a colon, a quote or a leading dash is refused rather than escaped.
- `<number>` and `<n>` are digits only. `<fields>` is a comma-separated list of
  `[A-Za-z0-9_,]` characters; the field **names** are not checked here, so an unsupported field
  reaches the backend and the host rejects it.
- `--state` takes `open` only. Repeated `--label` means every label must be present; repeated
  `--without-label` means none may be present. Flags may come in any order, and the order of the
  label flags is the order they are applied in.
- `--search` is not an argument. A caller states intent (a state and labels); the backend builds
  whatever query language its host needs.
- A flag with no value, an unknown flag, a repeated single-use flag, and an unknown group or verb
  are refused.

**Output shapes.** `issue list` and `issue view` print JSON, with the field names and value shapes
the host's own command prints for the same `--json` list. `issue list --jq`, `issue authors` and
`issue label-events` print text lines, because they hand a filter's output through unchanged. The
line formats are the ones in the table. **Timestamps** in a `label-events` line are UTC and
whole-second, `YYYY-MM-DDTHH:MM:SSZ`; the harness compares them as strings.

**Streams.** stdout carries the verb's output only; diagnostics go to stderr. `forge.sh` writes no
file and the GitHub backend suppresses nothing, so a caller that wants a quiet failure redirects
stderr itself.

## Exit codes

| Code | Meaning |
|---|---|
| 0 | Success. `forge.sh backend` exits 0 only when a backend is chosen and installed |
| 2 | Usage error: an unaccepted shape (a reason on stderr, nothing on stdout, no backend run). Also the status of a backend that refuses a verb it does not implement |
| 3 | No usable backend: a bad `HARNESS_FORGE` value, a malformed `## Forge` section, an unknown or absent `origin` host, or a backend that is not installed. One stderr message names the three ways to fix it (`HARNESS_FORGE`, the `## Forge` section of `CLAUDE.md`, the `origin` host) |
| anything else | The backend's own status — for GitHub, `gh`'s (1, 2 and 4 are all possible), so a caller treats any non-zero status of a verb as a failure and uses `forge.sh backend` to tell a missing backend from an outage |

## Backend choice

The first rung that answers wins:

1. **`HARNESS_FORGE`**, exactly `github` or `gitlab`. An empty value counts as unset; any other
   value exits 3.
2. **The `## Forge` section** of the repository's `CLAUDE.md` (contract item 14 in
   [claude-md-contract.md](claude-md-contract.md)): the first fenced block under a `Forge` heading
   at any `#` depth holds exactly one `host: github|gitlab` line. A heading inside another
   section's fenced block is not a heading. A malformed section exits 3 with one of the reason
   tokens `no-fence`, `unknown-key`, `no-host`, `multiple-hosts` or `bad-host`, and **never falls
   through** to the `origin` host.
3. **The `origin` remote's host**, compared exactly and case-insensitively: `github.com` is
   `github`, `gitlab.com` is `gitlab`. Both `scheme://[user@]host[:port]/…` and scp-style
   `[user@]host:path` URLs are read. A lookalike (`github.com.evil.example`, `notgithub.com`)
   does not match; a repository with no `origin` or no repository at all has no host.

Nothing read from `CLAUDE.md` or the URL is executed: each only picks between two fixed names. A
chosen name whose `bin/forge-<name>.sh` is missing or not executable (`gitlab` today) exits 3 with
"not installed". A consumer on GitHub Enterprise or an SSH host alias adds a `## Forge` section
with `host: github`, or sets `HARNESS_FORGE=github`.

**The up-front check.** A script that moves onto the layer runs `forge.sh backend` once before any
query. Callers discard stderr and retry a failed query after a backoff, so an unusable backend that
only surfaced inside a query would be read as an outage and reported as an empty result.
`find-planning-work.sh` exits 2 when the check fails, printing forge.sh's message and its own line,
and queries nothing.

## Own-directory resolution

`forge.sh` runs `forge-<name>.sh` from its own directory only, and `find-planning-work.sh` runs
`forge.sh` from its own directory only: a same-named file earlier on the PATH, such as one a
subagent wrote into the workspace, is never run. A fixture that copies a script copies the forge
files beside it.

## The GitHub mapping

| Verb | `gh` command |
|---|---|
| `issue list` | `gh issue list --search "<q>" --json <fields>`, then `--limit <n>` if given, then `--jq <filter>` if given |
| `issue view` | `gh issue view <number> --json <fields>` |
| `issue authors` | `gh api "repos/{owner}/{repo}/issues?state=open&per_page=100" --paginate --jq <filter>`, the filter dropping pull requests and printing the three fields above |
| `issue label-events` | `gh api "repos/{owner}/{repo}/issues/<number>/events?per_page=100" --paginate --jq <filter>`, the filter keeping the `labeled` and `unlabeled` events whose label is `<label>` and printing `.created_at` |

`<q>` is `is:open is:issue` followed by ` label:<name>` for each `--label` and ` -label:<name>` for
each `--without-label`, in the order the flags were given, passed as one argument. Both `--paginate`
filters run once per page (as one array document), so each starts with `.[] | `. Limits such as the
number of comments `issue list --json comments` returns per issue are `gh`'s own.

## Permissions

`templates/repo-settings.json` allows `forge.sh` one verb at a time —
`Bash(forge.sh issue list:*)`, `Bash(forge.sh issue view:*)`, `Bash(forge.sh issue authors:*)` and
`Bash(forge.sh issue label-events:*)` — and never as `Bash(forge.sh:*)`, so a later write verb is
not granted by default. A backend takes no entry: only `forge.sh` runs it. The Codex rules file
mirrors this with four three-token `prefix_rule`s and a `host_executable` pin for `forge.sh`, and
never gates a backend. The gate's `bin/` bijection (assertion 2.4) accepts either entry form,
exempts `bin/forge-*.sh`, and fails a script that has both a blanket and per-verb entries.

`hooks/agent-boundary.sh` does not yet deny `forge.sh`, so the implementer and verifier subagents,
which inherit the allow list, can run the read verbs; see "Known gaps" in
[safety-model.md](safety-model.md). Upgrading consumers re-copy the permissions block (the doctor
WARNs about the missing entries) and, on Codex, re-run `codex-setup.sh`.
