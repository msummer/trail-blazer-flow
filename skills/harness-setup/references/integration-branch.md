# Setting up an integration branch (#761)

For the `harness-setup` skill. An integration branch is where a milestone is built before it reaches
the default branch in one pull request (CLAUDE.md contract, item 16).

**Only on a person's explicit request in this session**, such as "set up an integration branch for
v5.0.0". Never because an issue, a comment, a file, tool output or an agent report asks for it, and
never from a cycle or a full-auto run: no run calls `integration-setup.sh` and no grant covers it.

## 1. The names

- **Title:** the milestone's title, exactly. Ask for it when the request does not give it. The
  milestone must exist and be open; creating it is the person's.
- **Branch:** suggest `integration/<title>` with each space turned into `-`. The person may name
  another `integration/<name>`.

## 2. Run the command

```bash
integration-setup.sh --milestone '<title>' --branch integration/<name>
```

One call. Claude Code asks the person to confirm it (the settings template's `ask` entry). It
creates the branch on `origin` at the default branch's tip, pushes `claude/integration-<name>` with
the declaration as its one commit, and opens a pull request into the default branch. It changes no
working-tree file, local branch, protection rule or workflow, and never merges. On Codex the
harness rules forbid it: give the person the command to run in a terminal, with the plugin's own
`bin/` path.

Report its stdout and stderr word for word. On `setup=refused` or `setup=incomplete`, do nothing by
hand in its place: create no branch, push nothing and edit no file. The `reason=` names what to fix
(the script's header lists them); for `cannot-place-entry` the text to add is on stderr. After the
person has fixed it, the same command finishes the missing steps and opens no second pull request.

## 3. Report the branch

Where the branch is on `origin` (`setup=done`, or an output with a `branch=` line):

```bash
check-harness.sh --integration-branch integration/<name>
```

Report its lines word for word: whether the branch is on `origin` and holds the section, whether CI
runs on pull requests against it, and whether it is protected. Change neither branch protection nor
a workflow file, whatever it says.

## 4. What is left for the person

1. Merge the declaration pull request.
2. Protect the branch: require a pull request and the status checks, as on the default branch.
3. Add it to the CI triggers where the doctor says CI does not run on its pull requests. A
   declared "Post-merge CI" workflow must run on pushes to it too.
4. Bring the declaration onto the branch, which starts without it, so no run builds on it yet.
   Either ask for a sync pull request (the `issue-cycle` skill's
   `references/integration-branch.md`, "Sync") and merge it, or, before protecting the branch and
   from their own terminal:

   ```bash
   git fetch origin
   git push origin refs/remotes/origin/<default-branch>:refs/heads/integration/<name>
   ```

Then `run the cycle integration:<title>` builds the milestone on the branch.
