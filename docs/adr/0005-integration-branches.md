# ADR 0005: Integration branches

- **Status:** Accepted, 2026-12-30 (the maintainer's approval of the plan on #761).
- **Verified against:** `main` at `c34471c`. Line references are not maintained afterwards.
- **Tracking issue:** #761, built in three pull requests (see Implementation).

## Context

Every cycle builds from the default branch and merges back into it. A large feature therefore lands
on the default branch in pieces, and a release cut while it is under way carries the unfinished part.
The GitLab backend shipped closed behind a build switch in 3.9.0 through 3.11.0 for this reason.

A maintainer should be able to build such a feature on a long-lived branch with the full cycle
(plan, implement, verify, merge) and bring it to the default branch in one pull request. The
green baseline, the branch a lane is cut from, the pull request's base, the merge floor's
up-to-date and CI checks, the push guard, cleanup, post-merge checks and the closing of issues are
all tied to the default branch today.

## Decision

1. **The declaration.** A `CLAUDE.md` section, "Integration branches", maps a milestone title to a
   branch. `CLAUDE.md` is built-in governance, so only a person merges a change to it.
2. **Branch names.** The `integration/` prefix is required: `integration/` and one segment.
3. **One reader.** `bin/integration-base.sh` is the only reader of the section. It reads the default
   branch's tip on `origin`, never the working tree or a local ref, and it never reports a section
   that is there but doubtful as absent.
4. **No switching base.** A run chooses its base once, at step 0, from its own invocation. The merge
   floor proves again on every pull request that the run's base, the pull request's base and the
   base declared for the issue's milestone are the same. If the declaration changes during a run,
   the remaining pull requests hold.
5. **Same floor.** A merge into an integration branch needs what a merge into the default branch
   needs: verifier pass, green CI on the pull request, up to date with its base, and the governance,
   lessons and stop checks, compared against that branch's tip.
6. **No direct push.** The push guard denies a push to an `integration/*` destination in a
   repository that declares the section. No harness command updates an integration branch except by
   merging a pull request that passed the floor. One script may create such a branch, once, while it
   is undeclared and absent from `origin`. The push guard reads the Bash command that runs that
   script, which holds no push, so it gives it no opinion; the script's own checks limit its
   create-only push.
7. **Issues.** The cycle closes an issue itself after its pull request merges into an integration
   branch, since the forge does not.
8. **The setup command.** A person asks for it in the session. It creates the branch on `origin` at
   the default branch's tip, with a push that fails if the ref exists, and opens a pull request that
   adds the declaration. It sets no protection and edits no workflow. A cycle and a full-auto run
   never run it, and no grant covers it. It refuses a title that is not an open milestone.
9. **Confirmation and Codex.** The settings template asks a person to confirm each setup call. The
   Codex rules forbid the command; on Codex a person runs it from a terminal.
10. **First sync.** A new branch is created before its declaration is merged, so it starts without
    the section. A run stops until the branch holds it: a person merges one sync pull request, or
    fast-forwards the branch from a terminal.
11. **Sync.** Only when a person asks. The harness opens the pull request; a person resolves
    conflicts and merges it, with a merge commit.
12. **The final pull request.** From the integration branch into the default branch. The harness may
    open it; a person merges it. The floor never passes it.
13. **Full auto and waves** are allowed on an integration branch, with the same rules and limits.
    The grant never covers the setup command, the sync pull request or the final one.
14. **Two runs at once in one clone:** no. Cycles take turns, with one lock per repository.
15. **Across bases.** A merge makes a plan stale only on the plan's own base; overlap between plans
    counts across bases.
16. **Post-merge deploy checks** are skipped on an integration base. The post-merge CI watch runs.
17. **GitLab** has parity, except that the doctor cannot tell whether CI runs on these merge
    requests.
18. **No section, no change.** A repository without the section behaves as before.

## Consequences

- A new contract item, "Integration branches", joins the `CLAUDE.md` contract, and the doctor
  reports each declared branch: whether it is on `origin`, holds the section, has CI on its pull
  requests and is protected.
- Branch protection on the integration branch is the real backstop. The push guard is a tripwire:
  it misses a clone whose checkouts all lack the section.
- A push a session types itself gets no opinion until the first declaration reaches one of the
  checkouts the hook reads.
- Governance rules are read at the integration branch's tip, so a rule added on the default branch
  applies there only after a sync.
- A squashed sync pull request loses the shared history, and the final pull request can then show
  conflicts already settled.
- A repository whose CI filters pull requests by base gets no checks on these pull requests until
  the integration branch is added, and the floor holds them.

## Alternatives

- **A file under `.claude/`, or the milestone's description.** The description is not a governance
  path; a second declaration file would add a reader and a rule without adding safety over
  `CLAUDE.md`.
- **A base named per pull request or per issue comment.** Rejected: issue text is untrusted input.
- **Running a default-branch cycle and an integration cycle at once in one clone.** Left for a later
  release.

## Implementation

Three pull requests; a repository without the section keeps today's behaviour after each.

1. The declaration, its reader, the push guard's destination class, the doctor's report and this
   ADR.
2. Building and merging on the branch: the forge verbs' base, the merge floor, cleanup and the
   skills.
3. The setup command, full auto and waves, the sync and final pull requests and the user guide.
