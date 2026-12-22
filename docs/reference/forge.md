# The forge layer

> Part of the [reference documentation](README.md). A quoted section name such as "Safety model"
> or "The CLAUDE.md contract" refers to a heading in this reference set or in the top-level
> [README](../../README.md) — the [index](README.md#where-each-section-lives) says which file holds it.

The forge layer is the one place the harness talks to the code host
([ADR 0003](../adr/0003-forge-layer.md)). A harness script runs `bin/forge.sh <group> <verb> …`
instead of calling `gh` itself; `forge.sh` validates the call, chooses the backend, and runs that
backend, `bin/forge-<name>.sh`, which turns the verb into the host's own command. Today there is one
backend, GitHub (`bin/forge-github.sh`), and twelve scripts on the layer:
`bin/find-planning-work.sh`, `bin/find-implementation-work.sh`, `bin/harness-status.sh`, the doctor,
`bin/check-harness.sh`, the merge path, `bin/merge-floor.sh` and `bin/check-decision-record.sh`, the
post-merge cleanup, `bin/cleanup-after-merge.sh`, the tracker projection, `bin/tracker-sync.sh`, the
Codex wrapper, `bin/codex-scheduled-run.sh`, label setup, `bin/setup-labels.sh`, and the stop switch,
`bin/harness-stop.sh`, and the full-auto order check, `bin/full-auto-order.sh`. No `bin/` script but
the backend runs the host's own CLI.
The GitHub backend issues the same `gh` argument lists the script used to issue inline, retries
included (the retries stay in the caller). A new verb, argument value or output shape is recorded
here in the same pull request that adds it.

## Invocation

```
forge.sh issue list --state open [--label <name>]... [--without-label <name>]...
                    --json <fields> [--limit <n>] [--jq <filter>]
forge.sh issue list --direct --state open|closed [--label <name>]...
                    --json <fields> [--limit <n>] [--jq <filter>]
forge.sh issue view <number> --json <fields> [--jq <filter>]
forge.sh issue create --title <text> --body <text> [--label <name>]...
forge.sh issue authors
forge.sh issue label-events <number> <label> [--added-and-closed]
forge.sh issue comment-updated <comment-id>
forge.sh issue comment <number> --body <text>
forge.sh issue label-add <number> <label>
forge.sh issue label-remove <number> <label>
forge.sh issue close <number>
forge.sh issue provenance <number>
forge.sh issue body-edited <number>
forge.sh auth check
forge.sh auth whoami
forge.sh repo info --json <fields> [--jq <filter>]
forge.sh repo protection <owner/name> <branch> [--rules]
forge.sh label list --json <fields> [--limit <n>] [--jq <filter>]
forge.sh label ensure <name> --color <hex6> --description <text>
forge.sh milestone list <owner/name>
forge.sh snapshot branch <owner/name> <branch>
forge.sh snapshot checks|tree|blob <owner/name> <sha>
forge.sh snapshot issues --state open|closed [--milestone <n> | --closed-since <YYYY-MM-DD>]
                         --limit <n> --json <fields>
forge.sh snapshot changes --state open|all --limit <n> --json <fields>
forge.sh change list --state open|all --json <fields> [--limit <n>]
forge.sh change view <number> --json <fields>
forge.sh change view --branch <branch> --json <fields> [--jq <filter>]
forge.sh change checks <number> --json <fields>
forge.sh backend
```

Anything else exits 2 (see "Exit codes"). On Claude Code `bin/` is on the PATH, so a script calls
`forge.sh`; a harness script that needs it resolves it from **its own directory** instead, never from
the PATH (see "Own-directory resolution").

## Verbs

| Verb | Arguments | stdout |
|---|---|---|
| `issue list` | `--state open` (required, once); `--label <name>` and `--without-label <name>` (each repeatable, any order); `--json <fields>` (required, once); `--limit <n>`; `--jq <filter>` (each at most once) | JSON array of issues with the requested fields; with `--jq`, whatever the filter prints, one line per output value |
| `issue list --direct` | `--direct` (once, no value); `--state open` or `--state closed` (required, once); `--label <name>` (repeatable); `--json <fields>` (required, once); `--limit <n>`; `--jq <filter>` (each at most once). `--without-label` is refused | JSON array of issues with the requested fields, filtered by the host's own state and label filters instead of a built search query |
| `issue view` | `<number>` then `--json <fields>`, then optionally `--jq <filter>` (non-empty) | one JSON object with the requested fields; with `--jq`, whatever the filter prints |
| `issue create` | `--title <text>` and `--body <text>` (each non-empty, one argument, once), then `--label <name>` (repeatable) | the host's own output, passed through unchanged: for GitHub, the new issue's url, one line |
| `issue authors` | none | one line per open issue, pull requests excluded: `<number> <association> <login>` (association `MISSING`, login `unknown` when the forge omits it) |
| `issue label-events` | `<number> <label>` | one line per label event (the label added or removed) naming `<label>` on that issue: its timestamp |
| `issue label-events` | `<number> <label> --added-and-closed` | one line per event that is either an addition of `<label>` (never a removal) or a close of the issue: `<event> <timestamp> <actor>`, event `labeled` or `closed`, actor `unknown` when the event carries none |
| `issue comment-updated` | `<comment-id>` | the comment's last-edit timestamp, one line, or nothing at all when the host reports none |
| `issue comment` | `<number>` then `--body <text>` (the text is not empty and is one argument, however many lines it holds) | one opaque reference to the new comment; a caller may hold it or hand it back but never parses it. The GitHub backend passes the command's stdout through unchanged |
| `issue label-add` | `<number> <label>` | stdout is not part of the contract |
| `issue label-remove` | `<number> <label>` | stdout is not part of the contract |
| `issue close` | `<number>` | stdout is not part of the contract |
| `issue provenance` | `<number>` | one JSON object, `{number, url, is_pull_request, state, created_at, author_login, author_is_bot, labels, body}`: the issue's number and url, whether the number names a pull request, its state, creation time (UTC, `YYYY-MM-DDTHH:MM:SSZ`), the author's login as the forge spells it (`""` when absent; an app's login is expected to be `<slug>[bot]`, not yet probed live for an app-authored issue) and whether it is a bot, the label names as an array, and the body (`""` when absent) |
| `issue body-edited` | `<number>` | one JSON object, `{number, last_edited_at}`: the issue's number, and the time its body was last edited (`null` for a body never edited). A caller requires the object, the number it asked for and the `last_edited_at` key, so an empty reply or one carrying no issue is never read as "never edited". The call fails (non-zero exit) for a number that names no issue or names a pull request |
| `auth whoami` | none | the login the forge CLI is authenticated as, one line |
| `auth check` | none | whatever the forge CLI's own status command prints (for GitHub, gh's account and token-scope report, passed through unchanged; discard it and never log it); the exit status says whether the forge CLI is installed and authenticated |
| `repo info` | `--json <fields>` (required, once); `--jq <filter>` (at most once) | the repository's requested fields as JSON; with `--jq`, whatever the filter prints |
| `repo protection` | `<owner/name> <branch>`, then optionally `--rules` | the branch's protection document as JSON; with `--rules`, the JSON array of rules in force on the branch. The call fails when there is no such document |
| `label list` | `--json <fields>` (required, once); `--limit <n>`, `--jq <filter>` (each at most once) | the repository's labels as JSON with the requested fields; with `--jq`, whatever the filter prints |
| `label ensure` | `<name>`, `--color <hex6>` (six hex digits, no `#`), `--description <text>` (one argument, non-empty) | stdout is not part of the contract; the label exists with that colour and description afterwards, created or updated |
| `milestone list` | `<owner/name>` | the repository's open milestones as one JSON array, first 100 |
| `snapshot branch` | `<owner/name> <branch>` | the branch's JSON document |
| `snapshot checks` | `<owner/name> <sha>` | the commit's check runs as one JSON document, first 100 |
| `snapshot tree` | `<owner/name> <sha>` | the commit's or tree's full recursive file tree as one JSON document |
| `snapshot blob` | `<owner/name> <sha>` | the blob's JSON document (its content base64-encoded) |
| `snapshot issues` | `--state open` or `--state closed`, then optionally `--milestone <n>` or `--closed-since <YYYY-MM-DD>` (not both), then `--limit <n>` and `--json <fields>`, in that order | JSON array of issues with the requested fields |
| `snapshot changes` | `--state open` or `--state all`, `--limit <n>`, `--json <fields>`, in that order | JSON array of changes with the requested fields |
| `change list` | `--state open` or `--state all` (required, once); `--json <fields>` (required, once); `--limit <n>` (at most once) | JSON array of changes (pull requests), the open ones or every state, with the requested fields |
| `change view` | `<number>` then `--json <fields>` | one JSON object with the requested fields of that change; any field list is passed through, with no bundling and no fixed field set |
| `change view --branch` | `--branch <branch> --json <fields>`, then optionally `--jq <filter>` | the same, for the change whose head is `<branch>`; with `--jq`, whatever the filter prints |
| `change checks` | `<number>` then `--json <fields>` | the JSON array of the change's checks with the requested fields, or exactly `none` (one line, exit 0) when the change has no checks at all |
| `backend` | none | the chosen backend's name, one line |

Argument rules, all checked by `forge.sh` before any backend runs:

- `<name>`, a label, matches `[A-Za-z0-9][A-Za-z0-9._-]*`. It is spliced into a search query and a
  filter, so a space, a colon, a quote or a leading dash is refused rather than escaped.
- `<number>` and `<n>` (an issue or change number included) are digits only. `change view` and
  `change checks` take exactly the number, `--json` and the field list, in that order, and nothing
  else; `change view --branch` takes the branch, `--json`, the field list and optionally `--jq` and
  a filter, in that order, and a branch of digits only is refused (it would read as a number).
  `issue comment` takes the number, `--body` and a non-empty text; `issue create` takes `--title` and
  `--body`, each with a non-empty text, then any number of `--label <name>`; `issue label-add` and
  `issue label-remove` take the number and one label; `issue close`, `issue provenance` and `issue body-edited` take the number alone, and `auth whoami`
  takes nothing.
  `<fields>` is a comma-separated list of
  `[A-Za-z0-9_,]` characters; the field **names** are not checked here, so an unsupported field
  reaches the backend and the host rejects it.
- `--state` takes `open` only, except that `issue list --direct` also takes `closed` (and refuses
  `--without-label`) and `change list` also takes `all`. Repeated `--label` means every label must be present; repeated
  `--without-label` means none may be present. Flags may come in any order, and the order of the
  label flags is the order they are applied in.
- `--search` is not an argument. A caller states intent (a state and labels); the backend builds
  whatever query language its host needs.
- `<owner/name>` is exactly two parts of `[A-Za-z0-9._-]` joined by one `/`, neither part empty,
  `.` or `..`. A slug is spliced into a request path, so a value that could widen or redirect it is
  refused.
- `<branch>`, for `repo protection`, `snapshot branch` and `change view --branch` alike, is not
  empty, does not start with `-`, and holds no whitespace, control character, `~ ^ : ? * [` or
  backslash, no `..` and no `@{` (the version-control tool refuses every one of those in a branch
  name too). `repo protection` and `snapshot branch` put the branch into a request path, so they
  also refuse `#`, `%` and `{`, although git allows all three. A `/` is accepted and sent as
  written. `change view --branch` passes the branch as an argument and accepts `#`, `%` and `{`.
- `<comment-id>` is digits only. `<sha>` is lowercase hexadecimal digits only, `<hex6>` is exactly six
  hexadecimal digits, and `<YYYY-MM-DD>` is exactly that shape of digits and two dashes. The fifth argument of
  `issue label-events`, when present, is exactly `--added-and-closed`, and the last argument of
  `repo protection`, when present, is exactly `--rules`.
- A flag with no value, an unknown flag, a repeated single-use flag, and an unknown group or verb
  are refused.

**Output shapes.** `issue list`, `issue view`, `milestone list`, the `snapshot` verbs, `change list`, `change view` and `change checks` print JSON, with the field names and value shapes
the host's own command prints for the same `--json` list. `issue list --jq`, `issue authors` and
`issue label-events` print text lines, because they hand a filter's output through unchanged, and so
do `issue comment-updated` and any verb given `--jq`. The line formats are the ones in the table.
`change checks` prints the single token `none`, not JSON, for a change with no checks at all; the
backend owns recognising that case, so a caller compares stdout with `none` and never reads the
host's own wording. **Timestamps** in a `label-events` line are UTC and
whole-second, `YYYY-MM-DDTHH:MM:SSZ`; the harness compares them as strings.

**Streams.** stdout carries the verb's output only; diagnostics go to stderr. `forge.sh` writes no
file and the GitHub backend suppresses nothing, so a caller that wants a quiet failure redirects
stderr itself. Every verb but `change checks` runs the host's command as the backend's own process
(the GitHub backend `exec`s it), so its stdout, stderr and status are the caller's unchanged and a
caller that kills the process it started reaches the host's command; `label ensure` does one list
read first and then `exec`s its write. **The one exception** is `change checks` on success: the
GitHub backend reads `gh`'s
stdout and stderr together and prints the combined text on stdout, exactly as the merge floor's own
call always did, so a `gh` that prints text on stderr while exiting 0 gives output a caller's JSON
parse rejects rather than a clean list. On failure the combined text goes to stderr.

## Exit codes

| Code | Meaning |
|---|---|
| 0 | Success. `forge.sh backend` exits 0 only when a backend is chosen and installed |
| 2 | Usage error: an unaccepted shape (a reason on stderr, nothing on stdout, no backend run). Also the status of a backend that refuses a verb it does not implement |
| 3 | No usable backend: a bad `HARNESS_FORGE` value, a malformed `## Forge` section, an unknown or absent `origin` host, or a backend that is not installed. One stderr message names the three ways to fix it (`HARNESS_FORGE`, the `## Forge` section of `CLAUDE.md`, the `origin` host) |
| 127 | `auth check` only: the forge CLI is not installed (the backend says so on stderr). Every other verb leaves 127 to the backend's own status |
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
`find-planning-work.sh`, `find-implementation-work.sh` and `harness-status.sh` exit 2 when the check
fails, printing forge.sh's message and their own line, and query nothing (`harness-status.sh` runs
neither discovery script nor the stop check either). `merge-floor.sh` runs the check after its stop
check, so a set stop switch still reads `floor=stop` (exit 3), and exits 2 with empty stdout when it
fails; `check-decision-record.sh` runs it after it has read the CLAUDE.md declaration and before it
fetches the issue body, and exits 2 the same way. The doctor runs the check before its first
forge read and, when it fails, prints one `FAIL` line, `no usable forge backend — <reason>`, none
of its three `gh` auth lines, and takes the "gh not ready" branch of every check that needs the
forge; a doctor run against a repository the layer can serve prints nothing extra.
`cleanup-after-merge.sh` runs the check before its first lookup and before any output, and exits 2
when it fails, printing forge.sh's message and one line of its own, so nothing is synced, pruned or
repaired. Once the backend is usable, each of its lookups and writes stays best-effort as before.
`tracker-sync.sh` runs the check in its page and sync modes, after its own tool check, and exits 2
with one line of its own when it fails, so nothing is queried or written
(narrative and cycle-note modes make no forge call and do not run it).
`codex-scheduled-run.sh` does not run it up front: it records `forge.sh backend`'s answer once, after
its preflight, and pins that backend through `HARNESS_FORGE` for its failure-tracking calls, so a
`## Forge` section the Codex run itself edits cannot move them to another host. `setup-labels.sh`
and `harness-stop.sh` run no up-front check: an unusable backend surfaces as the failure of the
first call (`setup-labels.sh`'s label write fails and it exits non-zero; `harness-stop.sh` retries
once and prints `stop=unknown`, exit 4, reason `github-query-unavailable`). So on a GitHub Enterprise
or SSH-alias `origin` that no `## Forge` section or `HARNESS_FORGE` names, `harness-stop.sh` now
reads `stop=unknown` (exit 4) where it used to ask `gh` directly; set either one.

## Own-directory resolution

`forge.sh` runs `forge-<name>.sh` from its own directory only, and `find-planning-work.sh`,
`find-implementation-work.sh`, `harness-status.sh`, `check-harness.sh`, `merge-floor.sh`,
`check-decision-record.sh`, `cleanup-after-merge.sh`, `tracker-sync.sh`, `codex-scheduled-run.sh`,
`setup-labels.sh`, `harness-stop.sh` and `full-auto-order.sh` each run `forge.sh` from
their own directory only (`harness-status.sh` finds its other siblings on the PATH first, never
`forge.sh`): a same-named file earlier on the PATH, such as one a
subagent wrote into the workspace, is never run. A fixture that copies a script copies the forge
files beside it.

## The GitHub mapping

| Verb | `gh` command |
|---|---|
| `issue list` | `gh issue list --search "<q>" --json <fields>`, then `--limit <n>` if given, then `--jq <filter>` if given |
| `issue list --direct` | `gh issue list`, then `--label <name>` for each label in the order given, then `--state <state> --json <fields>`, then `--limit <n>` if given, then `--jq <filter>` if given |
| `issue view` | `gh issue view <number> --json <fields>` |
| `issue authors` | `gh api "repos/{owner}/{repo}/issues?state=open&per_page=100" --paginate --jq <filter>`, the filter dropping pull requests and printing the three fields above |
| `issue label-events` | `gh api "repos/{owner}/{repo}/issues/<number>/events?per_page=100" --paginate --jq <filter>`, the filter keeping the `labeled` and `unlabeled` events whose label is `<label>` and printing `.created_at` |
| `issue label-events … --added-and-closed` | the same call with a filter keeping the `labeled` events whose label is `<label>` and the `closed` events, printing `"\(.event) \(.created_at) \(.actor.login // "unknown")"` |
| `issue comment-updated` | `gh api "repos/{owner}/{repo}/issues/comments/<comment-id>" --jq '.updated_at // empty'` |
| `issue comment` | `gh issue comment <number> --body <text>`, the text as one argument |
| `issue label-add` | `gh issue edit <number> --add-label <label>` |
| `issue label-remove` | `gh issue edit <number> --remove-label <label>` |
| `issue close` | `gh issue close <number>` |
| `issue provenance` | `gh api "repos/{owner}/{repo}/issues/<number>" --jq <filter>`, the filter building the one object above from the REST document (`.html_url`, `.pull_request != null`, `.user.login`, `.user.type == "Bot"`, the label names) |
| `issue body-edited` | `gh api graphql -F owner='{owner}' -F name='{repo}' -F number=<number> -f query=<query> --jq '.data.repository.issue | {number, last_edited_at: .lastEditedAt}'`, the query reading those two fields |
| `issue create` | `gh issue create` with the arguments as given (`--title`, `--body`, each `--label`) |
| `auth whoami` | `gh api user --jq '.login'` |
| `auth check` | `gh auth status`; exit 127 with a stderr message, without calling `gh`, when `gh` is not on the PATH |
| `repo info` | `gh repo view --json <fields>`, then `--jq <filter>` if given |
| `repo protection` | `gh api "repos/<owner/name>/branches/<branch>/protection"`; with `--rules`, `gh api "repos/<owner/name>/rules/branches/<branch>?per_page=100"` |
| `label list` | `gh label list`, then `--limit <n>` if given, then `--json <fields>`, then `--jq <filter>` if given |
| `label ensure` | `gh label list --limit 200 --json name --jq '.[].name'`; when `<name>` is among the names, `gh label edit <name> --color <hex6> --description <text>`, else (including a failed list read) `gh label create <name> --color <hex6> --description <text>` |
| `milestone list` | `gh api "repos/<owner/name>/milestones?state=open&per_page=100"` |
| `snapshot branch` | `gh api "repos/<owner/name>/branches/<branch>"` |
| `snapshot checks` | `gh api "repos/<owner/name>/commits/<sha>/check-runs?per_page=100"` |
| `snapshot tree` | `gh api "repos/<owner/name>/git/trees/<sha>?recursive=1"` |
| `snapshot blob` | `gh api "repos/<owner/name>/git/blobs/<sha>"` |
| `snapshot issues` | `gh issue list --state <state>`, then `--milestone <n>` if given, then `--search "is:issue closed:>=<date>"` (one argument) if `--closed-since` was given, then `--limit <n> --json <fields>` |
| `snapshot changes` | `gh pr list --state <state> --limit <n> --json <fields>` |
| `change list` | `gh pr list --state open --json <fields>`, then `--limit <n>` if given; with `--state all`, `gh pr list --state all`, then `--limit <n>` if given, then `--json <fields>` |
| `change view` | `gh pr view <number> --json <fields>` |
| `change view --branch` | `gh pr view <branch> --json <fields>`, then `--jq <filter>` if given |
| `change checks` | `gh pr checks <number> --json <fields>`, stdout and stderr read together. Exit 0 prints that output. Exit 1 with output that **starts** with `no checks reported on the` (measured on gh 2.102.0) prints exactly `none` and exits 0. Any other result prints the output on stderr and exits with `gh`'s own status |

If `gh` rewords the no-checks message, a caller that opts a no-CI repository in holds every change:
it fails closed, and loudly.

`<q>` is `is:open is:issue` followed by ` label:<name>` for each `--label` and ` -label:<name>` for
each `--without-label`, in the order the flags were given, passed as one argument. Both `--paginate`
filters run once per page (as one array document), so each starts with `.[] | `. A
`comment-updated` call prints nothing, with exit 0, when the comment has no `updated_at`, which is
how a caller tells that from a failed read. Limits such as the
number of comments `issue list --json comments` returns per issue are `gh`'s own.

## Permissions

`templates/repo-settings.json` allows `forge.sh` one verb at a time —
`Bash(forge.sh issue list:*)`, `Bash(forge.sh issue view:*)`, `Bash(forge.sh issue authors:*)` and
`Bash(forge.sh issue label-events:*)` — and never as `Bash(forge.sh:*)`, so a write verb is not
granted by default. A backend takes no entry: only `forge.sh` runs it. The Codex rules file
mirrors this with four three-token `prefix_rule`s and a `host_executable` pin for `forge.sh`, and
never gates a backend. The gate's `bin/` bijection (assertion 2.4) accepts either entry form,
exempts `bin/forge-*.sh`, and fails a script that has both a blanket and per-verb entries.

The verbs added by the second move onto the layer (`issue comment-updated`, `issue label-events
--added-and-closed`, `auth check`, `repo info`, `repo protection`, `label list`, `change list`) and
by the third (`change view`, `change checks`) have no allow entry and no Codex rule: only the
harness scripts above run them, under each script's own entry, and no skill does. The same holds
for the fourth's: the write verbs `issue comment`, `issue label-add`, `issue label-remove` and
`issue close`, and the shapes `issue list --direct` (which `Bash(forge.sh issue list:*)` already
covers), `change list --state all` and `change view --branch`. The same holds for the fifth's:
`issue create`, `label ensure`, `milestone list`, and the six `snapshot` verbs,
which `tracker-sync.sh`, `codex-scheduled-run.sh` and `setup-labels.sh` run under their own entries
(`harness-stop.sh` reads through the already-granted `issue list`). `cleanup-after-merge.sh` runs the
write verbs as a subprocess under its own `Bash(cleanup-after-merge.sh:*)` entry, as it ran the
`gh` writes before. The same holds for the verbs #702 adds: `auth whoami`, `issue provenance` and
`issue body-edited`, which only `full-auto-order.sh` runs, under its own `Bash(full-auto-order.sh consume:*)`
entry (the one mode a skill runs); its `consume` mode also runs the write verbs `issue comment` and `issue close`, only after
every check has passed.

The merge verb is denied before it exists. `templates/repo-settings.json` lists
`Bash(forge.sh change merge:*)` under `deny`, as it does `Bash(gh pr merge:*)`, and
`templates/codex.rules` carries the matching `forbidden` rule for `["forge.sh", "change", "merge"]`.
`forge.sh` has no `change merge` verb today and exits 2 for it; the entries keep a later merge verb
a human's or an explicit grant's decision, not a default.

The implementer and verifier subagents inherit the allow list, so `hooks/agent-boundary.sh` denies
them `forge.sh` and the backend files as command words, next to `git`, `gh` and `glab` (#694; see
[safety-model.md](safety-model.md)). The hook gives the main session no opinion. Upgrading
consumers re-copy the permissions block (the doctor WARNs about the missing entries) and, on Codex,
re-run `codex-setup.sh`.
