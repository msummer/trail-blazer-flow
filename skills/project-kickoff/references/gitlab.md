# Kickoff on GitLab

Read this as soon as you know the project's code host is GitLab (interview area 6), before asking
area 8. It changes interview item 8, replaces step 4 and changes a few later points of `SKILL.md`;
everything else there applies as written. GitLab support is experimental.

## As soon as you read this

- **On Codex, stop here.** GitLab with Codex is not supported.
- **Interview item 8:** skip the auto-approval question. On GitLab a plan is approved by a comment
  plus the label, and nothing is auto-approved. If the question was already answered (for example,
  areas 6 and 8 were asked in one batch), leave the "Plan auto-approval policy" section out of
  `CLAUDE.md` and tell the user why.

## Before step 4

- `gh` must be on the PATH as well as `glab`: the stop switch and the merge floor stop a run
  without it.
- **Ask for the host** (`gitlab.com` or a self-managed instance). Put `GITLAB_HOST=<host>` in front
  of the sign-in check, `repo create` and `repo list`, on `gitlab.com` too: with no `origin` yet,
  `repo create` and `repo list` take no default host. A permission prompt for these calls is fine.

## Step 4: connect GitLab

```bash
GITLAB_HOST=<host> forge.sh auth check --host gitlab   # if not signed in, ask the user to run:  ! glab auth login
```

Then, **with the user**, establish the project:

- **New project:** confirm name, visibility (private by default) and group. Initialise local git
  first with `git init` and an initial commit if the directory isn't a repo yet. The name may carry
  the group, nested groups included (`group/subgroup/name`):

  ```bash
  GITLAB_HOST=<host> forge.sh repo create <name> --private --host gitlab
  ```

  It creates the project with fast-forward merges and squash on by default, sets `origin` to the
  project's HTTPS address and prints the project's URL.
- **Existing empty project:** confirm which one, then add it as `origin` if it isn't already, and
  verify it has no conflicting content. The listing holds the 30 newest projects you are a member
  of; for an older one, ask the user for its URL.

  ```bash
  GITLAB_HOST=<host> forge.sh repo list --host gitlab
  git remote add origin <web_url>.git
  ```

`origin` uses HTTPS, so pushing needs a git credential for that host. A user may switch it to SSH;
when the SSH host differs from the web host, `GITLAB_HOST` must then be set.

### Name the host in `CLAUDE.md` now

**When the host is not `gitlab.com`, write `CLAUDE.md` with only this section before any other
`forge.sh` call**, `setup-labels.sh` included. Without it the harness cannot tell which host an
`origin` there is on. It need not be committed yet.

````markdown
## Forge

```
host: gitlab
```
````

Step 5 item 4 later adds the rest of `CLAUDE.md` and keeps this section.

Then confirm the project back to the user:

```bash
forge.sh repo info --json nameWithOwner,url,defaultBranchRef
```

The default branch reads empty until the first push, so take its name from local git.

## Later points that change

- **Step 5:** `setup-labels.sh` comes after the `## Forge` section above. Leave "Pipelines must
  succeed" off until the walking skeleton has a CI file. For an existing project, `check-harness.sh`
  names the project settings to change.
- **Step 6:** do not offer the tracker; it works on GitHub only.
