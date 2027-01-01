# The forge layer

> Part of the [reference documentation](README.md). A quoted section name such as "Safety model"
> or "The CLAUDE.md contract" refers to a heading in this reference set or in the top-level
> [README](../../README.md) — the [index](README.md#where-each-section-lives) says which file holds it.

The forge layer is the one place the harness talks to the code host
([ADR 0003](../adr/0003-forge-layer.md)). A harness script runs `bin/forge.sh <group> <verb> …`
instead of calling `gh` itself; `forge.sh` validates the call, chooses the backend, and runs that
backend, `bin/forge-<name>.sh`, which turns the verb into calls to that host. There are two
backends: GitHub (`bin/forge-github.sh`), which implements every verb, and GitLab
(`bin/forge-gitlab.sh`), experimental, which implements some of the read verbs, `repo create` and
`repo list`, the write verbs for issues and labels, and `change create`, `change edit`,
`change update-branch` and `change merge` (with `--squash` only; see "The GitLab mapping").
Fifteen scripts are on the layer:
`bin/find-planning-work.sh`, `bin/find-implementation-work.sh`, `bin/harness-status.sh`, the doctor,
`bin/check-harness.sh`, the merge path, `bin/merge-floor.sh` and `bin/check-decision-record.sh`, the
post-merge cleanup, `bin/cleanup-after-merge.sh`, the tracker projection, `bin/tracker-sync.sh`, the
Codex wrapper, `bin/codex-scheduled-run.sh`, label setup, `bin/setup-labels.sh`, and the stop switch,
`bin/harness-stop.sh`, the full-auto order check, `bin/full-auto-order.sh`, and the plan
comparison, `bin/plan-overlap.sh`, the reader of the "Integration branches" section,
`bin/integration-base.sh`, and the setup command, `bin/integration-setup.sh`. No `bin/` script but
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
forge.sh issue edits <number>
forge.sh issue ref <number>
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
forge.sh change checks --branch <branch> --watch [--commit <sha>]
forge.sh change create --title <text> --body-file <path> [--head <branch>] [--base <branch>]
forge.sh change edit [--branch <branch>] --body-file <path>
forge.sh change update-branch <number>
forge.sh change merge <number> --squash|--merge|--rebase --match-head-commit <sha>
forge.sh change ref <number>
forge.sh ci runs --workflow <name> --commit <sha> --event push --limit <n> --json <fields>
                 [--jq <filter>]
forge.sh ci runs --workflow <name> --branch <branch> --event schedule --limit <n> --json <fields>
                 [--jq <filter>]
forge.sh ci run-log <run-id>
forge.sh ci rerun <run-id>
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
| `issue create` | `--title <text>` (non-empty), then `--body <text>` (non-empty) or `--body-file <path>`, then any number of `--label <name>`, then at most one `--milestone <title>`, last | one line, the new issue's URL, whose last path part is its number. For GitHub it is the host's own output, passed through unchanged; GitLab prints `<project web_url>/-/issues/<iid>` |
| `issue authors` | none | one line per open issue, pull requests excluded: `<number> <association> <login>` (association `MISSING`, login `unknown` when the forge omits it) |
| `issue label-events` | `<number> <label>` | one line per label event (the label added or removed) naming `<label>` on that issue: its timestamp. The GitLab backend adds `added` or `removed`, the actor and the actor's association: `<timestamp> added\|removed <actor> <association>` |
| `issue label-events` | `<number> <label> --added-and-closed` | one line per event that is either an addition of `<label>` (never a removal) or a close of the issue: `<event> <timestamp> <actor>`, event `labeled` or `closed`, actor `unknown` when the event carries none. The GitLab backend ends each `labeled` line with the actor's association |
| `issue comment-updated` | `<comment-id>` | the comment's last-edit timestamp, one line, or nothing at all when the host reports none. The GitLab backend prints the creation time of a comment never edited, and fails rather than print nothing (see "A comment's edit time") |
| `issue comment` | `<number>` then `--body <text>` (the text is not empty and is one argument, however many lines it holds) or `--body-file <path>` | one opaque reference to the new comment; a caller may hold it or hand it back but never parses it. The GitHub backend passes the command's stdout through unchanged; the GitLab backend prints `<issue web_url>#note_<id>`, the `url` that `issue view --json comments` gives the same comment. The GitLab backend refuses, with exit 2 and no call, a text whose first word is `approve` or `approved` in any case |
| `issue label-add` | `<number> <label>` | stdout is not part of the contract |
| `issue label-remove` | `<number> <label>` | stdout is not part of the contract |
| `issue block` | `<number> <number>[,<number>]...`: the blocked issue, then the issues that block it | stdout is not part of the contract. The GitLab backend keeps the links in the issue body (see "The blocked-by line") and refuses, with exit 2 and no call, a number that is 0 or over 10 digits, or the issue itself among its blockers |
| `issue close` | `<number>` | stdout is not part of the contract |
| `issue provenance` | `<number>` | one JSON object, `{number, url, is_pull_request, state, created_at, author_login, author_is_bot, labels, body}`: the issue's number and url, whether the number names a pull request, its state, creation time (UTC, `YYYY-MM-DDTHH:MM:SSZ`), the author's login as the forge spells it (`""` when absent; an app's login is expected to be `<slug>[bot]`, not yet probed live for an app-authored issue) and whether it is a bot, the label names as an array, and the body (`""` when absent) |
| `issue body-edited` | `<number>` | one JSON object, `{number, last_edited_at}`: the issue's number, and the time its body was last edited (`null` for a body never edited). A caller requires the object, the number it asked for and the `last_edited_at` key, so an empty reply or one carrying no issue is never read as "never edited". The call fails (non-zero exit) for a number that names no issue or names a pull request |
| `issue edits` | `<number>` | one JSON object, `{number, edits}`: the changes of the issue's title and description, oldest first, each `{author:{login}, authorAssociation, createdAt, what}` with `what` `title` or `description`, without the entry that records the issue's creation. `authorAssociation` is the issue's own when the editor is its author, `MISSING` when the forge names no editor (`login` is then `unknown`), and `WRITE_ACCESS` for any other named editor. A caller requires the object and the number it asked for, so an empty reply is never read as "no change". GitHub only (#750): the GitLab backend exits 2, and has the `contentEdits` field instead |
| `issue ref` | `<number>` | how text on this host names that issue: `#<number>`. `forge.sh` answers it itself, after the backend choice, with no backend run and no host CLI call |
| `auth whoami` | none | the login the forge CLI is authenticated as, one line |
| `auth check` | optionally `--host github` or `--host gitlab` | free text a caller discards and never logs (for GitHub, gh's account and token-scope report, passed through unchanged; for GitLab, the one line `gitlab: signed in`); the exit status says whether the forge CLI is installed and authenticated |
| `repo info` | `--json <fields>` (required, once); `--jq <filter>` (at most once) | the repository's requested fields as JSON; with `--jq`, whatever the filter prints |
| `repo protection` | `<owner/name> <branch>`, then optionally `--rules` | the branch's protection document as JSON; with `--rules`, the JSON array of rules in force on the branch. The call fails when there is no such document |
| `repo create` | `<name> --private\|--public\|--internal --host github\|gitlab`, in that order: creates the repository from the current directory and sets it as the `origin` remote | for GitHub, the host's own output, passed through unchanged; for GitLab, one line, the new project's web address |
| `repo list` | `--host github` or `--host gitlab` | for GitHub, the host's own repository listing, text, passed through unchanged; for GitLab, one line per project, its path, a tab and its web address |
| `label list` | `--json <fields>` (required, once); `--limit <n>`, `--jq <filter>` (each at most once) | the repository's labels as JSON with the requested fields; with `--jq`, whatever the filter prints |
| `label ensure` | `<name>`, `--color <hex6>` (six hex digits, no `#`), `--description <text>` (one argument, non-empty) | stdout is not part of the contract; the label exists with that colour and description afterwards, created or updated. On GitLab a label inherited from a parent group is left as it is, with one stderr line and exit 0 |
| `milestone list` | `<owner/name>` | the repository's open milestones as one JSON array, first 100 |
| `snapshot branch` | `<owner/name> <branch>` | the branch's JSON document |
| `snapshot checks` | `<owner/name> <sha>` | the commit's check runs as one JSON document, first 100 |
| `snapshot tree` | `<owner/name> <sha>` | the commit's or tree's full recursive file tree as one JSON document |
| `snapshot blob` | `<owner/name> <sha>` | the blob's JSON document (its content base64-encoded) |
| `snapshot issues` | `--state open` or `--state closed`, then optionally `--milestone <n>` or `--closed-since <YYYY-MM-DD>` (not both), then `--limit <n>` and `--json <fields>`, in that order | JSON array of issues with the requested fields |
| `snapshot changes` | `--state open` or `--state all`, `--limit <n>`, `--json <fields>`, in that order | JSON array of changes with the requested fields |
| `change list` | `--state open`, `--state all` or `--state merged` (required, once); `--json <fields>` (required, once); `--limit <n>` (at most once) | JSON array of changes (pull requests) in that state (`all`: every state), with the requested fields |
| `change view` | `<number>` then `--json <fields>`, then optionally `--jq <filter>` (non-empty) | one JSON object with the requested fields of that change; on GitHub any field list is passed through, with no bundling and no fixed field set, and GitLab accepts only the fields listed under "The GitLab mapping"; with `--jq`, whatever the filter prints |
| `change view --branch` | `--branch <branch> --json <fields>`, then optionally `--jq <filter>` | the same, for the change whose head is `<branch>`; with `--jq`, whatever the filter prints |
| `change checks` | `<number>` then `--json <fields>` | the JSON array of the change's checks with the requested fields, or exactly `none` (one line, exit 0) when the change has no checks at all |
| `change checks --text` | `<number> --text` | a text listing of the change's checks (GitHub: `gh`'s own), or exactly `none` as above |
| `change checks --watch` | `--branch <branch> --watch`, then optionally `--commit <sha>`, the commit the caller has just pushed | waits until the checks finish. GitHub: `gh`'s own watch output, untouched (`--commit` is not used); GitLab: the final listing, of that commit when `--commit` is given. A change with no checks is not shown as `none`: it is a message with a non-zero status, which on GitLab comes only after about a minute with no pipeline |
| `change create` | `--title <text>` (non-empty), `--body-file <path>`, then optionally `--head <branch>`, then optionally `--base <branch>`, in that order; without `--base` the change targets the default branch | for GitHub, the host's own output (the new pull request's url); for GitLab, one line, the new merge request's url. The url's last path part is the change's number on both |
| `change edit` | optionally `--branch <branch>`, then `--body-file <path>`: replaces the body of that change, or with no `--branch` of the current branch's | stdout is not part of the contract |
| `change update-branch` | `<number>`: merges the base branch into the change's branch | stdout is not part of the contract. Refused for a change whose head is an integration branch (see "Exit codes") |
| `change merge` | `<number>`, one of `--squash`, `--merge` or `--rebase`, then `--match-head-commit <sha>` | stdout is not part of the contract. Refused while a settings file denies merging (see "`change merge` and the settings check"), and for a change whose head is an integration branch (see "Exit codes"). The GitLab backend takes `--squash` only (exit 6 for the other two) |
| `change ref` | `<number>` | how text on this host names that change: `#<number>` on GitHub, `!<number>` on GitLab. Answered by `forge.sh` itself, like `issue ref` |
| `ci runs` | `--workflow <name>`, then `--commit <sha> --event push` or `--branch <branch> --event schedule`, then `--limit <n> --json <fields>`, then optionally `--jq <filter>` (non-empty), in that order | JSON array of CI runs with the requested fields; with `--jq`, whatever the filter prints. The GitLab backend takes the `--commit` form only (exit 6 for the other) |
| `ci run-log` | `<run-id>` | the log of that run's failed steps, text |
| `ci rerun` | `<run-id>`: reruns that run's failed jobs and their dependencies. It does not check which workflow the run belongs to | stdout is not part of the contract. Not supported on GitLab (exit 6) |
| `backend` | optionally `--how` | the chosen backend's name, one line; with `--how`, the name, a space and what chose it: `env` (`HARNESS_FORGE`), `section` (the `## Forge` section) or `origin` (the `origin` remote's host) |

Argument rules, all checked by `forge.sh` before any backend runs:

- `<name>`, a label, matches `[A-Za-z0-9][A-Za-z0-9._-]*`. It is spliced into a search query and a
  filter, so a space, a colon, a quote or a leading dash is refused rather than escaped.
- `<number>` and `<n>` (an issue or change number, or a CI run id, included) are digits only. Where
  the verb table says "then", or shows one shape, the arguments come in that order and nothing else
  may follow. `issue label-add` and `issue label-remove` take the number and one label; `issue
  close`, `issue provenance`, `issue body-edited` and `issue edits` take the number alone, and
  `auth whoami` takes nothing. `change view --branch`, `change edit --branch` and `change checks --branch` refuse a
  branch of digits only (the host would read it as a change number).
- `--body-file <path>` names a readable regular file whose name does not start with `-`, so it can
  be read neither as a flag nor as standard input. `forge.sh` checks the file and hands the path on;
  it does not read the text.
- A milestone `<title>` is not empty, does not start with `-` and holds no control character; it is
  one argument, spaces and all.
- A workflow `<name>` is 1 to 100 letters, digits, spaces and `. _ -` (the grammar of the
  `## Post-merge CI` section) and does not start with `-`. `--event` takes `push` with `--commit`
  and `schedule` with `--branch`; the `--branch` value follows the `<branch>` rule below.
- The repository `<name>` of `repo create` is a label-shaped name, an `<owner/name>` slug or, on
  GitLab only, the path of a project in a nested group (below). It does not start with `-`.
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
  refused. `repo create`, `repo protection`, `milestone list` and the `snapshot` verbs that take one
  also accept three or more such parts, the path of a project in a nested GitLab group; unless the
  chosen backend is `gitlab`, `forge.sh` then refuses it after the backend choice, with the same
  message and exit 2 (so with no usable backend it is exit 3).
- `<branch>`, wherever a verb takes one (`repo protection`, `snapshot branch`, `change view`,
  `change edit`, `change checks` and `ci runs` with `--branch`, `change create --head` and `--base`), is not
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
`ci run-log` print text a session reads and no script parses: the host CLI's own on GitHub, and lines
the backend builds on GitLab (see "The GitLab mapping"). `issue ref` and `change ref` print one
short line, the reference.
`change checks` prints the single token `none`, not JSON, for a change with no checks at all
(not with `--watch`); the
backend owns recognising that case, so a caller compares stdout with `none` and never reads the
host's own wording. **Timestamps** in a `label-events` line are UTC and
whole-second, `YYYY-MM-DDTHH:MM:SSZ`; the harness compares them as strings.

**Streams.** stdout carries the verb's output only; diagnostics go to stderr. `forge.sh` writes no
file, and the host CLI's own stderr reaches the caller from either backend, so a caller that wants a
quiet failure redirects stderr itself. The rest of this paragraph is about the GitHub backend (the
GitLab one builds each answer from several calls, so a caller that kills the process it started
does not necessarily reach a `glab` call still running). Every verb that runs a backend, but `change checks` without
`--watch`, runs the host's command as the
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
| 2 | Usage error: an unaccepted shape (a reason on stderr, nothing on stdout, no backend run), a `--body-file` that is not a readable file or a bad `--host` value included. Also the status of a backend that refuses a verb it does not implement, and of the GitLab backend's refusal to post an approval text with `issue comment` |
| 3 | No usable backend: a bad `HARNESS_FORGE` value, a malformed `## Forge` section, an unknown or absent `origin` host, or a backend that is not installed. One stderr message names the three ways to fix it (`HARNESS_FORGE`, the `## Forge` section of `CLAUDE.md`, the `origin` host). `--host` is answered here too when that backend is not installed |
| 5 | From `forge.sh` itself, a refusal: `change merge` when the settings check refuses (no backend run), and `change update-branch` or `change merge` when the change's head is an `integration/*` branch (#761; the backend reads the head and writes nothing). One stderr line, nothing on stdout. The head is read only inside a repository that has some `refs/remotes/origin/integration/*` ref (or whose refs cannot be listed); a head that cannot be read exits 1, with a stderr line from `forge.sh` after any the backend printed, and writes nothing |
| 6 | Not supported on this backend: the host has no counterpart the backend offers. One stderr line containing `is not supported on this backend`, nothing on stdout, no call. Only the GitLab backend exits it, for every `snapshot` verb, for `repo protection --rules`, for `change merge` with `--merge` or `--rebase`, for `ci runs --event schedule` and for `ci rerun` |
| 127 | `auth check` only: the forge CLI is not installed (the backend says so on stderr). Every other verb leaves 127 to the backend's own status |
| anything else | The backend's own status — for GitHub, `gh`'s (1, 2, 4 and 8 are all possible; `change checks` exits 8 while checks are pending); for GitLab, 1 for a failed or unreadable call, for a write whose label or milestone does not exist or whose answer does not show the change, for a branch with no merge request or no protection rule, for a detached `HEAD` where a branch is needed or a project with no default branch where one is needed, for a `change update-branch` whose merge request is closed, merged, from another project, from the default branch or not at the head on `origin`, that cannot read the project or its default branch, that meets a conflict or a failed git step, or whose push GitLab does not show, for a `change merge` whose merge request is not open, has another head or does not become mergeable, or that a failed or unreadable merge call leaves unmerged or unreadable, for a `repo create` that finds no git repository or an `origin` already, cannot confirm the host, the username or the namespace, gets no readable answer or another path or visibility back, or cannot set `origin`, for an `<owner/name>` that is not this directory's project, and for a failed or canceled check in `change checks --text` or `--watch`, for a `--watch --commit` whose commit GitLab does not show as the head, and 8 for a pending one in `--text`. A caller treats any non-zero status of a verb as a failure, except that 8 from `change checks` means pending, and uses `forge.sh backend` to tell a missing backend from an outage |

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
neither discovery script nor the stop check either). `plan-overlap.sh` runs it after it has checked
its arguments and exits 1, not 2 (its usage error), with empty stdout when it fails.
`integration-base.sh` runs it in `list`, and in `for-issues` without `--at`, after it has checked
its arguments, and exits 2 with empty stdout when it fails; `ready`, `--check` and
`for-issues --at` do not run it. `integration-setup.sh` runs it after it has checked its arguments,
and exits 2 with empty stdout when it fails.
`merge-floor.sh` runs the check after its stop
check, so a set stop switch still reads `floor=stop` (exit 3), and exits 2 with empty stdout when it
fails; `check-decision-record.sh` runs it after it has read the CLAUDE.md declaration and before it
fetches the issue body, and exits 2 the same way. The doctor runs the check before its first
forge read and, when it fails, prints one `FAIL` line, `no usable forge backend — <reason>`, none
of its three `gh` auth lines, and takes the "gh not ready" branch of every check that needs the
forge. When the check succeeds, the doctor asks `forge.sh backend --how` and prints one `PASS` line,
`forge backend: github (chosen by …)` or `forge backend: gitlab (chosen by …)`, naming the
`HARNESS_FORGE` environment variable, the `## Forge` section of CLAUDE.md or the origin remote's
host; an answer it does not recognise is a `WARN`, `forge backend: could not tell how it was chosen`.
On GitLab its sign-in lines name `glab`, and it checks four project settings (see "The GitLab
mapping").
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
reads `stop=unknown` (exit 4) where it used to ask `gh` directly; set either one. Separately from
any up-front check, `harness-stop.sh`, `merge-floor.sh` and `check-decision-record.sh` ask
`forge.sh backend`, stderr discarded, which command to look for, `gh` or `glab`; with no usable
backend they look for neither, and the run fails as described above.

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
`setup-labels.sh`, `harness-stop.sh`, `full-auto-order.sh`, `plan-overlap.sh`, `integration-base.sh` and
`integration-setup.sh` each run `forge.sh` from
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
| `issue edits` | `gh api graphql -F owner='{owner}' -F name='{repo}' -F number=<number> -f query=<query> --jq <filter>`, one call: the query reads the issue's author, `authorAssociation`, `createdAt`, `lastEditedAt` and `editor`, the newest 100 `userContentEdits` and the newest 100 title renames; the filter builds the object above, adds the `lastEditedAt` edit in case the list leaves it out, and has no default for a missing list, so such an answer fails the call |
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
| `change checks --watch` | `gh pr checks <branch> --watch`, `exec`ed: nothing is captured or rewritten. A `--commit` is accepted and not passed on |
| `change create` | `gh pr create --title <text> --body-file <path>`, then `--head <branch>` if given, then `--base <branch>` if given |
| `change edit` | `gh pr edit`, then `<branch>` if given, then `--body-file <path>` |
| `change update-branch` | `gh pr update-branch <number>` |
| `change merge` | `gh pr merge <number> <method> --match-head-commit <sha>` |
| `ci runs` | `gh run list` with the arguments as given |
| `ci run-log` | `gh run view <run-id> --log-failed` |
| `ci rerun` | `gh run rerun <run-id> --failed` |

If `gh` rewords the no-checks message, a caller that opts a no-CI repository in holds every change:
it fails closed, and loudly.

`<q>` is `is:open is:issue` followed by ` label:<name>` for each `--label` and ` -label:<name>` for
each `--without-label`, in the order the flags were given, passed as one argument. Both `--paginate`
filters run once per page (as one array document), so each starts with `.[] | `. A
`comment-updated` call prints nothing, with exit 0, when the comment has no `updated_at`, which is
how a caller tells that from a failed read. Limits such as the
number of comments `issue list --json comments` returns per issue are `gh`'s own.

## The GitLab mapping

To set up a project on GitLab, and for what a token needs, see the setup guide,
[gitlab.md](gitlab.md). This section is the mapping behind it.

GitLab support is **experimental** (#684). `bin/forge-gitlab.sh` implements `auth check`,
`repo info`, `repo protection`, `issue list`, `issue view`, `issue authors`, `issue label-events`,
`issue comment-updated`, `label list`, `milestone list`, `change list`, `change view`,
`change checks`, `ci runs`, `ci run-log` and `repo list`, and the writes `repo create`, `issue create`, `issue comment`, `issue label-add`, `issue label-remove`,
`issue block`, `issue close`, `label ensure`, `change create`, `change edit`,
`change update-branch` and `change merge`, with the arguments in "Verbs" (`issue ref` and
`change ref` never reach it). It reaches GitLab's API only through `glab api`, so it
relies on no default of a wrapped `glab` command: a read is `--method GET`, adding `--paginate` for a
list read to the end, except the GraphQL query of `issue comment-updated`, which is a `POST`; a write
is described under "Writes"; `change update-branch` also uses `git` against `origin`, and
`repo create` adds that remote with it.
A GitLab change is a merge request, and its number is the merge request's `iid`.
`:id` in a path is `glab`'s own placeholder for the project of the current directory. Each answer is
built in full before anything is printed: a call that fails, or returns something the backend cannot
read, fails the whole verb with exit 1 and nothing on stdout. An empty response is a failure, never
an empty list. `glab`'s stderr passes through, the body of a failed call is not printed, and
`GLAB_DEBUG_HTTP` is unset so no request header reaches a log. It needs `glab`, signed in to the
project's host (`glab auth login`, or `GITLAB_TOKEN` with `GITLAB_HOST`), `jq`, and `git`.

Every `snapshot` verb, `repo protection --rules`, `change merge` with `--merge` or `--rebase`,
`ci runs` with `--event schedule` and `ci rerun`
exit 6 with one stderr line, `forge-gitlab.sh: '<what>' is not supported on this backend`: the
tracker's snapshot is out of scope on GitLab, there are no rulesets, a merge there lands as one
commit, and this backend reads no scheduled pipeline and reruns none. Any other verb it does not implement exits 2 with one stderr line,
`forge-gitlab.sh: '<group> <verb>' is not implemented for GitLab yet (#684)`. Neither makes a call.
On this backend a failed or unreadable call exits 1,
never 2; a missing `jq` or `glab` and a failing `--jq` filter exit 1 too.

| Read | `glab api` path (all `--method GET` except `issue comment-updated`) | Paged |
|---|---|---|
| `auth check` | `user`; requires a numeric `id`, prints `gitlab: signed in` and never the user document. Exit 127 when `glab` is not installed | no |
| `repo info` | `projects/:id` | no |
| `repo list` | `user`, then `projects?membership=true&order_by=created_at&sort=desc&per_page=30` | no: the 30 newest |
| `repo protection` | `projects/:id`, then `projects/:id/protected_branches?per_page=100` | the rules |
| `label list` | `projects/:id`, then `projects/:id/labels?per_page=100` | the labels |
| `milestone list` | `projects/:id`, then `projects/:id/milestones?state=active&per_page=100` | no: the first 100 |
| `issue list` | `projects/:id/issues?scope=all&state=opened&order_by=created_at&sort=desc&per_page=100`, then `&labels=A,B`, then `&not[labels]=C,D` | yes |
| `issue list --direct` | the same with `state=opened`, `closed` or `all`, and `&milestone=<URL-encoded title>` last | yes |
| `issue view <number>` | `projects/:id/issues/<number>` | no |
| fields `comments`, `contentEdits` | `projects/:id/issues/<number>/notes?order_by=created_at&sort=asc&per_page=100`, per issue, one read for both | yes |
| field `stateReason` | `projects/:id/issues/<number>/resource_state_events?per_page=100`, per issue | yes |
| field `blockedBy` | no call: read from the issue's `description` | no |
| `issue authors` | the open list without filters, then the role lookup | yes |
| `issue comment-updated <comment-id>` | `graphql`, `--method POST`: `Query.note` with `gid://gitlab/Note/<comment-id>` as a variable, the JSON on stdin | no |
| `issue label-events` | `projects/:id/issues/<number>/resource_label_events?per_page=100`, then the role lookup, never from the cache | yes |
| `… --added-and-closed` | the label events, the state events, then the role lookup | yes |
| role lookup | `projects/:id/members/all?per_page=100&user_ids[]=<id>…`, at most 50 ids a call | yes |
| `change list` | `projects/:id/merge_requests?scope=all&state=opened\|merged\|all&order_by=created_at&sort=desc&per_page=<n>`; above 100, `per_page=100` | up to 100, one page; above, yes |
| `change view <number>` | `projects/:id/merge_requests/<number>` | no |
| `change view --branch` | the list with `state=all&per_page=100&source_branch=<URL-encoded branch>` | yes |
| field `files` | `projects/:id/merge_requests/<number>/diffs?per_page=100` | yes |
| head pipeline | `projects/:id/merge_requests/<number>`; with no head pipeline, `…/<number>/pipelines?per_page=100`; for merged results, `projects/:id/repository/commits/<sha>` | the list |
| `change checks` | the head pipeline, then `projects/:id/pipelines/<id>/jobs?per_page=100` | the jobs |
| `ci runs` | `projects/:id/pipelines?sha=<sha>&source=push&order_by=id&sort=desc&per_page=100` | yes |
| `ci run-log <run-id>` | `projects/:id/pipelines/<run-id>/jobs?per_page=100`, then `projects/:id/jobs/<id>/trace` per failed job | the jobs |

**Writes.** Each write verb reads the issue, the project or the merge request first and checks its
host (`repo create`, which has no project yet, reads the signed-in user), then sends one request, `glab api <path> --method POST|PUT --header 'Content-Type:
application/json' --input -`, with the JSON on stdin, so no title, body or description is an
argument of `glab`. It checks the answer before it reports success. No write is retried.
`change update-branch` is the exception to the one request: it writes with `git push` (below).
`change merge` may wait before its request and, when that fails, reads the merge request once more
(see "Merging a change" below).

| Write verb | `glab api` calls, in order |
|---|---|
| `repo create` | GET `user`; with an owner, GET `namespaces/<URL-encoded owner>`; POST `projects` with `name`, `path`, `visibility`, `merge_method: ff`, `squash_option: default_on`, `autoclose_referenced_issues: true`, and `namespace_id` with an owner |
| `issue comment` | GET the issue; POST `projects/:id/issues/<number>/notes` with `body` |
| `issue create` | GET `projects/:id`; with `--label`, GET the labels; with `--milestone`, GET `projects/:id/milestones?state=active&per_page=100`, paged; POST `projects/:id/issues` with `title`, `description`, `labels`, `milestone_id` |
| `issue label-add` | GET the issue and the labels; PUT the issue with `add_labels` |
| `issue label-remove` | GET the issue; PUT the issue with `remove_labels` |
| `issue block` | GET the issue and each blocker; unless the line is right already, PUT the issue with `description`, and `lock_version` when the read gave one |
| `issue close` | GET the issue; unless it is closed already, PUT the issue with `state_event: close` |
| `change create` | GET `projects/:id`; POST `projects/:id/merge_requests` with `title`, `description`, `source_branch`, `target_branch` |
| `change edit` | GET the branch's merge requests, as `change view --branch` does; PUT `projects/:id/merge_requests/<iid>` with `description` |
| `change merge <number>` | GET `projects/:id/merge_requests/<number>`, repeated while its merge status is not settled; PUT `projects/:id/merge_requests/<number>/merge` with `sha` and `squash`; when that fails, the GET once more |
| `label ensure` | GET `projects/:id` and the labels; POST `projects/:id/labels` for a new name, or PUT `projects/:id/labels/<id>` for the project's own label |

- **A label must exist.** GitLab creates a label that an add names, so `issue label-add` and
  `issue create` read the labels (parent groups' included) first, and a missing one exits 1 naming it,
  before any write.
- **A milestone** is matched by its exact title among the project's own active milestones and sent as
  its global `id`. No match exits 1 before any write. Group milestones are not matched.
- **The answer is checked.** A request the server accepts while leaving out a requested label or
  milestone, keeping a removed label, leaving the issue open or not holding the blocked-by line exits 1. For `issue create` the message
  names the issue that was created. The answer to `change create` must hold the source branch, the
  target branch and the description that were sent (trailing whitespace apart), and the message names
  the merge request that was made; the answer to `change edit` must hold the description.
- **A lost answer.** When the POST of `issue comment`, `issue create`, `change create` or `repo
  create` fails, or its answer cannot be read, the verb exits 1 with one line saying the write may
  have been made: look before repeating it.
- **Which merge request.** `change create` takes `--head`, or else the current branch, as the source
  and `--base`, or else the project's default branch, as the target; a detached `HEAD` without
  `--head`, or no `--base` in a project with no default branch, exits 1 with no write. `change edit` takes the merge request of `--branch`,
  or else of the current branch, as `change view --branch` picks it, so never a fork's.
- **Quick actions.** GitLab runs a line such as `/label ~plan-approved` in a description or a comment
  with the writer's rights, and the harness quotes other people's text. So every description and
  comment, of an issue or a merge request, is sent with its carriage returns deleted and one space
  before each line that starts with `/`, inside code blocks too. Nothing else in the text is changed. Titles and label names are sent
  as they are. `issue block` sends the whole description back, so a line that someone else wrote gets
  the space too.
- **No approval text.** `issue comment` posts with the harness's token, and the harness quotes other
  people's text. So a comment whose first word is `approve` or `approved`, in any case, after any
  leading whitespace and judged after the carriage returns are deleted, is refused with exit 2 and no
  call. A word ends at whitespace, so `approves` and `approve,` are posted, and so is the word further
  into the text. This stops an approval posted through this verb only: a session that calls `glab` itself, or a GitLab
  Duo session posting under a person's name, is not stopped by it.

**Creating a project.** `repo create <name>` takes a name, `<owner/name>` or a nested path:

- **Refused with no call** unless the directory is in a git repository with no `origin`, and one of
  `GITLAB_HOST`, `GITLAB_URI` and `GITLAB_URL` is set, `gitlab.com` included. No host is assumed.
- **The host is proved** by the signed-in user's `web_url` before anything is created. With an
  owner, the namespace's `full_path` must be the owner asked for, ignoring case: GitLab reads an
  owner of digits as an id.
- **The answer** must hold the path and the visibility asked for, on that host; otherwise the verb
  exits 1 and sets no `origin`. When it does not confirm the three merge settings, the project
  stands, one stderr line says so and the doctor names what to change. "Pipelines must succeed" is
  not sent.
- **`origin`** is `<web_url>.git`, over HTTPS, so pushing needs a git credential for that host. You
  may switch it to SSH; when the SSH host differs from the web host, set `GITLAB_HOST`.

Neither `repo create` nor `repo list` has been run against a live GitLab.

**Updating a change's branch.** GitLab's API has no merge of the base into a merge request's branch,
so `change update-branch <number>` makes that merge on this machine and pushes it:

1. The merge request is read. It must be open and its source branch must be in this project.
2. The project is read, and the source branch must not be its default branch: that refuses with
   exit 1 before any fetch. A project that cannot be read, or has no default branch, refuses too,
   because the default branch cannot then be ruled out.
3. `git fetch` of its source and target branch from `origin`. The source tip there must be the merge
   request's `sha`.
4. When the target tip is already in the source branch, it exits 0 without a push.
5. `git merge-tree --write-tree` and `git commit-tree` make one merge commit: first parent the old
   head, second parent the target tip, message `Merge branch '<target>' into '<source>'`, under
   git's own identity, or `forge-gitlab.sh` when git has none. A conflict exits 1 naming the files.
6. `git push --no-follow-tags origin <commit>:refs/heads/<source>`, never forced. A user's
   `push.followTags` therefore sends no local annotated tag along.
7. The merge request is read until its `sha` is that commit: at most 30 reads, 2 seconds apart, a
   failed read counting as not shown yet. Past that it exits 1, saying the push was made.

The branch merged in is the merge request's own target branch. A refusal, a conflict or a git step
that fails before the push exits 1 with nothing pushed. No working-tree file, index or local branch
changes; git gains objects and remote-tracking refs. It needs git 2.38 or newer and push access
through `origin`. git cannot stop to ask for a password (`GIT_TERMINAL_PROMPT=0`, stdin closed); a
prompt that `ssh` itself raises is not covered. The push is made by the script, so the plugin's push
guard hook, which reads Bash commands, does not judge it. The script refuses the project's default
branch itself (step 2); for any other protected branch, the project's branch protection is what
refuses the push.

**Merging a change.** `change merge <number> --squash --match-head-commit <sha>` sends
`PUT projects/:id/merge_requests/<number>/merge` with exactly `{"sha": <sha>, "squash": true}`, so
GitLab merges that head or nothing. It never sends an auto-merge key, and it never repeats the PUT.

1. The merge request is read. It must be open, its head must be `<sha>` and its
   `detailed_merge_status` must be `mergeable`. Otherwise it exits 1 with no PUT, naming both commits
   for a moved head, or the state or status.
2. While the status is `unchecked`, `checking`, `preparing` or `approvals_syncing`, it is read again,
   at most 12 times, 5 seconds apart, each read repeating the checks of step 1. Past that it exits 1
   naming the status. The merge floor lets such a status pass, so the wait is here.
3. The PUT. It exits 0 when the answer is that merge request, `merged`, at `<sha>`.
4. Otherwise the merge request is read once more. Merged at `<sha>` exits 0 with a note on stderr.
   Another head is reported as moved, anything else is explained by the state and
   `detailed_merge_status`, and an answer that cannot be read exits 1 saying the merge may have been
   made. Nothing is decided from `glab`'s error text or status code: GitLab answers 409 for a moved
   head, and 405 with no reason for the other refusals that were probed (probe P2 of ADR 0003).

When the permission rules deny the call, or the settings check exits 5, the issue cycle prints the
merge request's URL, its head commit and "squash", for a person to merge by hand.

`--merge` and `--rebase` exit 6 with no call: a merge lands as one commit only with a squash under
the fast-forward method. The verb does not read the project's merge method or squash setting; the
doctor checks both (see "The doctor's settings checks"). With a squash setting of "Do not allow",
GitLab ignores `squash` and lands every commit.

**The blocked-by line.** GitLab's blocking links are a paid feature, so `issue block` keeps the links
of an issue in one line of its description:

```
Harness-blocked-by: 12,34
```

- **Read** (the `blockedBy` field): carriage returns are deleted, then every line that is exactly that
  form counts: numbers of 1 to 10 digits without a leading zero, separated by commas alone, nothing
  before the words and only spaces after the last number. The numbers of all such lines are read
  together, ascending, each once. A line in a code block counts, because the reader does not
  interpret Markdown. Any other line is ignored and left as it is.
- **Write** (`issue block`): the old and the new numbers, ascending, go on the last such line and the
  other such lines are deleted; with none, the line is appended after a blank line. When the one line
  there holds them already, nothing is written. Every blocker is read first, so one that does not
  exist exits 1 before any write. No verb removes a blocker: a person edits the line.
- **It is not evidence.** Anyone who can write the body can write this line, so nothing may be
  approved, skipped, held or merged because of it. Its only reader is the kickoff's resume step
  (`skills/project-kickoff/references/dependencies.md`), which uses it to avoid sending a link again.

**What has been run live**, on a local GitLab 19.7.0 (Free). At commit `42ca009` the write verbs of
that commit (`issue block` was not among them) and the probes Q1 to Q4 passed. B1 and B4 passed there
and at `0c04217`. At `0c04217` B2 passed and B3 failed, on the line
`<!-- harness-blocked-by: 12,34 -->`: the rich text editor did not keep it (how it changed it is not
known), so the line became the visible one above. On the visible line, B1, B4 and the `issue block`
check passed at `fef4882`, and B2 and B3 at `311d8bc`; B2 and B3 were not repeated later. The probes
A1 to A6 and E1 to E4 passed at `fef4882` and again at `3a3a818`; A6 then expected
`build-not-supported`.

The live suite's open-to-merged case passed at `3a3a818`, so `change create`, `change edit`,
`change update-branch` and `change merge` have run live. A first run stopped at two preconditions,
the merge commit method and "Pipelines must succeed", and attempted no merge. With both settings
changed on the test project, every check passed: one merge request went from open to merged, the
default branch gained one commit, and the issue was closed.

A whole harness cycle then ran on that instance at commit `0e0c03d`: one issue went from open to merged
with no manual step, and the cycle did the merge. The same run on GitLab.com was not completed,
because the test account could not start CI jobs. ADR 0003's amendment of 2026-12-28 has
the record.

**Not run:** A6 expecting `covered`, A7, E5, merged results pipelines (Premium), and GitLab 16.0 or
any version other than 19.7.0. ADR 0003 lists the results and the assumptions.

**A comment's edit time.** `issue comment-updated` prints one time as UTC whole seconds with a `Z`:

| The answer's `lastEditedBy` | Printed |
|---|---|
| set | `lastEditedAt` |
| `null`, and `lastEditedAt` is `null` or equals `updatedAt` | `createdAt` |
| `null`, and `lastEditedAt` differs from `updatedAt` | `lastEditedAt` |

GitLab answers `updatedAt` as the `lastEditedAt` of a comment with no stored edit time, and a
reaction moves `updatedAt`, so `updatedAt` alone says nothing about an edit.

An approval comment counts as unedited only when the printed time equals its own `createdAt` (see
"Approving a plan"). Both are whole seconds, so an edit made within the second the comment was
created cannot be seen.

The query also asks for the author, to check that the token can read users. GitLab gives a
fine-grained token that may read notes but not users a `null` author and a `null` `lastEditedBy`,
with no `errors` entry, so an edited comment would read as never edited.

The verb exits 1 with nothing on stdout on a failed call, an `errors` entry, no comment, another
comment's `id`, a `url` on another host, an `author.id` that is missing or does not start
`gid://gitlab/User/`, an unreadable `createdAt`, `updatedAt` or `lastEditedAt`, a missing
`lastEditedBy` key, or an editor without an edit time. A reply in a thread has the `id`
`gid://gitlab/DiscussionNote/<comment-id>`, which counts as that comment. `Query.note` is marked
experimental in GitLab's source, so an instance without it fails the read. All of this about GitLab
comes from a reading of its schema and source. The live suite's probes A1 to A3 have since checked
on real comments what an untouched comment, a reaction and an edit set; the rest has not been checked.

**Fields.** `issue list` and `issue view` accept these twelve and no other (exit 2): `number`,
`title`, `body`, `url`, `state`, `stateReason`, `author`, `labels`, `comments`, `blockedBy`,
`contentEdits` (this backend only), `milestone`. `repo info` accepts
`nameWithOwner`, `url`, `defaultBranchRef` and, on this backend only, five project settings the
doctor reads: `mergeMethod` (`merge_method`), `squashOption` (`squash_option`), `autocloseIssues`
(`autoclose_referenced_issues`), `pipelinesMustSucceed` (`only_allow_merge_if_pipeline_succeeds`)
and `ciConfigPath` (`ci_config_path`), each `null` when GitLab does not return it.

| Field | Source |
|---|---|
| `number` | the issue's `iid`; for `issue view` it must be the number asked for |
| `title`, `body` | `title`; `description`, or `""` |
| `url` | `web_url` |
| `state` | `opened` is `OPEN`, `closed` is `CLOSED`; anything else fails the verb |
| `stateReason` | closed: `COMPLETED` when the last `closed` state event names a merge request or a commit, else `NOT_PLANNED`. Open: `REOPENED` when the last state event is `reopened`, else `""` |
| `author` | `{login: author.username}`, `null` when there is none |
| `labels` | `[{name}]`; every label must be a string |
| `blockedBy` | `{nodes: [{number}], totalCount}` from the description (see "The blocked-by line"); with no line, empty `nodes` and 0 |
| `comments` | the notes that are not system notes, oldest first, each `{author:{login}, authorAssociation, body, createdAt, url}`: `body` byte for byte, `url` `<web_url>#note_<id>` |
| `contentEdits` | the system notes that record a change of the title or description, oldest first (time, then note id), each `{author:{login}, authorAssociation, createdAt, what}`, `what` `title` or `description`; no note text (see "Edits of the title and description") |
| `milestone` | `null`, or `{number, title}`: `number` is the milestone's `iid`. Asked for, any other shape, or an answer with no `milestone` key, fails the verb |
| `nameWithOwner`, `url`, `defaultBranchRef` | `path_with_namespace` (which may have more than two parts, in a nested group), `web_url`, `{name: default_branch or ""}` |

A comment carries **no `includesCreatedEdit`** key, so `find-implementation-work.sh` asks
`issue comment-updated` about each approval comment and, of an approved plan, about the plan comment
and each covered decision comment (a withdrawal or an approval attempt posted before the approval
included), reading the id from the `#note_` url.

**Labels.** `label list` accepts `name`, `color` and `description` (`""` when there is none), pages
to the end and then cuts to `--limit` (30 when absent; `0` is refused). The labels of parent groups
are included, as GitLab does by default. `color` is six hex digits with no `#`; a colour of any other
shape, or none, is `""`, never a failure.

**Milestones.** `milestone list <path>` first reads the project, whose path must be `<path>`
(ignoring case). It lists the open milestones of the project itself, not a group's, the first 100,
each `{number, title, description, state: "open", due_on, html_url}`: `number` is the milestone's
`iid`, `due_on` is `<date>T00:00:00Z` or `null`, and `html_url` is `web_url` when GitLab sends one
(its documentation names none), else `null`. There are **no open or closed issue counts**.

**Branch protection.** `repo protection <path> <branch>` checks the project the same way and reads its
protected branches. A rule matches `<branch>` by its exact name or with `*` as a wildcard,
case-sensitively; no match exits 1. When several rules match, each setting is the most permissive of
them, and an exact name does not override a wildcard. The document is:

| Key | Source |
|---|---|
| `required_status_checks.strict` | `true` for the merge methods `ff` and `rebase_merge` |
| `required_status_checks.contexts` | `["Pipelines must succeed"]` when the project has that setting on, else `[]` |
| `allow_force_pushes.enabled` | `true` when any matching rule allows a force push |
| `push_access_levels`, `merge_access_levels` | the distinct `access_level` values of the matching rules; `null` (an entry for a user, group or deploy key) is kept |

There is no `required_pull_request_reviews`: approval rules are a paid feature, and nothing here
requires one. A project that returns no merge method or pipeline setting, or a rule of another shape,
fails the verb.

**Lists.** After paging, the backend filters again itself (state, every `--label` present, no
`--without-label` present, an exact milestone title), then cuts to `--limit` (30 when absent; `0` is
refused). A label or milestone spelled `none` or `any`, in any case, is refused with exit 2, because
GitLab gives those words a meaning. `--jq` runs `jq -rc` over the answer, a `null` result printing an
empty line. **Timestamps** are accepted only as `YYYY-MM-DDTHH:MM:SS`, an optional fraction, then
`Z` or `±HH:MM`, and printed as UTC whole seconds with `Z`; any other shape fails the verb.

**Roles.** A comment's `authorAssociation`, the association `issue authors` prints and the one
`issue label-events` prints are a user's access level on the project (the comment's or issue's
author, or the label event's user), matched on the numeric user id. A verb reads them afresh unless
its caller gives it a role cache (below); `issue label-events` never uses one.

| Situation | Result |
|---|---|
| Level exactly 50, 40 or 30 (Owner, Maintainer, Developer) | `OWNER`, `MEMBER`, `COLLABORATOR` |
| Any other level: lower, in between or unknown | `NONE` |
| `state` missing or not `active`; `membership_state` present and not `active` | `NONE` |
| The user is not in the answer (no access, removed, deleted or ghost user) | `NONE` |
| The same id listed twice | the lower level |
| Author, event user, or their id missing or not a positive integer | `NONE` on a comment, `MISSING` in `issue authors` and on a label event |
| The member call fails (401, 403, 404, 429, 5xx, network), or answers with empty output, a non-array, or an element without a numeric `id` and `access_level` | the verb exits 1 |

`issue authors` prints `unknown` for a username that is not wholly `[A-Za-z0-9._-]`, so it cannot
forge a line; both forms of `issue label-events` do the same for an actor.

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

**Label events.** The plain form prints each `add` or `remove` event for the label, oldest first,
as `<time> added|removed <actor> <association>`. An event whose label is `null` (a deleted label)
**fails** that form: callers use it to withhold a carry-over approval, so "cannot tell" must not
read as "no event". `--added-and-closed` prints `labeled <time> <actor> <association>` for an `add`
only and `closed <time> <actor>` for a closed state event, merged by time, and skips a null-label
event: a deleted label is on no issue, so that event is not an addition of the label the issue
carries now. The skip can drop a trusted addition, which removes an approval, or an untrusted one,
which leaves an older trusted addition as the newest. The association is the role the event's user
holds when the verb runs, not when the label was set (GitLab's events carry no past role): `OWNER`,
`MEMBER`, `COLLABORATOR`, `NONE`, or `MISSING`, by the table above. Only the users of the printed
events are looked up, none when no printed event has one, and a failed or unreadable lookup fails
the verb.

**Who may approve with a label.** A GitLab Reporter, whose role reads `NONE`, can add and remove
labels, so `find-implementation-work.sh` counts an addition of `plan-approved` only when its
association is trusted; the newest addition decides, and an issue it rejects reads
`approval-label-untrusted`. A trusted association is **necessary, not sufficient**:

- A label event stores a link to the label and no name, so it shows the label's **present** name.
  Whoever may edit labels (Planner and above; Reporter before GitLab 17.7) can rename one. Renaming
  `plan-proposed`, which the planner adds from a trusted account just after each plan, to
  `plan-approved` makes that event read as a trusted approval. This rests on GitLab's source and
  permissions documentation; it was not measured live.
- Pinning the label's numeric id does not help: rename the real `plan-approved` to
  `plan-proposed`, let the planner add "plan-proposed" by name to a new plan, then rename both
  back. That event has the right name, the pinned id, a trusted user and a time after the plan.

So a label proves no approval here, and the approval is a comment (next). **Every auto-approval is
refused** too: a label that vetoes or grants one can be renamed away or in without a removal event, so
`find-planning-work.sh` reports `counts.labels_unproven: true` on any backend but GitHub and the
planner approves nothing itself.

**Approving a plan.** To approve, copy the plan comment's link, post a comment that holds only
`approve <link>`, and add the `plan-approved` label. An approval that passes every check reads
`covered`, and `find-implementation-work.sh` gives it a binding line, as on GitHub.

`plan-approved` queues the issue, and its newest addition must still be trusted (above). The proof is
a comment by a user at Developer or above, later than the plan, whose whole text is `approve <link>`
or `Approve <link>`. `<link>` is the plan comment's URL in its `/-/issues/` or `/-/work_items/` form.
Outer whitespace, as jq's `\s` reads it, is trimmed, and nothing in Markdown is parsed: a quote, a
code span or block, a second line, a Markdown link, a query string, another comment's link or a
zero-width space makes it something else. It counts when:

- it was never edited, and the newest approval is the one judged: an older one never stands in for an
  edited one;
- no comment by such a user that starts with `withdraw`, in any case, is as new or newer;
- the issue was not closed at or after it;
- nobody below Developer changed the issue's title or description at or after the plan comment (see
  "Edits of the title and description");
- neither the plan comment nor a covered decision comment was edited at or after it. A withdrawal or
  a short approval attempt (below) posted after the plan and before the approval is a decision comment
  for this: edited at or after the approval, or with an edit time that cannot be read, it is listed in
  `trusted_post_plan` and the reason is `decision-edited-after-approval` or `decision-edit-unreadable`.

Every tie in time fails closed, and a post-plan comment is covered only when it is strictly older
than the approval. `approval.approved_at` and `approved_by` are the newest unedited approval's time
and author, and `approved_at_history` lists all of them. The label reasons (`approval-label-absent`,
`approval-label-untrusted`, `no-approval-event`, `approval-unreadable`) and `no-plan` and
`plan-url-missing` are decided first, as on GitHub. After them:

| `approval.reason` | `covers_plan` | When |
|---|---|---|
| `approval-comment-untrusted` | `false` | the exact line is there only from users below Developer |
| `approval-comment-missing` | `false` | there is no approval |
| `approval-withdrawn` | `false` | a withdrawal is as new as or newer than the newest approval |
| `approval-comment-unreadable` | `null` | the newest approval's edit time cannot be read |
| `approval-comment-edited` | `false` | the newest approval was edited |
| `closed-after-approval` and the plan and decision edit reasons | as on GitHub | measured from the approval comment's time |
| `issue-edited-untrusted` | `false` | a title or description edit by someone below Developer is as new as the plan comment, or newer |
| `covered` | `true` | everything above passed |

Under a label reason the comments are not judged: `approved_at` and `approved_by` are `null`, and the
history and `uncounted_approvals` are empty. Otherwise each comment that did not count for a reason of
its own (not a close, or a plan or decision edit) is listed in the entry's `uncounted_approvals` with a `why`
(`untrusted`, `not-exact`, `edited`, `edit-unreadable`, `withdrawn`) and has one `warn:` line.
`not-exact` is a comment by a trusted user whose first word is `approve` or `approved` but which is
not an approval. A comment of one line and at most two words that starts with either word, the
approval among them, is not revision feedback and not a post-plan decision, and neither is a
withdrawal when the implementer reads the thread, unless the edit check above lists it. A withdrawal
is still revision feedback, so the reason written after the word is what the next plan answers. Any
trusted comment that happens to start with `withdraw` counts as a withdrawal.

That edit check has two limits. A comment edited into the exact approval line is listed as `edited`
and does not void a newer approval. A decision rewritten that way is missing from what is built, and
deleting the comment has the same effect and cannot be seen. A withdrawal is dated by its creation, so a comment posted between
the plan and the approval and edited into a withdrawal after it gives
`decision-edited-after-approval`, not `approval-withdrawn`; one posted before the plan is not a
decision comment, and editing it into a withdrawal leaves the approval standing.

**Taking an approval back.**

| Action | Effect |
|---|---|
| Comment `withdraw`, with a reason if wanted | withdrawn. **The documented way.** Undoing it means editing or deleting that comment, which GitLab leaves to its author or a Maintainer |
| Delete the approval comment, or edit it so that it no longer reads as one | that approval is gone, and an older one of the same plan counts again |
| Edit the approval comment so that it still reads as one | it no longer counts, and no older one does |
| Remove the label | a pause: a trusted user may put it back, and somebody who may edit labels could by a rename |
| A newer plan is posted | the old approval names another comment and no longer counts |
| Approve the same plan again | post the line again. It covers the comments made before it, and does not clear an untrusted edit of the title or description: that needs a new plan |

**What the rule does not stop.** The harness's own account is normally trusted: `issue comment`
refuses an approval text, but a session that calls `glab` itself, or a GitLab Duo session posting
under a person's name, can post one. An Owner or administrator can back-date a comment. A Maintainer
can delete a withdrawal, and one who edits a comment and then loses the account may leave no trace.
All of these could approve anyway. Roles are read at the time of the check, as everywhere in this
backend; `find-implementation-work.sh --issue` reads them without the role cache. The GitLab behaviour
behind this rule was read from its schema and source. The live suite's probes A1 to A6 check part of
it (see "What has been run live"). A7, how the page stores a pasted link, has not been run.

**Edits of the title and description.** A user below Developer, whose role reads `NONE` here, may be
able to rewrite a trusted person's issue (not measured live). The backend's `contentEdits` reads each
change from the issue's system notes, the same read as its comments. A note counts when its text,
lower-cased, after whitespace and one optional `<p>`, starts `changed title from ` (title), or
`changed the description`, `marked the checklist item ` or `marked the task ` (description). The
checklist texts count because GitLab writes no separate note for other text changed in the same edit.
GraphQL's `lastEditedBy` is not used: it names only the last editor, and not for the title.

- **Which edits count:** those by someone who is not `OWNER`, `MEMBER` or `COLLABORATOR` when the
  check runs. A trusted person's edit never counts, the harness's own `issue block` included.
- **Before approval:** `find-planning-work.sh` lists them in `untrusted_edits`, and the planner puts a
  notice in the plan comment, where the maintainer approves. They block nothing.
- **After the plan:** one that is as new as the plan comment, or newer (its own second included), reads
  `issue-edited-untrusted`, before or after the approval. `approval.approved_at` plays no part, so
  only a new plan clears it. `find-implementation-work.sh` lists every untrusted edit in the entry's
  `untrusted_edits`, whatever the verdict.
- **Unreadable:** a note with a time that cannot be read, or a failed notes or member read, fails the
  verb. `find-implementation-work.sh` then skips the issue in a batch and gives no entry for
  `--issue`, which the implementer treats as unknown. `find-planning-work.sh` counts a candidate in
  `counts.fetch_failures`, but one unreadable issue among those needing a first plan fails that whole
  query (`counts.initial_query_unavailable`).

The limits:

- **Measured on one version.** The note texts come from GitLab's source at 16.0 and 19.7. The live
  suite's probes E1 to E4 passed on 19.7.0 (Free), with edits made through the API by the token's
  user. A Planner's or a Reporter's edit in the page (E5) and GitLab 16.0 have not been tried. A note
  worded differently would go unseen, which fails open.
- A harmless edit, a fixed typo or a ticked box, voids the plan as much as any other.
- Roles are read at the time of the check, not of the edit.
- What happens to the notes of an issue moved or cloned from another project was not looked at.
- The planner's notice is read just before the comment is posted, so an edit in the seconds between
  is not in it. The next planning run reports it.
- These are GitLab's note texts and limits. The GitHub rule (#750), which reads other data, is in
  [safety-model.md](safety-model.md), "Approval provenance".

**Change fields.** `change list` and `change view` accept these fifteen and no other (exit 2):

| Field | Source |
|---|---|
| `number`, `title` | the merge request's `iid` (for `change view <number>` it must be that number) and `title` |
| `body`, `url` | `description`, or `""`; `web_url` |
| `state` | `opened` and `locked` are `OPEN`, `closed` is `CLOSED`, `merged` is `MERGED`; anything else fails the verb |
| `headRefName`, `headRefOid`, `baseRefName` | `source_branch`, `sha`, `target_branch` |
| `author` | `{login: author.username}`, with no `is_bot` key |
| `mergeStateStatus` | `detailed_merge_status`, by the merge-state table below |
| `statusCheckRollup` | the head pipeline alone, `[{name: "pipeline", status, conclusion}]`, or `[]` when there is none. `status` is `COMPLETED` with the pipeline's state as `conclusion`, or `IN_PROGRESS` or `PENDING` with `conclusion` `""` |
| `mergedAt` | `merged_at`, or `null` |
| `mergeCommit` | for a merged change `{oid}`: `merge_commit_sha`, else `squash_commit_sha`, else `sha`; otherwise `null` |
| `files` | `[{path, changeType, additions, deletions}]` from the diffs: `new_path`; `ADDED`, `DELETED`, `RENAMED` or `MODIFIED`; the `+` and `-` lines after the first `@@` line. Both counts are `null` when the diff is empty, `collapsed` or `too_large` (the last two exist from GitLab 18.4) |
| `changedFiles` | `changes_count` as a number, or `null` when it is absent, `null`, empty or not plain digits (`1000+`) |

GitLab's diff limits can make `files` shorter than `changedFiles`, and the verb still succeeds, so a
caller that needs the whole list compares the two, as `merge-floor.sh` does. The planner's look at
recently merged changes does not, so it can miss a file there. A listed merge request in a state
other than the one asked for fails the verb. A list element carries no `head_pipeline` or
`changes_count`, so asking for `mergeStateStatus`, `statusCheckRollup` or `changedFiles` takes one
read of every listed merge request. `--limit` is 30 when absent and `0` is refused.

`change view --branch` takes the merge requests whose source branch is exactly `<branch>` and whose
source project is the target project, so one from a fork never counts. It prefers the newest open one,
else the newest, and exits 1 with nothing on stdout when there is none.

**Merge state.**

| `detailed_merge_status` | `mergeStateStatus` |
|---|---|
| `mergeable` | `CLEAN` |
| `conflict` | `DIRTY` |
| `need_rebase` | `BEHIND` |
| `unchecked`, `checking`, `preparing`, `approvals_syncing` | `UNKNOWN` |
| every other value: `ci_must_pass`, `ci_still_running`, `commits_status`, `discussions_not_resolved`, `draft_status`, `jira_association_missing`, `merge_request_blocked`, `merge_time`, `not_approved`, `not_open`, `requested_changes`, `security_policy_pipeline_check`, `security_policy_violations`, `status_checks_must_pass`, `locked_paths`, `locked_lfs_files`, `title_regex`, and any value not listed here | `BLOCKED` |
| absent or `null` | the verb fails |

**Head pipeline.** `change checks` and `statusCheckRollup` judge a change by one pipeline:

| The merge request's `head_pipeline` | Result |
|---|---|
| its `sha` is the head commit (a branch or merge request pipeline) | that pipeline |
| another `sha`, its `ref` `refs/merge-requests/<number>/merge`, and the head commit a parent of that commit (merged results) | that pipeline |
| any other `sha` | one `pending` row |
| `null`, and the merge request's pipeline list has an entry for the head commit | one `pending` row |
| `null`, and the list has none | no checks: `none` |
| the key is absent | the verb fails. GitLab leaves it out for a user who may not view the project's pipelines, so it means "may not see", not "no checks" |

**Checks.** `change checks` accepts `name`, `state`, `bucket` and `link`. The first row is named
`pipeline` and carries the pipeline's own status, so the verdict does not depend on which jobs GitLab
lists; one row per job follows (retried jobs are not listed). Job states and pipeline statuses map so:

| GitLab status | `state` | `bucket` |
|---|---|---|
| `success` | `SUCCESS` | `pass` |
| `failed` or `canceled`, on a job with `allow_failure: true` | `NEUTRAL` | `skipping` |
| `failed` | `FAILURE` | `fail` |
| `canceled` | `CANCELLED` | `cancel` |
| `skipped`; `manual` on a job with `allow_failure: true` | `SKIPPED` | `skipping` |
| `running`, `canceling` | `IN_PROGRESS` | `pending` |
| `created`, `waiting_for_resource`, `preparing`, `waiting_for_callback`, `pending`, `scheduled`, `manual`, and any other value | `PENDING` | `pending` |

`--json` exits 0 whenever it could be read. `--text` prints name, bucket and link separated by tabs,
control characters shown as `?`, and exits 1 when a check failed or was canceled, else 8 while one is
pending, else 0; when the status is not 0 the lines go to stderr, as on GitHub. `--watch` reads again
every 10 seconds until the pipeline row is not pending, then prints those lines once on stdout and
exits 0 when every row is `pass` or `skipping`, else 1. A pending pipeline has no limit.

A merge request that was just opened may not have its first pipeline yet, so `--watch` does not
believe the first read that shows none. It waits 10 seconds and reads again, up to 6 times. Only when
there is still no pipeline does it exit 1, with a `no checks reported` line on stderr. A read that
shows a pipeline starts that count again. A project with no CI therefore waits about a minute on
every watch. The 6 waits are a choice: nobody has measured on a live GitLab how long the first
pipeline takes.

Just after a push GitLab can still show the old head, whose finished pipeline would end the watch
at once. With `--commit <sha>`, `--watch` therefore judges no read, the first or a later one, unless
the merge request's `sha` is that commit. After any other read it waits 2 seconds and reads again,
at most 30 times over the whole watch; a shown head does not start that count again. When the
commit is then still not shown, it exits 1 with nothing on stdout and a line starting
`forge-gitlab.sh: head-not-shown: ` on stderr, which names the merge request, the commit shown and
the commit asked for. That is no result about the checks. The 30 waits are the choice
`change update-branch` makes: nobody has measured on a live GitLab how long it takes to show a
push. Without `--commit` the head shown is the one judged.

A child pipeline whose failure does not fail its parent reads as passing, as GitLab gates on the
parent. `--json` and `--text` do not wait: just after a push, before GitLab has made a pipeline, a
change reads `none`.

**CI runs.** A run is a pipeline; `ci runs` accepts `databaseId`, `status`, `conclusion` and `url`, and
lists the push pipelines of exactly that commit, newest first, cut to `--limit` (`0` is refused).
`--workflow` is validated as on GitHub and **not used as a filter**, because GitLab has no named
workflows: every push pipeline of the commit is listed. The `--branch <branch> --event schedule`
form and `ci rerun` exit 6.

| Pipeline status | `status` | `conclusion` |
|---|---|---|
| `success`, `failed`, `canceled`, `skipped` | `completed` | `success`, `failure`, `cancelled`, `skipped` |
| `running`, `canceling` | `in_progress` | `""` |
| `manual` | `waiting` | `""` |
| any other value | `queued` | `""` |

`ci run-log` prints the trace of each failed job under a `==== job <name> (<id>) ====` line, and
nothing unless every trace could be read. With no failed job it prints nothing on stdout, one stderr
line, and exits 0. A trace is the project's text and is printed as GitLab sends it.

**The host check.** `glab` uses `gitlab.com` when it has no signed-in host for the directory, which
would read a same-named project there, with a stranger as its Owner. So every project or issue
`web_url`, and the `url` of the comment `issue comment-updated` reads, must be an `http(s)` URL on the expected host: the first non-empty of `GITLAB_HOST`,
`GITLAB_URI` and `GITLAB_URL`, else the host of the `origin` remote, compared without scheme, user,
port, path or case. A mismatch, or no expected host, exits 1 naming `GITLAB_HOST`. That covers the
issue, merge request, run and job answers as well. No write is sent before a read of an issue, a project, a
merge request or, for `repo create`, the signed-in user has passed this check. `repo list` checks
the user and every listed project. A label carries no URL, so `label list`, `label ensure`, `issue
create` and `change create` read `projects/:id` on every call, as `milestone list` and `repo protection` do to check the path, and as `change update-branch` does for the default branch. An empty
list carries no URL, so `issue list`,
`issue authors`, `change list`, `change view --branch`, `ci runs` and `ci run-log` then make one more
read, of `projects/:id`, and fail when that project is on another host or cannot be read; without it,
the stop switch would take an empty answer from the wrong host for no stop issue. `issue
label-events` carries no URL (its caller has read the issue in the same pass) and is not checked, and
neither are the diffs, the pipeline list and the commit read after a checked merge request.

**What each caller does on GitLab.** Only the doctor, `harness-status.sh` (for its role cache),
`harness-stop.sh` (for the command it looks for and the `clear=` line it prints), and
`merge-floor.sh` and `check-decision-record.sh` (for the command they look for) have
GitLab-specific code; several callers still name `gh` in what they print.

| Caller | Behaviour |
|---|---|
| `plan-overlap.sh` | works: it reads each plan comment by its `#note_` url, as `find-implementation-work.sh --issue` names it |
| `integration-base.sh` | works: `for-issues` reads each issue's milestone through `issue view --json milestone` |
| `integration-setup.sh` | works: it pushes with `git` itself, and reads `milestone list` and `change list` and opens the merge request through the layer |
| `find-planning-work.sh` | works; it reports `counts.labels_unproven: true`, so the planner auto-approves nothing, and under `--carry-over` lists an untrusted addition of `plan-approved` in `untrusted_approval_labels`. An approval or a short approval attempt is not revision feedback, and an attempt that approves nothing gets a `warn:` line. It lists untrusted title and description edits in `untrusted_edits`, with `counts.untrusted_edits` and a `warn:` line each |
| `find-implementation-work.sh` | reads the approval from a comment (see "Approving a plan") and adds `uncounted_approvals` and its count. `untrusted_edits` and its count are there on both hosts (#750), filled here from `contentEdits`. A plan with an untrusted edit of the title or description since it was posted reads `issue-edited-untrusted`. An approval that passes every check is `covered` and carries a binding line |
| `harness-status.sh` | works: the issue buckets, with each ready issue whose `covers_plan` is `false` in `waiting_on_human.approvals_not_counted`, with its reason, in place of `ready_to_implement`; a role cache for the run, and the open `claude/*` merge requests with `ci` `passing`, `failing`, `pending` or `none`. Each open merge request costs one read, plus its pipeline list when it has no head pipeline. A merge request that cannot be read (one whose pipelines the user may not view included) fails the whole list: `prs_query_unavailable` and `degraded: true` |
| `harness-stop.sh` | works through `issue list --direct`; it requires `glab` on the PATH, not `gh`, and reports `stop=unknown` with `reason=glab-not-found`, which halts, without it; its `clear=` line is a `glab api` command for a person to run |
| `merge-floor.sh` | exits 2 without `glab` on the PATH; with it, runs the same checks as on GitHub, so it passes a good merge request and holds a bad one. With `--dependabot` it always holds on `fail=author`, because the backend marks no author as a bot |
| the doctor | a `PASS` naming the backend and what chose it, sign-in lines that name `glab`, the lifecycle labels and branch protection read as on GitHub, and one verdict for each of the four settings below. Its other lines keep their GitHub wording (`gh not ready`, `run: setup-labels.sh`, which creates them here too) |
| `cleanup-after-merge.sh` | syncs the default branch (or the `--base` integration branch), deletes the local `claude/*` branch of a merged merge request (never of a fork's), and with `--fix` comments on, closes and relabels issues as on GitHub. Its comments and terminal lines name the merge request with `change ref` (`!<n>`), and the hidden markers keep `PR #<n>`. Whether GitLab reads a `#<n>` inside an HTML comment as a reference has not been tested |
| `tracker-sync.sh` | it still exits 2 without `gh` on the PATH. With it, page mode reads only `repo info`, so it works, except for a nested-group project (`bad-repo-name`); sync mode reads the milestones and ends `query-failed site=issues-open` at its first `snapshot` query |
| `setup-labels.sh` | works through `label ensure`: each label is created or updated, and a parent group's label is left as it is. Its closing note still names `gh` |
| `full-auto-order.sh` | rejects at its first unimplemented verb |

**The doctor's settings checks.** On GitLab only, after the label check, the doctor reads the
project once (`repo info`) and prints one line for each:

| Check | `PASS` | `FAIL` | `WARN` |
|---|---|---|---|
| Merge method | `ff` | any other value | not readable |
| Squash | `always`, `default_on`, `default_off` | `never` | not readable, or a value not listed here |
| Auto-close issues | on | none | off, or not readable |
| CI file | "Pipelines must succeed" is off, or it is on and the file exists | on, and no file | the setting is not readable, or the CI path is a URL, names another project, or is not a plain path |

The CI path is `ciConfigPath`, else `.gitlab-ci.yml`. It is looked up under the repository root only
when it is relative, holds no `..` and only letters, digits, `.`, `_`, `-` and `/`. When the sign-in
fails, all four are a `WARN`. The note about a repository with no `.github/workflows` file is left
out on GitLab.

A GitLab Reporter can add and remove labels, `plan-approved` among them, though its role reads
`NONE` here. A `plan-approved` label it adds approves nothing (see "Who may approve with a label").
Two limits remain: it can hold an approved issue by toggling or renaming the label, which fails
toward a person, and it can lift a `harness-stop` label stop by removing or renaming it. The local
stop file is the route it cannot lift (see [workflow.md](workflow.md), "Stopping a cycle").

**The live suite.** `dev/live/gitlab-read.sh` runs the GitLab verbs, reads and writes, against a real
project you can throw away, and checks what the suites' fake `glab` assumes about the server (paging,
the `user_ids[]` and `not[labels]` filters, the exit status of a missing issue, the merge request
diffs, and the head pipeline's commit), and that the label events it makes carry the token user's
trusted role. It also checks that the token can read the labels, the project settings the doctor
checks and the protected branches; `repo protection` itself is run only when the default branch has a
rule of its own name. Through the verbs it creates labels and an issue, posts a plan comment, edits it
with a raw API call, adds and removes a label and closes the issue. It runs `issue block` on an issue
of its own and reads `blockedBy` back. It also runs these probes:

| Probe | What it checks |
|---|---|
| Q1 | a `/label` line in a note sent raw runs, so the danger is real |
| Q2 | the same line sent by `issue comment` and `issue create` (first line, middle, after a carriage return, in a code block, upper case) changes no label, and the text differs only by the space and the carriage return |
| Q3 | the plan's markers survive a raw edit, and the label events list the add and the remove |
| Q4 | a raw add of an unknown label creates it, so the check before the write is needed |
| B1 | the blocked-by line `Harness-blocked-by: 12,34` in an issue body reads back unchanged |
| B2, B3 | the line survives a person's edit in the page's plain text and rich text editors |
| B4 | the blocking issue gets no "mentioned in" note |
| A1 | a comment nobody touched, one holding a link included, has no editor in GraphQL, and `issue comment-updated` prints its creation time; notes whether REST's `updated_at` equals `created_at` |
| A2 | a reaction leaves no editor and the verb's answer unchanged |
| A3 | an edit through the API sets an editor and a later edit time |
| A4 | a comment `approve <plan comment url>` reads back byte for byte |
| A5 | the same with a `/label` line below stores only the approval and adds the label |
| A6 | on an issue of its own, `find-implementation-work.sh` reads `covered` for an approval, and `approval-comment-missing` once the comment is deleted |
| E1 | on an issue of its own, a label change lists no edit, and a raw description change is listed at once with the token user's role |
| E2 | a raw title change is listed |
| E3 | a raw change that ticks a checkbox and edits other text is listed as a description change |
| E4 | the system note of an edit cannot be deleted, and the edit stays listed |

A1 to A6 post their approval comments with raw API calls, because `issue comment` refuses them. A6
makes the label `plan-approved` when the project has none, and then tries to delete it.

**A7 is not scripted and needs a person:** in the page, copy the plan comment's link with "Copy
link", post `approve ` and the pasted link, once from the plain text editor and once from the rich
text editor, and read the stored body back with `issue view`. A stored form that is not the plain
line is reported as `not-exact`.

**E5 is not scripted and needs a person with a second account:** a Planner or a Reporter edits the
title and the description of an issue in the page, and `issue view <n> --json contentEdits` must then
show `NONE` for both.

**The open-to-merged case** runs only with `TBF_LIVE_GITLAB_MERGE=1`, and **leaves its commits on the
default branch**; without the variable the suite says it was not run. It first checks, each by name,
that the merge method is fast-forward, squashing is allowed, auto-close of referenced issues is on and
"Pipelines must succeed" is off, and runs nothing of the case when one fails. Then it makes an issue
and a branch with two commits, opens and edits a merge request (`change create`, `change edit`),
commits to the default branch, runs `change update-branch`, checks that both `change merge` and a raw
merge call refuse the old head with the change still open, merges with `change merge`, and checks that
the default branch gained one commit on its previous tip and that the issue reads `CLOSED` and
`COMPLETED`. git gets the token from a credential helper in the suite's own git config, so it is on no
command line. The token's user needs the right to push and to merge to the default branch. **It
passed at commit `3a3a818` on GitLab 19.7.0 (Free)**, and has not been run on another version.

B2 and B3 need a person: with `TBF_LIVE_GITLAB_PAGE_EDIT=1` the suite names the issue by its title and
waits for Enter; without it, or with nothing on standard input, it says they were not run. When the
line is not there unchanged, it prints the lines of its own test issue as it reads them back, leaving
out any line that holds the host, the project path or a token. Which probes have been run, and on
which line, is under "What has been run live" above. The suite is opt-in and never runs in CI. It
reads `TBF_LIVE_GITLAB_HOST`, `TBF_LIVE_GITLAB_PROJECT`, `TBF_LIVE_GITLAB_TOKEN` (the `api` scope and
at least the Developer role) and `TBF_LIVE_GITLAB_CONFIRM` (which must equal the project path), and
optionally `TBF_LIVE_GITLAB_PROTOCOL` (`https`, the default, or `http`), `TBF_LIVE_GITLAB_VERB_TOKEN`,
`TBF_LIVE_GITLAB_CREATE` and the two variables above. Besides the issues, notes, labels and label
events, it creates a branch with a CI file and a merge request; it then deletes the issues (or closes
them when it may not delete), tries to delete its labels, cancels the pipelines, and removes the merge
request (or closes it) and the branch. The open-to-merged case's branch is deleted too; its merge
request stays, merged, when the token may not delete it. No runner is needed. It exits 0 when every
check passed, 1 when one failed, and 2 when it did not run, and prints only check names, `PASS` or
`FAIL`, notes, requests to the person and fixed reasons, never a variable's value.

**A token for the verbs.** With `TBF_LIVE_GITLAB_VERB_TOKEN` set, the verbs, and the harness
scripts the suite runs, use that token, and the suite's own raw calls keep `TBF_LIVE_GITLAB_TOKEN`,
apart from the one that reads the verb token's user. Both tokens must be of one user; the suite checks
this before it writes anything and stops when they are not. Unset, one token does both.

**The new project case** runs only with `TBF_LIVE_GITLAB_CREATE=1`; without it the suite says it was
not run. From a second scratch repository with no `origin` it runs `repo create <run label>-new
--private --host gitlab`, which makes the project in the token user's own namespace, then checks
`origin` and the three merge settings, runs `setup-labels.sh` there and looks for the project in `repo
list`. It deletes that project and no other: it reads it back by its path and deletes by the id of an
answer whose path ends in `/<run label>-new`. When the project is not read back, or the delete fails,
it prints a note with the generated name. GitLab may delay a deletion.

Neither `TBF_LIVE_GITLAB_VERB_TOKEN` nor the new project case has been run against a real GitLab.

**The merge request pipeline probe.** The suite prints the head pipeline's kind as
`branch`, `merge-request`, `merged-result`, `none` or `other`; at `42ca009` it printed
`merge-request`. Merged results pipelines are a Premium feature, so a Free instance can show only
`branch`, `merge-request` or `none`, and the merged results rule above stays unmeasured.

**The end-to-end runs.** The live suite does not run a harness cycle. A maintainer's two end-to-end
runs do. The self-managed run passed on 2026-12-28 and the GitLab.com run is still to be done. Their
run sheet is
[dev/live/gitlab-end-to-end.md](../../dev/live/gitlab-end-to-end.md).

## Permissions

`templates/repo-settings.json` allows `forge.sh` one verb at a time and never as
`Bash(forge.sh:*)`: the reads `issue list`, `issue view`, `issue authors`, `issue label-events`,
`auth check`, `repo info`, `change list`, `change view`, `change checks`, `ci runs` and
`ci run-log`, and the writes `issue create`, `issue comment`, `issue label-add`,
`issue label-remove`, `issue block`, `change create`, `change edit`, `change update-branch` and `ci rerun`,
each as `Bash(forge.sh <group> <verb>:*)`. An entry covers every shape of its verb. A backend takes
no entry: only `forge.sh` runs it. The gate's `bin/` bijection (assertion 2.4) accepts either entry
form, exempts `bin/forge-*.sh`, and fails a script that has both a blanket and per-verb entries.

No entry is given for `issue close`, `label list`, `label ensure`, `milestone list`,
`repo protection`, the `snapshot` verbs, `issue comment-updated`, `issue provenance`,
`issue body-edited`, `issue edits`, `auth whoami`, `change ref` or `backend`: only harness scripts run those, each
under its own entry (`full-auto-order.sh` under `Bash(full-auto-order.sh consume:*)`,
`cleanup-after-merge.sh` under its own, and so on). `issue ref` has no entry either: nothing calls
it yet. `repo create` and `repo list` have none either: only `project-kickoff`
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
