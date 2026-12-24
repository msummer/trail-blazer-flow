# The forge layer

> Part of the [reference documentation](README.md). A quoted section name such as "Safety model"
> or "The CLAUDE.md contract" refers to a heading in this reference set or in the top-level
> [README](../../README.md) — the [index](README.md#where-each-section-lives) says which file holds it.

The forge layer is the one place the harness talks to the code host
([ADR 0003](../adr/0003-forge-layer.md)). A harness script runs `bin/forge.sh <group> <verb> …`
instead of calling `gh` itself; `forge.sh` validates the call, chooses the backend, and runs that
backend, `bin/forge-<name>.sh`, which turns the verb into calls to that host. There are two
backends: GitHub (`bin/forge-github.sh`), which implements every verb, and GitLab
(`bin/forge-gitlab.sh`), experimental, which implements six read verbs (see "The GitLab mapping").
Twelve scripts are on the layer:
`bin/find-planning-work.sh`, `bin/find-implementation-work.sh`, `bin/harness-status.sh`, the doctor,
`bin/check-harness.sh`, the merge path, `bin/merge-floor.sh` and `bin/check-decision-record.sh`, the
post-merge cleanup, `bin/cleanup-after-merge.sh`, the tracker projection, `bin/tracker-sync.sh`, the
Codex wrapper, `bin/codex-scheduled-run.sh`, label setup, `bin/setup-labels.sh`, and the stop switch,
`bin/harness-stop.sh`, and the full-auto order check, `bin/full-auto-order.sh`. No `bin/` script but
the backends runs a host's own CLI.
The GitHub backend issues the same `gh` argument lists the script used to issue inline, retries
included (the retries stay in the caller). A new verb, argument value or output shape is recorded
here in the same pull request that adds it.

The skills run the layer too (#694): a session that runs one issues `forge.sh` verbs. The host
CLI's own name remains in the instructions only as the Codex hook canary, in commands printed for a
human to run, in permission-rule literals and in prohibitions.

**The check.** `dev/selfcheck.sh` assertion 1.11 reads every regular file under `bin/`, `hooks/`,
`agents/` and `skills/` except `bin/forge-*.sh`, and fails, naming `file:line`, on a `gh` or `glab`
command there. A new call goes in as a `forge.sh` verb. What it counts as a command:

- In a shell script, in a three-backtick Markdown block and in a `"command"` value of a JSON file:
  the name, path-qualified or not, followed by whitespace or the end of the line, in command position;
  or, after whitespace, with a listed subcommand, an option, a variable or a quoted argument after it.
  Quoted strings and `#` comments are not read; a substitution inside double quotes is.
- In Markdown outside a fenced block, only two shapes: a backtick directly followed by the name; and
  a backtick, then text without a backtick, then `&&`, `||`, `;`, `|` or `$(`, then the name.

Five inline spans are exempt, each only in its own file and only once. A missing one is no failure.

| File | Span |
|---|---|
| `agents/planner.md` | `gh --version` |
| `agents/implementer.md` | `gh --version` |
| `agents/verifier.md` | `gh --version` |
| `skills/issue-cycle/SKILL.md` | `gh pr merge <n> --squash --match-head-commit <head OID>` |
| `skills/project-kickoff/references/dependencies.md` | `gh issue edit <n> --add-blocked-by <m>` |

It is a lint, not a proof. It does not catch a call through a variable or a quoted command word; a
command held in a string (`bash -c`, `eval`); a call after a keyword or wrapper word whose next word
is an unlisted bare subcommand, or is on the next line; the name directly followed by punctuation; in
a code span, a later word with none of those separators before it, or a name that starts the span's
second line; Markdown with no backtick formatting (prose, indented code, `~~~` blocks); a symlink; or
anything outside those four directories. Quoting is read one line at a time, so a string that spans
lines can be flagged, or can hide a call.

## Invocation

```
forge.sh issue list --state open [--label <name>]... [--without-label <name>]...
                    --json <fields> [--limit <n>] [--jq <filter>]
forge.sh issue list --direct [--milestone <title>] --state open|closed|all [--label <name>]...
                    --json <fields> [--limit <n>] [--jq <filter>]
forge.sh issue view <number> --json <fields> [--jq <filter>]
forge.sh issue create --title <text> (--body <text> | --body-file <path>) [--label <name>]...
                      [--milestone <title>]
forge.sh issue authors
forge.sh issue label-events <number> <label> [--added-and-closed]
forge.sh issue comment-updated <comment-id>
forge.sh issue comment <number> (--body <text> | --body-file <path>)
forge.sh issue label-add <number> <label>
forge.sh issue label-remove <number> <label>
forge.sh issue block <number> <number>[,<number>]...
forge.sh issue close <number>
forge.sh issue provenance <number>
forge.sh issue body-edited <number>
forge.sh auth check [--host github|gitlab]
forge.sh auth whoami
forge.sh repo info --json <fields> [--jq <filter>]
forge.sh repo protection <owner/name> <branch> [--rules]
forge.sh repo create <name> --private|--public|--internal --host github|gitlab
forge.sh repo list --host github|gitlab
forge.sh label list --json <fields> [--limit <n>] [--jq <filter>]
forge.sh label ensure <name> --color <hex6> --description <text>
forge.sh milestone list <owner/name>
forge.sh snapshot branch <owner/name> <branch>
forge.sh snapshot checks|tree|blob <owner/name> <sha>
forge.sh snapshot issues --state open|closed [--milestone <n> | --closed-since <YYYY-MM-DD>]
                         --limit <n> --json <fields>
forge.sh snapshot changes --state open|all --limit <n> --json <fields>
forge.sh change list --state open|all|merged --json <fields> [--limit <n>]
forge.sh change view <number> --json <fields> [--jq <filter>]
forge.sh change view --branch <branch> --json <fields> [--jq <filter>]
forge.sh change checks <number> --json <fields>
forge.sh change checks <number> --text
forge.sh change checks --branch <branch> --watch
forge.sh change create --title <text> --body-file <path> [--head <branch>]
forge.sh change edit [--branch <branch>] --body-file <path>
forge.sh change update-branch <number>
forge.sh change merge <number> --squash|--merge|--rebase --match-head-commit <sha>
forge.sh ci runs --workflow <name> --commit <sha> --event push --limit <n> --json <fields>
                 [--jq <filter>]
forge.sh ci run-log <run-id>
forge.sh backend [--how]
```

Anything else exits 2 (see "Exit codes"). On Claude Code `bin/` is on the PATH, so a script calls
`forge.sh`; a harness script that needs it resolves it from **its own directory** instead, never from
the PATH (see "Own-directory resolution").

## Verbs

| Verb | Arguments | stdout |
|---|---|---|
| `issue list` | `--state open` (required, once); `--label <name>` and `--without-label <name>` (each repeatable, any order); `--json <fields>` (required, once); `--limit <n>`; `--jq <filter>` (each at most once) | JSON array of issues with the requested fields; with `--jq`, whatever the filter prints, one line per output value |
| `issue list --direct` | `--direct` (once, no value); `--state open`, `--state closed` or `--state all` (required, once); `--milestone <title>` (at most once); `--label <name>` (repeatable); `--json <fields>` (required, once); `--limit <n>`; `--jq <filter>` (each at most once). `--without-label` is refused | JSON array of issues with the requested fields, filtered by the host's own state, label and milestone filters instead of a built search query |
| `issue view` | `<number>` then `--json <fields>`, then optionally `--jq <filter>` (non-empty) | one JSON object with the requested fields; with `--jq`, whatever the filter prints |
| `issue create` | `--title <text>` (non-empty), then `--body <text>` (non-empty) or `--body-file <path>`, then any number of `--label <name>`, then at most one `--milestone <title>`, last | the host's own output, passed through unchanged: for GitHub, the new issue's url, one line |
| `issue authors` | none | one line per open issue, pull requests excluded: `<number> <association> <login>` (association `MISSING`, login `unknown` when the forge omits it) |
| `issue label-events` | `<number> <label>` | one line per label event (the label added or removed) naming `<label>` on that issue: its timestamp |
| `issue label-events` | `<number> <label> --added-and-closed` | one line per event that is either an addition of `<label>` (never a removal) or a close of the issue: `<event> <timestamp> <actor>`, event `labeled` or `closed`, actor `unknown` when the event carries none |
| `issue comment-updated` | `<comment-id>` | the comment's last-edit timestamp, one line, or nothing at all when the host reports none |
| `issue comment` | `<number>` then `--body <text>` (the text is not empty and is one argument, however many lines it holds) or `--body-file <path>` | one opaque reference to the new comment; a caller may hold it or hand it back but never parses it. The GitHub backend passes the command's stdout through unchanged |
| `issue label-add` | `<number> <label>` | stdout is not part of the contract |
| `issue label-remove` | `<number> <label>` | stdout is not part of the contract |
| `issue block` | `<number> <number>[,<number>]...`: the blocked issue, then the issues that block it | stdout is not part of the contract |
| `issue close` | `<number>` | stdout is not part of the contract |
| `issue provenance` | `<number>` | one JSON object, `{number, url, is_pull_request, state, created_at, author_login, author_is_bot, labels, body}`: the issue's number and url, whether the number names a pull request, its state, creation time (UTC, `YYYY-MM-DDTHH:MM:SSZ`), the author's login as the forge spells it (`""` when absent; an app's login is expected to be `<slug>[bot]`, not yet probed live for an app-authored issue) and whether it is a bot, the label names as an array, and the body (`""` when absent) |
| `issue body-edited` | `<number>` | one JSON object, `{number, last_edited_at}`: the issue's number, and the time its body was last edited (`null` for a body never edited). A caller requires the object, the number it asked for and the `last_edited_at` key, so an empty reply or one carrying no issue is never read as "never edited". The call fails (non-zero exit) for a number that names no issue or names a pull request |
| `auth whoami` | none | the login the forge CLI is authenticated as, one line |
| `auth check` | optionally `--host github` or `--host gitlab` | free text a caller discards and never logs (for GitHub, gh's account and token-scope report, passed through unchanged; for GitLab, the one line `gitlab: signed in`); the exit status says whether the forge CLI is installed and authenticated |
| `repo info` | `--json <fields>` (required, once); `--jq <filter>` (at most once) | the repository's requested fields as JSON; with `--jq`, whatever the filter prints |
| `repo protection` | `<owner/name> <branch>`, then optionally `--rules` | the branch's protection document as JSON; with `--rules`, the JSON array of rules in force on the branch. The call fails when there is no such document |
| `repo create` | `<name> --private\|--public\|--internal --host github\|gitlab`, in that order: creates the repository from the current directory and sets it as the `origin` remote | the host's own output, passed through unchanged |
| `repo list` | `--host github` or `--host gitlab` | the host's own repository listing, text, passed through unchanged |
| `label list` | `--json <fields>` (required, once); `--limit <n>`, `--jq <filter>` (each at most once) | the repository's labels as JSON with the requested fields; with `--jq`, whatever the filter prints |
| `label ensure` | `<name>`, `--color <hex6>` (six hex digits, no `#`), `--description <text>` (one argument, non-empty) | stdout is not part of the contract; the label exists with that colour and description afterwards, created or updated |
| `milestone list` | `<owner/name>` | the repository's open milestones as one JSON array, first 100 |
| `snapshot branch` | `<owner/name> <branch>` | the branch's JSON document |
| `snapshot checks` | `<owner/name> <sha>` | the commit's check runs as one JSON document, first 100 |
| `snapshot tree` | `<owner/name> <sha>` | the commit's or tree's full recursive file tree as one JSON document |
| `snapshot blob` | `<owner/name> <sha>` | the blob's JSON document (its content base64-encoded) |
| `snapshot issues` | `--state open` or `--state closed`, then optionally `--milestone <n>` or `--closed-since <YYYY-MM-DD>` (not both), then `--limit <n>` and `--json <fields>`, in that order | JSON array of issues with the requested fields |
| `snapshot changes` | `--state open` or `--state all`, `--limit <n>`, `--json <fields>`, in that order | JSON array of changes with the requested fields |
| `change list` | `--state open`, `--state all` or `--state merged` (required, once); `--json <fields>` (required, once); `--limit <n>` (at most once) | JSON array of changes (pull requests) in that state (`all`: every state), with the requested fields |
| `change view` | `<number>` then `--json <fields>`, then optionally `--jq <filter>` (non-empty) | one JSON object with the requested fields of that change; any field list is passed through, with no bundling and no fixed field set; with `--jq`, whatever the filter prints |
| `change view --branch` | `--branch <branch> --json <fields>`, then optionally `--jq <filter>` | the same, for the change whose head is `<branch>`; with `--jq`, whatever the filter prints |
| `change checks` | `<number>` then `--json <fields>` | the JSON array of the change's checks with the requested fields, or exactly `none` (one line, exit 0) when the change has no checks at all |
| `change checks --text` | `<number> --text` | the host's own text listing of the change's checks, or exactly `none` as above |
| `change checks --watch` | `--branch <branch> --watch` | the host's own watch output, untouched, until the checks finish; a change with no checks shows in the host's words with its status, not as `none` |
| `change create` | `--title <text>` (non-empty), `--body-file <path>`, then optionally `--head <branch>`, in that order | the host's own output (for GitHub, the new pull request's url) |
| `change edit` | optionally `--branch <branch>`, then `--body-file <path>`: replaces the body of that change, or with no `--branch` of the current branch's | stdout is not part of the contract |
| `change update-branch` | `<number>`: merges the base branch into the change's branch | stdout is not part of the contract |
| `change merge` | `<number>`, one of `--squash`, `--merge` or `--rebase`, then `--match-head-commit <sha>` | stdout is not part of the contract. Refused while a settings file denies merging (see "`change merge` and the settings check") |
| `ci runs` | `--workflow <name> --commit <sha> --event push --limit <n> --json <fields>`, then optionally `--jq <filter>` (non-empty), in that order | JSON array of CI runs with the requested fields; with `--jq`, whatever the filter prints |
| `ci run-log` | `<run-id>` | the log of that run's failed steps, text |
| `backend` | optionally `--how` | the chosen backend's name, one line; with `--how`, the name, a space and what chose it: `env` (`HARNESS_FORGE`), `section` (the `## Forge` section) or `origin` (the `origin` remote's host) |

Argument rules, all checked by `forge.sh` before any backend runs:

- `<name>`, a label, matches `[A-Za-z0-9][A-Za-z0-9._-]*`. It is spliced into a search query and a
  filter, so a space, a colon, a quote or a leading dash is refused rather than escaped.
- `<number>` and `<n>` (an issue or change number, or a CI run id, included) are digits only. Where
  the verb table says "then", or shows one shape, the arguments come in that order and nothing else
  may follow. `issue label-add` and `issue label-remove` take the number and one label; `issue
  close`, `issue provenance` and `issue body-edited` take the number alone, and `auth whoami` takes
  nothing. `change view --branch`, `change edit --branch` and `change checks --branch` refuse a
  branch of digits only (the host would read it as a change number).
- `--body-file <path>` names a readable regular file whose name does not start with `-`, so it can
  be read neither as a flag nor as standard input. `forge.sh` checks the file and hands the path on;
  it does not read the text.
- A milestone `<title>` is not empty, does not start with `-` and holds no control character; it is
  one argument, spaces and all.
- A workflow `<name>` is 1 to 100 letters, digits, spaces and `. _ -` (the grammar of the
  `## Post-merge CI` section) and does not start with `-`. `--event` takes `push` only.
- The repository `<name>` of `repo create` is a label-shaped name or an `<owner/name>` slug, and
  does not start with `-`.
- The `<sha>` of `--match-head-commit` and `--commit` is a full commit id: exactly 40 or 64
  lowercase hexadecimal digits.
  `<fields>` is a comma-separated list of
  `[A-Za-z0-9_,]` characters; the field **names** are not checked here, so an unsupported field
  reaches the backend and the host rejects it.
- `--state` takes `open` only, except that `issue list --direct` also takes `closed` and `all` (and
  refuses `--without-label`) and `change list` also takes `all` and `merged`. `--milestone` needs
  `--direct`. Repeated `--label` means every label must be present; repeated `--without-label` means
  none may be present. The flags of `issue list`, `change list`, `repo info` and `label list` may
  come in any order, and the order of the label flags is the order they are applied in.
- `--search` is not an argument. A caller states intent (a state and labels); the backend builds
  whatever query language its host needs.
- `<owner/name>` is exactly two parts of `[A-Za-z0-9._-]` joined by one `/`, neither part empty,
  `.` or `..`. A slug is spliced into a request path, so a value that could widen or redirect it is
  refused.
- `<branch>`, wherever a verb takes one (`repo protection`, `snapshot branch`, `change view`,
  `change edit` and `change checks` with `--branch`, `change create --head`), is not
  empty, does not start with `-`, and holds no whitespace, control character, `~ ^ : ? * [` or
  backslash, no `..` and no `@{` (the version-control tool refuses every one of those in a branch
  name too). `repo protection` and `snapshot branch` put the branch into a request path, so they
  also refuse `#`, `%` and `{`, although git allows all three. A `/` is accepted and sent as
  written. The `change` verbs pass the branch as an argument and accept `#`, `%` and `{`.
- `<comment-id>` is digits only. The `<sha>` of a `snapshot` verb is lowercase hexadecimal digits only, `<hex6>` is exactly six
  hexadecimal digits, and `<YYYY-MM-DD>` is exactly that shape of digits and two dashes. The fifth argument of
  `issue label-events`, when present, is exactly `--added-and-closed`, and the last argument of
  `repo protection`, when present, is exactly `--rules`.
- `--host` takes `github` or `gitlab` and is accepted by `auth check`, `repo create` and `repo list`
  only (see "Backend choice"). `forge.sh` consumes it; no backend or host command sees it.
- A flag with no value, an unknown flag, a repeated single-use flag, and an unknown group or verb
  are refused.

**Output shapes.** `issue list`, `issue view`, `milestone list`, the `snapshot` verbs, `change list`, `change view` and `change checks` print JSON, with the field names and value shapes
`gh` prints for the same `--json` list (the GitLab backend builds the same ones, with the
differences under "The GitLab mapping"). `issue list --jq`, `issue authors` and
`issue label-events` print text lines, because they hand a filter's output through unchanged, and so
do `issue comment-updated` and any verb given `--jq`. The line formats are the ones in the table.
`ci runs` prints JSON too. `repo list`, `change checks --text`, `change checks --watch` and
`ci run-log` print the host's own text, which a session reads and no script parses.
`change checks` prints the single token `none`, not JSON, for a change with no checks at all
(not with `--watch`); the
backend owns recognising that case, so a caller compares stdout with `none` and never reads the
host's own wording. **Timestamps** in a `label-events` line are UTC and
whole-second, `YYYY-MM-DDTHH:MM:SSZ`; the harness compares them as strings.

**Streams.** stdout carries the verb's output only; diagnostics go to stderr. `forge.sh` writes no
file, and the host CLI's own stderr reaches the caller from either backend, so a caller that wants a
quiet failure redirects stderr itself. The rest of this paragraph is about the GitHub backend (the
GitLab one builds each answer from several calls, so a caller that kills the process it started
does not necessarily reach a `glab` call still running). Every verb but `change checks` without
`--watch` runs the host's command as the
backend's own process (the GitHub backend `exec`s it), so its stdout, stderr and status are the caller's unchanged and a
caller that kills the process it started reaches the host's command; `label ensure` does one list
read first and then `exec`s its write. **The one exception** is `change checks` with `--json` or
`--text` on success: the GitHub backend reads `gh`'s
stdout and stderr together and prints the combined text on stdout, exactly as the merge floor's own
call always did, so a `gh` that prints text on stderr while exiting 0 gives output a caller's JSON
parse rejects rather than a clean list. On failure the combined text goes to stderr.

## Exit codes

| Code | Meaning |
|---|---|
| 0 | Success. `forge.sh backend` exits 0 only when a backend is chosen and installed |
| 2 | Usage error: an unaccepted shape (a reason on stderr, nothing on stdout, no backend run), a `--body-file` that is not a readable file or a bad `--host` value included. Also the status of a backend that refuses a verb it does not implement |
| 3 | No usable backend: a bad `HARNESS_FORGE` value, a malformed `## Forge` section, an unknown or absent `origin` host, or a backend that is not installed. One stderr message names the three ways to fix it (`HARNESS_FORGE`, the `## Forge` section of `CLAUDE.md`, the `origin` host). `--host` is answered here too when that backend is not installed |
| 5 | `change merge` only, from `forge.sh` itself: the settings check refused. One stderr line, nothing on stdout, no backend run |
| 127 | `auth check` only: the forge CLI is not installed (the backend says so on stderr). Every other verb leaves 127 to the backend's own status |
| anything else | The backend's own status — for GitHub, `gh`'s (1, 2 and 4 are all possible); for GitLab, 1 for a failed or unreadable call. A caller treats any non-zero status of a verb as a failure and uses `forge.sh backend` to tell a missing backend from an outage |

## Backend choice

`--host github|gitlab` on `auth check`, `repo create` or `repo list` names the backend itself and
wins over every rung below (a bad `HARNESS_FORGE` or a malformed `## Forge` section included), so
those three work before any `origin` remote exists. Otherwise the first rung that answers wins:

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
chosen name whose `bin/forge-<name>.sh` is missing or not executable exits 3 with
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
forge. When the check succeeds, the doctor asks `forge.sh backend --how` and prints one `PASS` line,
`forge backend: github (chosen by …)`, naming the `HARNESS_FORGE` environment variable, the
`## Forge` section of CLAUDE.md or the origin remote's host; an answer it does not recognise is a
`WARN`, `forge backend: could not tell how it was chosen`. On GitLab the doctor prints that `WARN`,
because it recognises only the three `github` answers (see "The GitLab mapping").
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

## `change merge` and the settings check

`forge.sh change merge` is a second spelling of `gh pr merge`, so a repository whose only merge
deny is `Bash(gh pr merge:*)` would not be covered by permission rules alone. After the arguments
pass and before any backend is chosen, `forge.sh` itself reads three settings files and exits 5
while one of them denies merging:

- `<toplevel>/.claude/settings.json` and `<toplevel>/.claude/settings.local.json`, under the git
  toplevel of the current directory (both skipped when git names none);
- the user-level `settings.json`, in `CLAUDE_CONFIG_DIR`, else in `$HOME/.claude`.

It refuses when a `permissions.deny` string in any of them starts with `Bash(gh pr merge` or
`Bash(forge.sh change merge`. The line it prints names that file and the literal, and no other
entry. It also refuses whenever it cannot tell:

- an existing file that is unreadable, holds a NUL byte (or `tr` and `wc` cannot count its bytes to
  show that it does not), is empty, is not one JSON object, or has a `permissions` or
  `permissions.deny` of the wrong type (a deny entry that is not a string included);
- a settings path that is a directory or a dangling link;
- a settings path whose nearest existing ancestor (a dangling link counts as existing) is not a
  directory that can be searched: an unsearchable directory, a link to one that cannot be reached,
  a dangling link or a regular file, at any height above the file;
- no `jq`; or neither `CLAUDE_CONFIG_DIR` nor `HOME` set.

A file that does not exist is fine when the nearest directory above it that does exist can be
searched. An empty `CLAUDE_CONFIG_DIR` counts as unset.

**Limits.** This is a check on one command, not a permission system:

- Only the two literal prefixes are recognised. A broader deny such as `Bash(gh pr:*)`,
  `Bash(gh:*)` or `Bash(forge.sh:*)` does not make `forge.sh` refuse; it has whatever effect Claude
  Code's own rule matching gives it on the command typed.
- Only those three files are read: managed settings and command-line permission flags are not.
- Project files are found through the git toplevel. Outside a work tree, or where git refuses the
  repository, only the user-level file is read. A linked worktree has its own toplevel, so an
  untracked `settings.local.json` in the main checkout is not read from it.
- It does not touch a direct `gh pr merge`.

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
| `issue list --direct` | `gh issue list`, then `--milestone <title>` if given, then `--label <name>` for each label in the order given, then `--state <state> --json <fields>`, then `--limit <n>` if given, then `--jq <filter>` if given |
| `issue view` | `gh issue view <number> --json <fields>`, then `--jq <filter>` if given |
| `issue authors` | `gh api "repos/{owner}/{repo}/issues?state=open&per_page=100" --paginate --jq <filter>`, the filter dropping pull requests and printing the three fields above |
| `issue label-events` | `gh api "repos/{owner}/{repo}/issues/<number>/events?per_page=100" --paginate --jq <filter>`, the filter keeping the `labeled` and `unlabeled` events whose label is `<label>` and printing `.created_at` |
| `issue label-events … --added-and-closed` | the same call with a filter keeping the `labeled` events whose label is `<label>` and the `closed` events, printing `"\(.event) \(.created_at) \(.actor.login // "unknown")"` |
| `issue comment-updated` | `gh api "repos/{owner}/{repo}/issues/comments/<comment-id>" --jq '.updated_at // empty'` |
| `issue comment` | `gh issue comment <number> --body <text>`, the text as one argument; or `gh issue comment <number> --body-file <path>` |
| `issue block` | `gh issue edit <number> --add-blocked-by <numbers>`, the comma-separated list as given |
| `issue label-add` | `gh issue edit <number> --add-label <label>` |
| `issue label-remove` | `gh issue edit <number> --remove-label <label>` |
| `issue close` | `gh issue close <number>` |
| `issue provenance` | `gh api "repos/{owner}/{repo}/issues/<number>" --jq <filter>`, the filter building the one object above from the REST document (`.html_url`, `.pull_request != null`, `.user.login`, `.user.type == "Bot"`, the label names) |
| `issue body-edited` | `gh api graphql -F owner='{owner}' -F name='{repo}' -F number=<number> -f query=<query> --jq '.data.repository.issue | {number, last_edited_at: .lastEditedAt}'`, the query reading those two fields |
| `issue create` | `gh issue create` with the arguments as given (`--title`, `--body` or `--body-file`, each `--label`, `--milestone`) |
| `auth whoami` | `gh api user --jq '.login'` |
| `auth check` | `gh auth status`; exit 127 with a stderr message, without calling `gh`, when `gh` is not on the PATH |
| `repo info` | `gh repo view --json <fields>`, then `--jq <filter>` if given |
| `repo protection` | `gh api "repos/<owner/name>/branches/<branch>/protection"`; with `--rules`, `gh api "repos/<owner/name>/rules/branches/<branch>?per_page=100"` |
| `repo create` | `gh repo create <name> <visibility> --source . --remote origin` |
| `repo list` | `gh repo list` |
| `label list` | `gh label list`, then `--limit <n>` if given, then `--json <fields>`, then `--jq <filter>` if given |
| `label ensure` | `gh label list --limit 200 --json name --jq '.[].name'`; when `<name>` is among the names, `gh label edit <name> --color <hex6> --description <text>`, else (including a failed list read) `gh label create <name> --color <hex6> --description <text>` |
| `milestone list` | `gh api "repos/<owner/name>/milestones?state=open&per_page=100"` |
| `snapshot branch` | `gh api "repos/<owner/name>/branches/<branch>"` |
| `snapshot checks` | `gh api "repos/<owner/name>/commits/<sha>/check-runs?per_page=100"` |
| `snapshot tree` | `gh api "repos/<owner/name>/git/trees/<sha>?recursive=1"` |
| `snapshot blob` | `gh api "repos/<owner/name>/git/blobs/<sha>"` |
| `snapshot issues` | `gh issue list --state <state>`, then `--milestone <n>` if given, then `--search "is:issue closed:>=<date>"` (one argument) if `--closed-since` was given, then `--limit <n> --json <fields>` |
| `snapshot changes` | `gh pr list --state <state> --limit <n> --json <fields>` |
| `change list` | `gh pr list --state open --json <fields>`, then `--limit <n>` if given (`--state merged` the same way); with `--state all`, `gh pr list --state all`, then `--limit <n>` if given, then `--json <fields>` |
| `change view` | `gh pr view <number> --json <fields>`, then `--jq <filter>` if given |
| `change view --branch` | `gh pr view <branch> --json <fields>`, then `--jq <filter>` if given |
| `change checks` | `gh pr checks <number> --json <fields>`, stdout and stderr read together. Exit 0 prints that output. Exit 1 with output that **starts** with `no checks reported on the` (measured on gh 2.102.0) prints exactly `none` and exits 0. Any other result prints the output on stderr and exits with `gh`'s own status |
| `change checks --text` | `gh pr checks <number>`, read and judged exactly as the `--json` form (`gh` exits 8 while checks are pending) |
| `change checks --watch` | `gh pr checks <branch> --watch`, `exec`ed: nothing is captured or rewritten |
| `change create` | `gh pr create --title <text> --body-file <path>`, then `--head <branch>` if given |
| `change edit` | `gh pr edit`, then `<branch>` if given, then `--body-file <path>` |
| `change update-branch` | `gh pr update-branch <number>` |
| `change merge` | `gh pr merge <number> <method> --match-head-commit <sha>` |
| `ci runs` | `gh run list` with the arguments as given |
| `ci run-log` | `gh run view <run-id> --log-failed` |

If `gh` rewords the no-checks message, a caller that opts a no-CI repository in holds every change:
it fails closed, and loudly.

`<q>` is `is:open is:issue` followed by ` label:<name>` for each `--label` and ` -label:<name>` for
each `--without-label`, in the order the flags were given, passed as one argument. Both `--paginate`
filters run once per page (as one array document), so each starts with `.[] | `. A
`comment-updated` call prints nothing, with exit 0, when the comment has no `updated_at`, which is
how a caller tells that from a failed read. Limits such as the
number of comments `issue list --json comments` returns per issue are `gh`'s own.

## The GitLab mapping

GitLab support is **experimental** (#684). `bin/forge-gitlab.sh` implements six verbs: `auth check`,
`repo info`, `issue list`, `issue view`, `issue authors` and `issue label-events`, with the
arguments in "Verbs". It reaches GitLab only through `glab api <path> --method GET`, adding
`--paginate` for lists, so it writes nothing and relies on no default of a wrapped `glab` command.
`:id` in a path is `glab`'s own placeholder for the project of the current directory. Each answer is
built in full before anything is printed: a call that fails, or returns something the backend cannot
read, fails the whole verb with exit 1 and nothing on stdout. An empty response is a failure, never
an empty list. `glab`'s stderr passes through, the body of a failed call is not printed, and
`GLAB_DEBUG_HTTP` is unset so no request header reaches a log. It needs `glab`, signed in to the
project's host (`glab auth login`, or `GITLAB_TOKEN` with `GITLAB_HOST`), `jq`, and `git`.

Every other verb exits 2 with one stderr line, `forge-gitlab.sh: '<group> <verb>' is not implemented
for GitLab yet (#684)`, and makes no call. On this backend a failed or unreadable call exits 1,
never 2; a missing `jq` or `glab` and a failing `--jq` filter exit 1 too.

| Verb | `glab api` path (all `--method GET`) | Paged |
|---|---|---|
| `auth check` | `user`; requires a numeric `id`, prints `gitlab: signed in` and never the user document. Exit 127 when `glab` is not installed | no |
| `repo info` | `projects/:id` | no |
| `issue list` | `projects/:id/issues?scope=all&state=opened&order_by=created_at&sort=desc&per_page=100`, then `&labels=A,B`, then `&not[labels]=C,D` | yes |
| `issue list --direct` | the same with `state=opened`, `closed` or `all`, and `&milestone=<URL-encoded title>` last | yes |
| `issue view <number>` | `projects/:id/issues/<number>` | no |
| field `comments` | `projects/:id/issues/<number>/notes?order_by=created_at&sort=asc&per_page=100`, per issue | yes |
| field `stateReason` | `projects/:id/issues/<number>/resource_state_events?per_page=100`, per issue | yes |
| `issue authors` | the open list without filters, then the role lookup | yes |
| `issue label-events` | `projects/:id/issues/<number>/resource_label_events?per_page=100` | yes |
| `… --added-and-closed` | that, plus the state events | yes |
| role lookup | `projects/:id/members/all?per_page=100&user_ids[]=<id>…`, at most 50 ids a call | yes |

**Fields.** `issue list` and `issue view` accept these nine and no other (exit 2): `number`,
`title`, `body`, `url`, `state`, `stateReason`, `author`, `labels`, `comments`. `repo info` accepts
`nameWithOwner`, `url` and `defaultBranchRef`.

| Field | Source |
|---|---|
| `number` | the issue's `iid`; for `issue view` it must be the number asked for |
| `title`, `body` | `title`; `description`, or `""` |
| `url` | `web_url` |
| `state` | `opened` is `OPEN`, `closed` is `CLOSED`; anything else fails the verb |
| `stateReason` | closed: `COMPLETED` when the last `closed` state event names a merge request or a commit, else `NOT_PLANNED`. Open: `REOPENED` when the last state event is `reopened`, else `""` |
| `author` | `{login: author.username}`, `null` when there is none |
| `labels` | `[{name}]`; every label must be a string |
| `comments` | the notes that are not system notes, oldest first, each `{author:{login}, authorAssociation, body, createdAt, url}`: `body` byte for byte, `url` `<web_url>#note_<id>` |
| `nameWithOwner`, `url`, `defaultBranchRef` | `path_with_namespace` (which may have more than two parts, in a nested group), `web_url`, `{name: default_branch or ""}` |

A comment carries **no `includesCreatedEdit`** key. `find-implementation-work.sh` reads `false` there
as "never edited"; with the key absent and a `#note_` url, an approval that would otherwise cover a
plan ends `plan-edit-unreadable`, so nothing can be built from a GitLab issue yet.

**Lists.** After paging, the backend filters again itself (state, every `--label` present, no
`--without-label` present, an exact milestone title), then cuts to `--limit` (30 when absent; `0` is
refused). A label or milestone spelled `none` or `any`, in any case, is refused with exit 2, because
GitLab gives those words a meaning. `--jq` runs `jq -rc` over the answer, a `null` result printing an
empty line. **Timestamps** are accepted only as `YYYY-MM-DDTHH:MM:SS`, an optional fraction, then
`Z` or `±HH:MM`, and printed as UTC whole seconds with `Z`; any other shape fails the verb.

**Roles.** A comment's `authorAssociation`, and the association `issue authors` prints, are the
author's access level on the project, matched on the numeric user id. A verb reads them afresh unless
its caller gives it a role cache (below).

| Situation | Result |
|---|---|
| Level exactly 50, 40 or 30 (Owner, Maintainer, Developer) | `OWNER`, `MEMBER`, `COLLABORATOR` |
| Any other level: lower, in between or unknown | `NONE` |
| `state` missing or not `active`; `membership_state` present and not `active` | `NONE` |
| The user is not in the answer (no access, removed, deleted or ghost user) | `NONE` |
| The same id listed twice | the lower level |
| Author or author id missing or not a positive integer | `NONE` on a comment, `MISSING` in `issue authors` |
| The member call fails (401, 403, 404, 429, 5xx, network), or answers with empty output, a non-array, or an element without a numeric `id` and `access_level` | the verb exits 1 |

`issue authors` prints `unknown` for a username that is not wholly `[A-Za-z0-9._-]`, so it cannot
forge a line; `--added-and-closed` does the same for an actor.

**The role cache.** It saves lookups within one run, and is off unless `HARNESS_FORGE_CACHE_DIR` names
a directory the caller owns. `harness-status.sh` is the one shipped script that sets it: when the
backend is `gitlab` it makes a private temporary directory, exports it to the scripts it runs and
removes it on exit. It drops an inherited value first, on either backend, and carries on without a
cache when it cannot make the directory. A `find-planning-work.sh` run you start yourself uses no
cache, so it reads every role afresh, unless you export a directory for it.

There is one file per user, `gitlab-role-<id>.json`, holding `{scope, id, role, read_at}`: `scope` is
the project URL (the part of an issue's `web_url` before `/-/`) and `read_at` a time taken just
before the member lookup starts, the same for every entry of that lookup; when it cannot be taken,
nothing is stored. Only roles from a successful, validated member answer are written, `NONE` for an
id it did not list included, each through a temporary file and `mv`. A failed lookup writes nothing.
The role is read fresh instead, and the cache never fails a verb:

| Check | Rule |
|---|---|
| Directory | an absolute path, not a symlink, a directory of the current user, and `ls -ld` reports `drwx------` (a trailing `@` or `.` is allowed, `+` is not). Otherwise one stderr line and no cache |
| File | a regular file, not a symlink, holding one object |
| Content | `scope` and `id` match, and `role` is one of `OWNER`, `MEMBER`, `COLLABORATOR`, `NONE` |
| Age | 0 to 900 seconds; a future time is ignored |
| Answer | its issues all give the same, non-empty `scope` |

On macOS `ls` marks a directory that has both extended attributes and an ACL with `@`, not `+`, so
the directory rule does not catch an ACL there. The directory `harness-status.sh` makes is new and
private; check the ACL of one you supply yourself.

**Label events.** The plain form prints the time of each `add` or `remove` event for the label,
oldest first. An event whose label is `null` (a deleted label) **fails** that form: callers use it to
withhold a carry-over approval, so "cannot tell" must not read as "no event". `--added-and-closed`
prints `labeled` for an `add` only and `closed` for a closed state event, merged by time, and skips a
null-label event, which can only remove an approval.

**The host check.** `glab` uses `gitlab.com` when it has no signed-in host for the directory, which
would read a same-named project there, with a stranger as its Owner. So every project or issue
`web_url` must be an `http(s)` URL on the expected host: the first non-empty of `GITLAB_HOST`,
`GITLAB_URI` and `GITLAB_URL`, else the host of the `origin` remote, compared without scheme, user,
port, path or case. A mismatch, or no expected host, exits 1 naming `GITLAB_HOST`. `issue
label-events` carries no URL (its caller has read the issue in the same pass), and an empty list
carries none either, so neither is checked: an empty answer from the wrong host is not detected (the
stop switch, for one, would read it as no stop issue).

**What each caller does on GitLab.** No caller was changed for GitLab; several still name `gh` in
what they print.

| Caller | Behaviour |
|---|---|
| `find-planning-work.sh` | works; it uses only the six verbs |
| `find-implementation-work.sh` | reads, but no approval covers a plan (an otherwise good one ends `plan-edit-unreadable`); it never calls `issue comment-updated` |
| `harness-status.sh` | the issue buckets work, with a role cache for the run; `change list` is retried after 30 s, then `prs_query_unavailable` and `degraded: true`, and the "not implemented" line shows on stderr |
| `harness-stop.sh` | works through `issue list --direct`; it still requires `gh` on the PATH and reports `stop=unknown`, which halts, without it; its `clear=` line names `gh` |
| `merge-floor.sh` | exits 2 without `gh` on the PATH; with it, `change view` fails twice and it holds. It can never pass |
| the doctor | the `WARN` on how the backend was chosen, sign-in lines that name `gh`, and every lifecycle label reported missing |
| `cleanup-after-merge.sh` | syncs the default branch, keeps every branch, skips all label repair |
| `tracker-sync.sh` | page mode reads only `repo info`, so it works, except for a nested-group project (`bad-repo-name`); sync mode fails at `milestone list` |
| `setup-labels.sh`, `full-auto-order.sh` | fail or reject at their first unimplemented verb |

A GitLab Reporter can add labels, `plan-approved` among them, though its role reads `NONE` here. No
script on this backend acts on such a label: the build path stays closed, as above.

**The live suite.** `dev/live/gitlab-read.sh` runs the six verbs against a real project you can throw
away, and checks what the suites' fake `glab` assumes about the server (paging, the `user_ids[]` and
`not[labels]` filters, the exit status of a missing issue). It is opt-in and never runs in CI. It
reads `TBF_LIVE_GITLAB_HOST`, `TBF_LIVE_GITLAB_PROJECT`, `TBF_LIVE_GITLAB_TOKEN` and
`TBF_LIVE_GITLAB_CONFIRM` (which must equal the project path), and optionally
`TBF_LIVE_GITLAB_PROTOCOL` (`https`, the default, or `http`). It creates two issues, a note and
label events, then deletes them, or closes them when it may not delete. It exits 0 when every check
passed, 1 when one failed, and 2 when it did not run, and prints only check names, `PASS` or `FAIL`
and fixed reasons, never a variable's value.

## Permissions

`templates/repo-settings.json` allows `forge.sh` one verb at a time and never as
`Bash(forge.sh:*)`: the reads `issue list`, `issue view`, `issue authors`, `issue label-events`,
`auth check`, `repo info`, `change list`, `change view`, `change checks`, `ci runs` and
`ci run-log`, and the writes `issue create`, `issue comment`, `issue label-add`,
`issue label-remove`, `issue block`, `change create`, `change edit` and `change update-branch`,
each as `Bash(forge.sh <group> <verb>:*)`. An entry covers every shape of its verb. A backend takes
no entry: only `forge.sh` runs it. The gate's `bin/` bijection (assertion 2.4) accepts either entry
form, exempts `bin/forge-*.sh`, and fails a script that has both a blanket and per-verb entries.

No entry is given for `issue close`, `label list`, `label ensure`, `milestone list`,
`repo protection`, the `snapshot` verbs, `issue comment-updated`, `issue provenance`,
`issue body-edited`, `auth whoami` or `backend`: only harness scripts run those, each under its own
entry (`full-auto-order.sh` under `Bash(full-auto-order.sh consume:*)`, `cleanup-after-merge.sh`
under its own, and so on). `repo create` and `repo list` have none either: only `project-kickoff`
runs them, with the human present, and a permission prompt there is intended. The template allows
no host CLI command: its `Bash(gh …)` allow entries are gone, and any a consumer's settings still
hold are theirs to keep or delete.

The Codex rules file mirrors the template with one three-token `prefix_rule` per allowed verb, plus
rules for `repo create` and `repo list`, and one `host_executable` pin for `forge.sh`; it never
gates a backend and has no allow rule for the host CLI itself. Whether Codex matches these
multi-token rules beside a pinned executable is not verified live — see
[codex.md](codex.md#honest-limits).

The merge is denied by default under both spellings. `templates/repo-settings.json` lists
`Bash(gh pr merge:*)` and `Bash(forge.sh change merge:*)` under `deny`, and `templates/codex.rules`
carries the matching `forbidden` rules. Merge autonomy means lifting **both** denies and allowing
`Bash(forge.sh change merge:*)`, the command the merge pass runs; either deny alone blocks it, the
`gh` one through the verb's own settings check (above).

The implementer and verifier subagents inherit the allow list, so `hooks/agent-boundary.sh` denies
them `forge.sh` and the backend files as command words, next to `git`, `gh` and `glab` (#694; see
[safety-model.md](safety-model.md)). The hook gives the main session no opinion. Upgrading
consumers re-copy the permissions block (the doctor names each missing `forge.sh` entry) and, on Codex,
re-run `codex-setup.sh`.
