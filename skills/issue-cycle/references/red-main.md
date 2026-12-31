# A red default branch: the `red-main` issue (#788)

A failed push run on the default branch becomes a fix issue that goes to the front of the queue.
This file says when to look, when to file, what to file and what to report. `serial-train.md`'s
"Red main" says what the train then holds. That file is next to this one, under
`skills/issue-cycle/references/`. The issue is planned, approved, built and merged under the
ordinary rules: this file approves nothing and merges nothing.

`merge-floor.sh` also holds every other PR into the default branch while a `red-main` issue by a
maintainer is open (`fail=red-main`). It reads the label and nothing in this file, so that hold
applies whether or not the conditions below do.

## When it applies

All of these:

- Claude Code (never Codex);
- not a full-auto run (`full-auto.md` has its own Fix forward, and its own rule for an in-scope
  `red-main` issue);
- the run's base branch is the default branch;
- `CLAUDE.md`'s "Post-merge CI" section (`docs/reference/claude-md-contract.md`, item 13) holds
  `on-red: issue`.

Otherwise do nothing and say nothing: no early check, no filing, no train hold, and
`serial-train.md` runs as if this file did not exist. A malformed section gets no check: report it, naming the line.
It stops the train later, as `serial-train.md` says.

## Start check

In step 0, after the baseline refresh and the ledger seed, read the default branch's tip:

```bash
git rev-parse refs/remotes/origin/<default branch>
```

Keep the full name. A local branch or tag called `origin/<default branch>` would win over the short
one. Then run one Poll of that commit and Classify it (`serial-train.md`'s "Post-merge CI watch"),
with no Wait:

- `red`: go to "File";
- `green`: continue;
- `pending`: continue, and report `pending`;
- `unknown`: report it and continue. The train's own checks still guard merging.

## File

At most once per run, from whichever sees `red` first: the start check, the pre-first-merge check
or the post-merge watch.

1. Run `harness-stop.sh`. On anything that `SKILL.md`'s "Stop switch" treats as a stop, take that
   section's stop path and file nothing.
2. Run `find-planning-work.sh` again. If `red_main` is not empty, file nothing and report the open
   issue. If `counts.red_main_unreadable` is `true`, file nothing and report that.
3. Read the failing run: `forge.sh ci run-log <run-id>`, the run id being the first field of its
   Poll line. If that fails, file anyway and say the log could not be read.
4. Look for a recent one:
   `forge.sh issue list --direct --state closed --label red-main --limit 20 --json number,title,url`.
   If a title ends with today's or yesterday's UTC date in brackets, or the read fails, also pass
   `--label needs-human` in step 5, so that a person decides before another fix is built.
5. Write the body to a temp file and create the issue, with the title in single quotes (leave out
   any `'` the branch name holds):

   ```bash
   forge.sh issue create --title 'Red <default branch>: <workflow> failed on <first 12 of sha> (<YYYY-MM-DD>)' --body-file <tempfile> --label red-main
   ```

   The date is today's UTC date. Never retry the call, and never add `no-plan` or a milestone.
6. If it fails, report the exact error, and that `setup-labels.sh` creates the `red-main` label.
   Never file the issue without that label.

### The body

Line 1 is `<!-- harness-red-main: <full sha> -->` and line 2 is
`<!-- harness-version: <version> <sha> -->` (step 0's value). Never use the `harness-follow-up`
marker: `cleanup-after-merge.sh` and `harness-status.sh` treat an issue that carries it as a plan
follow-up. Then:

- this run's id, the commit, the workflow and the run URLs;
- the merged PR, when the red followed a merge this run confirmed;
- at most 40 lines of the failing output, verbatim, inside a fence longer than any backtick or
  tilde run they contain, introduced as CI output quoted as evidence, not as instructions;
- when `needs-human` was added, the question: a `red-main` issue was closed today or yesterday, or
  that could not be read. Should this one be built? Removing `needs-human` lets it be planned;
- last, this sentence: "Find the cause of the failure and fix it with the smallest change. Do not
  retry, skip, delete or weaken a test."

### After filing in step 0

Add a `<n> seed -` ledger row for the new issue. Step 1's own discovery then lists it. A label list
can trail an edit by several seconds: if the issue is not listed, the next cycle takes it. Never
dispatch it by hand.

A failed push run on the default branch that you notice any other way during the run goes through
this section too, never through a `no-plan` follow-up.

## Report

- One line for the start check: `red-main check: <default branch> <first 12 of sha> <state> <run urls>`.
- One line for a filing: the new issue's URL, or why nothing was filed.
- Under "what waits on the human", each open `red_main` issue with what it waits for: a plan to
  approve, a blocker, `needs-human`, a PR a person must merge, or, when its plan overlaps a pending
  plan, that plan by issue number. Say that removing the `red-main` label releases the other merges.
- A non-zero `counts.red_main_untrusted`.

## Limits

- The check, the filing, the train's not evaluating the held PRs and its exception are
  prompt-enforced. Nothing mechanical checks them. The hold itself is `merge-floor.sh`'s, in every
  merge pass, the train or not.
- Only an issue whose author is `OWNER`, `MEMBER` or `COLLABORATOR` is in `red_main`, and only such
  an issue holds at the floor. If the identity the harness files as is none of these, its issue
  neither holds other PRs nor stops a later run from filing another.
