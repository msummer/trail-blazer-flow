# Recording backlog dependencies

GitHub, and the tracker, read only **native issue dependencies** (the `blockedBy` field). The
prose "depends on" notes in the issue bodies stay as context for planners and are never parsed.
So once the backlog is filed, record each dependency as a native link, as below.

On GitLab the free tier has no native link, so `forge.sh issue block` keeps each issue's blockers in a
`Harness-blocked-by:` line of its body instead, which the same calls below write and read. The
tracker does not read it.

## Order: create first, link after

1. Create the whole backlog in dependency order (walking skeleton first) with plain
   `forge.sh issue create`, exactly as step 5 says. Note each new issue's number from the URL it
   prints; never assume numbers (an existing empty repo may not number the skeleton #1).
2. **Never** try to link at create time: `issue create` takes no blocker flag. Linking
   afterwards keeps creation independent of the GitHub CLI's version: the worst case is a missing
   link, never a missing issue.

## Link pass

After the last create, for each issue that waits on others, run one call on its own:

```bash
forge.sh issue block <n> <m>[,<m>...]
```

One call per dependent issue, comma-separated blockers, no `&&` or `;` chaining and no
substitution. Link only the dependencies shown in the backlog the user approved in step 3, and
only between issues this kickoff filed (or found already filed on resume).

## Resume

If step 0 found the backlog already filed, first read each dependent's existing links with
`forge.sh issue view <n> --json blockedBy` and add only blockers not already listed in
`.blockedBy.nodes[].number`, so no duplicate link is sent.

## Failure is soft

The first non-zero exit from any call in this pass (`issue block` or the resume `issue view`) stops the pass. That includes an older GitHub CLI
rejecting the flag, a permission error and an API error. Do not retry, and do not substitute a raw
API call or any other mechanism. The prose in the bodies stays. Print exactly one line to the user
naming the links not recorded, with the `gh issue edit <n> --add-blocked-by <m>` command for each
for the user to run after upgrading the GitHub CLI, or to add in the GitHub UI. On GitLab, print
instead, for each issue `<n>` with a missing link, the line `Harness-blocked-by: <m>[,<m>...]` for the
user to put in that issue's description. Then carry on to the doctor: a missing link never aborts the
kickoff.

## Codex

Each `issue block` and `issue view` call is its own command, per `docs/reference/codex.md`
"One simple command per call".
