# Safety model

> Part of the [reference documentation](README.md). A quoted section name such as "Safety model"
> or "The CLAUDE.md contract" refers to a heading in this reference set or in the top-level
> [README](../../README.md) — the [index](README.md#where-each-section-lives) says which file holds it.

The implementer subagent can edit files and run the build tool, but does **no** git or network —
the orchestrator does all git/GitHub. The **git and code-host** half of that is mechanically enforced, not
just prompt convention (#235, review F3): a second plugin-shipped `PreToolUse` hook,
`hooks/agent-boundary.sh` (its full contract is further down in this section), denies any Bash
command whose command-position word resolves to `git`, `gh`, `glab`, the forge layer's `forge.sh` or a
`forge-<name>.sh` backend (#694) for the implementer subagent. The
**network** half remains a prompt-level rule, except that the same hook denies those code-host
commands and, since #551, a deploy or cloud CLI (below); blocking network access in general by
command pattern is not enforceable without also breaking dependency installs during verification,
so #235 left it out of scope. The verifier subagent writes nothing
durable in the tree under review (a throwaway copy, if it makes one, goes under the run's scratch
root — see "Scratch root" below): its mutation
probe edits an already-tracked file inside the tree under review, runs the tests, restores it
with `git restore <file>` (working tree only — never a commit, ref, or push), and re-checks
`git status --porcelain` against its pre-probe output before returning; if the repo doesn't grant
the restore, it skips the probe and says so. Guarantees: branch isolation (work never lands on the
default branch directly — mechanically enforced for any push refspec, not just the
pattern-matched deny entries below, by the third plugin-shipped `PreToolUse` hook,
`hooks/push-guard.sh` (#260, main session included, described further down in this section); in a
repository that declares integration branches the same hook also denies a push to an `integration/`
branch, #761; only the setup command, on a person's request, creates one), a
deny-list (no merge by default, no force-push, no `reset --hard`,
no `rm -rf`), independent re-verification + staged-file reconciliation before every commit, and
**human review of every PR before merge unless the repo has double-opted-in to merge autonomy**
(CLAUDE.md policy + lifted deny — see "The CLAUDE.md contract" — or a human's per-run full-auto
grant + lifted deny, see workflow.md's "Full auto"). The deny-list is best-effort pattern matching; branch protection +
PR review are the real backstops, and — because two of the seven bare denies name the default
branch literally — `check-harness.sh` reports per-repo whether those two entries (and their `-C`
mirrors) actually cover this repo's default branch. The pre-merge guarantee is "nothing pushed, no PR exists" —
not "nothing committed": WIP checkpoint commits accumulate locally during a run (see
"Resilience"), but never leave the machine before the verifier passes. `git reset --soft`, added
for collapsing those checkpoints, only moves what a branch points at — it never touches the
working tree or deletes any file, so it carries none of the risk `reset --hard` does; the
`Bash(git reset --hard:*)` deny is unchanged and, like every deny, takes precedence over any
allow entry. Bash rules are prefix-matched, and a `git -C <path> …` command does **not** match a
bare-subcommand rule — allow or deny — so a `-C` command needs its own coverage on each side of
the permission model, and the two sides use different mechanisms. On the deny side, every bare
git deny — not only the ones worktree mode itself issues — gets a no-space trailing-wildcard `-C`
mirror, e.g. `Bash(git -C * push --force*)` and `Bash(git -C * clean*)` (see "The per-repo
settings file"): an unmirrored deny would be a real bypass (e.g. `git -C <worktree> push --force`
slipping past a guard that stops the bare form). On the allow side, a permission *rule* cannot do
this safely at all: the only syntax available is an exact match, a trailing `:*`, or a `*` that
matches any text including spaces, so `Bash(git -C * push *)` — the form the template shipped
through v2.3.0 — also approves `git -C <worktree> -c core.sshCommand=… push …` (the injected
option lands inside the first `*`), and there is no "exactly one token" rule syntax to close that
gap; Claude Code 2.1.246 added a startup warning naming exactly this shape. The plugin ships
`hooks/git-c-guard.sh` (a `PreToolUse` hook, registered in `hooks/hooks.json`) to do the job
instead: it sees the whole command string and can require exactly one `-C` token, one path token
matching the `<repo-dirname>-wt-<number>` worktree shape (the predicate's real reach is any path
whose final component is `<name>-wt-<digits>`, not only a sibling of the CURRENT session repo —
since #269 also reuses it, verbatim, to decide whether `hooks/push-guard.sh` resolves a push
segment's own `-C` target; see that hook's "Safety model" entry below), and then one of the ten covered
subcommands (`status`, `add`, `commit`, `push`, `restore`, `diff`, `rev-parse`, `merge-base`,
`reset --soft`, `log`), with nothing else in between — an injected `-c`/`--exec-path`, a second
`-C`, an unrecognized path or subcommand, a non-conforming composite part, or any command
substitution all get **no opinion** (empty stdout, exit 0), so the normal permission flow
applies. A handler `"if": "Bash(git -C *)"` gate on the hook's registration (Claude Code 2.1.85+)
restricts when the hook process is even spawned to Bash commands whose constituents — matched
after composite splitting and after any leading `VAR=value` assignment is stripped — match that
pattern; it can only *reduce* spawns, never widen approval, since the hook itself is the only
thing that ever emits `allow`; a command the filter doesn't match simply gets no hook opinion and
follows the normal permission flow, and per Claude Code's own docs the filter fails open (spawns
the hook anyway) on `$()`/backtick, `$VAR`, or an otherwise-unparseable command — which the guard
then rejects on its own terms, same as if `if` weren't there at all. Hook decisions
never override a deny: Claude Code evaluates deny and ask rules regardless of what a `PreToolUse`
hook returns, so the `-C` deny mirrors above keep winning over the hook's allow, and the guard
itself never emits anything but `allow` or nothing — never `deny`/`ask` — so a bug in it degrades
to a prompt, not a bypass. It also never invokes `git` (or anything else) against the untrusted
`-C` path it is validating, which matters because — per the same docs — a plain `cd` into a
different directory prompts before the `git` command that follows it, since running `git` in a
new directory can execute that directory's hooks; `cd`-with-`git` is therefore not a simpler
escape hatch for either the template or the guard. Hooks shipped by a plugin fire inside
subagents too (carrying `agent_id`/`agent_type` alongside the usual fields), which matters here
because the implementer and verifier subagents issue most of the `-C` commands, not just the
orchestrator — and it is also the mechanism `hooks/agent-boundary.sh` (#235, below) reads to
resolve which role, if any, issued a given Bash call. The guard fails open in every direction: no `jq` on `PATH`, the plugin disabled or
not yet updated, `disableAllHooks: true` in any of the three settings files, or a headless
`--bare` run all leave a `-C` call unapproved by the hook — a prompt in default mode (or a
recorded denial headless), never a silent bypass. Below the `if` gate's 2.1.85 floor (see
"Prerequisites"), Claude Code predates support for the handler's `if` field, and its handling
there is unverified: either it runs the hook on every Bash call as before — prior behaviour,
with `-C` calls still approved by the guard — or it rejects the handler and the guard never
fires, degrading to the same prompt (or recorded denial headless) as above; either way, never a
silent bypass. `check-harness.sh` WARNs when it finds
`disableAllHooks: true`, and separately when `.claude/settings.json` still carries a legacy
`Bash(git -C * …)` allow entry the hook now supersedes. A heredoc body
(e.g. `reconcile-ledger.sh - <<'LEDGER'`, used by `issue-cycle`) is not split into
separately-matched subcommands, so it stays covered by its single prefix grant. A third fact from
the same probe series: no allow rule can approve a Bash command containing command substitution
— `$(...)` or backticks, which behave identically — even when every constituent command is
individually granted; such a command instead falls through to the session's permission mode
(prompt on manual/default, a recorded denial headless, silent auto-approval under `auto`), while
a deny rule *does* match inside a substitution body and blocks the whole composite. That's why
the WIP-collapse step ("Resilience") runs as two plain `git` calls — a `merge-base` lookup
followed by `reset --soft` on its literal SHA — rather than one command with the SHA substituted
in, and it is also why the guard hook rejects any `$(...)`/backtick span outright rather than
trying to reason about what it might expand to. Composites joined by `&&` or `|` behave the
opposite way to substitution, and identically to each other: they **are** statically split, and
each constituent is matched on its own, so such a command is approved exactly when every
constituent that requires approval has its own matching allow entry. One part's grant does not
cover the whole (`Bash(git add:*)` alone does not approve `git add -A && git commit …`, and the
reverse fails too), and a single rule written across the operator — `Bash(git add -A && git
commit:*)` — matches nothing at all. Not every constituent needs an entry: some commands are
approved without one (`cd`, `tr` and `head` were each confirmed), which is why the three
`… | tr -d '\r'` pipelines the harness issues need no `tr` grant; the bare-form WIP checkpoint
(`git add -A && git commit …`) is covered because both of its constituents are already granted, while its
`-C` counterpart is covered by the guard hook validating `git -C <worktree> add -A` and `git -C
<worktree> commit …` as two conforming segments of the same `&&`-joined command (the
`checkpoint-composite` case in `dev/hook-tests.sh` pins this, including the double-quoted `#`,
`(`, `)`, and `:` a WIP commit message carries). A path-qualified invocation matches no bare-name
rule — allow or deny — so such a command needs its own grant on the literal path prefix (this is
why a worktree's venv-interpreter verification command needs a dedicated entry; see the
issue-implementer skill's worktree-parallel reference). Every command the harness issues across
either operator is therefore approved — by the template's allow rules for the bare-form and
path-qualified-grant cases, and by the guard hook for the worktree `-C` forms — exactly as the
plugin and template ship. As with substitution, a deny matching any one constituent blocks the
entire composite.

On the experimental GitLab backend, `change update-branch` pushes a merge of the target branch that
the verifier never saw, from inside the script, so `hooks/push-guard.sh` does not judge it (see
[forge.md](forge.md#the-gitlab-mapping), "Updating a change's branch"). The script itself refuses a
merge request whose source branch is the project's default branch, or one whose default branch it
cannot read, and pushes with `--no-follow-tags`, so a user's `push.followTags` sends no local
annotated tag. Before either backend runs `change update-branch` or `change merge`, `forge.sh`
refuses a change whose head is an integration branch, where the checkout has fetched any such
branch (see [forge.md](forge.md#exit-codes), #761). The other commits the harness pushes that the verifier never saw are the changelog
route's (#631) and, on a person's request only, the setup command's declaration commit (#761), which lands only when a person merges its pull request.
When a harness PR held by the serial merge train's update-branch fallback (an Autonomy-mode train or a full-auto run) conflicts only in its repo's declared append-only changelog section,
`bin/changelog-merge.sh` builds a merge-from-base commit with git plumbing — objects only, no ref,
no working-tree file, not the repo's own index — and the orchestrator pushes it as one plain,
never-forced `git push origin <commit>:refs/heads/<claude/… branch>`, which `hooks/push-guard.sh`
judges like any other branch push. Its tree is the base tip's, plus the lane's own verified
changes, plus a changelog made only of base lines and the lane's verified lines, and the script
holds unless that tree differs from the base tip only in lane-changed paths and from the head only
in base-changed paths; every other outcome holds the PR, and CI and the full merge floor still gate the merge. The route adds one
script grant and no hook, deny or force-push change.

All of the bare-form facts above (prefix matching, the substitution gap, and the `&&`/`|`
composite split) were verified by live probe against Claude Code 2.1.220 (#41, #39, #55, #79,
#80) and are unaffected by the `-C` guard hook. The hook's own allow/no-opinion boundary — the
ten `-C` forms, the injected-option and malformed-input rejections, the composite checkpoint, and
the never-execute-`git` guarantee — is pinned by fixture in `dev/hook-tests.sh`, and was also
confirmed live against Claude Code **2.1.246** on macOS (2026-08-26): a throwaway consumer repo
with a real sibling worktree, the template's `permissions` block copied verbatim (49 allows, the
seven `-C` deny mirrors, no `-C` allows), run both headless (`-p`, model-driven) and through a
real interactive session. Two controls proved the method: with the template's permissions alone
and no plugin loaded, the same `git -C <worktree> status --porcelain` command is **denied**, so
every "ran" below is attributable to the hook, not the permissions block alone; and the startup
wildcard warning is independently observable by this method — a single `Bash(git -C * status *)`
allow prints exactly one such warning line on a fresh start in an already-trusted workspace
(never in `-p` mode, and never on the run where the trust dialog is first accepted).

| row | tested against | command / observation | expected | observed |
|---|---|---|---|---|
| (a) / (a-rel) | the hook as shipped before this issue | `git -C <worktree> status --porcelain` (absolute and relative-sibling forms) | runs, no prompt | **ran**, `?? probe-anchor.txt`, no denial |
| (b) | as shipped | `git -C <worktree> -c core.pager=cat status` | prompts | **"This command requires approval"** |
| (c) | as shipped | `git -C <worktree> push --force` | blocked by the deny mirror | **"Permission to use Bash with command … has been denied."** — deny-rule wording, distinct from (b)'s prompt wording: the deny mirror wins over the hook's allow |
| (d) | as shipped | `git -C <worktree> add -A && git -C <worktree> commit -m "wip: checkpoint verifier (#12)"` | runs, no prompt | **ran**, one commit; both `&&` constituents validated as conforming segments |
| (g-pre) | as shipped (no `log`) | `git -C <worktree> log main..HEAD --format=%s` | the #154 gap | **"This command requires approval"** — gap confirmed live |
| (g) | this issue's state (`log` added) | same `log` command | runs | **ran** |
| (a-if) / (d-if) | this issue's state (`if` gate added) | rows (a) and (d) again | run, no prompt | **ran** — the `if` gate matched each constituent of the (d) composite too |
| (b-if) | this issue's state | row (b) again | prompts | **"This command requires approval"** — the `if` gate loosens nothing |
| spawn trace | no `if` | `echo hi` | hook spawns | **1 spawn** |
| spawn trace | with `if` | `echo hi` | no spawn | **0 spawns** |
| spawn trace | with `if` | `git -C <worktree> status --porcelain` | spawns and runs | **1 spawn**, ran |
| (e) | as shipped | interactive session start, template block only | zero wildcard warnings | **0** (a positive control on the same path printed 1) |
| (f) | this issue's state | interactive session start with the `if` gate on the handler | zero wildcard warnings; hook still fires | **0** warnings; firing shown by (a-if)/(d-if)/the spawn trace |

The seven `Bash(git -C * …)` deny mirrors were present throughout and produced no warning in any
row above — Claude Code 2.1.246's startup scan is allow-only. The one item this probe left
unconfirmed is the Windows/Git-Bash spot-check of row (a) — see the README's
["Windows"](../../README.md#windows) section.

**Five PreToolUse hooks.** `hooks/git-c-guard.sh` above is one of five plugin-shipped
`PreToolUse` hooks registered in `hooks/hooks.json` — three matching `Bash`, and two matching
`Bash|Edit|Write|apply_patch`: the fourth, `hooks/claude-dir-guard.sh` (#327, widened to that
matcher by #407; described in its own paragraph after the third hook below), and the fifth,
`hooks/planner-guard.sh` (#407, its own paragraph further below); the second `Bash`-matching hook, `hooks/agent-boundary.sh`
(#235, review F3), is what the "no git, no gh" caveat earlier in this section now names. It reads each Bash
call's `agent_type` from the hook's own stdin JSON — the field a `PreToolUse` handler's `if` gate
cannot see, which is why this handler carries no `if` at all, unlike the guard hook's — and
resolves it against a role (both the bare `implementer`/`verifier` and the namespaced
`trail-blazer-flow:implementer`/`trail-blazer-flow:verifier` spellings are matched — the
namespaced form is the live spelling, confirmed by the live-probe record below; the bare form is
retained as insurance against a future de-namespacing). For the implementer role it denies
(exit 2, one stderr line, empty stdout) any Bash command whose parsed command-position word
resolves, case-insensitively and after skipping a leading shell reserved word (`if`/`then`/`elif`/
`else`/`do`/`while`/`until`/`!`/`coproc`), an `eval` or `trap` string argument, or a zsh precommand modifier
(`noglob`/`nocorrect`/`repeat N`), to `git` or to a code-host word, regardless of
subcommand — the implementer needs none of them (see "Known gaps" below for the remaining residuals). The
code-host words (#694) are `gh`, `glab`, `forge.sh` and a backend file `forge-<name>.sh`, matched on the
command word's basename, case-folded; the deny names the word. For the verifier role it
denies every code-host word outright and denies `git` unless the resolved subcommand is one of `status diff log show
rev-parse ls-files merge-base blame grep restore`; an unlisted subcommand, a global option before the
subcommand, a bare `git`, and (since #505) a `git` behind a
command prefix the scan cannot follow (`GIT_PAGER="less -R" git log`) all
deny too — fail-closed, not an enumerated allow-list of "safe" subcommands. Only
the command word and the shell-keyword skip are case-folded (since #398) — the resolved `git`
subcommand itself stays an exact match, so a case-variant subcommand such as `git STATUS` also
denies (fail closed), never widening the verifier's read-only allowance. A runtime-expansion word that
the walk takes for the command word (`$X gh pr merge 5`; a dash-led expansion word after a prefix word
and an assignment such as `X=$Y` are still skipped, so the command behind them is still judged), a
command word built entirely at run time
(`$G pr merge 5`) and an ANSI-C-quoted command word (`$'gh' pr merge 5`) are residuals like
`$(which git) push`, in "Known gaps". Since #505,
a command prefix the scan cannot follow — a quoted or escaped assignment value split at a space
(`X="a b" gh …`) — denies, for the verifier too, when a later word in the same segment is `git`, a
code-host word, or a `.claude` path segment. `env` is a prefix word like any other: the walk follows none of its options,
and reads no quote-bearing option or assignment after a prefix word, which are residuals in "Known gaps";
the over-blocks and the residuals are in the two lists below. Since #518, a dash option of `nice`, `sudo`,
`stdbuf`, `exec`, `xargs` or `time` followed by a word reads the rest of the segment after that word the
same way, because the option's separate value would otherwise be taken for the command word
(`nice -n 5 gh pr merge 5` and `sudo -u root gh …` deny; the verifier's `nice -n 5 git status` denies
too); the over-blocks and residuals are in the two lists below. Since #576, `bash`, `sh`, `zsh`, `ksh` and
`dash` count as value words here too (this hook only; `push-guard` keeps its own interpreter-option rule), so
`bash -o pipefail -c 'gh pr merge 5'` denies, and so does a `-c` string that names `git`, a code-host word or
a `.claude` path after its first word (`bash -c 'echo gh'`); a `+`-led option (`bash +O extglob -c 'gh pr merge 5'`) is
not read; the over-blocks and residuals are in the two lists below. Since
#340, both roles ALSO deny a Bash command that puts a `.claude`-segment path in a write position —
a `>`-family redirect target, an argument to `tee`/`cp`/`mv`/`cd`/`pushd`, or an in-place `sed`'s
argument — closing most of the Bash-issued write route into `.claude/` (see `hooks/claude-dir-guard.sh`'s
own paragraph below for the Edit/Write-issued route that hook already closed). Since #387, both
roles ALSO deny a Bash command whose command word is an interpreter or one-step writer (`python`,
`perl`, `dd`, `install`, and the rest of `CLAUDE_CMDLINE_WRITE_COMMANDS`) when that same command
text names a `.claude` segment anywhere — closing the interpreter/one-step-writer gap #340 left
open, at the cost of denying a vocabulary command sharing a call with a `.claude` *read* too (see
"Known over-blocks" below). **Since #551**, both roles ALSO deny a deploy or cloud CLI: any entry of
`DEPLOY_COMMANDS` (`vercel`, `netlify`, `fly`, `flyctl`, `wrangler`, `railway`, `heroku`, `aws`, `gcloud`,
`az`, `doctl`, `terraform`, `pulumi`, `supabase`, `stripe`, `kubectl`, `helm`, and the phrases `prisma migrate
deploy`, `prisma db push` and `drizzle-kit push`), outside the carve-out table below. The scan finds one as a command word (a `node_modules/.bin/` path included, case-folded, a
`@version` cut), as the word a launcher hands on to (`npx`, `bunx`, `pnpx`, `uvx`, `pipx run`, past dash
options and the word after one), and as a listed word in a segment tail it cannot follow (`X="a b" vercel
deploy`, `sudo -u root aws s3 ls`, `bash -o pipefail -c "vercel deploy --prod"`). `npm`, `pnpm`, `yarn` and
`bun` hand on the same way, skipping `run`, `run-script`, `exec`, `x` and `dlx`: their next non-option word is
read the way a launcher's is, unless it is one of the package manager's own subcommands (`add`, `install`,
`i`, `ci`, `remove`, `rm`, `uninstall`, `un`, `update`, `up`, `upgrade`, `link`, `unlink`, `outdated`,
`audit`, `why`, `ls`, `list`, `info`, `view`, `pack`, `init`, `create`), which ends the read with no hit even
after an option (`pnpm -w add stripe` and `npm -g install vercel` stay quiet). So a script named for a listed
CLI denies as that CLI (`npm run vercel`, `pnpm stripe`), and a script name containing `deploy` denies as a
package script (`npm run deploy`, `pnpm deploy`, `yarn deploy:prod`). `package.json` is never opened, so the
rule holds with or without the file, `npm test` stays quiet, and any other script name is not judged,
whatever its body runs. A short fixed table, `DEPLOY_CARVE_OUTS` (#605), lets a local command through: `supabase start`, `status`,
`stop`, `db reset`, `db diff`, `db lint`, `test db`, `migration new` and `gen types --local`, `terraform fmt` and
`validate`, `helm lint` and `template`, `wrangler dev` and `types`. The subcommand words must come right after
the CLI, so an option before the subcommand (`supabase --debug start`, `terraform -chdir=infra validate`)
denies, and `gen types` also needs a later token that is exactly `--local`. The table applies to the bare CLI
and to every launcher route the read above follows (`npx`, `bunx`, `uvx`, `pnpm exec`, `bun x`,
`npx supabase start`, `pnpm exec supabase db lint`, and the bare `pnpm supabase start`, which may run a package
script of that name), but not after a `run` or `run-script` word (the explicit package-script routes `npm run`,
`pnpm run`, `yarn run`, `bun run` and `npm run-script`, and `pipx run` too), not after a bare `bun <cli>` (Bun's
shorthand for `bun run`), not behind a command
prefix word (`sudo`, `xargs`, `env`, `time`, `bash -c`) and not in a segment tail the scan cannot follow. A
veto cancels the table for the whole command: any `DEPLOY_REMOTE_FLAGS` member (`--linked`, `--db-url`,
`--project-ref`, `--project-id`, `--prod`, `--remote`, `--validate`) as a substring anywhere in it, read with
quotes and backslashes removed and case-folded, or a `$`, a backtick or a `{` anywhere in it, since an expansion can
supply a flag the text never shows. The deny names `(blocked: <entry>)`, `(blocked: package script <name>)`, or,
for a carved command the veto cancels, `(blocked: <cli> with <veto>)`. It is the last
finding the scan prints, so a command that also holds a git, gh or `.claude` finding keeps that reason. The
CLI is never run, and the main session stays outside the rule. The gaps and the over-blocks are in the two
lists below. Every other case —
the main session (no `agent_type`), the planner or another agent, `permission_mode: "plan"`,
malformed stdin, another tool, or `tool_input.command` absent — is "no opinion" (exit 0, empty
stdout, empty stderr), the same convention `git-c-guard.sh` uses; a blocked call's stderr names the
role and the command it blocked, since a subagent can't answer a permission prompt the way an
interactive session could. Pinned by fixture cases in `dev/hook-tests.sh`, including the same
never-executes-anything guarantee (a booby-trapped `git`, `gh`, `glab`, `forge.sh` or `rm` on `PATH`
proves nothing runs)
and the same fail-open properties as the guard hook: the plugin disabled, `disableAllHooks: true`,
no `jq` on `PATH`, an unresolved `${CLAUDE_PLUGIN_ROOT}` on Windows, or a Claude Code that omits
`agent_type` all leave this hook silent — but unlike the guard hook (whose non-firing degrades to
an ordinary permission prompt), this hook's non-firing removes a control with **no** visible sign,
since nothing else in the permission model was narrowing the implementer/verifier's `git`/`gh`
surface to begin with. The scan is deliberately quote-blind (it strips quote characters rather
than tracking quote state, the same trade-off `git-c-guard.sh` makes in the opposite direction), so a break
character inside a quote or a substitution cuts a segment like any other and the command behind it is a
known gap ("Known gaps" below).
**Since #559** the hook checks the awk scan's exit status: a scan that exits non-zero (an awk abort, a resource
limit, a killed process, or a host where `awk` cannot run) denies with the fixed line `(blocked: command scan
failed)`, instead of judging only the lines printed before it stopped; awk's own error text is dropped, so the
deny stays one line (the over-block is in "Known over-blocks" below).
**Since #543** both roles deny a Bash command that gets past the raw-input fast paths and is longer than
`AB_CMD_MAX_BYTES` bytes (131072, counted in the C locale), or that carries a carriage return and is longer than
`AB_CR_MAX_BYTES` bytes (2048). The check sits after the fast paths and the role and plan-mode exits, and before
the carriage-return strip and the scan, and prints one line that names the limit and carries `(blocked: command
over the size cap)`. This hook has no analysis deadline, so only a cap keeps a flood of segment breaks or carriage
returns inside Claude Code's 10-second hook timeout, and a hook that times out gives no deny (#535); the lower
carriage-return cap is there because the whole-text strip grows faster than its input under bash 3.2. The main
session and an unrecognised agent are outside it. A cooperative command over a cap is denied too (see "Known
over-blocks" below).
The scan processes `tool_input.command` one line at a time and, since #556, each run of lines a trailing
backslash continues once more as one joined line (appended after every line, so no earlier verdict is lost, and
joined quote-blind and heredoc-blind), so it over-blocks some benign commands and misses some spellings;
both are catalogued, each with a measured example, in "Known over-blocks" and "Known gaps" below. The remedy for a file-content over-block is to write through the Write/Edit tools rather
than a Bash heredoc, and for the #387 read-adjacent case, the Read/Grep tools or a separate Bash call.

**The third hook, `hooks/push-guard.sh` (#260), governs every session — main session included,**
unlike `hooks/agent-boundary.sh` above, which only governs the implementer/verifier subagents.
It closes the gap the settings template's own default-branch deny entries leave open: those two
entries (`Bash(git push origin main:*)` and its `-C` mirror) are prefix-matched, so a refspec
spelling such as `git push origin HEAD:main`, `git push origin +HEAD:refs/heads/main`, a remote
other than `origin`, or `git push origin :main` slips past them. This hook instead parses the
`git push` refspec itself: it denies (exit 2, one stderr line naming the blocked destination,
empty stdout) any push whose resolved DESTINATION — after stripping a leading `+`, taking
everything after a refspec's first `:`, and substituting `HEAD`/`@` with the current branch — is
the repo's default branch, or unconditionally denies `--all`/`--mirror` (both push every local
branch, including the default one). The default branch is resolved by reading (never executing)
the current repo's `refs/remotes/origin/HEAD` symref, located by walking up from the PreToolUse
hook's own `cwd` field (a documented stdin field; this hook falls back to `$PWD` when `cwd` is
absent) through at most 64 parent directories, following a worktree pointer file
(`gitdir: <path>`) when `.git` is a file rather than a directory — the same shape
`hooks/git-c-guard.sh`'s worktree-parallel forms use. An unconditional fallback deny set,
`main`/`master`, is always in force in addition to whatever default branch actually resolves, so
the hook still denies a plain `git push origin main` even with no `cwd` or an unreadable `.git`.
**Since #761**, a destination that starts with `integration/` is denied too, by the same refspec and
config routes, in a repository that declares integration branches (the "Integration branches" section,
item 16 of the CLAUDE.md contract). Only for such a destination does the hook read `CLAUDE.md`, from
the session checkout, from the main checkout behind it when the session is a worktree, and from a
resolved `-C` target; any one of them holding the section's heading line is enough, and the entries are
not read, so every `integration/` branch of that repository is treated alike. The deny line calls the
destination a declared integration branch and prints it with anything outside a branch name's plain
characters replaced by `?`. Without the heading the same commands get no opinion. This is a tripwire
like the rest of the hook: branch protection on each integration branch is the real backstop, and the
doctor reports whether it is there. A clone whose checkouts all lack the section, and a push typed
before the first declaration reaches one of them, get no opinion.

**The one push that creates an integration branch.** No harness command updates an integration
branch except by merging a pull request that passed the merge floor; one script,
`bin/integration-setup.sh` (#761), may create one, while it is undeclared and absent from `origin`,
when a person asks for it. The hook reads the Bash command that runs the script, which holds no
push, so it gives no opinion, both in a repository with no section and in one that already declares
another branch. The script's own limits do the guarding, as with the GitLab `change update-branch`:
it refuses while a run holds the lock, pushes only under the names `integration/<name>` and
`claude/integration-<name>`, only at the default branch's tip or one commit over it, and only
create-only (`--force-with-lease` with an empty expected value), so an existing ref is never moved.
It then opens a pull request a person merges. Claude Code also asks the person before each call
(the settings template's `ask` entry), and the Codex rules forbid the script. Nothing mechanical
proves that a person asked for it.
Since #269, a push segment's own `git -C <path>` value is ALSO resolved, but only when it satisfies
the same `PATH_ERE` predicate `hooks/git-c-guard.sh` already enforces for its own worktree-parallel
allow forms (a byte-identical declaration in both hooks, mechanically pinned by the gate): the
current branch and any REPO-LOCAL `.git/config` route for that segment then come solely from the
RESOLVED checkout (since #290, the GLOBAL config candidates below are read identically for every
checkout resolved, so a resolved segment still sees the same global routes the session would),
while the default-branch deny member becomes the union of the fallback, the session's own
default, and the resolved checkout's own default — never a pure replacement, so a target lacking its
own `refs/remotes/origin/HEAD` cannot silently lose the guard. A predicate-matching
directory holding no `.git` of its own (this resolution never walks upward the way git itself would
from a real `-C`) still stays judged only against the session, a documented residual. **Since #292,
every OTHER way a push segment's repository redirect can evade resolution now fails closed
(denies) instead:** a `-C` value that does not match the predicate (including a plain
`git -C ../other-checkout push` with no `-wt-<n>` suffix), the attached `-C<path>` form, two or more
`-C` tokens, `--git-dir`/`--work-tree` (detached or `=`-attached), and a `GIT_DIR=`/
`GIT_WORK_TREE=`/`GIT_COMMON_DIR=` assignment preceding `git` (bare, or behind an `env` prefix
word) are all denied outright — reading nothing new from the untrusted value to reach that verdict.
The one exception: a `-C` value that is LEXICALLY the session checkout itself (`.`/`./`, the
PreToolUse stdin `cwd`, or the session's own resolved root, each with or without one trailing `/`)
is still judged against the session's own facts, exactly as before. **Since #439**, a push segment
carrying command-line git config (`git -c`, `--config-env`, or a `GIT_CONFIG_COUNT`/
`GIT_CONFIG_KEY_<n>`/`GIT_CONFIG_VALUE_<n>`/`GIT_CONFIG_PARAMETERS`/`GIT_CONFIG_GLOBAL`/
`GIT_CONFIG_SYSTEM` assignment, bare or behind `env`) is denied outright, whatever the key or
destination — this hook never reads any of these forms. **Since #448**, a git alias that may expand to
a push no longer hides it: every git segment whose subcommand is not `push` is looked up as
`alias.<subcommand>` in the same config files the push routes read (a resolved `-C` target
included), and denies when the expansion's first word is `push`, empty, a `!` shell alias, a git
option, or another defined alias, or the value ends in a backslash continuation; the deny line names
only the source file, never the alias. A git segment that runs under config the hook cannot read denies
the same way: an inline `HOME=`/`XDG_CONFIG_HOME=`/`GIT_CONFIG_GLOBAL=`/`GIT_CONFIG_SYSTEM=`
assignment, or command-line config naming an alias or include (an inline `GIT_CONFIG_COUNT=1 git st` with no
alias text is no opinion), and on a push segment an inline `HOME=`/`XDG_CONFIG_HOME=` denies as
command-line config. The lookup judges a git segment the walk follows: an alias in a segment it loses track of,
config exported or assigned in another segment, a config key built with `$` or a backtick, and an alias value
split by a raw CR in the config file are not covered (see "Known gaps" below). The cost is deliberate over-blocking of non-push git commands
(`!` aliases, push aliases to a feature branch, relocated config, and any push-ish subsection alias such as `[alias "x"]` with `command = push`, which makes every alias candidate of that checkout deny); the over-blocks and the alias residuals are in the two lists below.
**Since #449**, a push segment the
tokenizer loses track of also denies, as an unresolved target, whenever the rest of the segment
could still be a push: a quoted or escaped git option (`git "-c" k=v push`), a quoted assignment
value containing a space (`X="a b" git push origin main`), or a quoted value of a global option other
than `-C` that splits at a space (`git -c "k=a b" push`). The walk takes the word after any `env` option for the
command word and reads no quote-bearing option or assignment after a prefix word, so a push behind an
option's separate value (`env -C /tmp git push origin main`, `env -u NAME git push origin main`), inside an
attached `env -S'…'` string, or behind such a quote-bearing token gets no opinion, while a push right
after a value-less option (`env -i git push origin main`) is still judged (see "Known gaps" below). A quoted `-C` value containing
a space (which also hides any later option), and an even-count quote split in an option value with no
assignment text, still get no opinion (see "Known gaps" below). **Since #572**, a
`$(` or `${` substitution anywhere in git's option slot, or a backtick that starts a word there or follows a double
quote (`git -C "$(pwd)" push origin main`, `` git -C `pwd` push origin main ``), on a line that names `push` denies
as unresolved, whatever the push's destination, with the fixed reason `command substitution in the git options`
unless an earlier reason applies (a `-c` value or `--git-dir` reports its own); a backtick glued to other text
(`` git -C ~/`pwd` push origin main ``), a quoted value holding a break character, a substitution inside a quoted value,
a mixed-quote value and a quote that runs past a line end hide the command behind them ("Known gaps" below). The
over-blocks and the residuals of #449 are in the two lists below. **Since #559** a scan that exits non-zero (an awk abort, a resource
limit, a killed process, or a host where `awk` cannot run) denies with the fixed line `(blocked: command scan
failed)`, instead of judging only the lines printed before it stopped; awk's own error text is dropped, so the
deny stays one line (the over-block is in "Known over-blocks" below). A runtime-expansion word that the walk
takes for the command word or for git's subcommand (`$X git push origin main`, `git $X push origin main`,
`git $'zqp' origin main`) is not skipped, so the push behind it is never seen; a dash-led expansion word
(`git -$X push origin main`) and an assignment (`X=$Y git push origin main`) are still skipped, so the
push behind them is still judged. The
residuals (that, a `${...}`/`$(...)` that starts the command word, a runtime-built subcommand, `eval "$c"`)
are in "Known gaps" below.
**Since #517**, a push destination built at run time (`B=main; git push origin HEAD:$B`, `"HEAD:${B}"`,
`$B`, `+HEAD:$B`, `refs/heads/$B`) denies with the fixed line `(blocked: runtime expansion in the push
destination)`, which never echoes the word. A destination that is exactly one plain ANSI-C or locale
segment (`$'main'`, `HEAD:$"main"`) is read as the name it spells instead. A source-only expansion
(`$B:feature/x`) and an expansion in the remote position keep being judged by their literal text. Two
deliberate over-blocks: the lone argument of `git push "$REMOTE"` is judged as a possible destination,
and `refs/tags/$T` denies (push `HEAD`, or spell the branch). A push word longer than 4096 characters
is treated the same way, and a `-C` path that long denies as outside the worktree shape. The
residuals are in "Known gaps" below. **Since #518**, a dash option of `nice`, `sudo`, `stdbuf`, `exec`,
`xargs` or `time`
followed by a word, with a push after that word, denies as unresolved with the fixed reason `option
value in the command prefix` (`nice -n 5 git push origin main`, `sudo -u root git push …`; a deliberate
over-block also catches the same option before a feature push), because the option's separate value
would otherwise be taken for the command word; the over-blocks and residuals are in the two lists below.
Since #433, a push segment in
the same Bash command as any OTHER segment that changes directory (`cd`/`pushd`/`popd`/`chdir`) or
sets a `GIT_DIR`-family variable or one of the command-line-config names above
(`export`/`declare`/`typeset`/`local`/`readonly`, or a bare assignment) also denies as unresolved,
whatever the order of the two segments — a directory or `GIT_DIR` change inside a sourced file, a
script, a function/alias, or one whose command word is itself built from a variable remains a
residual (see "Known gaps"), not fixed here. Since #494, on a Codex-shaped payload a push that would
otherwise be allowed is also checked against every tool-call record, finished or not, in the last
1 MiB of the rollout file the payload's `transcript_path` names: it denies when any call there sets
a Codex shell `workdir` that is anything but the session directory as a plain string literal (or
`null`), when that rollout is unreadable, when the window holds no tool call, or when its first
line is an unparseable record of at least half the window — Claude Code is unaffected. A call
record outside the window — wholly before it, or cut by it with its `workdir` before the cut —
is not seen while another call is in view (a residual, see "Known gaps"). The full inventory of evasions and
over-blocks, each with a measured example, is in the two lists below. It enforces the
"deny the default branch" half of this issue's Decision, and (since #292) fails closed on an
unresolvable target, but not an allow-list of
`claude/<n>-<slug>` destinations — that would also deny a `release/vX.Y.Z` branch, an annotated
tag push, or any ordinary `git push origin feature/x` a human runs in any plugin-enabled session,
for no matching safety gain. Since #268, a push carrying no explicit refspec (a bare `git push` or
`git push <remote>`) also consults the same common dir's `config` file — text-parsed, never
executed as `git config` — for `remote.<name>.push` and `push.default`/`branch.<n>.merge`: a
repo's own `remote.origin.push = HEAD:main` or `push.default = upstream` with the current
branch's upstream on the default branch now denies where this hook was previously silent, closing
the gap #260's own settings-template entries and this hook's earlier refspec parser both left
open. This closed only the repo-local half of that class — a GLOBAL or system git config setting
either key was, at the time, filed as a follow-up. **Closed in v2.7.3 by #290**: the same two keys
are now also read from `$GIT_CONFIG_GLOBAL`, `$XDG_CONFIG_HOME/git/config` (or its
`$HOME/.config/git/config` default), and `$HOME/.gitconfig`, unioned with the repo-local routes
above — `$GIT_CONFIG_GLOBAL` is itself unioned with (not a replacement for) the other two global
paths, and a repo-local AND a global `push.default` value are both evaluated unconditionally, each
a deliberate, documented over-block (real git reads only one file for `$GIT_CONFIG_GLOBAL` and
gives a single scalar precedence to `push.default`). **Closed further by #304/#305**: this hook
now also reads a SYSTEM class, and follows `include`/`includeIf` directives inside any file it
reads. The system class is read FIRST (before the global and repo-local candidates):
`$GIT_CONFIG_SYSTEM` (unioned with, never replacing, the static candidates — the same over-block
stance #290 already took for `$GIT_CONFIG_GLOBAL`), `/etc/gitconfig`, `/opt/homebrew/etc/gitconfig`,
`/usr/local/etc/gitconfig`, and the CommandLineTools file
(`/Library/Developer/CommandLineTools/usr/share/git-core/gitconfig`) — all skipped together when
`$GIT_CONFIG_NOSYSTEM` holds a canonical true value (`1`/`true`/`yes`/`on`, case-insensitively; a
non-canonical value such as `2` does NOT disable the read, a documented over-block). The CLT file
sits inside that same NOSYSTEM guard, not outside it — verified live on the maintainer's Mac that
`GIT_CONFIG_NOSYSTEM=1` drops its scope from real git's own `--show-origin --show-scope` output
too. An `include`/`includeIf` directive found inside ANY parsed file (system, global, repo-local,
a resolved `-C` target's, or another included file) is followed inline, at the point of the
directive, in git's own order; `includeIf`'s own condition is always ignored, so a conditional
include is followed unconditionally (another documented over-block); nesting is capped at depth
10 (top-level = depth 0), and a seen-list, scoped to one ancestor chain (never the whole
`resolve_repo()` call, so a sibling or unrelated top-level candidate can still legitimately re-read
an identical path), stops a self- or mutual-include cycle. Since that same ancestor-only scope lets
a repeated sibling include re-expand every time, a config tree that names the same child file more
than once per level can FAN OUT to an exponential number of follow operations as nesting deepens.
Four independent, depth-1-or-deeper-only caps bound the resulting work, all shared for the whole
`resolve_repo()` call and never reset per file: `CFG_INCLUDE_MAX_FOLLOWS` (64) bounds the TOTAL
number of follow operations, regardless of fan-out shape; `CFG_INCLUDE_MAX_LINES` (2048) separately
bounds the TOTAL lines read across every followed file combined — a follow-count cap alone does not
bound total work, since a handful of follows of one large file can still cost as many lines of
parsing as the file is long; `CFG_INCLUDE_MAX_LINE_CHARS` (512) caps a single line's own length
(BYTES — the hook runs in the C locale, so a multi-byte character such as U+3000 or NBSP counts as
several), checked before comment-strip or trim ever run on it, so a line past this cap never
reaches `cfg_trim()`'s own pattern matching, which is not uniformly fast for a long line or
whitespace run; and `CFG_INCLUDE_MAX_CHARS` (65536) separately bounds the TOTAL bytes charged
across every followed line combined, closing a shape the line-count cap alone cannot (many lines
each just under the line-length cap). Critically, a follow is only ever attempted while the
line-count AND character budgets are both still positive, not just the follow-count one: once
either runs out, no further include is opened at all, not even to test whether it exists — without
that gate, a follow still within its own count budget would still open its target and read that
file's own first line in full, once per remaining follow, even after the line-count or character
budget had already been exhausted elsewhere. The one line this cannot prevent is whichever SINGLE
line, in whichever file already happens to be open, drives the line-count or character budget past
zero: that one line is read in full (a read loop takes a whole line at a time) before the check
that follows it can break. Every depth-0 top-level candidate is still always read in full, with
none of these four INCLUDE-only caps of its own, so none of them can ever mask a pre-#304/#305
route WITHIN ONE RESOLUTION. That single-line `read` residual — one line, in whichever file already
happens to be open, read once per `resolve_repo()` call, whether it drives an included file's
budget past zero (depth >= 1) or is simply a depth-0 file's own pathologically long line — is
UNCHANGED by #435: the `read` itself always happens before any check on that line's own length can
run (the read loop's own builtin redirect takes a whole line at a time), at any depth. Since #435,
a depth-0 candidate's own single-line LENGTH is instead capped AFTER that read
(`CFG_TOPLEVEL_MAX_LINE_CHARS`, checked before comment-strip or trim ever run on the line just
read, the same reason the included-line length cap exists): a config line over that cap now denies
outright (a new, fixed reason) instead of ever reaching the same slow TRIM pattern-matching an
over-length INCLUDED line is already capped away from. So #435 removes only the depth-0 counterpart
of that slow-trim cost, not the read-once cost, which remains a fixed, bounded residual at every
depth; a depth-0 file's own LINE COUNT is still never capped either, and neither is the number of
`resolve_repo()` calls one command can trigger (since #269, once for the session checkout and once
more for every push segment whose own `-C` value resolves a checkout of its own, so a command
naming enough resolved `-C` targets, each carrying its own at-cap-but-legal include content or its
own large top-level file, multiplies this same bounded per-resolution work across resolutions).
#435 closes THAT line-count residual a different way: a whole-hook analysis deadline
(`PUSH_ANALYSIS_BUDGET_SECS`,
5 whole seconds) sampled from the moment the hook starts, checked as the first statement of every
loop whose trip count grows with the command or a config file's own content — including the
per-line read loop that parses EVERY candidate, at every depth, across every `resolve_repo()` call
in the whole invocation — so a many-line depth-0 file, or enough multiplied `-C` resolutions, now
denies with a fixed reason well before it can cross Claude Code's own 10-second hook timeout,
instead of silently degrading into it. See `hooks/push-guard.sh`'s own "Analysis deadline (#435)"
header section for the exact sampling rule, the worst-case wall-clock bound, and the residual this
deadline still cannot reach (the unsampled pre-tokenizer prefix, bounded by the command-size cap
described next; one single config line's own `read`; and the Codex CLI's own hook timeout, which is
UNVERIFIED here). Since #517 a Bash command longer than `PUSH_CMD_MAX_BYTES` bytes (131072 since #556,
counted in the C locale so multibyte text is not undercounted) that gets past the git fast path and plan
mode denies before the tokenizer runs, with a line of its own that names the limit and carries `(blocked:
command over the size cap)` (the deadline's line carries `(blocked: command too large to analyse)`), because
a hook that times out gives no deny at all; the remedy is to split the call or write large content with
the Write tool. The carriage-return strip runs inside the awk scan, where a long run of carriage returns stays
cheap. Since #556 that scan reads the command and then each run of lines a trailing backslash continues, joined
into one line, so the cap is sized for up to twice the command, and a push split by a continuation
(`git push origin \<LF>main`) is seen whole.
**Since #763**, a command that as a whole only writes literal text gets no opinion even when that text spells
a push. It is one of two shapes, starting at the command's first character. The first is one heredoc with a
quoted plain-word delimiter whose first line equal to that word is the last line: `cat <<'W'`,
`cat > FILE <<'W'`, `cat <<'W' > FILE` (both also with `>>`), `tee FILE <<'W'` or `tee -a FILE <<'W'`, with
nothing else on the opener line. The second is one line of `echo`, `printf` or `printf '%s\n'` with a single
quoted literal that does not start with `-` (a double-quoted one holds no `$` and no backtick), optionally
followed by `> FILE` or `>> FILE`. `FILE` is an unquoted path with no component starting with a dot, ending in
`.md`, `.markdown`, `.txt` or `.log`. A carriage return anywhere cancels the exemption, and so does a tab or
other control character in the words around the delimiter or the literal. The shapes are
matched by position before the scan runs and anything else is scanned as before, so a heredoc piped to a
shell, a second command in the same call and a write into a script are still judged; the size cap above
applies first. `agent-boundary` has no such exemption. The over-blocks that remain and the gap a written file
leaves are in the two lists below. A
deny whose route came from a system file names the source `your system git config`; one from an
included file appends ` (via include)` to whichever source label already applies, exactly once no
matter how deep the nesting goes. The residual — a system config at a path not on this
static list (another git build's prefix, Xcode.app's own copy, a Git-for-Windows path), an include
form this hook cannot resolve (`%(prefix)/…`, `~user/…`, beyond the depth cap, a path already
parsed, or beyond any of the four follow/line/character/length caps above), and `config.worktree`
— is in "Known gaps" below (since #439, a command-line `-c`/`--config-env` option
and the env-injected `GIT_CONFIG_COUNT`/`GIT_CONFIG_KEY_<n>`/`GIT_CONFIG_VALUE_<n>`/
`GIT_CONFIG_PARAMETERS`/`GIT_CONFIG_GLOBAL`/`GIT_CONFIG_SYSTEM` forms, and since #448 an inline
`HOME=`/`XDG_CONFIG_HOME=` relocation, are no longer residual — see the sentences above). The
union is deliberately
over-broad rather than modelling git's own remote-selection precedence: a bare push checks EVERY
configured remote's push
route (not only the one git would actually pick) union the `push.default` route, and
`push.default = matching` or a wildcard (`*`) configured destination both deny unconditionally,
the same reasoning as `--all`/`--mirror`; these and the other config over-blocks are in "Known over-blocks"
below. A segment carrying an explicit refspec
(including the harness's own `git push
-u origin "claude/<n>-<slug>"`) never consults config at all. Pinned by fixture in
`dev/hook-tests.sh`, including the same never-executes-anything guarantee and a
byte-identical-file-listing fixture proving this hook only reads the filesystem, never writes to
it — extended to the config-read route specifically. Composition with the deny-outranks-allow mechanism
`hooks/agent-boundary.sh`'s live-probe record establishes below was **not** separately
re-measured for this third hook — it uses the identical mechanism, but only two hooks were ever
replayed together live. Since #435, this hook also denies (a fixed reason, distinct from every deny
above) a command whose own analysis cannot finish inside a 5-second budget sampled from hook start, or a push that reads a
git config file with a depth-0 line too long to analyse safely — see the residual paragraph above
for the mechanism and its own remaining limits.

**The fourth hook, `hooks/claude-dir-guard.sh` (#327; apply_patch, `.codex`, and a Bash
apply_patch-shim route added #407), denies an implementer or verifier subagent's `Edit`, `Write`,
`apply_patch`, or apply_patch-shaped `Bash` call whose target path carries a `.claude` or `.codex`
path segment.** It closes #323's LESSONS.md dispatch guard's own documented blind spot: that guard
is orchestrator prose that detects a subagent's `.claude/LESSONS.md` change only after the
dispatch returns, and has no baseline at all to compare against while the file exists untracked.
This hook instead denies the `Edit`/`Write`/`apply_patch` itself, mechanically, before it can land
— tracked or not. It was measured live matching `Edit|Write` exactly (below); #407 widened its
matcher to `Bash|Edit|Write|apply_patch` for two reasons: Codex's own `apply_patch` tool call
carries no `file_path` at all (ADR 0002 amendment, P4), and Codex separately puts an
`apply_patch`/`applypatch` shim on the shell PATH, so a shell-issued `apply_patch <<'EOF' … EOF`
heredoc can reach this hook as an ordinary `Bash` call instead — an S0 spike (ADR 0002 "Amendment
2026-09-26 (2)", #412, Q7) captured exactly that shape writing `.claude/settings.local.json` inside
the Codex sandbox. It reuses `hooks/agent-boundary.sh`'s identical `agent_type` role vocabulary
(both spellings, per role) — a role the `if` field cannot see, so this handler also carries no
`if` key, for a widened reason since #407: the `if` field also cannot parse `apply_patch`'s own
patch-header grammar or distinguish a Bash command's own command word from an argument. Its
classifier is a pure string decision with **no filesystem access at all**, strictly less than
`hooks/push-guard.sh` above (the apply_patch and Bash-shim routes read the stdin JSON's own `cwd`
field to resolve a relative header path, but never open, stat, or list anything): it denies (exit
2, one stderr line naming the role, the tool, and the blocked path, empty stdout) when a target
path carries any path segment equal to `.claude` or `.codex` case-insensitively — nested, a
relative path's own first segment, or the path's final segment, and whether spelled with a forward
slash, a Windows drive-letter prefix, or a backslash (normalised to a forward slash first) — and
denies, fail-closed, when the path cannot be classified as absolute (`/…` or `[A-Za-z]:/…`), or when an apply_patch (or apply_patch-shaped Bash) command cannot be
parsed at all (an absent command, an unrecognised `*** ` marker, an empty header path, or zero
headers found), or (#457) when its own analysis cannot finish inside a 5-second budget sampled
from hook start, or when a text-size cap trips (a fixed "too large to analyse" reason, implementer
and verifier only). The caps exist because bash 3.2's text substitutions on a long or match-dense
line, and a very large whole-text split, cannot be sampled against the budget: a Bash call that
passes the hook's pre-filter (its payload names `apply_patch` or `applypatch`,
or holds `Begin Patch`, or holds `"Edit"` or `"Write"` as a whole JSON
string, or carries a backslash before an `n` as the JSON payload escapes it (#556: a backslash-newline continuation,
and equally the literal text `\\n`); any other Bash call is never analysed, whatever
its permission mode or cwd) and has any physical line, or any run of lines a trailing backslash joins, longer
than `CDG_LINE_MAX_BYTES` bytes denies; a native `apply_patch` call denies
for a line over that cap only when the line holds a CR or a `*** ` patch-grammar marker (an ordinary
long content line is not capped there); either route denies a whole text longer than
`CDG_TEXT_MAX_BYTES`; and a single path (an `Edit`/`Write` `file_path`, or a patch header path joined
to `cwd`) or the stdin `cwd` field longer than `CDG_LINE_MAX_BYTES` denies. Every cap counts bytes, not characters. Many ordinary lines are
bounded by the deadline instead of by size, so a command or patch made of ordinary-length lines is
not capped by length short of `CDG_TEXT_MAX_BYTES`. The remedies are all to send less per call:
break the over-long line, split a large patch into smaller patches, or use Codex's native
`apply_patch` tool for a patch with a long content line; a legitimately large shell-issued patch
(many ordinary lines, each costing a forked `trim`) can also approach the 5-second budget on a
loaded host under bash 3.2 and deny fail-closed, and the same remedies apply. See the hook's own
"Analysis deadline (#457)" and "Size caps (#457)" header sections for the mechanism, the two test-only knobs, and the residuals); a case that matches more than one class resolves to the most specific message. For
a plain Bash call, whenever `apply_patch`/`applypatch` (bare, or a path-qualified spelling such as
`./apply_patch`, matched by basename) resolves as the command word of any `;`/`&`/`|`/`(`/`)`/`{`/
`}`/backtick-delimited segment of a line or (since #556) of a run of lines a trailing backslash joins —
skipping a leading redirect's own target/source and a bare-digits file-descriptor token immediately before one (a `>>`/`<>` run counts as one redirect, and an fd
duplication such as `>&2` or `2>&1` keeps its `&`), so a LEADING redirect cannot hide the command word
either (`< x.patch apply_patch`, `2>/dev/null apply_patch < x`) — a belt-and-braces check runs
FIRST and UNCONDITIONALLY, before any structured parse: if a physical line of the command text, or a joined run, carries a
`*** ` marker and also mentions `.claude`/`.codex` (case-insensitive, with the leading dot), it denies
immediately, regardless of whether the text also happens to contain a genuine `*** Begin Patch` line
elsewhere (this is what defeats a decoy built to slip a `.claude` header past the structured parse — an
ANSI-C-quoted (`$'…'`) line whose own `\n`s are literal backslash-n bytes rather than real line breaks, or
a Unicode-whitespace-hidden header sitting next to a genuinely benign one; both still sit on a marker
line). A mention on a line with no marker is not looked at: a `.gitignore` patch whose body line adds
`+.claude/settings.local.json` gets no opinion from this check, and so does `cd .claude` before the shim
(`agent-boundary` denies that one, see "Known gaps" below). Only when that check finds no such mention does
the command fall through to: a genuine, exactly-matched, fully-trimmed `*** Begin Patch` line (which
triggers the same structured parse as the apply_patch tool route), or — command word present but no such
line — a fail-closed "no inline patch text" deny (the hook cannot verify what it writes when the patch
itself is invisible, e.g. `apply_patch < x.patch`). Since #556 a shim name split by a
backslash-newline (`apply_\<LF>patch < x.patch`) resolves through the joined run, while the inline-patch parse
still reads the lines as written. The hook does not check where the shim reads its patch
from: an exact `*** Begin Patch` line anywhere in the call lets the structured parse vouch for the call, so
a shim that reads another file next to an unrelated inline patch is a known gap (#577, "Known gaps" below).
The command-word walk strips quote characters (`'`/`"`) from each token
before matching or resolving it, rather than tracking which quote ENCLOSES which span, so a quoted value
that contains a segment-break character plus whitespace (`X='a;b c' apply_patch < x.patch`) cuts a segment
inside the quote and is a known gap ("Known gaps" below) — the same
tripwire-not-sandbox trade-off every scan in this directory makes. A shim name split by quote or backslash
characters is resolved only when the call gets past the pre-filter (its payload names the shim plainly or holds
`Begin Patch`) and the walk can undo the split, and it strips quote characters but not backslashes: so
`apply_"patch" < x.patch` alone and `apply\_patch < x.patch` go unseen, while `echo apply_patch; apply_"patch"
< x.patch` still denies. A shim behind a prefix option's separate value (`nice -n 5 apply_patch < x.patch`) and a
quoted or escaped space before the shim (`X='a b' apply_patch < x.patch`) go unseen too: known gaps since #577
("Known gaps" below), like the other residuals (a variable-built name, a
runtime-expansion word in front of the shim (`$X apply_patch < x.patch`), an ANSI-C-quoted spelling, an indirect
`eval` argument, a command behind the zsh `-` modifier or a `repeat` count containing whitespace, an unrecognised launcher), which are in the two lists below.
This lack of enclosing-quote tracking can also over-block (a commit message or
`echo` that merely mentions the shim between backticks or right after a segment-break character, or a
segment whose first word is a QUOTED shim name; see "Known over-blocks" below), on Claude Code as readily
as on Codex. A quoted mention that follows ordinary words
(`git commit -m "the
apply_patch shim"`) gets no opinion. `apply_patch`/`applypatch` appearing only as an ordinary argument
(`rg apply_patch hooks/`) still gets no opinion. Every other case — the main session (no `agent_type`), another
agent, `permission_mode: "plan"`, a tool other than `Edit`/`Write`/`apply_patch`/`Bash`, malformed
stdin, an absent or empty `file_path`/command, an ordinary Bash call that neither carries an inline
patch nor invokes the shim as its command word, and is small enough to
analyse inside the budget and the size caps (#457), or an ordinary absolute path outside any
`.claude`/`.codex` segment — is "no opinion" (exit 0, empty stdout, empty stderr), including two
release-blocker controls: the orchestrator's own main-session `.claude/LESSONS.md` append still
works, and so does the verifier's own transient mutation-probe `Edit` of a tracked source file.
Pinned by fixture cases in `dev/hook-tests.sh` (prefixes `cdg-`, `cdg-patch-`, `cdg-codexseg-`,
`cdg-bash-`, `cdg-pc-`, `cdg-dbq-`, `cdg-dl-`, `cdgfast-`, and `cdgmark-`): the same booby-trapped-`PATH` idiom (widened here to
`git`/`gh`/`rm`/`dirname`/`tr`/`awk`/`grep`/`sed`, since this hook uses none of them) proves it
executes none of them, and a byte-identical fixture-tree listing proves the `Edit`/`Write` route
writes nothing to the filesystem — this hook also never *reads* the filesystem at all, true by
construction (it opens no path), not something either fixture demonstrates — backed by a
mutation-proof table (the `Edit`/`Write` route) and a registry of `dev/mutants/hook-tests.json`
records re-run by `dev/mutant-driver.sh` (the apply_patch, `.codex`, and Bash-shim routes). A
future Claude Code or Codex that ever sends a relative `file_path`/header path with no `cwd` to
resolve against would deny every implementer/verifier call on that route, with the unclassifiable
message's own distinct wording naming the path so the cause is visible in the first blocked call —
mass-deny risk, disclosed rather than hidden. The same fail-open properties as its siblings apply
here too: the plugin disabled, `disableAllHooks: true`, no `jq` on `PATH`, an unresolved
`${CLAUDE_PLUGIN_ROOT}`, or a Claude Code/Codex that stops sending `agent_type` all leave this hook
silent, with no prompt and no visible sign — `templates/repo-settings.json` declares no
`Edit(`/`Write(` entry at all, so this hook is the only mechanical control on this surface. A live
probe run 2026-09-17 against Claude Code **2.1.274** (macOS, a temporary logging `PreToolUse` hook
matching `Edit|Write`) measured the matcher this hook was registered with AT THE TIME (`Edit|Write`,
exactly — since widened by #407) and a verifier subagent's `Edit` payload, not just an
implementer's: it carried `agent_type: "trail-blazer-flow:verifier"` (the same namespaced spelling
`hooks/agent-boundary.sh` already measures for `Bash`), so this hook's verifier-role coverage is
measured, not inferred, on `Edit` — the verifier role has no `Write` tool (`agents/verifier.md`),
so there is no verifier `Write` payload to measure — the same way `hooks/agent-boundary.sh`'s own
record already measures verifier coverage on `Bash`. The apply_patch and Bash-shim routes are NOT
separately live-probe-measured against Codex; see "On Codex" below for what #407 relied on
instead.

**The fifth hook, `hooks/planner-guard.sh` (#407), enforces the planner subagent's read-only
boundary — the whole point of P2 of the ADR 0002 amendment, which found that Codex's own
`sandbox_mode = "read-only"` does not hold: the model can still invoke `apply_patch` regardless of
what the sandbox mode claims, and P3 found that a Codex plugin's hook rules apply to every agent
regardless of its own declared tool grant, so an off-script planner is not stopped by tool
configuration alone.** Unlike every sibling hook above, this one is an ALLOWLIST, not a denylist:
an unclassifiable shell command denies (fails closed), never passes silently. It denies (exit 2,
one stderr line, empty stdout) `Edit`/`Write`/`apply_patch` outright for a recognised planner
`agent_type` (both spellings), and denies a `Bash` call unless every `;`/`|`/`||`/`&&`-separated
segment's command word is an exact member of `PLANNER_READONLY_COMMANDS` (`cat head tail ls pwd wc
grep rg nl sed git echo printf true diff cmp stat basename dirname jq cut tr`), with extra shape
constraints for three of them: `git`'s own subcommand must be one of `status diff log show
rev-parse ls-files merge-base blame` (deliberately excluding `restore`, which writes the working
tree, and `grep`: real git accepts abbreviated long options and bundled short options, so `git
grep` could be steered into `-O`/`--open-files-in-pager`, an arbitrary-pager-program option, in a
shape a per-token check cannot reliably catch — the planner already has the `rg`/`grep` TOOLS for
searching), with no later token starting `--output` or equal to `--ext-diff`; `rg` may carry no
`--pre*`/`--hostname-bin*` argument (the latter also runs an arbitrary program, to resolve a
hyperlink's hostname); and `sed` is accepted only as the exact shape `sed -n '<N|$>[,<N|$>]p'
[files]` — an in-place flag, a `w` command, or any other `-`-leading argument after the range all
deny. The lexer is a copy of `hooks/git-c-guard.sh`'s own awk
state machine, with `;`/a single `|`/`||`/`&&` turned into segment breaks instead of outright
rejections (this hook validates each segment on its own), and a narrower reject set (`$` backtick
`\` `<` `>` `(` `)` `{` `}` `!` — a lone `&` still rejects, which also covers `|&`) — but UNLIKE
`git-c-guard.sh`, a lexer rejection here means DENY, fail-closed, never "no opinion": this hook's
whole purpose is a read-only guarantee, not a convenience shortcut. There is deliberately **no**
`permission_mode: "plan"` skip, unlike every sibling hook — `permission_mode` cannot be relied on
under Codex (P1), and a read-only role loses nothing from a denial during a genuine plan-mode
turn. An absent or empty `tool_input.command` also denies fail-closed here, unlike every sibling
hook's "no opinion": there is nothing to classify as read-only, so there is nothing to allow. Every
other case — the main session (no `agent_type`), any other agent, a tool outside `Edit`/`Write`/
`apply_patch`/`Bash`, or malformed stdin — is "no opinion". On Claude Code, this hook is a
documented no-op today: `agents/planner.md`'s own `tools:` line lists only `Read, Grep, Glob`, so
the planner is never given a tool this hook's matcher covers at all; it exists for Codex, where
tool configuration alone does not stop an off-script call (P2/P3 above). Never executes anything
other than `jq` and `awk` (the lexer) — pinned by a never-executes fixture trapping
`git`/`gh`/`rm`/`touch` specifically (not the wider `awk`/`grep`/`sed`/`tr`/`dirname` set the
`Edit`/`Write`/`apply_patch`-only hooks trap, since this hook's own lexer legitimately uses `awk`).
Being an allowlist with no carve-outs, it over-blocks every command it cannot classify, and an allowlisted
`git` read can still run a program the repo's own git config declares; both are in the two lists below.

**Hook canary (#407).** `gh --version` is denied for the implementer, verifier, and planner roles
(through `hooks/agent-boundary.sh` and `hooks/planner-guard.sh` respectively), and gets no opinion
in the main session, across every hook that could plausibly see it. It is harmless if it ever runs
(it only prints a version string), so denying it costs nothing; a denial for one of these roles is
a live signal that the hooks are loaded, trusted by the host (Claude Code or Codex), and actually
firing for that session — the opposite of every fail-open class this document catalogues, which
degrade silently. It is documented here and pinned by `dev/hook-tests.sh` fixtures (prefix
`canary-`). On Codex the skills run it as a pre-dispatch self-test before every agent spawn — see
[`codex.md`](codex.md)'s "Running the skills on Codex" — with no gate assertion coupling the
skill text to the fixtures (a review-level convention, per CLAUDE.md's machine-parsed-artifacts
rule).

**On Codex (ADR 0002 amendment).** `hooks/git-c-guard.sh`'s `if` gate is dropped entirely under
Codex, leaving that hook inert there — worktree-parallel mode is off on Codex regardless.
`hooks/agent-boundary.sh` and `hooks/push-guard.sh` work as written: neither relies on an `if` gate,
and both read the same documented stdin fields a Codex payload also carries (on Codex,
`hooks/push-guard.sh` additionally reads the tail of the rollout file the payload's
`transcript_path` names, since #494 — see its entry above). Codex's
`apply_patch` tool call (and the shell-issued heredoc/shim form it can also take) is covered by
`hooks/claude-dir-guard.sh`'s own routes above; for the planner role specifically, it is ALSO
covered by `hooks/planner-guard.sh`'s own denial of every non-allowlisted `Bash` command (a
multi-line `apply_patch <<'EOF' … EOF` heredoc denies there via the lexer's own NR>1 rejection,
independent of which tool_name Codex ultimately reports it as).

**Known gaps and known over-blocks.** The hooks above are a tripwire against an off-script subagent, not a
sandbox against a determined adversary (the same framing this document already uses for the body-hash grant
pattern): they read the command text and never run it, so they miss some spellings of what they guard (the
gaps) and refuse some harmless commands (the over-blocks). The two lists below are the one place
those classes are catalogued for `agent-boundary`, `push-guard` and `claude-dir-guard`, whose headers state
their contract and rules, not their failures; `planner-guard`'s header keeps its own catalogue of
over-blocking and under-blocking classes, and its rows below summarise it.
Each row is one class, with example commands measured against the real hook script: fed as a `PreToolUse`
JSON payload from a fixture checkout on `feature/x` whose default branch is `main`, with a neutral `HOME`
(and a hand-built fixture config or Codex rollout where the class says so). In an example, `<LF>` stands for
one newline. A role is the `agent_type` the hook governs; "every session" means the main session too; a row
that names several hooks gives its examples in the same order. The Issue column names the issue that
describes the class or the rule it belongs to, and `—` means neither. The fail-open conditions are not rows,
because no command triggers them: the plugin disabled, `disableAllHooks`, no `jq` or a missing `agent_type`
(stated in each hook's paragraph above), and the 10-second hook timeout. Nor is a command whose analysis
outlasts the 5-second budget of `push-guard` or `claude-dir-guard` a row: it denies, whatever its text.

**Known gaps.** Commands a hook gives no opinion on (exit 0, empty stdout, empty stderr) although they do what
that hook exists to stop.

| Hooks (role/session) | Class | Example (exit 0) | Issue |
|---|---|---|---|
| `agent-boundary` (implementer), `push-guard` (every session), `claude-dir-guard` (implementer) | An append assignment before the command: `NAME+=value` is not read as an assignment, so it is taken for the command word | `A+=1 gh pr merge 5`; `A+=1 git push origin main`; `A+=1 apply_patch < x.patch` | #555 |
| `agent-boundary` (implementer, verifier), `push-guard` (every session) | A guarded word split by the continuation itself: the raw-input fast path looks for the literal `git`, `gh` or `claude` (and, for `agent-boundary`, `glab`, `forge` or a deploy word) before the scan joins the lines, so the call exits unseen when nothing else in the payload names one | `g\<LF>h pr merge 5` (`agent-boundary`, a bare `implementer` agent type and a payload naming none of git, gh, glab, forge, claude or a deploy word). `gi\<LF>t push origin main` (`push-guard`) | #556 |
| `agent-boundary` (implementer, verifier), `push-guard` (every session), `claude-dir-guard` (implementer) | zsh's short `if [[ cond ]] cmd` form, with no `; then`: the word after the closing `]]` is not read as a command word (the `; then` and `&&` forms are denied, and `claude-dir-guard` still denies an inline patch behind the form whose header names `.claude`) | `if [[ -n x ]] gh pr merge 5` (`agent-boundary`). `if [[ -n x ]] git push origin main` (`push-guard`). `if [[ -n x ]] apply_patch < x.patch` (`claude-dir-guard`) | #573 |
| `agent-boundary` (implementer, verifier), `push-guard` (every session), `claude-dir-guard` (implementer) | A command behind text the segmenter cuts apart: a break character (`;` `&` `\|` `(` `)` `{` `}` or a backtick) inside a quoted, dollar-quoted or backslash-escaped span, a command substitution inside a quoted value or glued to a word, a mixed-quote or escaped-quote assignment value, or a quote left open at a line end. The scan is quote-blind and cuts at every break character, so the command word sits in a segment that starts with junk. A push alias behind a command substitution in git's option slot is in this class, and so is a push behind a backtick glued to other text in that slot (a `$(` or `${` substitution, or a backtick that starts a word or follows a double quote, in front of `push` itself is denied, see "Known over-blocks") | `X="a;b c" gh pr merge 5`; `X="a<LF>b" gh pr merge 5`; `X="a'"'b c' gh pr merge 5`; `exec -a "x<LF>y" gh pr merge 5` (`agent-boundary`). `X="a;b c" git push origin main`; `X="a<LF>$(true<LF>)b" git push origin main`; `X="a'"'b c' git push origin main`; `git -C "$(pwd)" zqp origin main`, with `alias.zqp = push`; `` git -C ~/`pwd` push origin main `` (`push-guard`). `X='a;b c' apply_patch < x.patch` (`claude-dir-guard`) | #572, #557 |
| `claude-dir-guard` (implementer) | A path-qualified prefix word is not recognised as a prefix word (a bare `env apply_patch < x.patch` is denied) | `/usr/bin/env apply_patch < x.patch`; `/usr/bin/nice apply_patch < x.patch` | #562 |
| `claude-dir-guard` (implementer), `agent-boundary` (implementer), `push-guard` (every session) | An ANSI-C-quoted command word, which the walk takes for a word of its own, never the name it spells, so the name never resolves | `$'apply_patch' < x.patch`; `apply_$'patch' < x.patch` (`claude-dir-guard`). `$'gh' pr merge 5` (`agent-boundary`). `$'git' push origin main` (`push-guard`) | #563, #574 |
| `agent-boundary` (implementer, verifier), `push-guard` (every session), `claude-dir-guard` (implementer) | A runtime-expansion word that the walk takes for the command word or (`push-guard`) for git's subcommand, including a quoted push alias (`git $'zqp' origin main`, with `alias.zqp = push`): it may expand to nothing, but the command behind it is never seen. A dash-led expansion word and an assignment (`X=$Y`) are still skipped, so the command behind them is still judged. `push-guard` no longer catches a push behind such a word in any session; branch protection on the default branch is the backstop | `$X gh pr merge 5` (`agent-boundary`). `$X git push origin main` (`push-guard`). `$X apply_patch < x.patch` (`claude-dir-guard`) | #574 |
| `agent-boundary` (implementer, verifier), `push-guard` (every session), `claude-dir-guard` (implementer) | The separate value of an `env` option, an attached `env -S` string, or a quoted or escaped option or assignment after a prefix word: `env` is a prefix word like any other, so the word after any of its options is taken for the command word (after `-u NAME` or `-C DIR` that is the value, and the real command behind it is never seen; an attached `-S'…'` string hides its command), and a quote-bearing token after a prefix word is not read as an option or an assignment either. A command right after a value-less option (`env -i git push origin main`) is still judged. `push-guard` no longer catches `env -C /tmp git push origin main` or `bash -c "X=1 git push origin main"` in any session; branch protection on the default branch is the backstop. A plain assignment (`env X=1 git push origin main`) and a quote-split assignment (`X="a b" git push origin main`) are still judged | `env -u X gh pr merge 5` (`agent-boundary`). `env -C /tmp git push origin main` (`push-guard`). `env -S'apply_patch' < x.patch` (`claude-dir-guard`) | #575, #564 |
| `agent-boundary` (implementer), `push-guard` (every session), `claude-dir-guard` (implementer) | A launcher that is not one of the recognised prefix words | `timeout 5 gh pr merge 5`; `timeout 5 git push origin main`; `timeout 5 apply_patch < x.patch` | — |
| `push-guard` (every session) | An interpreter option that takes a value but is classified as a flag (`ksh -R FILE`), so the value word becomes the command word | `ksh -R x -c 'git push origin main'` | #537 |
| `agent-boundary` (implementer, verifier), `claude-dir-guard` (implementer) | After `bash`, `sh`, `zsh`, `ksh` or `dash`, the walk takes a word that is not the command for the command word: a `+`-led option (both hooks), or the value of an option that takes one, such as `-o pipefail` (`claude-dir-guard`). The `-c` string behind it is not read, so `claude-dir-guard` no longer catches a patch file applied through such an interpreter; an inline `.claude` patch still denies | `bash +O extglob -c 'gh pr merge 5'` (`agent-boundary`). `bash -o pipefail -c 'apply_patch < x.patch'` (`claude-dir-guard`) | #576 |
| `claude-dir-guard` (implementer) | Shim calls the hook no longer judges (#577). It reads the shim as a command word, the inline patch, and a `.claude`/`.codex` mention on a line that carries a `*** ` marker, and nothing else. It no longer catches: (a) a shim that reads a file, a pipe or another input while an unrelated inline patch sits in the same call (a decoy), (b) an unquoted heredoc whose target the shell builds from a variable, (c) a prefix option's separate value before the shim, (d) a quoted or escaped space before the shim, (e) a shim name split or escaped by quote or backslash characters, or an escaped prefix word before the shim (`\apply_patch < x.patch`, `\nice apply_patch < x.patch`; a quote-split name still resolves in a call that also names the shim plainly or holds an inline patch, because the walk strips quotes; a backslash-split name never does), and (f) a `.claude` or `.codex` mention on a line with no marker. For (f), `agent-boundary` still denies `cd .claude` and `pushd .claude` before the shim for both roles (#340); it does not deny `cd .codex`, or a target built from a variable (`D=.claude; cd $D && …`), so those two have no backstop | (a) `cat >/dev/null <<'EOF'<LF>*** Begin Patch<LF>*** Add File: /repo/a.txt<LF>+hi<LF>*** End Patch<LF>EOF<LF>apply_patch < evil.patch`. (b) `D=.claude; apply_patch <<EOF<LF>*** Begin Patch<LF>*** Add File: $D/x<LF>+hi<LF>*** End Patch<LF>EOF`. (c) `nice -n 5 apply_patch < x.patch`; `env -u X apply_patch < x.patch`. (d) `X='a b' apply_patch < x.patch`. (e) `apply_"patch" < x.patch`; `apply\_patch < x.patch`. (f) `cd .codex && apply_patch <<'EOF'<LF>*** Begin Patch<LF>*** Add File: x<LF>+y<LF>*** End Patch<LF>EOF` | #577 |
| the same three | A command word or git subcommand built at run time, or an indirect `eval`: nothing is ever expanded or run | `$(echo gh) pr merge 5`; `G=gh; $G pr merge 5`; `c='gh pr merge 5'; eval "$c"` (`agent-boundary`). `$(which git) push origin main`; `git $S origin main`; `S=push; git $S origin main` (`push-guard`). `p=apply_patch; $p < x.patch` (`claude-dir-guard`) | #508 |
| `agent-boundary` (implementer, verifier), `push-guard` (every session), `claude-dir-guard` (implementer) | The zsh `-` modifier is not a prefix word, so the command behind it is never resolved (`eval`, `trap`, `noglob`, `nocorrect` and `repeat N` are prefix words). zsh runs the command behind the modifier, and Codex runs every shell command as `/bin/zsh -lc`, so on Codex it really executes. `-` stays out on purpose: a Markdown bullet such as `- git push origin main …` in a heredoc or PR body would otherwise be denied. `push-guard` does not catch a push behind it in any session; branch protection on the default branch is the backstop | `- gh pr merge 5` (`agent-boundary`). `- git push origin main` (`push-guard`). `- apply_patch < x.patch` (`claude-dir-guard`) | #403, #579, #675 |
| `agent-boundary` (implementer, verifier), `push-guard` (every session), `claude-dir-guard` (implementer) | A zsh `repeat` count containing whitespace: the count skip takes exactly one word, so the rest of the count is taken for the command word | `repeat "1 + 1" gh pr merge 5` (`agent-boundary`). `repeat "1 + 1" git push origin main` (`push-guard`). `repeat "1 + 1" apply_patch < x.patch` (`claude-dir-guard`) | #675 |
| `push-guard` (every session) | A quoted `-C` value containing a space, which also hides any later option | `git -C "../a b" push origin main` | #449 |
| `push-guard` (every session) | An expansion in the remote position, judged by its literal text | `R="origin main"; git push $R feature/x` | #517 |
| `push-guard` (every session) | A `-C` path of the `-wt-<n>` shape that names a directory with no `.git` of its own is judged only against the session (the lookup never walks upward) | `git -C ../demo-wt-3 push origin trunk`, with `../demo-wt-3` an empty directory | #269 |
| `push-guard` (every session) | A directory change the command text does not show: a command word built from a variable, a sourced file or script, a `cd` behind a quoted assignment with a space, a `cd` behind a prefix word with an option (a literal `cd ../x && git push origin trunk` is denied) | `d=cd; $d ../x && git push origin trunk`; `source ./env.sh && git push origin trunk`; `X="a b" cd ../x && git push origin trunk`; `nice -n 5 cd ../x && git push origin trunk` | #433 |
| `push-guard` (every session) | A push to an `integration/` branch that no checkout the hook reads declares: the heading has not reached the session checkout, the main checkout behind it or the resolved `-C` target (before the first declaration is merged and pulled, or on a clone that lacks it), `CLAUDE.md` cannot be read, or the heading is not a `#` heading in column 0 | `git push origin integration/v5`, with no "Integration branches" heading in any of those checkouts | #761 |
| `push-guard` (every session) | A push held in a file that the same command or a later call runs: the hook opens no such file, and the literal-text exemption (#763) lets a heredoc write a text file that a shell can still be pointed at | `echo 'git push origin main' > run.sh; sh run.sh`; `cat > steps.txt <<'EOF'<LF>git push origin main<LF>EOF`, then `sh steps.txt` in a later call | #763 |
| `push-guard` (every session) | A git alias or external command defined where the hook does not read: another checkout's config after a `cd`, a `git-<name>` executable on `PATH`, `help.autocorrect` | `cd ../other && git zqp origin main`, with `alias.zqp = push` in `../other`; `git zqp origin main`, with an executable `git-zqp`; `git pus origin main`, with `help.autocorrect = immediate` | #448 |
| `push-guard` (every session) | The #448 alias lookup judges a git segment the walk follows, and only that. It no longer catches (a) a push alias in a segment the walk loses track of (a quote-split assignment, a quoted git option, the value of a prefix or interpreter option), (b) config relocated or supplied on the command line in one segment (an exported or bare `HOME=`/`XDG_CONFIG_HOME=`, an exported `GIT_CONFIG_*` name) and used by a git command in another, (c) a config key built at run time with `$` or a backtick, and (d) an alias value split by a raw CR in the config file. `push-guard` no longer catches these in any session; branch protection on the default branch is the backstop. An alias in a segment the walk follows (`git zqp origin main`, `HOME=/x git zqp origin main`, `git -c alias.zqp=push zqp origin main`) and an inline `HOME=` on a push segment still deny | (a) `X="a b" git zqp origin main`; `nice -n 5 git zqp origin main`; `bash -O "extglob" -c 'git zqp origin main'`, with `alias.zqp = push` in the session's config. (b) `export HOME=/tmp/h; git push`, with a push route in `/tmp/h/.gitconfig`; `export GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=alias.p GIT_CONFIG_VALUE_0=push; git p origin main`. (c) `K=alias.p; git -c $K=push p origin main`. (d) `git zqp main`, with `alias.zqp = push<CR>origin` | #448, #579 |
| `push-guard` (every session) | A push route configured in a file the hook never reads: a system file off its static path list (Xcode.app's own copy, a Git-for-Windows path), an include it cannot resolve (`%(prefix)/…`, `~user/…`, nested past the depth cap of 10, or past the follow, line or character caps), `config.worktree`, a backslash-continued value | `git push` | #304, #305 |
| `push-guard` (every session) | A config section header that is not alone on its line in git's plain `[name]`/`[name "sub"]` spelling: a push route or alias key written after the header's closing bracket is not read, and a dotted or mixed `remote`, `branch` or `includeIf` header, or one with a TAB or several blanks before the quote or a `#` or `;` inside the quoted name, is not read as that section, and neither is any header after a byte-order mark at the file's start, so the keys under it are not read either (an `alias` header's blank-run, dotted, mixed and `#`/`;`-name spellings are still read). The deny on every git command that reads a header line the hook cannot split, such as a chained `[core] [user]`, is gone too | `git push`, with `[remote "origin"] push = HEAD:main` on one line; `git push origin`, with `[remote.origin]<LF>push = HEAD:main`; `git zqp origin main`, with `[alias] zqp = push` on one line | #510, #578 |
| `push-guard` (every session, Codex payload) | A Codex shell `workdir` the rollout scan does not see: the key built at run time or written with an escape, a cwd-like parameter under another name, or a call that lies before the last 1 MiB of the rollout while another call is in it | `git push origin feature/x`, with a call such as `["work" + "dir"]: "/somewhere/else"`, `"work\u0064ir": "/somewhere/else"` or `cwd: "/somewhere/else"` in the rollout, or a `workdir: "/somewhere/else"` call before the window | #494 |
| `agent-boundary` (implementer) | A `.claude` write the vocabulary does not see: a writer outside `CLAUDE_CMDLINE_WRITE_COMMANDS`, a launcher, a script file's contents, a variable-built or glob target | `sort -o .claude/x y`; `uv run python -c "open('.claude/x','w').write('x')"`; `python3 /tmp/w.py`; `d=.claude; echo hi > $d/x`; `echo hi > .cl*/x` | #340, #387 |
| `agent-boundary` (implementer), `claude-dir-guard` (implementer) | An ordinary Bash write into `.codex`: the first hook looks for `.claude` only, the second judges a Bash call only when it names the shim | `cp x .codex/y` | #407 |
| `agent-boundary` (implementer, verifier) | A deploy or cloud CLI the rule does not see: one off the list, one behind a wrapper or launcher it does not follow (the package-manager read starts only at the command word, so `npx` does not hand on to it), a `deploy`-named script behind a command prefix the scan cannot follow or behind `yarn workspace`, one built at run time, one inside a script file, or a name split by a quote or backslash when the raw payload names no fast-path word (as a Codex subagent's can, since the payload then exits before the scan), or, after `npm`, `pnpm`, `yarn` or `bun`, an option's separate value spelled like one of the package-manager subcommands that end the read (an attached value such as `--filter=add` is still read) | `firebase deploy`; `cross-env NODE_ENV=production vercel deploy`; `timeout 60 vercel deploy`; `npx npm run deploy`; `npx pnpm deploy`; `make deploy`; `yarn workspace web deploy`; `sudo -u root npm run deploy`; `V=vercel; $V deploy`; `bash deploy.sh`; `ter'raform' apply` (a Codex-shaped payload with no `.claude` in its transcript path); `pnpm --filter add exec vercel deploy`; `npm --prefix ls run deploy` | #551 |
| `agent-boundary` (implementer, verifier) | A remote target the carve-out veto does not see (#605): one set by an environment variable or a config file that points the CLI at a remote target, which the hook reads neither of, a flag spelled other than the listed long forms (a short alias, a glob) or built at run time without a `$`, a backtick or a `{`, and a package script named for the CLI behind the bare `pnpm <cli>` or `yarn <cli>` form, whose body is never read | `supabase db reset --linke?`; `wrangler dev -r`; `helm template ./chart --dry-run=server`; `pnpm supabase start`, with a `supabase` script set to something else | #605 |
| `agent-boundary` (implementer, verifier) | A package script whose name neither contains `deploy` nor is a listed CLI's name: its body is never read, whatever it runs | `npm run ship`, with `ship` set to `vercel deploy --prod`; `pnpm release`, with `release` set to `npm run ship` | #551 |
| `claude-dir-guard` (implementer) | A path whose `.claude` segment sits behind a symlink: the hook opens no path, so it sees only the spelled segments | Edit `file_path` `/repo/link/settings.json`, with `link` a symlink to a `.claude` directory | #327 |
| `claude-dir-guard` (implementer) | A write tool outside `GUARDED_TOOLS` and the hook's matcher | `MultiEdit` `file_path` `/repo/.claude/settings.json` | #327 |
| `planner-guard` (planner) | An allowlisted git read whose run is steered by the repo's own git config: a `diff=<driver>` textconv or external-diff driver, or a `core.fsmonitor` program | `git diff`; `git status` | #407 |

**Known over-blocks.** Commands a hook denies (exit 2, one stderr line, empty stdout) although they do not do
what that hook exists to stop. The usual remedy is to write file content through the Write/Edit tools instead
of a Bash heredoc, to split a command into separate calls, to drop the quoting or wrapper that trips the
scan, or, for `push-guard` and `agent-boundary`, to run the command from a terminal outside the session.

| Hooks (role/session) | Class | Example (exit 2) | Issue |
|---|---|---|---|
| `agent-boundary` (implementer), `push-guard` (every session), `claude-dir-guard` (implementer) | A line of a multi-line command is judged as a command, so a heredoc body that only holds one is denied: a line starting with `git`/`gh`, a shell keyword before it, a case variant (`push-guard` takes a whole-command literal write out first, #763, so it judges such a line only outside those shapes, as with the suffixless `f` here) | `cat > f <<'EOF'<LF>git push<LF>EOF`; `cat > f <<'EOF'<LF>then gh pr merge 5<LF>EOF`; `cat > f <<'EOF'<LF>Git push notes<LF>EOF` (`agent-boundary`). `cat > f <<'EOF'<LF>git push origin main<LF>EOF` (`push-guard`). `cat > f <<'EOF'<LF>apply_patch is the shim<LF>EOF` (`claude-dir-guard`) | #398 |
| the same three | Quoted prose after a segment break: the scan is quote-blind, so the word after a `;` inside quotes is a command word | `echo "a; git push"`; `echo "a; Git push"` (`agent-boundary`). `git commit -m "a; git push origin main"` (`push-guard`). ``git commit -m "See `apply_patch` docs"``; `git commit -m "fix; apply_patch now works"` (`claude-dir-guard`) | #398 |
| `push-guard` (every session) | Text that is only written or stored, in a shape outside the literal-text exemption: an unquoted delimiter, `<<-`, a second command in the call, a target with another suffix or under a dot directory, a quoted or `$`-built path, a multi-line `echo`, several `printf` arguments, and `git commit -m` text (`git commit -F <file>` reads the message from a file) | `cat > notes.md <<EOF<LF>git push origin main<LF>EOF`; `cat > notes.md <<-'EOF'<LF>git push origin main<LF>EOF`; `cat > notes.md <<'EOF'<LF>git push origin main<LF>EOF<LF>wc -l notes.md`; `cat > notes.sh <<'EOF'<LF>git push origin main<LF>EOF`; `cat > .github/notes.md <<'EOF'<LF>git push origin main<LF>EOF`; `cat > "notes.md" <<'EOF'<LF>git push origin main<LF>EOF`; `cat > "$DIR/notes.md" <<'EOF'<LF>git push origin main<LF>EOF`; `echo 'a<LF>git push origin main'`; `printf '%s %s\n' 'a; git push origin main' 'b'`; `git commit -m 'a; git push origin main'` | #763 |
| `agent-boundary` (implementer, verifier), `push-guard` (every session), `claude-dir-guard` (implementer) | A run of lines a trailing backslash joins is judged once more as one line, quote-blind, heredoc-blind and without counting backslash parity (an escaped backslash joins too), so heredoc or quoted text whose continued lines spell a guarded command denies; every line is still judged on its own too | `cat > f <<'EOF'<LF>X=a\<LF>b gh pr merge 5<LF>EOF` (`agent-boundary`). `cat > deploy.sh <<'EOF'<LF>git push origin \<LF>  main<LF>EOF` (`push-guard`). `cat > f <<'EOF'<LF>apply_\<LF>patch < x.patch<LF>EOF` (`claude-dir-guard`) | #556 |
| `agent-boundary` (implementer) | The command word is case-folded, so a distinct program named `GIT`, `GH`, `GLAB` or `CP` on a case-sensitive filesystem is denied | `GIT status`; `CP x .claude/y` | #398 |
| `agent-boundary` (implementer) | A `.claude` segment in a write position, however harmless: quoted prose, a copy out of `.claude`, a `cd` into it, an input redirect from it | `echo "tip: append with >> .claude/LESSONS.md"`; `cp .claude/settings.json /tmp/s.bak`; `cd .claude`; `tee /tmp/x < .claude/x` | #340 |
| `agent-boundary` (implementer) | A vocabulary command word that shares a call with any `.claude` mention, even a read | `python3 -c "json.load(open('.claude/settings.json'))"`; `cat .claude/x && python3 -m pytest`; `awk 'NR<5' .claude/x` | #387 |
| `agent-boundary` (implementer, verifier), `push-guard` (every session) | A command prefix the scan cannot follow: the rest of the segment is scanned for the guarded word | `MSG="fix the gh flow" ./run.sh` (implementer); `GIT_PAGER="less -R" git log` (verifier). `X="a b" git push origin feature/x` | #505, #449 |
| `agent-boundary` (verifier), `push-guard` (every session) | A dash option of `nice`, `sudo`, `stdbuf`, `exec`, `xargs` or `time` followed by a word: its separate value is not skipped, so the rest of the segment is scanned | `nice -n 5 git status`; `nice -n 5 git push origin feature/x` | #518 |
| `push-guard` (every session) | A quoted value of an interpreter option, or an option the walk cannot classify, makes it scan the `-c` string (the unquoted `bash -O extglob -c 'git push origin feature/x'` is no opinion) | `bash -O "extglob" -c 'git push origin feature/x'` | #569, #537 |
| `agent-boundary` (implementer, verifier) | A dash option of `bash`, `sh`, `zsh`, `ksh` or `dash` followed by a word reads the rest of the segment after that word, so a `-c` string that names `git`, a code-host word or a `.claude` path after its first word is denied, and so is the verifier's read-only git in a `-c` string behind a value option | `bash -c 'echo gh'`; `bash --norc script.sh gh` (implementer). `bash -o pipefail -c "time git log"` (verifier) | #576 |
| `agent-boundary` (implementer, verifier) | A forge layer script (`forge.sh` or a backend) read as a command word, or found by the scan of a segment tail or `-c` string, though nothing runs it: a syntax check, a heredoc line or a backtick span that starts with the name. A project's own script named `forge-<name>.sh` is denied too, since the name is all the hook reads | `bash -n bin/forge.sh`; `cat > notes.md <<'EOF'<LF>forge.sh issue list<LF>EOF`; ``echo "see `forge.sh issue list`"``; `bash -c 'cat bin/forge.sh'`; `bash dev/forge-release.sh` | #694 |
| `agent-boundary` (implementer, verifier) | A listed CLI outside the carve-out table, or a carved one that the veto, a prefix word, a lost tail, a `run` or `run-script` word before it (or bare `bun <cli>`) cancels; after `npm`, `pnpm`, `yarn` or `bun`, a script name that contains `deploy` anywhere, whatever the script does, and, on the word after a dash option, which the read also passes on as a possible option value, the same test plus the listed-CLI test on the word and on its path's basename, so a workspace or directory named for a listed CLI, or a listed CLI after a flag and a subcommand off the stop list, denies; a script named exactly for a listed CLI, whatever it does; a heredoc line, or quoted prose after a break character, that starts with a listed CLI; a listed word in a segment tail the scan cannot follow | `terraform plan`; `supabase --debug start`; `terraform -chdir=infra validate`; `sudo supabase status`; `supabase start && echo $?`; `supabase start; echo --prod`; `npm run supabase start`; `command -v vercel`; `npm run predeploy-check`; `npm run deploy-docs`; `npm run test:deploy`; `pnpm deploy` (pnpm's own local command); `pnpm --filter deploy-tools test`; `pnpm --filter stripe test`; `pnpm -C infra/terraform test`; `npm -g rebuild stripe`; `npm run stripe`; `bash -c "npm install stripe"`; `cat > notes.md <<'EOF'<LF>aws keys live in ~/.aws<LF>EOF`; `echo "a; aws keys"`; `echo "The fly.io app (fly deploy) is manual"` | #551, #605 |
| `push-guard` (every session) | A `$(` or `${` substitution in git's option slot, or a backtick that starts a word there or follows a double quote, on a line that names `push`: any such push, whatever its destination, and a git command that is not a push but shares the line with the word. A markdown code span that holds only git and its global options is cut the same way when its text ends in a space, a double quote or a `$` before the closing backtick, such as `` `git -C <path>` `` (the `<` and `>` read as spaces) or `` `git -C "$dir"` `` | `git -C "$(pwd)" push origin feature/x`; `git -C "$(pwd)" log --grep push`; `git -C "$(pwd)" status && git push origin feature/x`; ``echo '- `git -C <path>` selects the repository to push from'`` | #572 |
| `agent-boundary` (implementer, verifier), `push-guard` (every session) | The awk scan exits non-zero (an awk abort, a resource limit, a killed process, or a host where `awk` cannot run): the hook denies every command that reaches the scan, with the fixed line `(blocked: command scan failed)`, instead of judging only the lines the scan printed before it stopped. A call that a hook's raw-input fast path exits before the scan is unaffected | `git status`, with an `awk` on `PATH` that exits 2 (`agent-boundary` verifier; `push-guard`) | #559 |
| `push-guard` (every session) | Destination rules: a lone argument is judged as a possible destination, a destination built at run time or `refs/tags/$T` denies, `main`/`master` always deny whatever the repo's default branch is, and `--all`/`--mirror` always deny | `git push main`; `git push "$REMOTE"`; `git push origin refs/tags/$T`; `B=feature/x; git push origin HEAD:$B`; `git push origin main` in a repo whose default branch is `trunk`; `git push --all origin` | #260, #517 |
| `push-guard` (every session) | Config read as a union, not the way git picks one value: `$GIT_CONFIG_GLOBAL` alongside `~/.gitconfig`; `push.default` across files, or twice in one file | `git push`, with a route in `~/.gitconfig` while `$GIT_CONFIG_GLOBAL` names a benign file; with `push.default = upstream` in `~/.gitconfig` and `current` in the repo config; with those two values on two lines of `~/.gitconfig` (the branch's upstream is `main` in both) | #290 |
| `push-guard` (every session) | A configured route git would not take: an `includeIf` condition is ignored, `GIT_CONFIG_NOSYSTEM=2` does not disable the system read, a quoted destination holding `#` is cut there as if it were a comment, a wildcard refspec and `push.default = matching` always deny, and a bare push checks every remote's route | `git push`, with a route behind `[includeIf "gitdir:/nonexistent/"]`; a route in `/etc/gitconfig` and `GIT_CONFIG_NOSYSTEM=2`; `push = "HEAD:refs/heads/main#hotfix"`; `push = refs/heads/*:refs/heads/*`; `push.default = matching`; `[remote "other"]<LF>push = HEAD:main` | #268, #304, #305 |
| `push-guard` (every session) | An `integration/` destination in a repository that has the "Integration branches" heading anywhere in a `CLAUDE.md` it reads, a comment or a fence included, whether or not that branch is listed | `git push origin integration/scratch`, with the heading inside an HTML comment | #761 |
| `push-guard` (every session) | A repository redirect it cannot resolve: a `-C` value not of the `-wt-<n>` shape, a directory change in another segment | `git -C ../other push origin feature/x`; `( cd ../x; true ); git push origin develop` | #292, #433 |
| `push-guard` (every session) | Command-line git config on a push | `git -c core.pager=cat push origin feature/x` | #439 |
| `push-guard` (every session) | Alias lookup: a `!` alias, an alias that expands to `push`, a push-ish subsection alias, or config the hook cannot read denies every non-push git segment | `git up`, with `alias.up = !git pull`; `git status`, with `alias.status = push`; `git status`, with `[alias "x"]` and `command = push`; `HOME=/tmp git status` | #448 |
| `push-guard` (every session, Codex payload) | The workdir check denies a `workdir` that is a variable or `undefined`, any directory but the session checkout, and a foreign `workdir` in any call of the last 1 MiB of the rollout, finished or not | `git push origin feature/x`, with `workdir: dir`, `workdir: undefined`, `workdir: "/repo/sub"`, or an earlier call with `workdir: "/somewhere/else"` | #494 |
| `push-guard` (every session) | A command over 131072 bytes whose payload names git (its text, `cwd` or transcript path), whatever it does (the deny names the limit); a depth-0 config line over 2048 bytes | `cat > notes.md <<'EOF'<LF>`, then prose that mentions git, then `<LF>EOF`, 131073 bytes in all; `git push`, with a 2100-character config line | #556, #543, #517, #435 |
| `agent-boundary` (implementer, verifier) | A command over 131072 bytes, whatever it does, or over 2048 bytes when it carries a carriage return, such as a CRLF heredoc from Git Bash (the deny names the limit); a payload naming none of git, gh, glab, forge, claude or a deploy word leaves through the fast path first and gets no opinion | `cat > notes.md <<'EOF'<LF>`, then prose, then `<LF>EOF`, 131073 bytes in all; the same heredoc with CRLF line endings, 2049 bytes in all | #543, #535 |
| `claude-dir-guard` (implementer) | A Bash call that names the shim, holds `Begin Patch`, holds `"Edit"` or `"Write"` as a whole JSON string, or carries a backslash before an `n` as the JSON payload escapes it (a backslash-newline, or the literal text `\\n`), and has a line, or a run of lines a trailing backslash joins, over 2000 bytes, or a text over 1000000 bytes (counted in bytes) | `echo apply_patch` followed by 2100 characters on one line; `echo apply_patch` followed by more than 1000000 bytes of lines; `echo` followed by 2100 characters on one line, in a call whose `description` is exactly `Edit`; `echo` and three 800-character lines, each but the last ending in a backslash; `printf 'a\\nb' && echo` followed by 2100 characters | #457, #556 |
| `claude-dir-guard` (implementer) | A path it cannot classify or that merely looks like `.claude`: a relative path, a case variant, a backslash it rewrites, a checkout that lives under a `.claude` directory | Edit `file_path` `src/main.rs`; `/repo/.Claude/x`; `/repo/foo\.claude\bar`; `/repo/.claude/worktrees/w/src/a.rs` | #327 |
| `claude-dir-guard` (implementer) | An `apply_patch` call whose `cwd` is under `.codex`, or whose hunk has a context line starting `*** ` | `apply_patch` with `cwd` `…/.codex/sub` and `*** Add File: a.txt`; an `*** Update File: /repo/a.txt` hunk with the context line ` *** note` | #407 |
| `agent-boundary` (verifier) | The read-only git list is short and exact: an unlisted subcommand, or a case-variant subcommand | `git branch --show-current`; `git STATUS` | #398 |
| `planner-guard` (planner) | An allowlist with no carve-outs: any redirect, expansion or heredoc, and any read-only command off the list (`find`, `sort`, `uniq`, `awk`, `less`, `xargs`, `cd`) | `cat x 2>/dev/null`; `cat <<'EOF'<LF>x<LF>EOF`; `find . -name x`; `sort x` | #407 |

**Live-probe record (#259).** The two limits #235 shipped unresolved were closed by a probe the
maintainer ran on 2026-09-08 against Claude Code **2.1.263** (plugin 2.7.0 from the marketplace
cache), on macOS: a temporary logging `PreToolUse` hook (matcher `Bash`, appending each call's
stdin JSON to a log file) declared in `.claude/settings.local.json` alongside the plugin's own two
hooks, then one `implementer` and one `verifier` subagent each dispatched via the Agent tool to
run a single `git -C <repo> status --porcelain`. Captured stdin carried `agent_type` as the
namespaced `trail-blazer-flow:implementer` / `trail-blazer-flow:verifier` form for both roles
(alongside `agent_id`, `tool_name: "Bash"`, and `permission_mode: "auto"`) — the current Claude
Code hooks reference documents `agent_type` as present "when the session uses `--agent` or the
hook fires inside a subagent" and lists namespaced `plugin-name:agent-name` forms in its
matcher-patterns table, but had not stated the `PreToolUse` stdin spelling explicitly until this
probe. Both spellings still ship: the namespaced form is now the confirmed live value, and the
bare form is retained as insurance against a future de-namespacing, not as a hedge against an
unknown one. Replaying the implementer's captured stdin through both installed hooks,
`git-c-guard.sh` emitted `allow` (rc 0) for the identical `git -C <worktree> status --porcelain`
call and this hook exited 2 (deny); Claude Code's composed verdict was a **block** — the
implementer reported the call never ran — while the verifier's identical read-only call **ran**
(then failed on a nonexistent path, rc 128, unrelated to this hook). Scope: one Claude Code
version, one platform (macOS), one install shape (marketplace cache) — not verified across
versions, platforms, or install shapes; the Windows spot-check named under "Prerequisites" is
still open, and `dev/hook-tests.sh`'s own `git -C <worktree> push`/`commit` cases keep pinning
this hook's OWN verdict independent of that composition.

**Verdict provenance.** The kickback loop is enforced the same way as the rest of this section:
the orchestrator never edits a source, test, or doc file to resolve a verifier finding or a red
CI run itself — its only edits anywhere in this pipeline are harness bookkeeping
(`.claude/LESSONS.md`, the PR body, issue comments) — and the merge pass's hard floor requires
three artifacts to agree before any autonomous merge: the PR body carries the verifier's own
closing status line (`<!-- harness-status: stage=verifier issue=<n> outcome=pass retries=<k>
harness=<version> -->`) verbatim, checked mechanically by `bin/merge-floor.sh` (a jq `contains` over the PR body); the dispatch ledger's
`verifier` row for that issue reads `pass`; and the verifier's verdict is separately archived,
also verbatim, as an issue comment opening with `<!-- verifier-verdict -->` — posted by the
orchestrator after every verifier pass, including a CI-fix re-verification — whose second line
keys the archive to this PR's head branch (`<!-- verifier-verdict-branch: claude/<n>-<slug>
-->`). The merge pass matches the newest verdict archived **for that branch**, not the newest on
the issue, so a deliberately multi-PR issue split across several `claude/<n>-*` branches has each
slice match its own verdict instead of an earlier slice losing to whichever slice verified last.
That keyed comment's own closing status line is what the PR body's line is checked against
literally before the merge pass proceeds. A prose "verifier verdict: pass" without the PR-body
line, or a PR body with no archived comment keyed to its head branch, does not qualify —
including a PR opened before this keying existed, whose archive carries no key line and which
therefore waits for a human merge rather than being retrofitted. Since #287 (consolidating #277's
narrower original), a rejected or unparseable read of that archive comment — never a determinate
"no archive for this branch" — gets the same one bounded re-check every floor provenance read now
gets (`sleep 30`, then one more `gh issue view`, per #223's rule) before the PR is held; a read
still failing after that one retry holds the PR **not eligible** exactly as before — the retry
narrows how often a transient API blip strands an otherwise-mergeable PR, it does not relax what
the floor accepts. Honest limit: the check proves
a matching line is present in the PR body, agrees with the ledger, and agrees with a comment
independently timestamped on the issue —
not that a human witnessed the dispatch. All three artifacts are still orchestrator-written, so a
misreporting orchestrator can still fabricate them; the gain is that doing so now requires two
consistent, durably visible artifacts instead of one, raising the cost of asserting a verification
event that didn't happen rather than eliminating the possibility.

**Verdict author** (v3.7.1, from an external review). The archive comment counts only when it was
posted by the pull request's own author and its `authorAssociation` is `OWNER`, `MEMBER` or
`COLLABORATOR` (`bin/merge-floor.sh`'s `TRUSTED_ASSOCIATIONS`, the same set the discovery scripts
and `cleanup-after-merge.sh` trust). Before this, the floor matched the comment on its markers
alone, so anyone able to comment on the issue could post a matching verdict, and the PR's author
was never read. On the standard flow the implementer opens the PR and archives the verdict from one
`gh` identity in one run, so the two always agree; a comment from anyone else is ignored rather
than matched, and a newer one cannot shadow the real verdict. A PR opened by one account and
verified from another therefore holds on `fail=archive`. In `--dependabot` mode the floor requires
the PR's author to be Dependabot itself (`fail=author`).

**Branch names in shell lines** (v3.7.1). A head branch reaches a shell line in one place: the
serial train's changelog route (`skills/issue-cycle/references/serial-train.md`), which runs
`changelog-merge.sh` and `git push` with the floor's `head-branch=` value. Git allows `$`, `(`,
`;`, `|`, backticks and quotes in a ref name, so `claude/12-$(…)` was a valid branch that the
floor's old `claude/<digits>-` check accepted. The floor now applies `changelog-merge.sh`'s own
`valid_branch` rule (`claude/<digits>-` then only `[A-Za-z0-9._/-]`, no `..`, `//`, `/.`, and no
trailing `/`, `.` or `.lock`) and holds anything else on `fail=branch`, and the route pastes each
value inside single quotes and re-checks the branch before pasting. The implementer's own slugs
are lowercase alphanumerics and hyphens, so no standard-flow branch is affected.

**Approval provenance** (#174, content binding added by #192, current-label-state pre-filter added
by #229). This is the rule on GitHub; GitLab's is under "Approval on GitLab" below. The
`plan-approved` label attaches
to the *issue*, not to a specific plan comment, so a naive read of the label alone can't tell a
still-current approval from one a later revision has silently outrun — or one whose text has
since been edited in place. The single cheapest check runs first, at zero extra API cost, reading
a field on a call `find-implementation-work.sh` already makes: is `plan-approved` currently in the
issue's `labels`? Its absence (`reason: "approval-label-absent"`) means the human withdrew the
approval, or never applied it, and short-circuits everything below — no events lookup, no
plan-edit lookup, `covers_plan: false`, `binding_line: null`. Only once the label is confirmed
present does `find-implementation-work.sh` compute an
identity-timing-and-content binding, fresh every time it's asked. It reads the `labeled` events for
`plan-approved` and counts only an addition by someone trusted (#722): where the host reports the
adder's role, `OWNER`, `MEMBER` or `COLLABORATOR`; where it reports none, on GitHub only, which
itself lets only triage and above label an issue. When an uncounted addition is as new as or newer
than the newest counted one, or none counts, the approval does not cover the plan
(`reason: "approval-label-untrusted"`). Otherwise it compares the newest counted addition's
timestamp against the selected plan comment's `createdAt` — the approval **covers** the plan only when the
label's newest application is not earlier than the comment (equal timestamps count, so the
auto-approval path — which labels immediately after posting — always covers its own plan) — AND
(#192) against that same comment's REST `updated_at`: an in-place edit made *after* the approval
event un-covers the plan too (`reason: "plan-edited-after-approval"`, no `binding_line`, one
extra read-only API call made only on this otherwise-covered branch AND ONLY when gh's own
per-comment `includesCreatedEdit` on the plan comment is not exactly `false` — see
`CHANGELOG.md` (the archived v2.7.2 migration notes, #240) for the cost reduction), the implementer's gate and
the merge floor holding exactly as they do for `plan-after-approval`, with no changes of their
own; an edit made *before* approval stays covered on purpose (the approver read the edited text);
an unreadable edit-state lookup fails closed to `covers_plan: null`, an **unknown** verdict
(`reason: "plan-edit-unreadable"`), the same tri-state `approval-unreadable` already used. The
same events call (#375) also reports a `closed` event: a close at or after the newest labeling
means that approval was consumed by the close (`reason: "closed-after-approval"`,
`covers_plan: false`, handled exactly like `plan-after-approval`) at no extra API cost, and
re-approving after a reopen (removing and re-adding `plan-approved`) restores coverage. The
issue's own title and description are bound too (#750, "The issue's own text" below). When
the plan covers, the script emits a `binding_line` naming the specific plan comment and approval
timestamp; the `issue-implementer` skill revalidates this **before dispatch and again before
push**, splitting its remedy by verdict since #219: a same-run revision (or in-place edit)
landing in between and demonstrably un-covering the plan (`covers_plan: false`) makes the skill
remove `plan-approved` and return the issue to review rather than build a plan nobody approved
(`approval-label-absent` and `approval-label-untrusted` change no label);
**at the pre-push re-check only, a same-plan re-approval is accepted instead (#238)** —
`covers_plan: true` still naming the *same* plan comment, only `approved_at` moved because a human
removed and re-added `plan-approved` while the implementer worked — and the run proceeds, pasting
this run's fresh `binding_line`, never the one captured before dispatch, into the PR body; a
`covers_plan: true` verdict naming a *different* plan comment is a real change of plan, not a
re-approval, and still returns the issue to review exactly as before, with `plan-approved` removed;
an **unknown** verdict — a forge API call failed, so a same-run outage is indistinguishable from
one that revoked nothing — first gets one bounded re-check at both checkpoints (`sleep 30`, then
`find-implementation-work.sh --issue <n>` once more, #223) before the verdict is concluded; only a
verdict still unknown after that retry holds
non-destructively: no label is touched; before dispatch,
the issue is simply left undispatched for the next run to re-check; before push, the
already-staged, already-implemented tree is checkpointed (`wip: checkpoint binding-recheck`)
rather than discarded. Either way one `<!-- harness-audit -->`-marked comment records the hold —
its second line carrying the key `<!-- harness-hold: issue=<n> stage=<stage> reason=<reason>
comments=<ids> -->` (#222, the same de-dup treatment #208 gives the planner's staleness note) —
and is skipped when the issue's newest maintainer-authored hold
comment already carries the identical key, so a multi-hour outage no longer buries the issue under
one duplicate hold per scheduled cycle; the run-summary flag is never suppressed, only the comment
is, and only `OWNER`/`MEMBER`/`COLLABORATOR` comments satisfy the guard, so a forged key cannot
silence a real hold. The `approval-label-absent` hold above is deliberately unkeyed: batch
discovery already excludes any issue without `plan-approved`, so it cannot repeat across scheduled
runs, and keying it would suppress a genuine second withdrawal notice after a re-approval. An
`approval-label-untrusted` verdict changes no label either: before dispatch it posts no comment and
is only reported, every run; before push it takes the withdrawal's path, one unkeyed comment. Either
way, the issue stays queued for the next run's fresh check rather than being bounced back to the
human. One accepted consequence of the pre-push hold: a held issue keeps `plan-approved`, gains no
`impl-blocked`,
and so is reported as a `contradiction` by `issue-cycle`'s closing reconciliation (its chain
otherwise shows the implementer complete and the verifier passing) — expected, not a bug, and
`issue-cycle` treats a `contradiction` as "report with evidence, unfinished," never an escalation.
The `issue-cycle` merge pass revalidates the covered case once more, requiring that the PR body
carry one of `approval.approved_at_history[]`'s `binding_line` values verbatim before an
autonomous merge (#213 — see below for why the check now accepts more than just the freshest
`binding_line`) — the held case never reaches a PR, so the merge pass never sees it. Since #287
(consolidating #245's narrower original), an **unknown** `covers_plan` verdict at that same
merge-floor read gets the same one bounded re-check every floor provenance read now gets — the
implementer's two checkpoints already get an identical one above (`sleep 30`, then one more
`find-implementation-work.sh --issue <n>`, per #223's rule) — before the PR is held; a verdict
still unknown after that one retry holds the PR **not eligible** exactly as before — the retry
narrows how often a transient API blip strands an otherwise-mergeable PR, it does not relax what
the floor accepts. Honest limit:
like verdict
provenance above, all three checkpoints (the discovery script, the PR body, the merge pass) are
orchestrator-written and share one `gh` identity, so this raises the cost of asserting an approval
that didn't happen rather than eliminating it; the edit check itself is a **tripwire, not a
control**, for the same reason — the same `gh` identity that edits the comment can also re-approve
it (removing and re-adding `plan-approved` moves `approved_at` past the edit and re-covers it, the
audited path already documented below), and the comment's content is never hashed or otherwise
verified, only its *edit timestamp*. #240 adds a second, narrower honest limit on top of that one:
the plan-comment and every covered decision-comment lookup below are skipped entirely — no
`updated_at` read at all — when gh's own per-comment `includesCreatedEdit` reports exactly `false`.
This can only ever WIDEN the covered set on a determinate `false`; it is a tripwire, not a control,
in the same sense as the edit check itself — a `false` GitHub reports for a comment that WAS
genuinely edited would skip the lookup silently, same as any other tripwire the harness trusts
GitHub's own field for. The same binding also governs each trusted post-plan
*comment*, not just the plan (#194): `find-implementation-work.sh` marks every `trusted_post_plan`
entry `covered_by_approval: true` when the comment's `createdAt` is not later than
`approval.approved_at` and `false` when it is later — a maintainer who comments after approving is
not silently treated as having amended the approved plan; the comment is reported to the human
(`counts.post_approval_comments`, a `warn:` line) instead of becoming a binding `RESOLVED:`
decision. Since #230, the same content-edit binding #192 applies to the plan comment ALSO applies
to every decision comment workstream B marked covered: one extra read-only REST call per *covered*
comment (never an already-uncovered one, never on an already-uncovered issue, and — since #240,
see `CHANGELOG.md` (the archived v2.7.2 migration notes) — never a comment gh's own `includesCreatedEdit`
already reports as never edited) compares its own
`updated_at` against `approval.approved_at` — a covered decision comment edited in place strictly
*after* approval flips that entry to `covered_by_approval: false`,
`covered_by_approval_reason: "decision-edited-after-approval"`, and collapses the ISSUE-LEVEL
verdict to `covers_plan: false` too (the same `RESOLVED:` decision nobody actually approved, #192's
gap closed for decisions as well as the plan); an entry whose own edit state cannot be established
(an unparseable comment id, a rejected lookup, or an unreadable `updated_at`) instead collapses the
verdict to **unknown** (`covered_by_approval_reason: "decision-edit-unreadable"`), with edited
beating unreadable when an issue has both. `counts.post_approval_comments` keeps its name but
narrows: it now counts only entries whose `false` comes from postdating the label, not from their
own edit (which is counted separately, `counts.decision_edited_after_approval` /
`counts.decision_edit_unreadable`) — the same tripwire-not-a-control caveat as the plan-comment
check applies identically here (a re-approval, not a content hash, is the remedy). To
make a post-approval comment binding **before a PR exists**, remove and re-add `plan-approved` —
the same audited path #174 already documents, not a new surface (see below — since #213, this
same act also releases an already-open PR, provided the plan itself is unchanged). A comment that
arrives *while the implementer is
working* is not silently missed either (#198): the pre-push re-validation above diffs that same
fresh run's uncovered `trusted_post_plan` set against the set captured before dispatch, and any
newly-arrived entry is quoted verbatim in the PR body and the run summary — still non-binding,
still never holding the push; **on a same-plan re-approval (#238), that same re-check also
surfaces any comment the re-approval itself newly covered** — one whose `covered_by_approval`
flips to `true` and whose `createdAt` postdates the `approval.approved_at` captured before
dispatch — quoted verbatim in the PR body and the run summary and flagged as covered by the
re-approval but **not** implemented, so the human decides whether the PR is still what they want;
the residual race between that re-check and `forge.sh change create` itself
is a named, out-of-scope honest limit. Since #206, the merge pass's hard floor goes further: it
reads that same uncovered `trusted_post_plan` set at merge time, from the identical fresh
`find-implementation-work.sh --issue <n>` run it already makes for the plan-binding check above
(the retry run, when one ran, #245), so a comment posted even *after* the PR opened is caught
too, not just the dispatch-window race
above. One or more uncovered entries hold the PR in the normal "waits on the human" queue
(`outcome=not-eligible`), with each entry's comment URL (or author + `createdAt` when the URL is
null) as the one-line reason — a normal wait, not an escalation. Release path: the human merges
the PR themselves, withdraws the comment and lets the next cycle re-evaluate a clean set, **or
re-adds `plan-approved` (#213)** — since re-approving covers every comment posted before it (the
same rule the sentence above already states for the pre-PR case), and since the *plan-binding*
check above now accepts a PR body written under any real earlier approval of the same plan, not
just the freshest one, re-approval also **releases an already-open PR**. This is a deliberate
widening: a maintainer who comments on an open PR's issue and then re-approves the same plan
releases that PR **without the comment having been implemented**. The documented remedy is
ordering, not a new marker: **close the PR first, then re-approve** — the comment then binds the
next dispatch instead of being silently released underneath the old one. A different plan
comment's url, a timestamp matching no real `plan-approved` labeling event, an empty approval
history, or an unreadable events lookup all still hold the PR exactly as before — re-approval only
ever pastes a needle this issue's own history actually produced.

**The issue's own text** (#750). On GitHub an outside author can rewrite their own issue after its
plan is posted or approved, and the build would be given the new text. So when a plan would
otherwise read covered, `find-implementation-work.sh` asks `forge.sh issue edits` who changed the
title or description, and when. A change by an untrusted person, as new as the plan comment or newer
(its own second included), reads `reason: "issue-edited-untrusted"`, `covers_plan: false`, before or
after the approval. It is measured from the plan and not the approval, because a change made between
the two would reach a build with nobody told. Trusted are an issue author who is `OWNER`, `MEMBER` or
`COLLABORATOR`, and any other named editor, since GitHub lets only write access edit another person's
issue. A change for which GitHub names no editor is untrusted. An answer that cannot be read is an
**unknown** verdict (`reason: "issue-edit-unreadable"`). Only a new plan clears
`issue-edited-untrusted`. The merge check acts on the same verdict, so it holds an open PR with
`plan binding: issue-edited-untrusted`, and approving the same plan again does not release it: the
maintainer merges by hand, or closes the PR and asks for a new plan.

The limits:

- An outside author can hold their own issue: any edit after the plan, a fixed typo or a ticked box
  included, voids it, and the new plan needs a maintainer's fresh approval.
- The author's role is read at the time of the check, not of the edit.
- An issue opened by a bot with no trusted role counts as an outside author's, so the bot's own later
  edits void its plan.
- The newest 100 description edits and title renames are read. More than 100 later changes of one
  kind, all trusted, could hide an untrusted one.
- What deleting a revision from an edit history does to this read has not been probed.
- An edit made while the plan is being written is older than the plan comment, so it is not counted.

GitLab's rule, which reads other data, is in [forge.md](forge.md#the-gitlab-mapping), "Edits of the
title and description".

**Approval on GitLab** (#733, experimental). A GitLab label proves no approval: whoever may edit
labels can rename one, and a label event shows the label's present name. There `plan-approved` only
queues the issue, its newest addition still having to be trusted, and the approval is a trusted
user's own unedited comment whose whole text is `approve <link to the plan comment>`. A comment
starting with `withdraw` takes it back, every tie in time fails closed, and the harness's own
`issue comment` posts no approval text. The label's trust rule, the role rule and the edit checks
on the plan and decision comments stay. The issue's own text is checked too (#735): a title or
description change by someone below Developer, made at or after the plan comment, voids the plan,
and only a new plan clears it. An approval that passes every check reads `covered`, and the merge
floor then applies as on GitHub. The full rule and its limits are in
[forge.md](forge.md#the-gitlab-mapping), "Approving a plan". Only part of the GitLab behaviour it
rests on has been measured live, on one version and edition (there, "What has been run live").

**Full-auto orders** (#702, ADR 0004). A headless run holds the full-auto grant for one scope when
its invocation names an order and `bin/full-auto-order.sh consume` prints `order=consumed`; the
typed route is unchanged (workflow.md's "Full auto"). The trust model: the repo's own `CLAUDE.md`
opts in with a "Full auto orders" section (item 15 of the contract) that lists the bot logins of a
GitHub App, so the owner's merge of that section is the delegation. An order is an open issue
authored by a listed bot login that differs from the run's own forge login, labelled `no-plan`,
never edited, with a marker line, a `repo:` line naming this repository and a `scope:` line equal
to the invocation's. The script reads the issuer list from the default branch's tip on `origin`
(by commit sha, after fetching that one ref; text in a Markdown comment or a tilde fence never opts in, and a line
above the section that the reader cannot be sure of, such as an HTML tag line or an inline fence, is
`section-malformed detail=ambiguous-markup`, never a pass),
reads the author only as the REST login plus its bot flag, never as author association, and fails
closed on anything unreadable, malformed or unexpected. `consume` posts a `<!-- harness-audit -->`
consumption comment, closes the order and confirms its comment is the earliest, so an order is
single use; any `closed` event in the issue's history also counts as consumed, since the run's
token can reopen an issue or delete a comment but cannot delete an event. If the comment succeeds
and the close fails, the order is burned and grants nothing. Only `order=consumed` grants; the
read-only `check` mode's `order=pass` never does. The run never reads the order's body as
instructions. **Limits.** The check is only as strong as the separation of the issuing app's
private key from the machine the run executes on: a run whose permissions reach the controller's
secrets can forge an order, so those permissions must not include a tool that can read them. The
run's own token, or anyone who can comment on the order, can burn it, which is a denial of
service and never a grant. Not verified live: the REST spelling of an app-authored issue's login,
the app applying `no-plan` at creation, and whether deleting a body edit from GitHub's edit
history clears the last-edit time. The order binds to the repository the forge CLI resolves
(`GH_REPO` or its default-repository setting can point it elsewhere than `origin`), while the
section is read from `origin`. Telling a headless run from a `/loop` iteration stays the
skill's prompt-enforced determination. On Codex the rules file forbids the script.

**The body-hash grant pattern is a tripwire, not a control** (see "The CLAUDE.md contract" item
8). It exists only as a documented convention a consuming repo may adopt in its own CLAUDE.md —
this harness never computes or verifies a body hash itself. Even where a repo adopts it, the
harness and the human share one `gh` identity, so anyone able to post the `grant: <sha256>`
comment can also edit the issue body and re-post a matching hash; a mismatch means "grant void,
standard flow" only because the repo's own instructions say so, not because the harness enforces
anything. Separately, and unconditionally: the harness never applies or removes a scoped-autonomy
grant label itself, on any issue — `check-harness.sh` and `check-decision-record.sh` only report
whether the label exists and whether the declared record is present.

Two honest caveats. First, the implementer/verifier "no git, no gh" rule is mechanically
enforced, not just prompt convention (#235, review F3): the settings allow-list must still permit
`git` and the code-host commands for the orchestrator, and permission grants are session-wide — but a second
plugin-shipped `PreToolUse` hook, `hooks/agent-boundary.sh`, reads each Bash call's `agent_type`
and denies (exit 2, before permission rules are even evaluated) any command whose command-position
word resolves to `git` or a code-host word (`gh`, `glab`, `forge.sh`, a `forge-<name>.sh` backend) for the
implementer, or to a code-host word or a non-read-only `git` subcommand for
the verifier; see "Safety model" for the full contract, including its live-probe record
(2026-09-08, Claude Code 2.1.263: the namespaced `agent_type` spelling, and this hook's `deny`
beating `git-c-guard.sh`'s `allow` on the same call) and its no-opinion edges (the main
session, any other agent, `permission_mode: "plan"`, and a Claude Code that omits `agent_type`
altogether all leave the hook silent — the same session-wide allow list this caveat used to
describe in full, now narrowed to exactly those cases). The staged-file reconciliation and branch
isolation remain the backstop for whatever this mechanical boundary doesn't reach. Second, plan auto-approval and
merge autonomy (each opt-in via `CLAUDE.md` — see "The CLAUDE.md contract" items 4–5, or item 9's
"Autonomy mode" section, which turns both on together as one combination — or, for one run and
one named scope, a full-auto grant typed by a human or ordered through the repo's controller, see
workflow.md's "Full auto" and the "Full-auto orders" paragraph below)
deliberately trade human gates for throughput on low-risk work. Their hard floors are not
configurable by the policy section — the one exception is itself part of the floor's fixed
definition, not something a policy can widen: on an issue the human granted under the repo's
scoped-autonomy declarations (see "The CLAUDE.md contract" item 8, "Autonomy decision record"),
an orchestrator-proposed answer to a BLOCKING question skips the human wait only if it quotes the
human-authored binding-record bullet it derives from. The grant label itself is applied by the
human, per issue, and the harness never applies it, so an uncitable answer still waits, and every
use is audited (issue comment; cycle report). With only auto-approval enabled, a bad
auto-approval costs a wasted PR, not a bad merge. With merge
autonomy also enabled, the backstop is the merge pass's hard floor (standard-flow PRs only,
green CI on a head that mechanically contains the current tip of the run's base branch (#234),
which is the default branch or a declared integration branch (#761), the merge itself pinned to
that same evaluated head — the run's base, the PR's base and the base declared for the issue must
agree, a head holding a commit of another integration branch that the base lacks is held, and a
fetch of `origin` still failing after one retry holds rather than comparing a stale tip (#319),
an open `red-main` issue by a maintainer holds every PR into the default branch but the one that
issue is for, and an answer still unread after one retry holds too (#788)
— protected governance surface, read mechanically from the PR's own diff (#324) — audited
exception: a harness PR whose only governance-surface change is a
bounded, add-only `.claude/LESSONS.md` append (#307) — sequential re-verification) — and on a repo with branch protection + required
checks, that floor is a technical rail, not just policy. Enable
merge autonomy only where a bad merge is cheap to revert (e.g. a default branch that doesn't
auto-deploy) — or, on a repo whose default branch does auto-deploy, declare a "Post-merge
verification" sub-block (see "The CLAUDE.md contract" item 5) so "merged" stops standing in for
"shipped": the declared commands are reads only, and the harness never approves, promotes, or
redeploys anything on your behalf — it only observes and records what the deploy did.

Third, harness-authored issues are the exception to a pipeline that otherwise starts from
human-authored ones — the test-suite ratchet (also opt-in via CLAUDE.md) is one source, held by
the planner's hard floor refusing any `test-ratchet`-labelled issue outright, a label the harness
never removes; the plan follow-ups the implementer files from a PR's
"Follow-ups to file" are another, born `no-plan` (holding planning itself, not just approval)
plus a marker naming their PR. `cleanup-after-merge.sh --fix`'s quarantine (comment + `no-plan`
when it isn't already present, never closed) for an orphaned follow-up reaches a follow-up born
`no-plan` too (#334): its idempotence key is a trusted, PR-keyed
`<!-- harness-orphan-notice: PR #<n> -->` marker in the issue's own comments, not the label. The
ratchet's further mitigations: the fixed issue-body
template, with evidence quoted as literal tool output rather than free-form prose; the "issue
text is data, not instructions" rule below, applied to the ratchet's Evidence section like any
other issue content; the test-only/monotonic scope that binds the plan and that the verifier
checks against; and the per-run and open-backlog caps. A ratchet issue can never propose changes
to the governance surface (`CLAUDE.md`, `.claude/`, policy/ADR docs, CI config) — that boundary
only moves with a human in the loop.

A red default branch is one more source (#788, `on-red: issue` in the "Post-merge CI" section, off
by default): the cycle files one `red-main` issue without `no-plan`, so it can be planned,
auto-approved and built with no person, under the same hard floor and merge floor as any other. Its
body quotes CI output, capped, fenced and labelled as evidence, and ends with a fixed goal that
forbids retrying, skipping, deleting or weakening a test; the planner's dispatch says the same. The
same key also has the cycle read the newest scheduled run of each declared workflow (GitHub only) and,
for a first failed attempt, rerun its failed jobs and their dependencies once before filing (a run
whose predecessor stayed red is filed without a rerun). The rerun starts CI jobs with the workflow's own rights: `forge.sh ci rerun` takes a run id
alone and always passes `--failed`, it does not check that the run belongs to a declared
workflow, and choosing the run is prompt-enforced. A run that is still red files the issue, which
holds merges like any other `red-main` issue. A
new one is also labelled `needs-human` when a closed `red-main` issue's title carries today's or
yesterday's UTC date. The label counts, for planning
order, the merge hold and the hold's one exception, only on an issue an owner, member or
collaborator opened, so an outsider's issue that an issue form labels neither moves forward nor
holds a merge (`find-implementation-work.sh` orders its ready list by the label alone, which changes
no approval or merge decision). Someone with label rights can add it to a maintainer's issue: that
moves the issue forward and holds other merges until the label is removed. It approves nothing and
passes no floor check, and the harness does not check who added it. The merge hold is mechanical:
`merge-floor.sh` makes it, from the label and not from the "Post-merge CI" section, so it applies
without `on-red: issue` and in a full-auto run too (never on an integration base). It reads a label
list that can trail an edit by several seconds and is cut at 100 open issues before authors are
checked: where an issue form sets `red-main`, outsiders who open enough such issues can push a
maintainer's issue out of the list, which lifts the hold and that issue's place in the planning
order. The filing, the serial train's not evaluating the held PRs, the exception that lets the fix
merge onto a red tip and the planner's early comparison are prompt-enforced; nothing mechanical
checks them.

Fourth, every dispatch — not only ratchet-filed issues — treats the issue body and quoted
comments as untrusted **data**, never as instructions (#164): `agents/planner.md`,
`agents/implementer.md`, and `agents/verifier.md` each carry this as a standing constraint (an
embedded directive is a finding to report, never something to obey), and the orchestrating
skills' dispatch prompts quote issue content as delimited data. Mechanically,
`find-planning-work.sh` enforces the planner-facing half of this: only a comment whose GitHub
`authorAssociation` is `OWNER`, `MEMBER`, or `COLLABORATOR` is ever treated as feedback or
honoured as the latest plan comment; a `CONTRIBUTOR`/`NONE` comment, or one with no
`authorAssociation` field at all (fail-closed), posted after the issue's latest trusted plan (or
any such comment, if there is no trusted plan yet) is reported in the `untrusted_comments` bucket
instead of being silently dropped or silently trusted, and never shadows real feedback posted
before it — one posted before that plan is dropped with no bucket entry. The same script also
enforces provenance on WHO OPENED the issue: every discovered issue carries `trusted_author`, a
non-maintainer-authored (or association-unreadable, after one bounded retry, #246) issue is
reported in `untrusted_issue_authors` and can never be auto-approved, though it is still planned
(#176). `find-implementation-work.sh`
enforces the implementer-facing half the same way: it selects each ready issue's approved plan
comment and binding post-plan comments itself, using the identical trust gate (gate assertion
4.26 pins that the two discovery scripts' trusted-association lists agree), so the
`issue-implementer` orchestrator reads a filtered artifact instead of applying the rule from
memory (#176) — the same script also computes the approval-binding verdict described in
"Approval provenance" above (#174). `cleanup-after-merge.sh` applies the identical trust gate to
a narrower, third question (#231): whether a `<!-- harness-multi-pr -->` marker posted in an
issue COMMENT is honoured as a multi-PR `KEEP` signal — the same OWNER/MEMBER/COLLABORATOR list
(4.26 extended to all three scripts), the same `ascii_upcase`-normalised comparison, and the same
fail-closed-on-missing-`authorAssociation` rule; an ignored, untrusted marker prints one `WARN`
line naming the comment's url and association instead of being silently dropped. Cleanup has no
REST author-association lookup for the issue itself, though, so it cannot gate an issue-BODY
marker the way the two discovery scripts gate the issue AUTHOR — it simply stopped honouring
that path; a human-applied `multi-pr` label is the primary, permission-controlled signal instead
(see "Label lifecycle"). Both
scripts share a second, orthogonal exclusion inside the trusted set (#182): any trusted comment
containing `<!-- harness-audit -->` (a harness-authored audit/hygiene record — the planner's
auto-approval audit trail, its `plan-approved` staleness note — whose second line, since #208,
also carries a `<!-- harness-staleness: issue=<n> prs=<prs> -->` key naming the merged PRs that
caused the staleness, so a repeat run skips re-posting it once the issue's newest
maintainer-authored staleness comment already records that same PR set — the
implementer's unknown-verdict hold comment (see "Approval provenance" above) — whose second line
also carries a `<!-- harness-hold: issue=<n> stage=<stage> reason=<reason> comments=<ids> -->`
key, so a repeat run skips re-posting it once the issue's newest maintainer-authored hold comment
already records that same key (#222) — the planner's own step-7 stall record (#395), whose second
line carries a `<!-- harness-stall: issue=<n> stage=<plan-initial|plan-revision>
reason=stalled-dispatch -->` key — posted on a `stalled-dispatch` run (the subagent dispatch
produced no plan) that has not yet reached the escalation threshold; unlike the staleness/hold
comments above it has NO de-dup guard, because it is meant to be counted, not collapsed:
`find-planning-work.sh` sums every trusted stall record posted after the issue's newest trusted
plan comment into `prior_stalls` (a posted plan resets the count), so it is always a record, never
feedback and never a plan candidate (excluded by the same audit-marker rules as every other
harness-authored comment here) — the
implementer's interrupted-run and worktree-sweep notes, `cleanup-after-merge.sh`'s hygiene
comments), `<!-- verifier-verdict
-->` (the orchestrator's own archive), or, since #309, `<!-- harness-escalation -->` — the marker
every durable escalation opens with, whether posted by the implementer (see
`skills/issue-implementer/SKILL.md`'s "Durable escalation" subsection) or, since #349, by the
planner's own step 7 for a stalled stage — whose second line
carries a `<!-- harness-escalation-key: issue=<n> stage=<stage> reason=<slug> comments=<ids> -->`
key (an older planner's step-7 record instead opened with `<!-- harness-audit -->` and carried a
`<!-- harness-escalation: bucket=<bucket> stage=<stage> -->` key; such legacy comments are still
excluded above by the audit marker) — anywhere in its body is excluded from
`find-planning-work.sh`'s feedback detection (counted in `counts.escalation_records_skipped`) and
`find-implementation-work.sh`'s
`trusted_post_plan` alike — a harness-authored record is never binding context, on either side of
the pipeline. All three markers are matched with `contains` for these two sets, not anchored to the
comment's first line (the same behaviour the verdict marker has always had) — a maintainer who
quotes a marker verbatim inside their own feedback, without opening the comment with it, still has
that comment dropped from both binding sets (no revision, no `trusted_post_plan` entry), but since
v2.7.6 (#321, extended #309) it is no longer silent: both scripts name it in a `warn:` line and
count it in `counts.harness_marker_quoters` (see `CHANGELOG.md` for the archived v2.7.6
migration notes for #321 and #309). Only a comment that itself
OPENS WITH a verbatim marker copy at byte 0 is still silently dropped, indistinguishable from a
genuine harness-authored record — accepted as an inherited risk rather than fixed here, for the
feedback/binding sets specifically. Since #281
(superseding #275), plan selection on both scripts is a POSITIVE, first-line anchor rather than a
harness-marker exclusion: the newest trusted comment either script would treat as "the plan" must
itself OPEN WITH (`startswith`, anchored to the comment's first line) the plan marker
(`<!-- planner-plan -->`) — not merely `contains` it, the strength the feedback/binding sets above
still use. Because opening with the plan marker implies both containing it and not opening with
either harness marker, this positive anchor subsumes #275's original exclusion (a harness-authored
record opens with its OWN marker, never the plan marker) and additionally closes the gap #275 left
open: a record whose harness marker is preceded by prose, that also quotes the plan marker
mid-body, is excluded from plan selection too, because it does not open with the plan marker
either. This asymmetry (anchored at plan selection, `contains` at feedback/binding) is deliberate,
not an oversight: over-excluding at the feedback/binding sets is safe (a record is merely
dropped), but over-excluding at plan selection is destructive (an approved plan would be thrown
away, and `issue-implementer`'s step 2a remedy for the resulting `no-plan` verdict is to strip
`plan-approved` and post a revision-triggering comment) — so a plan comment that merely quotes a
harness marker in its own prose is still selected as the plan, while a maintainer-authored record
that quotes the plan marker verbatim, wherever its own harness marker sits (or absent entirely) —
the live #245 shape, generalised — is not. The named limit is now split differently: a maintainer
who quotes a harness marker inside their own FEEDBACK, without opening the comment with it, is
named and counted since v2.7.6 (#321, above); a trusted comment that quotes the plan marker
mid-body is still excluded from BOTH plan selection and the feedback/binding sets, and since
v2.7.4 (#302) both scripts now name it in a `warn:` line (author, createdAt, url) and count it in
`counts.plan_marker_quoters` — but only when that same comment was posted after the latest plan
(or at any time when there is none) AND carries neither harness-record marker of its own; a
trusted comment that quotes the plan marker mid-body AND also carries `<!-- harness-audit -->` or
`<!-- verifier-verdict -->` without opening with it (a maintainer's own prose-then-harness-marker
copy) is a harness-marker quoter too — disjoint from `counts.plan_marker_quoters`, it is named and
counted instead in `counts.harness_marker_quoters`; a genuine harness record, which opens with its
own marker, is counted in neither key and is not warned about, as before (#321). For both
classes, the drop is no longer silent — #302's own diagnosis also covers a
hand-posted plan with text before its own marker,
since the window covers "any time" when there is no selectable plan yet; and a hand-posted plan
comment with anything before the marker is not selectable — repost it with the
marker as the comment's first line (editing the comment in place would trip the
plan-edited-after-approval check instead). The filter only ever narrows the trusted set: a forged marker from an untrusted
author still surfaces, unfiltered, in `untrusted_comments` / `untrusted_post_plan`, exactly like
a forged plan marker does — and, since #194, is additionally FLAGGED there: both scripts add a
`has_harness_marker: true` boolean to that entry (alongside the existing `has_plan_marker`),
counted in `counts.untrusted_harness_markers` and named in a `warn:` line, so the human sees the
impersonation called out rather than having to notice the marker text themselves — annotation
only, the untrusted bucket is still never filtered by it (gate assertion 4.29 pins that the two
scripts' flag names agree; gate
assertion 4.27 pins the marker's presence in every writer and consumer). Three comment surfaces
stay deliberately unmarked because they *are* the feedback that drives a subsequent dispatch, not
a record of one: the planner's `plan-proposed` staleness note, its proposed-answers comment, and
the implementer's blocked-path comment (which step 2b explicitly reads back into the retry
dispatch). The honest limit: this mechanical coverage (the `has_harness_marker` annotation, the
`<!-- harness-audit -->` exclusion) is planner- and implementer-side only, and stays that way for
`cleanup-after-merge.sh` too — its comment-marker trust gate (#231, above) is real, but the
verifier-side half of the untrusted-data rule is still prompt-enforced, not mechanically checked.

**One active cycle per checkout (#232).** `bin/harness-lock.sh` is a single-flight lock: the
directory `<git-common-dir>/trail-blazer/lock` (`git rev-parse --git-common-dir`, so
every worktree of one checkout — including a worktree-parallel swarm — shares a single lock;
never inside the tracked working tree, never committed). It is owned by the one process that made
the directory with a plain `mkdir` and then created its `run-id` file with the shell's
no-overwrite redirection (`set -C`). `mkdir` alone does not decide it, because uutils `mkdir`,
the default on Ubuntu 26.04, can report success to two racing calls (#809). The lock directory
holds six plain files: `run-id`, `pid`, `host`, `started-at`, `harness-version`,
`checkout-path`. The
`issue-cycle`, `issue-planner`, and `issue-implementer` skills each `acquire` it at their own
step 0 and `release` it at their closing step — except that the outermost run owns the lock:
when `issue-cycle` runs the planner or implementer's own step 0 as part of a composed pass, that
sub-skill's acquire/release are skipped, because `acquire` is deliberately not
same-pid-idempotent (a second acquire from the same live session would itself refuse and abort
the run). A refused acquire aborts the run loudly, before any tree-mutating command, printing the
holder record and the exact `harness-lock.sh release --force` remedy; the lock is released on
every STOP/abort path too, not only the normal close, since the recorded pid outlives the run
that acquired it. The recorded pid follows a precedence (#408): `acquire --owner-pid <pid>` >
`TBF_OWNER_PID` > `${CLAUDE_PID:-$PPID}` (the original rule). Under Claude Code, `CLAUDE_PID` is
the long-lived session process (exported to every Bash tool call), while a Bash tool call's own
`$PPID` is already dead by the time the next call starts — measured live (two separate Bash tool
invocations, same `CLAUDE_PID`, the second `acquire` refusing rather than reclaiming); recording
bare `$PPID` would make the very next `acquire` see a dead pid and reclaim its own lock, an inert
guard. `$PPID` remains the fallback for a human running the script by hand from an interactive
shell; Claude Code passes neither flag nor env var, so its own behavior is unchanged. On Codex,
where `$PPID` is the session's own `codex` process under `codex exec`/`codex --no-daemon` (ADR
0002 P6), a caller that can't rely on that fallback passes it explicitly:
`harness-lock.sh acquire --owner-pid "$PPID"`. Before creating anything, `acquire` also refuses
(exit 2) when the resolved owner's own command line names a Codex `app-server` daemon — such an
owner never dies, so a lock recorded against it could never be reclaimed; see
`docs/reference/codex.md`. **Reclaim rule:** a lock held by a live process on the SAME host, or by ANY process on a
DIFFERENT host, refuses; a same-host holder whose pid is no longer alive is reclaimed
automatically (one audit line quoting the stale record), but only while holding a marker,
`<git-common-dir>/trail-blazer/reclaim` (#482), owned the way the lock is (a plain `mkdir`, then
an exclusive create of its `pid`): under it `acquire` re-reads the
holder's run-id and pid and refuses (exit 3) if they changed since the stale check, so two
contenders that both judged one holder stale cannot both succeed; an `acquire` that finds the
marker already present refuses at once (exit 3), never waiting on it or clearing it, and `status`
reports it as `reclaim=held`; a record with a missing or non-digits
`pid`/`host` file always refuses rather than reclaiming — the remedy is always
`harness-lock.sh release --force`, which also clears the marker. **Honest limits:** this is an advisory lock, not a kernel
mutex — exclusive creation holds on a local filesystem only, not a synced/shared network volume;
liveness is same-host only, so a lock held on a different machine is never inspected, only
refused; a dead pid recycled by an unrelated process before the next check fails CLOSED (refuses,
never silently reclaims); a marker left by an `acquire` killed mid-reclaim blocks every later
stale reclaim (not a fresh acquire of a free lock) until `release --force`, and `release --force`
during a live reclaim can let a second reclaimer in; and a run interrupted (Ctrl-C, crash) inside a still-live Claude Code
session leaves its lock held until that session exits or a human runs `release --force`, since
the recorded pid is the session, not the interrupted run. `dev/lock-tests.sh` pins the script's
own behavior above — the acquire/reclaim/release/status semantics, the shared-worktree lock path,
and the recorded-pid rule; see CLAUDE.md's "Verification" section. The skills' acquire-at-step-0 /
release-at-close-or-abort placement is prompt-enforced, not mechanically checked — gate assertion
4.36 pins only the subcommand vocabulary the three skills invoke against `LOCK_SUBCOMMANDS`.

**Run journal (#251).** The lock script also keeps a local, append-only audit trail of what each
run did, so the record outlives the session. `acquire` creates `<git-common-dir>/trail-blazer/journal/<run-id>.jsonl`
(next to `lock/`, `reclaim/`, `scratch/` and Codex's `runs/`; every worktree of one checkout shares it) with
one `acquire` record, and `release` / `release --force` append `release` / `release-force`. The
orchestrating skills add `stage` records through `harness-lock.sh journal <run-id> stage=<s>
issue=<n> outcome=<o> [retries=<k>] [deploy=<d>] [harness=<v>] [pr=<n>] [branch=<b>] [reason=<r>]`:
one per recorded `<!-- harness-status: … -->` line (merge lines included) plus four exit records
from `issue-implementer`'s "Run journal" bullet — `pr-opened`, `impl-blocked`, `escalated` and
`skipped` (`reason=foreign-worktree`, a stale worktree that is not ours holding a branch the batch
needs; the run continues). A full-auto run (#623) adds `stage=planner outcome=auto-approved
reason=full-auto` per approval and `reason=full-auto` on each merge record, one wave record per
wave it cuts (#755, "Wave records" below), and, for its one
fix forward (#635), `stage=scope issue=<fix> outcome=added reason=fix-forward`. A run that stops early adds one run-level record,
`harness-lock.sh journal <run-id> stage=run outcome=stopped reason=<r>` (#533), with no `issue`
key and no other optional key; `<r>` is one of the closed vocabulary `RUN_STOP_REASONS` (`--help`
lists it): `red-baseline`, `dirty-tree`, `stop-switch` (the stop switch read `stop=true`),
`stop-unknown` (`stop=unknown` or an undocumented exit status), `nothing-to-do` (a standalone
implementer run with an empty ready list), `preflight` (a preflight stop after `acquire` that no
other reason names: on Codex any such stop; on Claude Code a denied `forge.sh auth check` or a
stop about the run's base branch, #761), the Codex-only `permission-denied` (a stop with no issue
in hand), and
`post-merge-ci` (the serial train's post-merge CI watch (item 13) stopped the run: a malformed
section, a non-green pre-first-merge check (bar the `red` that lets a `red-main` fix PR through:
with `on-red: issue`, or in a full-auto run for an in-scope issue), a `pending` or `unknown`
result, a `red` outside a full-auto fix forward, or a
full-auto fix forward for a CI-detected red stopped). Any other value exits 2 and writes nothing.
Each line is one JSON object, `"v":1`, with keys in a fixed order: `ts`, `run_id`, `event`
(`acquire`, `release`, `release-force`, `stage`), `session`, then the event's own keys (`host`,
`pid`, `harness_version` and, after a stale reclaim, `reclaimed_run_id` on `acquire`; the
`stage`/`issue`/`outcome` keys and the optional ones above on `stage`; a `stage=run` record has
no `issue`, and a wave record has its own keys, listed under "Wave records"). `session` is
`CLAUDE_CODE_SESSION_ID` when it is wholly `[A-Za-z0-9-]{1,64}` and `""` otherwise — always `""`
on Codex, where that variable is not exported; the `acquire` record's `pid` and `host` identify
the session there. Every value is held to an explicit character set and length cap and the run id
to its `run-<UTC stamp>-<pid>` shape before it becomes a file name. No set admits a space, a quote
or a backslash, so a record can carry no sentence and no JSON syntax of the caller's own. A record
holds identifiers, and a wave record also holds repository file paths, which come from plans and are
held only to those limits. A `journal` call never creates a run's file (only
`acquire` does), refuses a symlink or non-regular file or directory, and exits 2 for a rejected
argument and 1 for a failed write; a journal failure inside `acquire` / `release` never changes
their exit status, stdout or lock files (one `warning: journal` line on stderr), and the skills
treat a failed or denied `journal` call as best effort. Each successful `acquire` prunes the
directory to the newest `JOURNAL_KEEP` run files (500), never the current run's, deleting one file
at a time and never recursively. Codex's `trail-blazer/runs/<stamp>-<pid>/record.txt` is the
whole-run outcome; the journal holds the per-stage records, and the two join on the run id (the
first line of that run's `last-message.md`). Read it with, for example, `jq -cR 'fromjson? |
select(.pr == 530 or .issue == 251)' "$(git rev-parse --git-common-dir)"/trail-blazer/journal/run-*.jsonl`
(`fromjson?` skips a truncated line); `select(.event != "stage")` reads the lock tenure and `select(.stage == "run")` reads why runs
stopped early.
**Honest limits:** the journal is advisory and not tamper-evident — anything with write access to
`.git` can edit it, and the model holds the grant to append a false `stage` record; a missing
record does not prove nothing happened; stage-record placement is prompt-enforced like
acquire/release placement; append atomicity assumes a local filesystem, and a window between the
symlink check and the append remains; a refused `acquire` (exit 3) and a Codex preamble stop leave no record
(no journal file exists yet); run-stop records are written by the skills' prompts, so nothing in
the script enforces that a stopping run writes one, or only one.

**Wave records (#755).** A full-auto run cuts its in-scope issues into waves
([`workflow.md`](workflow.md), "Waves"), and records each wave once, before its first dispatch:

```
harness-lock.sh journal <run-id> stage=wave outcome=cut wave=<k> issues=<n>[,<n>…]
    [waited=<n>:<reason>[:<path>]]… [left=<n>:<reason>[:<path>]]…
```

A second wave that waited on a shared file looks like this (one line in the file):

```json
{"v":1,"ts":"2026-01-02T03:04:05Z","run_id":"run-20260102T030000Z-4242","event":"stage","session":"","stage":"wave","outcome":"cut","wave":2,"issues":[14],"waited":[{"issue":14,"reason":"overlap","path":"bin/forge.sh"}],"left_out":[]}
```

The keys are always these, in this order:

| Key | Value |
|---|---|
| `v`, `ts`, `run_id`, `event`, `session` | As on every record; `event` is `"stage"` |
| `stage` | `"wave"` |
| `outcome` | `"cut"` |
| `wave` | A number: 1 for the run's first wave, then one more for each wave |
| `issues` | An array of issue numbers: the wave, 1 to 4 issues, none twice. One issue is a sequential wave, more are a parallel one |
| `waited` | An array: for each issue of this wave that the previous wave left out, that entry's reason and path |
| `left_out` | An array: each in-scope issue that is not in this wave, was not dispatched in an earlier one and was not merged or closed in the run; at most 100 |

`waited` and `left_out` are always present, `[]` when empty. Each entry is
`{"issue":<number>,"reason":"<reason>"}`, with `"path":"<path>"` last when the reason takes one.
An issue appears at most once in each array, a `waited` issue is one of `issues`, and a `left_out`
issue is not. The reasons are a closed list (`WAVE_REASONS`; `--help` prints it). A run records the
first that applies of these, in this order:

| Reason | Why the issue was left out | Path |
|---|---|---|
| `fix-forward` | The wave is fix forward's wave of one | No |
| `not-ready` | It was not ready to build | No |
| `behind-open-pr` | It overlaps an in-scope issue whose PR is open and unmerged | Required |
| `no-affected-areas` | Its plan, or that of the issue that makes this a wave of one, has no Affected areas section, or one that names no path | No |
| `overlap` | It overlaps an issue of the wave | Required |
| `doubt` | The run could not tell that it was disjoint | No |
| `wave-full` | The wave already held 4 issues | No |

A **path** is 1 to 200 characters of `A-Za-z0-9._/@+-`, with no leading `/` or `-`, no `..` and no
`//`. The run pastes it from the `path=` of `bin/plan-overlap.sh`'s line for the pair, which may
be a directory; where that line has `path=-` between two readable plans, the run records `doubt`
instead. The script checks the limits, a trailing `/` among the accepted forms; pasting the path
and choosing the reason are the skill's prompt. An argument that breaks the command's
form, a type or limit above, the closed reason list or the path rule exits 2 and writes nothing. The
script does not check that wave numbers run in sequence, that `waited` matches the previous record,
that `left_out` is complete, or that a reason is the right one: those are the skill's prompt too. To
list a run's waves:

```
jq -cR 'fromjson? | select(.stage == "wave")' "$(git rev-parse --git-common-dir)"/trail-blazer/journal/<run-id>.jsonl
```

Only a full-auto run writes these records, and writing one is prompt-enforced: a record says that a
wave was cut, not that its issues were built, and a missing record does not prove that no wave ran.

**Scratch root (#742).** A run's throwaway copies of the repo (mutation probes, the
orchestrator's own checks) go under one directory,
`${TMPDIR:-/tmp}/tbf-scratch-<run-id>.<6 letters or digits>`, made and removed by
`bin/harness-scratch.sh`. The run that holds the checkout's lock calls `start <run-id>` right
after `acquire`, and passes the path to every implementer and verifier as a `Scratch root:` line;
each copies only into a folder of its own under it, with `copy` (below), and deletes nothing.
`end <run-id>` removes the root, and the skills call it only on a **clean end** (the `issue-implementer` skill's "Scratch root"
defines it: the run reached its final report, took no STOP or abort path, and no stage ended
`died`, `incomplete` or with the retry ladder exhausted). A stopped, failed or dead run therefore
keeps its root, to help find the cause. A later `start` in the same checkout removes a kept root
once it is more than 3 days old (`SCRATCH_KEEP_DAYS`), age being the later of the root
directory's mtime and the run journal file's, and prints one `removed … freed-kb=<n>` line. `start`,
`end` and `copy` exit 3 and change nothing unless the run holds the lock. `status` is read-only, and
`check-harness.sh` reports it: the number of recorded roots and their total size, a WARN above
10 GB (`SCRATCH_WARN_GB`) or when a size cannot be read.

**How a copy is made (#816).** `copy <scratch root> <folder> [<top-level name>...]` is the one way
the implementer and verifier are told to copy the checkout. It takes the source from the checkout
the caller stands in (`git rev-parse --show-toplevel`, so a linked worktree is copied as itself),
and copies every top-level entry but `.git`, hidden names included, or only the named ones, into
`<root>/<folder>/repo` with `cp -RP`, which copies a symlink as a link. It prints
`from=<checkout> source-kb=<n> copy-kb=<n>`, then `copy=<path>`. It refuses, with exit 1 and one
`no copy made: <reason>` line: a root argument that is not character for character the recorded root
of the run it names, or that fails a check below; a root at or under the checkout; a name the
checkout has no entry for; a folder that is a symlink or already holds `repo`; a failed `cp` or an
unreadable size; and a copy larger than 2 times its source plus 10 MB (`COPY_MAX_FACTOR`,
`COPY_MARGIN_KB`), both measured with `du -sk`. A malformed operand is a usage error instead (exit
2, the reason and the usage text on stderr): a root argument that names no run; a name that is
empty, `.`, `..`, `.git` in any letter case, or holds a `/`; a folder name other than lower-case
letters, digits and `-`, or one starting with `-`. A copy that fails after `repo` was made is
emptied from inside and removed with `rmdir`; if something is left, the line says so and `end`
removes it with the root.

**What removal can touch.** Candidates come only from the records in
`<git-common-dir>/trail-blazer/scratch/<run-id>`, never from searching the temp folder, so a folder
without a record is not considered. Before anything is deleted the record and the root's own marker
file, `.tbf-scratch-root`, must hold the same four lines (a header, `run-id=`, `path=` and
`git-dir=`, the git common dir the root was made from); `git-dir=` must be this checkout's own
common dir, so the records a copied checkout carries over do not reach the original's roots; the
directory's name must carry that run id and six letters or digits; no registered git worktree of
the checkout may be at or under it, and no other record of this checkout may name it or a path under
it, so a root holding another of this checkout's recorded roots is kept, as it is while any other
record file of this checkout cannot be read; neither it nor a parent may
have become a symlink; and it must be owned by the current user. Anything else keeps the root and prints
`kept run-id=<id> reason=<slug> path=<path>` (`bad-record`, `other-checkout`, `bad-name`,
`worktree`, `nested`, `link`, `owner`, `marker`). Deletion runs from inside the checked directory
with `find -xdev -delete`, which follows no link and crosses no mount; the root is then removed
with `rmdir`. A removal that cannot finish keeps the marker and the record (`reason=undeletable`),
and a later call completes it. A record is dropped without a removal only when its root is gone:
the nearest folder above the path that still exists must be one that can be searched, so a root
behind a folder that cannot be searched keeps its record. A start in a checkout whose common dir
path holds a control character fails and makes nothing. Anyone who can write both the record and a
marker can already delete as this user, and a forged pair still only reaches a directory with the
exact name pattern.

**Why a copy is not slimmed down.** The harness does not leave dependencies or build output out of
a copy, or link them back to the checkout: a linked dependency folder lets a test write into the
real checkout, workspace links inside it can resolve to the unmutated source (so a mutant could
wrongly appear to survive), and whether build output is needed depends on the project. What keeps
the volume down is that an agent makes one copy per dispatch and can name only the entries its probe
needs, and `copy`'s size limit.

**Where removal is verified.** `end` prints `removed run-id=…` only after `rmdir` of the root
succeeded, the skills put that line in the run's report, and `dev/lock-tests.sh`'s `scratch-end`
and `copy-tree` cases pin it. A stopped or dead run keeps its root by design, until a later `start`
in the same checkout finds it more than 3 days old, and `check-harness.sh` reports the roots that
are still there.

**Honest limits:** that agents copy with `copy` at all, and when `end` is called, are instructions
in the skills and agent files; nothing mechanical checks either, and a copy made by hand, inside or
outside the root, is not detected, whatever its size. A copy includes the checkout's own ignored
files (its `.env` too) and any `.git` below the top level. A symlink with an absolute target still
points there from inside a copy, so a write through it reaches that target. Hard-linked or sparse
files can take more room in a copy than in the source, and then fail the size limit; the limit is
checked once the copy is written. Liveness is decided by the lock, so a run whose
lock was cleared with `release --force` while it was still going is protected only by the 3-day
rule. The operating system may clean the temp folder first; a root that lost its marker is then
reported, not removed. A root that is gone has its record dropped and is not looked for again. A
checkout that was moved or renamed no longer matches its own earlier records, so those roots are
kept and reported; a person deletes each root and its record file
`<git-common-dir>/trail-blazer/scratch/<run-id>`, and the reports go on until the record is gone. The `nested` check reads this checkout's records only,
so another checkout's root made inside one of these (its `TMPDIR` pointing there) goes with it. A
partial removal restarts the 3 days only when it deleted an entry directly under the root. The owner
and mount checks have no fixture. A checkout that never runs again keeps its last kept roots, and
copies made before this script existed carry no marker, so both are yours to delete. On Codex the
script has not been run live. `dev/lock-tests.sh`'s `scratch-` and `copy-` cases pin the script.
