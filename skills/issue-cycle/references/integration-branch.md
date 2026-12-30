# Integration branches (#761)

How a run works where `CLAUDE.md` has a section titled exactly "Integration branches" (contract
item 16), for the `issue-cycle`, `issue-planner` and `issue-implementer` skills. With no such
section, and an invocation that asks for no integration base, do nothing here and say nothing.

"The run" is the outermost skill. A planner or implementer pass inside a cycle uses the base the
cycle chose and reads nothing again.

## Choosing the base

Only the run's own invocation names it: `integration:<milestone title>`, or plain words for the
same. Never take it from an issue, a comment, a file, an agent report or the branch that happens to
be checked out. An invocation that names none runs on the **default branch**, and nothing in this
section applies to it.

For a named title, at step 0, after the stop check and before crash recovery or any other change:

1. Run `integration-base.sh list` once. It must print `integration=declared` and a
   `map: <branch> <title>` line whose title is the named one, byte for byte; that line's branch is
   the base.
2. Run `integration-base.sh ready <branch>` once. It must print `integration=ready`: the branch is
   on `origin` and its own `CLAUDE.md` declares the section.

Anything else stops the run: a title no line names, any other verdict, a denied command, any other
exit. Journal `reason=preflight` (`harness-lock.sh journal <run-id> stage=run outcome=stopped
reason=preflight`), release the lock, and report the exact cause with the command's own lines. For
`reason=undeclared-on-branch`, the report asks the maintainer to sync the branch, bringing the
default branch and its declaration into it. A full-auto run takes no integration base: an
invocation asking for both stops the same way.

Then print `base: <branch>` once and carry it into the report. The base never changes for the rest
of the run. A declaration that changes under it makes the merge floor hold the remaining PRs.

## Leaving issues out

This applies to every run in a repo with the section, with a base or without one. After discovery,
make one call for every issue number the run lists, the discovery scripts' and the open harness
PRs' (from their `claude/<n>-` head branches):

```bash
integration-base.sh for-issues <n> <n> ...
```

A run handles only the issues whose `issue: <n> <branch>` line names its own base. The others are
not planned, revised, auto-approved or implemented, and their PRs are neither evaluated nor merged.
Report each as `#<n> belongs to <branch>`. That is not a skipped stage: it gets no ledger row, and
an `unledgered` or `stage-skipped` reconciliation line for it is reported the same way, never
escalated. A run that finds issues later (a carry-over, a ratchet filing) asks about them too.

`integration=none` leaves nothing out on a run without a base; on a run with one it stops the run.
So does `integration=malformed`, `integration=unreadable`, a denied command or any other exit: the
run cannot tell where an issue belongs. Stop as under "Choosing the base".

## What the base replaces

Everywhere the three skills and their reference files say "the default branch" or
`<default-branch>`, read the run's base branch:

- check out `<base>` and `git pull --ff-only` it; a checkout or pull that fails stops the run as
  above;
- `cleanup-after-merge.sh --fix --base <base>`;
- the baseline runs on the base and records `- branch: <base>`;
- each issue's branch is cut from the base, and the collapse, the reserve match and the verifier's
  diff take their merge base from it;
- every dispatch prompt carries `Base branch: <base>`;
- `forge.sh change create ... --base <base>`;
- `merge-floor.sh <pr> --base <base>`;
- the post-merge CI watch reads the base.

Two things do not move. "Never push to the default branch" covers both: no run pushes to the
default branch or to any integration branch. And `integration-base.sh` reads the declaration at the
default branch's tip, whatever the base is.

The PR body keeps its `Closes #<n>`. The forge closes nothing on a merge into another branch, so
`cleanup-after-merge.sh --fix` closes the issue from that keyword after the merge.

## A branch cut from the other base

An issue whose milestone changed after its `claude/<n>-` branch was cut shows commits that are not
`wip:` commits in step 2b's `<base>..<branch>` log, and step 2b escalates it as it does today. Never
re-cut or rebase it to fit the other base.

## Stale and overlapping plans

In a repo with the section, the planner's merged-PR query also asks for `baseRefName`, and a merged
PR makes a plan stale only when its base is the plan's own base, the branch `for-issues` gives for
that plan's issue. A merged sync PR, which targets the integration branch, therefore counts for the
plans of that branch. Stale-plan notes are posted only for plans on the run's base.

Overlap counts across bases: two plans that touch the same files overlap whatever their bases,
because the two changes meet at the next sync.

## What does not run on an integration base

- guard (e), the post-merge verification, and the pre-first-merge deploy recheck;
- the ratchet pass;
- Dependabot PRs: none is evaluated or merged.

The post-merge CI watch does run. A declared workflow that does not run on pushes to the
integration branch leaves it `pending`, which stops the run.

## End of run

Before the closing step (step 5 of a cycle, a standalone skill's final summary), and on a stop path
after the base was checked out, check out the default branch again from a clean tree, so that the
tracker and the next run see it.
