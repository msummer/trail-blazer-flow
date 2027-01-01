#!/usr/bin/env bash
#
# doctor-tests.sh — fixture-based negative-test harness for the CONSUMER doctor
# (bin/check-harness.sh), its scoped-autonomy companion script (bin/check-decision-record.sh),
# (#408) the Codex compatibility installer (bin/codex-setup.sh), and (#427) the launchd-driven
# unattended `codex exec` wrapper (bin/codex-scheduled-run.sh) — and, since #690, the argument
# lists the doctor's copy (and, since #691, check-decision-record.sh's copy) sends to gh through
# bin/forge.sh and its backend (recorded behind a
# wrapper around the unchanged stub) and the doctor's backend (usable or not, and, since #695, the
# line naming what chose it), gh-installed and gh-authenticated
# verdicts, and (#721) the doctor on a GitLab backend with a fake glab: its backend and sign-in lines
# and its merge method, squash, auto-close and CI file checks — not this repo's own gate (that's
# dev/selfcheck.sh + dev/selfcheck-tests.sh). Builds throwaway
# git repos under mktemp, runs a COPY of the real scripts against each, and pins verdicts that
# were previously only hand-verified: the settings.json block, the template-diff scenarios, the
# ratchet's never-execute guarantee, entry_has's allow/deny distinction, the active verdict's
# no-CI note, default-branch guard coverage, the half-activated remediation's file naming, the
# scoped-autonomy declarations (the doctor's verdict block and check-decision-record.sh's
# per-element PASS/FAIL report — a fence-aware, depth-aware scan that requires each declared
# heading to be found nested under the record-section heading (strictly deeper, before the next
# same-or-shallower heading outside a fence — a same-depth heading is not nested) AND to have at
# least one non-blank content line in its in-section span, distinguishing "heading absent" from
# "heading found outside the record section" from "heading found, no content under it";
# counting content under a deeper sub-heading or inside a fenced block; requiring whitespace
# after the heading's '#' run; and tracking backtick- and tilde-fences of any matching length,
# indented up to 3 spaces, closing only on a same-character run at least as long followed by
# nothing but whitespace), the
# post-merge-verification declaration-state line (declared
# count / no-fence WARN / not-declared, with the same never-execute guarantee as the ratchet) and
# its allow-entry check (each declared command's first token against the three-file settings
# allow-list union — .claude/settings.json, .claude/settings.local.json, and the user-level
# settings file, so a grant that lives only in .claude/settings.local.json or the user-level file
# still counts as covered — a pure string comparison, WARN never FAIL when a grant is missing),
# the bare-name toolchain allow-list check and the path-qualified verification interpreter's
# literal-path grant check, both against that same three-file union (#175 — a toolchain grant
# living only in .claude/settings.local.json no longer produces a spurious WARN), the test-suite
# ratchet's fence-aware, depth-aware section slice and fence-delimiter-skipping span hunt (a '#'
# comment inside the fenced block must not truncate it, nor must a bare fence line itself be
# mistaken for the quoted command), the verification baseline's short-SHA-as-prefix compare (an
# abbreviated recorded commit of 7+ hex characters is accepted; fewer is a malformed-value WARN),
# the disableAllHooks: true WARN across the three settings files (#150 — silently disables the
# plugin's git -C guard hook, and every other hook, including (#235) the implementer/verifier
# agent-boundary hook, whose absence is silent rather than a prompt), the
# stale-legacy-'-C'-allow-entry WARN on
# .claude/settings.json (#150 — the entries the guard hook now supersedes), and (#175, ex-#166,
# widened by #179, widened again by #186) the CI action pinning WARN — gated on $merge_effective
# (merge autonomy effectively active: a "Merge autonomy policy" section, or #311's "Autonomy mode"
# implying it for harness PRs only), it lists any `uses:` ref in .github/workflows/*.yml|*.yaml
# AND in any action.yml/action.yaml anywhere in the repo (pruning .git/, node_modules/, and
# .github/workflows/ so a local composite action is found regardless of where it lives, and a
# workflow file literally named action.yml is never double-counted) — local (./…, ../…) and
# docker:// refs excepted in both file classes — not pinned to a full 40-hex commit SHA,
# comment-stripped by line, string comparison only, never executed, (#233) the installed
# harness version report — bin/harness-version.sh's printed "<version> <sha>" line surfaced
# verbatim as a PASS when resolvable, a WARN (never a FAIL) naming the expected fixed path when
# it isn't, (#234, review F4) the branch-protection document's up-to-date strictness — only when
# merge autonomy is effectively active ($merge_effective, same combination as the CI-pinning gate
# above) and a protection document is found (the classic endpoint, or, when that call fails and jq
# is ready, at least one qualifying rule — pull_request, required_status_checks or update — among
# the branch's effective ruleset rules, #418),
# required_status_checks.strict (WARN when not exactly true), the required-status-check-context
# count via max(checks|length, contexts|length) (WARN when zero, including when
# required_status_checks itself is absent), and required PR reviews (informational PASS either
# way) — WARN-only, never FAIL, silent with the mode off and no policy section, and unaffected by
# (never reading) $has_merge_policy/$merge_effective while unset on a repo with no CLAUDE.md at
# all, (#262-2) bin/harness-version.sh's own `.git`-presence guard: run directly (not through the
# doctor), a cache-shaped copy nested inside an enclosing repo with a resolvable HEAD prints
# "<version> -", never that repo's short sha, paired with a non-vacuity control whose plugin root
# is itself the checkout, and (#311) the optional "Autonomy mode" section — validated as a
# combination, not a single flag: PASS off/WARN inert/PASS autonomous (naming the effective
# kickback budget, default 2, bounded 0-3 with a WARN and fallback to the default otherwise), the
# implied widening of merge autonomy above, and, only in autonomous mode, an informational
# permissions.defaultMode PASS reporting a validated bare word (or "(unset)"/"(unrecognised
# value)") per settings file read — never an allow/deny entry, from any of the three files,
# including the user-level one, and (#331, folds in #330) bin/governance-paths.sh — the merge
# floor's governance-path classifier — run directly in its floor mode (base/head object ids), its
# --check mode (a CLAUDE.md's "Governance paths" section) and its --paths mode (the tracker's
# display-only read of paths on stdin, with stdout parity to floor mode), pinning the built-in rules,
# --no-renames, the declared-glob grammar (only the first fenced block, comment/blank lines
# skipped, case-insensitive, final-segment vs whole-path matching, trailing-slash-means-beneath),
# the add-only OR of built-in and declared, the base-tip-only read, the lessons-only exact-set
# compare, every malformed reason token, the base-tree read of a CLAUDE.md symlink (followed one
# hop, or an error) and literal route-parameter brackets, and every fail-closed error path (bad
# arguments before any git call, a git failure, an empty diff, a control-character path) and the
# diff from the single merge base for a head behind the base (base-tip fallback otherwise) — plus the doctor's own
# validation-only wrapper around it (PASS none/declared <n>, WARN malformed/could not validate,
# never FAIL), and (#552) bin/reserve-paths.sh — the Autonomy reserve's mechanical path matcher —
# run directly in both its diff mode (base/head object ids) and its --check mode, pinning the
# written dialect (case fold, unanchored any-depth match, `*` crossing '/', "everything beneath",
# segment alignment, literal route-parameter brackets, --no-renames, a `not reserved:` line that
# diff mode ignores), every unreadable entry and section fault failing closed in both modes, the
# base-tip-only read, the buffered output, every bad-argument and git-failure path, the read-only
# guarantee, and --check's schema classification — plus the doctor's own reserve validator and
# schema WARN around it (never FAIL), (#614, #617) the doctor's contract-file-name check on both
# providers — it reads the index, FAILs a contract git tracks under another case of claude.md, WARNs
# when the listing fails — and (#613) its HEAD symlink probe on both providers — when HEAD's tree
# holds CLAUDE.md as a symlink it runs reserve-paths.sh's diff mode on HEAD and FAILs a link the
# one-hop read rejects, WARNs when the probe cannot conclude — each of which skips both validators
# above on Claude and the reserve validator on Codex, where (#627) the reserve validator also runs — and (#408) bin/codex-setup.sh — the Codex compatibility installer, whose own
# `--check` drift mode is #410's companion, hence living here rather than in a new suite — run
# directly against a fake Codex plugin-cache install (mk_cx_plugin, a copy of this checkout's
# bin/*.sh, agents/*.md and templates/codex.rules) and fixture repos it builds for that purpose
# (mk_cx_repo): write mode and `--check` alike, pinning the generated agent TOMLs' byte-fidelity
# to agents/*.md (name, escaped description, developer_instructions body), the installed rules
# file's allow/forbidden/gated content against templates/repo-settings.json and bin/ themselves,
# contract loading into either an AGENTS.md pointer block or a .codex/config.toml fallback key,
# every `--check` drift token (missing/differs/stale-plugin-path/missing-fallback/
# fallback-conflict/missing-pointer/malformed-pointer/not-a-file), the whitespace/unsupported-
# character path refusals, the not-a-regular-file destination refusal, and the partial-install
# report on an injected (PATH-shimmed) mkdir -p or mv failure — plus the never-writes guarantee
# `--check` makes, and (#410)
# `bin/check-harness.sh --provider codex` — a separate check set from the Claude branch above,
# run against fixtures built by mk_cx_doctor (a copy of THIS checkout's own hooks/hooks.json
# alongside a fake Codex plugin-cache install, plus a repo with the Codex compatibility layer
# already installed via run_cx) and a stub `codex` (build_stub_codex): the numeric (not lexical)
# version-floor compare, whitespace in the plugin/repo path, `codex-setup.sh --check` drift
# relayed verbatim, a bounded `codex app-server` `hooks/list` exchange (an initialize request
# naming this doctor and the plugin version in clientInfo — required before a real app-server
# answers anything else — plus the initialized notification and one hooks/list request, tolerant
# of a notification and a non-JSON line, bounded by up to CODEX_HOOKS_LIST_WAIT + 2 one-second
# polls plus a kill fallback so a hung app-server can never hang this suite) that only ever
# reports hook trust (`trusted`/`managed` pass; anything else, or a hook the plugin ships but
# Codex doesn't load, FAILs; a key is sanitised before it's ever printed; an empty expected-hook
# set — hooks/hooks.json missing, unreadable, or unparseable — FAILs before the exchange even
# starts; never trusts anything itself), the manual-merge report, and the Codex-specific FAIL
# arms on branch protection (a WARN on Claude Code) — plus the Codex run of the reserve validator
# (a malformed WARN, the schema advice only under a "Plan auto-approval policy" section, never a
# governance line), and that every other settings/toolchain/policy line is absent on Codex, and that an unrecognised argument (including a bare --provider with no
# value) exits 2 on both providers, and (#427) bin/codex-scheduled-run.sh — the launchd-driven
# wrapper for one unattended `codex exec` pass, run directly (never through PATH, and never the
# real `codex`) against a fixture repo with the Codex compatibility layer installed via run_cx, a
# stub `codex` (build_stub_sched_codex) and a stub `gh` (build_stub_sched_gh): the CLAUDE_PID
# refusal (even set to empty) before any other side effect, the preflight order (unsafe-path, bad
# timeout env vars, missing tools, codex-setup.sh --check drift, harness-stop.sh's stop/stop-unknown,
# and harness-lock.sh status's free/live-holder/stale-same-host-reclaim), that every sibling is
# resolved from the wrapper's own directory only (a decoy earlier on PATH is never run), the exact
# launch argv and its `< /dev/null` stdin (a sentinel file proves it never reaches the child), the
# watchdog's timeout/kill-grace and that it leaves no orphan, the outcome classification (completed,
# failed, died-mid-run, timed-out, and the `Unattended stop: permission-denied` and `Unattended
# stop: preflight` whole-line matches),
# and the run-record pruning (newest 100 kept, bounded deletion, non-matching entries untouched) —
# plus the narrowed `codex-setup-rules-gated` case this addition requires (the gated allow-rule
# names no longer include a `.sh` FORBIDDEN rule by coincidence), (I3, #428) the wrapper's own
# de-duplicated needs-human tracking issue: the create/repeat/closed-reuse/recovery/
# failing-after-recovery state transitions against a subcommand-aware stub `gh`
# (build_stub_sched_gh's "ok" and "list-only" modes), that the issue body and every comment are
# built only from wrapper-generated fields (never stderr text, a hostname, or an absolute path),
# that a tracking failure appends `tracking=failed:<slug>` and exits 3 instead of the ordinary 0/1,
# and that every gh call the tracking step makes is limited to `issue view`/`issue create`/
# `issue comment`, and (#443) that every one of those gh calls, and harness-stop.sh's own preflight
# query, is bounded by TBF_CODEX_GH_TIMEOUT: a hung stub `gh` is TERM'd then KILL'd (KILL being the
# only signal that can end a call launched from inside `finish`, which ignores TERM/INT), a
# harness-stop.sh timeout folds into its existing exit-4 path, and a tracking-call timeout records
# the matching `failed:<call>-timeout` slug and exits 3, and (#444) the wrapper's own startup PATH
# scrub — `codex-path-*` — that a relative, empty, or leading/trailing/doubled-colon PATH entry is
# refused (`codex-path-relative`), that an entry at or under the repo toplevel is refused however
# it's reached (in-toplevel, a case-variant spelling when the fixture's own filesystem is
# case-insensitive, a symlink from outside pointing in, or the work-tree root discovered upward
# from a subdirectory — `codex-path-repo`), that a `git worktree add` sibling's own gh planted
# under the shared common dir is refused even though it sits outside that worktree's own toplevel
# (`codex-path-common-dir`), that an entry under `/tmp` or `$TMPDIR` is refused however it's
# spelled — the real path, or a symlink alias of it (`codex-path-tmp`) — and that a missing entry
# is dropped silently while a surviving entry is kept in its PHYSICAL form, spelling included,
# never a symlink's own path (`codex-path-safe`), against a per-fixture PATH-scrub seam (mk_sched's
# own rewrite of the wrapper's `slash_tmp` line, plus a per-fixture TMPDIR) that keeps every
# fixture's own stub tree out of the wrapper's own idea of "/tmp".
#
# Usage: bash dev/doctor-tests.sh [-j <n>|--serial] [name-filter]
#   -j <n>       run <n> cases concurrently (a positive integer; an invalid value prints usage
#                on stderr and exits 2).
#   --serial     equivalent to -j 1 — one case at a time, in declared order.
#   name-filter  run only the cases whose name contains this substring, or, written "=<name>", only
#                the case with exactly that name (a non-zero exit if the filter matches nothing).
#   With no -j/--serial, the job count comes from DOCTOR_TESTS_JOBS if set (env var), else from
#   detect_jobs (the host's core count via sysctl/nproc/getconf, clamped to at most 16, falling
#   back to 2 if none answers — see detect_jobs's own comment below). A command-line -j/--serial
#   always wins over DOCTOR_TESTS_JOBS. The resolved count is printed as this run's first stdout
#   line, `== doctor-tests: <N> jobs ==`, so every recorded run states its own concurrency.
#
# Same output contract as dev/selfcheck-tests.sh: one PASS/FAIL line per case, in DECLARED case
# order regardless of which case's child finishes first (see the pool scheduler below), a
# `== summary: N pass, M fail ==` footer, exit 0 iff nothing failed; a filter with no match exits 1.
#
# Concurrency (#616): cases run through the same rolling pool dev/selfcheck-tests.sh uses
# (#336, #472), copied here rather than shared — a shared dev/*.sh library would need its own CI
# step (gate 4.9), and the pool is the target of that suite's own mutant records. The enqueue loop
# (below the cases=() table) only enqueues: it fills the parallel indexed arrays
# job_name/job_fn/job_desc/job_state (1-based, keyed by case_no) and then calls run_pool once, as
# a plain statement in the parent shell — never inside `$( )` or a pipeline, so the pass/fail
# counters it advances are the parent's own. run_pool loops calling fill_slots (launches
# `dispatch_case ... &` into any free slot, so a new case starts as soon as a running one finishes,
# never waiting for a batch to drain), reap_slots (a slot is finished once its .verdict file
# exists or its pid is no longer alive per `kill -0`; bash 3.2 has no `wait -n`, so completion is
# polled in short `sleep 0.1` slices) and print_ready (collects and prints every already-done case
# starting at next_print, IN DECLARED ORDER, stopping at the first case that isn't done yet — so
# output order and the totals never depend on completion order).
#
# Each case runs in its own child, through run_case: __ok, __why, doctor_out, doctor_rc,
# sched_overran and every other global a case function sets live and die in that child, and the
# parent's pass/fail come only from the per-case verdict files. A dispatch_case child writes
# run_case's captured stdout/stderr to $resdir/<idx>.out / <idx>.err, and "pass" or "fail" to
# $resdir/<idx>.verdict as its LAST action, so a child that dies before reporting leaves that file
# absent: it is reported as a FAIL naming the case and stating it produced no verdict, and is
# counted as a failure, never silently omitted. Every child's FIRST statement is `trap - EXIT`,
# kept as insurance so a child that exits can never race cleanup()'s `rm -rf "$tmpbase"` against a
# sibling still writing under it. $resdir is a subdirectory of the suite's one mktemp -d root.
# With jobs=1 there is one slot, so --serial runs the identical launch/reap/print code path, one
# case at a time. A case's stderr is replayed after its stdout, not interleaved live.
#
# No per-case timeout exists in the pool (BSD has no portable `timeout`): a case that hangs on a
# path with no deadline of its own still holds the whole suite — print_ready cannot cross a
# not-yet-done case — while the other slots keep launching and finishing cases around it. The
# rows that run the scheduled-run wrapper with real timeouts bound themselves (wait_deadline,
# sched_collect), as they always have. The four harness-* self-tests below (harness-internal,
# never cases=() rows) prove exactly these properties mechanically — three through an
# env-var-injected DOCTOR_TESTS_FAULT, a `die:<case>` fault (a dead case is counted as a FAIL), a
# `slow:<case>` fault (declared order survives an out-of-order finish), a `fail:<case>` fault (a
# case whose verdict is fail is replayed, tallied and exits 1), and harness-cli, through the
# command line and DOCTOR_TESTS_JOBS, the CLI's precedence, banner and usage handling — and prove
# nothing beyond them: not every real death mode, not scheduling
# behaviour under an externally loaded host, and not that a freed slot is refilled by a later case
# rather than after a batch drains (a barrier regression would only slow the suite).
#
# Every write happens under one `mktemp -d` root, removed via an EXIT trap, and this repo's own .git
# is never opened, apart from the run's line in the local suite log (dev/local/run-log.sh).
# Each fixture gets its OWN copy of bin/check-harness.sh + its template (the
# doctor derives the template path from $0, so "template missing" is otherwise untestable
# against the real tree); every run points HOME/CLAUDE_CONFIG_DIR into the fixture and prepends
# a stub `gh` (offline, deterministic, FAIL-free) to PATH, so a developer's real
# ~/.claude/settings.json or gh session can never leak into a verdict. Every `--provider codex`
# run also isolates CODEX_HOME into the fixture and puts a stub `codex` first on PATH (or, for
# the tool-absence cases, uses a codex-free tool farm with no fallback to the real PATH at all),
# so a developer's real Codex install can never leak into a verdict either. The `crlf-jq-*` cases
# (#674) additionally put a CR-appending stub `jq` first on the fixture PATH.
#
# Prose coupling: the doctor has no verdict ids, so cases pin short, ASCII-only verdict STEMS
# (stop before its em dashes) plus machine-derived payloads — settings.json is always derived
# from the real template via jq, and the stub gh's labels come from bin/setup-labels.sh via the
# same sed idiom dev/selfcheck.sh's 4.6 uses. The stems themselves are the one hand-typed
# coupling left.
set -uo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"

# The local suite log (#826): one line for this run.
. "$root/dev/local/run-log.sh"
runlog_start "$@"

# detect_jobs — the default worker count when neither -j/--serial nor DOCTOR_TESTS_JOBS is given.
# Tries, in order, `sysctl -n hw.ncpu`, `nproc`, `getconf _NPROCESSORS_ONLN`, each command
# -v-guarded first and its own output digits-validated (empty, non-digit, or "0" output is
# treated as "this probe didn't answer", never trusted) — the chain is safe by construction: a
# probe that is absent or prints a non-number is simply skipped, so correctness never depends on
# which probe exists on which platform. The first digits-only, >=1 answer wins; if none of the
# three answers, falls back to 2. The winning value is then clamped to at most 16. Prints the
# resolved count, nothing else, on stdout.
detect_jobs() {
  local n=""
  if [ -z "$n" ] && command -v sysctl >/dev/null 2>&1; then
    n="$(sysctl -n hw.ncpu 2>/dev/null)"
    case "$n" in ''|*[!0-9]*|0) n="" ;; esac
  fi
  if [ -z "$n" ] && command -v nproc >/dev/null 2>&1; then
    n="$(nproc 2>/dev/null)"
    case "$n" in ''|*[!0-9]*|0) n="" ;; esac
  fi
  if [ -z "$n" ] && command -v getconf >/dev/null 2>&1; then
    n="$(getconf _NPROCESSORS_ONLN 2>/dev/null)"
    case "$n" in ''|*[!0-9]*|0) n="" ;; esac
  fi
  [ -n "$n" ] || n=2
  [ "$n" -le 16 ] || n=16
  printf '%s' "$n"
}

usage_die() {
  echo "usage: dev/doctor-tests.sh [-j <n>|--serial] [name-filter] -- $1" >&2
  exit 2
}

# Option parsing: -j <n> / --serial / -h|--help, consumed before the positional filter. A case
# name never starts with '-' (see the cases=() table below), so a leading-dash filter needs no
# support — any other dash-prefixed token is an unknown option, not a filter. Precedence: a
# command-line -j/--serial flag > DOCTOR_TESTS_JOBS > detect_jobs. All of this runs before the
# mktemp -d below, so a usage error creates nothing.
jobs_flag=""
while [ "$#" -gt 0 ]; do
  case "$1" in
    -h|--help)
      cat <<'EOF'
usage: dev/doctor-tests.sh [-j <n>|--serial] [name-filter]

  -j <n>       run <n> cases concurrently (a positive integer)
  --serial     equivalent to -j 1 -- one case at a time, in declared order
  name-filter  run only the cases whose name contains this substring, or, written "=<name>",
               only the case with exactly that name

With no name-filter, runs every case. DOCTOR_TESTS_JOBS overrides the detected default when
neither -j nor --serial is given.
EOF
      exit 0
      ;;
    -j)
      shift
      jobs_flag="${1:-}"
      case "$jobs_flag" in
        ''|*[!0-9]*|0) usage_die "-j requires a positive integer, got '${1:-}'" ;;
      esac
      shift
      ;;
    --serial)
      jobs_flag=1
      shift
      ;;
    -*)
      usage_die "unknown option: $1"
      ;;
    *)
      break
      ;;
  esac
done
filter="${1:-}"
# matches_filter NAME: "=<name>" selects exactly that case; anything else is a substring match.
matches_filter() {
  case "$filter" in
    =*) [ "$1" = "${filter#=}" ] ;;
    *) case "$1" in *"$filter"*) return 0 ;; *) return 1 ;; esac ;;
  esac
}

if [ -n "$jobs_flag" ]; then
  jobs="$jobs_flag"
elif [ -n "${DOCTOR_TESTS_JOBS:-}" ]; then
  jobs="$DOCTOR_TESTS_JOBS"
  case "$jobs" in
    ''|*[!0-9]*|0) usage_die "DOCTOR_TESTS_JOBS must be a positive integer, got '$jobs'" ;;
  esac
else
  jobs="$(detect_jobs)"
fi

tmpbase="$(mktemp -d)"
resdir="$tmpbase/results"
mkdir -p "$resdir"
cleanup() {
  wait
  if [ -n "$tmpbase" ] && [ -d "$tmpbase" ]; then
    rm -rf "$tmpbase"
  fi
}
trap cleanup EXIT

if ! command -v jq >/dev/null 2>&1; then
  echo "  FAIL  jq not installed — required to derive fixture settings.json variants from templates/repo-settings.json"
  exit 1
fi

echo "== doctor-tests: $jobs jobs =="

# Captured before any PATH is handed to a fixture run — this process's own PATH is never
# mutated, only passed as an explicit PATHVAL to run_doctor's subprocess.
bash_bin="$(command -v bash)"
# The real jq, captured once for the CR-appending stub (#674); the jq-presence check above has
# already exited if it is missing.
real_jq="$(command -v jq)"

pass=0; fail=0
case_ok()  { echo "  PASS  $1 — $2"; pass=$((pass+1)); }
case_bad() { echo "  FAIL  $1 — $2"; fail=$((fail+1)); runlog_fail "$1"; }

# ---------------------------------------------------------------------------------------------
# Fixture builders.

# The forge.sh allow entries the skills' move added to the settings template, and the host CLI
# entries it removed. Spelled here by hand, so the cases that expect them do not derive their
# expectation from the file under test.
forge_move_entries=()
for v in "issue create" "issue comment" "issue label-add" "issue label-remove" "issue block" \
         "auth check" "repo info" "change list" "change view" "change checks" "change create" \
         "change edit" "change update-branch" "ci runs" "ci run-log"; do
  forge_move_entries+=("Bash(forge.sh $v:*)")
done
host_cli_entries=()
for v in "auth status" "issue list" "issue view" "issue create" "issue comment" "issue edit" \
         "label list" "label create" "label edit" "pr checks" "pr create" "pr edit" "pr list" \
         "pr update-branch" "pr view" "repo view" "run list" "run view"; do
  host_cli_entries+=("Bash(gh $v:*)")
done

# write_settings DIR MODE — derives DIR/.claude/settings.json from the REAL
# templates/repo-settings.json via jq, so drift/merge payloads stay meaningful (never a
# hand-typed JSON blob that could drift from the template's actual shape).
write_settings() {
  local dir="$1" mode="$2" tmpl="$root/templates/repo-settings.json" out="$1/.claude/settings.json"
  case "$mode" in
    verbatim)
      jq '.' "$tmpl" > "$out" ;;
    unparseable)
      jq '.' "$tmpl" > "$out"
      printf '\nthis line is not valid JSON and breaks the parse\n' >> "$out" ;;
    no-ask)
      # A file from before the template carried an ask list (#761): allow and deny are current.
      jq 'del(.permissions.ask)' "$tmpl" > "$out" ;;
    drift)
      jq '.permissions.allow |= map(select(. != "Bash(git commit:*)")) |
          .permissions.deny  |= map(select(. != "Bash(git -C * clean*)"))' "$tmpl" > "$out" ;;
    merge-deny-lifted)
      # Both merge denies lifted: either one alone still reads as "denied".
      jq '.permissions.deny |= map(select(. != "Bash(gh pr merge:*)" and . != "Bash(forge.sh change merge:*)"))' "$tmpl" > "$out" ;;
    merge-allow-only)
      jq '.permissions.deny  |= map(select(. != "Bash(gh pr merge:*)" and . != "Bash(forge.sh change merge:*)")) |
          .permissions.allow += ["Bash(forge.sh change merge:*)"]' "$tmpl" > "$out" ;;
    merge-mention-only)
      jq '.permissions.deny |= map(select(. != "Bash(gh pr merge:*)" and . != "Bash(forge.sh change merge:*)")) |
          . + {".env.NOTE": "mentions Bash(forge.sh change merge:*) here only, never in permissions.allow"}' "$tmpl" > "$out" ;;
    merge-old-allow-only)
      # Both denies lifted, but the only merge allow is the one for the command the merge pass no
      # longer runs.
      jq '.permissions.deny  |= map(select(. != "Bash(gh pr merge:*)" and . != "Bash(forge.sh change merge:*)")) |
          .permissions.allow += ["Bash(gh pr merge:*)"]' "$tmpl" > "$out" ;;
    pre-upgrade|pre-upgrade-capped)
      # A consumer's file from before the skills moved onto forge.sh: none of the added forge.sh
      # entries, and the host CLI's own entries instead. pre-upgrade-capped also lacks eight
      # non-forge template entries, so the doctor's cap on those has something to cut.
      local drop_git='[]'
      [ "$mode" = "pre-upgrade-capped" ] && drop_git='["status","fetch","pull","checkout","switch","branch","add","commit"]'
      jq --argjson new "$(printf '%s\n' "${forge_move_entries[@]}" | jq -R . | jq -s .)" \
         --argjson old "$(printf '%s\n' "${host_cli_entries[@]}" | jq -R . | jq -s .)" \
         --argjson git "$drop_git" \
        '($new + ($git | map("Bash(git " + . + ":*)"))) as $gone |
         .permissions.allow |= (map(select(. as $e | ($gone | index($e)) == null)) + $old)' "$tmpl" > "$out" ;;
    verify-path-grant)
      # Drops the bare "Bash(pytest:*)" template entry and replaces it with a literal-path grant
      # for THIS fixture's own venv interpreter (same $dir the CLAUDE.md fenced block's token is
      # built from — see mk_repo's verify-path-python variant) — deliberate, so the case proves
      # the path grant alone satisfies the Python toolchain check, with no bare-name entry left
      # to pass it by coincidence. This also re-raises the pre-existing allow-drift WARN (a
      # template entry is now missing); that WARN is expected and deliberately unasserted by the
      # cases that use this mode.
      jq --arg e "Bash($dir/.venv/bin/python:*)" \
        '.permissions.allow |= (map(select(. != "Bash(pytest:*)")) + [$e])' "$tmpl" > "$out" ;;
    postdeploy-grant)
      # merge-allow-only plus a grant for the boobytrap command the merge-postdeploy variant's
      # fenced block declares, so the post-merge allow-entry check (#138/#142) finds every
      # declared token covered.
      jq '.permissions.deny  |= map(select(. != "Bash(gh pr merge:*)" and . != "Bash(forge.sh change merge:*)")) |
          .permissions.allow += ["Bash(forge.sh change merge:*)", "Bash(tbf-boobytrap:*)"]' "$tmpl" > "$out" ;;
    stale-c-allow)
      # #150 deleted the nine `Bash(git -C * <sub> *)` allow entries from the live template, so
      # this fixture re-adds two of them by hand (necessarily a literal here — $tmpl no longer
      # carries any to copy from) to prove the doctor's stale-entry WARN fires on a repo that
      # never re-synced its settings.json after picking up the guard hook.
      jq '.permissions.allow += ["Bash(git -C * status *)", "Bash(git -C * push *)"]' "$tmpl" > "$out" ;;
    no-python-tool)
      # Drops the template's only Python-family entry so the bare-name toolchain check's Python
      # marker fails to match .claude/settings.json alone — a fixture then grants
      # "Bash(pytest:*)" only in .claude/settings.local.json (#175). Same note as
      # verify-path-grant above: this re-raises the pre-existing allow-drift WARN (a template
      # entry is now missing); that WARN is expected and deliberately unasserted by the cases
      # that use this mode.
      jq '.permissions.allow |= map(select(. != "Bash(pytest:*)"))' "$tmpl" > "$out" ;;
  esac
}

# mk_repo NAME VARIANT MODE — builds a fixture under $tmpbase/NAME: a fresh git repo with a
# fake, local-only origin remote, a private copy of the doctor + its template (own bin/ +
# templates/), home/ + claudecfg/ for HOME/CLAUDE_CONFIG_DIR isolation, a CLAUDE.md with a
# Verification heading plus VARIANT's optional policy section (merge|ratchet|none for base), and
# .claude/settings.json via write_settings — unless MODE is "missing". Prints the fixture path.
mk_repo() {
  local name="$1" variant="$2" mode="$3"
  local dir="$tmpbase/$name"
  mkdir -p "$dir/bin" "$dir/templates" "$dir/.claude" "$dir/home" "$dir/claudecfg"
  (cd "$dir" && git init -q && git remote add origin https://example.invalid/acme/demo.git)
  cp "$root/bin/check-harness.sh" "$dir/bin/check-harness.sh"
  chmod +x "$dir/bin/check-harness.sh"
  cp "$root/bin/check-decision-record.sh" "$dir/bin/check-decision-record.sh"
  chmod +x "$dir/bin/check-decision-record.sh"
  cp "$root/bin/harness-version.sh" "$dir/bin/harness-version.sh"
  chmod +x "$dir/bin/harness-version.sh"
  cp "$root/bin/governance-paths.sh" "$dir/bin/governance-paths.sh"
  chmod +x "$dir/bin/governance-paths.sh"
  cp "$root/bin/reserve-paths.sh" "$dir/bin/reserve-paths.sh"
  chmod +x "$dir/bin/reserve-paths.sh"
  cp "$root/bin/harness-scratch.sh" "$dir/bin/harness-scratch.sh"
  chmod +x "$dir/bin/harness-scratch.sh"
  cp "$root/bin/integration-base.sh" "$dir/bin/integration-base.sh"
  chmod +x "$dir/bin/integration-base.sh"
  cp "$root/bin/forge.sh" "$dir/bin/forge.sh"
  chmod +x "$dir/bin/forge.sh"
  cp "$root/bin/forge-github.sh" "$dir/bin/forge-github.sh"
  chmod +x "$dir/bin/forge-github.sh"
  mkdir -p "$dir/.claude-plugin"
  cp "$root/.claude-plugin/plugin.json" "$dir/.claude-plugin/plugin.json"
  cp "$root/templates/repo-settings.json" "$dir/templates/repo-settings.json"
  {
    printf '# CLAUDE.md\n\n## Verification\n\nRun `true` to verify. (fixture stub)\n'
    case "$variant" in
      merge)   printf '\n## Merge autonomy policy\n\nThe cycle may merge fixture PRs. (fixture stub policy)\n' ;;
      ratchet) printf '\n## Test-suite ratchet policy\n\nMeasure with `tbf-boobytrap --cov`. (fixture stub policy)\n' ;;
      ratchet-fenced)
        # Fence-aware-slice + fence-delimiter-skip regression pin (#137/#142,
        # .claude/LESSONS.md 2026-08-21): the "# a comment ..." line sits BETWEEN two data lines
        # inside the fenced block (not a heading, even though it starts with '#'), and the
        # backtick-quoted measurement command comes AFTER the fenced block closes — if it came
        # first, the old non-fence-aware slice would find it too and this case would not be a
        # regression pin.
        cat <<'EOF'

## Test-suite ratchet policy

Example measurement output:

```
lines 100
# a comment between two data lines
lines 200
```

Measure with `tbf-boobytrap --cov`. (fixture stub policy)
EOF
        ;;
      merge-postdeploy)
        # The fenced block's "# comment" line between two commands is the fence-awareness pin
        # .claude/LESSONS.md requires: a non-fence-aware section slice would read it as a
        # heading-shaped line and truncate before "tbf-boobytrap --health", undercounting the
        # declared-state line's non-blank-line count (3, not 2).
        cat <<'EOF'

## Merge autonomy policy

The cycle may merge fixture PRs. (fixture stub policy)

### Post-merge verification

```
tbf-boobytrap --smoke
# comment
tbf-boobytrap --health
```
EOF
        ;;
      merge-postdeploy-nofence)
        cat <<'EOF'

## Merge autonomy policy

The cycle may merge fixture PRs. (fixture stub policy)

### Post-merge verification

Prose only — a fenced block was never added.
EOF
        ;;
      verify-path-python)
        # No heading of its own: lands inside the base "## Verification" section above. The
        # interpreter token is built from $dir with printf, not a quoted heredoc, so it expands
        # (a quoted heredoc would emit the literal string "$dir"). The "# comment" line between
        # "pytest -q" and the path-qualified interpreter is the same fence-awareness pin as
        # merge-postdeploy's, for the verification-scope slice.
        printf '\n```\npytest -q\n# comment\n%s/.venv/bin/python -m pytest\n```\n' "$dir"
        ;;
      verify-bare-python)
        printf '\n```\npytest -q\n```\n'
        ;;
      scoped)
        cat <<'EOF'

## Autonomy reserve
```
CLAUDE.md
.claude/**
```

## Autonomy decision record
```
grant-label: scoped-autonomy
record-section: Binding decisions
element: Escalation triggers
element: Migration posture
element: Worked example
```
EOF
        ;;
      scoped-record-only)
        cat <<'EOF'

## Autonomy decision record
```
grant-label: scoped-autonomy
record-section: Binding decisions
element: Escalation triggers
element: Migration posture
element: Worked example
```
EOF
        ;;
      record-comment)
        cat <<'EOF'

## Autonomy decision record
```
grant-label: scoped-autonomy
record-section: Binding decisions
element: Escalation triggers
# the two below were added 2026-08
element: Migration posture
element: Rollback plan
```
EOF
        ;;
      autonomy)
        # (#311) mode: autonomous, no explicit kickback-budget -> the doctor's own default (2).
        cat <<'EOF'

## Autonomy mode
```
mode: autonomous
```
EOF
        ;;
      autonomy-budget)
        cat <<'EOF'

## Autonomy mode
```
mode: autonomous
kickback-budget: 3
```
EOF
        ;;
      autonomy-badbudget)
        cat <<'EOF'

## Autonomy mode
```
mode: autonomous
kickback-budget: 9
```
EOF
        ;;
      autonomy-unfenced)
        # (#311) `mode: autonomous` as a bare line OUTSIDE the fence, with the fence saying
        # `mode: manual` -> inert: only the first fenced block is read, so the mode fails closed.
        cat <<'EOF'

## Autonomy mode
mode: autonomous
```
mode: manual
```
EOF
        ;;
      autonomy-inert)
        # (#311) a section present but with no 'mode: autonomous' line -> inert, same as absent.
        cat <<'EOF'

## Autonomy mode
```
mode: manual
```
EOF
        ;;
      gov-declared)
        # (#331) a well-formed "Governance paths" section: three globs, a '#'-prefixed comment
        # line between two of them (must not be counted).
        cat <<'EOF'

## Governance paths
```
docs/policies/
# CI and bots
Jenkinsfile
.gitlab-ci.yml
```
EOF
        ;;
      gov-empty)
        # (#331) a fenced block with no globs at all (blank lines and a comment only) -> no-globs.
        cat <<'EOF'

## Governance paths
```
# nothing declared here yet

```
EOF
        ;;
      gov-unterminated)
        # (#331) an opening fence that is never closed -> unterminated-fence.
        cat <<'EOF'

## Governance paths
```
Jenkinsfile
EOF
        ;;
      gov-leading-slash)
        # (#331) a glob starting '/' -> leading-slash.
        cat <<'EOF'

## Governance paths
```
/Jenkinsfile
```
EOF
        ;;
    esac
  } > "$dir/CLAUDE.md"
  [ "$mode" = missing ] || write_settings "$dir" "$mode"
  printf '%s' "$dir"
}

# seed_commit DIR — records a local identity with gpgsign off (same idiom as
# dev/cleanup-tests.sh:66-78, so CI runners with no global git identity work), forces the branch
# name to "main" before the first commit (portable regardless of the machine's
# init.defaultBranch — a no-op on later calls, since HEAD already points there), and creates one
# empty commit. May be called more than once per fixture to build a short history. Prints the new
# HEAD SHA.
seed_commit() {
  local dir="$1"
  (
    cd "$dir" &&
    git config user.name "doctor-tests" &&
    git config user.email "doctor-tests@example.invalid" &&
    git config commit.gpgsign false &&
    git symbolic-ref HEAD refs/heads/main &&
    git commit -q --allow-empty -m "fixture commit"
  ) >/dev/null
  (cd "$dir" && git rev-parse HEAD)
}

# point_origin_ref DIR SHA — makes `git rev-parse origin/main` resolve entirely offline by
# writing the remote-tracking ref directly. No bare clone, push, or fetch is needed: mk_repo's
# origin URL (https://example.invalid/acme/demo.git) is deliberately unreachable, and this never
# touches it.
point_origin_ref() {
  local dir="$1" sha="$2"
  (cd "$dir" && git update-ref refs/remotes/origin/main "$sha")
}

# mk_gov_repo NAME (#331) — a bare fixture git repo for bin/governance-paths.sh's floor-mode
# cases, under $tmpbase/NAME: no doctor/settings/CLAUDE.md boilerplate (unlike mk_repo above) —
# each gov-* case writes its own CLAUDE.md and other fixture files directly, then commits with
# gov_commit below. Same local-identity idiom as seed_commit. Prints the fixture path.
mk_gov_repo() {
  local name="$1"
  local dir="$tmpbase/$name"
  mkdir -p "$dir"
  (
    cd "$dir" &&
    git init -q &&
    git config user.name "doctor-tests" &&
    git config user.email "doctor-tests@example.invalid" &&
    git config commit.gpgsign false &&
    git symbolic-ref HEAD refs/heads/main
  ) >/dev/null
  printf '%s' "$dir"
}

# gov_commit DIR (#331) — stages everything under DIR and commits; prints the new HEAD SHA. May be
# called more than once per fixture to build a short history (same pattern as seed_commit).
gov_commit() {
  local dir="$1"
  (cd "$dir" && git add -A && git commit -q -m "fixture commit") >/dev/null
  (cd "$dir" && git rev-parse HEAD)
}

# write_baseline DIR SHA_TEXT [BRANCH_LINE] — writes DIR/.claude/BASELINE.md in harness-setup's documented
# shape (skills/harness-setup/SKILL.md), with the '- commit:' line carrying trailing prose after
# the SHA text (the real-world #141 report showed exactly this shape, and the doctor's `sed`
# extraction is tolerant of it), and appends .claude/BASELINE.md to DIR/.gitignore so the
# fixture also takes the gitignored-PASS branch instead of the unrelated "not gitignored" WARN.
write_baseline() {
  local dir="$1" sha_text="$2" branch_line="${3-- branch: main}"
  cat > "$dir/.claude/BASELINE.md" <<EOF
# Verification baseline (harness-maintained)

The last known-green run of the project's verification commands on the default branch,
on THIS machine. Written by harness-setup; refreshed automatically by the
issue-implementer / issue-cycle pre-flight whenever the default branch moves past the
recorded commit. Machine-local — keep it gitignored. Do not edit by hand.

- commit: $sha_text (fixture stub)
$branch_line
- date: 2026-01-01
- results:
  - \`true\`: pass
EOF
  printf '.claude/BASELINE.md\n' >> "$dir/.gitignore"
}

# build_stub_gh DIR [BRANCH] [EXTRA_LABEL] [PROTECTION_MODE] — a deterministic, offline gh: auth
# always succeeds; repo view returns the fixture's fake nameWithOwner and BRANCH (default "main")
# as defaultBranchRef; label list returns the lifecycle labels (extracted from
# bin/setup-labels.sh via the same sed idiom dev/selfcheck.sh's 4.6 uses — no second hard-coded
# copy) plus EXTRA_LABEL, if given (so a fixture repo can "have" a scoped-autonomy grant label);
# issue view returns DIR/gh-issue-body.json verbatim (a case writes that file before calling
# check-decision-record.sh against this stub); api (branch protection) serves DIR/gh-protection.json
# and exits 0, EXCEPT PROTECTION_MODE "fail", which exits 1 with no document (the pre-#234
# behaviour), and EXCEPT a "rules-*" PROTECTION_MODE (#418, see below), whose api arm dispatches on
# the requested path instead. PROTECTION_MODE (default "healthy") selects which document api
# serves — healthy (required_status_checks.strict true, one entry each in checks/contexts,
# required_pull_request_reviews present — modelled on a live `gh api
# .../branches/main/protection` response, LESSON 2026-09-01(c)), strict-false (strict false,
# checks/contexts non-empty, required_pull_request_reviews absent), zero-contexts (strict true,
# checks/contexts both empty), no-status-checks (required_status_checks key itself absent), fail
# (see above), or a "rules-*" mode that pins the #418 ruleset fallback: except in rules-403 (below),
# the classic `branches/<b>/protection` path always fails (404 body, exit 1) and only the
# `rules/branches/<b>?per_page=100` path answers, modelled on the verified vercel/next.js element
# shape (each element carries ruleset_source_type/ruleset_source/ruleset_id) — rules-healthy
# (deletion, non_fast_forward, a qualifying pull_request rule, and a qualifying
# required_status_checks rule, strict true, two contexts), rules-multi (two qualifying
# required_status_checks rules, one org-sourced and strict false with one context, one
# repo-sourced and strict true with two contexts — the strict-false element comes first on
# purpose — plus a non-qualifying deletion rule, no pull_request), rules-no-checks (deletion,
# non_fast_forward only — no qualifying rule), rules-empty (`[]`), rules-pr-only (a single
# qualifying pull_request rule, no required_status_checks rule at all), rules-update-only (a
# single qualifying update rule, no required_status_checks or pull_request rule), rules-exit1 (the
# rules path prints rules-healthy's qualifying array but exits 1 — only the call's exit status can
# reject it), and rules-403 (both the classic and the rules path answer 403, modelled on a live
# `gh api` 403 response, which prints its JSON body to stdout and exits 1). Making "healthy" the
# default means every one of the
# ~60 pre-#234 fixtures that reaches the branch-protection section now gets PASS lines there
# instead of the ad hoc empty-body WARNs an unparsed document produced before this stub understood
# protection documents at all — FAIL-free by design either way — no real network call, no
# gh-driven FAIL, ever, which is what makes the WARN-never-affects-exit pin (drift-missing-entries)
# meaningful.
build_stub_gh() {
  local dir="$1" branch="${2:-main}" extra_label="${3:-}" protection="${4:-healthy}"
  mkdir -p "$dir"
  sed -nE 's/^create_or_update "([^"]+)".*/\1/p' "$root/bin/setup-labels.sh" | sort -u > "$dir/gh-labels.txt"
  [ -n "$extra_label" ] && printf '%s\n' "$extra_label" >> "$dir/gh-labels.txt"
  case "$protection" in
    healthy)
      printf '%s\n' '{"url":"https://api.github.com/repos/acme/demo/branches/main/protection","required_status_checks":{"url":"https://api.github.com/repos/acme/demo/branches/main/protection/required_status_checks","strict":true,"contexts":["selfcheck","selfcheck-macos"],"contexts_url":"https://api.github.com/repos/acme/demo/branches/main/protection/required_status_checks/contexts","checks":[{"context":"selfcheck","app_id":15368},{"context":"selfcheck-macos","app_id":15368}]},"required_pull_request_reviews":{"url":"https://api.github.com/repos/acme/demo/branches/main/protection/required_pull_request_reviews","dismiss_stale_reviews":false,"require_code_owner_reviews":false,"require_last_push_approval":false,"required_approving_review_count":0},"enforce_admins":{"url":"https://api.github.com/repos/acme/demo/branches/main/protection/enforce_admins","enabled":false}}' \
        > "$dir/gh-protection.json" ;;
    strict-false)
      printf '%s\n' '{"url":"https://api.github.com/repos/acme/demo/branches/main/protection","required_status_checks":{"url":"https://api.github.com/repos/acme/demo/branches/main/protection/required_status_checks","strict":false,"contexts":["selfcheck","selfcheck-macos"],"contexts_url":"https://api.github.com/repos/acme/demo/branches/main/protection/required_status_checks/contexts","checks":[{"context":"selfcheck","app_id":15368},{"context":"selfcheck-macos","app_id":15368}]},"enforce_admins":{"url":"https://api.github.com/repos/acme/demo/branches/main/protection/enforce_admins","enabled":false}}' \
        > "$dir/gh-protection.json" ;;
    zero-contexts)
      printf '%s\n' '{"url":"https://api.github.com/repos/acme/demo/branches/main/protection","required_status_checks":{"url":"https://api.github.com/repos/acme/demo/branches/main/protection/required_status_checks","strict":true,"contexts":[],"contexts_url":"https://api.github.com/repos/acme/demo/branches/main/protection/required_status_checks/contexts","checks":[]},"required_pull_request_reviews":{"url":"https://api.github.com/repos/acme/demo/branches/main/protection/required_pull_request_reviews","dismiss_stale_reviews":false,"require_code_owner_reviews":false,"require_last_push_approval":false,"required_approving_review_count":0},"enforce_admins":{"url":"https://api.github.com/repos/acme/demo/branches/main/protection/enforce_admins","enabled":false}}' \
        > "$dir/gh-protection.json" ;;
    no-status-checks)
      printf '%s\n' '{"url":"https://api.github.com/repos/acme/demo/branches/main/protection","enforce_admins":{"url":"https://api.github.com/repos/acme/demo/branches/main/protection/enforce_admins","enabled":false}}' \
        > "$dir/gh-protection.json" ;;
    fail) : ;;
    rules-healthy|rules-exit1)
      printf '%s\n' '[{"type":"deletion","ruleset_source_type":"Repository","ruleset_source":"acme/demo","ruleset_id":1,"parameters":{}},{"type":"non_fast_forward","ruleset_source_type":"Repository","ruleset_source":"acme/demo","ruleset_id":1,"parameters":{}},{"type":"pull_request","ruleset_source_type":"Repository","ruleset_source":"acme/demo","ruleset_id":1,"parameters":{"required_approving_review_count":0,"dismiss_stale_reviews_on_push":false,"require_code_owner_review":false,"require_last_push_approval":false,"required_review_thread_resolution":false}},{"type":"required_status_checks","ruleset_source_type":"Repository","ruleset_source":"acme/demo","ruleset_id":1,"parameters":{"strict_required_status_checks_policy":true,"do_not_enforce_on_create":false,"required_status_checks":[{"context":"selfcheck","integration_id":15368},{"context":"selfcheck-macos","integration_id":15368}]}}]' \
        > "$dir/gh-rules.json" ;;
    rules-multi)
      printf '%s\n' '[{"type":"required_status_checks","ruleset_source_type":"Organization","ruleset_source":"acme","ruleset_id":2,"parameters":{"strict_required_status_checks_policy":false,"do_not_enforce_on_create":false,"required_status_checks":[{"context":"selfcheck","integration_id":15368}]}},{"type":"required_status_checks","ruleset_source_type":"Repository","ruleset_source":"acme/demo","ruleset_id":3,"parameters":{"strict_required_status_checks_policy":true,"do_not_enforce_on_create":false,"required_status_checks":[{"context":"selfcheck","integration_id":15368},{"context":"lint","integration_id":15368}]}},{"type":"deletion","ruleset_source_type":"Repository","ruleset_source":"acme/demo","ruleset_id":3,"parameters":{}}]' \
        > "$dir/gh-rules.json" ;;
    rules-no-checks)
      printf '%s\n' '[{"type":"deletion","ruleset_source_type":"Repository","ruleset_source":"acme/demo","ruleset_id":4,"parameters":{}},{"type":"non_fast_forward","ruleset_source_type":"Repository","ruleset_source":"acme/demo","ruleset_id":4,"parameters":{}}]' \
        > "$dir/gh-rules.json" ;;
    rules-empty)
      printf '%s\n' '[]' > "$dir/gh-rules.json" ;;
    rules-pr-only)
      printf '%s\n' '[{"type":"pull_request","ruleset_source_type":"Repository","ruleset_source":"acme/demo","ruleset_id":5,"parameters":{"required_approving_review_count":1,"dismiss_stale_reviews_on_push":false,"require_code_owner_review":false,"require_last_push_approval":false,"required_review_thread_resolution":false}}]' \
        > "$dir/gh-rules.json" ;;
    rules-update-only)
      printf '%s\n' '[{"type":"update","ruleset_source_type":"Repository","ruleset_source":"acme/demo","ruleset_id":6,"parameters":{"update_allows_fetch_and_merge":false}}]' \
        > "$dir/gh-rules.json" ;;
    rules-403) : ;;
  esac
  { printf '#!%s\n' "$bash_bin"; cat <<'EOF'
case "$1" in
  auth) exit 0 ;;
EOF
  printf '  repo) case "$*" in *nameWithOwner*) echo acme/demo ;; *) echo %s ;; esac; exit 0 ;;\n' "$branch"
  printf '  label) cat "%s/gh-labels.txt"; exit 0 ;;\n' "$dir"
  printf '  issue) cat "%s/gh-issue-body.json"; exit 0 ;;\n' "$dir"
  case "$protection" in
    fail)
      printf '  api) exit 1 ;;\n  *) exit 1 ;;\nesac\n' ;;
    rules-403)
      cat <<EOF
  api) case "\$2" in
    "repos/acme/demo/branches/$branch/protection") printf '%s' '{"message":"Upgrade to GitHub Pro or make this repository public to enable this feature.","status":"403"}'; exit 1 ;;
    "repos/acme/demo/rules/branches/$branch?per_page=100") printf '%s' '{"message":"Upgrade to GitHub Pro or make this repository public to enable this feature.","status":"403"}'; exit 1 ;;
    *) exit 1 ;;
  esac ;;
  *) exit 1 ;;
esac
EOF
      ;;
    rules-exit1)
      cat <<EOF
  api) case "\$2" in
    "repos/acme/demo/branches/$branch/protection") printf '%s' '{"message":"Branch not protected","status":"404"}'; exit 1 ;;
    "repos/acme/demo/rules/branches/$branch?per_page=100") cat "$dir/gh-rules.json"; exit 1 ;;
    *) exit 1 ;;
  esac ;;
  *) exit 1 ;;
esac
EOF
      ;;
    rules-*)
      cat <<EOF
  api) case "\$2" in
    "repos/acme/demo/branches/$branch/protection") printf '%s' '{"message":"Branch not protected","status":"404"}'; exit 1 ;;
    "repos/acme/demo/rules/branches/$branch?per_page=100") cat "$dir/gh-rules.json"; exit 0 ;;
    *) exit 1 ;;
  esac ;;
  *) exit 1 ;;
esac
EOF
      ;;
    *)
      printf '  api) cat "%s/gh-protection.json"; exit 0 ;;\n  *) exit 1 ;;\nesac\n' "$dir" ;;
  esac
  } > "$dir/gh"
  chmod +x "$dir/gh"
}

# build_stub_crlf_jq DIR (#674) — writes DIR/jq, a stub that runs the real jq (absolute path
# baked in) and appends a carriage return to every output line, the way a native Windows jq build
# ends its lines. The stub's stdin flows into the real jq, and pipefail makes the stub exit with
# the real jq's status. awk, not a sed replacement: BSD sed does not read a backslash-r escape there.
build_stub_crlf_jq() {
  local dir="$1"
  mkdir -p "$dir"
  {
    printf '#!%s\n' "$bash_bin"
    printf 'set -o pipefail\n'
    printf '"%s" "$@" | awk %s\n' "$real_jq" "'{ printf \"%s\\r\\n\", \$0 }'"
  } > "$dir/jq"
  chmod +x "$dir/jq"
}

# ---------------------------------------------------------------------------------------------
# Runner + assertion helpers.

# run_doctor DIR PATHVAL — runs the fixture's OWN copy of the doctor with HOME/CLAUDE_CONFIG_DIR
# pointed into the fixture, HARNESS_FORGE=github (every fixture's origin is example.invalid, which
# forge.sh would refuse; a case sets $doctor_forge, possibly empty, to run with another value) and
# PATH set to PATHVAL, leaving $doctor_out/$doctor_rc set as
# globals. Deliberately NOT invoked via command substitution itself (same idiom as
# dev/selfcheck-tests.sh's run_gate) — call as a plain statement and read the globals after.
doctor_out=""
doctor_rc=0
run_doctor() {
  local dir="$1" pathval="$2"
  doctor_out="$(cd "$dir" && unset GITLAB_HOST GITLAB_URI GITLAB_URL GITLAB_TOKEN GLAB_DEBUG_HTTP && HOME="$dir/home" CLAUDE_CONFIG_DIR="$dir/claudecfg" HARNESS_FORGE="${doctor_forge-github}" PATH="$pathval" "$bash_bin" "$dir/bin/check-harness.sh" 2>&1)"
  doctor_rc=$?
}

# run_record_check DIR PATHVAL ISSUE — same idiom as run_doctor (a plain statement, never a
# command substitution), running the fixture's own copy of bin/check-decision-record.sh against
# ISSUE with HARNESS_FORGE=github (a case sets $doctor_forge, possibly empty, to run with another
# value); leaves $doctor_out/$doctor_rc set, so the same expect/expect_rc/expect_absent helpers
# apply unchanged.
run_record_check() {
  local dir="$1" pathval="$2" issue="$3"
  doctor_out="$(cd "$dir" && HOME="$dir/home" CLAUDE_CONFIG_DIR="$dir/claudecfg" HARNESS_FORGE="${doctor_forge-github}" PATH="$pathval" "$bash_bin" "$dir/bin/check-decision-record.sh" "$issue" 2>&1)"
  doctor_rc=$?
}

# run_version_script SCRIPT (#262-2) — same never-a-command-substitution idiom as run_doctor, but
# captures stdout and stderr to SEPARATE files (.claude/LESSONS.md 2026-09-08(b): a capture that
# merges both streams cannot pin a criterion that names a stream), leaving $version_out/
# $version_err/$version_rc set as globals. Also copies a merged view into $doctor_out/$doctor_rc
# so a failing version-* case's captured output still reaches run_case's
# diagnostics dump below.
version_out=""
version_err=""
version_rc=0
run_version_script() {
  local script="$1" outfile errfile
  outfile="$(mktemp)"; errfile="$(mktemp)"
  "$bash_bin" "$script" >"$outfile" 2>"$errfile"
  version_rc=$?
  version_out="$(cat "$outfile")"
  version_err="$(cat "$errfile")"
  rm -f "$outfile" "$errfile"
  doctor_out="OUT: $version_out
ERR: $version_err"
  doctor_rc=$version_rc
}

# run_gov DIR ARGS… (#331) — same never-a-command-substitution idiom as run_doctor/
# run_version_script, running bin/governance-paths.sh FROM THIS CHECKOUT (never a fixture copy —
# these fixtures are plain git repos, not doctor fixtures, and the script never writes anywhere)
# with cwd = DIR and HOME/XDG_CONFIG_HOME pointed into DIR (so a developer's real global git
# config can never leak into a verdict) and GIT_CONFIG_NOSYSTEM=1. Captures stdout/stderr to
# SEPARATE files, same rationale as run_version_script (a capture that merges both streams cannot
# pin a criterion that names a stream), leaving $gov_out/$gov_err/$gov_rc set as globals, and
# copies a merged view into $doctor_out/$doctor_rc so a failing gov-* case's captured output still
# reaches run_case's diagnostics dump below.
gov_out=""
gov_err=""
gov_rc=0
run_gov() {
  local dir="$1" outfile errfile
  shift
  outfile="$(mktemp)"; errfile="$(mktemp)"
  (cd "$dir" && HOME="$dir/home" XDG_CONFIG_HOME="$dir/home/.config" GIT_CONFIG_NOSYSTEM=1 "$bash_bin" "$root/bin/governance-paths.sh" "$@") >"$outfile" 2>"$errfile"
  gov_rc=$?
  gov_out="$(cat "$outfile")"
  gov_err="$(cat "$errfile")"
  rm -f "$outfile" "$errfile"
  doctor_out="OUT: $gov_out
ERR: $gov_err"
  doctor_rc=$gov_rc
}

# run_gov_in DIR INPUT_FILE ARGS… (#659) — run_gov's twin for the --paths mode: the same isolation
# and the same $gov_out/$gov_err/$gov_rc/$doctor_out globals, with stdin read from INPUT_FILE.
run_gov_in() {
  local dir="$1" input="$2" outfile errfile
  shift 2
  outfile="$(mktemp)"; errfile="$(mktemp)"
  (cd "$dir" && HOME="$dir/home" XDG_CONFIG_HOME="$dir/home/.config" GIT_CONFIG_NOSYSTEM=1 "$bash_bin" "$root/bin/governance-paths.sh" "$@") <"$input" >"$outfile" 2>"$errfile"
  gov_rc=$?
  gov_out="$(cat "$outfile")"
  gov_err="$(cat "$errfile")"
  rm -f "$outfile" "$errfile"
  doctor_out="OUT: $gov_out
ERR: $gov_err"
  doctor_rc=$gov_rc
}

# run_res DIR ARGS… (#552) — run_gov's twin for bin/reserve-paths.sh, also run FROM THIS CHECKOUT
# and with the same isolation (cwd = DIR, HOME/XDG_CONFIG_HOME inside DIR, GIT_CONFIG_NOSYSTEM=1).
# It sets the same $gov_out/$gov_err/$gov_rc globals, so expect_gov_out/expect_gov_out_absent/
# expect_gov_err/expect_gov_last (below) apply to it unchanged.
run_res() {
  local dir="$1" outfile errfile
  shift
  outfile="$(mktemp)"; errfile="$(mktemp)"
  (cd "$dir" && HOME="$dir/home" XDG_CONFIG_HOME="$dir/home/.config" GIT_CONFIG_NOSYSTEM=1 "$bash_bin" "$root/bin/reserve-paths.sh" "$@") </dev/null >"$outfile" 2>"$errfile"
  gov_rc=$?
  gov_out="$(cat "$outfile")"
  gov_err="$(cat "$errfile")"
  rm -f "$outfile" "$errfile"
  doctor_out="OUT: $gov_out
ERR: $gov_err"
  doctor_rc=$gov_rc
}

# needle_required NAME NEEDLE (#262) — guards every needle-taking helper below: an empty NEEDLE
# degenerates `grep -qF -- ""` into an unconditional match (expect "" always passes,
# expect_absent "" always fails, regardless of $doctor_out), so treat an empty needle as a harness
# bug IN THE CASE, not a fact about the script under test. Sets $__ok=0, appends
# "<NAME>: empty needle (harness bug)\n" to $__why, and returns 1; returns 0 when the needle is
# non-empty. Callers do `needle_required <own-name> "$1" || return 0` — returning 0 to the
# CALLER's caller (not 1), so a guarded helper never leaves a stray non-zero exit status behind
# for an `&&`/`||`/`if` chain built on it.
needle_required() {
  if [ -z "$2" ]; then
    __ok=0
    __why="${__why}$1: empty needle (harness bug)\n"
    return 1
  fi
  return 0
}

# expect/expect_absent/expect_rc/expect_no_file — assert against $doctor_out/$doctor_rc, setting
# $__ok=0 and appending to $__why on failure. ASCII-only short stems: stop before the doctor's
# em dashes. expect/expect_absent are guarded by needle_required (#262). Fed via a here-string
# (`<<<"$doctor_out"`, #255) rather than piping a `printf '%s\n' "$doctor_out"` writer into
# `grep`'s quiet mode: that early-exit reader exits on its first match, which can send the printf
# writer SIGPIPE and, under this file's `set -uo pipefail`, turn a genuine match into a reported
# pipeline failure — a here-string has no writer process, so no SIGPIPE is possible, and it
# appends exactly one trailing newline, the same as the piped printf did, so grep's fixed-string
# semantics are unchanged.
__ok=1
__why=""
expect() {
  needle_required expect "$1" || return 0
  grep -qF -- "$1" <<<"$doctor_out" || { __ok=0; __why="${__why}missing: $1\n"; }
}
expect_absent() {
  needle_required expect_absent "$1" || return 0
  grep -qF -- "$1" <<<"$doctor_out" && { __ok=0; __why="${__why}unexpected: $1\n"; }
}
expect_rc() {
  [ "$doctor_rc" -eq "$1" ] || { __ok=0; __why="${__why}rc: expected $1, got $doctor_rc\n"; }
}
expect_no_file() {
  [ ! -e "$1" ] || { __ok=0; __why="${__why}unexpected file present: $1\n"; }
}

# expect_gov_out/expect_gov_out_absent/expect_gov_err/expect_gov_last (#331) — same idiom as
# expect/expect_absent above, but against $gov_out/$gov_err specifically (run_gov's own captures)
# rather than the merged $doctor_out, so a floor-mode case can pin a claim about one stream without
# the other stream's content being able to satisfy it by coincidence. All four are guarded by
# needle_required (#262). expect_gov_last additionally asserts the needle is $gov_out's LAST line
# exactly — the floor mode's own contract (this file's header: "the last stdout line is always
# exactly one verdict=<token>").
expect_gov_out() {
  needle_required expect_gov_out "$1" || return 0
  grep -qF -- "$1" <<<"$gov_out" || { __ok=0; __why="${__why}missing (stdout): $1\n"; }
}
expect_gov_out_absent() {
  needle_required expect_gov_out_absent "$1" || return 0
  grep -qF -- "$1" <<<"$gov_out" && { __ok=0; __why="${__why}unexpected (stdout): $1\n"; }
}
expect_gov_err() {
  needle_required expect_gov_err "$1" || return 0
  grep -qF -- "$1" <<<"$gov_err" || { __ok=0; __why="${__why}missing (stderr): $1\n"; }
}
expect_gov_last() {
  needle_required expect_gov_last "$1" || return 0
  local last
  last="$(printf '%s\n' "$gov_out" | tail -1)"
  [ "$last" = "$1" ] || { __ok=0; __why="${__why}last stdout line: expected '$1', got '$last'\n"; }
}

# ---------------------------------------------------------------------------------------------
# The cases. Every fixture also emits the LESSONS.md auto-seed line — expected, deliberately
# unasserted below. Every fixture except the three baseline-* ones also emits a no-baseline WARN
# (also unasserted); the baseline-* fixtures write their own .claude/BASELINE.md instead, via
# seed_commit/point_origin_ref/write_baseline, so they exercise the baseline compare itself.

case_settings_missing() {
  local dir; dir="$(mk_repo settings-missing base missing)"
  run_doctor "$dir" "$stub_gh_dir:$PATH"
  expect_rc 1
  expect "no .claude/settings.json"
  expect "merge autonomy: activation state unknown"
}

case_settings_unparseable() {
  local dir; dir="$(mk_repo settings-unparseable base unparseable)"
  run_doctor "$dir" "$stub_gh_dir:$PATH"
  expect_rc 1
  expect "does not parse as JSON"
  expect "merge autonomy: activation state unknown"
}

case_settings_parsed() {
  local dir; dir="$(mk_repo settings-parsed base verbatim)"
  run_doctor "$dir" "$stub_gh_dir:$PATH"
  expect_rc 0
  expect "permissions match the plugin's template"
  expect "merge autonomy: off"
  expect "scoped autonomy: off"
  # #150 controls: a verbatim-template fixture trips neither new WARN.
  expect_absent "disableAllHooks: true"
  expect_absent "legacy 'Bash(git -C ...)' entries"
}

# hooks-disabled (#150, #235) — disableAllHooks: true in .claude/settings.local.json (a file the
# doctor already reads for the merge-autonomy scan) silently disables the plugin's git -C guard
# hook and every other hook, including the implementer/verifier agent-boundary hook — whose
# absence is silent rather than a prompt, unlike the guard hook's; WARN, never FAIL.
case_hooks_disabled() {
  local dir; dir="$(mk_repo hooks-disabled base verbatim)"
  printf '{"disableAllHooks": true}' > "$dir/.claude/settings.local.json"
  run_doctor "$dir" "$stub_gh_dir:$PATH"
  expect_rc 0
  expect "disableAllHooks: true in .claude/settings.local.json"
}

# stale-c-allows (#150) — .claude/settings.json still carries legacy `Bash(git -C * ...)` allow
# entries the guard hook now supersedes: WARN naming them, never FAIL (the rules still work,
# they're just noisy and superseded — see the startup wildcard warning they trip).
case_stale_c_allows() {
  local dir; dir="$(mk_repo stale-c-allows base stale-c-allow)"
  run_doctor "$dir" "$stub_gh_dir:$PATH"
  expect_rc 0
  expect "legacy 'Bash(git -C ...)' entries"
  expect "Bash(git -C * status *)"
  expect "Bash(git -C * push *)"
}

case_drift_missing_entries() {
  local dir; dir="$(mk_repo drift-missing-entries base drift)"
  run_doctor "$dir" "$stub_gh_dir:$PATH"
  expect_rc 0
  expect "Bash(git commit:*)"
  expect "Bash(git -C * clean*)"
}

# drift-missing-ask (#761) — a settings.json with every allow and deny entry and no ask list is not
# reported as matching the template: the missing entry is named. The verbatim file has no such line.
# mutant:761-doctor-ask-dropped — the ask list is not compared.
# mutant:761-doctor-ask-ok-line — a missing ask entry still reads as matching the template.
case_drift_missing_ask() {
  local dir; dir="$(mk_repo drift-missing-ask base no-ask)"
  run_doctor "$dir" "$stub_gh_dir:$PATH"
  expect_rc 0
  expect "settings.json ask-list missing 1 template entries: Bash(integration-setup.sh:*) — without it the command runs with no confirmation"
  expect_absent "permissions match the plugin's template"
  dir="$(mk_repo drift-ask-present base verbatim)"
  run_doctor "$dir" "$stub_gh_dir:$PATH"
  expect_rc 0
  expect "permissions match the plugin's template"
  expect_absent "ask-list missing"
}
case_drift_merge_deny_lifted() {
  local dir; dir="$(mk_repo drift-merge-deny-lifted base merge-deny-lifted)"
  run_doctor "$dir" "$stub_gh_dir:$PATH"
  expect_rc 0
  expect_absent "deny-list missing"
  expect "permissions match the plugin's template"
}

case_template_missing() {
  local dir; dir="$(mk_repo template-missing base verbatim)"
  rm -f "$dir/templates/repo-settings.json"
  run_doctor "$dir" "$stub_gh_dir:$PATH"
  expect_rc 0
  expect "could not read the plugin's templates/repo-settings.json"
  expect_absent "deny-list missing"
  expect_absent "allow-list missing"
}

case_ratchet_never_executes() {
  local dir; dir="$(mk_repo ratchet-never-executes ratchet verbatim)"
  local trapdir="$dir/boobytrap-bin" sentinel="$dir/sentinel-touched"
  mkdir -p "$trapdir"
  { printf '#!%s\n' "$bash_bin"; printf 'touch %s\n' "$sentinel"; } > "$trapdir/tbf-boobytrap"
  chmod +x "$trapdir/tbf-boobytrap"
  run_doctor "$dir" "$stub_gh_dir:$trapdir:$PATH"
  expect_rc 0
  expect_no_file "$sentinel"
  expect "tbf-boobytrap"
  # This fixture's variant is "ratchet" — no "Merge autonomy policy" section at all — so the
  # post-merge-verification declaration-state line (#132/#125) must not print; it would tell a
  # merge-autonomy-off consumer to add a sub-heading under a section they don't have.
  expect_absent "post-merge verification"
}

case_merge_allow_only() {
  local dir; dir="$(mk_repo merge-allow-only merge merge-allow-only)"
  run_doctor "$dir" "$stub_gh_dir:$PATH"
  expect_rc 0
  expect "merge autonomy: active"
  expect_absent "half-activated"
  expect "no checks configured"
}

# This fixture's settings mode (merge-allow-only) grants no allow entry for "tbf-boobytrap", so
# the post-merge allow-entry check (#138/#142) also fires its missing-grant WARN here — expected
# and deliberately unasserted, same idiom as write_settings's verify-path-grant mode note above.
case_merge_postdeploy() {
  local dir; dir="$(mk_repo merge-postdeploy merge-postdeploy merge-allow-only)"
  local trapdir="$dir/boobytrap-bin" sentinel="$dir/sentinel-touched"
  mkdir -p "$trapdir"
  { printf '#!%s\n' "$bash_bin"; printf 'touch %s\n' "$sentinel"; } > "$trapdir/tbf-boobytrap"
  chmod +x "$trapdir/tbf-boobytrap"
  run_doctor "$dir" "$stub_gh_dir:$trapdir:$PATH"
  expect_rc 0
  expect "merge autonomy: active"
  expect_absent "half-activated"
  expect_no_file "$sentinel"
  expect "post-merge verification: declared (3 command line(s))"
}

# postdeploy-no-fence (#132/#125) — "Post-merge verification" heading present with prose only,
# no fenced block: WARN, not a FAIL — the cycle silently skips deploy verification, which is
# exactly the failure this check exists to surface.
case_postdeploy_no_fence() {
  local dir; dir="$(mk_repo postdeploy-no-fence merge-postdeploy-nofence merge-allow-only)"
  run_doctor "$dir" "$stub_gh_dir:$PATH"
  expect_rc 0
  expect "post-merge verification: heading present but no fenced commands"
}

# postdeploy-absent (#132/#125) — "Merge autonomy policy" present, no "Post-merge verification"
# sub-heading at all: informational PASS, silent-by-design (no extra step, no deploy= field).
case_postdeploy_absent() {
  local dir; dir="$(mk_repo postdeploy-absent merge merge-allow-only)"
  run_doctor "$dir" "$stub_gh_dir:$PATH"
  expect_rc 0
  expect "post-merge verification: not declared"
}

case_merge_ci_present() {
  local dir; dir="$(mk_repo merge-ci-present merge merge-allow-only)"
  mkdir -p "$dir/.github/workflows"
  printf 'name: ci\non: [pull_request]\njobs: {}\n' > "$dir/.github/workflows/ci.yml"
  run_doctor "$dir" "$stub_gh_dir:$PATH"
  expect_rc 0
  expect "merge autonomy: active"
  expect_absent "no checks configured"
  # zero `uses:` lines anywhere in the scanned files (.github/workflows plus every
  # action.yml/action.yaml in the repo — this fixture has no action.yml/action.yaml anywhere at
  # all) must not produce a "CI action pinning" PASS or WARN at all (acceptance criterion 6):
  # confirmed by mutating check-harness.sh's `ci_uses_total -gt 0` guard to `-ge 0`, which turns
  # this into a false-reassurance PASS line.
  expect_absent "CI action pinning:"
}

# ci-uses-tag-pinned (#175, ex-#166) — under merge autonomy the cycle merges on "CI green", so a
# workflow `uses:` ref pinned to a mutable tag (not a full 40-hex commit SHA) gets a WARN naming
# the exact <repo-relative-path>:<ref>, never a FAIL.
case_ci_uses_tag_pinned() {
  local dir; dir="$(mk_repo ci-uses-tag-pinned merge merge-allow-only)"
  mkdir -p "$dir/.github/workflows"
  printf 'name: ci\non: [pull_request]\njobs:\n  build:\n    steps:\n      - uses: actions/checkout@v4\n' > "$dir/.github/workflows/ci.yml"
  run_doctor "$dir" "$stub_gh_dir:$PATH"
  expect_rc 0
  expect "CI action pinning:"
  expect ".github/workflows/ci.yml:actions/checkout@v4"
}

# ci-uses-sha-pinned (#175, ex-#166, control) — a full 40-hex SHA ref passes clean; a
# commented-out unpinned `uses:` line is the comment-stripping control (same idiom as
# dev/selfcheck.sh's assertion 4.24) — if the doctor read commented-out lines, this case would
# also WARN.
case_ci_uses_sha_pinned() {
  local dir; dir="$(mk_repo ci-uses-sha-pinned merge merge-allow-only)"
  mkdir -p "$dir/.github/workflows"
  {
    printf 'name: ci\non: [pull_request]\n'
    printf '# uses: actions/checkout@v4\n'
    printf 'jobs:\n  build:\n    steps:\n      - uses: actions/checkout@1de3ae0b2b1e8c1a35e6d3e6f4d3a06b6fa5db47\n'
  } > "$dir/.github/workflows/ci.yml"
  run_doctor "$dir" "$stub_gh_dir:$PATH"
  expect_rc 0
  expect "are pinned to a full commit SHA"
  expect_absent "are not pinned"
}

# ci-uses-no-merge-policy (#175, ex-#166) — a tag-pinned workflow with no "Merge autonomy policy"
# section in CLAUDE.md at all: the CI-pinning check stays completely silent, not just WARN-free —
# a repo that never activates merge autonomy shouldn't see a line about it.
case_ci_uses_no_merge_policy() {
  local dir; dir="$(mk_repo ci-uses-no-merge-policy base verbatim)"
  mkdir -p "$dir/.github/workflows"
  printf 'name: ci\non: [pull_request]\njobs:\n  build:\n    steps:\n      - uses: actions/checkout@v4\n' > "$dir/.github/workflows/ci.yml"
  run_doctor "$dir" "$stub_gh_dir:$PATH"
  expect_rc 0
  expect_absent "CI action pinning:"
}

# ci-uses-composite-tag-pinned (#179) — the issue's exact reproduction: a workflow's only step
# calls a LOCAL composite action (`uses: ./.github/actions/local`, a `./…` ref the
# workflow-only scan skips), and the action itself contains a tag-pinned `uses:` ref.
# Non-vacuity, proof (a): against the pre-#179 doctor this fixture produces no
# "CI action pinning:" line at all — the workflow's only ref is `./…`, which the old code skips,
# leaving ci_uses_total at 0 and the `-gt 0` guard silencing both verdicts, so both expectations
# below fail against it. The "1 uses: ref(s)" count additionally pins that the in-action
# `./.github/actions/other` ref stays skipped as local — mutation proof (b): drop the
# `./*|../*|docker://*` case from the helper and the count becomes 3, not 2 (the workflow's own
# `./.github/actions/local` ref is skipped by that same arm, so removing it adds two refs, not
# one — measured: `.github/workflows/ci.yml:./.github/actions/local`,
# `.github/actions/local/action.yml:actions/checkout@v4`,
# `.github/actions/local/action.yml:./.github/actions/other`).
case_ci_uses_composite_tag_pinned() {
  local dir; dir="$(mk_repo ci-uses-composite-tag-pinned merge merge-allow-only)"
  mkdir -p "$dir/.github/workflows" "$dir/.github/actions/local"
  printf 'name: ci\non: [pull_request]\njobs:\n  build:\n    steps:\n      - uses: ./.github/actions/local\n' > "$dir/.github/workflows/ci.yml"
  cat > "$dir/.github/actions/local/action.yml" <<'EOF'
name: local
runs:
  using: composite
  steps:
    - uses: actions/checkout@v4
    - uses: ./.github/actions/other
EOF
  run_doctor "$dir" "$stub_gh_dir:$PATH"
  expect_rc 0
  expect "CI action pinning: 1 uses: ref(s)"
  expect ".github/actions/local/action.yml:actions/checkout@v4"
}

# ci-uses-composite-sha-pinned (#179) — union counter across BOTH file classes. Non-vacuity,
# proof (a): the pre-#179 doctor prints "all 1 uses: ref(s) …" (it never reads .github/actions/
# at all), so `expect "all 2 uses: ref(s)"` fails against it. Mutation proof (b), measured:
# neutering the repo-wide `action.yml`/`action.yaml` `find` — deleting the `while … <<EOF
# $action_files` loop that walks it (bin/check-harness.sh, right after the `find` assignment) —
# makes all three #179 composite cases fail, this one included: measured output drops from "all 2
# uses: ref(s) …" to "CI action pinning: all 1 uses: ref(s) …" (the workflow's own ref only) — the
# action file's ref is never read, so `ci_uses_total` stays 1. The commented-out
# `# uses: actions/cache@v3` line inside the action file is NOT a comment-stripping control: the
# anchored extraction grep (`^[[:space:]]*-?[[:space:]]*uses:`) can never match a line whose first
# non-blank character is `#`, so the earlier `grep -vE '^[[:space:]]*#'` pre-filter is redundant,
# and this case does not exercise it.
case_ci_uses_composite_sha_pinned() {
  local dir; dir="$(mk_repo ci-uses-composite-sha-pinned merge merge-allow-only)"
  mkdir -p "$dir/.github/workflows" "$dir/.github/actions/setup"
  printf 'name: ci\non: [pull_request]\njobs:\n  build:\n    steps:\n      - uses: actions/checkout@1de3ae0b2b1e8c1a35e6d3e6f4d3a06b6fa5db47\n' > "$dir/.github/workflows/ci.yml"
  cat > "$dir/.github/actions/setup/action.yml" <<'EOF'
name: setup
runs:
  using: composite
  steps:
    # uses: actions/cache@v3
    - uses: actions/checkout@1de3ae0b2b1e8c1a35e6d3e6f4d3a06b6fa5db47
EOF
  run_doctor "$dir" "$stub_gh_dir:$PATH"
  expect_rc 0
  expect "all 2 uses: ref(s)"
  expect_absent "are not pinned"
}

# ci-uses-composite-nested (#179) — depth independence: the action file sits TWO levels below
# .github/actions/ (group/inner/action.yml), and there is no workflow `uses:` ref at all.
# Non-vacuity, proof (a): the pre-#179 doctor prints nothing (it never reads .github/actions/).
# Mutation proof (b): replace the `find` enumeration with a one-level
# `for … in "$root"/.github/actions/*/action.yml` glob and this case fails while
# ci-uses-composite-tag-pinned (one level deep) still passes — this is the case that catches a
# depth-limited implementation.
case_ci_uses_composite_nested() {
  local dir; dir="$(mk_repo ci-uses-composite-nested merge merge-allow-only)"
  mkdir -p "$dir/.github/actions/group/inner"
  cat > "$dir/.github/actions/group/inner/action.yml" <<'EOF'
name: inner
runs:
  using: composite
  steps:
    - uses: actions/setup-node@v4
EOF
  run_doctor "$dir" "$stub_gh_dir:$PATH"
  expect_rc 0
  expect "CI action pinning:"
  expect ".github/actions/group/inner/action.yml:actions/setup-node@v4"
}

# ci-uses-outside-actions-dir (#186) — the issue's exact repro: a local composite action lives
# OUTSIDE .github/actions/ entirely (tools/ci-setup/, referenced only as `uses: ./tools/ci-setup`,
# a ref the workflow-only scan skips as local). Non-vacuity, MEASURED proof (a): a scratch copy of
# this repo with bin/check-harness.sh restored to its pre-#186 content (main@e9bfd91) run against
# this exact fixture prints no "CI action pinning:" line at all (ci_uses_total stays 0 — the
# workflow's only ref is `./…`, skipped, and the action file sits outside the old
# `.github/actions`-gated find, so it is never read) — both expectations below fail against it.
# Mutation proof (b), MEASURED: re-scoping the new `find` back to "$root/.github/actions" (i.e.
# restoring the `[ -d "$root/.github/actions" ]`-gated old find) makes this case fail identically
# to proof (a) — the file is once again unreached.
case_ci_uses_outside_actions_dir() {
  local dir; dir="$(mk_repo ci-uses-outside-actions-dir merge merge-allow-only)"
  mkdir -p "$dir/.github/workflows" "$dir/tools/ci-setup"
  printf 'name: ci\non: [pull_request]\njobs:\n  build:\n    steps:\n      - uses: ./tools/ci-setup\n' > "$dir/.github/workflows/ci.yml"
  cat > "$dir/tools/ci-setup/action.yml" <<'EOF'
name: ci-setup
runs:
  using: composite
  steps:
    - uses: actions/checkout@v4
EOF
  run_doctor "$dir" "$stub_gh_dir:$PATH"
  expect_rc 0
  expect "CI action pinning: 1 uses: ref(s)"
  expect "tools/ci-setup/action.yml:actions/checkout@v4"
}

# ci-uses-unreferenced-action-yaml (#186) — pins that the enumeration is repo-wide and extension-
# agnostic, independent of any workflow reference: packages/build/action.yaml (the .yaml
# extension, no .github/ directory anywhere in the fixture, no workflow ever mentions it) is still
# scanned. Non-vacuity, MEASURED proof (a): against the pre-#186 doctor (main@e9bfd91) this
# fixture prints no "CI action pinning:" line at all (there is no .github/workflows and no
# .github/actions, so both the workflow loop and the old `[ -d "$root/.github/actions" ]` guard
# are inert) — both expectations below fail against it. Mutation proof (b), MEASURED: re-scoping
# the new `find` back to "$root/.github/actions" makes this case fail identically — the file lives
# nowhere near that directory.
case_ci_uses_unreferenced_action_yaml() {
  local dir; dir="$(mk_repo ci-uses-unreferenced-action-yaml merge merge-allow-only)"
  mkdir -p "$dir/packages/build"
  cat > "$dir/packages/build/action.yaml" <<'EOF'
name: build
runs:
  using: composite
  steps:
    - uses: actions/setup-node@v4
EOF
  run_doctor "$dir" "$stub_gh_dir:$PATH"
  expect_rc 0
  expect "CI action pinning:"
  expect "packages/build/action.yaml:actions/setup-node@v4"
}

# ci-uses-pruned-paths (#186) — pins the two non-.github/workflows prunes by BOTH count and
# expect_absent: tools/setup/action.yml (the file that should be scanned) sits alongside
# node_modules/pkg/action.yml and .git/vendored/action.yml, each carrying a different unpinned
# ref. Writing under the fixture's real .git/ (mk_repo runs `git init` there) did not interfere
# with git usage in this case — no git command in mk_repo/run_doctor reads that subtree — so both
# prunes are pinned in one case per the plan's fallback clause. Non-vacuity, MEASURED proof (a):
# against the pre-#186 doctor (main@e9bfd91, no .github/actions/ directory at all) this fixture
# prints no "CI action pinning:" line — the expected total-1 assertion fails (got no line, not
# "1"). Mutation proof (b), MEASURED: deleting the `.git`/`node_modules` prune terms from the new
# `find` (`-name .git -o -name node_modules -o -path …` → just `-path "$root/.github/workflows"`)
# makes ci_uses_total become 3, not 1, and both expect_absent lines fail — the pruned refs'
# file:ref strings appear in the WARN.
case_ci_uses_pruned_paths() {
  local dir; dir="$(mk_repo ci-uses-pruned-paths merge merge-allow-only)"
  mkdir -p "$dir/tools/setup" "$dir/node_modules/pkg" "$dir/.git/vendored"
  cat > "$dir/tools/setup/action.yml" <<'EOF'
name: setup
runs:
  using: composite
  steps:
    - uses: actions/checkout@v4
EOF
  cat > "$dir/node_modules/pkg/action.yml" <<'EOF'
name: vendored-pkg
runs:
  using: composite
  steps:
    - uses: actions/cache@v3
EOF
  cat > "$dir/.git/vendored/action.yml" <<'EOF'
name: vendored-git
runs:
  using: composite
  steps:
    - uses: actions/setup-node@v4
EOF
  run_doctor "$dir" "$stub_gh_dir:$PATH"
  expect_rc 0
  expect "CI action pinning: 1 uses: ref(s)"
  expect "tools/setup/action.yml:actions/checkout@v4"
  expect_absent "node_modules/pkg/action.yml:actions/cache@v3"
  expect_absent ".git/vendored/action.yml:actions/setup-node@v4"
}

# ci-uses-workflow-named-action-yml (#186) — no-double-count control: a workflow file literally
# named action.yml sits in .github/workflows/ (a valid, if unusual, workflow filename), with one
# unpinned `uses:` ref. Without the .github/workflows prune, the same file would be picked up
# twice — once by the workflow-glob loop, once by the repo-wide action.yml/action.yaml find — and
# double-counted. Non-vacuity, MEASURED proof (a): against the pre-#186 doctor (main@e9bfd91,
# scoped to .github/actions/) this fixture already prints "CI action pinning: 1 uses: ref(s)" (no
# .github/actions/ directory exists, so the old code never double-scanned it either) — this proof
# shows proof (a) does NOT distinguish this case, so it is the mutation proof (b) that carries the
# pin. Mutation proof (b), MEASURED: deleting the `-path "$root/.github/workflows"` prune term
# from the new `find` makes the count become 2, not 1 — the workflow-glob loop and the repo-wide
# find both read .github/workflows/action.yml.
case_ci_uses_workflow_named_action_yml() {
  local dir; dir="$(mk_repo ci-uses-workflow-named-action-yml merge merge-allow-only)"
  mkdir -p "$dir/.github/workflows"
  printf 'name: ci\non: [pull_request]\njobs:\n  build:\n    steps:\n      - uses: actions/checkout@v4\n' > "$dir/.github/workflows/action.yml"
  run_doctor "$dir" "$stub_gh_dir:$PATH"
  expect_rc 0
  expect "CI action pinning: 1 uses: ref(s)"
}

case_merge_deny_only() {
  local dir; dir="$(mk_repo merge-deny-only merge verbatim)"
  run_doctor "$dir" "$stub_gh_dir:$PATH"
  expect_rc 0
  expect "half-activated"
  expect "'Bash(gh pr merge:*)' is still denied in .claude/settings.json and 'Bash(forge.sh change merge:*)' is still denied in .claude/settings.json"
  expect_absent "merge autonomy: active"
}

case_merge_deny_local_only() {
  local dir; dir="$(mk_repo merge-deny-local-only merge merge-deny-lifted)"
  local label=".claude/settings.local.json"
  jq '{permissions: {deny: [.permissions.deny[] | select(. == "Bash(gh pr merge:*)")]}}' \
    "$dir/templates/repo-settings.json" > "$dir/$label"
  run_doctor "$dir" "$stub_gh_dir:$PATH"
  expect_rc 0
  expect "half-activated"
  expect "'Bash(gh pr merge:*)' is still denied in $label"
  expect_absent "'Bash(forge.sh change merge:*)' is still denied"
}

case_merge_mention_only() {
  local dir; dir="$(mk_repo merge-mention-only merge merge-mention-only)"
  run_doctor "$dir" "$stub_gh_dir:$PATH"
  expect_rc 0
  expect "no matching allow entry for 'Bash(forge.sh change merge:*)'"
  expect_absent "merge autonomy: active"
}

# merge-deny-forge-only (#694) — the gh deny is lifted and the merge allow is there, but the
# forge.sh spelling is still denied: half-activated, naming that literal and its file only.
# mutant:694-doctor-forge-deny-unread — the doctor no longer reads the forge.sh merge deny.
case_merge_deny_forge_only() {
  local dir; dir="$(mk_repo merge-deny-forge-only merge merge-allow-only)"
  jq '.permissions.deny += ["Bash(forge.sh change merge:*)"]' "$dir/.claude/settings.json" > "$dir/settings.tmp" \
    && mv "$dir/settings.tmp" "$dir/.claude/settings.json"
  run_doctor "$dir" "$stub_gh_dir:$PATH"
  expect_rc 0
  expect "half-activated"
  expect "'Bash(forge.sh change merge:*)' is still denied in .claude/settings.json"
  expect_absent "'Bash(gh pr merge:*)' is still denied"
  expect_absent "merge autonomy: active"
}

# merge-old-allow-only (#694) — both denies lifted, and the only merge allow is the host CLI's:
# the merge pass runs forge.sh, so the verdict is "no matching allow entry", never active.
# mutant:694-doctor-allow-old-literal — the doctor still counts the host CLI's merge allow.
case_merge_old_allow_only() {
  local dir; dir="$(mk_repo merge-old-allow-only merge merge-old-allow-only)"
  run_doctor "$dir" "$stub_gh_dir:$PATH"
  expect_rc 0
  expect "no matching allow entry for 'Bash(forge.sh change merge:*)'"
  expect_absent "merge autonomy: active"
}

# merge-off-forge-deny (#694) — no policy, only the forge.sh merge deny standing: off, naming it.
case_merge_off_forge_deny() {
  local dir; dir="$(mk_repo merge-off-forge-deny base merge-deny-lifted)"
  jq '.permissions.deny += ["Bash(forge.sh change merge:*)"]' "$dir/.claude/settings.json" > "$dir/settings.tmp" \
    && mv "$dir/settings.tmp" "$dir/.claude/settings.json"
  run_doctor "$dir" "$stub_gh_dir:$PATH"
  expect_rc 0
  expect "merge autonomy: off"
  expect "'Bash(forge.sh change merge:*)' is still denied in .claude/settings.json"
  expect_absent "merge denies lifted"
}

# merge-lifted-no-policy (#694) — no policy and neither deny standing: lifted without a policy.
# mutant:694-doctor-lifted-no-policy-dropped — the lifted-without-a-policy branch is never taken.
case_merge_lifted_no_policy() {
  local dir; dir="$(mk_repo merge-lifted-no-policy base merge-deny-lifted)"
  run_doctor "$dir" "$stub_gh_dir:$PATH"
  expect_rc 0
  expect "merge autonomy: merge denies lifted"
  expect "no 'Merge autonomy policy' section"
  expect_absent "merge autonomy: off"
}

# doctor-forge-allow-missing (#694) — a pre-upgrade settings file: the doctor names every one of
# the added forge.sh entries, with no "(+N more)" cut.
# mutant:694-doctor-forge-capped — the forge.sh entries count toward the six-entry cap again.
case_doctor_forge_allow_missing() {
  local dir; dir="$(mk_repo doctor-forge-allow-missing base pre-upgrade)"
  run_doctor "$dir" "$stub_gh_dir:$PATH"
  expect_rc 0
  expect "allow-list missing ${#forge_move_entries[@]} template entries: "
  local e
  for e in "${forge_move_entries[@]}"; do expect "$e"; done
  expect_absent "(+"
}

# doctor-forge-allow-cap (#694) — the same, with eight non-forge entries missing too: every
# forge.sh entry is still named, the others are cut at six, and "(+N more)" counts the hidden ones.
# mutant:694-doctor-hidden-count — "(+N more)" is computed from the total missing count.
case_doctor_forge_allow_cap() {
  local dir; dir="$(mk_repo doctor-forge-allow-cap base pre-upgrade-capped)"
  run_doctor "$dir" "$stub_gh_dir:$PATH"
  expect_rc 0
  expect "allow-list missing $(( ${#forge_move_entries[@]} + 8 )) template entries: "
  local e
  for e in "${forge_move_entries[@]}"; do expect "$e"; done
  expect "Bash(git status:*)"
  expect "Bash(git branch:*)"
  expect "(+2 more); re-copy"
  expect_absent "Bash(git add:*)"
  expect_absent "Bash(git commit:*)"
}

# doctor-forge-deny-drift (#694) — the forge.sh merge deny is reported missing only while the
# repo still denies the host CLI's merge: a repo that lifted the latter alone is not nagged.
# mutant:694-doctor-forge-deny-always-compared — the forge.sh merge deny is compared whether or
#   not the gh deny stands.
# mutant:694-doctor-forge-deny-never-compared — the forge.sh merge deny is never compared.
case_doctor_forge_deny_drift() {
  local dir; dir="$(mk_repo doctor-forge-deny-drift base verbatim)"
  local s="$dir/.claude/settings.json"
  jq '.permissions.deny |= map(select(. != "Bash(forge.sh change merge:*)"))' "$s" > "$dir/settings.tmp" && mv "$dir/settings.tmp" "$s"
  run_doctor "$dir" "$stub_gh_dir:$PATH"
  expect_rc 0
  expect "deny-list missing 1 template entries: Bash(forge.sh change merge:*)"
  jq '.permissions.deny |= map(select(. != "Bash(gh pr merge:*)"))' "$s" > "$dir/settings.tmp" && mv "$dir/settings.tmp" "$s"
  run_doctor "$dir" "$stub_gh_dir:$PATH"
  expect_rc 0
  expect_absent "deny-list missing"
}

# template-forge-allow-set (#694) — the settings template allows forge.sh exactly one verb at a
# time (the four reads and the added entries), never the bare script, and no host CLI command.
# mutant:694-template-forge-allow-dropped — one added entry is deleted from the settings template.
case_template_forge_allow_set() {
  local want got v
  want="$( { for v in "issue list" "issue view" "issue authors" "issue label-events"; do
      printf 'Bash(forge.sh %s:*)\n' "$v"; done; printf '%s\n' "${forge_move_entries[@]}" 'Bash(forge.sh ci rerun:*)'; } | sort)"
  got="$(jq -r '.permissions.allow[] | select(startswith("Bash(forge"))' "$root/templates/repo-settings.json" | sort)"
  [ "$want" = "$got" ] || { __ok=0; __why="${__why}forge.sh allow entries differ\nwant:\n$want\ngot:\n$got\n"; }
  got="$(jq -r '.permissions.allow[] | select(startswith("Bash(gh"))' "$root/templates/repo-settings.json")"
  [ -z "$got" ] || { __ok=0; __why="${__why}the template still allows a host CLI command:\n$got\n"; }
}

case_guard_coverage_offbranch() {
  local dir; dir="$(mk_repo guard-coverage-offbranch base verbatim)"
  run_doctor "$dir" "$stub_gh_alt_dir:$PATH"
  expect_rc 0
  expect "default-branch guard coverage: '$alt_branch' is missing deny entries:"
  while IFS= read -r op; do
    [ -n "$op" ] || continue
    expect "Bash(git $op $alt_branch:*)"
    expect "Bash(git -C * $op $alt_branch*)"
  done <<EOF
$tmpl_branch_ops
EOF
}

# verify-path-grant-missing (#132/#128) — the verification section names a path-qualified
# interpreter (<dir>/.venv/bin/python) and settings.json carries the template's bare
# "Bash(pytest:*)" only: WARN naming the exact literal-path entry to add, and the reassuring
# "covers the detected toolchain(s)" PASS is suppressed even though the marker-based Python
# check (pyproject.toml present, bare pytest entry present) would otherwise pass on its own.
case_verify_path_grant_missing() {
  local dir; dir="$(mk_repo verify-path-grant-missing verify-path-python verbatim)"
  : > "$dir/pyproject.toml"
  run_doctor "$dir" "$stub_gh_dir:$PATH"
  expect_rc 0
  expect "path-qualified verification interpreter '$dir/.venv/bin/python' has no matching allow entry"
  expect "Bash($dir/.venv/bin/python:*)"
  expect_absent "covers the detected toolchain(s)"
}

# verify-path-grant-present (#132/#128) — same CLAUDE.md, but settings.json carries a
# literal-path grant for that exact interpreter and NO bare-name entry (write_settings's
# verify-path-grant mode drops "Bash(pytest:*)" deliberately): PASS, and the pre-existing Python
# toolchain WARN (pyproject.toml present, no bare pytest/python/uv/poetry entry) does not fire
# even though there is no bare-name entry to satisfy it on its own.
case_verify_path_grant_present() {
  local dir; dir="$(mk_repo verify-path-grant-present verify-path-python verify-path-grant)"
  : > "$dir/pyproject.toml"
  run_doctor "$dir" "$stub_gh_dir:$PATH"
  expect_rc 0
  expect "path-qualified verification interpreter '$dir/.venv/bin/python' is covered by a literal-path allow entry"
  expect "covers the detected toolchain(s)"
  expect_absent "Python project files found but no pytest/python/uv/poetry"
}

# verify-path-grant-local-only (#147) — the literal-path grant for the interpreter lives ONLY in
# .claude/settings.local.json, not in the checked-in .claude/settings.json (write_settings's
# verbatim mode leaves only the template's bare "Bash(pytest:*)" entry there): PASS, covered by
# the literal-path allow entry. Pins the three-file union the interpreter probe now reads instead
# of .claude/settings.json alone.
case_verify_path_grant_local_only() {
  local dir; dir="$(mk_repo verify-path-grant-local-only verify-path-python verbatim)"
  jq -n --arg e "Bash($dir/.venv/bin/python:*)" '{permissions:{allow:[$e]}}' > "$dir/.claude/settings.local.json"
  run_doctor "$dir" "$stub_gh_dir:$PATH"
  expect_rc 0
  expect "path-qualified verification interpreter '$dir/.venv/bin/python' is covered by a literal-path allow entry"
  expect_absent "has no matching allow entry"
}

# verify-bare-command (#132/#128, control) — the verification section names only a bare
# "pytest -q" (no path-qualified token anywhere), verbatim template settings: unchanged
# behaviour — neither new stem prints, and the pre-existing bare-name PASS still does.
case_verify_bare_command() {
  local dir; dir="$(mk_repo verify-bare-command verify-bare-python verbatim)"
  run_doctor "$dir" "$stub_gh_dir:$PATH"
  expect_rc 0
  expect "covers the detected toolchain(s)"
  expect_absent "path-qualified verification interpreter"
}

# toolchain-grant-local-only (#175, ex-#158) — the bare-name toolchain allow-list check now reads
# the three-file settings union: a "Bash(pytest:*)" grant living ONLY in
# .claude/settings.local.json (write_settings's no-python-tool mode drops it from the checked-in
# .claude/settings.json) still satisfies the Python toolchain check — the exact scenario in the
# issue's user-visible failure (a consumer whose test runner is granted only in
# settings.local.json no longer gets a permanent spurious WARN).
case_toolchain_grant_local_only() {
  local dir; dir="$(mk_repo toolchain-grant-local-only base no-python-tool)"
  : > "$dir/pyproject.toml"
  printf '{"permissions":{"allow":["Bash(pytest:*)"]}}' > "$dir/.claude/settings.local.json"
  run_doctor "$dir" "$stub_gh_dir:$PATH"
  expect_rc 0
  expect "covers the detected toolchain(s)"
  expect_absent "Python project files found but no pytest/python/uv/poetry"
}

# toolchain-grant-absent (#175, non-vacuity control) — identical fixture minus the
# .claude/settings.local.json write: the Python toolchain WARN fires and the reassuring PASS is
# absent, proving toolchain-grant-local-only isn't passing regardless of the grant. Hand-verified:
# deleting the settings.local.json write from that case reproduces this case's expectations.
case_toolchain_grant_absent() {
  local dir; dir="$(mk_repo toolchain-grant-absent base no-python-tool)"
  : > "$dir/pyproject.toml"
  run_doctor "$dir" "$stub_gh_dir:$PATH"
  expect_rc 0
  expect "Python project files found but no pytest/python/uv/poetry"
  expect_absent "covers the detected toolchain(s)"
}

# write_record_body DIR TEXT — writes a synthetic issue body to DIR/gh-issue-body.json via
# jq -Rs '{body: .}', never a hand-escaped JSON literal (see the header's fixture contract note).
# Callers pass the destination gh-stub directory, one per case, and the jq source text is staged
# in DIR/record-body-src.txt beside it, never at a fixed $tmpbase path two concurrently running
# cases could both write.
write_record_body() {
  local ghdir="$1" text="$2"
  printf '%s\n' "$text" > "$ghdir/record-body-src.txt"
  jq -Rs '{body: .}' "$ghdir/record-body-src.txt" > "$ghdir/gh-issue-body.json"
}

case_record_complete() {
  local dir; dir="$(mk_repo record-complete scoped verbatim)"
  local ghdir="$tmpbase/record-complete-gh"
  build_stub_gh "$ghdir"
  write_record_body "$ghdir" '## Binding decisions

### Escalation triggers
text

### Migration posture
text

### Worked example
text'
  run_record_check "$dir" "$ghdir:$PATH" 42
  expect_rc 0
  expect "PASS  section: Binding decisions"
  expect "PASS  element: Escalation triggers"
  expect "PASS  element: Migration posture"
  expect "PASS  element: Worked example"
  expect_absent "FAIL"
  # #616: write_record_body stages its jq source file inside the case's own gh dir, never at one
  # fixed $tmpbase path that every record-* case would share once cases run concurrently.
  expect_no_file "$tmpbase/record-body-src.txt"
}

case_record_missing_element() {
  local dir; dir="$(mk_repo record-missing-element scoped verbatim)"
  local ghdir="$tmpbase/record-missing-element-gh"
  build_stub_gh "$ghdir"
  write_record_body "$ghdir" '## Binding decisions

### Escalation triggers
text

### Worked example
text'
  run_record_check "$dir" "$ghdir:$PATH" 42
  expect_rc 1
  expect "PASS  element: Escalation triggers"
  expect "FAIL  element: Migration posture"
  expect "PASS  element: Worked example"
}

case_record_no_declaration() {
  local dir; dir="$(mk_repo record-no-declaration base verbatim)"
  local ghdir="$tmpbase/record-no-declaration-gh"
  build_stub_gh "$ghdir"
  run_record_check "$dir" "$ghdir:$PATH" 42
  expect_rc 2
  expect_absent "PASS  element:"
  expect_absent "FAIL  element:"
}

case_record_comment_preserved() {
  local dir; dir="$(mk_repo record-comment-preserved record-comment verbatim)"
  local ghdir="$tmpbase/record-comment-preserved-gh"
  build_stub_gh "$ghdir"
  write_record_body "$ghdir" '## Binding decisions

### Escalation triggers
text

### Migration posture
text'
  run_record_check "$dir" "$ghdir:$PATH" 42
  expect_rc 1
  expect "PASS  element: Escalation triggers"
  expect "PASS  element: Migration posture"
  expect "FAIL  element: Rollback plan"
}

# record-fenced-body (#162) — the whole record (section + all three elements) lives only inside
# one fenced code block; the unrelated "## Overview" heading sits outside it. A fence-blind scan
# would find every heading anyway; the fence-aware scan must find none of them.
case_record_fenced_body() {
  local dir; dir="$(mk_repo record-fenced-body scoped verbatim)"
  local ghdir="$tmpbase/record-fenced-body-gh"
  build_stub_gh "$ghdir"
  write_record_body "$ghdir" '## Overview

Overview text, outside the fence.

```
## Binding decisions

### Escalation triggers
text

### Migration posture
text

### Worked example
text
```'
  run_record_check "$dir" "$ghdir:$PATH" 42
  expect_rc 1
  expect "FAIL  section: Binding decisions (no heading found)"
  expect "FAIL  element: Escalation triggers (no heading found)"
  expect "FAIL  element: Migration posture (no heading found)"
  expect "FAIL  element: Worked example (no heading found)"
  expect_absent "PASS  element:"
}

# record-empty-element (#162) — happy body except "### Migration posture" has nothing before the
# next heading: heading found, but no content, must FAIL distinguishably from "heading absent".
case_record_empty_element() {
  local dir; dir="$(mk_repo record-empty-element scoped verbatim)"
  local ghdir="$tmpbase/record-empty-element-gh"
  build_stub_gh "$ghdir"
  write_record_body "$ghdir" '## Binding decisions

### Escalation triggers
text

### Migration posture

### Worked example
text'
  run_record_check "$dir" "$ghdir:$PATH" 42
  expect_rc 1
  expect "PASS  element: Escalation triggers"
  expect "FAIL  element: Migration posture (heading found, no content under it)"
  expect "PASS  element: Worked example"
}

# record-nested-content (#162) — "### Migration posture" is immediately followed by a deeper
# "#### Details" sub-heading, then prose: the prose counts toward the parent element's span.
case_record_nested_content() {
  local dir; dir="$(mk_repo record-nested-content scoped verbatim)"
  local ghdir="$tmpbase/record-nested-content-gh"
  build_stub_gh "$ghdir"
  write_record_body "$ghdir" '## Binding decisions

### Escalation triggers
text

### Migration posture
#### Details
prose under the sub-heading

### Worked example
text'
  run_record_check "$dir" "$ghdir:$PATH" 42
  expect_rc 0
  expect "PASS  element: Migration posture"
  expect_absent "no content under it"
}

# record-fenced-content (#162) — "### Worked example"'s only content is a fenced block whose
# first line looks like a heading ("# not a heading"): the fenced block's inner line counts as
# content (the delimiter lines do not), and the in-fence "#" line must not be read as a heading
# (it stays invisible to the heading scan).
case_record_fenced_content() {
  local dir; dir="$(mk_repo record-fenced-content scoped verbatim)"
  local ghdir="$tmpbase/record-fenced-content-gh"
  build_stub_gh "$ghdir"
  write_record_body "$ghdir" '## Binding decisions

### Escalation triggers
text

### Migration posture
text

### Worked example
```
# not a heading
fenced content line
```'
  run_record_check "$dir" "$ghdir:$PATH" 42
  expect_rc 0
  expect "PASS  element: Worked example"
  expect_absent "no content under it"
}

# record-no-space-heading (#162) — the complete record written with no whitespace after the '#'
# run ("#Binding decisions", "###Escalation triggers", ...): none of it counts as a heading,
# matching claude_md_block/claude_md_section's own whitespace-required rule.
case_record_no_space_heading() {
  local dir; dir="$(mk_repo record-no-space-heading scoped verbatim)"
  local ghdir="$tmpbase/record-no-space-heading-gh"
  build_stub_gh "$ghdir"
  write_record_body "$ghdir" '#Binding decisions

###Escalation triggers
text

###Migration posture
text

###Worked example
text'
  run_record_check "$dir" "$ghdir:$PATH" 42
  expect_rc 1
  expect "FAIL  section: Binding decisions (no heading found)"
  expect_absent "PASS  element:"
}

# record-element-outside-section (#177) — "### Worked example" is a real, filled heading, but it
# sits under an unrelated later "## Appendix" section instead of nested under "## Binding
# decisions": it must FAIL distinguishably from both "no heading found" and "no content under
# it". Non-vacuity: method (a) — under the pre-#177 script (no nesting requirement), "Worked
# example" is found anywhere in the body and has content, so it PASSes and the whole check exits
# 0; observed pre-change verdict: rc 0, "PASS  element: Worked example", no FAIL lines at all.
case_record_element_outside_section() {
  local dir; dir="$(mk_repo record-element-outside-section scoped verbatim)"
  local ghdir="$tmpbase/record-element-outside-section-gh"
  build_stub_gh "$ghdir"
  write_record_body "$ghdir" '## Binding decisions

### Escalation triggers
text

### Migration posture
text

## Appendix

### Worked example
text'
  run_record_check "$dir" "$ghdir:$PATH" 42
  expect_rc 1
  expect "PASS  element: Escalation triggers"
  expect "PASS  element: Migration posture"
  expect "FAIL  element: Worked example (heading found outside the record section)"
}

# record-element-sibling-depth (#177) — "## Worked example" is a direct same-depth sibling of
# "## Binding decisions" (no intervening section), pinning the documented "same depth is not
# nested" consequence: the record-section span closes as soon as a same-or-shallower heading is
# seen outside a fence, so a same-depth heading never counts as inside it. Non-vacuity: method
# (a) — the pre-#177 script has no nesting requirement at all, so "Worked example" PASSes;
# observed pre-change verdict: rc 0, "PASS  element: Worked example", no FAIL lines at all.
case_record_element_sibling_depth() {
  local dir; dir="$(mk_repo record-element-sibling-depth scoped verbatim)"
  local ghdir="$tmpbase/record-element-sibling-depth-gh"
  build_stub_gh "$ghdir"
  write_record_body "$ghdir" '## Binding decisions

### Escalation triggers
text

### Migration posture
text

## Worked example
text'
  run_record_check "$dir" "$ghdir:$PATH" 42
  expect_rc 1
  expect "PASS  element: Escalation triggers"
  expect "PASS  element: Migration posture"
  expect "FAIL  element: Worked example (heading found outside the record section)"
}

# record-tilde-fence (#177) — the whole record (section + all three filled elements) lives only
# inside a '~~~' block; the unrelated "## Overview" heading sits outside it. The pre-#177 fence
# tracker only recognises backtick runs, so a '~~~' fence is invisible to it and every heading
# inside leaks through as if it were outside any fence. Non-vacuity: method (a) — observed
# pre-change verdict: rc 0, every heading (section + all three elements) PASSes, no FAIL lines.
case_record_tilde_fence() {
  local dir; dir="$(mk_repo record-tilde-fence scoped verbatim)"
  local ghdir="$tmpbase/record-tilde-fence-gh"
  build_stub_gh "$ghdir"
  write_record_body "$ghdir" '## Overview

Overview text, outside the fence.

~~~
## Binding decisions

### Escalation triggers
text

### Migration posture
text

### Worked example
text
~~~'
  run_record_check "$dir" "$ghdir:$PATH" 42
  expect_rc 1
  expect "FAIL  section: Binding decisions (no heading found)"
  expect "FAIL  element: Escalation triggers (no heading found)"
  expect "FAIL  element: Migration posture (no heading found)"
  expect "FAIL  element: Worked example (no heading found)"
  expect_absent "PASS  element:"
}

# record-nested-fence (#177) — a four-backtick-opened block (info string "markdown") whose
# content includes an inner, unmatched three-backtick line before the record and another right
# after it, before the real four-backtick closer; the record itself lives between them. The
# pre-#177 tracker toggles on ANY run of 3+ backticks regardless of length, so the inner
# three-backtick line right after the opener flips it back to "outside a fence" — leaking the
# whole record's headings through — and the second inner three-backtick line flips it "inside"
# again just before the real closer. The new fence-length-aware tracker requires a closer at
# least as long as the four-backtick opener, so neither inner three-backtick line closes it and
# the record stays hidden throughout. Non-vacuity: method (a) — observed pre-change verdict: rc
# 0, every heading (section + all three elements) PASSes, no FAIL lines.
case_record_nested_fence() {
  local dir; dir="$(mk_repo record-nested-fence scoped verbatim)"
  local ghdir="$tmpbase/record-nested-fence-gh"
  build_stub_gh "$ghdir"
  write_record_body "$ghdir" '## Overview

Overview text, outside the fence.

````markdown
```
## Binding decisions

### Escalation triggers
text

### Migration posture
text

### Worked example
text
```
````'
  run_record_check "$dir" "$ghdir:$PATH" 42
  expect_rc 1
  expect "FAIL  section: Binding decisions (no heading found)"
  expect "FAIL  element: Escalation triggers (no heading found)"
  expect "FAIL  element: Migration posture (no heading found)"
  expect "FAIL  element: Worked example (no heading found)"
  expect_absent "PASS  element:"
}

# record-indented-fence (#177) — the whole record lives inside a 2-space-indented '```' fence
# (opener and closer both indented; the record's own headings sit at column 0 inside it). The
# leading spaces on the fence lines are load-bearing source text, not formatting — do not
# reindent this heredoc. The pre-#177 tracker requires the fence delimiter at column 0
# (`/^```/`), so an indented delimiter is never recognised as a fence at all, and the scan runs
# the whole body as if it were never fenced — every heading (inside the "fence" and out) is found
# and, since it has following text or a nested heading, filled. Non-vacuity: method (a) —
# observed pre-change verdict: rc 0, every heading PASSes, no FAIL lines.
case_record_indented_fence() {
  local dir; dir="$(mk_repo record-indented-fence scoped verbatim)"
  local ghdir="$tmpbase/record-indented-fence-gh"
  build_stub_gh "$ghdir"
  write_record_body "$ghdir" '## Overview

- a list item

  ```
## Binding decisions

### Escalation triggers
text

### Migration posture
text

### Worked example
text
  ```'
  run_record_check "$dir" "$ghdir:$PATH" 42
  expect_rc 1
  expect "FAIL  section: Binding decisions (no heading found)"
  expect "FAIL  element: Escalation triggers (no heading found)"
  expect "FAIL  element: Migration posture (no heading found)"
  expect "FAIL  element: Worked example (no heading found)"
  expect_absent "PASS  element:"
}

# record-fence-close-rules (#177) — control case, all PASS: pins that the stricter closing rule
# genuinely closes (a broken closer would swallow every later element as "no heading found") and
# that a wrong-character run and an info-string run never close a fence early. "Escalation
# triggers"'s content is a '```' block containing a same-char, same-length run followed by an
# info string ("```js", must not close) and a wrong-character run ("~~~ still inside", must not
# close), then a real closer. "Migration posture"'s content is a '~~~' block containing a
# wrong-character run ("``` still inside", must not close), then a real closer. "Worked example"
# has plain text, no fence at all. Non-vacuity: method (a) — the pre-#177 tracker toggles on
# every 3+-backtick run regardless of character or trailing text ('~~~' runs never toggle it,
# only tilde-prefixed lines were ever invisible to it in other fixtures above), so "```js" inside
# "Escalation triggers"'s block toggles it back "outside" mid-block, the block's own closing
# "```" toggles it "inside" again, and "### Migration posture" is then read while "inside" — its
# heading pattern is gated on being outside a fence, so the line is swallowed as ordinary content
# instead of recorded as a heading at all, and the heading text "Migration posture" never enters
# the pre-#177 script's heading list. "Migration posture"'s own '~~~'-delimited block never
# toggles the backtick-only tracker, so its inner "``` still inside" line toggles it "outside"
# again in time for "### Worked example" to be read correctly. Observed pre-change verdict: rc 1,
# "PASS  element: Escalation triggers", "FAIL  element: Migration posture (no heading found)",
# "PASS  element: Worked example" — the new script's PASS for Migration posture is exactly what
# the old script's toggle-count coincidence gets wrong.
case_record_fence_close_rules() {
  local dir; dir="$(mk_repo record-fence-close-rules scoped verbatim)"
  local ghdir="$tmpbase/record-fence-close-rules-gh"
  build_stub_gh "$ghdir"
  write_record_body "$ghdir" '## Binding decisions

### Escalation triggers
```
```js
still inside
~~~ still inside
```

### Migration posture
~~~
``` still inside
~~~

### Worked example
plain text'
  run_record_check "$dir" "$ghdir:$PATH" 42
  expect_rc 0
  expect "PASS  element: Escalation triggers"
  expect "PASS  element: Migration posture"
  expect "PASS  element: Worked example"
  expect_absent "FAIL"
}

case_scoped_declared() {
  local dir; dir="$(mk_repo scoped-declared scoped verbatim)"
  run_doctor "$dir" "$stub_gh_scoped_dir:$PATH"
  expect_rc 0
  expect "scoped autonomy: declared"
  expect_absent "scoped autonomy: off"
  expect_absent "no 'Autonomy reserve' section"
  expect_absent "no 'Autonomy decision record' section"
}

case_scoped_reserve_missing() {
  local dir; dir="$(mk_repo scoped-reserve-missing scoped-record-only verbatim)"
  run_doctor "$dir" "$stub_gh_scoped_dir:$PATH"
  expect_rc 0
  expect "no 'Autonomy reserve' section"
  expect_absent "scoped autonomy: off"
}

# ratchet-fence-comment (#137/#142) — a '#' comment BETWEEN two data lines inside the ratchet
# section's fenced block must not truncate the section slice, and a bare ``` fence-delimiter
# line must not itself be mistaken for the backtick-quoted measurement command: the real command
# (after the fence) is still found, never executed (sentinel absent).
case_ratchet_fence_comment() {
  local dir; dir="$(mk_repo ratchet-fence-comment ratchet-fenced verbatim)"
  local trapdir="$dir/boobytrap-bin" sentinel="$dir/sentinel-touched"
  mkdir -p "$trapdir"
  { printf '#!%s\n' "$bash_bin"; printf 'touch %s\n' "$sentinel"; } > "$trapdir/tbf-boobytrap"
  chmod +x "$trapdir/tbf-boobytrap"
  run_doctor "$dir" "$stub_gh_dir:$trapdir:$PATH"
  expect_rc 0
  expect "tbf-boobytrap --cov"
  expect_absent "names no backtick-quoted measurement command"
  expect_no_file "$sentinel"
}

# postdeploy-grant-missing (#138/#142) — a declared post-merge command with no matching allow
# entry in .claude/settings.json: WARN naming the exact token and the literal
# "Bash(<token>:*)" entry to add, never a FAIL.
case_postdeploy_grant_missing() {
  local dir; dir="$(mk_repo postdeploy-grant-missing merge-postdeploy merge-allow-only)"
  run_doctor "$dir" "$stub_gh_dir:$PATH"
  expect_rc 0
  expect "post-merge verification: declared command(s) with no matching allow entry: tbf-boobytrap"
  expect "Bash(tbf-boobytrap:*)"
  expect_absent "post-merge verification: every declared command has a matching allow entry"
}

# postdeploy-grant-present (#138/#142) — every declared command's first token has a matching
# allow entry: PASS, no missing-grant WARN, and the check never executes the command it found a
# grant for (sentinel absent) — the never-execute guarantee applies to the present-grant branch
# too, not just the missing-grant one. The pre-existing declared-count line is unchanged (the
# '#' comment line is still counted there, while being skipped by the grant check itself).
case_postdeploy_grant_present() {
  local dir; dir="$(mk_repo postdeploy-grant-present merge-postdeploy postdeploy-grant)"
  local trapdir="$dir/boobytrap-bin" sentinel="$dir/sentinel-touched"
  mkdir -p "$trapdir"
  { printf '#!%s\n' "$bash_bin"; printf 'touch %s\n' "$sentinel"; } > "$trapdir/tbf-boobytrap"
  chmod +x "$trapdir/tbf-boobytrap"
  run_doctor "$dir" "$stub_gh_dir:$trapdir:$PATH"
  expect_rc 0
  expect "post-merge verification: every declared command has a matching allow entry"
  expect_absent "no matching allow entry"
  expect_no_file "$sentinel"
  expect "post-merge verification: declared (3 command line(s))"
}

# postdeploy-grant-local-only (#147) — the grant for the declared post-merge command lives ONLY
# in .claude/settings.local.json (the documented, machine-specific place for it), not in the
# checked-in .claude/settings.json: PASS, every declared command covered, no missing-grant WARN.
# Pins the three-file union the post-merge allow-entry check now reads instead of
# .claude/settings.json alone.
case_postdeploy_grant_local_only() {
  local dir; dir="$(mk_repo postdeploy-grant-local-only merge-postdeploy merge-allow-only)"
  printf '{"permissions":{"allow":["Bash(tbf-boobytrap:*)"]}}' > "$dir/.claude/settings.local.json"
  run_doctor "$dir" "$stub_gh_dir:$PATH"
  expect_rc 0
  expect "post-merge verification: every declared command has a matching allow entry"
  expect_absent "no matching allow entry"
}

# postdeploy-grant-user-only (#147) — same as postdeploy-grant-local-only, but the grant lives
# only in the user-level settings file. run_doctor already points CLAUDE_CONFIG_DIR at
# $dir/claudecfg, so this resolves to $dir/claudecfg/settings.json — hermetic, never the
# developer's real ~/.claude/settings.json.
case_postdeploy_grant_user_only() {
  local dir; dir="$(mk_repo postdeploy-grant-user-only merge-postdeploy merge-allow-only)"
  printf '{"permissions":{"allow":["Bash(tbf-boobytrap:*)"]}}' > "$dir/claudecfg/settings.json"
  run_doctor "$dir" "$stub_gh_dir:$PATH"
  expect_rc 0
  expect "post-merge verification: every declared command has a matching allow entry"
  expect_absent "no matching allow entry"
}

# baseline-short-sha (#141/#142) — a recorded '- commit:' value of exactly 7 hex characters that
# is a genuine prefix of origin/main's tip: treated as identifying that commit, not "behind".
case_baseline_short_sha() {
  local dir; dir="$(mk_repo baseline-short-sha base verbatim)"
  local sha; sha="$(seed_commit "$dir")"
  point_origin_ref "$dir" "$sha"
  write_baseline "$dir" "${sha:0:7}"
  run_doctor "$dir" "$stub_gh_dir:$PATH"
  expect_rc 0
  expect "verification baseline recorded (BASELINE.md at"
  expect_absent "verification baseline is behind"
}

# baseline-behind (#141/#142) — a 7-hex-char recorded value that is NOT a prefix of origin/main's
# current tip (the branch moved on): the prefix compare must still catch a genuinely stale
# baseline, not over-permissively pass every short value.
case_baseline_behind() {
  local dir; dir="$(mk_repo baseline-behind base verbatim)"
  local c1 c2
  c1="$(seed_commit "$dir")"
  c2="$(seed_commit "$dir")"
  point_origin_ref "$dir" "$c2"
  write_baseline "$dir" "${c1:0:7}"
  run_doctor "$dir" "$stub_gh_dir:$PATH"
  expect_rc 0
  expect "verification baseline is behind origin/main"
  expect_absent "verification baseline recorded (BASELINE.md at"
}

# baseline-too-short (#141/#142) — a recorded value under 7 hex characters cannot reliably
# identify a commit: WARN as malformed, not a silent PASS and not the "behind" wording (a 3-char
# value would otherwise glob-prefix-match almost anything).
case_baseline_too_short() {
  local dir; dir="$(mk_repo baseline-too-short base verbatim)"
  local sha; sha="$(seed_commit "$dir")"
  point_origin_ref "$dir" "$sha"
  write_baseline "$dir" "${sha:0:3}"
  run_doctor "$dir" "$stub_gh_dir:$PATH"
  expect_rc 0
  expect "BASELINE.md's '- commit:' value"
  expect_absent "verification baseline is behind"
  expect_absent "verification baseline recorded (BASELINE.md at"
}

# baseline-integration-branch (#761) — a baseline recorded on an integration branch is compared with
# that branch's tip on origin, not the default branch's: current while the two tips differ, behind
# once the branch moves on. A local branch named origin/integration/v5 supplies nothing.
# mutant:761-doctor-baseline-branch — the recorded branch is not read.
# mutant:761-doctor-baseline-short-ref — the tip is resolved by the short origin/<branch>.
case_baseline_integration_branch() {
  local dir; dir="$(mk_repo baseline-integration-branch base verbatim)"
  local c1 c2
  c1="$(seed_commit "$dir")"
  c2="$(seed_commit "$dir")"
  point_origin_ref "$dir" "$c1"
  (cd "$dir" && git update-ref refs/remotes/origin/integration/v5 "$c2" && git branch origin/integration/v5 "$c1")
  write_baseline "$dir" "$c2" "- branch: integration/v5"
  run_doctor "$dir" "$stub_gh_dir:$PATH"
  expect_rc 0
  expect "verification baseline recorded (BASELINE.md at"
  expect_absent "verification baseline is behind"
  write_baseline "$dir" "$c1" "- branch: integration/v5"
  run_doctor "$dir" "$stub_gh_dir:$PATH"
  expect_rc 0
  expect "verification baseline is behind origin/integration/v5"
  expect_absent "verification baseline recorded (BASELINE.md at"
}

# baseline-no-branch-line (#761) — with no '- branch:' line the default branch's tip is the one
# compared, current and behind.
# mutant:761-doctor-baseline-no-fallback — a missing line leaves nothing to compare with.
case_baseline_no_branch_line() {
  local dir; dir="$(mk_repo baseline-no-branch-line base verbatim)"
  local c1 c2
  c1="$(seed_commit "$dir")"
  c2="$(seed_commit "$dir")"
  point_origin_ref "$dir" "$c2"
  write_baseline "$dir" "$c2" ""
  run_doctor "$dir" "$stub_gh_dir:$PATH"
  expect_rc 0
  expect "verification baseline recorded (BASELINE.md at"
  write_baseline "$dir" "$c1" ""
  run_doctor "$dir" "$stub_gh_dir:$PATH"
  expect_rc 0
  expect "verification baseline is behind origin/main"
}

# version-report / version-unresolvable (#233) — bin/check-harness.sh's "harness version" section
# runs bin/harness-version.sh (mk_repo now copies it, plus a real .claude-plugin/plugin.json,
# into every fixture) by a fixed path and reports its printed "<version> <sha>" line verbatim as
# one PASS; missing/unresolvable is a WARN, never a FAIL. The expected version is measured at
# TEST time from THIS checkout's real .claude-plugin/plugin.json (jq -r .version), never
# hand-typed, so a release version bump can't break this case; the trailing space after the
# version in the `expect` needle is deliberate — it matches regardless of whether the fixture's
# fresh, commit-less git-init resolves a short SHA or "-".
case_version_report() {
  local dir want
  dir="$(mk_repo version-report base verbatim)"
  want="$(jq -r '.version' "$root/.claude-plugin/plugin.json")"
  run_doctor "$dir" "$stub_gh_dir:$PATH"
  expect_rc 0
  expect "harness version: $want "
}

case_version_unresolvable() {
  local dir
  dir="$(mk_repo version-unresolvable base verbatim)"
  rm -f "$dir/.claude-plugin/plugin.json"
  run_doctor "$dir" "$stub_gh_dir:$PATH"
  expect_rc 0
  expect "could not determine the installed harness version"
}

# version-cache-under-repo / version-plugin-root-checkout (#262-2) — pins bin/harness-version.sh's
# `.git`-presence guard (script line ~101: `[ -e "$plugin_root/.git" ]`) directly, rather than
# through the doctor: a fixture-version copy of the script (never the real jq -r .version, since
# .claude-plugin/plugin.json here is a throwaway fixture file, not this checkout's own) is placed
# two directories deep (cache/tbf/bin/) inside an ENCLOSING repo with a resolvable HEAD — the
# exact "a repo that copies the harness's bin/ scripts" shape the script's own header warns about
# (without the guard, `git -C <plugin_root> rev-parse` walks UP and finds the enclosing repo's
# .git). version-plugin-root-checkout is the non-vacuity control: the same fixture-version script,
# with the plugin root ITSELF the git checkout, so its own resolvable HEAD's short SHA is expected
# output, proving the harness can observe a real SHA at all. Measured mutant (delete
# `&& [ -e "$plugin_root/.git" ]` from bin/harness-version.sh's `if command -v git >/dev/null
# 2>&1 && [ -e "$plugin_root/.git" ]; then` line) — failing exactly: version-cache-under-repo (its
# stdout now contains the enclosing repo's short SHA instead of "-"); version-plugin-root-checkout
# stays green (its own checkout's SHA is the enclosing repo either way, so the mutant is a no-op
# there — the pairing that makes version-cache-under-repo's fail non-vacuous).
case_version_cache_under_repo() {
  local dir cache repo_sha
  dir="$tmpbase/version-cache-under-repo"
  mkdir -p "$dir"
  (cd "$dir" && git init -q) >/dev/null
  seed_commit "$dir" >/dev/null
  repo_sha="$(cd "$dir" && git rev-parse --short HEAD)"
  cache="$dir/cache/tbf"
  mkdir -p "$cache/bin" "$cache/.claude-plugin"
  cp "$root/bin/harness-version.sh" "$cache/bin/harness-version.sh"
  chmod +x "$cache/bin/harness-version.sh"
  printf '{"version": "0.0.0-fixture"}\n' > "$cache/.claude-plugin/plugin.json"
  run_version_script "$cache/bin/harness-version.sh"
  [ "$version_out" = "0.0.0-fixture -" ] || { __ok=0; __why="${__why}stdout: expected '0.0.0-fixture -', got '$version_out'\n"; }
  [ -z "$version_err" ] || { __ok=0; __why="${__why}stderr: expected empty, got '$version_err'\n"; }
  [ "$version_rc" -eq 0 ] || { __ok=0; __why="${__why}rc: expected 0, got $version_rc\n"; }
  case "$version_out" in
    *"$repo_sha"*) __ok=0; __why="${__why}stdout unexpectedly carries the enclosing repo's short sha ($repo_sha) — the .git-presence guard did not stop git from walking up to it\n" ;;
  esac
}

case_version_plugin_root_checkout() {
  local dir repo_sha
  dir="$tmpbase/version-plugin-root-checkout"
  mkdir -p "$dir/bin" "$dir/.claude-plugin"
  (cd "$dir" && git init -q) >/dev/null
  cp "$root/bin/harness-version.sh" "$dir/bin/harness-version.sh"
  chmod +x "$dir/bin/harness-version.sh"
  printf '{"version": "0.0.0-fixture"}\n' > "$dir/.claude-plugin/plugin.json"
  seed_commit "$dir" >/dev/null
  repo_sha="$(cd "$dir" && git rev-parse --short HEAD)"
  run_version_script "$dir/bin/harness-version.sh"
  [ "$version_out" = "0.0.0-fixture $repo_sha" ] || { __ok=0; __why="${__why}stdout: expected '0.0.0-fixture $repo_sha', got '$version_out'\n"; }
  [ -z "$version_err" ] || { __ok=0; __why="${__why}stderr: expected empty, got '$version_err'\n"; }
  [ "$version_rc" -eq 0 ] || { __ok=0; __why="${__why}rc: expected 0, got $version_rc\n"; }
}

# --- branch protection reporting (#234, review F4) -------------------------------------------
# The two WARN stems below are hand-typed literals that must match bin/check-harness.sh's
# PROTECTION_STRICT_WARN_STEM / PROTECTION_CHECKS_WARN_STEM verbatim — dev/selfcheck.sh
# assertion 4.38 pins that agreement mechanically. Each case's comment names the single-clause
# mutant actually run against bin/check-harness.sh.

# protection-strict-true — merge policy + the stub's default "healthy" protection document
# (required_status_checks.strict true, non-empty checks/contexts, required_pull_request_reviews
# present): the strict PASS line prints, neither WARN stem prints, the reviews line reads
# "configured", and no "(via rulesets)" suffix appears (the classic call succeeds). Measured
# mutant: inverting the strict compare (`= "true"` -> `= "false"` on the `if [ "$strict" =
# "true" ]` line) — the same shared block reads a ruleset-derived $prot unchanged (#418), so this
# also flips whichever protection-ruleset-* fixtures reach the strict compare.
case_protection_strict_true() {
  local dir; dir="$(mk_repo protection-strict-true merge verbatim)"
  local ghdir="$tmpbase/protection-strict-true-gh"
  build_stub_gh "$ghdir" main "" healthy
  run_doctor "$dir" "$ghdir:$PATH"
  expect_rc 0
  expect "branch protection: up-to-date branches are required before merge"
  expect_absent "branch protection: up-to-date branches are not required"
  expect_absent "branch protection: zero required status check contexts"
  expect "branch protection: required PR reviews are configured"
  expect_absent "(via rulesets)"
}

# protection-strict-false — strict false, non-empty checks/contexts, required_pull_request_reviews
# absent: the strict WARN stem prints, the contexts WARN stem is absent (contexts are non-zero),
# and the reviews line reads "not configured". Measured mutant: the reviews jq filter's `if
# .required_pull_request_reviews then "configured" else "not configured" end` replaced by the
# constant "configured" — the same shared block reads a ruleset-derived $prot unchanged (#418), so
# this also fails whichever protection-ruleset-* fixtures have no pull_request rule and assert the
# "not configured" line.
case_protection_strict_false() {
  local dir; dir="$(mk_repo protection-strict-false merge verbatim)"
  local ghdir="$tmpbase/protection-strict-false-gh"
  build_stub_gh "$ghdir" main "" strict-false
  run_doctor "$dir" "$ghdir:$PATH"
  expect_rc 0
  expect "branch protection: up-to-date branches are not required"
  expect_absent "branch protection: zero required status check contexts"
  expect "branch protection: required PR reviews are not configured"
}

# protection-zero-contexts — strict true, both checks and contexts empty: the contexts WARN stem
# prints, the strict WARN stem is absent. Measured mutant: the context-count comparison's `-gt 0`
# widened to `-ge 0` (`if [ "$ctx_count" -ge 0 ]`, true for any zero count this comparison sees) —
# the same shared block reads a ruleset-derived $prot unchanged (#418), so this also fails
# whichever protection-ruleset-* fixtures produce a zero context count.
case_protection_zero_contexts() {
  local dir; dir="$(mk_repo protection-zero-contexts merge verbatim)"
  local ghdir="$tmpbase/protection-zero-contexts-gh"
  build_stub_gh "$ghdir" main "" zero-contexts
  run_doctor "$dir" "$ghdir:$PATH"
  expect_rc 0
  expect "branch protection: zero required status check contexts"
  expect_absent "branch protection: up-to-date branches are not required"
}

# protection-no-status-checks — the protection document's required_status_checks key is entirely
# absent (not merely empty): both WARN stems print (fail-closed — an absent key is not treated as
# "nothing required, so nothing to warn about"). Measured mutant: a guard added before the whole
# strict/contexts/reviews block requiring `.required_status_checks != null`
# (`if $has_merge_policy && $jq_ready && printf '%s' "$prot" | jq -e '.required_status_checks !=
# null' >/dev/null 2>&1; then`), which skips the block entirely whenever that key is absent — the
# same shared block reads a ruleset-derived $prot unchanged (#418), so this also skips the block
# for whichever protection-ruleset-* fixtures' normalised document has no required_status_checks
# rule at all.
case_protection_no_status_checks() {
  local dir; dir="$(mk_repo protection-no-status-checks merge verbatim)"
  local ghdir="$tmpbase/protection-no-status-checks-gh"
  build_stub_gh "$ghdir" main "" no-status-checks
  run_doctor "$dir" "$ghdir:$PATH"
  expect_rc 0
  expect "branch protection: up-to-date branches are not required"
  expect "branch protection: zero required status check contexts"
}

# protection-no-policy — no "Merge autonomy policy" section at all (base variant), fed the
# strict-false protection document: today's single "branch protection enabled on main" PASS line
# prints and neither new stem prints — the widened report is silent without the policy gate,
# byte-for-byte the pre-#234 behaviour. Measured mutant: dropping the `$merge_effective` gate
# (`if $merge_effective && $jq_ready; then` -> `if $jq_ready; then`) — failing exactly
# protection-no-policy (the strict-false document now produces its WARN even with no policy
# section declared and no "Autonomy mode" section either).
case_protection_no_policy() {
  local dir; dir="$(mk_repo protection-no-policy base verbatim)"
  local ghdir="$tmpbase/protection-no-policy-gh"
  build_stub_gh "$ghdir" main "" strict-false
  run_doctor "$dir" "$ghdir:$PATH"
  expect_rc 0
  expect_absent "branch protection: up-to-date branches are not required"
  expect_absent "branch protection: zero required status check contexts"
  expect "branch protection enabled on main"
}

# protection-endpoint-fails — the protection endpoint call itself fails (stub `api) exit 1` on
# every path, including the ruleset fallback path): today's "no branch protection detected on
# main" WARN prints and neither new stem prints (the widened report never runs — there is no
# document to read). Measured mutant: appending `|| true` to the classic api-capturing condition
# (`if [ -n "$repo_slug" ] && prot="$(gh api ... 2>/dev/null)"; then` -> `... 2>/dev/null)" ||
# true; then`), which makes the classic branch always taken regardless of gh's exit status — this
# also breaks every protection-ruleset-* fixture, since the ruleset elif is then never reached.
case_protection_endpoint_fails() {
  local dir; dir="$(mk_repo protection-endpoint-fails merge verbatim)"
  local ghdir="$tmpbase/protection-endpoint-fails-gh"
  build_stub_gh "$ghdir" main "" fail
  run_doctor "$dir" "$ghdir:$PATH"
  expect_rc 0
  expect "no branch protection detected on main"
  expect_absent "branch protection: up-to-date branches are not required"
  expect_absent "branch protection: zero required status check contexts"
}

# protection-no-claude-md — no CLAUDE.md at all (removed after mk_repo, the only case that does
# so): the pre-existing "no CLAUDE.md" FAIL still fires (rc 1) and the `== summary:` footer still
# prints — the discriminator that proves the branch-protection section never reads $merge_effective
# (#311 — the variable it actually gates on now, in place of the pre-#311 $has_merge_policy) while
# unset under `set -u` (a hard abort cannot produce that footer). Neither new WARN stem prints
# (merge_effective is false with no CLAUDE.md to declare either the "Merge autonomy policy" or
# "Autonomy mode" section). Measured mutant: deleting the hoisted top-level `merge_effective=false`
# line (the assignment inside the CLAUDE.md-exists branch stays, so every other fixture — which
# always has a CLAUDE.md — is unaffected) — failing exactly protection-no-claude-md, with reason
# "missing: == summary:" (the doctor now dies with an unbound-variable error under `set -u` before
# reaching the branch-protection section's summary footer at all; `expect_rc 1` still happens to
# pass, since bash's own unbound-variable abort also exits 1 — the footer-presence assertion is
# what actually catches the crash).
case_protection_no_claude_md() {
  local dir; dir="$(mk_repo protection-no-claude-md merge verbatim)"
  rm -f "$dir/CLAUDE.md"
  local ghdir="$tmpbase/protection-no-claude-md-gh"
  build_stub_gh "$ghdir" main "" healthy
  run_doctor "$dir" "$ghdir:$PATH"
  expect_rc 1
  expect "no CLAUDE.md"
  expect "== summary:"
  expect_absent "branch protection: up-to-date branches are not required"
  expect_absent "branch protection: zero required status check contexts"
}

# --- branch protection: ruleset fallback (#418) -----------------------------------------------
# When the classic `branches/<b>/protection` call fails, the doctor falls back to the branch's
# effective ruleset rules (`rules/branches/<b>?per_page=100`). A ruleset counts as protection only
# via a QUALIFYING rule — type pull_request, required_status_checks or update (amendment A1) — so
# these fixtures also pin the qualifying-type filter, not just the fallback itself. The
# strict/contexts/reviews sub-checks below run through the exact same shared block #234 already
# pins above, fed a normalised document instead of the classic one.

# protection-ruleset-healthy — the classic call fails but the effective rules include a qualifying
# pull_request rule and a qualifying required_status_checks rule (strict true, two contexts),
# alongside two non-qualifying rules (deletion, non_fast_forward): PASS labelled "(via rulesets)",
# with the same three sub-check lines a classic document produces.
# mutant:418-rules-fallback-dropped — forcing the ruleset elif to `elif false; then` drops the
#   fallback entirely, so every PASSing protection-ruleset-* fixture falls through to "no branch
#   protection detected" instead.
# mutant:418-rules-pull-request — replacing the pull_request clause with a constant `{}` drops
#   required_pull_request_reviews from the normalised document, so this fixture's "configured"
#   line is replaced by "not configured".
case_protection_ruleset_healthy() {
  local dir; dir="$(mk_repo protection-ruleset-healthy merge verbatim)"
  local ghdir="$tmpbase/protection-ruleset-healthy-gh"
  build_stub_gh "$ghdir" main "" rules-healthy
  run_doctor "$dir" "$ghdir:$PATH"
  expect_rc 0
  expect "branch protection enabled on main (via rulesets)"
  expect "branch protection: up-to-date branches are required before merge"
  expect "branch protection: 2 required status check context(s) configured"
  expect "branch protection: required PR reviews are configured"
  expect_absent "no branch protection detected"
  expect_absent "branch protection: up-to-date branches are not required"
  expect_absent "branch protection: zero required status check contexts"
}

# protection-ruleset-multi — two qualifying required_status_checks rules (one org-sourced, strict
# false, context "selfcheck"; one repo-sourced, strict true, contexts "selfcheck" and "lint") plus
# a non-qualifying deletion rule, and no pull_request rule: strict reads true because ANY element
# is strict, contexts is the UNIQUE UNION (2, not the naive sum of 3), and reviews reads "not
# configured".
# mutant:418-rules-context-union — dropping `| unique` from the contexts expression widens the
#   count from 2 to 3 (the sum, double-counting "selfcheck").
case_protection_ruleset_multi() {
  local dir; dir="$(mk_repo protection-ruleset-multi merge verbatim)"
  local ghdir="$tmpbase/protection-ruleset-multi-gh"
  build_stub_gh "$ghdir" main "" rules-multi
  run_doctor "$dir" "$ghdir:$PATH"
  expect_rc 0
  expect "branch protection enabled on main (via rulesets)"
  expect "branch protection: up-to-date branches are required before merge"
  expect "branch protection: 2 required status check context(s) configured"
  expect "branch protection: required PR reviews are not configured"
  expect_absent "branch protection: up-to-date branches are not required"
}

# protection-ruleset-no-checks — the effective rules contain only non-qualifying types (deletion,
# non_fast_forward): under amendment A1's qualifying-rule rule, this does NOT count as protection —
# exactly today's "no branch protection detected" verdict, the same as an empty array.
# mutant:418-rules-nonempty — widening `[ "$rules_n" -gt 0 ]` to `-ge 0` makes a zero
#   qualifying-rule count also PASS, so this fixture (and protection-ruleset-empty, whose
#   qualifying count is likewise zero) claims "branch protection enabled" instead.
case_protection_ruleset_no_checks() {
  local dir; dir="$(mk_repo protection-ruleset-no-checks merge verbatim)"
  local ghdir="$tmpbase/protection-ruleset-no-checks-gh"
  build_stub_gh "$ghdir" main "" rules-no-checks
  run_doctor "$dir" "$ghdir:$PATH"
  expect_rc 0
  expect "no branch protection detected on main"
  expect_absent "branch protection enabled on main"
}

# protection-ruleset-empty — the rules endpoint returns `[]` (no rules at all): falls through to
# exactly today's "no branch protection detected" verdict.
# mutant:418-rules-nonempty — widening `[ "$rules_n" -gt 0 ]` to `-ge 0` makes a zero qualifying
#   count also PASS, so this fixture claims "branch protection enabled" instead.
case_protection_ruleset_empty() {
  local dir; dir="$(mk_repo protection-ruleset-empty merge verbatim)"
  local ghdir="$tmpbase/protection-ruleset-empty-gh"
  build_stub_gh "$ghdir" main "" rules-empty
  run_doctor "$dir" "$ghdir:$PATH"
  expect_rc 0
  expect "no branch protection detected on main"
  expect_absent "branch protection enabled on main"
  expect_absent "branch protection: up-to-date branches are not required"
  expect_absent "branch protection: zero required status check contexts"
}

# protection-ruleset-pr-only — the only rule is a qualifying pull_request rule (no
# required_status_checks rule at all): PASS "(via rulesets)", the no-checks WARNs (strict false,
# zero contexts, since there is no required_status_checks rule to read), and reviews "configured".
# mutant:418-rules-qualify-pr — removing pull_request from the qualifying-type filter drops this
#   fixture's only qualifying rule, so it falls through to "no branch protection detected" instead.
case_protection_ruleset_pr_only() {
  local dir; dir="$(mk_repo protection-ruleset-pr-only merge verbatim)"
  local ghdir="$tmpbase/protection-ruleset-pr-only-gh"
  build_stub_gh "$ghdir" main "" rules-pr-only
  run_doctor "$dir" "$ghdir:$PATH"
  expect_rc 0
  expect "branch protection enabled on main (via rulesets)"
  expect "branch protection: up-to-date branches are not required"
  expect "branch protection: zero required status check contexts"
  expect "branch protection: required PR reviews are configured"
}

# protection-ruleset-update-only — the only rule is a qualifying update rule (no
# required_status_checks or pull_request rule): PASS "(via rulesets)" — update counts toward
# protection on its own — and the no-checks WARNs, with reviews reading "not configured".
# mutant:418-rules-qualify-update — removing update from the qualifying-type filter drops this
#   fixture's only qualifying rule, so it falls through to "no branch protection detected" instead.
case_protection_ruleset_update_only() {
  local dir; dir="$(mk_repo protection-ruleset-update-only merge verbatim)"
  local ghdir="$tmpbase/protection-ruleset-update-only-gh"
  build_stub_gh "$ghdir" main "" rules-update-only
  run_doctor "$dir" "$ghdir:$PATH"
  expect_rc 0
  expect "branch protection enabled on main (via rulesets)"
  expect "branch protection: up-to-date branches are not required"
  expect "branch protection: zero required status check contexts"
  expect "branch protection: required PR reviews are not configured"
}

# --- CR-emitting jq (#674) ------------------------------------------------------------------
# A native Windows jq build ends every output line with CRLF. These cases put a stub `jq` first on
# the fixture PATH (build_stub_crlf_jq: the real jq, each output line extended with a CR) and pin
# the verdicts that change when the doctor reads jq output with the CR left on. What this proves:
# on a Unix userland, each pinned verdict is the same whether jq emits LF or CRLF. What it does
# not prove: the reporter's exact Windows symptom (as reported, the comparison fails there because
# the CR is stripped from one side only; here both sides carry it), native jq's real output format,
# or anything about another bin/ script. No Windows host runs these.
# mutant:674-jq-lf-no-strip — the jq_lf wrapper stops stripping the CR, so every scenario case
#   below sees CR-ended jq output.
# mutant:674-tmpl-deny-bare-jq — the template deny list is read with the bare jq, so its CR-ended
#   entries slip past the merge-entry filter and the guard-coverage sed.
# mutant:674-disable-hooks-bare-jq — the disableAllHooks scan reads with the bare jq, so
#   `true` plus a CR no longer equals `true` and the hooks-off WARN goes missing.
case_crlf_jq_stub_control() {
  local got want
  __ok=1; __why=""
  want="x$(printf '\r')"
  got="$(printf '%s' '{"a":"x"}' | "$stub_crlf_jq_dir/jq" -r .a; printf 'END')"
  if [ "$got" != "${want}"$'\n'"END" ]; then
    __ok=0; __why="${__why}stub jq did not emit x plus CR plus newline: '$got'\n"
  fi
  if printf 'not json' | "$stub_crlf_jq_dir/jq" -e . >/dev/null 2>&1; then
    __ok=0; __why="${__why}stub jq swallowed the real jq's non-zero exit\n"
  fi
}

case_crlf_jq_deny_filter() {
  local dir; dir="$(mk_repo crlf-jq-deny-filter base merge-deny-lifted)"
  run_doctor "$dir" "$stub_crlf_jq_dir:$stub_gh_dir:$PATH"
  expect_rc 0
  expect "permissions match the plugin's template"
  expect_absent "deny-list missing"
}

case_crlf_jq_drift_allow() {
  local dir; dir="$(mk_repo crlf-jq-drift-allow base drift)"
  run_doctor "$dir" "$stub_crlf_jq_dir:$stub_gh_dir:$PATH"
  expect_rc 0
  expect "allow-list missing 1 template entries: Bash(git commit:*); re-copy"
}

case_crlf_jq_stale_c() {
  local dir; dir="$(mk_repo crlf-jq-stale-c base stale-c-allow)"
  run_doctor "$dir" "$stub_crlf_jq_dir:$stub_gh_dir:$PATH"
  expect_rc 0
  expect "Bash(git -C * push *), Bash(git -C * status *)"
}

case_crlf_jq_guard_coverage() {
  local dir; dir="$(mk_repo crlf-jq-guard-coverage base verbatim)"
  run_doctor "$dir" "$stub_crlf_jq_dir:$stub_gh_alt_dir:$PATH"
  expect_rc 0
  expect "default-branch guard coverage: '$alt_branch' is missing deny entries:"
  expect_absent "has deny entries for every branch-scoped operation"
  while IFS= read -r op; do
    [ -n "$op" ] || continue
    expect "Bash(git $op $alt_branch:*)"
    expect "Bash(git -C * $op $alt_branch*)"
  done <<EOF
$tmpl_branch_ops
EOF
}

case_crlf_jq_scalars() {
  local dir; dir="$(mk_repo crlf-jq-scalars autonomy verbatim)"
  printf '{"disableAllHooks": true, "permissions": {"defaultMode": "auto"}}' > "$dir/.claude/settings.local.json"
  run_doctor "$dir" "$stub_crlf_jq_dir:$stub_gh_dir:$PATH"
  expect_rc 0
  expect "disableAllHooks: true in .claude/settings.local.json"
  expect ".claude/settings.local.json: auto"
}

case_crlf_jq_protection() {
  local dir; dir="$(mk_repo crlf-jq-protection merge verbatim)"
  run_doctor "$dir" "$stub_crlf_jq_dir:$stub_gh_dir:$PATH"
  expect_rc 0
  expect "branch protection: up-to-date branches are required before merge"
  expect "branch protection: 2 required status check context(s) configured"
  expect "branch protection: required PR reviews are configured"
  expect_absent "branch protection: up-to-date branches are not required"
}

case_crlf_jq_protection_ruleset() {
  local dir; dir="$(mk_repo crlf-jq-protection-ruleset merge verbatim)"
  local ghdir="$tmpbase/crlf-jq-protection-ruleset-gh"
  build_stub_gh "$ghdir" main "" rules-healthy
  run_doctor "$dir" "$stub_crlf_jq_dir:$ghdir:$PATH"
  expect_rc 0
  expect "branch protection enabled on main (via rulesets)"
  expect_absent "no branch protection detected"
}

# --- autonomy mode (#311) -----------------------------------------------------------------------
# Mutation proof lives in dev/mutants/doctor-tests.json (suite dev/doctor-tests.sh, filter
# "autonomy-mode-"), re-run by dev/mutant-driver.sh — the #359 registry idiom, not a prose table.
# mutant:311-merge-gate — reverts the merge verdict chain's $merge_effective back to
#   $has_merge_policy, so autonomous mode's implied merge autonomy no longer reaches it.
# mutant:311-ci-gate — reverts the CI-pinning gate back to $has_merge_policy, same regression for
#   that gate alone.
# mutant:311-protection-gate — reverts the branch-protection gate back to $has_merge_policy.
# mutant:311-first-fence — makes the first-fenced-block extraction pass the whole section through,
#   so a bare `mode: autonomous` line outside the fence switches the mode on (fail-open).
# mutant:311-mode-value — sets $autonomy_on on the "Autonomy mode" section's mere presence instead
#   of requiring a 'mode: autonomous' line, so an inert section (e.g. 'mode: manual') would
#   wrongly activate the mode.
# mutant:311-budget-bounds — widens the `0|1|2|3` kickback-budget case arm to also accept 9, so an
#   out-of-range value is silently honoured instead of falling back to the default with a WARN.
# mutant:311-defaultmode-sanitize — bypasses the bare-word `[A-Za-z]+` sanitiser, so an
#   unrecognised defaultMode value is echoed verbatim instead of printed as "(unrecognised value)".
# mutant:311-defaultmode-gate — prints the permissions.defaultMode line regardless of
#   $autonomy_on, so it leaks even with the mode off or inert.
case_autonomy_mode_off() {
  local dir; dir="$(mk_repo autonomy-mode-off base verbatim)"
  run_doctor "$dir" "$stub_gh_dir:$PATH"
  expect_rc 0
  expect "autonomy mode: off"
  expect_absent "permissions.defaultMode"
}

case_autonomy_mode_deny_in_place() {
  local dir; dir="$(mk_repo autonomy-mode-deny-in-place autonomy verbatim)"
  mkdir -p "$dir/.github/workflows"
  printf 'name: ci\non: [pull_request]\njobs:\n  build:\n    steps:\n      - uses: actions/checkout@v4\n' > "$dir/.github/workflows/ci.yml"
  run_doctor "$dir" "$stub_gh_dir:$PATH"
  expect_rc 0
  expect "autonomy mode: autonomous (kickback budget 2)"
  expect "half-activated"
  expect_absent "merge autonomy: off"
  expect "CI action pinning: 1 uses: ref(s)"
  expect_absent "post-merge verification"
}

case_autonomy_mode_active() {
  local dir; dir="$(mk_repo autonomy-mode-active autonomy merge-allow-only)"
  run_doctor "$dir" "$stub_gh_dir:$PATH"
  expect_rc 0
  expect "merge autonomy: active"
  expect_absent "half-activated"
}

case_autonomy_mode_protection() {
  local dir; dir="$(mk_repo autonomy-mode-protection autonomy merge-allow-only)"
  local ghdir="$tmpbase/autonomy-mode-protection-gh"
  build_stub_gh "$ghdir" main "" no-status-checks
  run_doctor "$dir" "$ghdir:$PATH"
  expect_rc 0
  expect "branch protection: up-to-date branches are not required"
  expect "branch protection: zero required status check contexts"
}

case_autonomy_mode_inert() {
  local dir; dir="$(mk_repo autonomy-mode-inert autonomy-inert verbatim)"
  local ghdir="$tmpbase/autonomy-mode-inert-gh"
  build_stub_gh "$ghdir" main "" strict-false
  run_doctor "$dir" "$ghdir:$PATH"
  expect_rc 0
  expect "autonomy mode: inert"
  expect "merge autonomy: off"
  expect_absent "branch protection: up-to-date branches are not required"
  expect_absent "permissions.defaultMode"
}

case_autonomy_mode_unfenced() {
  local dir; dir="$(mk_repo autonomy-mode-unfenced autonomy-unfenced verbatim)"
  run_doctor "$dir" "$stub_gh_dir:$PATH"
  expect_rc 0
  expect "autonomy mode: inert"
  expect_absent "autonomy mode: autonomous"
}

case_autonomy_mode_budget() {
  local dir; dir="$(mk_repo autonomy-mode-budget autonomy-budget verbatim)"
  run_doctor "$dir" "$stub_gh_dir:$PATH"
  expect_rc 0
  expect "autonomy mode: autonomous (kickback budget 3)"
}

case_autonomy_mode_budget_out_of_range() {
  local dir; dir="$(mk_repo autonomy-mode-budget-out-of-range autonomy-badbudget verbatim)"
  run_doctor "$dir" "$stub_gh_dir:$PATH"
  expect_rc 0
  expect "autonomy mode: kickback-budget '9'"
  expect "(kickback budget 2)"
}

case_autonomy_mode_default_mode() {
  local dir; dir="$(mk_repo autonomy-mode-default-mode autonomy verbatim)"
  printf '{"permissions":{"defaultMode":"auto"}}' > "$dir/.claude/settings.local.json"
  mkdir -p "$dir/claudecfg"
  printf '{"permissions":{"defaultMode":"not a mode!"}}' > "$dir/claudecfg/settings.json"
  run_doctor "$dir" "$stub_gh_dir:$PATH"
  expect_rc 0
  expect "permissions.defaultMode:"
  expect ".claude/settings.json: (unset)"
  expect ".claude/settings.local.json: auto"
  expect "claudecfg/settings.json: (unrecognised value)"
  expect_absent "not a mode!"
}

# --- governance paths (#331, folds in #330) -----------------------------------------------------
# Mutation proof lives in dev/mutants/doctor-tests.json (suite dev/doctor-tests.sh, filter
# "gov-"), re-run by dev/mutant-driver.sh — the #359 registry idiom, not a prose table.
# mutant:331-no-renames — drops --no-renames from the floor mode's own git diff call, so a rename
#   disappears instead of printing both its old and new path.
# mutant:331-case-fold — classifies the unlowered path, so case-insensitive matching breaks.
# mutant:331-seg-claude, mutant:331-seg-github — each
#   removes one built-in path-segment alternative from is_builtin.
# mutant:331-final-claude-md, mutant:331-final-action-yaml — each
#   removes one built-in final-segment alternative from is_builtin.
# mutant:331-lessons-exact-case — folds both sides of the lessons-only comparison to lowercase,
#   so a case-varied .Claude/LESSONS.md wrongly qualifies for lessons-only.
# mutant:331-lessons-sole — treats ANY governance set containing .claude/LESSONS.md as
#   lessons-only, dropping the "exactly one path" requirement.
# mutant:331-declared-ignored — skips the declared-glob matcher entirely.
# mutant:331-read-head — lists the head tree's CLAUDE.md entry instead of the base tree's for the
#   declared section (a head tree that cannot be listed reads as no entry), so a PR can loosen (or
#   lose) the rule it's held against.
# mutant:331-negation-accepted — deletes the '!'-prefixed-line malformed check.
# mutant:331-no-fence-reason — deletes the no-fence malformed check.
# mutant:331-unterminated — deletes the unterminated-fence malformed check.
# mutant:331-empty-list — deletes the no-globs malformed check.
# mutant:331-leading-slash — deletes the leading-slash malformed check.
# mutant:331-comment-skip — stops skipping '#'-prefixed lines inside the fenced block.
# mutant:331-empty-diff — deletes the zero-paths error, so an empty diff silently reports
#   verdict=none instead of erroring.
# mutant:331-hex-args — deletes the hex-format argument validation inside run_floor.
# mutant:331-git-error — ignores git diff's own exit status.
# mutant:331-absent-is-error — treats a base tree with no CLAUDE.md entry at all as an error,
#   instead of "only the built-in rules apply".
# mutant:331-doctor-malformed-pass — maps the doctor's malformed verdict to `ok` (PASS) instead of
#   `wrn` (WARN) in bin/check-harness.sh.
# mutant:331-doctor-script-missing — deletes the doctor's "could not validate" fallback WARN when
#   bin/governance-paths.sh is missing or unrunnable.
# mutant:331-none-verdict — reports verdict=hold instead of verdict=none when the governance set
#   is empty.
# mutant:331-doctor-absent-pass — reports the doctor's "none declared" PASS as a WARN instead.
# mutant:331-hex-64 — accepts 40-hex arguments only, so a 64-hex (SHA-256) base gets the usage error.
# mutant:331-glob-anchor — unanchors a declared glob containing '/', so x/infra/net/main.tf matches
#   infra/*.tf.
# mutant:331-check-unreadable — makes --check print "absent" for a missing file instead of exiting 2.
# mutant:331-toplevel-cd — drops the cd to the repo toplevel, so diff.relative hides paths outside
#   the caller's subdirectory.
# mutant:331-unbuffered — prints each governance:/changed: line as it is classified, so an error
#   after the first path leaves a path line ahead of verdict=error.

# Floor-mode fixtures (bin/governance-paths.sh run directly via run_gov, on mk_gov_repo fixtures).

case_gov_none() {
  local dir base head
  dir="$(mk_gov_repo gov-none)"
  printf '# CLAUDE.md\n\n## Verification\nRun `true`.\n' > "$dir/CLAUDE.md"
  base="$(gov_commit "$dir")"
  mkdir -p "$dir/src"
  printf 'x\n' > "$dir/src/app.txt"
  head="$(gov_commit "$dir")"
  run_gov "$dir" "$base" "$head"
  expect_rc 0
  expect_gov_out "changed: src/app.txt"
  expect_gov_out_absent "governance:"
  expect_gov_last "verdict=none"
  [ -z "$gov_err" ] || { __ok=0; __why="${__why}stderr: expected empty, got '$gov_err'\n"; }
}

# mutant:724-gov-gitlab-dir — a `.gitlab` segment is not governance.
# mutant:724-gov-gitlab-nested — a `.gitlab` segment is governance only at the repo root.
# mutant:724-gov-gitlab-ci — `.gitlab-ci.yml` is not governance.
# mutant:724-gov-gitlab-ci-suffix — any name ending in `.gitlab-ci.yml` is governance.
case_gov_builtin_rules() {
  local dir base head
  dir="$(mk_gov_repo gov-builtin-rules)"
  printf 'seed\n' > "$dir/seed.txt"
  base="$(gov_commit "$dir")"
  mkdir -p "$dir/.github" "$dir/.claude" "$dir/docs/adr" "$dir/adrs" "$dir/pkg/sub" \
    "$dir/tools/a" "$dir/tools/b" "$dir/src/adr-notes" "$dir/notes" "$dir/pkg/my.github"
  printf 'x\n' > "$dir/.github/dependabot.yml"
  printf 'x\n' > "$dir/.claude/settings.json"
  printf 'x\n' > "$dir/docs/adr/0001-x.md"
  printf 'x\n' > "$dir/adrs/0002-y.md"
  printf 'x\n' > "$dir/pkg/sub/CLAUDE.md"
  printf 'x\n' > "$dir/tools/a/action.yml"
  printf 'x\n' > "$dir/tools/b/Action.YAML"
  printf 'x\n' > "$dir/src/adr-notes/x.txt"
  printf 'x\n' > "$dir/notes/claude.md.txt"
  printf 'x\n' > "$dir/pkg/my.github/x.txt"
  mkdir -p "$dir/.gitlab/merge_request_templates" "$dir/sub" "$dir/pkg/.gitlab" "$dir/pkg/my.gitlab"
  printf 'x\n' > "$dir/pkg/.gitlab/x.yml"
  printf 'x\n' > "$dir/.gitlab/merge_request_templates/x.md"
  printf 'x\n' > "$dir/.gitlab-ci.yml"
  printf 'x\n' > "$dir/sub/.GitLab-CI.yml"
  printf 'x\n' > "$dir/pkg/my.gitlab/x.txt"
  printf 'x\n' > "$dir/notes/x.gitlab-ci.yml.txt"
  printf 'x\n' > "$dir/notes/my.gitlab-ci.yml"
  head="$(gov_commit "$dir")"
  run_gov "$dir" "$base" "$head"
  expect_rc 0
  expect_gov_out "governance: .gitlab/merge_request_templates/x.md"
  expect_gov_out "governance: pkg/.gitlab/x.yml"
  expect_gov_out "governance: .gitlab-ci.yml"
  expect_gov_out "governance: sub/.GitLab-CI.yml"
  expect_gov_out "changed: pkg/my.gitlab/x.txt"
  expect_gov_out "changed: notes/x.gitlab-ci.yml.txt"
  expect_gov_out "changed: notes/my.gitlab-ci.yml"
  expect_gov_out "governance: .github/dependabot.yml"
  expect_gov_out "governance: .claude/settings.json"
  expect_gov_out "governance: docs/adr/0001-x.md"
  expect_gov_out "governance: adrs/0002-y.md"
  expect_gov_out "governance: pkg/sub/CLAUDE.md"
  expect_gov_out "governance: tools/a/action.yml"
  expect_gov_out "governance: tools/b/Action.YAML"
  expect_gov_out "changed: src/adr-notes/x.txt"
  expect_gov_out "changed: notes/claude.md.txt"
  expect_gov_out "changed: pkg/my.github/x.txt"
  expect_gov_out_absent "governance: src/adr-notes/x.txt"
  expect_gov_out_absent "governance: notes/claude.md.txt"
  expect_gov_out_absent "governance: pkg/my.github/x.txt"
  expect_gov_last "verdict=hold"
}

case_gov_github_renamed() {
  local dir base head
  dir="$(mk_gov_repo gov-github-renamed)"
  (cd "$dir" && git config diff.renames true) >/dev/null
  mkdir -p "$dir/.github/workflows"
  printf 'name: ci\nfiller filler filler filler filler filler filler filler filler filler\n' \
    > "$dir/.github/workflows/ci.yml"
  base="$(gov_commit "$dir")"
  mkdir -p "$dir/ci"
  (cd "$dir" && git mv .github/workflows/ci.yml ci/pipeline.yml) >/dev/null
  head="$(gov_commit "$dir")"
  run_gov "$dir" "$base" "$head"
  expect_rc 0
  expect_gov_out "governance: .github/workflows/ci.yml"
  expect_gov_out "changed: ci/pipeline.yml"
  expect_gov_last "verdict=hold"
}

case_gov_case_varied_claude_dir() {
  local dir base head
  dir="$(mk_gov_repo gov-case-varied-claude-dir)"
  printf 'seed\n' > "$dir/seed.txt"
  base="$(gov_commit "$dir")"
  mkdir -p "$dir/.Claude"
  printf 'x\n' > "$dir/.Claude/LESSONS.md"
  head="$(gov_commit "$dir")"
  run_gov "$dir" "$base" "$head"
  expect_rc 0
  expect_gov_out "governance: .Claude/LESSONS.md"
  expect_gov_last "verdict=hold"
}

case_gov_lessons_only() {
  local dir base head
  dir="$(mk_gov_repo gov-lessons-only)"
  mkdir -p "$dir/.claude"
  printf 'line1\n' > "$dir/.claude/LESSONS.md"
  base="$(gov_commit "$dir")"
  printf 'line2\n' >> "$dir/.claude/LESSONS.md"
  mkdir -p "$dir/src"
  printf 'x\n' > "$dir/src/app.txt"
  head="$(gov_commit "$dir")"
  run_gov "$dir" "$base" "$head"
  expect_rc 0
  expect_gov_out "governance: .claude/LESSONS.md"
  expect_gov_out "changed: src/app.txt"
  expect_gov_last "verdict=lessons-only"
}

case_gov_lessons_plus_other() {
  local dir base head
  dir="$(mk_gov_repo gov-lessons-plus-other)"
  mkdir -p "$dir/.claude"
  printf 'line1\n' > "$dir/.claude/LESSONS.md"
  base="$(gov_commit "$dir")"
  printf 'line2\n' >> "$dir/.claude/LESSONS.md"
  mkdir -p "$dir/.github"
  printf 'x\n' > "$dir/.github/CODEOWNERS"
  head="$(gov_commit "$dir")"
  run_gov "$dir" "$base" "$head"
  expect_rc 0
  expect_gov_out "governance: .claude/LESSONS.md"
  expect_gov_out "governance: .github/CODEOWNERS"
  expect_gov_last "verdict=hold"
}

case_gov_declared_globs() {
  local dir base head
  dir="$(mk_gov_repo gov-declared-globs)"
  cat > "$dir/CLAUDE.md" <<'EOF'
# CLAUDE.md

## Governance paths
```
docs/policies/
# CI and bots
Jenkinsfile
.drone.yml
infra/*.tf
```
EOF
  base="$(gov_commit "$dir")"
  mkdir -p "$dir/docs/policies/sec" "$dir/ci" "$dir/infra/net" "$dir/.github/workflows"
  printf 'x\n' > "$dir/docs/policies/sec/p.md"
  printf 'x\n' > "$dir/ci/Jenkinsfile"
  printf 'x\n' > "$dir/.Drone.yml"
  printf 'x\n' > "$dir/infra/net/main.tf"
  printf 'x\n' > "$dir/.github/workflows/ci.yml"
  printf 'x\n' > "$dir/docs/policy.md"
  printf 'x\n' > "$dir/Jenkinsfile.bak"
  mkdir -p "$dir/x/infra/net" "$dir/sub/docs/policies"
  printf 'x\n' > "$dir/x/infra/net/main.tf"
  printf 'x\n' > "$dir/sub/docs/policies/p.md"
  head="$(gov_commit "$dir")"
  run_gov "$dir" "$base" "$head"
  expect_rc 0
  expect_gov_out "governance: docs/policies/sec/p.md"
  expect_gov_out "governance: ci/Jenkinsfile"
  expect_gov_out "governance: .Drone.yml"
  expect_gov_out "governance: infra/net/main.tf"
  expect_gov_out "governance: .github/workflows/ci.yml"
  expect_gov_out "changed: docs/policy.md"
  expect_gov_out "changed: Jenkinsfile.bak"
  expect_gov_out "changed: x/infra/net/main.tf"
  expect_gov_out "changed: sub/docs/policies/p.md"
  expect_gov_last "verdict=hold"
}

case_gov_declared_from_base() {
  local dir base head
  dir="$(mk_gov_repo gov-declared-from-base)"
  cat > "$dir/CLAUDE.md" <<'EOF'
# CLAUDE.md

## Governance paths
```
ops/
```
EOF
  base="$(gov_commit "$dir")"
  rm "$dir/CLAUDE.md"
  mkdir -p "$dir/ops"
  printf 'x\n' > "$dir/ops/deploy.sh"
  head="$(gov_commit "$dir")"
  run_gov "$dir" "$base" "$head"
  expect_rc 0
  expect_gov_out "governance: ops/deploy.sh"
  expect_gov_out "governance: CLAUDE.md"
  expect_gov_last "verdict=hold"
}

case_gov_section_negation() {
  local dir base head
  dir="$(mk_gov_repo gov-section-negation)"
  cat > "$dir/CLAUDE.md" <<'EOF'
# CLAUDE.md

## Governance paths
```
!.github/**
docs/
```
EOF
  base="$(gov_commit "$dir")"
  mkdir -p "$dir/src"
  printf 'x\n' > "$dir/src/app.txt"
  head="$(gov_commit "$dir")"
  run_gov "$dir" "$base" "$head"
  expect_rc 1
  expect_gov_last "verdict=error"
  expect_gov_err "negation"
  expect_gov_out_absent "changed:"
}

case_gov_section_no_fence() {
  local dir base head
  dir="$(mk_gov_repo gov-section-no-fence)"
  cat > "$dir/CLAUDE.md" <<'EOF'
# CLAUDE.md

## Governance paths

Just prose, no fenced block at all.
EOF
  base="$(gov_commit "$dir")"
  printf 'x\n' > "$dir/app.txt"
  head="$(gov_commit "$dir")"
  run_gov "$dir" "$base" "$head"
  expect_rc 1
  expect_gov_last "verdict=error"
  expect_gov_err "no-fence"
}

case_gov_empty_diff() {
  local dir base head
  dir="$(mk_gov_repo gov-empty-diff)"
  printf 'seed\n' > "$dir/seed.txt"
  base="$(gov_commit "$dir")"
  (cd "$dir" && git commit -q --allow-empty -m "empty") >/dev/null
  head="$(cd "$dir" && git rev-parse HEAD)"
  run_gov "$dir" "$base" "$head"
  expect_rc 1
  expect_gov_last "verdict=error"
  expect_gov_err "no paths"
}

case_gov_bad_args() {
  local dir base head
  dir="$(mk_gov_repo gov-bad-args)"
  printf 'seed\n' > "$dir/seed.txt"
  base="$(gov_commit "$dir")"
  printf 'x\n' > "$dir/app.txt"
  head="$(gov_commit "$dir")"
  run_gov "$dir" "--output=$dir/leak.txt" "$head"
  expect_rc 2
  expect_gov_last "verdict=error"
  expect_no_file "$dir/leak.txt"
}

case_gov_missing_object() {
  local dir base fake_head
  dir="$(mk_gov_repo gov-missing-object)"
  printf 'seed\n' > "$dir/seed.txt"
  base="$(gov_commit "$dir")"
  # A well-formed-looking 40-hex value, derived from $base so it's guaranteed hex and (with
  # overwhelming probability) not a real object in this fixture's tiny history.
  fake_head="0${base%?}"
  run_gov "$dir" "$base" "$fake_head"
  expect_rc 1
  expect_gov_last "verdict=error"
  expect_gov_err "git diff failed"
}

case_gov_control_char_path() {
  local dir base head blob basetree newtree mktree_input
  dir="$(mk_gov_repo gov-control-char-path)"
  printf 'x\n' > "$dir/normal.txt"
  base="$(gov_commit "$dir")"
  blob="$(cd "$dir" && printf 'evil content\n' | git hash-object -w --stdin)"
  basetree="$(cd "$dir" && git rev-parse "$base^{tree}")"
  mktree_input="$(mktemp)"
  # a.txt sorts before the newline path, so an unbuffered writer would already have printed its
  # changed: line when the control-character check fires — that is what pins the buffering.
  { (cd "$dir" && git ls-tree -z "$basetree"); printf '100644 blob %s\ta.txt\0' "$blob";
    printf '100644 blob %s\tevil\nfile.txt\0' "$blob"; } \
    > "$mktree_input"
  newtree="$(cd "$dir" && git mktree -z < "$mktree_input")"
  rm -f "$mktree_input"
  head="$(cd "$dir" && git commit-tree "$newtree" -p "$base" -m "embedded newline path")"
  run_gov "$dir" "$base" "$head"
  expect_rc 1
  expect_gov_last "verdict=error"
  expect_gov_out_absent "changed:"
}

case_gov_sha256_arg() {
  local dir base head
  dir="$(mk_gov_repo gov-sha256-arg)"
  printf 'seed\n' > "$dir/seed.txt"
  base="$(gov_commit "$dir")"
  printf 'x\n' > "$dir/app.txt"
  head="$(gov_commit "$dir")"
  # A 64-hex base passes argument validation (rc 1, base not found), never the usage error (rc 2).
  # Not "$base" plus zero padding: git reads a SHA-1 zero-padded to 64 hex as that SHA-1.
  run_gov "$dir" "eeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeee" "$head"
  expect_rc 1
  expect_gov_last "verdict=error"
  expect_gov_err "base commit not found"
}

case_gov_diff_relative() {
  local dir base head
  dir="$(mk_gov_repo gov-diff-relative)"
  mkdir -p "$dir/src" "$dir/.github"
  printf 'seed\n' > "$dir/src/seed.txt"
  base="$(gov_commit "$dir")"
  printf 'x\n' > "$dir/src/app.txt"
  printf 'x\n' > "$dir/.github/CODEOWNERS"
  head="$(gov_commit "$dir")"
  (cd "$dir" && git config diff.relative true)
  # Run from src/ with diff.relative set: only the cd to the toplevel keeps .github/ in the list.
  run_gov "$dir/src" "$base" "$head"
  expect_rc 0
  expect_gov_out "governance: .github/CODEOWNERS"
  expect_gov_last "verdict=hold"
}

case_gov_check_unreadable() {
  local dir
  dir="$(mk_gov_repo gov-check-unreadable)"
  run_gov "$dir" --check "$dir/no-such-CLAUDE.md"
  expect_rc 2
  [ -z "$gov_out" ] || { __ok=0; __why="${__why}stdout: expected empty, got '$gov_out'\n"; }
}

case_gov_base_no_claude_md() {
  local dir base head
  dir="$(mk_gov_repo gov-base-no-claude-md)"
  printf 'seed\n' > "$dir/seed.txt"
  base="$(gov_commit "$dir")"
  mkdir -p "$dir/src"
  printf 'x\n' > "$dir/src/app.txt"
  head="$(gov_commit "$dir")"
  run_gov "$dir" "$base" "$head"
  expect_rc 0
  expect_gov_last "verdict=none"
}

# Doctor-mode fixtures (through run_doctor on mk_repo variants).

case_gov_doctor_absent() {
  local dir; dir="$(mk_repo gov-doctor-absent base verbatim)"
  run_doctor "$dir" "$stub_gh_dir:$PATH"
  expect_rc 0
  expect "governance paths: none declared"
}

case_gov_doctor_declared() {
  local dir; dir="$(mk_repo gov-doctor-declared gov-declared verbatim)"
  run_doctor "$dir" "$stub_gh_dir:$PATH"
  expect_rc 0
  expect "governance paths: 3 declared glob(s)"
}

case_gov_doctor_empty() {
  local dir; dir="$(mk_repo gov-doctor-empty gov-empty verbatim)"
  run_doctor "$dir" "$stub_gh_dir:$PATH"
  expect_rc 0
  expect "WARN  governance paths: 'Governance paths' section is malformed (no-globs)"
}

case_gov_doctor_unterminated() {
  local dir; dir="$(mk_repo gov-doctor-unterminated gov-unterminated verbatim)"
  run_doctor "$dir" "$stub_gh_dir:$PATH"
  expect_rc 0
  expect "WARN  governance paths: 'Governance paths' section is malformed (unterminated-fence)"
}

case_gov_doctor_leading_slash() {
  local dir; dir="$(mk_repo gov-doctor-leading-slash gov-leading-slash verbatim)"
  run_doctor "$dir" "$stub_gh_dir:$PATH"
  expect_rc 0
  expect "WARN  governance paths: 'Governance paths' section is malformed (leading-slash)"
}

case_gov_doctor_script_missing() {
  local dir; dir="$(mk_repo gov-doctor-script-missing base verbatim)"
  rm -f "$dir/bin/governance-paths.sh"
  run_doctor "$dir" "$stub_gh_dir:$PATH"
  expect_rc 0
  expect "governance paths: could not validate"
}

# --- governance paths: a symlinked CLAUDE.md and bracket globs (#596, #595, #597) ----------------
# Mutation proof lives in dev/mutants/doctor-tests.json (suite dev/doctor-tests.sh), re-run by
# dev/mutant-driver.sh. These cases are named governance-*, never gov-*, so the 331-* records
# filtered on "gov-" do not run them.
# mutant:596-gov-link-text — reads a symlink entry's own blob (its link text) as the CLAUDE.md, so
#   the section behind the link never applies and no unusable link is ever an error.
# mutant:597-gov-dot-slash — deletes the leading-`./` strip from floor mode's base-tree link read,
#   so a CLAUDE.md -> ./AGENTS.md link is rejected for its `.` segment.
# mutant:595-gov-bracket-class — deletes the check that fails a bracket left outside a
#   route-parameter group, so [0-9] and its kin are read as literal text instead of malformed.
# mutant:595-gov-bracket-backslash — deletes the check that fails a backslash in an entry holding a
#   bracket, so `\[id]` passes the route-group strip and its '[' is rewritten into a character class.
# mutant:595-gov-bracket-literal — stops rewriting '[' as the bracket expression `[[]`, so a
#   route-parameter group matches as a character class again.
# mutant:595-gov-bracket-sed — lets a failed sed pass, both the validation of an entry's brackets
#   and their rewrite as literals, so an entry whose brackets could not be handled reads as
#   declared.

# link_target_md FILE — writes a CLAUDE.md-shaped link target whose "Autonomy reserve" and
# "Governance paths" sections both declare migrations/, so a reader of either script that wrongly
# followed a link to it reports migrations/0001.sql instead of failing.
link_target_md() {
  printf '# AGENTS.md\n\n## Autonomy reserve\n```\nmigrations/\n```\n\n## Governance paths\n```\nmigrations/\n```\n' > "$1"
}

# link_shape DIR SHAPE — builds, in the fixture repo DIR, the CLAUDE.md tree entry of one shape the
# one-hop rule rejects. Both bin/governance-paths.sh and bin/reserve-paths.sh read the base tree
# with that rule, so one builder serves both scripts' error rows.
link_shape() {
  local dir="$1" shape="$2"
  case "$shape" in
    absolute) ln -s /etc/hosts "$dir/CLAUDE.md" ;;
    escapes) ln -s ../AGENTS.md "$dir/CLAUDE.md" ;;
    missing) ln -s NOPE.md "$dir/CLAUDE.md" ;;
    missing-dir) ln -s nodir/AGENTS.md "$dir/CLAUDE.md" ;;
    dot-segment)
      mkdir "$dir/docs"
      link_target_md "$dir/docs/AGENTS.md"
      ln -s docs/./AGENTS.md "$dir/CLAUDE.md"
      ;;
    dot-slash-only) ln -s ./ "$dir/CLAUDE.md" ;;
    dot-slash-double)
      link_target_md "$dir/AGENTS.md"
      ln -s .//AGENTS.md "$dir/CLAUDE.md"
      ;;
    linked-dir)
      mkdir "$dir/docs"
      link_target_md "$dir/docs/AGENTS.md"
      ln -s docs "$dir/ldocs"
      ln -s ldocs/AGENTS.md "$dir/CLAUDE.md"
      ;;
    case-mismatch)
      link_target_md "$dir/AGENTS.md"
      ln -s agents.md "$dir/CLAUDE.md"
      ;;
    self) ln -s CLAUDE.md "$dir/CLAUDE.md" ;;
    control) ln -s "$(printf 'a\tb')" "$dir/CLAUDE.md" ;;
    chained)
      link_target_md "$dir/B.md"
      ln -s B.md "$dir/A.md"
      ln -s A.md "$dir/CLAUDE.md"
      ;;
    directory)
      mkdir "$dir/docs"
      printf 'x\n' > "$dir/docs/x"
      ln -s docs "$dir/CLAUDE.md"
      ;;
    claude-dir)
      mkdir "$dir/CLAUDE.md"
      printf 'x\n' > "$dir/CLAUDE.md/f"
      ;;
  esac
}

# gov_symlink_error_row SHAPE REASON — one error row of governance-symlink-error: a repo whose base
# tree holds a CLAUDE.md the one-hop rule cannot read (built by link_shape), a head that adds a path
# under migrations/. Floor mode must exit 1 with verdict=error as the whole of stdout (no
# governance: or changed: line, so never the built-in-only verdict=none or a followed link's hold),
# and stderr names the symlink and carries REASON, the one check that rejects this shape (a later
# check would reject some shapes too, with another reason, so REASON pins each check on its own).
gov_symlink_error_row() {
  local shape="$1" reason="$2" dir base head
  dir="$(mk_gov_repo "governance-symlink-$shape")"
  link_shape "$dir" "$shape"
  base="$(gov_commit "$dir")"
  mkdir -p "$dir/migrations"
  printf 'x\n' > "$dir/migrations/0001.sql"
  head="$(gov_commit "$dir")"
  run_gov "$dir" "$base" "$head"
  expect_rc 1
  res_expect_exact "[$shape] stdout" "verdict=error" "$gov_out"
  case "$shape" in
    claude-dir) : ;;
    *) expect_gov_err "is a symlink to" ;;
  esac
  expect_gov_err "$reason"
  # The link text is shown with every non-printable byte as `?`, never raw.
  [ "$shape" != control ] || expect_gov_err "'a?b'"
}

# gov_follow_row NAME LINK TARGET — one success row of governance-symlink-claude-md: a repo whose
# CLAUDE.md is a symlink with text LINK to the file TARGET, which holds a Governance paths section
# declaring ops/. Floor mode follows the link one hop in the base tree, so the head's ops/deploy.sh
# is governance (verdict=hold) and --check, which reads through the filesystem, agrees.
gov_follow_row() {
  local name="$1" link="$2" target="$3" dir base head
  dir="$(mk_gov_repo "governance-symlink-$name")"
  case "$target" in
    */*) mkdir -p "$dir/${target%/*}" ;;
  esac
  printf '# AGENTS.md\n\n## Governance paths\n```\nops/\n```\n' > "$dir/$target"
  ln -s "$link" "$dir/CLAUDE.md"
  base="$(gov_commit "$dir")"
  mkdir -p "$dir/ops" "$dir/src"
  printf 'x\n' > "$dir/ops/deploy.sh"
  printf 'x\n' > "$dir/src/app.txt"
  head="$(gov_commit "$dir")"
  run_gov "$dir" "$base" "$head"
  expect_rc 0
  res_expect_exact "[$link] stdout" "governance: ops/deploy.sh
changed: src/app.txt
verdict=hold" "$gov_out"
  res_expect_exact "[$link] stderr" "" "$gov_err"
  run_gov "$dir" --check "$dir/CLAUDE.md"
  expect_rc 0
  res_expect_exact "[$link] --check" "declared 1" "$gov_out"
}

# governance-symlink-claude-md — a CLAUDE.md that is a symlink in the base tree (the common
# CLAUDE.md -> AGENTS.md layout, written plain, with one or two leading ./ segments, or into a
# subdirectory) is followed ONE hop inside that tree: the Governance paths section in the target
# applies, and --check, which reads through the filesystem, agrees. A target without a section
# means the built-in rules only, never an error. A reader that treats the link text as the file
# finds no section and reports changed: for ops/deploy.sh; one that rejects a `./` link errors.
case_governance_symlink_claude_md() {
  local dir base head
  gov_follow_row follow-plain AGENTS.md AGENTS.md
  gov_follow_row follow-dot-slash ./AGENTS.md AGENTS.md
  gov_follow_row follow-dot-slash-twice ././AGENTS.md AGENTS.md
  gov_follow_row follow-subdir docs/AGENTS.md docs/AGENTS.md
  gov_follow_row follow-dot-slash-subdir ./docs/AGENTS.md docs/AGENTS.md

  dir="$(mk_gov_repo governance-symlink-no-section)"
  printf '# AGENTS\n\n## Verification\nRun `true`.\n' > "$dir/AGENTS.md"
  ln -s AGENTS.md "$dir/CLAUDE.md"
  base="$(gov_commit "$dir")"
  printf 'x\n' > "$dir/app.txt"
  head="$(gov_commit "$dir")"
  run_gov "$dir" "$base" "$head"
  expect_rc 0
  res_expect_exact "target without a section: stdout" "changed: app.txt
verdict=none" "$gov_out"
  res_expect_exact "target without a section: stderr" "" "$gov_err"
  run_gov "$dir" --check "$dir/CLAUDE.md"
  expect_rc 0
  res_expect_exact "target without a section: --check" "absent" "$gov_out"
}

# governance-symlink-error — a CLAUDE.md the one-hop rule cannot follow is verdict=error rc 1 in
# floor mode, never "no section": a link that is absolute, escapes, is missing, names a missing
# directory, has an inner `.` segment, is a bare `./` or `.//AGENTS.md`, goes through a symlinked
# directory, differs from its target in case, points at itself or at another symlink, holds a
# control character or names a directory, and a CLAUDE.md tree entry that is itself a directory.
# A reader that took the link text for the file, or a failed read for "no section", reports
# verdict=none for the first row.
case_governance_symlink_error() {
  gov_symlink_error_row absolute "is an absolute path"
  gov_symlink_error_row escapes "is not a plain relative path"
  gov_symlink_error_row missing "points at a missing file"
  gov_symlink_error_row missing-dir "whose directory is missing from that tree"
  gov_symlink_error_row dot-segment "is not a plain relative path"
  gov_symlink_error_row dot-slash-only "is not a plain relative path"
  gov_symlink_error_row dot-slash-double "is not a plain relative path"
  gov_symlink_error_row linked-dir "whose directory is missing from that tree"
  gov_symlink_error_row case-mismatch "points at a missing file"
  gov_symlink_error_row self "points at another symlink"
  gov_symlink_error_row control "holds a control character"
  gov_symlink_error_row chained "points at another symlink"
  gov_symlink_error_row directory "does not point at a file"
  gov_symlink_error_row claude-dir "neither a file nor a symlink"
}

# governance-route-brackets — a bracket group that names a route parameter (`[id]`, `[...slug]`,
# `[[id]]`, `[[...slug]]`) is literal in a declared glob, never a character class: the declared
# directories and file match their own bracketed names and not the one-character neighbours a class
# would match; `*` and `?` keep their fnmatch meaning beside a group; a bracket in a comment line is
# not an entry. A reader that leaves '[' to the case pattern reports app/api/s/route.ts and
# pages/i.tsx as governance and the bracketed names as changed.
case_governance_route_brackets() {
  local dir base head p
  dir="$(mk_gov_repo governance-route-brackets)"
  cat > "$dir/CLAUDE.md" <<'EOF'
# CLAUDE.md

## Governance paths
```
app/api/[...slug]/
pages/[id].tsx
blog/[[...slug]]/
shop/[[id]].tsx
lib/[tenant]/*.sql
cfg/app?.yml
# a comment may hold brackets: [0-9] [!x]
```
EOF
  base="$(gov_commit "$dir")"
  for p in 'app/api/[...slug]/route.ts' 'app/api/s/route.ts' 'pages/[id].tsx' 'pages/i.tsx' \
    'blog/[[...slug]]/page.tsx' 'blog/x/page.tsx' 'shop/[[id]].tsx' 'shop/i.tsx' \
    'lib/[tenant]/x.sql' 'lib/t/x.sql' 'cfg/app1.yml' 'cfg/app12.yml'; do
    mkdir -p "$dir/${p%/*}"
    printf 'x\n' > "$dir/$p"
  done
  head="$(gov_commit "$dir")"
  run_gov "$dir" "$base" "$head"
  expect_rc 0
  expect_gov_out "governance: app/api/[...slug]/route.ts"
  expect_gov_out "changed: app/api/s/route.ts"
  expect_gov_out "governance: pages/[id].tsx"
  expect_gov_out "changed: pages/i.tsx"
  expect_gov_out "governance: blog/[[...slug]]/page.tsx"
  expect_gov_out "changed: blog/x/page.tsx"
  expect_gov_out "governance: shop/[[id]].tsx"
  expect_gov_out "changed: shop/i.tsx"
  expect_gov_out "governance: lib/[tenant]/x.sql"
  expect_gov_out "changed: lib/t/x.sql"
  expect_gov_out "governance: cfg/app1.yml"
  expect_gov_out "changed: cfg/app12.yml"
  expect_gov_last "verdict=hold"
  run_gov "$dir" --check "$dir/CLAUDE.md"
  expect_rc 0
  res_expect_exact "--check" "declared 6" "$gov_out"
}

# gov_bracket_row ENTRY SHOWN — one row of governance-bracket-malformed: a base section holding a
# valid entry and then ENTRY (SHOWN is its printable label). --check prints exactly
# `malformed bracket` and exits 0; floor mode exits 1 with verdict=error as the whole of stdout
# (the output is buffered, so no governance: or changed: line precedes it), and its stderr names the
# reason `bracket` and never the entry.
gov_bracket_row() {
  local entry="$1" shown="$2" base head
  printf '# CLAUDE.md\n\n## Governance paths\n```\ndocs/\n%s\n```\n' "$entry" > "$gov_dir/CLAUDE.md"
  base="$(gov_commit "$gov_dir")"
  run_gov "$gov_dir" --check "$gov_dir/CLAUDE.md"
  expect_rc 0
  res_expect_exact "[$shown] --check" "malformed bracket" "$gov_out"
  printf 'changed\n' >> "$gov_dir/CLAUDE.md"
  head="$(gov_commit "$gov_dir")"
  run_gov "$gov_dir" "$base" "$head"
  expect_rc 1
  res_expect_exact "[$shown] floor stdout" "verdict=error" "$gov_out"
  case "$gov_err" in
    *"section at $base: bracket") : ;;
    *) __ok=0; __why="${__why}[$shown] stderr does not name the reason: '$gov_err'\n" ;;
  esac
  case "$gov_err" in
    *"$entry"*) __ok=0; __why="${__why}[$shown] stderr echoes the entry: '$gov_err'\n" ;;
  esac
}

# governance-bracket-malformed — a '[' or ']' outside a route-parameter group (a class, a range, a
# negated class, a set, an unbalanced bracket, an empty or digit-led group name, a group beside a
# class, a control byte in a group) and a backslash in an entry that holds a bracket (`\[id]`, whose
# group a strip would leave as a bare backslash) make the whole section malformed with the token
# `bracket`, in both modes: a glob that would match a character class instead of the name written
# is the fail-open this closes. A reader that hands the entry to the case pattern reports the
# section as declared.
case_governance_bracket_malformed() {
  local e
  gov_dir="$(mk_gov_repo governance-bracket-malformed)"
  printf 'seed\n' > "$gov_dir/seed.txt"
  while IFS= read -r e; do
    gov_bracket_row "$e" "$e"
  done <<'EOF'
src/[0-9]*.sql
[!x]
docs/[a-z]/
[12]
docs/[x
docs/x]
[...]
[1abc]
[[id]
[id]]
[[...]]
app/[id]/[0-9].ts
pages/\[id].tsx
app/api/\[...slug]/
docs/x\]
EOF
  gov_bracket_row "$(printf 'docs/[a\001z]/')" 'docs/[a?z]/'
}

# governance-bracket-sed-fails — the sed that checks an entry's brackets, and the one that rewrites
# each '[' as a literal, are fail-closed: a sed replaced by a stub that exits 2 on one program (the
# validation, then the rewrite), first on PATH, turns a route-parameter entry into a malformed
# `bracket` section in both modes, never `declared`. An empty validation result reads as "no
# bracket left", so a skipped status check would let the section through. The control row, a stub
# that fails on nothing, keeps the entry declared.
case_governance_bracket_sed_fails() {
  local dir base head real_sed stubs marker
  dir="$(mk_gov_repo governance-bracket-sed-fails)"
  printf '# CLAUDE.md\n\n## Governance paths\n```\npages/[id].tsx\n```\n' > "$dir/CLAUDE.md"
  base="$(gov_commit "$dir")"
  mkdir -p "$dir/pages"
  printf 'x\n' > "$dir/pages/i.tsx"
  head="$(gov_commit "$dir")"
  real_sed="$(command -v sed)"
  stubs="$tmpbase/governance-stub-sed"
  mkdir -p "$stubs"
  printf '#!/bin/sh\ncase "$*" in *"$GOV_TEST_SED_FAIL"*) exit 2 ;; esac\nexec %s "$@"\n' "$real_sed" > "$stubs/sed"
  chmod +x "$stubs/sed"
  for marker in 'A-Za-z_' '[[]'; do
    GOV_TEST_SED_FAIL="$marker" PATH="$stubs:$PATH" run_gov "$dir" "$base" "$head"
    expect_rc 1
    res_expect_exact "[$marker] floor stdout" "verdict=error" "$gov_out"
    expect_gov_err "bracket"
    GOV_TEST_SED_FAIL="$marker" PATH="$stubs:$PATH" run_gov "$dir" --check "$dir/CLAUDE.md"
    expect_rc 0
    res_expect_exact "[$marker] --check" "malformed bracket" "$gov_out"
  done
  GOV_TEST_SED_FAIL='no-such-program-text' PATH="$stubs:$PATH" run_gov "$dir" --check "$dir/CLAUDE.md"
  expect_rc 0
  res_expect_exact "control --check" "declared 1" "$gov_out"
  GOV_TEST_SED_FAIL='no-such-program-text' PATH="$stubs:$PATH" run_gov "$dir" "$base" "$head"
  expect_rc 0
  res_expect_exact "control floor" "changed: pages/i.tsx
verdict=none" "$gov_out"
}

# governance-paths-mode-verdicts (#659) — the --paths mode, in a plain non-git directory with a
# booby-trapped git first on PATH (the sentinel must stay absent: it runs no git command): built-in
# rules alone, a declared glob from FILE, the input order of the output lines, the lessons-only
# verdict, a last path with no trailing newline, and parity — the same path list through floor mode
# (a repo diff) and through --paths with that repo's CLAUDE.md prints byte-identical stdout.
# mutant:659-paths-last-line — feeds the classifier the paths without a closing newline, so the
# last path is never read and the verdict, or the whole list, goes missing.
case_governance_paths_mode_verdicts() {
  local dir trap sentinel in
  dir="$tmpbase/governance-paths-mode-verdicts"
  trap="$dir/trap-bin"
  sentinel="$dir/sentinel-touched"
  in="$dir/input.txt"
  mkdir -p "$trap" "$dir/home"
  { printf '#!%s\n' "$bash_bin"; printf 'touch %s\n' "$sentinel"; } > "$trap/git"
  chmod +x "$trap/git"
  printf '# CLAUDE.md\n\nNo section.\n' > "$dir/plain.md"
  printf '# CLAUDE.md\n\n## Governance paths\n```\ndocs/policies/\n```\n' > "$dir/declared.md"
  printf 'src/a\n' > "$in"
  PATH="$trap:$PATH" run_gov_in "$dir" "$in" --paths "$dir/plain.md"
  expect_rc 0
  res_expect_exact "none" "changed: src/a
verdict=none" "$gov_out"
  printf 'src/a\n.github/x.yml\n' > "$in"
  PATH="$trap:$PATH" run_gov_in "$dir" "$in" --paths "$dir/plain.md"
  expect_rc 0
  res_expect_exact "hold" "changed: src/a
governance: .github/x.yml
verdict=hold" "$gov_out"
  printf '.claude/LESSONS.md\nsrc/a\n' > "$in"
  PATH="$trap:$PATH" run_gov_in "$dir" "$in" --paths "$dir/plain.md"
  expect_rc 0
  res_expect_exact "lessons-only" "governance: .claude/LESSONS.md
changed: src/a
verdict=lessons-only" "$gov_out"
  printf 'docs/policies/a.md\n' > "$in"
  PATH="$trap:$PATH" run_gov_in "$dir" "$in" --paths "$dir/declared.md"
  expect_rc 0
  res_expect_exact "declared glob" "governance: docs/policies/a.md
verdict=hold" "$gov_out"
  PATH="$trap:$PATH" run_gov_in "$dir" "$in" --paths "$dir/plain.md"
  res_expect_exact "glob not declared" "changed: docs/policies/a.md
verdict=none" "$gov_out"
  printf 'src/a\n.github/x' > "$in"
  PATH="$trap:$PATH" run_gov_in "$dir" "$in" --paths "$dir/plain.md"
  expect_rc 0
  res_expect_exact "no trailing newline" "changed: src/a
governance: .github/x
verdict=hold" "$gov_out"
  expect_no_file "$sentinel"

  local repo base head floor_out
  repo="$(mk_gov_repo governance-paths-mode-parity)"
  mkdir -p "$repo/home"
  cp "$dir/declared.md" "$repo/CLAUDE.md"
  base="$(gov_commit "$repo")"
  mkdir -p "$repo/src" "$repo/.github" "$repo/docs/policies" "$repo/Docs"
  printf 'x\n' > "$repo/src/a"
  printf 'x\n' > "$repo/.github/x.yml"
  printf 'x\n' > "$repo/docs/policies/a.md"
  printf 'x\n' > "$repo/Docs/Readme"
  head="$(gov_commit "$repo")"
  run_gov "$repo" "$base" "$head"
  expect_rc 0
  floor_out="$gov_out"
  grep -v '^verdict=' <<<"$floor_out" | sed 's/^[a-z]*: //' > "$in"
  run_gov_in "$repo" "$in" --paths "$repo/CLAUDE.md"
  expect_rc 0
  res_expect_exact "parity" "$floor_out" "$gov_out"
  expect_gov_last "verdict=hold"
}

# governance-paths-mode-errors (#659) — every --paths failure prints verdict=error alone on stdout
# and no path line: empty stdin, an inner blank line, a CR or TAB in a path and a malformed section
# exit 1 (the section's reason on stderr, never the glob); a missing FILE and a wrong argument
# count exit 2.
# mutant:659-paths-empty-ok — deletes the empty-or-blank-input error, so empty stdin or a blank
# line is classified as an empty path.
# mutant:659-paths-malformed-ignored — deletes run_paths's malformed-section error, so a section
# --check calls malformed is read as no globs.
case_governance_paths_mode_errors() {
  local dir in
  dir="$tmpbase/governance-paths-mode-errors"
  in="$dir/input.txt"
  mkdir -p "$dir/home"
  printf '# CLAUDE.md\n\nNo section.\n' > "$dir/plain.md"
  printf '# CLAUDE.md\n\n## Governance paths\n```\n!secret-glob\n```\n' > "$dir/negation.md"
  : > "$in"
  run_gov_in "$dir" "$in" --paths "$dir/plain.md"
  expect_rc 1
  res_expect_exact "empty stdin" "verdict=error" "$gov_out"
  printf 'src/a\n\nsrc/b\n' > "$in"
  run_gov_in "$dir" "$in" --paths "$dir/plain.md"
  expect_rc 1
  res_expect_exact "blank line" "verdict=error" "$gov_out"
  printf 'src/a\r\nsrc/b\n' > "$in"
  run_gov_in "$dir" "$in" --paths "$dir/plain.md"
  expect_rc 1
  res_expect_exact "CR" "verdict=error" "$gov_out"
  printf 'src/a\nsrc\tb\n' > "$in"
  run_gov_in "$dir" "$in" --paths "$dir/plain.md"
  expect_rc 1
  res_expect_exact "TAB" "verdict=error" "$gov_out"
  printf 'src/a\n' > "$in"
  run_gov_in "$dir" "$in" --paths "$dir/negation.md"
  expect_rc 1
  res_expect_exact "negation" "verdict=error" "$gov_out"
  expect_gov_err "negation"
  case "$gov_err" in *secret-glob*) __ok=0; __why="${__why}stderr echoes a declared glob\n" ;; esac
  run_gov_in "$dir" "$in" --paths "$dir/no-such-file.md"
  expect_rc 2
  res_expect_exact "missing FILE" "verdict=error" "$gov_out"
  run_gov_in "$dir" "$in" --paths
  expect_rc 2
  res_expect_exact "no FILE" "verdict=error" "$gov_out"
  run_gov_in "$dir" "$in" --paths "$dir/plain.md" extra
  expect_rc 2
  res_expect_exact "extra argument" "verdict=error" "$gov_out"
}

# --- governance paths: a head behind the base (#680) ---
# Floor mode diffs from the single merge base of the two arguments, so a path only the base tip
# changed after the head branched is never listed; with no single merge base it diffs from the base
# tip. Case names start `governance-behind-`, never `gov-`, so the `gov-` registry filter never
# selects them. res_expect_exact (defined below) is a whole-stream comparison.
# governance-behind-none — the head adds one ordinary file; the base tip (same parent) edits
# CLAUDE.md and adds an ADR. Row 1 lists only the head's own file and ends verdict=none; row 2, a
# head that is an ancestor of the base tip, has no changes of its own and is verdict=error.
# mutant:680-gov-two-dot — diffs the base tip against the head again, so the base-side CLAUDE.md
# and ADR changes are listed as the head's.
case_governance_behind_none() {
  local dir a h t
  dir="$(mk_gov_repo governance-behind-none)"
  mkdir -p "$dir/src" "$dir/docs/adr"
  printf '# CLAUDE.md\n\nPlain.\n' > "$dir/CLAUDE.md"
  printf 'seed\n' > "$dir/src/seed.txt"
  a="$(gov_commit "$dir")"
  printf 'app\n' > "$dir/src/app.txt"
  h="$(gov_commit "$dir")"
  (cd "$dir" && git checkout -q -b base-line "$a") >/dev/null
  printf '# CLAUDE.md\n\nPlain, edited on the base.\n' > "$dir/CLAUDE.md"
  printf 'adr\n' > "$dir/docs/adr/0002-new.md"
  t="$(gov_commit "$dir")"
  run_gov "$dir" "$t" "$h"
  expect_rc 0
  res_expect_exact "behind head" "changed: src/app.txt
verdict=none" "$gov_out"
  res_expect_exact "behind head stderr" "" "$gov_err"
  run_gov "$dir" "$t" "$a"
  expect_rc 1
  res_expect_exact "ancestor head" "verdict=error" "$gov_out"
  expect_gov_err "no paths"
}

# governance-behind-own-governance — the same base-side change, but the head's own governance
# change still counts: row 1 a CODEOWNERS file is verdict=hold with no base-side line; row 2 the
# head's only governance change is a LESSONS.md append, so the verdict is lessons-only (a two-dot
# diff would add the base's CLAUDE.md and make it hold).
# mutant:680-gov-two-dot — as above: the base-side lines appear and lessons-only becomes hold.
case_governance_behind_own_governance() {
  local dir a h1 h2 t
  dir="$(mk_gov_repo governance-behind-own-governance)"
  mkdir -p "$dir/src" "$dir/docs/adr" "$dir/.claude" "$dir/.github"
  printf '# CLAUDE.md\n\nPlain.\n' > "$dir/CLAUDE.md"
  printf 'seed\n' > "$dir/src/seed.txt"
  printf -- '- lesson one\n' > "$dir/.claude/LESSONS.md"
  a="$(gov_commit "$dir")"
  (cd "$dir" && git checkout -q -b head-one "$a") >/dev/null
  printf 'owners\n' > "$dir/.github/CODEOWNERS"
  printf 'app\n' > "$dir/src/app.txt"
  h1="$(gov_commit "$dir")"
  (cd "$dir" && git checkout -q -b head-two "$a") >/dev/null
  printf -- '- lesson two\n' >> "$dir/.claude/LESSONS.md"
  printf 'app\n' > "$dir/src/app.txt"
  h2="$(gov_commit "$dir")"
  (cd "$dir" && git checkout -q -b base-line "$a") >/dev/null
  printf '# CLAUDE.md\n\nPlain, edited on the base.\n' > "$dir/CLAUDE.md"
  printf 'adr\n' > "$dir/docs/adr/0002-new.md"
  t="$(gov_commit "$dir")"
  run_gov "$dir" "$t" "$h1"
  expect_rc 0
  res_expect_exact "own governance" "governance: .github/CODEOWNERS
changed: src/app.txt
verdict=hold" "$gov_out"
  run_gov "$dir" "$t" "$h2"
  expect_rc 0
  res_expect_exact "lessons only" "governance: .claude/LESSONS.md
changed: src/app.txt
verdict=lessons-only" "$gov_out"
}

# governance-behind-no-single-base — two histories where the merge base is not one commit. Row 1 is
# a criss-cross (two merge bases): the diff falls back to the base tip, so the base-only CLAUDE.md
# edit is listed. Row 2 has no common ancestor: the fallback lists every path that differs.
# mutant:680-gov-mb-first — drops --all, so one arbitrary merge base of the criss-cross is the
# comparison point and the base-only CLAUDE.md edit is not listed.
# mutant:680-gov-mb-guard — uses the merge-base output unguarded, so a two-line value (row 1) or an
# empty value (row 2) reaches git diff instead of the base-tip fallback.
case_governance_behind_no_single_base() {
  local dir a b1 b2 x t0 h0 t h mb_lines
  dir="$(mk_gov_repo governance-behind-no-single-base)"
  mkdir -p "$dir/src"
  printf '# CLAUDE.md\n\nPlain.\n' > "$dir/CLAUDE.md"
  a="$(gov_commit "$dir")"
  (cd "$dir" && git checkout -q -b side-one "$a") >/dev/null
  printf 'one\n' > "$dir/b1.txt"
  b1="$(gov_commit "$dir")"
  (cd "$dir" && git checkout -q -b side-two "$a") >/dev/null
  printf 'two\n' > "$dir/b2.txt"
  b2="$(gov_commit "$dir")"
  (cd "$dir" && git checkout -q -b both "$b1") >/dev/null
  printf 'two\n' > "$dir/b2.txt"
  x="$(gov_commit "$dir")"
  t0="$(cd "$dir" && git commit-tree "${x}^{tree}" -p "$b1" -p "$b2" -m t0)"
  h0="$(cd "$dir" && git commit-tree "${x}^{tree}" -p "$b2" -p "$b1" -m h0)"
  (cd "$dir" && git checkout -q -b base-line "$t0") >/dev/null
  printf '# CLAUDE.md\n\nPlain, edited on the base.\n' > "$dir/CLAUDE.md"
  t="$(gov_commit "$dir")"
  (cd "$dir" && git checkout -q -b head-line "$h0") >/dev/null
  printf 'app\n' > "$dir/src/app.txt"
  h="$(gov_commit "$dir")"
  mb_lines="$(cd "$dir" && git merge-base --all "$t" "$h" | wc -l | tr -d ' ')"
  res_expect_exact "criss-cross has two merge bases" "2" "$mb_lines"
  run_gov "$dir" "$t" "$h"
  expect_rc 0
  res_expect_exact "criss-cross" "governance: CLAUDE.md
changed: src/app.txt
verdict=hold" "$gov_out"

  local dir2 ba blob tree hu
  dir2="$(mk_gov_repo governance-behind-unrelated)"
  printf '# CLAUDE.md\n\nPlain.\n' > "$dir2/CLAUDE.md"
  printf 'a\n' > "$dir2/a.txt"
  ba="$(gov_commit "$dir2")"
  blob="$(cd "$dir2" && printf 'app\n' | git hash-object -w --stdin)"
  tree="$(cd "$dir2" && printf '100644 blob %s\tapp.txt\n' "$blob" | git mktree)"
  hu="$(cd "$dir2" && git commit-tree "$tree" -m unrelated)"
  run_gov "$dir2" "$ba" "$hu"
  expect_rc 0
  res_expect_exact "unrelated histories" "governance: CLAUDE.md
changed: a.txt
changed: app.txt
verdict=hold" "$gov_out"
}

# ---------------------------------------------------------------------------------------------
# bin/reserve-paths.sh (#552), run directly via run_res on mk_gov_repo fixtures (diff mode and
# --check mode), and through the doctor on mk_repo fixtures. Every case that compares a whole
# stdout does it inline, so no needle-taking helper is added beyond the expect_gov_* family.

# res_claude_md FILE BODY — writes a CLAUDE.md whose "Autonomy reserve" section is one fenced block
# holding BODY (newline-separated lines, written verbatim).
res_claude_md() {
  printf '# CLAUDE.md\n\n## Autonomy reserve\n```\n%s\n```\n' "$2" > "$1"
}

# res_expect_exact LABEL EXPECTED ACTUAL — a whole-stream comparison, labelled so a failure names
# the row it belongs to. A degenerate empty LABEL is a harness bug, refused like an empty needle.
res_expect_exact() {
  needle_required res_expect_exact "$1" || return 0
  [ "$3" = "$2" ] || { __ok=0; __why="${__why}$1: expected '$2', got '$3'\n"; }
}

# reserve-dialect — one base section carrying every dialect clause (some lines indented, padded or
# blank, one comment), one head that adds a path per clause (and renames one out of a reserved
# directory, with diff.renames on): exactly the reserved paths print, in diff order. A dialect that
# anchors a glob, drops the case fold, stops `*` at '/', loses the trailing-slash "everything
# beneath", matches inside a segment, reads brackets as a class, follows renames, keeps the
# whitespace around an entry, lets `*` match only a non-empty run (`.env*` must reserve `.env`),
# loses one of the four route-parameter bracket forms, or honours a `not reserved:` line in diff mode
# changes this list.
case_reserve_dialect() {
  local dir base head p
  dir="$(mk_gov_repo reserve-dialect)"
  (cd "$dir" && git config diff.renames true) >/dev/null
  res_claude_md "$dir/CLAUDE.md" "$(printf '%s\n' 'CLAUDE.md' '  migrations/**' 'docs/adr/   ' '*.SQL' '' \
    'app/api/[...slug]/' 'pages/[id].tsx' '**/infra' '.env*' 'blog/[[...slug]]/' 'shop/[[id]].tsx' \
    '# a comment line' 'not reserved:    vendor/')"
  mkdir -p "$dir/docs/adr"
  printf 'adr two\nfiller filler filler filler filler filler filler filler filler\n' > "$dir/docs/adr/0002.md"
  base="$(gov_commit "$dir")"
  mkdir -p "$dir/pkg/sub" "$dir/db/migrations" "$dir/seed" "$dir/app/api/[...slug]" "$dir/app/api/s" \
    "$dir/pages" "$dir/infra" "$dir/notes" "$dir/db/oldmigrations" "$dir/docs/adr-notes" "$dir/vendor" \
    "$dir/blog/[[...slug]]" "$dir/shop"
  for p in pkg/sub/Claude.md db/migrations/0001.sql docs/adr/0001.md seed/Data.sql \
    'app/api/[...slug]/route.ts' 'pages/[id].tsx' infra/main.tf notes/claude.md.txt \
    db/oldmigrations/x.txt docs/adr-notes/x.md app/api/s/route.ts pages/i.tsx vendor/lib.js \
    .env app/.env.local 'blog/[[...slug]]/page.tsx' 'shop/[[id]].tsx'; do
    printf 'x\n' > "$dir/$p"
  done
  (cd "$dir" && git mv docs/adr/0002.md notes/0002.md) >/dev/null
  head="$(gov_commit "$dir")"
  run_res "$dir" "$base" "$head"
  expect_rc 0
  expect_gov_last "verdict=reserved"
  for p in pkg/sub/Claude.md db/migrations/0001.sql docs/adr/0001.md seed/Data.sql \
    'app/api/[...slug]/route.ts' 'pages/[id].tsx' infra/main.tf docs/adr/0002.md .env app/.env.local \
    'blog/[[...slug]]/page.tsx' 'shop/[[id]].tsx'; do
    expect_gov_out "reserved: $p"
  done
  for p in notes/claude.md.txt db/oldmigrations/x.txt docs/adr-notes/x.md app/api/s/route.ts \
    pages/i.tsx vendor/lib.js notes/0002.md; do
    expect_gov_out_absent "reserved: $p"
  done
  res_expect_exact "reserved: line count" "12" "$(grep -c '^reserved: ' <<<"$gov_out")"
  res_expect_exact "stderr" "" "$gov_err"
}

# reserve-none — a declared section that matches nothing that changed, and an empty diff (the same
# commit twice): verdict=none alone each time, never an error.
case_reserve_none() {
  local dir base head
  dir="$(mk_gov_repo reserve-none)"
  res_claude_md "$dir/CLAUDE.md" 'secrets/'
  base="$(gov_commit "$dir")"
  mkdir -p "$dir/src"
  printf 'x\n' > "$dir/src/app.txt"
  head="$(gov_commit "$dir")"
  run_res "$dir" "$base" "$head"
  expect_rc 0
  res_expect_exact "stdout" "verdict=none" "$gov_out"
  res_expect_exact "stderr" "" "$gov_err"
  run_res "$dir" "$head" "$head"
  expect_rc 0
  res_expect_exact "empty diff: stdout" "verdict=none" "$gov_out"
  res_expect_exact "empty diff: stderr" "" "$gov_err"
}

# reserve-absent — no section at the base, and no CLAUDE.md at the base at all: verdict=absent
# alone, exit 0, in diff mode; --check on a section-less file prints exactly `absent`.
case_reserve_absent() {
  local dir base head
  dir="$(mk_gov_repo reserve-absent)"
  printf '# CLAUDE.md\n\n## Verification\nRun `true`.\n' > "$dir/CLAUDE.md"
  base="$(gov_commit "$dir")"
  printf 'x\n' > "$dir/app.txt"
  head="$(gov_commit "$dir")"
  run_res "$dir" "$base" "$head"
  expect_rc 0
  res_expect_exact "no section: stdout" "verdict=absent" "$gov_out"
  res_expect_exact "no section: stderr" "" "$gov_err"
  run_res "$dir" --check "$dir/CLAUDE.md"
  expect_rc 0
  res_expect_exact "no section: --check stdout" "absent" "$gov_out"
  dir="$(mk_gov_repo reserve-absent-no-claude-md)"
  printf 'seed\n' > "$dir/seed.txt"
  base="$(gov_commit "$dir")"
  printf 'x\n' > "$dir/app.txt"
  head="$(gov_commit "$dir")"
  run_res "$dir" "$base" "$head"
  expect_rc 0
  res_expect_exact "no CLAUDE.md: stdout" "verdict=absent" "$gov_out"
}

# reserve-from-base — the base reserves secrets/; the head deletes the section from CLAUDE.md and
# adds secrets/k.txt. The base's section still applies. A reader of the head or the working tree
# finds no section and reports absent or none.
case_reserve_from_base() {
  local dir base head
  dir="$(mk_gov_repo reserve-from-base)"
  res_claude_md "$dir/CLAUDE.md" 'secrets/'
  base="$(gov_commit "$dir")"
  printf '# CLAUDE.md\n\nNo reserve any more.\n' > "$dir/CLAUDE.md"
  mkdir -p "$dir/secrets"
  printf 'x\n' > "$dir/secrets/k.txt"
  head="$(gov_commit "$dir")"
  run_res "$dir" "$base" "$head"
  expect_rc 0
  res_expect_exact "stdout" "reserved: secrets/k.txt
verdict=reserved" "$gov_out"
}

# res_symlink_error_row SHAPE REASON — one error row of reserve-symlink-claude-md: a repo whose
# base tree holds a CLAUDE.md the one-hop rule cannot read (built by link_shape, the builder
# governance-symlink-error shares), a head that adds a path under migrations/. Diff mode must exit
# 1 with verdict=error last, no reserved: line and never absent; stderr names the symlink and
# carries REASON, the one check that rejects this shape (a later check would reject some shapes
# too, with another reason, so REASON is what pins each check on its own).
res_symlink_error_row() {
  local shape="$1" reason="$2" dir base head
  dir="$(mk_gov_repo "reserve-symlink-$shape")"
  link_shape "$dir" "$shape"
  base="$(gov_commit "$dir")"
  mkdir -p "$dir/migrations"
  printf 'x\n' > "$dir/migrations/0001.sql"
  head="$(gov_commit "$dir")"
  run_res "$dir" "$base" "$head"
  expect_rc 1
  expect_gov_last "verdict=error"
  expect_gov_out_absent "reserved:"
  expect_gov_out_absent "verdict=absent"
  case "$shape" in
    claude-dir) : ;;
    *) expect_gov_err "is a symlink to" ;;
  esac
  expect_gov_err "$reason"
  [ "$shape" != control ] || expect_gov_err "'a?b'"
}

# mutant:597-res-dot-slash — deletes the leading-`./` strip from diff mode's base-tree link read,
#   so a CLAUDE.md -> ./AGENTS.md link is rejected for its `.` segment.

# res_follow_row NAME LINK — one success row of reserve-symlink-claude-md: a repo whose CLAUDE.md is
# a symlink with text LINK to AGENTS.md, which reserves migrations/. Diff mode follows the link one
# hop in the base tree and reports the head's migrations/0001.sql; --check agrees.
res_follow_row() {
  local name="$1" link="$2" dir base head
  dir="$(mk_gov_repo "reserve-symlink-$name")"
  res_claude_md "$dir/AGENTS.md" 'migrations/'
  ln -s "$link" "$dir/CLAUDE.md"
  base="$(gov_commit "$dir")"
  mkdir -p "$dir/migrations"
  printf 'x\n' > "$dir/migrations/0001.sql"
  head="$(gov_commit "$dir")"
  run_res "$dir" "$base" "$head"
  expect_rc 0
  res_expect_exact "[$link] stdout" "reserved: migrations/0001.sql
verdict=reserved" "$gov_out"
  res_expect_exact "[$link] stderr" "" "$gov_err"
  run_res "$dir" --check "$dir/CLAUDE.md"
  expect_rc 0
  res_expect_exact "[$link] --check agrees" "declared 1 0" "$gov_out"
}

# reserve-symlink-claude-md — a CLAUDE.md that is a symlink in the base tree (the common
# CLAUDE.md -> AGENTS.md layout, plain or written with one or two leading ./ segments) is followed
# ONE hop inside that tree: the reserve in the target applies (directly beside it, or in a
# subdirectory), --check, which reads through the filesystem, agrees, and a target without a
# section is verdict=absent, so a repo with the layout and no reserve is never stopped. A link that
# is absolute, escapes, is missing, names a missing directory, has an inner `.` segment, is a bare
# `./` or `.//AGENTS.md`, goes through a symlinked directory, differs from its target in case,
# points at itself or at another symlink, holds a control character, or names a directory is an
# error, never absent; so is a CLAUDE.md tree entry that is a directory. A reader that treats the
# link text as the file, or a missing CLAUDE.md as absent, reports absent for the first row; one
# that rejects a leading `./` errors on the follow rows.
case_reserve_symlink_claude_md() {
  local dir base head
  dir="$(mk_gov_repo reserve-symlink-claude-md)"
  res_claude_md "$dir/AGENTS.md" 'migrations/'
  ln -s AGENTS.md "$dir/CLAUDE.md"
  base="$(gov_commit "$dir")"
  mkdir -p "$dir/migrations"
  printf 'x\n' > "$dir/migrations/0001.sql"
  head="$(gov_commit "$dir")"
  run_res "$dir" "$base" "$head"
  expect_rc 0
  res_expect_exact "one hop: stdout" "reserved: migrations/0001.sql
verdict=reserved" "$gov_out"
  res_expect_exact "one hop: stderr" "" "$gov_err"
  run_res "$dir" --check "$dir/CLAUDE.md"
  expect_rc 0
  res_expect_exact "one hop: --check agrees" "declared 1 0" "$gov_out"

  dir="$(mk_gov_repo reserve-symlink-subdir)"
  mkdir -p "$dir/docs"
  res_claude_md "$dir/docs/AGENTS.md" 'migrations/'
  ln -s docs/AGENTS.md "$dir/CLAUDE.md"
  base="$(gov_commit "$dir")"
  mkdir -p "$dir/migrations"
  printf 'x\n' > "$dir/migrations/0001.sql"
  head="$(gov_commit "$dir")"
  run_res "$dir" "$base" "$head"
  expect_rc 0
  res_expect_exact "subdirectory target: stdout" "reserved: migrations/0001.sql
verdict=reserved" "$gov_out"

  dir="$(mk_gov_repo reserve-symlink-no-section)"
  printf '# AGENTS\n\n## Verification\nRun `true`.\n' > "$dir/AGENTS.md"
  ln -s AGENTS.md "$dir/CLAUDE.md"
  base="$(gov_commit "$dir")"
  printf 'x\n' > "$dir/app.txt"
  head="$(gov_commit "$dir")"
  run_res "$dir" "$base" "$head"
  expect_rc 0
  res_expect_exact "target without a section: stdout" "verdict=absent" "$gov_out"

  res_follow_row follow-dot-slash ./AGENTS.md
  res_follow_row follow-dot-slash-twice ././AGENTS.md

  res_symlink_error_row absolute "is an absolute path"
  res_symlink_error_row escapes "is not a plain relative path"
  res_symlink_error_row missing "points at a missing file"
  res_symlink_error_row missing-dir "whose directory is missing from that tree"
  res_symlink_error_row dot-segment "is not a plain relative path"
  res_symlink_error_row dot-slash-only "is not a plain relative path"
  res_symlink_error_row dot-slash-double "is not a plain relative path"
  res_symlink_error_row linked-dir "whose directory is missing from that tree"
  res_symlink_error_row case-mismatch "points at a missing file"
  res_symlink_error_row self "points at another symlink"
  res_symlink_error_row control "holds a control character"
  res_symlink_error_row chained "points at another symlink"
  res_symlink_error_row directory "does not point at a file"
  res_symlink_error_row claude-dir "neither a file nor a symlink"
}

# reserve-capture-fails-closed — a helper that cannot run (awk, sed or tr replaced by a stub that
# prints nothing and exits 2, first on PATH) must end in an error, never in absent, none or
# reserved: the parse state starts as an error and only a completed parse replaces it, every
# capture's status is checked, and a glob that could not be judged is not skipped. --check exits 1
# with empty stdout; so does an awk that exits 0 and prints nothing at the heading search or the
# fence check (an unknown token). With the section declared (including one bracket group, so sed
# runs), a state that defaults to absent, a capture whose status is ignored (the matcher's, above
# all), an unknown token read as absent, or a skipped glob reports a verdict instead.
case_reserve_capture_fails_closed() {
  local dir base head tool stubs
  dir="$(mk_gov_repo reserve-capture-fails-closed)"
  res_claude_md "$dir/CLAUDE.md" 'migrations/**
app/[id]/'
  base="$(gov_commit "$dir")"
  mkdir -p "$dir/migrations"
  printf 'x\n' > "$dir/migrations/0001.sql"
  head="$(gov_commit "$dir")"
  for tool in awk sed tr; do
    stubs="$tmpbase/reserve-stub-$tool"
    mkdir -p "$stubs"
    printf '#!/bin/sh\nexit 2\n' > "$stubs/$tool"
    chmod +x "$stubs/$tool"
    PATH="$stubs:$PATH" run_res "$dir" "$base" "$head"
    expect_rc 1
    expect_gov_last "verdict=error"
    expect_gov_out_absent "reserved:"
    expect_gov_out_absent "verdict=absent"
    expect_gov_out_absent "verdict=none"
    PATH="$stubs:$PATH" run_res "$dir" --check "$dir/CLAUDE.md"
    [ "$gov_rc" -ne 0 ] || { __ok=0; __why="${__why}[$tool stub] --check exited 0\n"; }
    res_expect_exact "[$tool stub] --check stdout" "" "$gov_out"
  done
  # One awk call at a time: a stub that runs the real awk unless the program text holds a marker
  # (the heading search, the section slice, the fence check, the body extract, the matcher). A
  # capture whose status is ignored would otherwise turn an empty result into a quiet verdict; the
  # matcher is the one nothing else catches, since the parse stubs above fail first.
  local real_awk marker
  real_awk="$(command -v awk)"
  stubs="$tmpbase/reserve-stub-awk-once"
  mkdir -p "$stubs"
  printf '#!/bin/sh\ncase "$1" in *"$RES_TEST_AWK_FAIL"*) [ -n "${RES_TEST_AWK_EMPTY:-}" ] && { cat >/dev/null; exit 0; }; exit 2 ;; esac\nexec %s "$@"\n' "$real_awk" > "$stubs/awk"
  chmod +x "$stubs/awk"
  for marker in 'found = 1' '!done' 'status ==' 'opened && !closed' 'function hit'; do
    RES_TEST_AWK_FAIL="$marker" PATH="$stubs:$PATH" run_res "$dir" "$base" "$head"
    expect_rc 1
    expect_gov_last "verdict=error"
    expect_gov_out_absent "reserved:"
    expect_gov_out_absent "verdict=absent"
    expect_gov_out_absent "verdict=none"
    RES_TEST_AWK_FAIL="$marker" PATH="$stubs:$PATH" run_res "$dir" --check "$dir/CLAUDE.md"
    [ "$gov_rc" -ne 0 ] || { __ok=0; __why="${__why}[awk fails on '$marker'] --check exited 0\n"; }
    res_expect_exact "[awk fails on '$marker'] --check stdout" "" "$gov_out"
  done
  # An awk that exits 0 and prints nothing (a status check cannot see it): the heading search and
  # the fence check then print no token at all, and an unknown token is an error too, not absent.
  for marker in 'found = 1' 'status =='; do
    RES_TEST_AWK_EMPTY=1 RES_TEST_AWK_FAIL="$marker" PATH="$stubs:$PATH" run_res "$dir" "$base" "$head"
    expect_rc 1
    expect_gov_last "verdict=error"
    expect_gov_out_absent "reserved:"
    expect_gov_out_absent "verdict=absent"
    RES_TEST_AWK_EMPTY=1 RES_TEST_AWK_FAIL="$marker" PATH="$stubs:$PATH" run_res "$dir" --check "$dir/CLAUDE.md"
    [ "$gov_rc" -ne 0 ] || { __ok=0; __why="${__why}[awk prints nothing on '$marker'] --check exited 0\n"; }
    res_expect_exact "[awk prints nothing on '$marker'] --check stdout" "" "$gov_out"
  done
  # Control: the same stub with a marker nothing contains behaves like the real awk.
  RES_TEST_AWK_FAIL="no such text in any program" PATH="$stubs:$PATH" run_res "$dir" "$base" "$head"
  expect_rc 0
  expect_gov_last "verdict=reserved"
}

# reserve-section-shape — the section is found and sliced as the contract says: an exact title at
# any '#' depth (### here); a deeper sub-heading and a blank line inside it do not end it; only the
# FIRST fenced block is read (a second block naming secrets/ is ignored); a title with trailing
# text is not the section (absent); a sibling heading ends it before any fence (no-fence). A
# slice that ignores heading depth, reads every block, or accepts a near-miss title changes one of
# these verdicts.
case_reserve_section_shape() {
  local dir base head
  dir="$(mk_gov_repo reserve-section-shape)"
  printf '# CLAUDE.md\n\n### Autonomy reserve\n\nIntro prose.\n\n#### Notes\n\n```\n# first block\nCLAUDE.md\n\n```\n\nMore prose.\n\n```\nsecrets/\n```\n\n### Next section\n' > "$dir/CLAUDE.md"
  base="$(gov_commit "$dir")"
  mkdir -p "$dir/secrets"
  printf 'changed\n' >> "$dir/CLAUDE.md"
  printf 'x\n' > "$dir/secrets/k.txt"
  head="$(gov_commit "$dir")"
  run_res "$dir" "$base" "$head"
  expect_rc 0
  res_expect_exact "first block: stdout" "reserved: CLAUDE.md
verdict=reserved" "$gov_out"
  run_res "$dir" --check "$dir/CLAUDE.md"
  res_expect_exact "first block: --check" "declared 1 0" "$gov_out"
  printf '# CLAUDE.md\n\n## Autonomy reserve\n\n## Next section\n\n```\nCLAUDE.md\n```\n' > "$dir/CLAUDE.md"
  run_res "$dir" --check "$dir/CLAUDE.md"
  res_expect_exact "sibling heading ends the section: --check" "malformed no-fence" "$gov_out"
  printf '# CLAUDE.md\n\n## Autonomy reserve (draft)\n```\nCLAUDE.md\n```\n' > "$dir/CLAUDE.md"
  run_res "$dir" --check "$dir/CLAUDE.md"
  res_expect_exact "near-miss title: --check" "absent" "$gov_out"
  printf '# CLAUDE.md\n\n## Autonomy reserve\n```\nnot reserved: db/\n```\n' > "$dir/CLAUDE.md"
  run_res "$dir" --check "$dir/CLAUDE.md"
  res_expect_exact "only a not reserved: line is an entry: --check" "declared 0 1" "$gov_out"
}

# reserve-diff-relative — run from a subdirectory with diff.relative=true, diff mode still lists a
# reserved path outside it and --check still lists a schema path outside it, because both change to
# the toplevel first. A run that does not narrows each list to the subdirectory, silently.
case_reserve_diff_relative() {
  local dir base head
  dir="$(mk_gov_repo reserve-diff-relative)"
  res_claude_md "$dir/CLAUDE.md" 'migrations/**'
  mkdir -p "$dir/src"
  printf 'seed\n' > "$dir/src/seed.txt"
  base="$(gov_commit "$dir")"
  mkdir -p "$dir/migrations" "$dir/prisma"
  printf 'x\n' > "$dir/src/app.txt"
  printf 'x\n' > "$dir/migrations/a.sql"
  printf 'x\n' > "$dir/prisma/schema.prisma"
  head="$(gov_commit "$dir")"
  (cd "$dir" && git config diff.relative true)
  run_res "$dir/src" "$base" "$head"
  expect_rc 0
  expect_gov_out "reserved: migrations/a.sql"
  expect_gov_last "verdict=reserved"
  run_res "$dir/src" --check "$dir/CLAUDE.md"
  expect_rc 0
  expect_gov_out "schema: prisma/schema.prisma"
}

# res_unreadable_row ENTRY SHOWN — one row of reserve-unreadable, in the fixture repo $res_dir: a
# base CLAUDE.md whose fenced block holds CLAUDE.md plus ENTRY, a head that changes CLAUDE.md (a
# path the readable first line WOULD reserve). --check reports the entry (control bytes as `?`, SHOWN)
# on its one line; diff mode exits 1 with verdict=error last, not one reserved: line (the output
# is buffered), and a stderr line that names the reason and SHOWN.
res_unreadable_row() {
  local entry="$1" shown="$2" base head err
  res_claude_md "$res_dir/CLAUDE.md" "CLAUDE.md
$entry"
  base="$(gov_commit "$res_dir")"
  run_res "$res_dir" --check "$res_dir/CLAUDE.md"
  expect_rc 0
  res_expect_exact "[$shown] --check" "malformed unreadable-glob $shown" "$gov_out"
  printf 'changed\n' >> "$res_dir/CLAUDE.md"
  head="$(gov_commit "$res_dir")"
  run_res "$res_dir" "$base" "$head"
  expect_rc 1
  expect_gov_last "verdict=error"
  expect_gov_out_absent "reserved:"
  err="$gov_err"
  case "$err" in
    *"unreadable-glob: $shown"*) : ;;
    *) __ok=0; __why="${__why}[$shown] stderr does not name the reason and the entry: '$err'\n" ;;
  esac
}

# reserve-unreadable — every entry the dialect cannot read unambiguously makes the whole section
# malformed, in both modes and in either kind of line; so do the three section-level faults. A
# matcher that tolerates one of these quietly stops matching what the maintainer wrote.
case_reserve_unreadable() {
  local e
  res_dir="$(mk_gov_repo reserve-unreadable)"
  printf 'seed\n' > "$res_dir/seed.txt"
  while IFS= read -r e; do
    res_unreadable_row "$e" "$e"
  done <<'EOF'
migrations/[0-9]*.sql
docs/?.md
*.{sql,prisma}
docs\adr
!docs/adr
/docs/adr
./docs
a/../b
a//b
src/**/schema.sql
docs/adr/**  # ADRs
`docs/adr`
docs adr
[12]
[!x]
**
not reserved: db/[a-z]/
not reserved:
Not reserved: db/
EOF
  res_unreadable_row "$(printf 'docs/a\tb')" "docs/a?b"
  res_unreadable_row "$(printf 'docs/a\033b')" "docs/a?b"
  # A non-ASCII entry stays unreadable even when the caller's locale would let a bracket range match
  # accented letters: the script pins LC_ALL=C. (Where the locale is not installed, C applies anyway.)
  LC_ALL=en_US.UTF-8 res_unreadable_row "$(printf 'docs/\303\211t\303\251')" "docs/??t??"

  # Section-level faults: prose only (no fence), an unterminated fence, a fence with no entry.
  local base head
  printf '# CLAUDE.md\n\n## Autonomy reserve\n\nJust prose, no fenced block.\n' > "$res_dir/CLAUDE.md"
  base="$(gov_commit "$res_dir")"
  run_res "$res_dir" --check "$res_dir/CLAUDE.md"
  res_expect_exact "no-fence --check" "malformed no-fence" "$gov_out"
  printf 'x\n' > "$res_dir/after-no-fence.txt"
  head="$(gov_commit "$res_dir")"
  run_res "$res_dir" "$base" "$head"
  expect_rc 1
  expect_gov_last "verdict=error"
  expect_gov_err "no-fence"
  printf '# CLAUDE.md\n\n## Autonomy reserve\n```\nCLAUDE.md\n' > "$res_dir/CLAUDE.md"
  base="$(gov_commit "$res_dir")"
  run_res "$res_dir" --check "$res_dir/CLAUDE.md"
  res_expect_exact "unterminated-fence --check" "malformed unterminated-fence" "$gov_out"
  printf 'x\n' > "$res_dir/after-unterminated.txt"
  head="$(gov_commit "$res_dir")"
  run_res "$res_dir" "$base" "$head"
  expect_rc 1
  expect_gov_last "verdict=error"
  expect_gov_err "unterminated-fence"
  printf '# CLAUDE.md\n\n## Autonomy reserve\n```\n# nothing declared yet\n\n```\n' > "$res_dir/CLAUDE.md"
  base="$(gov_commit "$res_dir")"
  run_res "$res_dir" --check "$res_dir/CLAUDE.md"
  res_expect_exact "no-globs --check" "malformed no-globs" "$gov_out"
  printf 'x\n' > "$res_dir/after-no-globs.txt"
  head="$(gov_commit "$res_dir")"
  run_res "$res_dir" "$base" "$head"
  expect_rc 1
  expect_gov_last "verdict=error"
  expect_gov_err "no-globs"
}

# reserve-bad-args — a `--output=` value, a wrong argument count, a short hash and an upper-case
# hash exit 2 with verdict=error before any git call: nothing is written and no git runs.
case_reserve_bad_args() {
  local dir base head
  dir="$(mk_gov_repo reserve-bad-args)"
  res_claude_md "$dir/CLAUDE.md" 'migrations/**'
  base="$(gov_commit "$dir")"
  printf 'x\n' > "$dir/app.txt"
  head="$(gov_commit "$dir")"
  run_res "$dir" "--output=$dir/leak.txt" "$head"
  expect_rc 2
  expect_gov_last "verdict=error"
  expect_no_file "$dir/leak.txt"
  run_res "$dir"
  expect_rc 2
  expect_gov_last "verdict=error"
  run_res "$dir" "$base"
  expect_rc 2
  expect_gov_last "verdict=error"
  run_res "$dir" "$base" "$head" "$head"
  expect_rc 2
  expect_gov_last "verdict=error"
  run_res "$dir" "${base%?}" "$head"
  expect_rc 2
  expect_gov_last "verdict=error"
  run_res "$dir" "$(printf '%s' "$base" | tr 'a-f' 'A-F')" "$head"
  expect_rc 2
  expect_gov_last "verdict=error"
  run_res "$dir" --check
  expect_rc 2
}

# reserve-git-error — a well-formed head that is not an object (the section is declared, so the
# diff is run): rc 1, verdict=error last, git's own failure quoted on stderr, no reserved: line;
# and a well-formed base that is not a commit, 40 hex or 64 hex (a 64-hex value is valid input, so
# it reaches git and fails there, not at the usage check): rc 1, "base commit not found". A diff
# that fails with a two-line message (a stub git, first on PATH, for the diff call only) is quoted
# by its first line alone, so stderr stays one reason line.
case_reserve_git_error() {
  local dir base head fake_head real_git stubs
  dir="$(mk_gov_repo reserve-git-error)"
  res_claude_md "$dir/CLAUDE.md" 'migrations/**'
  base="$(gov_commit "$dir")"
  printf 'x\n' > "$dir/app.txt"
  head="$(gov_commit "$dir")"
  fake_head="0${base%?}"
  run_res "$dir" "$base" "$fake_head"
  expect_rc 1
  expect_gov_last "verdict=error"
  expect_gov_err "git diff failed"
  expect_gov_out_absent "reserved:"
  run_res "$dir" "$fake_head" "$head"
  expect_rc 1
  expect_gov_last "verdict=error"
  expect_gov_err "base commit not found"
  # Not "$base" plus zero padding: git reads a SHA-1 zero-padded to 64 hex as that SHA-1.
  run_res "$dir" "eeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeee" "$head"
  expect_rc 1
  expect_gov_last "verdict=error"
  expect_gov_err "base commit not found"
  real_git="$(command -v git)"
  stubs="$tmpbase/reserve-stub-git-diff"
  mkdir -p "$stubs"
  printf '#!/bin/sh\ncase "$1" in diff) printf "fatal: first line\\nsecond line\\n" >&2; exit 128 ;; esac\nexec %s "$@"\n' "$real_git" > "$stubs/git"
  chmod +x "$stubs/git"
  PATH="$stubs:$PATH" run_res "$dir" "$base" "$head"
  expect_rc 1
  expect_gov_last "verdict=error"
  res_expect_exact "two-line git failure: stderr" "git diff failed: fatal: first line" "$gov_err"
}

# reserve-control-char-path — migrations/** is reserved and the head adds, under migrations/, a
# sorted-first ordinary path plus a path holding an embedded newline, a tab, an escape or a delete
# byte (built straight into a tree, so no filesystem has to hold the name): verdict=error each time, and
# no reserved: line at all — the ordinary path sorts first, so an unbuffered writer would already
# have printed it; a check that misses the newline marker, or any other control byte, passes one.
case_reserve_control_char_path() {
  local dir base head blob basetree sub newtree variant bad_name
  dir="$(mk_gov_repo reserve-control-char-path)"
  res_claude_md "$dir/CLAUDE.md" 'migrations/**'
  base="$(gov_commit "$dir")"
  blob="$(cd "$dir" && printf 'evil content\n' | git hash-object -w --stdin)"
  basetree="$(cd "$dir" && git rev-parse "$base^{tree}")"
  for variant in newline tab escape delete; do
    case "$variant" in
      newline) bad_name=$'evil\nfile.sql' ;;
      tab) bad_name=$'evil\tfile.sql' ;;
      escape) bad_name=$'evil\033file.sql' ;;
      delete) bad_name=$'evil\177file.sql' ;;
    esac
    sub="$({ printf '100644 blob %s\ta.sql\0' "$blob"; printf '100644 blob %s\t%s\0' "$blob" "$bad_name"; } \
      | (cd "$dir" && git mktree -z))"
    newtree="$({ (cd "$dir" && git ls-tree -z "$basetree"); printf '040000 tree %s\tmigrations\0' "$sub"; } \
      | (cd "$dir" && git mktree -z))"
    head="$(cd "$dir" && git commit-tree "$newtree" -p "$base" -m "control character path ($variant)")"
    run_res "$dir" "$base" "$head"
    expect_rc 1
    expect_gov_last "verdict=error"
    expect_gov_out_absent "reserved:"
    case "$gov_err" in
      *"control character"*) : ;;
      *) __ok=0; __why="${__why}[$variant] stderr does not name a control character: '$gov_err'\n" ;;
    esac
  done
}

# reserve-read-only — a diff-mode run and a --check run, with TMPDIR pointed at an empty
# directory, leave that directory empty and leave every file and name in the repository (.git
# included) exactly as they were. A script that writes anywhere in the tree, or leaves a temp file
# behind, changes the listing. The script source also holds no here-string or here-document: bash
# 3.2 writes each of those to a temp file, and a write denied there would fail the redirect, so the
# redirect operator itself is pinned absent (a denied temp write can only be forced with macOS's
# sandbox-exec, used below where it works; elsewhere a bad TMPDIR just falls back to /tmp).
case_reserve_read_only() {
  local dir base head tmpd before after sbout
  dir="$(mk_gov_repo reserve-read-only)"
  res_claude_md "$dir/CLAUDE.md" 'migrations/**
not reserved: supabase/'
  mkdir -p "$dir/db/migrations" "$dir/supabase/migrations"
  printf 'x\n' > "$dir/supabase/migrations/1.sql"
  base="$(gov_commit "$dir")"
  printf 'x\n' > "$dir/db/migrations/1.sql"
  head="$(gov_commit "$dir")"
  tmpd="$tmpbase/reserve-read-only-tmp"
  mkdir -p "$tmpd"
  before="$(cd "$dir" && { find . | sort; find . -type f -exec cksum {} + | sort; })"
  (cd "$dir" && TMPDIR="$tmpd" HOME="$dir/home" XDG_CONFIG_HOME="$dir/home/.config" GIT_CONFIG_NOSYSTEM=1 \
    "$bash_bin" "$root/bin/reserve-paths.sh" "$base" "$head") >/dev/null 2>&1
  (cd "$dir" && TMPDIR="$tmpd" HOME="$dir/home" XDG_CONFIG_HOME="$dir/home/.config" GIT_CONFIG_NOSYSTEM=1 \
    "$bash_bin" "$root/bin/reserve-paths.sh" --check "$dir/CLAUDE.md") >/dev/null 2>&1
  after="$(cd "$dir" && { find . | sort; find . -type f -exec cksum {} + | sort; })"
  [ "$after" = "$before" ] || { __ok=0; __why="${__why}the repository listing changed across a diff-mode and a --check run\n"; }
  [ -z "$(ls -A "$tmpd")" ] || { __ok=0; __why="${__why}TMPDIR is not empty afterwards: $(ls -A "$tmpd")\n"; }
  res_expect_exact "here-strings and here-documents in the source" "0" "$(grep -cF -- '<<' "$root/bin/reserve-paths.sh")"
  # Where macOS's sandbox-exec works (probed first, so a nested sandbox just skips this), a run that
  # may not write to any temp location gives the same verdict as an ordinary one: the behavioural
  # twin of the source check above, which cannot be forced on Linux.
  if command -v sandbox-exec >/dev/null 2>&1 && sandbox-exec -p '(version 1)(allow default)' /usr/bin/true >/dev/null 2>&1; then
    sbout="$(cd "$dir" && HOME="$dir/home" XDG_CONFIG_HOME="$dir/home/.config" GIT_CONFIG_NOSYSTEM=1 \
      sandbox-exec -p '(version 1)(allow default)(deny file-write* (subpath "/private/tmp") (subpath "/private/var/folders") (subpath "/tmp") (subpath "/var/tmp") (subpath "/private/var/tmp"))' \
      "$bash_bin" "$root/bin/reserve-paths.sh" "$base" "$head" 2>/dev/null)"
    res_expect_exact "temp writes denied: stdout" "reserved: db/migrations/1.sql
verdict=reserved" "$sbout"
  fi
}

# reserve-check-scan — --check lists the tracked schema paths by what covers them: a reserve glob
# (no line), only a `not reserved:` glob (acknowledged:), nothing (schema:). The built-in schema
# globs are migrations (app/migrations/0003.py matches no other), alembic/versions,
# prisma/schema.prisma and *.sql; docs/migrations.md and src/app.ts are not schema. A path covered
# by both kinds of glob (db/migrations/0001.sql: the reserve glob db/migrations/ and the
# acknowledgment db/) prints nothing, the reserve wins. A tracked path with a tab (added to the
# index directly) is shown with a `?` for it.
case_reserve_check_scan() {
  local dir blob
  dir="$(mk_gov_repo reserve-check-scan)"
  res_claude_md "$dir/CLAUDE.md" 'db/migrations/
CLAUDE.md
not reserved: supabase/
not reserved: db/
not reserved: vendor/'
  mkdir -p "$dir/db/migrations" "$dir/supabase/migrations" "$dir/prisma" "$dir/alembic/versions" \
    "$dir/seed" "$dir/src" "$dir/docs"
  printf 'x\n' > "$dir/db/migrations/0001.sql"
  printf 'x\n' > "$dir/supabase/migrations/0001.sql"
  printf 'x\n' > "$dir/prisma/schema.prisma"
  printf 'x\n' > "$dir/alembic/versions/abc.py"
  printf 'x\n' > "$dir/seed/data.SQL"
  printf 'x\n' > "$dir/src/app.ts"
  printf 'x\n' > "$dir/docs/migrations.md"
  mkdir -p "$dir/app/migrations"
  printf 'x\n' > "$dir/app/migrations/0003.py"
  gov_commit "$dir" >/dev/null
  blob="$(cd "$dir" && printf 'x\n' | git hash-object -w --stdin)"
  (cd "$dir" && git update-index --add --cacheinfo "100644,$blob,$(printf 'x\ty.sql')") >/dev/null
  run_res "$dir" --check "$dir/CLAUDE.md"
  expect_rc 0
  res_expect_exact "stdout" "declared 2 3
schema: alembic/versions/abc.py
schema: app/migrations/0003.py
schema: prisma/schema.prisma
schema: seed/data.SQL
acknowledged: supabase/migrations/0001.sql
schema: x?y.sql" "$gov_out"
  res_expect_exact "stderr" "" "$gov_err"
}

# reserve-check-unreadable-file — a missing file, a directory and a device that is not a regular
# file (/dev/null reads as empty, which would parse as `absent`) all exit 2 with empty stdout,
# never `absent`.
case_reserve_check_unreadable_file() {
  local dir
  dir="$(mk_gov_repo reserve-check-unreadable-file)"
  run_res "$dir" --check "$dir/no-such-CLAUDE.md"
  expect_rc 2
  res_expect_exact "missing file: stdout" "" "$gov_out"
  run_res "$dir" --check "$dir"
  expect_rc 2
  res_expect_exact "directory: stdout" "" "$gov_out"
  run_res "$dir" --check /dev/null
  expect_rc 2
  res_expect_exact "device: stdout" "" "$gov_out"
}

# reserve-check-git-error — a section that parses, then a git failure: rc 1, empty stdout, a reason
# on stderr. A corrupt index fails `git ls-files`; a directory outside any repository fails the
# toplevel lookup before it.
case_reserve_check_git_error() {
  local dir outside
  dir="$(mk_gov_repo reserve-check-git-error)"
  res_claude_md "$dir/CLAUDE.md" 'migrations/**'
  gov_commit "$dir" >/dev/null
  printf 'not an index' > "$dir/.git/index"
  run_res "$dir" --check "$dir/CLAUDE.md"
  expect_rc 1
  res_expect_exact "corrupt index: stdout" "" "$gov_out"
  [ -n "$gov_err" ] || { __ok=0; __why="${__why}corrupt index: no reason on stderr\n"; }
  outside="$tmpbase/reserve-check-outside"
  mkdir -p "$outside"
  res_claude_md "$outside/CLAUDE.md" 'migrations/**'
  # The ceiling stops git's upward search at the suite's own scratch root, so an enclosing repository
  # (a TMPDIR inside a checkout) can never make this directory look like part of one.
  GIT_CEILING_DIRECTORIES="$tmpbase" run_res "$outside" --check "$outside/CLAUDE.md"
  expect_rc 1
  res_expect_exact "outside a repository: stdout" "" "$gov_out"
}

# ---------------------------------------------------------------------------------------------
# bin/changelog-merge.sh (#631), run directly via run_cm on mk_gov_repo fixtures. Every fixture is
# a repo whose main branch holds a CLAUDE.md, a CHANGELOG.md with an `## Unreleased` section over an
# older `## v1.0.0` one, and a few src/ files; a lane branch (claude/1-lane) diverges from it and its
# head is published as refs/remotes/origin/claude/1-lane, then main moves on (the base tip).
# own-changelog-declaration puts this repo's own CLAUDE.md and CHANGELOG.md in place of those two.

# run_cm DIR ARGS… — run_res's twin for bin/changelog-merge.sh: run from this checkout, cwd = DIR,
# HOME/XDG_CONFIG_HOME inside DIR, GIT_CONFIG_NOSYSTEM=1, stdin closed; sets $gov_out/$gov_err/$gov_rc.
run_cm() {
  local dir="$1" outfile errfile
  shift
  outfile="$(mktemp)"; errfile="$(mktemp)"
  (cd "$dir" && HOME="$dir/home" XDG_CONFIG_HOME="$dir/home/.config" GIT_CONFIG_NOSYSTEM=1 "$bash_bin" "$root/bin/changelog-merge.sh" "$@") </dev/null >"$outfile" 2>"$errfile"
  gov_rc=$?
  gov_out="$(cat "$outfile")"
  gov_err="$(cat "$errfile")"
  rm -f "$outfile" "$errfile"
  doctor_out="OUT: $gov_out
ERR: $gov_err"
  doctor_rc=$gov_rc
}

# cm_decl_text — a CLAUDE.md that declares the changelog.
cm_decl_text() {
  printf '# CLAUDE.md\n\n## Append-only changelog\n\n```\nfile: CHANGELOG.md\nsection: ## Unreleased\n```\n\n## Other\n\nprose\n'
}

# cm_claude_with BODY — a CLAUDE.md whose "Append-only changelog" section is one fenced block of BODY.
cm_claude_with() {
  printf '# CLAUDE.md\n\n## Append-only changelog\n\n```\n%s\n```\n' "$1"
}

# cm_changelog FILE LINE… — writes a changelog whose `## Unreleased` body is exactly the given lines
# (one per argument, '' for a blank line), above an older `## v1.0.0` section.
cm_changelog() {
  local f="$1"
  shift
  { printf '# Changelog\n\n## Unreleased\n'; printf '%s\n' "$@"; printf '## v1.0.0\n\n- old\n'; } > "$f"
}

# cm_mk NAME CLAUDE [LINE…] — a fixture repo with one commit on main: CLAUDE (`declared`, `none`, or
# the literal file text) as CLAUDE.md, a changelog (the given Unreleased body, default one `- #0: seed`
# bullet) and src/a.txt, src/old.txt. Prints the repo path.
cm_mk() {
  local name="$1" claude="$2" dir
  shift 2
  dir="$(mk_gov_repo "$name")"
  case "$claude" in
    declared) cm_decl_text > "$dir/CLAUDE.md" ;;
    none) printf '# CLAUDE.md\n\nno section here\n' > "$dir/CLAUDE.md" ;;
    *) printf '%s' "$claude" > "$dir/CLAUDE.md" ;;
  esac
  if [ "$#" -eq 0 ]; then
    cm_changelog "$dir/CHANGELOG.md" '' '- #0: seed' ''
  else
    cm_changelog "$dir/CHANGELOG.md" "$@"
  fi
  mkdir -p "$dir/src"
  printf 'a\n' > "$dir/src/a.txt"
  printf 'old\n' > "$dir/src/old.txt"
  gov_commit "$dir" >/dev/null
  printf '%s' "$dir"
}

# cm_lane DIR — switches to the lane branch; cm_publish DIR — commits the lane's edits (sets $cm_h),
# publishes the head as origin's branch ref and switches back to main; cm_base DIR — commits main's
# own edits (sets $cm_b).
cm_lane() {
  (cd "$1" && git checkout -q -b claude/1-lane) >/dev/null
}
cm_publish() {
  cm_h="$(gov_commit "$1")"
  (cd "$1" && git update-ref refs/remotes/origin/claude/1-lane "$cm_h" && git checkout -q main) >/dev/null
}
cm_base() {
  cm_b="$(gov_commit "$1")"
}

# cm_run DIR — runs merge mode on the fixture's $cm_b, $cm_h and branch.
cm_run() {
  run_cm "$1" "$cm_b" "$cm_h" claude/1-lane
}

# cm_state_of DIR — the ref list, the real index's checksum and the porcelain status, for a
# before/after comparison (a settling `git status` first, so a stat refresh is not a difference).
cm_state_of() {
  (cd "$1" && git status --porcelain >/dev/null 2>&1; git for-each-ref; cksum .git/index; git status --porcelain) 2>&1
}

# cm_newhead — the new-head= value of the last run, or empty.
cm_newhead() {
  sed -n 's/^new-head=//p' <<<"$gov_out"
}

# cm_hold_row LABEL REASON — the last run was a hold with exactly this reason line and no new-head.
cm_hold_row() {
  [ "$gov_rc" -eq 1 ] || { __ok=0; __why="${__why}$1: rc expected 1, got $gov_rc\n"; }
  expect_gov_last "verdict=hold"
  expect_gov_out "reason=$2"
  expect_gov_out_absent "new-head="
}

# changelog-merge-rebuild-top — base and lane each add a bullet at the top of the section, the lane
# also adds src/lane.txt and the base src/base.txt: verdict=updated with the exact stdout grammar,
# the new commit has the head and then the base tip as parents, its CHANGELOG is the base's with the
# lane's bullet at the top edge (above the base's own), both other files are present, and the
# refs, the real index and the status are unchanged; with TMPDIR pointed at an empty directory
# nothing is left in it. A reversed parent order or a rebuild that drops the base's bullet changes
# this.
# mutant:631-cm-parent-order — commit-tree's two -p options swapped, so the base tip is first parent.
case_changelog_merge_rebuild_top() {
  local dir new before after want tmpd
  dir="$(cm_mk changelog-merge-rebuild-top declared)"
  cm_lane "$dir"
  cm_changelog "$dir/CHANGELOG.md" '' '- #1' '- #0: seed' ''
  printf 'lane\n' > "$dir/src/lane.txt"
  cm_publish "$dir"
  cm_changelog "$dir/CHANGELOG.md" '' '- #2' '- #0: seed' ''
  printf 'base\n' > "$dir/src/base.txt"
  cm_base "$dir"
  before="$(cm_state_of "$dir")"
  cm_run "$dir"
  expect_rc 0
  new="$(cm_newhead)"
  want="file=CHANGELOG.md
resolved=rebuilt
base-tip=$cm_b
old-head=$cm_h
new-head=$new
verdict=updated"
  res_expect_exact "stdout" "$want" "$gov_out"
  res_expect_exact "stderr" "" "$gov_err"
  res_expect_exact "new-head is a commit" "commit" "$(cd "$dir" && git cat-file -t "$new" 2>&1)"
  res_expect_exact "parents" "$cm_h
$cm_b" "$(cd "$dir" && git rev-parse "$new^1" "$new^2" 2>&1)"
  res_expect_exact "parent count" "2" "$(cd "$dir" && git cat-file -p "$new" | grep -c '^parent ')"
  cm_changelog "$tmpbase/changelog-merge-expected-top.md" '' '- #1' '- #2' '- #0: seed' ''
  res_expect_exact "CHANGELOG at new-head" "$(cat "$tmpbase/changelog-merge-expected-top.md")" "$(cd "$dir" && git show "$new:CHANGELOG.md" 2>&1)"
  res_expect_exact "files at new-head" "CHANGELOG.md
CLAUDE.md
src/a.txt
src/base.txt
src/lane.txt
src/old.txt" "$(cd "$dir" && git ls-tree -r --name-only "$new" 2>&1)"
  res_expect_exact "src/lane.txt at new-head" "lane" "$(cd "$dir" && git show "$new:src/lane.txt" 2>&1)"
  res_expect_exact "src/base.txt at new-head" "base" "$(cd "$dir" && git show "$new:src/base.txt" 2>&1)"
  after="$(cm_state_of "$dir")"
  res_expect_exact "refs, index and status unchanged" "$before" "$after"
  tmpd="$tmpbase/changelog-merge-rebuild-top-tmp"
  mkdir -p "$tmpd"
  (cd "$dir" && TMPDIR="$tmpd" HOME="$dir/home" XDG_CONFIG_HOME="$dir/home/.config" GIT_CONFIG_NOSYSTEM=1 \
    "$bash_bin" "$root/bin/changelog-merge.sh" "$cm_b" "$cm_h" claude/1-lane) >/dev/null 2>&1
  [ -z "$(ls -A "$tmpd")" ] || { __ok=0; __why="${__why}TMPDIR is not empty afterwards: $(ls -A "$tmpd")\n"; }
}

# changelog-merge-bottom-append — the lane appends a bullet at the section's end and the base adds
# one at its top: the lane's block lands after the base's last bullet, before the blank line that
# closes the section.
# mutant:631-cm-bottom-as-top — the bottom edge takes the top edge's placement, so the block lands
# above the base's own bullets.
case_changelog_merge_bottom_append() {
  local dir new
  dir="$(cm_mk changelog-merge-bottom-append declared)"
  cm_lane "$dir"
  cm_changelog "$dir/CHANGELOG.md" '' '- #0: seed' '- #1' ''
  cm_publish "$dir"
  cm_changelog "$dir/CHANGELOG.md" '' '- #2' '- #0: seed' ''
  cm_base "$dir"
  cm_run "$dir"
  expect_rc 0
  expect_gov_last "verdict=updated"
  new="$(cm_newhead)"
  cm_changelog "$tmpbase/changelog-merge-expected-bottom.md" '' '- #2' '- #0: seed' '- #1' ''
  res_expect_exact "CHANGELOG at new-head" "$(cat "$tmpbase/changelog-merge-expected-bottom.md")" "$(cd "$dir" && git show "$new:CHANGELOG.md" 2>&1)"
}

# changelog-merge-empty-section — the lane and the base each add a bullet to a section whose body
# is one blank line (the state after a release): verdict=updated, resolved=rebuilt, and the lane's
# bullet lands above the base's.
# mutant:757-cm-empty-body-bottom — a one-line body never counts as the top edge, so the lane's bullet
# goes to the bottom edge, below the base's.
case_changelog_merge_empty_section() {
  local dir new
  dir="$(cm_mk changelog-merge-empty-section declared '')"
  cm_lane "$dir"
  cm_changelog "$dir/CHANGELOG.md" '' '- #1' ''
  cm_publish "$dir"
  cm_changelog "$dir/CHANGELOG.md" '' '- #2' ''
  cm_base "$dir"
  cm_run "$dir"
  expect_rc 0
  expect_gov_out "resolved=rebuilt"
  expect_gov_last "verdict=updated"
  new="$(cm_newhead)"
  cm_changelog "$tmpbase/changelog-merge-expected-empty.md" '' '- #1' '' '- #2' ''
  res_expect_exact "CHANGELOG at new-head" "$(cat "$tmpbase/changelog-merge-expected-empty.md")" "$(cd "$dir" && git show "$new:CHANGELOG.md" 2>&1)"
}

# changelog-merge-not-shared — the lane leaves the changelog alone (it deletes src/old.txt, adds an
# executable src/lane.sh and edits nothing else the base touched) while the base edits it:
# resolved=not-shared, the tree is the base's plus the lane's changes (the deletion and the
# executable mode included), and the changelog is the base's.
case_changelog_merge_not_shared() {
  local dir new
  dir="$(cm_mk changelog-merge-not-shared declared)"
  cm_lane "$dir"
  printf '#!/bin/sh\n' > "$dir/src/lane.sh"
  chmod +x "$dir/src/lane.sh"
  rm "$dir/src/old.txt"
  cm_publish "$dir"
  cm_changelog "$dir/CHANGELOG.md" '' '- #2' '- #0: seed' ''
  printf 'base\n' > "$dir/src/base.txt"
  cm_base "$dir"
  cm_run "$dir"
  expect_rc 0
  new="$(cm_newhead)"
  res_expect_exact "stdout" "file=CHANGELOG.md
resolved=not-shared
base-tip=$cm_b
old-head=$cm_h
new-head=$new
verdict=updated" "$gov_out"
  res_expect_exact "files at new-head" "CHANGELOG.md
CLAUDE.md
src/a.txt
src/base.txt
src/lane.sh" "$(cd "$dir" && git ls-tree -r --name-only "$new" 2>&1)"
  res_expect_exact "executable mode" "100755" "$(cd "$dir" && git ls-tree "$new" -- src/lane.sh | cut -d' ' -f1)"
  res_expect_exact "CHANGELOG is the base's" "$(cd "$dir" && git show "$cm_b:CHANGELOG.md")" "$(cd "$dir" && git show "$new:CHANGELOG.md" 2>&1)"
}

# changelog-merge-overlap-outside — both sides change src/a.txt, and the changelog: a hold naming
# the overlapping path and no new-head=, nothing left in TMPDIR. A check that never fires lets the
# merge through.
# mutant:631-cm-overlap-ignored — the shared-path list never names a path other than the declared file.
case_changelog_merge_overlap_outside() {
  local dir tmpd
  dir="$(cm_mk changelog-merge-overlap-outside declared)"
  cm_lane "$dir"
  cm_changelog "$dir/CHANGELOG.md" '' '- #1' '- #0: seed' ''
  printf 'lane\n' > "$dir/src/a.txt"
  cm_publish "$dir"
  cm_changelog "$dir/CHANGELOG.md" '' '- #2' '- #0: seed' ''
  printf 'base\n' > "$dir/src/a.txt"
  cm_base "$dir"
  tmpd="$tmpbase/changelog-merge-overlap-outside-tmp"
  mkdir -p "$tmpd"
  (cd "$dir" && TMPDIR="$tmpd" HOME="$dir/home" XDG_CONFIG_HOME="$dir/home/.config" GIT_CONFIG_NOSYSTEM=1 \
    "$bash_bin" "$root/bin/changelog-merge.sh" "$cm_b" "$cm_h" claude/1-lane) >/dev/null 2>&1
  [ -z "$(ls -A "$tmpd")" ] || { __ok=0; __why="${__why}TMPDIR is not empty after a hold: $(ls -A "$tmpd")\n"; }
  cm_run "$dir"
  res_expect_exact "stdout" "overlap: src/a.txt
reason=overlap
verdict=hold" "$gov_out"
  expect_rc 1
}

# changelog-merge-lane-outside-section — the lane adds its bullet and also edits a line under
# `## v1.0.0`, while the base edits the changelog too: outside-section.
# mutant:631-cm-pre-post-skipped — the equality of the text before and after the section, between
# the merge base and the head, is not checked.
case_changelog_merge_lane_outside_section() {
  local dir
  dir="$(cm_mk changelog-merge-lane-outside-section declared)"
  cm_lane "$dir"
  cm_changelog "$dir/CHANGELOG.md" '' '- #1' '- #0: seed' ''
  sed 's/^- old$/- older/' "$dir/CHANGELOG.md" > "$dir/CHANGELOG.new" && mv "$dir/CHANGELOG.new" "$dir/CHANGELOG.md"
  cm_publish "$dir"
  cm_changelog "$dir/CHANGELOG.md" '' '- #2' '- #0: seed' ''
  cm_base "$dir"
  cm_run "$dir"
  cm_hold_row "lane edit under v1.0.0" "outside-section"
}

# changelog-merge-lane-edits-in-section — three lanes: one adds a bullet and rewrites the existing
# one, one only rewrites it, one deletes it. Each is not-an-insertion.
# mutant:631-cm-suffix-skipped — the check that everything after the lane's inserted block equals
# the merge base's remaining body is dropped, so a rewritten bullet next to an insertion passes.
case_changelog_merge_lane_edits_in_section() {
  local dir variant
  for variant in add-and-rewrite rewrite delete; do
    dir="$(cm_mk "changelog-merge-lane-edits-$variant" declared)"
    cm_lane "$dir"
    case "$variant" in
      add-and-rewrite) cm_changelog "$dir/CHANGELOG.md" '' '- #1' '- #0: seed edited' '' ;;
      rewrite) cm_changelog "$dir/CHANGELOG.md" '' '- #0: seed edited' '' ;;
      delete) cm_changelog "$dir/CHANGELOG.md" '' '' ;;
    esac
    cm_publish "$dir"
    cm_changelog "$dir/CHANGELOG.md" '' '- #2' '- #0: seed' ''
    cm_base "$dir"
    cm_run "$dir"
    cm_hold_row "$variant" "not-an-insertion"
  done
}

# changelog-merge-mid-section — the lane inserts a bullet between two existing ones: mid-section.
# mutant:631-cm-mid-as-top — a mid-section insertion is placed at the top edge instead of refused.
case_changelog_merge_mid_section() {
  local dir
  dir="$(cm_mk changelog-merge-mid-section declared '' '- #0: a' '- #0: b' '')"
  cm_lane "$dir"
  cm_changelog "$dir/CHANGELOG.md" '' '- #0: a' '- #1' '- #0: b' ''
  cm_publish "$dir"
  cm_changelog "$dir/CHANGELOG.md" '' '- #2' '- #0: a' '- #0: b' ''
  cm_base "$dir"
  cm_run "$dir"
  cm_hold_row "mid-section" "mid-section"
}

# changelog-merge-section-missing — the base retitles the section (section-missing), and, in a
# second repo, repeats its heading (section-repeated).
case_changelog_merge_section_missing() {
  local dir
  dir="$(cm_mk changelog-merge-section-missing declared)"
  cm_lane "$dir"
  cm_changelog "$dir/CHANGELOG.md" '' '- #1' '- #0: seed' ''
  cm_publish "$dir"
  cm_changelog "$dir/CHANGELOG.md" '' '- #0: seed' ''
  sed 's/^## Unreleased$/## v2.0.0/' "$dir/CHANGELOG.md" > "$dir/CHANGELOG.new" && mv "$dir/CHANGELOG.new" "$dir/CHANGELOG.md"
  cm_base "$dir"
  cm_run "$dir"
  cm_hold_row "retitled" "section-missing"
  dir="$(cm_mk changelog-merge-section-repeated declared)"
  cm_lane "$dir"
  cm_changelog "$dir/CHANGELOG.md" '' '- #1' '- #0: seed' ''
  cm_publish "$dir"
  cm_changelog "$dir/CHANGELOG.md" '' '- #0: seed' ''
  printf '\n## Unreleased\n\n- again\n' >> "$dir/CHANGELOG.md"
  cm_base "$dir"
  cm_run "$dir"
  cm_hold_row "repeated" "section-repeated"
}

# cm_strip_nl FILE — drops FILE's final newline.
cm_strip_nl() {
  printf '%s' "$(cat "$1")" > "$1.new" && mv "$1.new" "$1"
}

# cm_nul FILE — appends a line holding a NUL byte to FILE.
cm_nul() {
  printf 'x\0y\n' >> "$1"
}

# cm_plumb_commit DIR PARENT MESSAGE MODE,SHA,PATH… — a commit on PARENT whose tree is PARENT's with
# each entry set, built in a throwaway index with plumbing only (no working-tree file is read, so a
# gitlink without a checkout is fine); prints the commit.
cm_plumb_commit() {
  local dir="$1" parent="$2" msg="$3" e t
  shift 3
  (
    cd "$dir" || exit 1
    export GIT_INDEX_FILE="$dir/.git/cm-plumb-index"
    rm -f "$GIT_INDEX_FILE"
    git read-tree "$parent" || exit 1
    for e in "$@"; do
      git update-index --add --cacheinfo "$e" || exit 1
    done
    t="$(git write-tree)" || exit 1
    git commit-tree "$t" -p "$parent" -m "$msg"
  )
}

# changelog-merge-no-final-newline — the changelog lacks a final newline in only the merge base, only
# the head, or only the base tip: no-final-newline each time.
# mutant:631-cm-newline-base-only — the final-newline loop reads only the base tip's file.
case_changelog_merge_no_final_newline() {
  local dir side
  for side in m h b; do
    dir="$(cm_mk "changelog-merge-no-final-newline-$side" declared)"
    if [ "$side" = m ]; then cm_strip_nl "$dir/CHANGELOG.md"; gov_commit "$dir" >/dev/null; fi
    cm_lane "$dir"
    cm_changelog "$dir/CHANGELOG.md" '' '- #1' '- #0: seed' ''
    if [ "$side" = h ]; then cm_strip_nl "$dir/CHANGELOG.md"; fi
    cm_publish "$dir"
    cm_changelog "$dir/CHANGELOG.md" '' '- #2' '- #0: seed' ''
    if [ "$side" = b ]; then cm_strip_nl "$dir/CHANGELOG.md"; fi
    cm_base "$dir"
    cm_run "$dir"
    cm_hold_row "no final newline in $side" "no-final-newline"
  done
}

# changelog-merge-binary-file — a NUL byte in only the merge base's, only the head's, or only the base
# tip's changelog: binary-file (awk would cut each line at the NUL and rewrite the file's bytes).
# mutant:631-cm-nul-check-dropped — the NUL check never fires.
# mutant:631-cm-nul-base-only — the NUL check reads only the base tip's file.
case_changelog_merge_binary_file() {
  local dir side
  for side in m h b; do
    dir="$(cm_mk "changelog-merge-binary-file-$side" declared)"
    if [ "$side" = m ]; then cm_nul "$dir/CHANGELOG.md"; gov_commit "$dir" >/dev/null; fi
    cm_lane "$dir"
    cm_changelog "$dir/CHANGELOG.md" '' '- #1' '- #0: seed' ''
    if [ "$side" = h ]; then cm_nul "$dir/CHANGELOG.md"; fi
    cm_publish "$dir"
    cm_changelog "$dir/CHANGELOG.md" '' '- #2' '- #0: seed' ''
    if [ "$side" = b ]; then cm_nul "$dir/CHANGELOG.md"; fi
    cm_base "$dir"
    cm_run "$dir"
    cm_hold_row "NUL byte in $side" "binary-file"
  done
}

# changelog-merge-dir-file — a file against a directory of the same name, both directions (the lane's
# x/y against the base's file x, and the lane's file x against the base's x/y): hold overlap naming x,
# no new-head, instead of silently replacing one with the other.
# mutant:631-cm-prefix-overlap-dropped — the leading-directory overlap list is always empty (the
# tree check still holds the merge, but with reason=tree-check, which this case's exact stdout rejects).
case_changelog_merge_dir_file() {
  local dir
  dir="$(cm_mk changelog-merge-dir-file-lane-dir declared)"
  cm_lane "$dir"
  mkdir -p "$dir/x"
  printf 'lane\n' > "$dir/x/y"
  cm_publish "$dir"
  printf 'base\n' > "$dir/x"
  cm_base "$dir"
  cm_run "$dir"
  res_expect_exact "lane dir against base file" "overlap: x
reason=overlap
verdict=hold" "$gov_out"
  expect_rc 1
  dir="$(cm_mk changelog-merge-dir-file-lane-file declared)"
  cm_lane "$dir"
  printf 'lane\n' > "$dir/x"
  cm_publish "$dir"
  mkdir -p "$dir/x"
  printf 'base\n' > "$dir/x/y"
  cm_base "$dir"
  cm_run "$dir"
  res_expect_exact "lane file against base dir" "overlap: x
reason=overlap
verdict=hold" "$gov_out"
  expect_rc 1
}

# changelog-merge-tree-check — a `git` wrapper first on PATH breaks the tree build while no path
# overlaps, and the tree check alone holds the merge (reason=tree-check, no new-head). It pins both
# halves of the check with one row each: `update-index` made a silent no-op drops the lane's change
# (only the head half sees it), and `read-tree` reading the merge base instead of the base tip drops
# the base's change (only the base-tip half sees it).
# mutant:631-cm-tree-check-dropped — the tree check never holds.
# mutant:631-cm-tree-check-lane-half — the check ignores paths where the new tree differs from the base tip.
case_changelog_merge_tree_check() {
  local dir tbin realgit row m wrap
  realgit="$(command -v git)"
  for row in update-index read-tree; do
    dir="$(cm_mk "changelog-merge-tree-check-$row" declared)"
    cm_lane "$dir"
    printf 'lane\n' > "$dir/src/lane.txt"
    cm_publish "$dir"
    printf 'base\n' > "$dir/src/base.txt"
    cm_base "$dir"
    tbin="$tmpbase/changelog-merge-tree-check-$row-tbin"
    mkdir -p "$tbin"
    if [ "$row" = update-index ]; then
      wrap='if [ "$1" = update-index ]; then exit 0; fi'
    else
      m="$(cd "$dir" && git merge-base "$cm_b" "$cm_h")"
      wrap="if [ \"\$1\" = read-tree ]; then exec \"$realgit\" read-tree \"$m\"; fi"
    fi
    printf '#!/bin/sh\n%s\nexec "%s" "$@"\n' "$wrap" "$realgit" > "$tbin/git"
    chmod +x "$tbin/git"
    gov_out="$(cd "$dir" && PATH="$tbin:$PATH" HOME="$dir/home" XDG_CONFIG_HOME="$dir/home/.config" GIT_CONFIG_NOSYSTEM=1 \
      "$bash_bin" "$root/bin/changelog-merge.sh" "$cm_b" "$cm_h" claude/1-lane 2>/dev/null </dev/null)"
    gov_rc=$?
    res_expect_exact "stdout ($row)" "reason=tree-check
verdict=hold" "$gov_out"
    [ "$gov_rc" -eq 1 ] || { __ok=0; __why="${__why}$row: rc expected 1, got $gov_rc\n"; }
  done
}

# changelog-merge-submodule — a gitlink (never checked out) at `sub`: both sides bumping it is an
# overlap even when the repo asks git to ignore it (a `ignore = all` in the working tree's
# .gitmodules, or the repo config diff.ignoreSubmodules=all); a lane-only bump lands in the new tree at
# the lane's pointer.
# mutant:631-cm-diff-submodules-ignored — the changed-path lists no longer pass --ignore-submodules=none.
# mutant:631-cm-overlay-submodules-ignored — the overlay's diff-tree no longer passes --ignore-submodules=none, so the lane-only bump never reaches the tree and the tree check holds.
case_changelog_merge_submodule() {
  local dir m0 gm s0 s1 s2 variant new
  s0="1111111111111111111111111111111111111111"
  s1="2222222222222222222222222222222222222222"
  s2="3333333333333333333333333333333333333333"
  for variant in gitmodules config; do
    dir="$(cm_mk "changelog-merge-submodule-$variant" declared)"
    if [ "$variant" = gitmodules ]; then
      printf '[submodule "sub"]\n\tpath = sub\n\turl = https://example.invalid/sub.git\n\tignore = all\n' > "$dir/.gitmodules"
      gm="$(cd "$dir" && git hash-object -w .gitmodules)"
      m0="$(cm_plumb_commit "$dir" main fixture "100644,$gm,.gitmodules" "160000,$s0,sub")"
    else
      m0="$(cm_plumb_commit "$dir" main fixture "160000,$s0,sub")"
      (cd "$dir" && git config diff.ignoreSubmodules all)
    fi
    cm_h="$(cm_plumb_commit "$dir" "$m0" lane "160000,$s1,sub")"
    cm_b="$(cm_plumb_commit "$dir" "$m0" base "160000,$s2,sub")"
    (cd "$dir" && git update-ref refs/remotes/origin/claude/1-lane "$cm_h")
    cm_run "$dir"
    res_expect_exact "both sides bump sub ($variant)" "overlap: sub
reason=overlap
verdict=hold" "$gov_out"
    expect_rc 1
  done
  dir="$(cm_mk changelog-merge-submodule-lane-only declared)"
  printf '[submodule "sub"]\n\tpath = sub\n\turl = https://example.invalid/sub.git\n\tignore = all\n' > "$dir/.gitmodules"
  gm="$(cd "$dir" && git hash-object -w .gitmodules)"
  m0="$(cm_plumb_commit "$dir" main fixture "100644,$gm,.gitmodules" "160000,$s0,sub")"
  cm_h="$(cm_plumb_commit "$dir" "$m0" lane "160000,$s1,sub")"
  cm_b="$(cm_plumb_commit "$dir" "$m0" base "100644,$gm,src/base.txt")"
  (cd "$dir" && git update-ref refs/remotes/origin/claude/1-lane "$cm_h")
  cm_run "$dir"
  expect_rc 0
  new="$(cm_newhead)"
  res_expect_exact "lane-only bump lands" "160000 commit $s1	sub" "$(cd "$dir" && git ls-tree "$new" -- sub 2>&1)"
}

# changelog-merge-declaration-from-base — the declaration is read from the base tip: where the base
# has no section and the lane adds one, verdict=absent alone; where the base declares it and the lane
# deletes it, the merge is still rebuilt.
# mutant:631-cm-decl-from-head — the declaration is read from the head's tree instead of the base tip's.
case_changelog_merge_declaration_from_base() {
  local dir new
  dir="$(cm_mk changelog-merge-decl-lane-adds none)"
  cm_lane "$dir"
  cm_decl_text > "$dir/CLAUDE.md"
  cm_changelog "$dir/CHANGELOG.md" '' '- #1' '- #0: seed' ''
  cm_publish "$dir"
  cm_changelog "$dir/CHANGELOG.md" '' '- #2' '- #0: seed' ''
  cm_base "$dir"
  cm_run "$dir"
  expect_rc 0
  res_expect_exact "lane adds the section: stdout" "verdict=absent" "$gov_out"
  dir="$(cm_mk changelog-merge-decl-lane-removes declared)"
  cm_lane "$dir"
  printf '# CLAUDE.md\n\nno section here\n' > "$dir/CLAUDE.md"
  cm_changelog "$dir/CHANGELOG.md" '' '- #1' '- #0: seed' ''
  cm_publish "$dir"
  cm_changelog "$dir/CHANGELOG.md" '' '- #2' '- #0: seed' ''
  cm_base "$dir"
  cm_run "$dir"
  expect_rc 0
  expect_gov_last "verdict=updated"
  expect_gov_out "resolved=rebuilt"
  new="$(cm_newhead)"
  res_expect_exact "lane removes the section: CLAUDE.md is the lane's" "no section here" "$(cd "$dir" && git show "$new:CLAUDE.md" | tail -1)"
}

# changelog-merge-declared — `--declared` reads HEAD's committed CLAUDE.md: the well-formed section
# (also one nested at depth three, with comment and blank lines in its block) prints the three
# lines, and a section-less file, a missing CLAUDE.md and a heading only inside a fenced block each
# print changelog=absent; all rc 0.
case_changelog_merge_declared() {
  local dir
  dir="$(cm_mk changelog-merge-declared declared)"
  run_cm "$dir" --declared
  expect_rc 0
  res_expect_exact "declared" "changelog=declared
file=CHANGELOG.md
section=## Unreleased" "$gov_out"
  dir="$(cm_mk changelog-merge-declared-nested "$(printf '# CLAUDE.md\n\n### Append-only changelog\n\nprose\n\n```\n# a comment\n\nfile:   docs/CHANGES.md  \nsection:  ### Next\n```\n\n### Next heading\n')")"
  run_cm "$dir" --declared
  expect_rc 0
  res_expect_exact "nested" "changelog=declared
file=docs/CHANGES.md
section=### Next" "$gov_out"
  dir="$(cm_mk changelog-merge-declared-none none)"
  run_cm "$dir" --declared
  expect_rc 0
  res_expect_exact "no section" "changelog=absent" "$gov_out"
  dir="$(cm_mk changelog-merge-declared-fenced "$(printf '# CLAUDE.md\n\n```\n## Append-only changelog\n\n```\nfile: CHANGELOG.md\nsection: ## Unreleased\n```\n')")"
  run_cm "$dir" --declared
  expect_rc 0
  res_expect_exact "heading inside a fence" "changelog=absent" "$gov_out"
  dir="$(cm_mk changelog-merge-declared-no-claude none)"
  (cd "$dir" && git rm -q CLAUDE.md && git commit -q -m "drop CLAUDE.md") >/dev/null
  run_cm "$dir" --declared
  expect_rc 0
  res_expect_exact "no CLAUDE.md" "changelog=absent" "$gov_out"
}

# changelog-merge-declaration-malformed — each malformed shape: `--declared` prints
# changelog=malformed and the token, rc 1; merge mode holds with malformed-declaration and the token
# (the declaration is malformed in the base tip's tree, on every side).
# mutant:631-cm-unknown-key-accepted — a line that is neither `file:` nor `section:` no longer makes
# the section malformed.
cm_malformed_row() {
  local name="$1" token="$2" claude="$3" dir
  dir="$(cm_mk "changelog-merge-malformed-$name" "$claude")"
  if [ "$name" = "symlink" ]; then
    (cd "$dir" && git mv CLAUDE.md AGENTS.md && ln -s AGENTS.md CLAUDE.md) >/dev/null
    cm_decl_text > "$dir/AGENTS.md"
    gov_commit "$dir" >/dev/null
  fi
  cm_lane "$dir"
  printf 'lane\n' > "$dir/src/lane.txt"
  cm_publish "$dir"
  printf 'base\n' > "$dir/src/base.txt"
  cm_base "$dir"
  run_cm "$dir" --declared
  res_expect_exact "$name: --declared" "changelog=malformed
reason=$token" "$gov_out"
  [ "$gov_rc" -eq 1 ] || { __ok=0; __why="${__why}$name: --declared rc expected 1, got $gov_rc\n"; }
  cm_run "$dir"
  cm_hold_row "$name: merge" "malformed-declaration $token"
}
case_changelog_merge_declaration_malformed() {
  cm_malformed_row no-fence no-fence "$(printf '# CLAUDE.md\n\n## Append-only changelog\n\nfile: CHANGELOG.md\n')"
  cm_malformed_row unknown-key unknown-key "$(cm_claude_with 'file: CHANGELOG.md
section: ## Unreleased
colour: blue')"
  cm_malformed_row no-file no-file "$(cm_claude_with 'section: ## Unreleased')"
  cm_malformed_row multiple-files multiple-files "$(cm_claude_with 'file: CHANGELOG.md
file: OTHER.md
section: ## Unreleased')"
  cm_malformed_row bad-file-dotdot bad-file "$(cm_claude_with 'file: ../x
section: ## Unreleased')"
  cm_malformed_row bad-file-abs bad-file "$(cm_claude_with 'file: /x
section: ## Unreleased')"
  cm_malformed_row no-section no-section "$(cm_claude_with 'file: CHANGELOG.md')"
  cm_malformed_row bad-section bad-section "$(cm_claude_with 'file: CHANGELOG.md
section: Unreleased')"
  cm_malformed_row symlink claude-md-not-a-file "x"
}

# changelog-merge-head-moved — origin's branch ref names another commit (head-moved), and is
# missing (no-remote-branch).
# mutant:631-cm-head-check-dropped — the comparison of origin's branch with the head oid is removed.
case_changelog_merge_head_moved() {
  local dir m
  dir="$(cm_mk changelog-merge-head-moved declared)"
  m="$(cd "$dir" && git rev-parse main)"
  cm_lane "$dir"
  cm_changelog "$dir/CHANGELOG.md" '' '- #1' '- #0: seed' ''
  cm_publish "$dir"
  cm_changelog "$dir/CHANGELOG.md" '' '- #2' '- #0: seed' ''
  cm_base "$dir"
  (cd "$dir" && git update-ref refs/remotes/origin/claude/1-lane "$m") >/dev/null
  cm_run "$dir"
  cm_hold_row "moved" "head-moved"
  (cd "$dir" && git update-ref -d refs/remotes/origin/claude/1-lane) >/dev/null
  cm_run "$dir"
  cm_hold_row "missing" "no-remote-branch"
}

# changelog-merge-bad-args — a short hash, an upper-case hash, a `--output=` value, a wrong argument
# count and four bad branch names each exit 2 with verdict=error and write nothing; `--declared`
# with an extra argument exits 2 with empty stdout.
case_changelog_merge_bad_args() {
  local dir br
  dir="$(cm_mk changelog-merge-bad-args declared)"
  cm_lane "$dir"
  printf 'lane\n' > "$dir/src/lane.txt"
  cm_publish "$dir"
  printf 'base\n' > "$dir/src/base.txt"
  cm_base "$dir"
  run_cm "$dir" "${cm_b%?}" "$cm_h" claude/1-lane
  expect_rc 2
  expect_gov_last "verdict=error"
  run_cm "$dir" "$cm_b" "$(printf '%s' "$cm_h" | tr 'a-f' 'A-F')" claude/1-lane
  expect_rc 2
  expect_gov_last "verdict=error"
  run_cm "$dir" "--output=$dir/leak.txt" "$cm_h" claude/1-lane
  expect_rc 2
  expect_gov_last "verdict=error"
  expect_no_file "$dir/leak.txt"
  run_cm "$dir" "$cm_b" "$cm_h"
  expect_rc 2
  expect_gov_last "verdict=error"
  run_cm "$dir" "$cm_b" "$cm_h" claude/1-lane extra
  expect_rc 2
  expect_gov_last "verdict=error"
  run_cm "$dir"
  expect_rc 2
  expect_gov_last "verdict=error"
  for br in main claude/x-y claude/1-a..b claude/1-a.lock; do
    run_cm "$dir" "$cm_b" "$cm_h" "$br"
    expect_rc 2
    expect_gov_last "verdict=error"
    expect_gov_out_absent "new-head="
  done
  run_cm "$dir" --declared extra
  expect_rc 2
  res_expect_exact "--declared with an argument: stdout" "" "$gov_out"
}

# changelog-merge-control-char-path — a lane path holding an embedded newline (built straight into a
# tree): control-char-path.
case_changelog_merge_control_char_path() {
  local dir m blob basetree newtree head
  dir="$(cm_mk changelog-merge-control-char-path declared)"
  m="$(cd "$dir" && git rev-parse main)"
  blob="$(cd "$dir" && printf 'evil\n' | git hash-object -w --stdin)"
  basetree="$(cd "$dir" && git rev-parse "$m^{tree}")"
  newtree="$({ (cd "$dir" && git ls-tree -z "$basetree"); printf '100644 blob %s\tevil\nfile.txt\0' "$blob"; } \
    | (cd "$dir" && git mktree -z))"
  cm_h="$(cd "$dir" && git commit-tree "$newtree" -p "$m" -m "lane with a control character path")"
  (cd "$dir" && git update-ref refs/remotes/origin/claude/1-lane "$cm_h") >/dev/null
  printf 'base\n' > "$dir/src/base.txt"
  cm_base "$dir"
  cm_run "$dir"
  cm_hold_row "newline in a path" "control-char-path"
}

# changelog-merge-identity-fallback — with no committer identity configured and none detectable
# (user.useConfigOnly), the commit is still built, under the script's own fallback identity.
case_changelog_merge_identity_fallback() {
  local dir new
  dir="$(cm_mk changelog-merge-identity-fallback declared)"
  cm_lane "$dir"
  cm_changelog "$dir/CHANGELOG.md" '' '- #1' '- #0: seed' ''
  cm_publish "$dir"
  cm_changelog "$dir/CHANGELOG.md" '' '- #2' '- #0: seed' ''
  cm_base "$dir"
  (cd "$dir" && git config --unset user.name && git config --unset user.email && git config user.useConfigOnly true) >/dev/null
  cm_run "$dir"
  expect_rc 0
  expect_gov_last "verdict=updated"
  new="$(cm_newhead)"
  res_expect_exact "author" "changelog-merge.sh" "$(cd "$dir" && git log -1 --format=%an "$new" 2>&1)"
}

# cm_top_bullet FILE HEADING BULLET — inserts the line BULLET after the line HEADING and any blank
# lines that follow it.
cm_top_bullet() {
  CM_HEAD="$2" CM_BULLET="$3" awk '
    seen && !done && $0 !~ /^[ \t]*$/ { print ENVIRON["CM_BULLET"]; done = 1 }
    { print }
    ($0 "") == (ENVIRON["CM_HEAD"] "") { seen = 1 }
    END { if (seen && !done) print ENVIRON["CM_BULLET"] }
  ' "$1" > "$1.new" && mv "$1.new" "$1"
}

# own-changelog-declaration — this repo's own CLAUDE.md and CHANGELOG.md: `--declared` prints the
# declared file and heading, that file holds the heading exactly once, and a lane and a base that
# each add a bullet to the real changelog are settled (verdict=updated, resolved=rebuilt) with the
# lane's bullet above the base's.
# mutant:757-own-decl-other-heading — CLAUDE.md declares another heading, so `--declared` prints it
# and CHANGELOG.md does not hold it.
# mutant:757-own-heading-retitled — CHANGELOG.md's heading line is retitled, so the declared heading
# occurs nowhere in it.
case_own_changelog_declaration() {
  local dir file heading count new expected
  dir="$(cm_mk own-changelog-declaration "$(cat "$root/CLAUDE.md")")"
  cp "$root/CHANGELOG.md" "$dir/CHANGELOG.md"
  gov_commit "$dir" >/dev/null
  run_cm "$dir" --declared
  expect_rc 0
  res_expect_exact "--declared stdout" "changelog=declared
file=CHANGELOG.md
section=## Unreleased" "$gov_out"
  file="$(sed -n 's/^file=//p' <<<"$gov_out")"
  heading="$(sed -n 's/^section=//p' <<<"$gov_out")"
  if [ -z "$file" ] || [ ! -f "$root/$file" ]; then
    __ok=0; __why="${__why}the declared file '$file' is not a file of this repo\n"
    return 0
  fi
  if [ -z "$heading" ]; then
    __ok=0; __why="${__why}no heading is declared\n"
    return 0
  fi
  count="$(grep -cxF -- "$heading" "$root/$file")"
  if [ "$count" != "1" ]; then
    __ok=0; __why="${__why}$file: expected the line '$heading' once, got $count\n"
    return 0
  fi
  cm_lane "$dir"
  cm_top_bullet "$dir/CHANGELOG.md" "$heading" '- #1: lane'
  cm_publish "$dir"
  cm_top_bullet "$dir/CHANGELOG.md" "$heading" '- #2: base'
  cm_base "$dir"
  cm_run "$dir"
  expect_rc 0
  expect_gov_out "resolved=rebuilt"
  expect_gov_last "verdict=updated"
  new="$(cm_newhead)"
  expected="$tmpbase/own-changelog-expected.md"
  (cd "$dir" && git show "$cm_b:CHANGELOG.md") > "$expected"
  cm_top_bullet "$expected" "$heading" '- #1: lane'
  (cd "$dir" && git show "$new:CHANGELOG.md" 2>&1) > "$tmpbase/own-changelog-got.md"
  # The real changelog is large, so a mismatch reports only the start of the diff.
  if ! diff "$expected" "$tmpbase/own-changelog-got.md" > "$tmpbase/own-changelog.diff"; then
    __ok=0; __why="${__why}CHANGELOG at new-head (< expected, > got):\n$(head -n 10 "$tmpbase/own-changelog.diff" | cut -c1-120)\n"
  fi
}

# Doctor fixtures (through run_doctor on mk_repo variants). A tracked schema path is added to the
# index only (git add), the doctor never needs a commit.

# reserve-doctor-schema-warn — mode: autonomous, no reserve section, eight tracked migrations:
# one WARN with the count, the first six paths and (+2 more), and not the seventh.
case_reserve_doctor_schema_warn() {
  local dir i
  dir="$(mk_repo reserve-doctor-schema-warn autonomy verbatim)"
  mkdir -p "$dir/db/migrations"
  for i in 1 2 3 4 5 6 7 8; do printf 'x\n' > "$dir/db/migrations/000$i.sql"; done
  (cd "$dir" && git add db/migrations) >/dev/null
  run_doctor "$dir" "$stub_gh_dir:$PATH"
  expect_rc 0
  expect "WARN  autonomy reserve: 8 schema path(s) outside the reserve while plan auto-approval is on: db/migrations/0001.sql"
  expect "db/migrations/0006.sql (+2 more)"
  expect_absent "db/migrations/0007.sql"
  expect_absent "section is malformed"
}

# reserve-doctor-acknowledged — a "Plan auto-approval policy" section and a reserve that leaves
# the migrations directory out on purpose (eight tracked files): the declared PASS counts both
# kinds of line, the acknowledged paths are one PASS with the count, six paths and (+2 more), and
# there is no WARN.
case_reserve_doctor_acknowledged() {
  local dir i
  dir="$(mk_repo reserve-doctor-acknowledged base verbatim)"
  cat >> "$dir/CLAUDE.md" <<'EOF'

## Plan auto-approval policy

Fixture stub policy.

## Autonomy reserve
```
CLAUDE.md
not reserved: db/migrations/
```
EOF
  mkdir -p "$dir/db/migrations"
  for i in 1 2 3 4 5 6 7 8; do printf 'x\n' > "$dir/db/migrations/000${i}_init.sql"; done
  (cd "$dir" && git add db/migrations) >/dev/null
  run_doctor "$dir" "$stub_gh_dir:$PATH"
  expect_rc 0
  expect "PASS  autonomy reserve: 1 glob(s), 1 'not reserved:' line(s)"
  expect "PASS  autonomy reserve: 8 schema path(s) left out of the reserve on purpose: db/migrations/0001_init.sql"
  expect "db/migrations/0006_init.sql (+2 more)"
  expect_absent "db/migrations/0007_init.sql"
  expect_absent "outside the reserve"
}

# reserve-doctor-declared-quiet — a declared reserve with auto-approval off: the declared PASS only.
# A tracked migration outside the reserve is not reported while neither a policy section nor
# `mode: autonomous` makes the schema check apply.
case_reserve_doctor_declared_quiet() {
  local dir
  dir="$(mk_repo reserve-doctor-declared-quiet base verbatim)"
  cat >> "$dir/CLAUDE.md" <<'EOF'

## Autonomy reserve
```
CLAUDE.md
```
EOF
  mkdir -p "$dir/db/migrations"
  printf 'x\n' > "$dir/db/migrations/0001_init.sql"
  (cd "$dir" && git add db/migrations) >/dev/null
  run_doctor "$dir" "$stub_gh_dir:$PATH"
  expect_rc 0
  expect "PASS  autonomy reserve: 1 glob(s), 0 'not reserved:' line(s)"
  expect_absent "schema path(s)"
}

# reserve-doctor-inactive — no reserve section and auto-approval off: the doctor says nothing about
# the reserve, whatever is tracked.
case_reserve_doctor_inactive() {
  local dir
  dir="$(mk_repo reserve-doctor-inactive base verbatim)"
  mkdir -p "$dir/db/migrations"
  printf 'x\n' > "$dir/db/migrations/0001_init.sql"
  (cd "$dir" && git add db/migrations) >/dev/null
  run_doctor "$dir" "$stub_gh_dir:$PATH"
  expect_rc 0
  expect_absent "autonomy reserve:"
}

# reserve-doctor-malformed — an unreadable entry is a WARN naming the token and the entry, rc 0,
# with auto-approval off, and no schema line follows.
case_reserve_doctor_malformed() {
  local dir
  dir="$(mk_repo reserve-doctor-malformed base verbatim)"
  cat >> "$dir/CLAUDE.md" <<'EOF'

## Autonomy reserve
```
src/[0-9]*.sql
```
EOF
  run_doctor "$dir" "$stub_gh_dir:$PATH"
  expect_rc 0
  expect "WARN  autonomy reserve: section is malformed (unreadable-glob: src/[0-9]*.sql)"
  expect_absent "schema path(s)"
}

# reserve-doctor-script-missing — a reserve section with the fixture's own copy of the script
# deleted, replaced by a stub that exits non-zero, or by a stub that prints a first line outside the
# three documented shapes: "could not validate" each time, rc 0.
case_reserve_doctor_script_missing() {
  local dir
  dir="$(mk_repo reserve-doctor-script-missing base verbatim)"
  printf '\n## Autonomy reserve\n```\nCLAUDE.md\n```\n' >> "$dir/CLAUDE.md"
  rm -f "$dir/bin/reserve-paths.sh"
  run_doctor "$dir" "$stub_gh_dir:$PATH"
  expect_rc 0
  expect "WARN  autonomy reserve: could not validate"
  dir="$(mk_repo reserve-doctor-script-exit base verbatim)"
  printf '\n## Autonomy reserve\n```\nCLAUDE.md\n```\n' >> "$dir/CLAUDE.md"
  printf '#!/usr/bin/env bash\necho "declared 1 0"\nexit 3\n' > "$dir/bin/reserve-paths.sh"
  chmod +x "$dir/bin/reserve-paths.sh"
  run_doctor "$dir" "$stub_gh_dir:$PATH"
  expect_rc 0
  expect "WARN  autonomy reserve: could not validate"
  expect_absent "PASS  autonomy reserve:"
  dir="$(mk_repo reserve-doctor-script-shape base verbatim)"
  printf '\n## Autonomy reserve\n```\nCLAUDE.md\n```\n' >> "$dir/CLAUDE.md"
  printf '#!/usr/bin/env bash\necho "bogus shape"\n' > "$dir/bin/reserve-paths.sh"
  chmod +x "$dir/bin/reserve-paths.sh"
  run_doctor "$dir" "$stub_gh_dir:$PATH"
  expect_rc 0
  expect "WARN  autonomy reserve: could not validate"
}

# contract-name-* (#614) — the doctor reads `git ls-files` and FAILs a contract that git tracks under
# another case of claude.md, then skips its governance and reserve checks (the merge floor and the
# reserve match read only the base-tree entry named exactly CLAUDE.md, which a case-insensitive
# filesystem hides by opening claude.md as CLAUDE.md anyway). Every layout is built through the
# index (`git update-index --add --cacheinfo`), never by renaming the file on disk, so a
# case-sensitive filesystem and a case-insensitive one give the same "readable CLAUDE.md, index
# holds only a case variant" layout; each case checks its own preconditions, so a platform where
# the layout does not hold fails the case instead of passing vacuously.

# cn_contract DIR — appends a well-formed "Autonomy reserve" section to a gov-declared CLAUDE.md,
# so one file declares both sections the doctor would otherwise PASS.
cn_contract() {
  printf '\n## Autonomy reserve\n```\nCLAUDE.md\n```\n' >> "$1/CLAUDE.md"
}

# cn_index_add DIR NAME — adds an index entry NAME, a blob with nothing on disk under that name.
cn_index_add() {
  local blob
  blob="$(cd "$1" && printf 'x\n' | git hash-object -w --stdin)"
  (cd "$1" && git update-index --add --cacheinfo "100644,$blob,$2") >/dev/null
}

# cn_expect_listing LABEL DIR EXPECTED — a precondition: `git ls-files` in DIR prints exactly EXPECTED.
cn_expect_listing() {
  res_expect_exact "$1: git ls-files" "$3" "$(cd "$2" && git ls-files)"
}

# cn_expect_readable LABEL DIR — a precondition: DIR/CLAUDE.md is a readable file, so the doctor's
# working-tree reads open it whatever the index holds.
cn_expect_readable() {
  [ -f "$2/CLAUDE.md" ] && [ -r "$2/CLAUDE.md" ] || { __ok=0; __why="${__why}$1: CLAUDE.md is not a readable file\n"; }
}

# cn_expect_one_fail LABEL — the doctor's output holds exactly one FAIL line, the contract-file one.
cn_expect_one_fail() {
  res_expect_exact "$1: FAIL lines" "1" "$(grep -c '^  FAIL  ' <<<"$doctor_out")"
}

# contract-name-case-variant — the index holds only a case variant of claude.md next to a readable
# CLAUDE.md: one FAIL naming the variant and its git mv, rc 1, and neither a governance nor a
# reserve line, even though CLAUDE.md declares both sections well-formed. A second row, with no
# section declared at all and a mixed-case name, shows the FAIL depends on neither. No row has a
# commit, so this also covers a repo with no commits.
# mutant:614-contract-name-ignored — emptying the doctor's list of tracked claude.md variants
#   (`cm_tracked=""`) reproduces #614: the variant draws no FAIL, rc stays 0, and the governance and
#   reserve checks PASS on the working-tree file again.
case_contract_name_case_variant() {
  local dir
  dir="$(mk_repo contract-name-case-variant gov-declared verbatim)"
  cn_contract "$dir"
  cn_index_add "$dir" claude.md
  cn_expect_listing "lowercase" "$dir" "claude.md"
  cn_expect_readable "lowercase" "$dir"
  run_doctor "$dir" "$stub_gh_dir:$PATH"
  expect_rc 1
  cn_expect_one_fail "lowercase"
  expect "FAIL  contract file: git tracks it as 'claude.md', not CLAUDE.md"
  expect "git mv claude.md CLAUDE.md"
  expect_absent "governance paths:"
  expect_absent "autonomy reserve:"
  dir="$(mk_repo contract-name-mixed-case base verbatim)"
  cn_index_add "$dir" Claude.md
  cn_expect_listing "mixed case" "$dir" "Claude.md"
  cn_expect_readable "mixed case" "$dir"
  run_doctor "$dir" "$stub_gh_dir:$PATH"
  expect_rc 1
  cn_expect_one_fail "mixed case"
  expect "FAIL  contract file: git tracks it as 'Claude.md', not CLAUDE.md"
  expect "git mv Claude.md CLAUDE.md"
  expect_absent "governance paths:"
  expect_absent "autonomy reserve:"
}

# contract-name-exact — the index holds exactly CLAUDE.md, as a regular file and as a symlink to a
# tracked AGENTS.md (the layout bin/governance-paths.sh and bin/reserve-paths.sh follow one hop for):
# no contract-file line, rc 0, and both PASS lines as before.
case_contract_name_exact() {
  local dir
  dir="$(mk_repo contract-name-exact gov-declared verbatim)"
  cn_contract "$dir"
  (cd "$dir" && git add CLAUDE.md) >/dev/null
  cn_expect_listing "regular file" "$dir" "CLAUDE.md"
  run_doctor "$dir" "$stub_gh_dir:$PATH"
  expect_rc 0
  expect_absent "contract file:"
  expect "PASS  governance paths: 3 declared glob(s)"
  expect "PASS  autonomy reserve: 1 glob(s), 0 'not reserved:' line(s)"
  dir="$(mk_repo contract-name-exact-link gov-declared verbatim)"
  cn_contract "$dir"
  mv "$dir/CLAUDE.md" "$dir/AGENTS.md"
  ln -s AGENTS.md "$dir/CLAUDE.md"
  (cd "$dir" && git add CLAUDE.md AGENTS.md) >/dev/null
  cn_expect_listing "symlink" "$dir" "AGENTS.md
CLAUDE.md"
  [ -L "$dir/CLAUDE.md" ] || { __ok=0; __why="${__why}symlink: CLAUDE.md is not a symlink\n"; }
  run_doctor "$dir" "$stub_gh_dir:$PATH"
  expect_rc 0
  expect_absent "contract file:"
  expect "PASS  governance paths: 3 declared glob(s)"
  expect "PASS  autonomy reserve: 1 glob(s), 0 'not reserved:' line(s)"
}

# contract-name-untracked — a CLAUDE.md that is not in the index (a fresh repo with nothing staged,
# the normal state while setup leaves an approved contract for the human) draws no contract-file line
# and the same two PASS lines. A second row stages only names that are not a root-level case variant
# of claude.md (a nested docs/claude.md, claude.md.bak): still no line.
case_contract_name_untracked() {
  local dir
  dir="$(mk_repo contract-name-untracked gov-declared verbatim)"
  cn_contract "$dir"
  cn_expect_listing "nothing staged" "$dir" ""
  run_doctor "$dir" "$stub_gh_dir:$PATH"
  expect_rc 0
  expect_absent "contract file:"
  expect "PASS  governance paths: 3 declared glob(s)"
  expect "PASS  autonomy reserve: 1 glob(s), 0 'not reserved:' line(s)"
  dir="$(mk_repo contract-name-other-names gov-declared verbatim)"
  cn_contract "$dir"
  cn_index_add "$dir" docs/claude.md
  cn_index_add "$dir" claude.md.bak
  cn_expect_listing "other names" "$dir" "claude.md.bak
docs/claude.md"
  run_doctor "$dir" "$stub_gh_dir:$PATH"
  expect_rc 0
  expect_absent "contract file:"
  expect "PASS  governance paths: 3 declared glob(s)"
  expect "PASS  autonomy reserve: 1 glob(s), 0 'not reserved:' line(s)"
}

# contract-name-git-error — a corrupt index makes `git ls-files` fail: one "could not check" WARN,
# no FAIL from this check, rc 0, and neither a governance nor a reserve line (a failed listing
# confirms nothing, so both checks are skipped rather than PASSed).
case_contract_name_git_error() {
  local dir
  dir="$(mk_repo contract-name-git-error gov-declared verbatim)"
  cn_contract "$dir"
  printf 'not an index' > "$dir/.git/index"
  if (cd "$dir" && git ls-files) >/dev/null 2>&1; then
    __ok=0; __why="${__why}precondition: git ls-files succeeded on a corrupt index\n"
  fi
  run_doctor "$dir" "$stub_gh_dir:$PATH"
  expect_rc 0
  expect "WARN  contract file: could not check"
  expect_absent "FAIL  contract file"
  expect_absent "governance paths:"
  expect_absent "autonomy reserve:"
}

# contract-link-* (#613) — the doctor's HEAD symlink probe. When HEAD's tree records CLAUDE.md as a
# symlink (mode 120000) the doctor runs bin/reserve-paths.sh in diff mode with HEAD as both base and
# head, which does the implementer's one-hop base-tree read; a rejected link is a FAIL naming the
# link text and the script's reason, and the governance and reserve checks, which read through the
# filesystem and would follow any link, are skipped. Every row commits the link (seed_commit), since
# an uncommitted or staged-only link is not probed.

# cl_link_row NAME SHAPE REASON — one rejected-link row: a repo whose HEAD tree holds the CLAUDE.md
# link of SHAPE (built by link_shape, whose targets declare both sections), which the operating
# system still opens (cn_expect_readable), so a doctor reading through the filesystem would PASS both
# validators. Expects the one contract-file FAIL carrying REASON, rc 1, and no governance or reserve
# line.
cl_link_row() {
  local name="$1" shape="$2" reason="$3" dir
  dir="$(mk_repo "$name" gov-declared verbatim)"
  rm "$dir/CLAUDE.md"
  if [ "$shape" = "escapes" ]; then
    link_target_md "$tmpbase/$name-outside.md"
    ln -s "../$name-outside.md" "$dir/CLAUDE.md"
  else
    link_shape "$dir" "$shape"
  fi
  (cd "$dir" && git add -A) >/dev/null
  seed_commit "$dir" >/dev/null
  cn_expect_readable "$shape" "$dir"
  run_doctor "$dir" "$stub_gh_dir:$PATH"
  expect_rc 1
  cn_expect_one_fail "$shape"
  expect "FAIL  contract file: CLAUDE.md is a symlink to '"
  expect "$reason"
  expect_absent "governance paths:"
  expect_absent "autonomy reserve:"
}

# contract-link-rejected — each shape the one-hop rule rejects, in a link the OS opens: the FAIL
# names the link and the reason, rc 1, and neither validator PASSes (#613). One row also pins the
# Claude-only clause saying the doctor skips its checks. A dangling link is named next to the
# existing no-CLAUDE.md FAIL; a case-mismatched link is named without a count, since a
# case-insensitive filesystem opens it.
# mutant:613-link-probe-off — a probe that never recognises a mode-120000 HEAD entry reproduces
#   #613: the rejected link draws no FAIL and the two validators PASS on the file the OS follows.
# mutant:613-link-fail-pass — a rejected link reported as a PASS instead of a FAIL leaves rc 0 and
#   no contract-file FAIL.
case_contract_link_rejected() {
  cl_link_row contract-link-absolute absolute "is an absolute path"
  cl_link_row contract-link-escapes escapes "is not a plain relative path"
  cl_link_row contract-link-dot-segment dot-segment "is not a plain relative path"
  cl_link_row contract-link-dot-slash dot-slash-double "is not a plain relative path"
  cl_link_row contract-link-linked-dir linked-dir "whose directory is missing from that tree"
  cl_link_row contract-link-chained chained "points at another symlink"
  expect "skips its reserve and governance checks"
  local dir
  dir="$(mk_repo contract-link-missing gov-declared verbatim)"
  rm "$dir/CLAUDE.md"
  link_shape "$dir" missing
  (cd "$dir" && git add -A) >/dev/null
  seed_commit "$dir" >/dev/null
  run_doctor "$dir" "$stub_gh_dir:$PATH"
  expect_rc 1
  expect "FAIL  no CLAUDE.md"
  expect "FAIL  contract file: CLAUDE.md is a symlink to 'NOPE.md'"
  expect "points at a missing file"
  dir="$(mk_repo contract-link-case-mismatch gov-declared verbatim)"
  rm "$dir/CLAUDE.md"
  link_shape "$dir" case-mismatch
  (cd "$dir" && git add -A) >/dev/null
  seed_commit "$dir" >/dev/null
  run_doctor "$dir" "$stub_gh_dir:$PATH"
  expect_rc 1
  expect "points at a missing file"
  expect_absent "governance paths:"
  expect_absent "autonomy reserve:"
}

# cl_followed_row NAME TEXT — a committed CLAUDE.md symlink with link text TEXT (a plain relative
# path the one-hop read follows) to a target declaring both sections well-formed: the link PASS
# line, no contract-file FAIL or WARN, both validator PASS lines, rc 0.
cl_followed_row() {
  local name="$1" text="$2" dir
  dir="$(mk_repo "$name" gov-declared verbatim)"
  cn_contract "$dir"
  case "$text" in
    */*) mkdir -p "$dir/${text%/*}" ;;
  esac
  mv "$dir/CLAUDE.md" "$dir/${text#./}"
  ln -s "$text" "$dir/CLAUDE.md"
  (cd "$dir" && git add -A) >/dev/null
  seed_commit "$dir" >/dev/null
  [ -L "$dir/CLAUDE.md" ] || { __ok=0; __why="${__why}$text: CLAUDE.md is not a symlink\n"; }
  run_doctor "$dir" "$stub_gh_dir:$PATH"
  expect_rc 0
  expect "PASS  contract file: CLAUDE.md is a symlink"
  expect_absent "FAIL  contract file"
  expect_absent "WARN  contract file"
  expect "PASS  governance paths: 3 declared glob(s)"
  expect "PASS  autonomy reserve: 1 glob(s), 0 'not reserved:' line(s)"
}

# contract-link-followed — links the one-hop rule follows (a bare name, a ./ prefix, one directory
# down) draw the link PASS and leave both validators as before; a followed link whose target's
# reserve section is malformed keeps the link PASS and gets the existing reserve WARN, never a
# contract-file WARN (the probe's malformed-section arm); a committed regular file draws no
# contract-file line at all.
# mutant:613-link-malformed-arm — dropping the malformed-section arm turns a followed link whose
#   target has a malformed reserve section into a contract-file could-not-check WARN with both
#   validators skipped.
case_contract_link_followed() {
  cl_followed_row contract-link-followed-bare AGENTS.md
  cl_followed_row contract-link-followed-dot ./AGENTS.md
  cl_followed_row contract-link-followed-dir docs/AGENTS.md
  local dir
  dir="$(mk_repo contract-link-followed-malformed base verbatim)"
  cat >> "$dir/CLAUDE.md" <<'EOF'

## Autonomy reserve
```
src/[0-9]*.sql
```
EOF
  mv "$dir/CLAUDE.md" "$dir/AGENTS.md"
  ln -s AGENTS.md "$dir/CLAUDE.md"
  (cd "$dir" && git add -A) >/dev/null
  seed_commit "$dir" >/dev/null
  run_doctor "$dir" "$stub_gh_dir:$PATH"
  expect_rc 0
  expect "PASS  contract file: CLAUDE.md is a symlink"
  expect "WARN  autonomy reserve: section is malformed (unreadable-glob: src/[0-9]*.sql)"
  expect_absent "WARN  contract file"
  expect_absent "FAIL  contract file"
  dir="$(mk_repo contract-link-regular gov-declared verbatim)"
  cn_contract "$dir"
  (cd "$dir" && git add -A) >/dev/null
  seed_commit "$dir" >/dev/null
  run_doctor "$dir" "$stub_gh_dir:$PATH"
  expect_rc 0
  expect_absent "contract file:"
  expect "PASS  governance paths: 3 declared glob(s)"
  expect "PASS  autonomy reserve: 1 glob(s), 0 'not reserved:' line(s)"
}

# contract-link-unchecked — a committed, followable link whose probe cannot conclude (the fixture's
# bin/reserve-paths.sh deleted, then replaced by a stub printing an output outside the recognised
# shapes, or an exit 1 error whose first line is none the doctor recognises, or HEAD's tree listing
# failing) is a could-not-check WARN, never a FAIL, rc 0, and both validators are skipped rather
# than PASSed (fail closed).
# mutant:613-link-error-arm-skips — dropping the skip from the unrecognised-error arm lets the
#   governance and reserve checks PASS on a link the probe errored on.
# mutant:613-link-tree-fail-skips — dropping the skip from the failed-tree-listing arm does the same.
# mutant:613-link-unchecked-skips — dropping the skip from the could-not-check arm lets the
#   governance and reserve checks PASS on a link the probe could not confirm.
case_contract_link_unchecked() {
  local dir mode
  for mode in deleted bogus error tree-fail; do
    dir="$(mk_repo contract-link-unchecked-$mode gov-declared verbatim)"
    cn_contract "$dir"
    mv "$dir/CLAUDE.md" "$dir/AGENTS.md"
    ln -s AGENTS.md "$dir/CLAUDE.md"
    (cd "$dir" && git add -A) >/dev/null
    seed_commit "$dir" >/dev/null
    case "$mode" in
      deleted) rm "$dir/bin/reserve-paths.sh" ;;
      bogus)
        printf '#!/usr/bin/env bash\nprintf "bogus\\n"\nexit 0\n' > "$dir/bin/reserve-paths.sh"
        chmod +x "$dir/bin/reserve-paths.sh"
        ;;
      error)
        printf '#!/usr/bin/env bash\nprintf "oops\\n" >&2\nprintf "verdict=error\\n"\nexit 1\n' > "$dir/bin/reserve-paths.sh"
        chmod +x "$dir/bin/reserve-paths.sh"
        ;;
      tree-fail)
        # HEAD still resolves to a commit, but its root tree object is gone, so only the doctor's
        # tree listing fails.
        local tree
        tree="$(cd "$dir" && git rev-parse 'HEAD^{tree}')"
        rm -f "$dir/.git/objects/${tree%"${tree#??}"}/${tree#??}"
        if (cd "$dir" && git cat-file -p 'HEAD^{tree}') >/dev/null 2>&1; then
          __ok=0; __why="${__why}tree-fail: the root tree is still readable\n"
        fi
        ;;
    esac
    run_doctor "$dir" "$stub_gh_dir:$PATH"
    expect_rc 0
    expect "WARN  contract file: could not check"
    expect_absent "FAIL  contract file"
    expect_absent "PASS  contract file"
    expect_absent "governance paths:"
    expect_absent "autonomy reserve:"
  done
}

# codex-doctor-contract-case — #617: --provider codex runs the contract-file name check too. The
# index holds a root-level claude.md and no CLAUDE.md entry, next to a readable CLAUDE.md: one FAIL
# naming the git mv, rc 1, the Codex checks still run, the reserve check is skipped even though a
# well-formed section is declared, and the wording claims only the reserve check skipped (the Codex
# doctor has no governance check).
# mutant:617-contract-claude-only — gating the shared name check on the Claude provider again
#   reproduces #617: the Codex doctor prints no FAIL and exits 0.
# mutant:627-reserve-gate-off — dropping the $cm_name_ok gate from the shared reserve check makes
#   the Codex doctor validate the section despite the contract-file FAIL.
case_codex_doctor_contract_case() {
  mk_cx_doctor cx-doctor-contract-case
  local cxstub="$tmpbase/cx-doctor-contract-case-stub"
  mkdir -p "$cxstub"
  build_stub_codex "$cxstub" reply "codex-cli 0.157.1"
  mk_hooks_reply "$cxstub" "$cx_plugin" "$cx_top" trusted
  cn_contract "$cx_repo"
  cn_index_add "$cx_repo" claude.md
  cn_expect_readable "codex" "$cx_repo"
  run_doctor_at "$cx_plugin" "$cx_repo" "$cxstub:$stub_gh_dir:$PATH" --provider codex
  expect_rc 1
  cn_expect_one_fail "codex"
  expect "FAIL  contract file: git tracks it as 'claude.md', not CLAUDE.md"
  expect "git mv claude.md CLAUDE.md"
  expect "codex version:"
  expect "; this doctor skips its reserve check until it is fixed"
  expect_absent "autonomy reserve:"
  expect_absent "governance"
}

# codex-doctor-contract-symlink — #613 on Codex: a committed CLAUDE.md symlink the one-hop read
# rejects (a chain, A.md -> B.md) is the same FAIL, with Codex's provider-neutral wording.
case_codex_doctor_contract_symlink() {
  mk_cx_doctor cx-doctor-contract-symlink
  local cxstub="$tmpbase/cx-doctor-contract-symlink-stub"
  mkdir -p "$cxstub"
  build_stub_codex "$cxstub" reply "codex-cli 0.157.1"
  mk_hooks_reply "$cxstub" "$cx_plugin" "$cx_top" trusted
  cn_contract "$cx_repo"
  (
    cd "$cx_repo" &&
    mv CLAUDE.md B.md &&
    ln -s B.md A.md &&
    ln -s A.md CLAUDE.md &&
    git add CLAUDE.md A.md B.md &&
    git commit -q -m link
  ) >/dev/null
  run_doctor_at "$cx_plugin" "$cx_repo" "$cxstub:$stub_gh_dir:$PATH" --provider codex
  expect_rc 1
  expect "FAIL  contract file: CLAUDE.md is a symlink to 'A.md'"
  expect "points at another symlink"
  expect "codex version:"
  expect "; this doctor skips its reserve check until it is fixed"
  expect_absent "autonomy reserve:"
  expect_absent "governance"
}

# ---------------------------------------------------------------------------------------------
stub_gh_dir="$tmpbase/stub-gh"
build_stub_gh "$stub_gh_dir"
stub_crlf_jq_dir="$tmpbase/stub-crlf-jq"
build_stub_crlf_jq "$stub_crlf_jq_dir"

# Third stub gh that additionally reports the "scoped-autonomy" grant label as existing, for the
# scoped-* cases above.
stub_gh_scoped_dir="$tmpbase/stub-gh-scoped"
build_stub_gh "$stub_gh_scoped_dir" "main" "scoped-autonomy"

# Second stub gh reporting a default branch the template does NOT guard, for
# guard-coverage-offbranch — trunk, which must differ from the branch the template's
# branch-scoped denies name (main).
alt_branch="trunk"
stub_gh_alt_dir="$tmpbase/stub-gh-alt"
build_stub_gh "$stub_gh_alt_dir" "$alt_branch"

# The operations templates/repo-settings.json's branch-scoped bare deny entries guard for
# "main" — same jq-then-sed idiom build_stub_gh uses for labels — so guard-coverage-offbranch's
# expectations are derived from the real template, never a second hard-coded copy.
tmpl_branch_ops="$(jq -r '.permissions.deny[]? // empty' "$root/templates/repo-settings.json" \
  | sed -n 's/^Bash(git \(.*\) main:\*)$/\1/p' | sort -u)"

# empty-needle-guard (#262-1) — exercises every guarded helper in this file (expect, expect_absent)
# with an empty needle, and asserts the guard fired for each: sets $doctor_out to a fixed non-empty
# value first (so a non-guarded regression couldn't pass vacuously against empty captured output),
# calls both helpers with "", then checks the ACCUMULATED __ok/__why saved off before the case resets
# __ok/__why itself to report its own verdict. Measured mutant: delete `needle_required expect
# "$1" || return 0` from expect() only — failing exactly empty-needle-guard (saved_why no longer
# names "expect:").
case_empty_needle_guard() {
  local saved_ok saved_why
  doctor_out="fixture output for the empty-needle guard (#262)"
  __ok=1; __why=""
  expect ""
  expect_absent ""
  saved_ok="$__ok"
  saved_why="$__why"
  __ok=1; __why=""
  if [ "$saved_ok" -ne 0 ]; then
    __ok=0; __why="${__why}empty-needle guard never fired (saved_ok=$saved_ok)\n"
  fi
  case "$saved_why" in
    *"expect: empty needle"*) : ;;
    *) __ok=0; __why="${__why}expect's empty-needle guard did not name itself: '$saved_why'\n" ;;
  esac
  case "$saved_why" in
    *"expect_absent: empty needle"*) : ;;
    *) __ok=0; __why="${__why}expect_absent's empty-needle guard did not name itself: '$saved_why'\n" ;;
  esac
}

# case_deadline_kill_tree (#463) — pins the shared wait_deadline/kill_tree mechanism (defined in the
# #427 section below, next to run_sched) directly, independent of any codex-scheduled-run.sh
# fixture: builds a synthetic TERM-ignoring process tree (a root script plus one real "sleep 15"
# child), runs it through wait_deadline with a 2s deadline, and asserts the overrun was detected,
# the case was failed and told why, the call returned quickly rather than waiting out the child's
# own 15s lifetime, and both pids are actually dead afterwards — not merely that the case's own
# bookkeeping says so.
case_deadline_kill_tree() {
  local dir="$tmpbase/deadline-kill-tree" real_sleep script
  mkdir -p "$dir"
  real_sleep="$(command -v sleep)"
  script="$dir/tree.sh"
  {
    printf '#!%s\n' "$bash_bin"
    printf 'dir=%q\n' "$dir"
    printf 'real_sleep=%q\n' "$real_sleep"
    cat <<'TREEEOF'
trap '' TERM
"$real_sleep" 15 &
printf '%s' "$!" > "$dir/child.pid"
wait
TREEEOF
  } > "$script"
  chmod +x "$script"

  "$bash_bin" "$script" < /dev/null > "$dir/out" 2> "$dir/err" &
  local root_pid=$!

  local waited=0
  while [ ! -s "$dir/child.pid" ] && [ "$waited" -lt 5000 ] && kill -0 "$root_pid" 2>/dev/null; do
    sleep 0.05
    waited=$((waited + 50))
  done
  local child_pid
  child_pid="$(cat "$dir/child.pid" 2>/dev/null)"
  if [ -z "$child_pid" ]; then
    __ok=0; __why="${__why}the synthetic tree's own child never started — can't exercise kill_tree\n"
    kill -9 "$root_pid" 2>/dev/null
    return
  fi

  local saved_ok="$__ok" saved_why="$__why"
  __ok=1; __why=""
  local t0=$SECONDS
  wait_deadline "$root_pid" 2
  local elapsed=$((SECONDS - t0)) sub_overran="$deadline_overran" sub_ok="$__ok" sub_why="$__why"
  __ok="$saved_ok"; __why="$saved_why"

  if [ "$sub_overran" != true ]; then
    __ok=0; __why="${__why}wait_deadline did not detect the 2s overrun (deadline_overran=$sub_overran)\n"
  fi
  if [ "$sub_ok" -ne 0 ]; then
    __ok=0; __why="${__why}wait_deadline did not fail the case over the overrun (sub __ok=$sub_ok)\n"
  fi
  case "$sub_why" in
    *"deadline"*) : ;;
    *) __ok=0; __why="${__why}wait_deadline's own __why did not name the deadline: '$sub_why'\n" ;;
  esac
  if [ "$elapsed" -ge 8 ]; then
    __ok=0; __why="${__why}wait_deadline took ${elapsed}s to return — should kill and return well under the child's own 15s lifetime\n"
  fi

  local survivors
  survivors="$(sched_await_dead 2 "$root_pid" "$child_pid")"
  if [ -n "$survivors" ]; then
    __ok=0; __why="${__why}still alive after wait_deadline: $survivors\n"
    kill -9 $survivors 2>/dev/null
  fi
}

# case_codex_sched_overran_skip (#463) — pins sched_launch's own "an earlier run in this case
# already overran its deadline" short-circuit directly, independent of any real overrun: forces
# $sched_overran true (saved and restored, the same suite-state idiom case_deadline_kill_tree above
# uses), calls sched_launch against a fixture whose codex stub would complete almost instantly, and
# asserts no process was ever actually started ($sched_pid empty) and no trail-blazer/runs directory
# ever appears — not merely that the case's own bookkeeping believes so. Uses the "complete" codex
# stub deliberately (fast success) so an unskipped launch leaves clear evidence behind rather than
# merely hanging.
# mutant:463-doctor-sched-overran-no-skip — sched_launch's own `if $sched_overran; then` skip guard
#   becomes `if false; then`: an earlier overrun no longer stops a later sched_launch in the same
#   case from actually starting a real run.
case_codex_sched_overran_skip() {
  mk_sched sched-overran-skip
  build_stub_sched_codex "$sched_stub" complete
  build_stub_sched_gh "$sched_stub" ok

  local saved_overran="$sched_overran"
  sched_overran=true
  sched_launch "$sched_stub:$PATH" --
  local leaked_pid="$sched_pid"
  sched_overran="$saved_overran"

  if [ -n "$leaked_pid" ]; then
    __ok=0; __why="${__why}sched_launch started a real run (pid $leaked_pid) despite sched_overran=true\n"
    kill_tree "$leaked_pid"
    wait "$leaked_pid" 2>/dev/null
  fi
  expect_no_file "$sched_common/trail-blazer/runs"
}

# --- codex setup (#408) -------------------------------------------------------------------------
# bin/codex-setup.sh — the Codex compatibility installer. Its own --check drift mode is this
# script's own companion (#410 consumes it), so it lives here rather than in a new suite.

# mk_cx_plugin NAME VERSION [ROOTDIR] — builds a fake Codex plugin-cache install under
# $tmpbase/NAME/<ROOTDIR default "plugins">/cache/trail-blazer-flow/trail-blazer-flow/VERSION/,
# containing copies of THIS checkout's bin/*.sh, agents/{planner,implementer,verifier}.md and
# templates/codex.rules — the same copy-script-into-a-fake-plugin-root pattern
# version-cache-under-repo (#262-2) uses above, generalised to a whole plugin tree. Prints the
# VERSION directory (the plugin root codex-setup.sh itself would resolve from its own location).
mk_cx_plugin() {
  local name="$1" version="$2" rootdir="${3:-plugins}"
  local proot="$tmpbase/$name/$rootdir/cache/trail-blazer-flow/trail-blazer-flow/$version"
  mkdir -p "$proot/bin" "$proot/agents" "$proot/templates"
  cp "$root"/bin/*.sh "$proot/bin/"
  chmod +x "$proot"/bin/*.sh
  cp "$root/agents/planner.md" "$root/agents/implementer.md" "$root/agents/verifier.md" "$proot/agents/"
  cp "$root/templates/codex.rules" "$proot/templates/codex.rules"
  printf '%s' "$proot"
}

# mk_cx_repo NAME — a fresh throwaway git repo under $tmpbase/NAME with a CLAUDE.md and its own
# home/ (for HOME/XDG_CONFIG_HOME isolation, same idiom as mk_gov_repo). No AGENTS.md — codex-setup
# fixtures that need one write it themselves. Prints the fixture path.
mk_cx_repo() {
  local name="$1"
  local dir="$tmpbase/$name"
  mkdir -p "$dir/home"
  (
    cd "$dir" &&
    git init -q &&
    git config user.name "doctor-tests" &&
    git config user.email "doctor-tests@example.invalid" &&
    git config commit.gpgsign false &&
    git symbolic-ref HEAD refs/heads/main &&
    git commit -q --allow-empty -m init
  ) >/dev/null
  printf '# CLAUDE.md\n\n## Verification\n\nRun `true` to verify. (fixture stub)\n' > "$dir/CLAUDE.md"
  printf '%s' "$dir"
}

# run_cx PLUGIN REPO ARGS… — same never-a-command-substitution idiom as run_gov, running THIS
# fixture's own bin/codex-setup.sh (never $root's) with cwd = REPO and HOME/XDG_CONFIG_HOME pointed
# into REPO (so a developer's real global git config can never leak into a verdict) and
# GIT_CONFIG_NOSYSTEM=1. Captures stdout/stderr to SEPARATE files, leaving $cx_out/$cx_err/$cx_rc
# set as globals, and copies a merged view into $doctor_out/$doctor_rc so a failing codex-setup-*
# case's captured output still reaches run_case's diagnostics dump below.
cx_out=""
cx_err=""
cx_rc=0
run_cx() {
  local plugin="$1" repo="$2" outfile errfile
  shift 2
  outfile="$(mktemp)"; errfile="$(mktemp)"
  (cd "$repo" && HOME="$repo/home" XDG_CONFIG_HOME="$repo/home/.config" GIT_CONFIG_NOSYSTEM=1 "$bash_bin" "$plugin/bin/codex-setup.sh" "$@") >"$outfile" 2>"$errfile"
  cx_rc=$?
  cx_out="$(cat "$outfile")"
  cx_err="$(cat "$errfile")"
  rm -f "$outfile" "$errfile"
  doctor_out="OUT: $cx_out
ERR: $cx_err"
  doctor_rc=$cx_rc
}

# expect_cx_out/expect_cx_err/expect_cx_out_absent (#408) — same idiom as expect_gov_out/
# expect_gov_err above, against $cx_out/$cx_err specifically rather than the merged $doctor_out.
# All three are guarded by needle_required (#262).
expect_cx_out() {
  needle_required expect_cx_out "$1" || return 0
  grep -qF -- "$1" <<<"$cx_out" || { __ok=0; __why="${__why}missing (cx stdout): $1\n"; }
}
expect_cx_err() {
  needle_required expect_cx_err "$1" || return 0
  grep -qF -- "$1" <<<"$cx_err" || { __ok=0; __why="${__why}missing (cx stderr): $1\n"; }
}
expect_cx_out_absent() {
  needle_required expect_cx_out_absent "$1" || return 0
  grep -qF -- "$1" <<<"$cx_out" && { __ok=0; __why="${__why}unexpected (cx stdout): $1\n"; }
}

# codex-setup-fresh — no AGENTS.md: rc 0, all five files, no AGENTS.md created, the fallback line
# in .codex/config.toml, five wrote= lines, and the three next: lines including codex --no-daemon.
# mutant:408-cx-agents-md-inverted — inverting bin/codex-setup.sh's `if [ -f "$agents_md" ]; then`
#   test swaps the AGENTS.md and config.toml branches for every fixture that reaches contract
#   loading: this case's AGENTS.md-less repo takes the AGENTS.md branch and writes one, and
#   codex-setup-contract-agents-md's repo takes the config.toml branch instead.
case_codex_setup_fresh() {
  local plugin repo
  plugin="$(mk_cx_plugin cx-fresh-plugin 2.9.0)"
  repo="$(mk_cx_repo cx-fresh-repo)"
  run_cx "$plugin" "$repo"
  expect_rc 0
  expect_cx_out "wrote=.codex/agents/planner.toml"
  expect_cx_out "wrote=.codex/agents/implementer.toml"
  expect_cx_out "wrote=.codex/agents/verifier.toml"
  expect_cx_out "wrote=.codex/rules/trail-blazer-flow.rules"
  expect_cx_out "wrote=.codex/config.toml"
  expect_no_file "$repo/AGENTS.md"
  if [ -f "$repo/.codex/config.toml" ]; then
    grep -qF 'project_doc_fallback_filenames' "$repo/.codex/config.toml" \
      || { __ok=0; __why="${__why}config.toml missing the fallback key\n"; }
    grep -qF '"CLAUDE.md"' "$repo/.codex/config.toml" \
      || { __ok=0; __why="${__why}config.toml missing the CLAUDE.md fallback entry\n"; }
  else
    __ok=0; __why="${__why}config.toml was not written\n"
  fi
  expect_cx_out "next: trust this project in Codex"
  expect_cx_out "next: trust this plugin's hooks"
  expect_cx_out "codex --no-daemon"
}

# codex-setup-idempotent — a second run gives only unchanged= lines, every file byte-identical to
# the first run's copies, and --check afterward is rc 0 with no drift= line.
case_codex_setup_idempotent() {
  local plugin repo
  plugin="$(mk_cx_plugin cx-idem-plugin 2.9.0)"
  repo="$(mk_cx_repo cx-idem-repo)"
  run_cx "$plugin" "$repo"
  expect_rc 0
  local saved="$tmpbase/cx-idem-saved"
  mkdir -p "$saved"
  cp -R "$repo/.codex" "$saved/.codex"
  run_cx "$plugin" "$repo"
  expect_rc 0
  expect_cx_out_absent "wrote="
  expect_cx_out "unchanged=.codex/agents/planner.toml"
  expect_cx_out "unchanged=.codex/agents/implementer.toml"
  expect_cx_out "unchanged=.codex/agents/verifier.toml"
  expect_cx_out "unchanged=.codex/rules/trail-blazer-flow.rules"
  expect_cx_out "unchanged=.codex/config.toml"
  local f
  for f in agents/planner.toml agents/implementer.toml agents/verifier.toml \
           rules/trail-blazer-flow.rules config.toml; do
    cmp -s "$repo/.codex/$f" "$saved/.codex/$f" \
      || { __ok=0; __why="${__why}$f changed between runs\n"; }
  done
  run_cx "$plugin" "$repo" --check
  expect_rc 0
  expect_cx_out_absent "drift="
}

# codex-setup-agents-roundtrip — for each role: name == role; description == this fixture's own
# awk fold of the real agents/<role>.md (verifier's own line contains the escaped
# \"Resilient dispatch\"); the lines between developer_instructions = ''' and the closing ''' cmp
# equal to this fixture's own tail-based extraction of the md body; no ^tools/^model line. Where
# `python3 -c 'import tomllib'` succeeds, also parses each TOML and cross-checks the same values
# structurally (ADVISORY Q9).
# mutant:408-cx-desc-escape — dropping bin/codex-setup.sh's `"` escape on the description leaves
#   an unescaped quote in verifier.toml's generated line, breaking this case's own escaped compare.
case_codex_setup_agents_roundtrip() {
  local plugin repo role
  plugin="$(mk_cx_plugin cx-roundtrip-plugin 2.9.0)"
  repo="$(mk_cx_repo cx-roundtrip-repo)"
  run_cx "$plugin" "$repo"
  expect_rc 0
  for role in planner implementer verifier; do
    local toml="$repo/.codex/agents/$role.toml" md="$root/agents/$role.md"
    [ -f "$toml" ] || { __ok=0; __why="${__why}$role.toml missing\n"; continue; }
    grep -qF "name = \"$role\"" "$toml" \
      || { __ok=0; __why="${__why}$role.toml: name != $role\n"; }
    local fm_end want_desc
    fm_end="$(awk '$0=="---"{n++; if(n==2){print NR; exit}}' "$md")"
    want_desc="$(awk -v lim="$fm_end" '
      NR>=lim { exit }
      /^description:[ \t]*/ { v=$0; sub(/^description:[ \t]*/,"",v); if (v==">"||v==">-") { indesc=1 } else { desc=v; indesc=0 }; next }
      indesc==1 && /^[ \t]+[^ \t]/ { v=$0; sub(/^[ \t]+/,"",v); if (desc=="") desc=v; else desc=desc " " v; next }
      { indesc=0 }
      END { print desc }
    ' "$md")"
    local want_desc_esc="${want_desc//\\/\\\\}"
    want_desc_esc="${want_desc_esc//\"/\\\"}"
    grep -qF "description = \"$want_desc_esc\"" "$toml" \
      || { __ok=0; __why="${__why}$role.toml: description mismatch\n"; }
    if [ "$role" = "verifier" ]; then
      grep -qF '\"Resilient dispatch\"' "$toml" \
        || { __ok=0; __why="${__why}verifier.toml: description does not carry the escaped Resilient dispatch quote\n"; }
    fi
    grep -qE '^tools' "$toml" && { __ok=0; __why="${__why}$role.toml: unexpected tools line\n"; }
    grep -qE '^model' "$toml" && { __ok=0; __why="${__why}$role.toml: unexpected model line\n"; }
    local start end
    start="$(grep -n '^developer_instructions = ' "$toml" | head -1 | cut -d: -f1)"
    end="$(tail -n +"$((start + 1))" "$toml" | grep -n "^'''$" | head -1 | cut -d: -f1)"
    end=$((start + end))
    sed -n "$((start + 1)),$((end - 1))p" "$toml" > "$tmpbase/cx-extracted-$role.txt"
    tail -n +"$((fm_end + 1))" "$md" | tr -d '\r' > "$tmpbase/cx-real-$role.txt"
    cmp -s "$tmpbase/cx-extracted-$role.txt" "$tmpbase/cx-real-$role.txt" \
      || { __ok=0; __why="${__why}$role.toml: developer_instructions body is not byte-identical to agents/$role.md's body\n"; }
    if command -v python3 >/dev/null 2>&1 && python3 -c 'import tomllib' >/dev/null 2>&1; then
      python3 - "$toml" "$role" "$want_desc" <<'PYEOF' || { __ok=0; __why="${__why}$role.toml: tomllib cross-check failed\n"; }
import sys, tomllib
path, role, want_desc = sys.argv[1], sys.argv[2], sys.argv[3]
with open(path, "rb") as f:
    data = tomllib.load(f)
assert data["name"] == role, (data.get("name"), role)
assert data["description"] == want_desc, (data.get("description"), want_desc)
assert "tools" not in data
assert "model" not in data
assert "developer_instructions" in data
PYEOF
    fi
  done
}

# codex-setup-agents-triple-quote-refused — the fixture plugin's own planner.md body gets ''' appended:
# rc 2, stderr names planner.md, and no .codex directory is created at all.
case_codex_setup_agents_triple_quote_refused() {
  local plugin repo
  plugin="$(mk_cx_plugin cx-triplequote-plugin 2.9.0)"
  repo="$(mk_cx_repo cx-triplequote-repo)"
  printf "\nsome text with a ''' triple quote\n" >> "$plugin/agents/planner.md"
  run_cx "$plugin" "$repo"
  expect_rc 2
  expect_cx_err "planner.md"
  expect_no_file "$repo/.codex"
}

# codex-setup-agents-triple-quote-verifier (#408 kickback finding 1) — the SAME corruption as
# above, but on verifier.md, the LAST role in CODEX_AGENT_ROLES: rc 2, stderr names verifier.md,
# and .codex is still entirely absent — planner.toml and implementer.toml were already generated
# (both earlier roles are clean) but never installed, proving generation for every role happens
# before any role's file is moved into place.
case_codex_setup_agents_triple_quote_verifier() {
  local plugin repo
  plugin="$(mk_cx_plugin cx-triplequote-verifier-plugin 2.9.0)"
  repo="$(mk_cx_repo cx-triplequote-verifier-repo)"
  printf "\nsome text with a ''' triple quote\n" >> "$plugin/agents/verifier.md"
  run_cx "$plugin" "$repo"
  expect_rc 2
  expect_cx_err "verifier.md"
  expect_no_file "$repo/.codex"
  expect_no_file "$repo/.codex/agents/planner.toml"
  expect_no_file "$repo/.codex/agents/implementer.toml"
}

# codex-setup destination refusal and partial-install report (#485).
#
# mk_cx_shim DIR TOOL PATTERN MODE — writes an executable /bin/sh wrapper DIR/TOOL that stands in
# for the real TOOL (mkdir or mv) on PATH. The wrapper looks at its LAST argument: when that
# matches the glob PATTERN it appends "TOOL <last>" to DIR/hits (the proof the injection fired),
# then in mode "fail" prints "TOOL: injected failure" to stderr and exits 1, and in mode "noop"
# exits 0 having done nothing. Any other call, and every call whose last argument does not match,
# exec's the real TOOL (resolved here, in the harness's own PATH, which never carries a shim).
mk_cx_shim() {
  local dir="$1" tool="$2" pattern="$3" mode="$4" real
  real="$(command -v "$tool")"
  mkdir -p "$dir"
  : > "$dir/hits"
  printf '%s\n' \
    '#!/bin/sh' \
    "real='$real'" \
    "tool='$tool'" \
    "pattern='$pattern'" \
    "mode='$mode'" \
    "hits='$dir/hits'" \
    'last=""' \
    'for a in "$@"; do last=$a; done' \
    'case "$last" in' \
    '  $pattern)' \
    '    printf "%s %s\n" "$tool" "$last" >> "$hits"' \
    '    if [ "$mode" = fail ]; then echo "$tool: injected failure" >&2; exit 1; fi' \
    '    exit 0 ;;' \
    'esac' \
    'exec "$real" "$@"' > "$dir/$tool"
  chmod +x "$dir/$tool"
}

# run_cx_shim SHIM PLUGIN REPO ARGS… — run_cx with SHIM (a directory from mk_cx_shim) prepended to
# PATH on the codex-setup.sh child process only, so the harness's own tools never see the shim.
# Sets the same $cx_out/$cx_err/$cx_rc and merged $doctor_out/$doctor_rc as run_cx.
run_cx_shim() {
  local shim="$1" plugin="$2" repo="$3" outfile errfile
  shift 3
  outfile="$(mktemp)"; errfile="$(mktemp)"
  (cd "$repo" && PATH="$shim:$PATH" HOME="$repo/home" XDG_CONFIG_HOME="$repo/home/.config" GIT_CONFIG_NOSYSTEM=1 "$bash_bin" "$plugin/bin/codex-setup.sh" "$@") >"$outfile" 2>"$errfile"
  cx_rc=$?
  cx_out="$(cat "$outfile")"
  cx_err="$(cat "$errfile")"
  rm -f "$outfile" "$errfile"
  doctor_out="OUT: $cx_out
ERR: $cx_err"
  doctor_rc=$cx_rc
}

# expect_cx_hit SHIM NEEDLE — asserts the shim's hits file records NEEDLE (needle_required-guarded),
# so a shim fixture cannot pass vacuously when the injection never fired.
expect_cx_hit() {
  needle_required expect_cx_hit "$2" || return 0
  grep -qF -- "$2" "$1/hits" || { __ok=0; __why="${__why}shim never fired (hits lacks): $2\n"; }
}

# codex-setup-dest-not-a-file — a DIRECTORY at an agent-TOML destination (verifier.toml, the LAST
# agent in the queue), at the rules file, and at .codex/config.toml: write mode exits 2 with the
# refusal line on stderr, prints no wrote=/next:, creates no other destination and leaves the
# directory empty; --check reports drift=<rel> reason=not-a-file, exits 1 and changes nothing.
# mutant:485-cx-preinstall-off — turning the pre-install destination check's predicate into `false`
#   lets write mode drain the queue: the verifier.toml variant moves planner and implementer into
#   place and then fails mid-install (exit 3), not the exit-2 refusal this case pins.
case_codex_setup_dest_not_a_file() {
  local plugin repo variant rel other
  plugin="$(mk_cx_plugin cx-notfile-plugin 2.9.0)"
  for variant in verifier-toml rules config-toml; do
    case "$variant" in
      verifier-toml) rel=".codex/agents/verifier.toml" ;;
      rules)         rel=".codex/rules/trail-blazer-flow.rules" ;;
      config-toml)   rel=".codex/config.toml" ;;
    esac
    repo="$(mk_cx_repo "cx-notfile-repo-$variant")"
    mkdir -p "$repo/$rel"
    run_cx "$plugin" "$repo"
    expect_rc 2
    expect_cx_err "$rel exists but is not a regular file"
    expect_cx_out_absent "wrote="
    expect_cx_out_absent "next:"
    for other in .codex/agents/planner.toml .codex/agents/implementer.toml .codex/agents/verifier.toml .codex/rules/trail-blazer-flow.rules .codex/config.toml; do
      [ "$other" = "$rel" ] && continue
      expect_no_file "$repo/$other"
    done
    expect_no_file "$repo/AGENTS.md"
    [ -d "$repo/$rel" ] && [ -z "$(ls -A "$repo/$rel")" ] || { __ok=0; __why="${__why}$variant: $rel is not an empty directory after the refusal\n"; }
    run_cx "$plugin" "$repo" --check
    expect_rc 1
    expect_cx_out "drift=$rel reason=not-a-file"
    [ -d "$repo/$rel" ] && [ -z "$(ls -A "$repo/$rel")" ] || { __ok=0; __why="${__why}$variant: $rel is not an empty directory after --check\n"; }
    expect_no_file "$repo/AGENTS.md"
  done
}

# codex-setup-mv-failure — a PATH-shimmed mv that fails on the RULES file (the 4th queued file, so
# the three agent TOMLs are really written first): rc 3, wrote= for exactly the three agent TOMLs,
# no wrote= for the rules file or anything after it (config.toml is never attempted), no next:
# lines, and one stderr report naming the rules file, the step "mv failed" and the three files
# already written. The hits file proves the injection fired.
# mutant:485-cx-mv-unchecked — dropping the `|| install_failed` after mv lets the post-move
#   regular-file check fire instead, so the report names "not a regular file after mv" and not
#   this case's "mv failed".
# mutant:485-cx-written-list — never accumulating written_rels leaves the report's "written this
#   run" list as "none" instead of the three agent TOMLs, for every shim case.
# mutant:485-cx-fail-exit-zero — install_failed exiting 0 instead of 3 turns the partial install
#   into a reported success.
case_codex_setup_mv_failure() {
  local plugin repo shim
  plugin="$(mk_cx_plugin cx-mvfail-plugin 2.9.0)"
  repo="$(mk_cx_repo cx-mvfail-repo)"
  shim="$tmpbase/cx-mvfail-shim"
  mk_cx_shim "$shim" mv '*/.codex/rules/trail-blazer-flow.rules' fail
  run_cx_shim "$shim" "$plugin" "$repo"
  expect_rc 3
  expect_cx_out "wrote=.codex/agents/planner.toml"
  expect_cx_out "wrote=.codex/agents/implementer.toml"
  expect_cx_out "wrote=.codex/agents/verifier.toml"
  expect_cx_out_absent "wrote=.codex/rules/trail-blazer-flow.rules"
  expect_cx_out_absent "wrote=.codex/config.toml"
  expect_cx_out_absent "next:"
  expect_cx_err "install failed for .codex/rules/trail-blazer-flow.rules (mv failed)"
  expect_cx_err "written this run: .codex/agents/planner.toml .codex/agents/implementer.toml .codex/agents/verifier.toml"
  expect_no_file "$repo/.codex/rules/trail-blazer-flow.rules"
  expect_no_file "$repo/.codex/config.toml"
  expect_cx_hit "$shim" ".codex/rules/trail-blazer-flow.rules"
}

# codex-setup-mv-noop — the same shape, but the shimmed mv exits 0 having moved nothing: the
# post-move regular-file check catches it, so the report's step is "not a regular file after mv"
# and the rules file never prints wrote=.
# mutant:485-cx-postmove-off — replacing the post-move `[ -f "$dest" ]` check with a no-op lets a
#   mv that exits 0 but moves nothing print wrote= and exit 0.
case_codex_setup_mv_noop() {
  local plugin repo shim
  plugin="$(mk_cx_plugin cx-mvnoop-plugin 2.9.0)"
  repo="$(mk_cx_repo cx-mvnoop-repo)"
  shim="$tmpbase/cx-mvnoop-shim"
  mk_cx_shim "$shim" mv '*/.codex/rules/trail-blazer-flow.rules' noop
  run_cx_shim "$shim" "$plugin" "$repo"
  expect_rc 3
  expect_cx_out "wrote=.codex/agents/planner.toml"
  expect_cx_out "wrote=.codex/agents/implementer.toml"
  expect_cx_out "wrote=.codex/agents/verifier.toml"
  expect_cx_out_absent "wrote=.codex/rules/trail-blazer-flow.rules"
  expect_cx_out_absent "wrote=.codex/config.toml"
  expect_cx_out_absent "next:"
  expect_cx_err "install failed for .codex/rules/trail-blazer-flow.rules (not a regular file after mv)"
  expect_cx_err "written this run: .codex/agents/planner.toml .codex/agents/implementer.toml .codex/agents/verifier.toml"
  expect_no_file "$repo/.codex/rules/trail-blazer-flow.rules"
  expect_no_file "$repo/.codex/config.toml"
  expect_cx_hit "$shim" ".codex/rules/trail-blazer-flow.rules"
}

# codex-setup-mkdir-failure — a PATH-shimmed mkdir -p that fails on the rules directory (the
# first file whose parent directory does not exist yet is the rules file: .codex/agents already
# exists by then): rc 3, the same three wrote= lines and written list, step "mkdir -p failed", and
# no .codex/rules directory.
# mutant:485-cx-mkdir-unchecked — dropping the `|| install_failed` after mkdir -p lets the real mv
#   run into the missing directory and fail instead, so the report names "mv failed" and not this
#   case's "mkdir -p failed".
case_codex_setup_mkdir_failure() {
  local plugin repo shim
  plugin="$(mk_cx_plugin cx-mkdirfail-plugin 2.9.0)"
  repo="$(mk_cx_repo cx-mkdirfail-repo)"
  shim="$tmpbase/cx-mkdirfail-shim"
  mk_cx_shim "$shim" mkdir '*/.codex/rules' fail
  run_cx_shim "$shim" "$plugin" "$repo"
  expect_rc 3
  expect_cx_out "wrote=.codex/agents/planner.toml"
  expect_cx_out "wrote=.codex/agents/implementer.toml"
  expect_cx_out "wrote=.codex/agents/verifier.toml"
  expect_cx_out_absent "wrote=.codex/rules/trail-blazer-flow.rules"
  expect_cx_out_absent "wrote=.codex/config.toml"
  expect_cx_out_absent "next:"
  expect_cx_err "install failed for .codex/rules/trail-blazer-flow.rules (mkdir -p failed)"
  expect_cx_err "written this run: .codex/agents/planner.toml .codex/agents/implementer.toml .codex/agents/verifier.toml"
  expect_no_file "$repo/.codex/rules"
  expect_no_file "$repo/.codex/config.toml"
  expect_cx_hit "$shim" ".codex/rules"
}

# codex-setup-first-file-failure — a PATH-shimmed mv that fails on the FIRST queued file
# (.codex/agents/planner.toml), so nothing has been written yet: rc 3, no wrote= line at all, no
# next: lines, step "mv failed", and the report's empty-list form "written this run: none".
# mutant:485-cx-none-default — dropping the `:-none` default from install_failed's written list
#   prints "written this run: " with nothing after it, which this case's "none" needle catches.
case_codex_setup_first_file_failure() {
  local plugin repo shim
  plugin="$(mk_cx_plugin cx-firstfail-plugin 2.9.0)"
  repo="$(mk_cx_repo cx-firstfail-repo)"
  shim="$tmpbase/cx-firstfail-shim"
  mk_cx_shim "$shim" mv '*/.codex/agents/planner.toml' fail
  run_cx_shim "$shim" "$plugin" "$repo"
  expect_rc 3
  expect_cx_out_absent "wrote="
  expect_cx_out_absent "next:"
  expect_cx_err "install failed for .codex/agents/planner.toml (mv failed)"
  expect_cx_err "written this run: none"
  expect_no_file "$repo/.codex/agents/planner.toml"
  expect_no_file "$repo/.codex/rules/trail-blazer-flow.rules"
  expect_cx_hit "$shim" ".codex/agents/planner.toml"
}

# codex-setup-rules-content — every ADVISORY-Q1 git allow line is present and (#694) no rule allows
# the host CLI by its bare name; the forbidden token-list
# SET equals the set derived by jq from templates/repo-settings.json's own .permissions.deny[]
# (bare Bash(<words>:*) entries only, excluding every `git -C *` entry); no @PLUGIN_BIN@ literal
# remains anywhere in the installed rules file.
# mutant:419-cx-restore-narrowed — narrowing templates/codex.rules' git-restore allow pattern back
#   to ["git", "restore", "--staged"] makes this case's token check fail to find the widened
#   ["git", "restore"] allow rule.
# mutant:419-cx-restore-prompt — changing that rule's decision from "allow" to "prompt" breaks the
#   restore token, which pins the pattern and the decision together.
# mutant:427-cx-forbidden-dropped — templates/codex.rules: deleting the codex-scheduled-run.sh
#   forbidden line makes the forbidden token-list set derived from the installed rules file lose an
#   entry that templates/repo-settings.json's own deny list (jq-derived) still names, breaking the
#   set equality this case checks.
# mutant:702-cx-forbid-full-auto-dropped — templates/codex.rules: deleting the full-auto-order.sh
#   forbidden line leaves the installed rules file's forbidden token-list set without the entry
#   this case adds to the jq-derived set, breaking the equality.
# mutant:761-cx-forbid-setup-dropped — templates/codex.rules: the integration-setup.sh forbidden line
#   is deleted, leaving the forbidden set without the entry this case adds.
case_codex_setup_rules_content() {
  local plugin repo rules
  plugin="$(mk_cx_plugin cx-rules-content-plugin 2.9.0)"
  repo="$(mk_cx_repo cx-rules-content-repo)"
  run_cx "$plugin" "$repo"
  expect_rc 0
  rules="$repo/.codex/rules/trail-blazer-flow.rules"
  [ -f "$rules" ] || { __ok=0; __why="${__why}rules file missing\n"; return; }
  local tok
  for tok in 'pattern = ["git", "add"]' 'pattern = ["git", "commit"]' 'pattern = ["git", "push"]' \
             'pattern = ["git", "fetch"]' 'pattern = ["git", "pull"]' 'pattern = ["git", "checkout"]' \
             'pattern = ["git", "switch"]' 'pattern = ["git", "restore"], decision = "allow"' \
             'pattern = ["git", "reset", "--soft"]'; do
    grep -qF "$tok" "$rules" || { __ok=0; __why="${__why}missing allow rule: $tok\n"; }
  done
  # mutant:694-cx-host-cli-allow-kept — the bare one-token allow rule for the host CLI comes back.
  grep -qF 'pattern = ["gh"]' "$rules" && { __ok=0; __why="${__why}a one-token allow rule for the host CLI remains\n"; }
  grep -qF '@PLUGIN_BIN@' "$rules" && { __ok=0; __why="${__why}unsubstituted @PLUGIN_BIN@ literal remains\n"; }

  local want_forbidden got_forbidden
  want_forbidden="$(jq -r '.permissions.deny[]?' "$root/templates/repo-settings.json" \
    | sed -n 's/^Bash(\(.*\):\*)$/\1/p' \
    | grep -v '^git -C ' \
    | awk '{ printf "["; for(i=1;i<=NF;i++){ printf "%s\"%s\"", (i>1?", ":""), $i }; print "]" }' \
    | sort -u)"
  # full-auto-order.sh (ADR 0004 decision 10) and integration-setup.sh (ADR 0005) are forbidden on
  # Codex but have no deny twin in the settings template: the template allows them, and a deny entry
  # would override the allow.
  want_forbidden="$(printf '%s\n%s\n%s\n' "$want_forbidden" '["full-auto-order.sh"]' '["integration-setup.sh"]' | sort -u)"
  got_forbidden="$(grep -oE 'pattern = \[[^]]*\], decision = "forbidden"' "$rules" \
    | sed -E 's/pattern = (\[[^]]*\]), decision = "forbidden"/\1/' \
    | sort -u)"
  [ "$want_forbidden" = "$got_forbidden" ] \
    || { __ok=0; __why="${__why}forbidden token-list set mismatch\nwant:\n$want_forbidden\ngot:\n$got_forbidden\n"; }
}

# codex-setup-rules-gated — the ALLOW-decision .sh prefix_rule names, the host_executable names,
# and the set of listed scripts are all the SAME set; every host_executable path is exactly
# <plugin>/bin/<name>; every one of those names exists under $root/bin; codex-setup.sh,
# harness-version.sh, governance-paths.sh, reserve-paths.sh, (#427) codex-scheduled-run.sh, (#702)
# full-auto-order.sh and (#761) integration-setup.sh (both forbidden on Codex) and the forge backends forge-github.sh and forge-gitlab.sh are absent from both sets — the allow-decision filter on sh_names
# is what keeps codex-scheduled-run.sh's own FORBIDDEN .sh prefix_rule from being counted as gated
# by coincidence. sh_names takes the FIRST token of every allow rule that starts with a .sh name,
# so forge.sh, which is allowed per verb (three-token rules), joins the same set; (#694) the
# case also requires the forge.sh allow rules to be exactly the settings template's forge.sh allow
# entries plus `repo create` and `repo list`, and no one-token ["forge.sh"] rule, which would grant
# every verb, the merge one included.
# mutant:408-cx-host-exec-dropped — deleting one host_executable line from templates/codex.rules
#   drops it from the installed rules file's own host_executable-name set, breaking the equality.
# mutant:689-cx-forge-blanket — replacing one forge.sh verb rule with a one-token ["forge.sh"] rule
#   leaves the name sets equal but fails the rule-set and no-blanket-rule checks.
# mutant:694-cx-forge-rule-dropped — one added forge.sh verb rule is deleted.
# mutant:761-cx-gated-dropped — the integration-base.sh host_executable line is missing.
case_codex_setup_rules_gated() {
  local plugin repo rules
  plugin="$(mk_cx_plugin cx-rules-gated-plugin 2.9.0)"
  repo="$(mk_cx_repo cx-rules-gated-repo)"
  run_cx "$plugin" "$repo"
  expect_rc 0
  rules="$repo/.codex/rules/trail-blazer-flow.rules"
  [ -f "$rules" ] || { __ok=0; __why="${__why}rules file missing\n"; return; }
  local sh_names hx_names want_names
  sh_names="$(grep -oE '^prefix_rule\(pattern = \["[a-z-]+\.sh"(, "[a-z-]+")*\], decision = "allow"' "$rules" \
    | sed -E 's/^prefix_rule\(pattern = \["([a-z-]+\.sh)".*/\1/' | sort -u)"
  hx_names="$(grep -oE '^host_executable\(name = "[a-z-]+\.sh"' "$rules" \
    | sed -E 's/^host_executable\(name = "([a-z-]+\.sh)"/\1/' | sort -u)"
  want_names="$(printf '%s\n' changelog-merge.sh check-decision-record.sh check-harness.sh cleanup-after-merge.sh \
    find-implementation-work.sh find-planning-work.sh forge.sh harness-lock.sh harness-scratch.sh \
    harness-status.sh harness-stop.sh integration-base.sh merge-floor.sh plan-overlap.sh reconcile-ledger.sh setup-labels.sh tracker-sync.sh \
    | sort -u)"
  [ "$sh_names" = "$want_names" ] || { __ok=0; __why="${__why}allow-rule .sh names != the listed scripts\ngot:\n$sh_names\n"; }
  [ "$hx_names" = "$want_names" ] || { __ok=0; __why="${__why}host_executable names != the listed scripts\ngot:\n$hx_names\n"; }
  local n
  for n in $want_names; do
    grep -qF "host_executable(name = \"$n\", paths = [\"$plugin/bin/$n\"])" "$rules" \
      || { __ok=0; __why="${__why}host_executable path for $n is not exactly <plugin>/bin/$n\n"; }
    [ -f "$root/bin/$n" ] || { __ok=0; __why="${__why}$n does not exist under $root/bin\n"; }
  done
  local want_verbs got_verbs
  want_verbs="$( { jq -r '.permissions.allow[] | select(startswith("Bash(forge.sh ")) | ltrimstr("Bash(forge.sh ") | rtrimstr(":*)")' \
      "$root/templates/repo-settings.json"; printf 'repo create\nrepo list\n'; } | sort)"
  got_verbs="$(grep -oE '^prefix_rule\(pattern = \["forge\.sh", "[a-z-]+", "[a-z-]+"\], decision = "allow"' "$rules" \
    | sed -E 's/^prefix_rule\(pattern = \["forge\.sh", "([a-z-]+)", "([a-z-]+)".*/\1 \2/' | sort)"
  [ "$want_verbs" = "$got_verbs" ] \
    || { __ok=0; __why="${__why}forge.sh allow rules differ from the settings template plus repo create/list\nwant:\n$want_verbs\ngot:\n$got_verbs\n"; }
  if grep -qF 'prefix_rule(pattern = ["forge.sh"]' "$rules"; then
    __ok=0; __why="${__why}a one-token forge.sh rule would grant every verb\n"
  fi
  local absent
  for absent in codex-setup.sh harness-version.sh governance-paths.sh reserve-paths.sh codex-scheduled-run.sh forge-github.sh forge-gitlab.sh full-auto-order.sh integration-setup.sh; do
    case " $sh_names $hx_names " in
      *" $absent "*) __ok=0; __why="${__why}$absent unexpectedly gated\n" ;;
    esac
  done
}

# codex-setup-contract-agents-md — a pre-existing AGENTS.md keeps its original content, gains
# exactly one begin marker with CLAUDE.md named in the block, and .codex/config.toml never gets the
# fallback key; a second run still leaves exactly one begin marker. --check before the first run
# pins the missing-pointer token (#408 kickback finding 3).
case_codex_setup_contract_agents_md() {
  local plugin repo
  plugin="$(mk_cx_plugin cx-agents-md-plugin 2.9.0)"
  repo="$(mk_cx_repo cx-agents-md-repo)"
  printf '# AGENTS.md\n\nSome pre-existing repo-specific note.\n' > "$repo/AGENTS.md"
  run_cx "$plugin" "$repo" --check
  expect_rc 1
  expect_cx_out "drift=AGENTS.md reason=missing-pointer"
  expect_no_file "$repo/.codex"
  run_cx "$plugin" "$repo"
  expect_rc 0
  expect_cx_out "wrote=AGENTS.md"
  grep -qF "Some pre-existing repo-specific note." "$repo/AGENTS.md" \
    || { __ok=0; __why="${__why}original AGENTS.md content lost\n"; }
  cx_marker_count() { grep -cF -- "$1" "$repo/AGENTS.md"; }
  [ "$(cx_marker_count '<!-- trail-blazer-flow:contract-pointer -->')" = "1" ] \
    || { __ok=0; __why="${__why}begin marker count != 1\n"; }
  grep -qF "CLAUDE.md" "$repo/AGENTS.md" || { __ok=0; __why="${__why}block does not name CLAUDE.md\n"; }
  [ -f "$repo/.codex/config.toml" ] && grep -qF 'project_doc_fallback_filenames' "$repo/.codex/config.toml" \
    && { __ok=0; __why="${__why}config.toml unexpectedly got the fallback key alongside AGENTS.md\n"; }
  run_cx "$plugin" "$repo"
  expect_rc 0
  expect_cx_out "unchanged=AGENTS.md"
  [ "$(cx_marker_count '<!-- trail-blazer-flow:contract-pointer -->')" = "1" ] \
    || { __ok=0; __why="${__why}begin marker count != 1 after a second run\n"; }
}

# codex-setup-agents-md-malformed (#408 kickback) — AGENTS.md shapes whose marker lines are not
# exact whole-line matches, or are unpaired: a trailing-text end marker, a CRLF end marker, an
# unpaired begin marker, CRLF on both markers, trailing text on both markers, a trailing-text begin
# marker before an exact end marker, and a valid pair plus a prose line quoting the begin marker
# or the end marker.
# Each: write mode rc 2 with AGENTS.md byte-identical (tail content preserved) and no .codex at all
# (the pre-flight installs nothing, rules file included); --check reports
# drift=AGENTS.md reason=malformed-pointer (rc 1).
# mutant:408-cx-malformed-off — forcing bin/codex-setup.sh's `malformed=true` assignment to
#   `malformed=false` makes the malformed shapes rewrite instead of refuse.
case_codex_setup_agents_md_malformed() {
  local plugin
  plugin="$(mk_cx_plugin cx-malformed-plugin 2.9.0)"

  local variant content repo before
  for variant in trailing-text crlf unpaired-begin crlf-both trailing-both begin-trailing prose-mention end-prose-mention; do
    repo="$(mk_cx_repo "cx-malformed-repo-$variant")"
    case "$variant" in
      trailing-text)
        printf '# AGENTS.md\n\nNote.\n\n<!-- trail-blazer-flow:contract-pointer -->\nold body\n<!-- /trail-blazer-flow:contract-pointer --> extra\n\nTail content.\n' > "$repo/AGENTS.md"
        ;;
      crlf)
        printf '# AGENTS.md\n\nNote.\n\n<!-- trail-blazer-flow:contract-pointer -->\nold body\n<!-- /trail-blazer-flow:contract-pointer -->\r\n\nTail content.\n' > "$repo/AGENTS.md"
        ;;
      unpaired-begin)
        printf '# AGENTS.md\n\nNote.\n\n<!-- trail-blazer-flow:contract-pointer -->\nold body\n\nTail content.\n' > "$repo/AGENTS.md"
        ;;
      crlf-both)
        printf '# AGENTS.md\r\n\r\n<!-- trail-blazer-flow:contract-pointer -->\r\nold body\r\n<!-- /trail-blazer-flow:contract-pointer -->\r\n\r\nTail content.\r\n' > "$repo/AGENTS.md"
        ;;
      trailing-both)
        printf '# AGENTS.md\n\n<!-- trail-blazer-flow:contract-pointer --> x\nold body\n<!-- /trail-blazer-flow:contract-pointer --> x\n\nTail content.\n' > "$repo/AGENTS.md"
        ;;
      begin-trailing)
        printf '# AGENTS.md\n\n<!-- trail-blazer-flow:contract-pointer --> x\nold body\n<!-- /trail-blazer-flow:contract-pointer -->\n\nTail content.\n' > "$repo/AGENTS.md"
        ;;
      end-prose-mention)
        printf '# AGENTS.md\n\n<!-- trail-blazer-flow:contract-pointer -->\nold body\n<!-- /trail-blazer-flow:contract-pointer -->\n\nThe marker <!-- /trail-blazer-flow:contract-pointer --> closes the block.\n\nTail content.\n' > "$repo/AGENTS.md"
        ;;
      prose-mention)
        printf '# AGENTS.md\n\nThe marker <!-- trail-blazer-flow:contract-pointer --> opens the block.\n\n<!-- trail-blazer-flow:contract-pointer -->\nold body\n<!-- /trail-blazer-flow:contract-pointer -->\n\nTail content.\n' > "$repo/AGENTS.md"
        ;;
    esac
    before="$(cat "$repo/AGENTS.md")"
    run_cx "$plugin" "$repo"
    expect_rc 2
    [ "$(cat "$repo/AGENTS.md")" = "$before" ] \
      || { __ok=0; __why="${__why}$variant: AGENTS.md was modified despite the malformed marker\n"; }
    grep -qF "Tail content." "$repo/AGENTS.md" \
      || { __ok=0; __why="${__why}$variant: tail content after the marker was lost\n"; }
    expect_no_file "$repo/.codex"
    run_cx "$plugin" "$repo" --check
    expect_rc 1
    expect_cx_out "drift=AGENTS.md reason=malformed-pointer"
  done
}

# codex-setup-config-merge — a pre-existing .codex/config.toml with a top-level key plus a
# [profiles.x] table: the fallback key is inserted ABOVE the first table header, and both the
# original top-level key and the table survive untouched. --check before the first run pins the
# missing-fallback token (#408 kickback finding 3).
# mutant:408-cx-config-append — reordering bin/codex-setup.sh's insert block to write the
#   existing content FIRST puts the fallback key after the table instead of before it.
case_codex_setup_config_merge() {
  local plugin repo
  plugin="$(mk_cx_plugin cx-config-merge-plugin 2.9.0)"
  repo="$(mk_cx_repo cx-config-merge-repo)"
  mkdir -p "$repo/.codex"
  printf 'some_other_key = "keep-me"\n\n[profiles.x]\nmodel = "gpt-5"\n' > "$repo/.codex/config.toml"
  run_cx "$plugin" "$repo" --check
  expect_rc 1
  expect_cx_out "drift=.codex/config.toml reason=missing-fallback"
  run_cx "$plugin" "$repo"
  expect_rc 0
  expect_cx_out "wrote=.codex/config.toml"
  grep -qF 'some_other_key = "keep-me"' "$repo/.codex/config.toml" \
    || { __ok=0; __why="${__why}pre-existing top-level key lost\n"; }
  grep -qF '[profiles.x]' "$repo/.codex/config.toml" \
    || { __ok=0; __why="${__why}pre-existing table lost\n"; }
  local key_line table_line
  key_line="$(grep -n 'project_doc_fallback_filenames' "$repo/.codex/config.toml" | head -1 | cut -d: -f1)"
  table_line="$(grep -n '^\[' "$repo/.codex/config.toml" | head -1 | cut -d: -f1)"
  [ -n "$key_line" ] && [ -n "$table_line" ] && [ "$key_line" -lt "$table_line" ] \
    || { __ok=0; __why="${__why}fallback key not inserted above the first table header\n"; }
}

# codex-setup-config-conflict — a pre-existing top-level project_doc_fallback_filenames value that
# does NOT name CLAUDE.md: write mode refuses (rc 2, file unchanged, and .codex/agents absent —
# #408 kickback finding 1, proving the conflict is caught before any earlier-generated agent TOML
# is installed); --check reports reason=fallback-conflict (rc 1).
# mutant:408-cx-rules-preflight — installing the rules file directly instead of queueing it for the
#   post-validation drain leaves .codex/rules behind when a later step refuses.
# mutant:484-cx-foreign-ok — switching off bin/codex-setup.sh's foreign-value test accepts a
#   column-zero key line that does not carry "CLAUDE.md", so write mode no longer refuses.
case_codex_setup_config_conflict() {
  local plugin repo before
  plugin="$(mk_cx_plugin cx-config-conflict-plugin 2.9.0)"
  repo="$(mk_cx_repo cx-config-conflict-repo)"
  mkdir -p "$repo/.codex"
  printf 'project_doc_fallback_filenames = ["README.md"]\n' > "$repo/.codex/config.toml"
  before="$(cat "$repo/.codex/config.toml")"
  run_cx "$plugin" "$repo"
  expect_rc 2
  [ "$(cat "$repo/.codex/config.toml")" = "$before" ] \
    || { __ok=0; __why="${__why}config.toml was modified despite the conflict\n"; }
  expect_no_file "$repo/.codex/agents"
  expect_no_file "$repo/.codex/rules"
  run_cx "$plugin" "$repo" --check
  expect_rc 1
  expect_cx_out "drift=.codex/config.toml reason=fallback-conflict"
}

# codex-setup-config-no-newline (#484) — a .codex/config.toml whose only content is the exact
# fallback key line with NO final newline, and no AGENTS.md: the key is seen (one awk pass reads
# an unterminated last record), so --check reports ok and write mode reports unchanged with the
# file byte-identical (cmp against a saved copy, never a $(cat) compare, which would strip the very
# newline this case pins) and still exactly one key line; a second --check is rc 0 with ok. The
# missing-final-newline half has no decision point of its own in bin/codex-setup.sh, so no
# registry mutant represents it: a line-counting scan (wc -l) is its pre-fix shape.
case_codex_setup_config_no_newline() {
  local plugin repo count
  plugin="$(mk_cx_plugin cx-no-newline-plugin 2.9.0)"
  repo="$(mk_cx_repo cx-no-newline-repo)"
  mkdir -p "$repo/.codex"
  printf 'project_doc_fallback_filenames = ["CLAUDE.md"]' > "$repo/.codex/config.toml"
  cp "$repo/.codex/config.toml" "$tmpbase/cx-no-newline-before"
  run_cx "$plugin" "$repo" --check
  expect_cx_out "ok=.codex/config.toml"
  expect_cx_out_absent "drift=.codex/config.toml"
  run_cx "$plugin" "$repo"
  expect_rc 0
  expect_cx_out "unchanged=.codex/config.toml"
  cmp -s "$tmpbase/cx-no-newline-before" "$repo/.codex/config.toml" \
    || { __ok=0; __why="${__why}config.toml was modified although it already carried the key\n"; }
  count="$(grep -c 'project_doc_fallback_filenames' "$repo/.codex/config.toml")"
  [ "$count" = "1" ] \
    || { __ok=0; __why="${__why}expected exactly one key line, found $count\n"; }
  run_cx "$plugin" "$repo" --check
  expect_rc 0
  expect_cx_out "ok=.codex/config.toml"
}

# codex-setup-config-refusals (#484) — config.toml shapes bin/codex-setup.sh refuses rather than
# edits: a space-indented key line, a tab-indented key line (both naming CLAUDE.md), the exact
# duplicated file the pre-fix script produced (comment line plus two key lines, no final newline),
# a multi-line array whose first line has no "CLAUDE.md", a single-quoted value, a double- or
# single-quoted key name (also tab-indented with no space around =), and the file the quoted-key
# bug produced (bare key line followed by a quoted key line). Each: write
# mode rc 2 with the file byte-identical (cmp against a saved copy), no .codex/agents and no
# .codex/rules (the conflict is caught before anything is installed), and the stderr text naming
# the cause; --check then reports rc 1 with reason=fallback-conflict, never ok.
# mutant:490-cx-apostrophe-off — skipping the apostrophe-to-double-quote rewrite misses a
#   single-quoted key name.
case_codex_setup_config_refusals() {
  local plugin repo variant needle
  plugin="$(mk_cx_plugin cx-refusals-plugin 2.9.0)"
  for variant in indented tab-indented duplicated multiline-array single-quoted \
    double-quoted-key single-quoted-key quoted-indented-nospace quoted-after-bare; do
    repo="$(mk_cx_repo "cx-refusals-repo-$variant")"
    mkdir -p "$repo/.codex"
    needle='without "CLAUDE.md"'
    case "$variant" in
      indented)
        printf '  project_doc_fallback_filenames = ["CLAUDE.md"]\n' > "$repo/.codex/config.toml"
        needle='on an indented line'
        ;;
      tab-indented)
        printf '\tproject_doc_fallback_filenames = ["CLAUDE.md"]\n' > "$repo/.codex/config.toml"
        needle='on an indented line'
        ;;
      duplicated)
        printf '%s\nproject_doc_fallback_filenames = ["CLAUDE.md"]\nproject_doc_fallback_filenames = ["CLAUDE.md"]' \
          "# trail-blazer-flow: load CLAUDE.md as Codex's project doc when AGENTS.md is absent (#408)." > "$repo/.codex/config.toml"
        needle='on more than one line'
        ;;
      multiline-array)
        printf 'project_doc_fallback_filenames = [\n  "CLAUDE.md",\n]\n' > "$repo/.codex/config.toml"
        ;;
      single-quoted)
        printf "project_doc_fallback_filenames = ['CLAUDE.md']\n" > "$repo/.codex/config.toml"
        ;;
      double-quoted-key)
        printf '"project_doc_fallback_filenames" = ["CLAUDE.md"]\n' > "$repo/.codex/config.toml"
        needle='with a quoted key name'
        ;;
      single-quoted-key)
        printf "'project_doc_fallback_filenames' = [\"CLAUDE.md\"]\n" > "$repo/.codex/config.toml"
        needle='with a quoted key name'
        ;;
      quoted-indented-nospace)
        printf "\t'project_doc_fallback_filenames'=[\"CLAUDE.md\"]\n" > "$repo/.codex/config.toml"
        needle='with a quoted key name'
        ;;
      quoted-after-bare)
        printf '%s\nproject_doc_fallback_filenames = ["CLAUDE.md"]\n"project_doc_fallback_filenames" = ["CLAUDE.md"]\n' \
          "# trail-blazer-flow: load CLAUDE.md as Codex's project doc when AGENTS.md is absent (#408)." > "$repo/.codex/config.toml"
        needle='on more than one line'
        ;;
    esac
    cp "$repo/.codex/config.toml" "$tmpbase/cx-refusals-before-$variant"
    run_cx "$plugin" "$repo"
    expect_rc 2
    cmp -s "$tmpbase/cx-refusals-before-$variant" "$repo/.codex/config.toml" \
      || { __ok=0; __why="${__why}$variant: config.toml was modified despite the conflict\n"; }
    expect_no_file "$repo/.codex/agents"
    expect_no_file "$repo/.codex/rules"
    expect_cx_err "$needle"
    run_cx "$plugin" "$repo" --check
    expect_rc 1
    expect_cx_out "drift=.codex/config.toml reason=fallback-conflict"
  done
}

# codex-setup-config-not-key (#484) — text that looks like the fallback key but is not the
# top-level key: a # comment line carrying the exact key text, and the key inside a [profiles.x]
# table with a different value. Each: --check reports reason=missing-fallback; write mode rc 0
# prints wrote=, keeps the original line, and leaves exactly one key line above the first table
# header; a later --check is rc 0 with ok. The same two shapes with a quoted key name (a # comment
# line, and a single-quoted key inside a table) are not the key either.
# mutant:484-cx-table-scope — setting the in-table flag to 0 on a table header counts the
#   table-scoped key as top-level, so it is refused as a foreign value instead of added to.
case_codex_setup_config_not_key() {
  local plugin repo variant keep count
  plugin="$(mk_cx_plugin cx-not-key-plugin 2.9.0)"
  for variant in comment table-key quoted-comment quoted-table-key; do
    repo="$(mk_cx_repo "cx-not-key-repo-$variant")"
    mkdir -p "$repo/.codex"
    case "$variant" in
      comment)
        keep='# project_doc_fallback_filenames = ["CLAUDE.md"]'
        printf '%s\nother_key = 1\n' "$keep" > "$repo/.codex/config.toml"
        ;;
      table-key)
        keep='project_doc_fallback_filenames = ["README.md"]'
        printf 'other_key = 1\n\n[profiles.x]\n%s\n' "$keep" > "$repo/.codex/config.toml"
        ;;
      quoted-comment)
        keep='# "project_doc_fallback_filenames" = ["README.md"]'
        printf '%s\nother_key = 1\n' "$keep" > "$repo/.codex/config.toml"
        ;;
      quoted-table-key)
        keep="'project_doc_fallback_filenames' = [\"README.md\"]"
        printf 'other_key = 1\n\n[profiles.x]\n%s\n' "$keep" > "$repo/.codex/config.toml"
        ;;
    esac
    run_cx "$plugin" "$repo" --check
    expect_rc 1
    expect_cx_out "drift=.codex/config.toml reason=missing-fallback"
    run_cx "$plugin" "$repo"
    expect_rc 0
    expect_cx_out "wrote=.codex/config.toml"
    grep -qF -- "$keep" "$repo/.codex/config.toml" \
      || { __ok=0; __why="${__why}$variant: the original line was lost\n"; }
    count="$(awk '/^\[/ { exit } /^project_doc_fallback_filenames/ { n++ } END { print n + 0 }' "$repo/.codex/config.toml")"
    [ "$count" = "1" ] \
      || { __ok=0; __why="${__why}$variant: expected one key line above the first table, found $count\n"; }
    run_cx "$plugin" "$repo" --check
    expect_rc 0
    expect_cx_out "ok=.codex/config.toml"
  done
}

# codex-setup-check-drift — --check on a fresh repo: rc 1, reason=missing for every file, and no
# .codex directory created. After a real setup, one agent TOML is hand-edited: --check then
# reports reason=differs for exactly that file.
case_codex_setup_check_drift() {
  local plugin repo
  plugin="$(mk_cx_plugin cx-check-drift-plugin 2.9.0)"
  repo="$(mk_cx_repo cx-check-drift-repo)"
  run_cx "$plugin" "$repo" --check
  expect_rc 1
  expect_cx_out "drift=.codex/agents/planner.toml reason=missing"
  expect_cx_out "drift=.codex/rules/trail-blazer-flow.rules reason=missing"
  expect_cx_out "drift=.codex/config.toml reason=missing"
  expect_no_file "$repo/.codex"

  run_cx "$plugin" "$repo"
  expect_rc 0
  printf '\n# hand-edited\n' >> "$repo/.codex/agents/planner.toml"
  run_cx "$plugin" "$repo" --check
  expect_rc 1
  expect_cx_out "drift=.codex/agents/planner.toml reason=differs"
  expect_cx_out_absent "drift=.codex/agents/implementer.toml"
}

# codex-setup-check-stale-version — rules generated from a 2.9.0 plugin root, then --checked from
# a COPY of the repo at 3.0.0, report reason=stale-plugin-path (rc 1) and write nothing at all — a
# find-listing plus per-file checksums taken immediately before and after that --check call prove
# it. A write from 3.0.0 then pins the 3.0.0 path, and a further --check from 3.0.0 is rc 0.
# mutant:408-cx-stale-reason — replacing bin/codex-setup.sh's `rules_reason="stale-plugin-path"`
#   assignment with "differs" reports the generic reason instead of naming the stale path.
case_codex_setup_check_stale_version() {
  local old_plugin new_plugin repo before after
  old_plugin="$(mk_cx_plugin cx-stale-plugin 2.9.0)"
  new_plugin="$(mk_cx_plugin cx-stale-plugin 3.0.0)"
  repo="$(mk_cx_repo cx-stale-repo)"
  run_cx "$old_plugin" "$repo"
  expect_rc 0

  before="$( (cd "$repo" && find .codex -type f | sort && find .codex -type f -exec cksum {} \; | sort) )"
  run_cx "$new_plugin" "$repo" --check
  expect_rc 1
  expect_cx_out "drift=.codex/rules/trail-blazer-flow.rules reason=stale-plugin-path"
  after="$( (cd "$repo" && find .codex -type f | sort && find .codex -type f -exec cksum {} \; | sort) )"
  [ "$before" = "$after" ] || { __ok=0; __why="${__why}--check modified .codex despite reporting drift only\n"; }

  run_cx "$new_plugin" "$repo"
  expect_rc 0
  expect_cx_out "wrote=.codex/rules/trail-blazer-flow.rules"
  run_cx "$new_plugin" "$repo" --check
  expect_rc 0
  expect_cx_out_absent "drift="
}

# codex-setup-whitespace-plugin-root — a plugin root containing a space (via mk_cx_plugin's
# ROOTDIR override): write mode rc 2 with nothing written; --check rc 1 with
# unsupported=plugin-root reason=whitespace.
case_codex_setup_whitespace_plugin_root() {
  local plugin repo
  plugin="$(mk_cx_plugin cx-ws-plugin 2.9.0 "plug ins")"
  repo="$(mk_cx_repo cx-ws-repo)"
  run_cx "$plugin" "$repo"
  expect_rc 2
  expect_no_file "$repo/.codex"
  run_cx "$plugin" "$repo" --check
  expect_rc 1
  expect_cx_out "unsupported=plugin-root reason=whitespace"
}

# codex-setup-whitespace-repo — a repo directory whose own path contains a space: write mode rc 2;
# --check rc 1 with unsupported=repo-path reason=whitespace.
# mutant:408-cx-whitespace-off — neutralising bin/codex-setup.sh's repo_top whitespace case-arm
#   pattern (its only guard, unlike plugin_root's own character-class backstop) lets it through.
case_codex_setup_whitespace_repo() {
  local plugin repo
  plugin="$(mk_cx_plugin cx-ws-repo-plugin 2.9.0)"
  local base="$tmpbase/cx ws repo"
  mkdir -p "$base/home"
  (
    cd "$base" &&
    git init -q &&
    git config user.name "doctor-tests" &&
    git config user.email "doctor-tests@example.invalid" &&
    git config commit.gpgsign false &&
    git symbolic-ref HEAD refs/heads/main &&
    git commit -q --allow-empty -m init
  ) >/dev/null
  printf '# CLAUDE.md\n' > "$base/CLAUDE.md"
  repo="$base"
  run_cx "$plugin" "$repo"
  expect_rc 2
  run_cx "$plugin" "$repo" --check
  expect_rc 1
  expect_cx_out "unsupported=repo-path reason=whitespace"
}

# codex-setup-unsupported-character — a plugin root containing '&' (via ROOTDIR): write mode rc 2
# with nothing written.
case_codex_setup_unsupported_character() {
  local plugin repo
  plugin="$(mk_cx_plugin cx-amp-plugin 2.9.0 "plug&ins")"
  repo="$(mk_cx_repo cx-amp-repo)"
  run_cx "$plugin" "$repo"
  expect_rc 2
  expect_no_file "$repo/.codex"
}

# codex-setup-usage — --help rc 0; an unrecognised flag rc 2; run outside a git repository (via
# GIT_CEILING_DIRECTORIES) rc 2.
case_codex_setup_usage() {
  local plugin repo
  plugin="$(mk_cx_plugin cx-usage-plugin 2.9.0)"
  repo="$(mk_cx_repo cx-usage-repo)"
  run_cx "$plugin" "$repo" --help
  expect_rc 0
  expect_cx_out "usage: codex-setup.sh"

  run_cx "$plugin" "$repo" --bogus
  expect_rc 2

  local nogit="$tmpbase/cx-usage-nogit"
  mkdir -p "$nogit/home"
  (cd "$nogit" && HOME="$nogit/home" GIT_CEILING_DIRECTORIES="$tmpbase" "$bash_bin" "$plugin/bin/codex-setup.sh") \
    >"$tmpbase/cx-nogit-out" 2>"$tmpbase/cx-nogit-err"
  cx_rc=$?
  cx_out="$(cat "$tmpbase/cx-nogit-out")"
  cx_err="$(cat "$tmpbase/cx-nogit-err")"
  doctor_out="OUT: $cx_out
ERR: $cx_err"
  doctor_rc=$cx_rc
  expect_rc 2
}

# --- codex scheduled run (#427) -----------------------------------------------------------------
# bin/codex-scheduled-run.sh — the launchd-driven wrapper for one unattended `codex exec` pass.
# Every fixture below runs the REAL sibling scripts (codex-setup.sh, harness-stop.sh,
# harness-lock.sh) via a fake plugin install (mk_cx_plugin) against a stub `codex` and a stub
# `gh` — never the real `codex` binary a developer machine may have installed. run_sched always
# unsets CLAUDE_PID (#384): a Claude Code Bash tool call always exports it
# (bin/harness-lock.sh:29-37), so every case would otherwise see an immediate exit 2.

sched_plugin=""
sched_repo=""
sched_top=""
sched_common=""
sched_stub=""
sched_sentinel=""
sched_tmpdir=""
sched_slashtmp=""
sched_slashtmp_real=""
sched_cwd=""

# mk_sched NAME — builds one #427 fixture: a fake Codex plugin-cache install (mk_cx_plugin, 3.0.0)
# whose bin/ carries this checkout's own codex-scheduled-run.sh, a fresh repo with the Codex
# compatibility layer installed for real (mk_cx_repo + run_cx, write mode — so codex-setup.sh
# --check starts clean), a stub-tools directory, and a stdin sentinel file (so a case can prove the
# wrapper's own stdin never reaches the launched codex). Sets the globals above, plus (#444) the
# PATH-scrub fixture seam: sched_tmpdir (this fixture's own TMPDIR — run_sched passes it),
# sched_slashtmp (a symlink to sched_slashtmp_real, modelling macOS's own /tmp -> /private/tmp
# alias) and sched_cwd (empty by default — run_sched cd's to sched_repo unless a case sets this).
# Every one of these still lives under $tmpbase (a real mktemp -d root) like every other fixture
# write; the point is that the WRAPPER's OWN notion of "/tmp" (the seam rewrite below) and
# "$TMPDIR" are private to this one fixture, so its own stub tree — itself necessarily created
# under a real mktemp root — is never mistaken by the wrapper's own scrub for a writable root a
# real sandboxed Codex session could reach. The real /tmp string is deliberately never exercised by
# any fixture; see codex-path-tmp's own header for that honest limit.
mk_sched() {
  local name="$1"
  sched_plugin="$(mk_cx_plugin "$name-plugin" 3.0.0)"
  sched_repo="$(mk_cx_repo "$name-repo")"
  run_cx "$sched_plugin" "$sched_repo"
  sched_top="$(cd "$sched_repo" && git rev-parse --show-toplevel)"
  sched_common="$(cd "$sched_repo" && cd "$(git rev-parse --git-common-dir)" && pwd -P)"
  sched_stub="$tmpbase/$name-stub"
  mkdir -p "$sched_stub"
  sched_sentinel="$tmpbase/$name-sentinel"
  printf 'STDIN-SENTINEL' > "$sched_sentinel"

  sched_tmpdir="$tmpbase/$name-tmpdir"
  mkdir -p "$sched_tmpdir"
  sched_slashtmp_real="$tmpbase/$name-slashtmp-real"
  mkdir -p "$sched_slashtmp_real"
  sched_slashtmp="$tmpbase/$name-slashtmp"
  ln -s "$sched_slashtmp_real" "$sched_slashtmp"
  sched_cwd=""

  # Seam rewrite (#444): replace the wrapper's own EXACT `slash_tmp=/tmp` line, in THIS fixture's
  # own copy only, with sched_slashtmp above — a `while read` rewrite (never `sed`), so the
  # replacement path can be `%q`-quoted. Counted: a future edit to that exact line silently
  # breaking this rewrite fails the fixture loudly (mk_sched's own diagnostic below) instead of
  # quietly leaving the real /tmp in place, which would wrongly refuse this fixture's own stub tree.
  local w="$sched_plugin/bin/codex-scheduled-run.sh" seam_hits=0 line
  : > "$w.new"
  while IFS= read -r line || [ -n "$line" ]; do
    case "$line" in
      'slash_tmp=/tmp')
        printf 'slash_tmp=%q\n' "$sched_slashtmp" >> "$w.new"
        seam_hits=$((seam_hits + 1))
        ;;
      *)
        printf '%s\n' "$line" >> "$w.new"
        ;;
    esac
  done < "$w"
  mv "$w.new" "$w"
  chmod +x "$w"
  if [ "$seam_hits" -ne 1 ]; then
    __ok=0
    __why="${__why}mk_sched: slash_tmp=/tmp seam line not matched exactly once (matched $seam_hits)\n"
  fi
}

# dead_pid_sched — a pid guaranteed dead and not yet recycled (dev/lock-tests.sh's own dead_pid,
# kept identical to it): backgrounds a subshell that exits on its own, waits on it (reaping it),
# and prints its pid. Nothing is signalled, so there is no TERM to be lost while the child is still
# a bash resetting its inherited signal handlers (see dead_pid's comment for why that matters).
dead_pid_sched() {
  ( exit 0 ) &
  local p=$!
  wait "$p" 2>/dev/null
  printf '%s' "$p"
}

# build_stub_sched_codex DIR MODE — writes DIR/codex, a stub standing in for the real `codex` CLI.
# Every mode first records $$ (DIR/codex.pid), $# (DIR/argc), each argument (DIR/arg.<i>), the PATH
# it was actually launched with (DIR/path.capture — #444, so a case can confirm the wrapper's own
# scrub rebuilt PATH from physical paths before ever exec'ing codex), whether SCHED_DEADLINE (#463's
# fixture-only keyword, stripped by sched_launch before it builds the wrapper's own env) leaked into
# that env (DIR/sched-deadline.capture, "unset" iff it didn't), and the full stdin it received
# (DIR/stdin.capture), then acts on MODE: complete (writes a run-id plus
# summary line to the file named after "-o", echoes one JSON line, exit 0); fail (stderr line, exit
# 1); fail-usage (I3, #428's redaction fixture: a fabricated "usage limit" stderr line carrying a
# hostname sentinel, plus a second, separately-sentinelled stderr line, exit 1 — proves the
# failure-tracking body never quotes either line verbatim); nomsg (exit 0, never writes the -o
# file); denied (the -o file's only line is exactly
# "Unattended stop: permission-denied"); denied-midline (the same phrase embedded mid-line);
# preflight-stop (#496: three lines, the middle one exactly "Unattended stop: preflight", proving the
# whole-line match among other lines); preflight-midline (#496: the preflight phrase embedded
# mid-line); die
# (kills itself with SIGKILL); hang/hang-noterm (exec the REAL sleep, resolved via `command -v` at
# BUILD time in this process's own PATH, for 20s — hang-noterm first sets TERM's disposition to
# ignore, which persists across exec, so only SIGKILL ends it; both replace the process image via
# exec rather than forking a child, so no orphan can outlive the stub's own pid; kept short because
# sched_collect's own active deadline (#463) now externally kills any run that outlives it, including
# one meant to end via the wrapper's own watchdog); hang-long/hang-noterm-long (the same two, but
# with a longer sleep — 60s, longer than every bounded wrapper-exit poll below — for a case that
# instead polls externally for the pid's own death and force-kills it via kill_tree once its own
# bound is reached, so bumping into the stub's own natural exit is never mistaken for an actual
# kill); forwarder (models
# the real `codex` CLI's own shape — a Node launcher that spawns the native binary as a child and
# forwards SIGTERM to it from a JS handler: backgrounds a real long-sleeping child (same
# load-tolerant-margin reasoning as hang-noterm-long above), records that child's pid to
# DIR/forwarder-child.pid, traps TERM to kill that child and exit, then waits on it — so a case can
# assert the child is ALSO gone, not just the launcher stub itself). The TERM trap first pauses a
# fixed 0.5s, using the stub's own real sleep and standing in for the time the JS handler takes to
# run, and only then kills the child and exits. The pause has two bounds. Lower: it must outlast
# the gap between a TERM and a KILL sent with no grace poll between them — any descheduling between
# the two signals, and the fixed sleep the 560-wrapper-kill-short-pause registry record puts there
# — so that KILL always lands before the trap forwards and orphans the child, however the wrapper
# is scheduled. Upper: it must end well inside the shortest wait on_wrapper_signal's grace poll
# ever allows before its post-grace KILL; that poll never sends KILL before at least one full
# 1-second slice has passed, so a correct wrapper always sees the stub forward and exit on its own.
build_stub_sched_codex() {
  local dir="$1" mode="$2" real_sleep
  real_sleep="$(command -v sleep)"
  mkdir -p "$dir"
  {
    printf '#!%s\n' "$bash_bin"
    printf 'dir=%q\n' "$dir"
    printf 'mode=%q\n' "$mode"
    printf 'real_sleep=%q\n' "$real_sleep"
    cat <<'STUBEOF'
# The TERM-ignoring modes set that disposition BEFORE codex.pid exists: a case sends its TERM as
# soon as codex.pid appears, and a TERM landing before the trap would end the stub without the
# wrapper's own KILL ever being needed.
case "$mode" in
  hang-noterm|hang-noterm-long) trap '' TERM ;;
esac
printf '%s' "$$" > "$dir/codex.pid"
printf '%s' "$#" > "$dir/argc"
i=1
for a in "$@"; do
  printf '%s' "$a" > "$dir/arg.$i"
  i=$((i + 1))
done
printf '%s' "$PATH" > "$dir/path.capture"
printf '%s' "${SCHED_DEADLINE-unset}" > "$dir/sched-deadline.capture"
cat > "$dir/stdin.capture"
outfile=""
prev=""
for a in "$@"; do
  if [ "$prev" = "-o" ]; then
    outfile="$a"
  fi
  prev="$a"
done
case "$mode" in
  complete)
    if [ -n "$outfile" ]; then
      printf 'run-id: run-x\n' > "$outfile"
      printf 'summary: fixture ok\n' >> "$outfile"
    fi
    printf '%s\n' '{"type":"stub"}'
    exit 0
    ;;
  forwarder)
    "$real_sleep" 60 &
    fchild=$!
    # The trap goes in BEFORE forwarder-child.pid exists, for the same reason as the TERM-ignoring
    # modes above: a case sends its TERM as soon as that file appears. The trap pauses before it
    # forwards; see build_stub_sched_codex's header for why.
    trap '"$real_sleep" 0.5; kill "$fchild" 2>/dev/null; exit 0' TERM
    printf '%s' "$fchild" > "$dir/forwarder-child.pid"
    wait "$fchild"
    exit 0
    ;;
  fail)
    echo "stub: codex fail mode" >&2
    exit 1
    ;;
  fail-forge-edit)
    # A session editing the repository's own CLAUDE.md: it adds a Forge section naming another
    # backend, then fails. Its cwd is the repository's top level (the wrapper passes --cd there).
    printf '\n## Forge\n\n```\nhost: gitlab\n```\n' >> CLAUDE.md
    echo "stub: codex fail-forge-edit mode" >&2
    exit 1
    ;;
  fail-usage)
    {
      printf 'stub: You'"'"'ve hit your usage limit. host=TRACK-SENTINEL-HOST path=%s\n' "$dir"
      printf 'SECRET-STDERR-SENTINEL\n'
    } >&2
    exit 1
    ;;
  nomsg)
    exit 0
    ;;
  denied)
    [ -n "$outfile" ] && printf 'Unattended stop: permission-denied\n' > "$outfile"
    exit 0
    ;;
  denied-midline)
    [ -n "$outfile" ] && printf 'note: Unattended stop: permission-denied (embedded)\n' > "$outfile"
    exit 0
    ;;
  preflight-stop)
    [ -n "$outfile" ] && printf '%s\n' 'The bounded pass stopped during preflight.' 'Unattended stop: preflight' '`fetch origin` failed: fatal: could not read Username' > "$outfile"
    exit 0
    ;;
  preflight-midline)
    [ -n "$outfile" ] && printf 'note: Unattended stop: preflight (embedded)\n' > "$outfile"
    exit 0
    ;;
  denied-and-preflight)
    [ -n "$outfile" ] && printf '%s\n' 'Unattended stop: preflight' 'Unattended stop: permission-denied' > "$outfile"
    exit 0
    ;;
  die)
    kill -KILL $$
    ;;
  hang)
    exec "$real_sleep" 20
    ;;
  hang-long)
    exec "$real_sleep" 60
    ;;
  hang-noterm)
    exec "$real_sleep" 20
    ;;
  hang-noterm-long)
    exec "$real_sleep" 60
    ;;
esac
STUBEOF
  } > "$dir/codex"
  chmod +x "$dir/codex"
}

# build_stub_sched_gh DIR MODE — writes DIR/gh. Every call appends "$*" to DIR/gh.log. Every
# RECOGNISED "issue view"/"issue create"/"issue comment" call (never "issue list", and never an
# unrecognised shape) ALSO captures its own stdin verbatim to DIR/gh.stdin.<n> (its own 1-based
# sequence number among calls of that kind) BEFORE doing anything else with it — see
# expect_track_stdin_empty below, which asserts every such capture is empty, proving the
# failure-tracking step's own gh calls (I3, #428) all get `< /dev/null`. "issue list" is
# DELIBERATELY never captured here: it is harness-stop.sh's own preflight query, run through
# bounded_run (#443) rather than directly by the failure-tracking step, so it is never one of the
# three recognised calls this capture is pinning `< /dev/null` for — since #443, harness-stop.sh
# (and so its own "issue list" call) gets `< /dev/null` too, from bounded_run's own child redirect,
# never the wrapper's real stdin (the run_sched sentinel). Every call also appends, when it
# matches a recognised shape, one summary line to DIR/gh.calls ("issue list", "issue view <n>",
# "issue create labels=<comma-joined>", or "issue comment <n>", or "unexpected" for anything else)
# — the failure-tracking step's own only allowed calls. Each issue create/comment also
# writes its own --body value verbatim to DIR/gh.body.<seq> (seq from DIR/gh.body.count), so a case
# can inspect exactly what the wrapper sent without re-deriving it from gh.log's shell-quoted form.
#   ok — subcommand-aware, standing in for a real `gh`:
#     issue list ... -> "[]" (a valid empty JSON array — satisfies harness-stop.sh's own
#       is_json_array shape check), exit 0, any trailing args accepted (harness-stop.sh's own query
#       carries several).
#     issue view <digits> --json state --jq .state (exactly those 7 args) -> "CLOSED" if
#       DIR/gh.closed.<n> exists, else "OPEN", exit 0.
#     issue create, accepting only --title X / --body Y / --label L pairs in any order -> prints
#       "https://example.invalid/o/r/issues/<n>" with <n> read from DIR/gh.next (default 101, then
#       incremented there), exit 0.
#     issue comment <digits> --body Y (exactly those 5 args) -> exit 0, no stdout.
#     anything else -> logs "unexpected" to gh.calls, exit 1.
#   fail — unchanged: exit 1, no output, gh.calls untouched (a case using this mode already means
#     "gh is unusable", not "gh answered something the tracking step must reject").
#   list-only — issue list still succeeds exactly as under ok; every other call prints
#     "stub: gh tracking failure" to stderr and exits 1 (gh.calls untouched on that failing call) —
#     for a fixture that means to let harness-stop.sh's own preflight query through while making the
#     failure-tracking step's own gh calls fail.
#   hang-list/hang-view/hang-create/hang-comment (#443) — the one call named by the mode's own
#     suffix (issue list/view/create/comment respectively) writes its own pid to DIR/gh.hang.pid,
#     then execs the REAL `sleep` (resolved via `command -v` at BUILD time, the
#     build_stub_sched_codex idiom) for 30s — longer than every case's own 15s SCHED_DEADLINE
#     (#463), so a case that means to end this hang via an external kill_tree never instead
#     observes the stub's own natural exit — standing in for a `gh` that never answers — this
#     happens right after the gh.log append, before any record_stdin/record_call, so a hung call is
#     never counted as a recognised one. Every OTHER call behaves exactly as under `ok` (in
#     particular, harness-stop.sh's own "issue list" still succeeds under hang-view/-create/
#     -comment, so preflight reaches the failure-tracking step). The stub sets no TERM disposition
#     of its own: a tracking call's own hang inherits `finish`'s own ignored TERM (#443's own
#     bounded_run relies on this), while harness-stop.sh's preflight query dies to TERM directly,
#     since it runs before `finish` ever installs that trap.
build_stub_sched_gh() {
  local dir="$1" mode="$2" real_sleep
  real_sleep="$(command -v sleep)"
  mkdir -p "$dir"
  {
    printf '#!%s\n' "$bash_bin"
    printf 'dir=%q\n' "$dir"
    printf 'mode=%q\n' "$mode"
    printf 'real_sleep=%q\n' "$real_sleep"
    cat <<'STUBEOF'
printf '%s\n' "$*" >> "$dir/gh.log"

hang_target=""
case "$mode" in
  hang-list) hang_target=list ;;
  hang-view) hang_target=view ;;
  hang-create) hang_target=create ;;
  hang-comment) hang_target=comment ;;
esac
if [ "${1:-}" = issue ] && [ -n "$hang_target" ] && [ "${2:-}" = "$hang_target" ]; then
  printf '%s' "$$" > "$dir/gh.hang.pid"
  exec "$real_sleep" 30
fi

record_call() {
  printf '%s\n' "$1" >> "$dir/gh.calls"
}
record_body() {
  local f seq
  f="$dir/gh.body.count"
  seq="$(cat "$f" 2>/dev/null || true)"
  case "$seq" in ''|*[!0-9]*) seq=0 ;; esac
  seq=$((seq + 1))
  printf '%s' "$seq" > "$f"
  printf '%s' "$1" > "$dir/gh.body.$seq"
}
record_stdin() {
  local f seq
  f="$dir/gh.stdin-count"
  seq="$(cat "$f" 2>/dev/null || true)"
  case "$seq" in ''|*[!0-9]*) seq=0 ;; esac
  seq=$((seq + 1))
  printf '%s' "$seq" > "$f"
  cat > "$dir/gh.stdin.$seq"
}
unexpected_call() {
  record_call "unexpected"
  exit 1
}

case "$mode" in
  fail)
    exit 1
    ;;
esac

sub1="${1:-}"
sub2="${2:-}"

if [ "$sub1" = issue ] && [ "$sub2" = list ]; then
  record_call "issue list"
  printf '%s\n' '[]'
  exit 0
fi

case "$mode" in
  list-only)
    echo "stub: gh tracking failure" >&2
    exit 1
    ;;
esac

if [ "$sub1" = issue ] && [ "$sub2" = view ]; then
  record_stdin
  if [ "$#" -eq 7 ] && [ "$4" = "--json" ] && [ "$5" = state ] && [ "$6" = "--jq" ] && [ "$7" = ".state" ]; then
    case "$3" in
      ''|*[!0-9]*) unexpected_call ;;
    esac
    record_call "issue view $3"
    if [ -f "$dir/gh.closed.$3" ]; then
      printf '%s\n' CLOSED
    else
      printf '%s\n' OPEN
    fi
    exit 0
  fi
  unexpected_call
fi

if [ "$sub1" = issue ] && [ "$sub2" = comment ]; then
  record_stdin
  if [ "$#" -eq 5 ] && [ "$4" = "--body" ]; then
    case "$3" in
      ''|*[!0-9]*) unexpected_call ;;
    esac
    record_call "issue comment $3"
    record_body "$5"
    exit 0
  fi
  unexpected_call
fi

if [ "$sub1" = issue ] && [ "$sub2" = create ]; then
  record_stdin
  shift 2
  title=""
  body=""
  labels=""
  okargs=true
  while [ "$#" -gt 0 ]; do
    case "$1" in
      --title) title="${2:-}"; shift 2 ;;
      --body) body="${2:-}"; shift 2 ;;
      --label) labels="${labels:+$labels,}${2:-}"; shift 2 ;;
      *) okargs=false; break ;;
    esac
  done
  if ! $okargs || [ -z "$title" ] || [ -z "$body" ]; then
    unexpected_call
  fi
  record_call "issue create labels=$labels"
  record_body "$body"
  n="$(cat "$dir/gh.next" 2>/dev/null || true)"
  case "$n" in ''|*[!0-9]*) n=101 ;; esac
  echo $((n + 1)) > "$dir/gh.next"
  printf 'https://example.invalid/o/r/issues/%s\n' "$n"
  exit 0
fi

unexpected_call
STUBEOF
  } > "$dir/gh"
  chmod +x "$dir/gh"
}

# _kt_descendants ROOT SNAPSHOT (#463) — prints every pid in SNAPSHOT (the "pid ppid" lines a
# `ps -A -o pid= -o ppid=` call produced) descended from ROOT, space-delimited and space-flanked, by
# repeatedly scanning SNAPSHOT until a full pass adds nothing new (a child can precede its own
# parent in `ps`'s own unordered output). No associative arrays, no pipe into grep: membership is
# tested with `case " $root$set" in *" $ppid "*` (bash-3.2-safe, this file's existing style).
_kt_descendants() {
  local root="$1" snapshot="$2" set=" " pid ppid found
  found=true
  while $found; do
    found=false
    while read -r pid ppid; do
      [ -z "${pid:-}" ] && continue
      case "$set" in *" $pid "*) continue ;; esac
      case " $root$set" in
        *" $ppid "*) set="$set$pid "; found=true ;;
      esac
    done <<EOF
$snapshot
EOF
  done
  printf '%s' "$set"
}

# kill_tree ROOT (#463) — TERM then KILL the whole process tree rooted at ROOT (ROOT itself plus
# every live descendant _kt_descendants finds), by walking a single `ps -A -o pid= -o ppid=`
# snapshot rather than /proc, so it stays portable to BSD/macOS and procps Linux alike. TERMs the
# collected set, polls in 0.1s slices for up to 2s for every pid to die, then — only if ROOT is
# STILL alive — re-snapshots and re-collects (a TERM-ignoring descendant may have spawned a further
# child during the grace poll) before KILLing every pid still alive from either walk. If `ps` itself
# fails, falls back to signalling ROOT alone.
kill_tree() {
  local root="$1" snapshot desc1 desc2 p deadline alive
  if ! snapshot="$(ps -A -o pid= -o ppid= 2>/dev/null)"; then
    kill -TERM "$root" 2>/dev/null
    sleep 0.2
    kill -KILL "$root" 2>/dev/null
    return
  fi
  desc1="$(_kt_descendants "$root" "$snapshot")"
  for p in "$root" $desc1; do
    kill -TERM "$p" 2>/dev/null
  done
  deadline=$((SECONDS + 2))
  while [ "$SECONDS" -lt "$deadline" ]; do
    alive=false
    for p in "$root" $desc1; do
      kill -0 "$p" 2>/dev/null && alive=true
    done
    $alive || break
    sleep 0.1
  done
  desc2=""
  if kill -0 "$root" 2>/dev/null; then
    snapshot="$(ps -A -o pid= -o ppid= 2>/dev/null)"
    [ -n "$snapshot" ] && desc2="$(_kt_descendants "$root" "$snapshot")"
  fi
  for p in "$root" $desc1 $desc2; do
    kill -0 "$p" 2>/dev/null && kill -KILL "$p" 2>/dev/null
  done
}

# wait_deadline PID SECS (#463) — the active-poll deadline every #427/#428/#443 fixture launch now
# goes through, replacing the old pattern of running a fixture to completion and only THEN comparing
# elapsed time to a limit: polls PID (a background job of THIS shell) in 0.1s slices against a
# $SECONDS deadline SECS seconds out. If PID is still alive once the deadline passes, fails the
# enclosing case ($__ok=0, $__why names the overrun) and kills PID's whole process tree via
# kill_tree, instead of letting the case block on PID's own natural lifetime. Always reaps PID with
# a plain `wait` before returning either way, leaving $deadline_rc set to its exit status and
# $deadline_overran set to true/false for the caller to branch on.
# mutant:463-doctor-deadline-no-kill — the `kill_tree "$pid"` call below becomes `:`: an overrun is
#   still detected and the case still fails, but nothing is ever killed, so the reap that follows
#   waits out case_deadline_kill_tree's own 15s child instead of returning in under 8s.
deadline_overran=false
deadline_rc=0
wait_deadline() {
  local pid="$1" secs="$2" deadline
  deadline_overran=false
  deadline=$((SECONDS + secs))
  while kill -0 "$pid" 2>/dev/null && [ "$SECONDS" -lt "$deadline" ]; do
    sleep 0.1
  done
  if kill -0 "$pid" 2>/dev/null; then
    deadline_overran=true
    __ok=0
    __why="${__why}run overran its ${secs}s deadline — killed its process tree\n"
    kill_tree "$pid"
  fi
  wait "$pid" 2>/dev/null
  deadline_rc=$?
}

# sched_launch PATHVAL [NO_DEFAULT_TIMEOUT] [SCHED_DEADLINE=<n>] [VAR=val…] -- [ARGS…] (#463) — the
# one shared launcher behind every #427/#428/#443 fixture run (run_sched below, plus the four
# wrapper-signal cases that used to build their own inline launch block): runs THIS fixture's own
# bin/codex-scheduled-run.sh (never $root's) with cwd = ${sched_cwd:-$sched_repo} (#444 — a case
# sets sched_cwd to run from a subdirectory, proving the wrapper's PATH scrub discovers its
# work-tree root upward rather than taking the working directory as-is), HOME/XDG_CONFIG_HOME
# pointed into $sched_repo, PATH = PATHVAL (no fallback to the real PATH unless a caller appends
# ":$PATH" itself), TMPDIR = $sched_tmpdir (#444 — this fixture's own private stand-in, so a
# caller's own TMPDIR=val in VAR=val, which is placed AFTER this default in the env list, still
# wins), CLAUDE_PID and TBF_CODEX_GH_TIMEOUT always unset (a developer's own exported value must
# never leak into a fixture — a case that means to exercise the gh bound sets it explicitly in its
# own VAR=val list), and stdin fed from $sched_sentinel — a file, never $(…), so no background child
# of the wrapper can ever hold a pipe open. `exec env …` (not a bare `env …`), so the backgrounded
# subshell's own pid IS the wrapper script's pid: $sched_pid below names the actual process a case
# can signal, wait on, or fold into kill_tree, never an intermediate shell. Unless a caller's own
# VAR=val list already names TBF_CODEX_RUN_TIMEOUT/TBF_CODEX_RUN_KILL_GRACE, a bounded fixture-only
# default (20s/5s, deliberately NOT the wrapper's own 14400s/30s production default) is injected
# instead, so a mutant that breaks the watchdog's own timing bounds a stuck run to seconds on a
# developer's real machine, never hours. The literal keyword NO_DEFAULT_TIMEOUT (anywhere before --,
# stripped before building the env, never itself a VAR=val) opts a case OUT of that injection
# entirely, for a case that means to exercise the wrapper's own production defaults — safe only for
# a case that never reaches the watchdog (stops at or before the lock-status preflight step), since
# an opted-out case that DOES launch would start a real 14400s timer. The literal keyword
# SCHED_DEADLINE=<n> (also stripped before building the env) sets the deadline sched_collect uses
# for THIS launch, read back from $sched_deadline; a caller that omits it gets run_sched's own 30s
# default. If an earlier sched_launch/sched_collect pair in the SAME case already overran its own
# deadline ($sched_overran), this launch is skipped outright — no process started, $sched_pid
# cleared, a one-line note left in $doctor_out — rather than piling a second hung run onto a case
# that has already failed. Leaves $sched_pid set to the backgrounded wrapper's own pid (or empty, if
# skipped) for sched_collect, sched_await_file, and sched_await_dead to use.
sched_pid=""
sched_outfile=""
sched_errfile=""
sched_deadline=""
sched_overran=false
sched_launch() {
  local pathval="$1"
  shift
  local envargs=() has_timeout=false has_grace=false skip_defaults=false
  sched_deadline=""
  while [ "$#" -gt 0 ] && [ "$1" != "--" ]; do
    if [ "$1" = "NO_DEFAULT_TIMEOUT" ]; then
      skip_defaults=true
      shift
      continue
    fi
    case "$1" in
      SCHED_DEADLINE=*)
        sched_deadline="${1#SCHED_DEADLINE=}"
        shift
        continue
        ;;
    esac
    envargs+=("$1")
    case "$1" in
      TBF_CODEX_RUN_TIMEOUT=*) has_timeout=true ;;
      TBF_CODEX_RUN_KILL_GRACE=*) has_grace=true ;;
    esac
    shift
  done
  if [ "${1:-}" = "--" ]; then
    shift
  fi
  if ! $skip_defaults; then
    $has_timeout || envargs+=("TBF_CODEX_RUN_TIMEOUT=20")
    $has_grace || envargs+=("TBF_CODEX_RUN_KILL_GRACE=5")
  fi
  if $sched_overran; then
    sched_pid=""
    sched_out=""
    sched_err=""
    doctor_out="skipped — an earlier run in this case overran its deadline"
    return
  fi
  sched_outfile="$(mktemp)"; sched_errfile="$(mktemp)"
  (
    cd "${sched_cwd:-$sched_repo}" &&
    unset CLAUDE_PID TBF_CODEX_RUN_TIMEOUT TBF_CODEX_RUN_KILL_GRACE TBF_CODEX_GH_TIMEOUT &&
    exec env HOME="$sched_repo/home" XDG_CONFIG_HOME="$sched_repo/home/.config" GIT_CONFIG_NOSYSTEM=1 \
        PATH="$pathval" TMPDIR="$sched_tmpdir" HARNESS_FORGE=github ${envargs[@]+"${envargs[@]}"} \
        "$bash_bin" "$sched_plugin/bin/codex-scheduled-run.sh" "$@"
  ) < "$sched_sentinel" > "$sched_outfile" 2> "$sched_errfile" &
  sched_pid=$!
}

# sched_collect SECS (#463) — the bounded second half of every sched_launch: waits up to SECS
# seconds (via wait_deadline) for $sched_pid to exit, killing its whole tree and failing the case on
# overrun (setting $sched_overran so a later sched_launch in the same case skips outright), then sets
# $doctor_rc/$sched_out/$sched_err/$doctor_out exactly as a foreground run would have, and removes
# the launch's own temp files. A no-op if $sched_pid is empty (the launch was itself skipped).
sched_out=""
sched_err=""
sched_collect() {
  local secs="$1"
  if [ -z "$sched_pid" ]; then
    return
  fi
  wait_deadline "$sched_pid" "$secs"
  doctor_rc=$deadline_rc
  $deadline_overran && sched_overran=true
  sched_out="$(cat "$sched_outfile" 2>/dev/null)"
  sched_err="$(cat "$sched_errfile" 2>/dev/null)"
  rm -f "$sched_outfile" "$sched_errfile"
  doctor_out="OUT: $sched_out
ERR: $sched_err"
  sched_pid=""
}

# run_sched PATHVAL [NO_DEFAULT_TIMEOUT] [SCHED_DEADLINE=<n>] [VAR=val…] -- [ARGS…] (#463) —
# sched_launch followed by sched_collect at that launch's own deadline (30s unless SCHED_DEADLINE=
# overrides it): the ordinary call every case that doesn't itself need to signal the wrapper mid-run
# uses. See sched_launch's own header for the full argument and environment contract. Leaves
# $sched_out/$sched_err/$doctor_rc set, plus $doctor_out (merged) for the generic
# expect/expect_absent/expect_rc/expect_no_file helpers and run_case's own diagnostics dump.
run_sched() {
  sched_launch "$@"
  sched_collect "${sched_deadline:-30}"
}

# sched_await_file FILE SECS (#463) — the bounded pid-file wait the four wrapper-signal cases use
# right after sched_launch: polls FILE in 0.05s slices against a $SECONDS deadline SECS seconds out,
# OR until $sched_pid has already exited on its own — whichever comes first, so a case never waits
# out its own deadline once the wrapper is already gone. Returns 0 iff FILE ended up non-empty.
sched_await_file() {
  local file="$1" secs="$2" deadline
  deadline=$((SECONDS + secs))
  while [ ! -s "$file" ] && [ "$SECONDS" -lt "$deadline" ] && kill -0 "$sched_pid" 2>/dev/null; do
    sleep 0.05
  done
  [ -s "$file" ]
}

# sched_await_dead SECS PID… (#463) — the bounded survivor poll the four wrapper-signal cases use
# after signalling the wrapper: waits up to SECS seconds (0.1s slices) for every listed pid to die,
# then prints whichever ones are still alive, space-separated (empty output — the common case —
# means none survived), for the caller to fail the case over and `kill -9` as cleanup.
sched_await_dead() {
  local secs="$1"
  shift
  local deadline any p alive
  deadline=$((SECONDS + secs))
  while [ "$SECONDS" -lt "$deadline" ]; do
    any=false
    for p in "$@"; do
      kill -0 "$p" 2>/dev/null && any=true
    done
    $any || break
    sleep 0.1
  done
  alive=""
  for p in "$@"; do
    kill -0 "$p" 2>/dev/null && alive="$alive $p"
  done
  printf '%s' "${alive# }"
}

# sched_run_dir — prints the single newest run directory under
# $sched_common/trail-blazer/runs/ (lexical order — the stamp shape sorts chronologically).
sched_run_dir() {
  find "$sched_common/trail-blazer/runs" -mindepth 1 -maxdepth 1 -type d 2>/dev/null | sort | tail -1
}

# expect_sched_out — like expect, but against $sched_out (stdout ALONE), pinning that the
# outcome=/reason=/record= summary line is on stdout, not stderr. expect_record — like expect, but
# against the newest run directory's own record.txt file (read straight off disk, not a pipe: no
# writer-into-grep's-quiet-mode shape here) — a SUBSTRING match. expect_record_line is the same,
# but a whole-LINE match (`grep -qxF`), for a case that must reject a value merely prefixed by the
# needle (e.g. `timeout-seconds=14400` must not be satisfied by a record.txt line reading
# `timeout-seconds=144000`, which a substring match would wrongly accept). All three are guarded by
# needle_required (#262).
expect_sched_out() {
  needle_required expect_sched_out "$1" || return 0
  grep -qF -- "$1" <<<"$sched_out" || { __ok=0; __why="${__why}missing (sched stdout): $1\n"; }
}
expect_record() {
  needle_required expect_record "$1" || return 0
  local rd rec
  rd="$(sched_run_dir)"
  rec="$rd/record.txt"
  if [ -z "$rd" ] || [ ! -f "$rec" ]; then
    __ok=0; __why="${__why}record.txt missing (run dir: '$rd')\n"
    return
  fi
  grep -qF -- "$1" "$rec" || { __ok=0; __why="${__why}missing (record.txt): $1\n"; }
}
expect_record_line() {
  needle_required expect_record_line "$1" || return 0
  local rd rec
  rd="$(sched_run_dir)"
  rec="$rd/record.txt"
  if [ -z "$rd" ] || [ ! -f "$rec" ]; then
    __ok=0; __why="${__why}record.txt missing (run dir: '$rd')\n"
    return
  fi
  grep -qxF -- "$1" "$rec" || { __ok=0; __why="${__why}missing (record.txt, whole line): $1\n"; }
}

# sched_out_rd — prints the run directory straight off $sched_out's own summary line
# (${sched_out##*record=}), rather than sched_run_dir's lexically-newest pick — needed by a
# codex-track-* case that creates more than one run directory inside a single wall-clock second,
# where lexical order alone can't tell which run just finished.
sched_out_rd() {
  printf '%s' "${sched_out##*record=}"
}

# seed_track_state N STREAK (I3, #428) — writes $sched_common/trail-blazer/scheduled-failure-issue
# directly (bypassing the wrapper), so a case can start from a pre-existing tracked issue.
seed_track_state() {
  local n="$1" streak="$2"
  mkdir -p "$sched_common/trail-blazer"
  {
    printf 'issue=%s\n' "$n"
    printf 'streak=%s\n' "$streak"
  } > "$sched_common/trail-blazer/scheduled-failure-issue"
}

# expect_track_calls_only_allowed [DIR] (I3, #428) — every line in DIR/gh.calls (default
# $sched_stub) starts with "issue list", "issue view", "issue create" or "issue comment" — the
# failure-tracking step's own only allowed gh subcommands. Missing DIR/gh.calls passes (a case
# whose gh guard refuses before ever calling gh writes no gh.calls at all). Reads the file's
# content into a variable first, then checks it via a here-string — never a pipe into grep.
expect_track_calls_only_allowed() {
  local dir="${1:-$sched_stub}" calls content bad
  calls="$dir/gh.calls"
  [ -f "$calls" ] || return 0
  content="$(cat "$calls")"
  bad="$(grep -vE '^(issue list|issue view|issue create|issue comment)' <<<"$content" || true)"
  [ -z "$bad" ] || { __ok=0; __why="${__why}gh.calls has a disallowed call: $bad\n"; }
}

# expect_track_stdin_empty [DIR] (I3, #428) — every DIR/gh.stdin.<n> file is empty. Only a
# recognised "issue view"/"issue create"/"issue comment" call is ever captured there at all (see
# build_stub_sched_gh's own header for why "issue list" is deliberately never captured), so every
# file this finds IS one of the failure-tracking step's own calls — proving each one gets
# `< /dev/null`. Missing DIR/gh.stdin.1 passes (a case whose gh guard refuses before ever calling
# gh has nothing to check).
expect_track_stdin_empty() {
  local dir="${1:-$sched_stub}" f content
  for f in "$dir"/gh.stdin.*; do
    [ -f "$f" ] || continue
    content="$(cat "$f")"
    [ -z "$content" ] || { __ok=0; __why="${__why}$f is non-empty — < /dev/null was not used on that call\n"; }
  done
}

# expect_run_record_line RUNDIR LINE (I3, #428) — like expect_record_line, but scoped to an
# explicit run directory rather than sched_run_dir's lexically-newest pick, needed by a multi-run
# codex-track-* case where two runs can land in the same wall-clock second (see sched_out_rd above).
expect_run_record_line() {
  local rd="$1" needle="$2"
  needle_required expect_run_record_line "$needle" || return 0
  local rec="$rd/record.txt"
  if [ -z "$rd" ] || [ ! -f "$rec" ]; then
    __ok=0; __why="${__why}record.txt missing (run dir: '$rd')\n"
    return
  fi
  grep -qxF -- "$needle" "$rec" || { __ok=0; __why="${__why}missing (record.txt, whole line): $needle\n"; }
}

# expect_track_state_line LINE (I3, #428) — a whole-line match against
# $sched_common/trail-blazer/scheduled-failure-issue.
expect_track_state_line() {
  needle_required expect_track_state_line "$1" || return 0
  local f="$sched_common/trail-blazer/scheduled-failure-issue"
  if [ ! -f "$f" ]; then
    __ok=0; __why="${__why}tracking state file missing\n"
    return
  fi
  grep -qxF -- "$1" "$f" || { __ok=0; __why="${__why}missing (tracking state, whole line): $1\n"; }
}

# codex-sched-completed — a clean pass: exit 0, outcome=completed (both on stdout and as
# record.txt's first line), the exact 9-element argv (exec --cd <toplevel> -s workspace-write
# --json -o <run dir>/last-message.md <prompt>) captured by the stub, no forbidden flag or
# resume/fork token anywhere on it, the prompt naming trail-blazer-flow:issue-cycle and carrying
# the whole line "Harness mode: unattended (codex exec)", stdin.capture created but EMPTY (the
# sentinel never reaches the launched codex), the run directory under
# $sched_common/trail-blazer/runs/ with last-message.md and events.jsonl present, the repo tree
# (excluding .git) byte-identical before and after, gh.log holding only "issue list" calls (from
# harness-stop.sh's own preflight query), and the lock reported free both before and after.
# mutant:427-claude-pid-guard — bin: `if [ -n "${CLAUDE_PID+set}" ]; then` becomes `if false;
#   then`, so the guard never fires. Killed by codex-sched-claude-pid (rc/outcome no longer show a
#   refusal).
# mutant:427-marker-midline — bin: the PROMPT heredoc's first two lines are joined into one
#   physical line, so the marker no longer sits on a line of its own. Killed here: the whole-line
#   `grep -qxF` no longer finds it (a `grep -qF` substring match would have missed this mutant).
case_codex_sched_completed() {
  mk_sched sched-completed
  build_stub_sched_codex "$sched_stub" complete
  build_stub_sched_gh "$sched_stub" ok

  local before after
  before="$( (cd "$sched_repo" && find . -path ./.git -prune -o -type f -print | sort && find . -path ./.git -prune -o -type f -exec cksum {} \; | sort) )"

  run_sched "$sched_stub:$PATH" --
  expect_rc 0
  expect_sched_out "outcome=completed"
  expect_record "outcome=completed"

  local rd
  rd="$(sched_run_dir)"
  if [ -z "$rd" ]; then
    __ok=0; __why="${__why}no run directory created\n"
    return
  fi
  case "$rd" in
    "$sched_common/trail-blazer/runs/"*) : ;;
    *) __ok=0; __why="${__why}run dir not under sched_common/trail-blazer/runs: $rd\n" ;;
  esac
  [ "$(head -1 "$rd/record.txt" 2>/dev/null)" = "outcome=completed" ] \
    || { __ok=0; __why="${__why}record.txt's FIRST line is not exactly outcome=completed\n"; }
  [ -f "$rd/last-message.md" ] || { __ok=0; __why="${__why}last-message.md missing\n"; }
  [ -f "$rd/events.jsonl" ] || { __ok=0; __why="${__why}events.jsonl missing\n"; }

  [ "$(cat "$sched_stub/argc" 2>/dev/null)" = "9" ] \
    || { __ok=0; __why="${__why}argc != 9 (got '$(cat "$sched_stub/argc" 2>/dev/null)')\n"; }
  local i want a
  i=1
  for want in exec --cd "$sched_top" -s workspace-write --json -o "$rd/last-message.md"; do
    a="$(cat "$sched_stub/arg.$i" 2>/dev/null)"
    [ "$a" = "$want" ] \
      || { __ok=0; __why="${__why}arg.$i expected '$want', got '$a'\n"; }
    i=$((i + 1))
  done
  grep -qxF -- 'Harness mode: unattended (codex exec)' "$sched_stub/arg.9" \
    || { __ok=0; __why="${__why}prompt (arg.9) does not carry the marker on a line of its own\n"; }
  grep -qF -- 'trail-blazer-flow:issue-cycle' "$sched_stub/arg.9" \
    || { __ok=0; __why="${__why}prompt (arg.9) does not name trail-blazer-flow:issue-cycle\n"; }

  local j
  for j in 1 2 3 4 5 6 7 8 9; do
    a="$(cat "$sched_stub/arg.$j" 2>/dev/null)"
    case "$a" in
      resume|fork) __ok=0; __why="${__why}arg.$j is a bare '$a' subcommand\n" ;;
      *--dangerously*|*--approve-for-me*|*danger-full-access*|*--ignore-rules*|*--ignore-user-config*|*--ephemeral*)
        __ok=0; __why="${__why}arg.$j carries a forbidden flag: $a\n" ;;
    esac
  done

  [ -f "$sched_stub/stdin.capture" ] || { __ok=0; __why="${__why}stdin.capture was never created\n"; }
  [ -s "$sched_stub/stdin.capture" ] \
    && { __ok=0; __why="${__why}stdin.capture is non-empty — the sentinel reached the launched codex\n"; }

  after="$( (cd "$sched_repo" && find . -path ./.git -prune -o -type f -print | sort && find . -path ./.git -prune -o -type f -exec cksum {} \; | sort) )"
  [ "$before" = "$after" ] || { __ok=0; __why="${__why}repo tree changed (excluding .git)\n"; }

  if [ -f "$sched_stub/gh.log" ]; then
    local nonlist
    nonlist="$(grep -vF -- "issue list" "$sched_stub/gh.log")"
    [ -z "$nonlist" ] || { __ok=0; __why="${__why}gh.log holds a call other than issue list: $nonlist\n"; }
  else
    __ok=0; __why="${__why}gh.log was never written\n"
  fi

  local lock_status
  lock_status="$(cd "$sched_repo" && "$sched_plugin/bin/harness-lock.sh" status 2>/dev/null)"
  case "$lock_status" in
    *"state=free"*) : ;;
    *) __ok=0; __why="${__why}lock not free after the run: $lock_status\n" ;;
  esac

  # I3, #428: a completed run with no failing streak makes no tracking state and no tracking call.
  expect_no_file "$sched_common/trail-blazer/scheduled-failure-issue"
  expect_record_line "tracking=none"
}

# codex-sched-claude-pid — CLAUDE_PID set, even to an empty string, refuses before any other side
# effect: exit 2, stderr names CLAUDE_PID, no argc/gh.log written (codex and gh never run), and no
# trail-blazer/runs directory at all.
case_codex_sched_claude_pid() {
  mk_sched sched-claude-pid
  build_stub_sched_codex "$sched_stub" complete
  build_stub_sched_gh "$sched_stub" ok

  run_sched "$sched_stub:$PATH" CLAUDE_PID=4242 --
  expect_rc 2
  expect "CLAUDE_PID"
  expect_no_file "$sched_stub/argc"
  expect_no_file "$sched_stub/gh.log"
  expect_no_file "$sched_common/trail-blazer/runs"

  run_sched "$sched_stub:$PATH" CLAUDE_PID= --
  expect_rc 2
  expect "CLAUDE_PID"
  expect_no_file "$sched_stub/argc"
  expect_no_file "$sched_stub/gh.log"
  expect_no_file "$sched_common/trail-blazer/runs"
}

# codex-sched-stop-local — the local stop file set: skipped-stop reason=stop, exit 0, no argc
# (codex never runs), a record written. Runs with NO_DEFAULT_TIMEOUT (this suite's own fixture
# default opted OUT — see run_sched) so both TBF_CODEX_RUN_TIMEOUT and TBF_CODEX_RUN_KILL_GRACE
# fall through to the wrapper's own production defaults (14400/30); safe here because the local
# stop is caught at the preflight's stop step, well before the lock check or launch, so no
# watchdog — and so no real 14400s timer — is ever started. record.txt's own timeout-seconds=14400
# proves the production TIMEOUT default reached the wrapper; reaching skipped-stop at all (rather
# than preflight-failed reason=bad-timeout) proves the production GRACE default validated too,
# since both are checked before the stop step ever runs.
# mutant:427-stop-inverted — bin: swap the stop-handling case's `0) : ;;` and
#   `3|4) finish skipped-stop "$stop_reason" ;;` arms. Killed here and by codex-sched-stop-unknown
#   (a stop is no longer honoured — rc 0 with an argc file, since the launch proceeds instead), and
#   by every OTHER launch case (codex-sched-completed included): rc=0 now incorrectly reports
#   skipped-stop instead of the run actually completing.
# mutant:427-grace-default — bin: `${TBF_CODEX_RUN_KILL_GRACE:-30}` becomes `${TBF_CODEX_RUN_KILL_GRACE:-0}`.
#   Killed here: with no override, the production default is now 0, which fails the ">0" check, so
#   the run ends preflight-failed reason=bad-timeout instead of skipped-stop.
case_codex_sched_stop_local() {
  mk_sched sched-stop-local
  build_stub_sched_codex "$sched_stub" complete
  build_stub_sched_gh "$sched_stub" ok
  mkdir -p "$sched_common/trail-blazer"
  touch "$sched_common/trail-blazer/stop"

  run_sched "$sched_stub:$PATH" NO_DEFAULT_TIMEOUT --
  expect_rc 0
  expect_sched_out "outcome=skipped-stop reason=stop"
  expect_no_file "$sched_stub/argc"
  expect_record "outcome=skipped-stop"
  expect_record_line "timeout-seconds=14400"
}

# codex-sched-stop-unknown — gh fails (both harness-stop.sh attempts), so the GitHub route is
# unreadable and there's no local file either: skipped-stop reason=stop-unknown, exit 0, no argc.
# build_stub_sleep_instant is placed first on PATH so harness-stop.sh's own 30s retry wait costs
# nothing.
case_codex_sched_stop_unknown() {
  mk_sched sched-stop-unknown
  build_stub_sched_codex "$sched_stub" complete
  build_stub_sched_gh "$sched_stub" fail
  build_stub_sleep_instant "$sched_stub/sleepstub"

  run_sched "$sched_stub/sleepstub:$sched_stub:$PATH" --
  expect_rc 0
  expect_sched_out "outcome=skipped-stop reason=stop-unknown"
  expect_no_file "$sched_stub/argc"
}

# codex-sched-lock-live — a live, same-host lock holder (this suite's own $$, guaranteed alive —
# dev/lock-tests.sh's own precedent): skipped-busy reason=live-holder, exit 0, no argc, and the
# lock directory's own files byte-identical after the run (the wrapper never touches the lock).
# mutant:427-lock-live-ignored — bin: `if pid_alive "$held_pid"; then` becomes `if false; then`, so
#   a live holder is never detected. Killed here: the run wrongly launches and completes instead of
#   skipping.
case_codex_sched_lock_live() {
  mk_sched sched-lock-live
  build_stub_sched_codex "$sched_stub" complete
  build_stub_sched_gh "$sched_stub" ok

  (cd "$sched_repo" && "$sched_plugin/bin/harness-lock.sh" acquire --owner-pid "$$" >/dev/null 2>&1)

  local before after
  before="$( (cd "$sched_common/trail-blazer/lock" && find . -type f | sort && find . -type f -exec cksum {} \; | sort) )"

  run_sched "$sched_stub:$PATH" --
  expect_rc 0
  expect_sched_out "outcome=skipped-busy reason=live-holder"
  expect_no_file "$sched_stub/argc"

  after="$( (cd "$sched_common/trail-blazer/lock" && find . -type f | sort && find . -type f -exec cksum {} \; | sort) )"
  [ "$before" = "$after" ] || { __ok=0; __why="${__why}lock files changed across the run\n"; }
}

# codex-sched-lock-stale — a same-host lock holder whose pid is already dead: the wrapper leaves it
# for the launched session to reclaim — completed, and the lock directory's own files stay
# byte-identical (the wrapper neither released nor reclaimed it itself).
case_codex_sched_lock_stale() {
  mk_sched sched-lock-stale
  build_stub_sched_codex "$sched_stub" complete
  build_stub_sched_gh "$sched_stub" ok

  local dp
  dp="$(dead_pid_sched)"
  (cd "$sched_repo" && "$sched_plugin/bin/harness-lock.sh" acquire --owner-pid "$dp" >/dev/null 2>&1)

  local before after
  before="$( (cd "$sched_common/trail-blazer/lock" && find . -type f | sort && find . -type f -exec cksum {} \; | sort) )"

  run_sched "$sched_stub:$PATH" --
  expect_rc 0
  expect_sched_out "outcome=completed"

  after="$( (cd "$sched_common/trail-blazer/lock" && find . -type f | sort && find . -type f -exec cksum {} \; | sort) )"
  [ "$before" = "$after" ] || { __ok=0; __why="${__why}lock files changed — the wrapper touched the dead-pid lock\n"; }
}

# codex-sched-lock-other-host — a real lock, then its own host file rewritten to a foreign
# hostname (the pid stays valid and alive): skipped-busy reason=other-host, exit 0, no argc.
# mutant:427-lock-other-host — bin: `if [ "$held_host" != "$this_host" ]; then` becomes
#   `if false; then`. Killed here: the host mismatch is never detected, so the (still-alive) pid
#   falls through to the live-holder check instead and the reason comes out wrong.
case_codex_sched_lock_other_host() {
  mk_sched sched-lock-other-host
  build_stub_sched_codex "$sched_stub" complete
  build_stub_sched_gh "$sched_stub" ok

  (cd "$sched_repo" && "$sched_plugin/bin/harness-lock.sh" acquire --owner-pid "$$" >/dev/null 2>&1)
  printf '%s' "some-other-host.invalid" > "$sched_common/trail-blazer/lock/host"

  run_sched "$sched_stub:$PATH" --
  expect_rc 0
  expect_sched_out "outcome=skipped-busy reason=other-host"
  expect_no_file "$sched_stub/argc"
}

# codex-sched-lock-unreadable — a real lock, then its own pid file rewritten to a non-digit value:
# skipped-busy reason=unreadable-holder, exit 0, no argc.
# mutant:427-lock-unreadable — bin: the `''|*[!0-9]*) lock_reason=unreadable-holder ;;` arm drops
#   its assignment. Killed here: lock_reason stays empty, so the wrapper wrongly falls through to
#   launch instead of skipping.
case_codex_sched_lock_unreadable() {
  mk_sched sched-lock-unreadable
  build_stub_sched_codex "$sched_stub" complete
  build_stub_sched_gh "$sched_stub" ok

  (cd "$sched_repo" && "$sched_plugin/bin/harness-lock.sh" acquire --owner-pid "$$" >/dev/null 2>&1)
  printf '%s' "notapid" > "$sched_common/trail-blazer/lock/pid"

  run_sched "$sched_stub:$PATH" --
  expect_rc 0
  expect_sched_out "outcome=skipped-busy reason=unreadable-holder"
  expect_no_file "$sched_stub/argc"
}

# codex-sched-preflight-tools — three sub-cases, each with exactly one tool absent from the
# combined PATH: (a) a closed farm excluding jq, plus a stub dir with both codex and gh ->
# missing-tool:jq; (b) a stub dir with only gh, plus a full closed farm (jq present, codex/gh never
# in any farm) -> missing-tool:codex; (c) a stub dir with only codex, plus a full closed farm (never
# gh, per mk_farm's own tool list) -> missing-tool:gh. Each: preflight-failed, no argc; (a) and (b)
# still exit 1 (gh IS on their own combined PATH, so I3/#428's failure-tracking step succeeds —
# create or repeat, the three sub-cases share one fixture's tracking state — without changing the
# exit code); (c) exits 3 instead, with record.txt's own tracking=failed:gh-not-found line — gh
# itself being the absent tool means the tracking step's own gh guard refuses before ever calling
# gh.
case_codex_sched_preflight_tools() {
  mk_sched sched-preflight-tools
  build_stub_sched_codex "$sched_stub" complete
  build_stub_sched_gh "$sched_stub" ok

  local farm
  farm="$(mk_farm "$tmpbase/sched-farm-nojq" jq)"
  run_sched "$sched_stub:$farm" --
  expect_rc 1
  expect_sched_out "outcome=preflight-failed reason=missing-tool:jq"
  expect_no_file "$sched_stub/argc"

  local gh_only="$tmpbase/sched-gh-only"
  mkdir -p "$gh_only"
  build_stub_sched_gh "$gh_only" ok
  farm="$(mk_farm "$tmpbase/sched-farm-full-1")"
  run_sched "$gh_only:$farm" --
  expect_rc 1
  expect_sched_out "outcome=preflight-failed reason=missing-tool:codex"

  local codex_only="$tmpbase/sched-codex-only"
  mkdir -p "$codex_only"
  build_stub_sched_codex "$codex_only" complete
  farm="$(mk_farm "$tmpbase/sched-farm-full-2")"
  run_sched "$codex_only:$farm" --
  expect_rc 3
  expect_sched_out "outcome=preflight-failed reason=missing-tool:gh"
  expect_record_line "tracking=failed:gh-not-found"
}

# codex-sched-preflight-drift — a hand-edited .codex/agents/planner.toml (drift): preflight-failed
# reason=codex-setup-drift, preflight.log names the exact drift= line, no argc, and gh.calls holds
# no "issue list" line at all — pinning that harness-stop.sh (the only caller of that gh subcommand)
# is never reached once codex-setup.sh --check has already failed. (I3, #428: this outcome is a
# tracked failure too, so gh.calls does get one "issue create" line now — expect_no_file on gh.log
# itself would wrongly fail on that, hence the gh.calls-scoped check instead.)
case_codex_sched_preflight_drift() {
  mk_sched sched-preflight-drift
  build_stub_sched_codex "$sched_stub" complete
  build_stub_sched_gh "$sched_stub" ok

  printf '\n# fixture drift\n' >> "$sched_repo/.codex/agents/planner.toml"

  run_sched "$sched_stub:$PATH" --
  expect_rc 1
  expect_sched_out "outcome=preflight-failed reason=codex-setup-drift"
  expect_no_file "$sched_stub/argc"
  if [ -f "$sched_stub/gh.calls" ]; then
    grep -qxF -- "issue list" "$sched_stub/gh.calls" \
      && { __ok=0; __why="${__why}gh.calls has an issue list call — harness-stop.sh was reached\n"; }
  fi

  local rd
  rd="$(sched_run_dir)"
  if [ -n "$rd" ] && [ -f "$rd/preflight.log" ]; then
    grep -qF -- "drift=.codex/agents/planner.toml reason=differs" "$rd/preflight.log" \
      || { __ok=0; __why="${__why}preflight.log missing the expected drift= line\n"; }
  else
    __ok=0; __why="${__why}preflight.log missing\n"
  fi
}

# codex-sched-setup-error — the fake plugin's own codex-setup.sh replaced with a stub that exits 3
# (neither 0 nor 1): preflight-failed reason=codex-setup-error, exit 1, no argc.
case_codex_sched_setup_error() {
  mk_sched sched-setup-error
  build_stub_sched_codex "$sched_stub" complete
  build_stub_sched_gh "$sched_stub" ok

  {
    printf '#!%s\n' "$bash_bin"
    printf 'exit 3\n'
  } > "$sched_plugin/bin/codex-setup.sh"
  chmod +x "$sched_plugin/bin/codex-setup.sh"

  run_sched "$sched_stub:$PATH" --
  expect_rc 1
  expect_sched_out "outcome=preflight-failed reason=codex-setup-error"
  expect_no_file "$sched_stub/argc"
}

# codex-sched-stop-exit — the fake plugin's own harness-stop.sh replaced with a stub that exits 2
# (neither 0, 3, nor 4): preflight-failed reason=harness-stop-exit-2, exit 1, no argc. The stub also
# writes one line of its own to stderr (#443), which must land in preflight.log: bounded_run's own
# append-mode launch is what puts it there (harness-stop.sh's combined stdout+stderr, appended).
# mutant:443-append-stderr-dropped — bin: bounded_run's own append-mode launch gains a
#   `2>/dev/null`: the stub's own stderr line no longer reaches preflight.log.
case_codex_sched_stop_exit() {
  mk_sched sched-stop-exit
  build_stub_sched_codex "$sched_stub" complete
  build_stub_sched_gh "$sched_stub" ok

  {
    printf '#!%s\n' "$bash_bin"
    printf 'echo "stub: harness-stop stderr line" >&2\n'
    printf 'exit 2\n'
  } > "$sched_plugin/bin/harness-stop.sh"
  chmod +x "$sched_plugin/bin/harness-stop.sh"

  run_sched "$sched_stub:$PATH" --
  expect_rc 1
  expect_sched_out "outcome=preflight-failed reason=harness-stop-exit-2"
  expect_no_file "$sched_stub/argc"

  local rd
  rd="$(sched_out_rd)"
  case "$(cat "$rd/preflight.log" 2>/dev/null)" in
    *"stub: harness-stop stderr line"*) : ;;
    *) __ok=0; __why="${__why}preflight.log missing the harness-stop.sh stub's own stderr line\n" ;;
  esac
}

# codex-sched-rundir-uncreatable — trail-blazer/runs pre-created as a plain FILE (not a directory):
# `mkdir -p` on it fails, so the wrapper exits 2 directly, before any record can ever be written —
# the same failure shape a read-only .git under Codex's own sandbox produces (see
# docs/reference/codex.md "Scheduling unattended runs (macOS)").
case_codex_sched_rundir_uncreatable() {
  mk_sched sched-rundir-uncreatable
  build_stub_sched_codex "$sched_stub" complete
  build_stub_sched_gh "$sched_stub" ok

  mkdir -p "$sched_common/trail-blazer"
  : > "$sched_common/trail-blazer/runs"

  run_sched "$sched_stub:$PATH" --
  expect_rc 2
  expect_no_file "$sched_stub/argc"
}

# codex-sched-failed — the launched codex exits 1: failed reason=exit-1, exit 1, stderr.log
# non-empty. A second run with the nomsg stub (exit 0, no -o file written): failed
# reason=no-final-message.
case_codex_sched_failed() {
  mk_sched sched-failed
  build_stub_sched_codex "$sched_stub" fail
  build_stub_sched_gh "$sched_stub" ok
  run_sched "$sched_stub:$PATH" --
  expect_rc 1
  expect_sched_out "outcome=failed reason=exit-1"
  local rd
  rd="$(sched_run_dir)"
  [ -s "$rd/stderr.log" ] || { __ok=0; __why="${__why}stderr.log is empty\n"; }

  mk_sched sched-failed-nomsg
  build_stub_sched_codex "$sched_stub" nomsg
  build_stub_sched_gh "$sched_stub" ok
  run_sched "$sched_stub:$PATH" --
  expect_rc 1
  expect_sched_out "outcome=failed reason=no-final-message"
}

# codex-sched-unattended-stop — last-message.md's ONLY line is exactly "Unattended stop:
# permission-denied": failed reason=unattended-stop-permission-denied, exit 1. Control: the same
# phrase embedded mid-line (denied-midline) is NOT a whole-line match: completed. Likewise (#496) a
# last-message.md carrying the line "Unattended stop: preflight" among other lines: failed
# reason=unattended-stop-preflight, exit 1, and the failure's tracking issue is created with that
# reason in its body; that phrase embedded mid-line (preflight-midline): completed. When both lines
# are present (denied-and-preflight, preflight line first), permission-denied wins.
# mutant:427-unattended-stop-ignored — bin: the whole-line `grep -qxF` classification condition
#   becomes `false`. Killed here (the denied stub no longer classifies as failed).
# mutant:496-preflight-stop-substring — bin: the preflight grep loses -x (whole-line becomes
#   substring). Killed here (the preflight-midline control classifies failed).
case_codex_sched_unattended_stop() {
  mk_sched sched-unattended-stop
  build_stub_sched_codex "$sched_stub" denied
  build_stub_sched_gh "$sched_stub" ok
  run_sched "$sched_stub:$PATH" --
  expect_rc 1
  expect_sched_out "outcome=failed reason=unattended-stop-permission-denied"

  mk_sched sched-unattended-stop-midline
  build_stub_sched_codex "$sched_stub" denied-midline
  build_stub_sched_gh "$sched_stub" ok
  run_sched "$sched_stub:$PATH" --
  expect_rc 0
  expect_sched_out "outcome=completed"

  mk_sched sched-unattended-stop-preflight
  build_stub_sched_codex "$sched_stub" preflight-stop
  build_stub_sched_gh "$sched_stub" ok
  run_sched "$sched_stub:$PATH" --
  expect_rc 1
  expect_sched_out "outcome=failed reason=unattended-stop-preflight"
  expect_record_line "tracking=created"
  case "$(cat "$sched_stub/gh.body.1" 2>/dev/null)" in
    *'- Reason: `unattended-stop-preflight`'*) : ;;
    *) __ok=0; __why="${__why}preflight stop tracking body missing its Reason line\n" ;;
  esac

  mk_sched sched-unattended-stop-preflight-midline
  build_stub_sched_codex "$sched_stub" preflight-midline
  build_stub_sched_gh "$sched_stub" ok
  run_sched "$sched_stub:$PATH" --
  expect_rc 0
  expect_sched_out "outcome=completed"

  mk_sched sched-unattended-stop-both
  build_stub_sched_codex "$sched_stub" denied-and-preflight
  build_stub_sched_gh "$sched_stub" ok
  run_sched "$sched_stub:$PATH" --
  expect_rc 1
  expect_sched_out "outcome=failed reason=unattended-stop-permission-denied"
}

# codex-sched-died — the launched codex is killed outright (SIGKILL): died-mid-run reason=signal-9,
# exit 1.
case_codex_sched_died() {
  mk_sched sched-died
  build_stub_sched_codex "$sched_stub" die
  build_stub_sched_gh "$sched_stub" ok
  run_sched "$sched_stub:$PATH" --
  expect_rc 1
  expect_sched_out "outcome=died-mid-run reason=signal-9"
}

# codex-sched-timeout — a 15s active deadline (#463) against a stub that hangs 20s and takes the
# default TERM action: timed-out, exit 1, watchdog-fired present, and the stub's own pid no longer
# alive (kill -0 fails).
# mutant:427-timeout-marker — bin: delete the `: > "$run_dir/watchdog-fired"` line. Killed here and
#   by codex-sched-timeout-kill: both become died-mid-run (rc still 1, but the wrong reason and the
#   wrong outcome token — the classifier's first rule never gets to fire).
# mutant:427-watchdog-ignores-elapsed — bin: the watchdog's own first poll loop's deadline check
#   (`while [ "$SECONDS" -lt "$deadline" ] && kill -0 ...`) becomes an always-true condition,
#   ignoring the timeout entirely. Killed here and by codex-sched-timeout-kill: the watchdog never
#   fires, so this case's own 15s SCHED_DEADLINE (#463) ends the run instead, as an overrun, never
#   timed-out.
# mutant:463-doctor-sched-deadline-leaks — sched_launch's own `SCHED_DEADLINE=*)` arm loses its
#   `shift; continue`: the keyword token falls through into envargs and reaches the wrapper's own
#   env, where this case's own sched-deadline.capture assertion below is the only thing that would
#   catch it (the wrapper ignores an env var it never reads, so every other assertion still passes).
case_codex_sched_timeout() {
  mk_sched sched-timeout
  build_stub_sched_codex "$sched_stub" hang
  build_stub_sched_gh "$sched_stub" ok
  run_sched "$sched_stub:$PATH" SCHED_DEADLINE=15 TBF_CODEX_RUN_TIMEOUT=1 TBF_CODEX_RUN_KILL_GRACE=1 --
  expect_rc 1
  expect_sched_out "outcome=timed-out"
  local rd cpid sched_deadline_leak
  rd="$(sched_run_dir)"
  [ -f "$rd/watchdog-fired" ] || { __ok=0; __why="${__why}watchdog-fired missing\n"; }
  cpid="$(cat "$sched_stub/codex.pid" 2>/dev/null)"
  if [ -n "$cpid" ] && kill -0 "$cpid" 2>/dev/null; then
    __ok=0; __why="${__why}stub codex pid $cpid still alive after timeout\n"
  fi
  sched_deadline_leak="$(cat "$sched_stub/sched-deadline.capture" 2>/dev/null)"
  [ "$sched_deadline_leak" = "unset" ] \
    || { __ok=0; __why="${__why}SCHED_DEADLINE leaked into the wrapper's own env: '$sched_deadline_leak'\n"; }
}

# codex-sched-timeout-kill — a stub that ignores TERM (its own disposition set to ignore, inherited
# across its own exec, so no separate child can be orphaned): TERM alone does nothing, so the
# watchdog's kill-grace KILL is what actually ends it. timed-out, and the stub pid is dead. Also
# pins that the KILL actually ran, rather than the stub merely outliving the wrapper on its own:
# exit-status=137 (128+9) can only come from the stub itself dying to SIGKILL, never from its own
# unhindered 20s sleep completing (which would exit 0) — a skipped KILL would otherwise let this
# case's own 15s SCHED_DEADLINE (#463) end the run as an overrun instead, which exit-status=137
# alone rules out.
# mutant:427-watchdog-kill-skipped — bin: the watchdog's own post-grace `kill -KILL "$codex_pid"`
#   becomes a no-op. Killed here: the TERM-ignoring stub is never actually killed, so it survives
#   until this case's own 15s SCHED_DEADLINE (#463) kills it instead, and its exit status is 137
#   from THAT kill, never the wrapper's own timeout classification's exit-status line.
case_codex_sched_timeout_kill() {
  mk_sched sched-timeout-kill
  build_stub_sched_codex "$sched_stub" hang-noterm
  build_stub_sched_gh "$sched_stub" ok
  run_sched "$sched_stub:$PATH" SCHED_DEADLINE=15 TBF_CODEX_RUN_TIMEOUT=1 TBF_CODEX_RUN_KILL_GRACE=1 --
  expect_rc 1
  expect_sched_out "outcome=timed-out"
  expect_record_line "exit-status=137"
  local cpid
  cpid="$(cat "$sched_stub/codex.pid" 2>/dev/null)"
  if [ -n "$cpid" ] && kill -0 "$cpid" 2>/dev/null; then
    __ok=0; __why="${__why}stub codex pid $cpid still alive after timeout+kill\n"
  fi
}

# codex-sched-wrapper-killed — the wrapper process itself (not codex, not the watchdog) is sent
# TERM mid-run (simulating launchd unloading the job, or an operator/logout): outcome=died-mid-run,
# exit 1, and — the actual point of this case — the launched codex stub does not survive it. Uses
# the hang-long codex stub (a real window to signal the WRAPPER's own pid while codex is still
# running, and a natural exit far past this case's own bounded poll — see build_stub_sched_codex's
# own header for why — so the mutant below can't be masked by the stub simply outliving the
# wrapper and running out its own sleep). Launched via sched_launch (#463) rather than run_sched, so
# this case keeps control of when the wrapper is signalled; sched_await_file/sched_collect/
# sched_await_dead give the pid-file wait, the wrapper-exit wait, and the survivor poll each their
# own active deadline instead of the old bare `wait`/ad hoc slice-counted loops. Does not check the
# watchdog's own poll sleep: a `sleep 1` slice outliving the watchdog by up to a second is the
# accepted, self-ending behaviour the watchdog's own design now has, not a leak this case means to
# catch (see codex-sched-wrapper-killed-forwards-term for the codex-side kill sequence this case
# doesn't itself probe).
# mutant:427-wrapper-signal-trap — bin: delete both `trap '...' TERM`/`trap '...' INT` lines
#   installing on_wrapper_signal. Killed here: with no trap, the default TERM disposition kills the
#   wrapper outright, leaving the codex stub alive.
case_codex_sched_wrapper_killed() {
  mk_sched sched-wrapper-killed
  build_stub_sched_codex "$sched_stub" hang-long
  build_stub_sched_gh "$sched_stub" ok

  sched_launch "$sched_stub:$PATH" TBF_CODEX_RUN_TIMEOUT=30 TBF_CODEX_RUN_KILL_GRACE=3 --

  if ! sched_await_file "$sched_stub/codex.pid" 10; then
    __ok=0; __why="${__why}the codex stub never started — can't exercise a mid-run kill\n"
    kill_tree "$sched_pid"
    wait "$sched_pid" 2>/dev/null
    return
  fi
  local codex_stub_pid
  codex_stub_pid="$(cat "$sched_stub/codex.pid")"

  kill -TERM "$sched_pid" 2>/dev/null
  sched_collect 12
  $deadline_overran && return

  expect_rc 1
  expect_sched_out "outcome=died-mid-run"

  local survivors
  survivors="$(sched_await_dead 5 "$codex_stub_pid")"
  if [ -n "$survivors" ]; then
    __ok=0; __why="${__why}codex stub pid $codex_stub_pid still alive after the wrapper was killed\n"
    kill -9 $survivors 2>/dev/null
  fi
}

# codex-sched-wrapper-killed-forwards-term — the codex stub is in forwarder mode (models the real
# `codex` CLI: a launcher that spawns a native child and forwards SIGTERM to it). The wrapper
# itself is sent TERM mid-run; on_wrapper_signal must TERM codex_pid and then POLL for it to exit
# (up to $grace) before ever sending KILL, so the forwarder gets a real chance to run its own trap
# and kill its own child — the actual point of this case. Both the forwarder stub itself and its
# child must be gone. The stub's trap pauses before it forwards (see build_stub_sched_codex), so
# only a real grace poll, never a KILL sent just after TERM, lets it finish. Same
# sched_launch/sched_await_file/sched_collect/sched_await_dead shape as codex-sched-wrapper-killed
# above.
# mutant:427-wrapper-kill-immediate — bin: on_wrapper_signal's TERM-then-poll-then-KILL sequence
#   collapses back to an immediate TERM followed by an immediate KILL. Killed here: the KILL lands
#   while the forwarder's TERM trap is still in its fixed pause, before it has forwarded, so its
#   child (the simulated native binary) survives, however the wrapper is scheduled between its two
#   signals.
# mutant:560-wrapper-kill-short-pause — bin: the same collapse, but with a fixed 'sleep 0.1' between
#   the TERM and the KILL. Killed here only because the forwarder's 0.5s pause outlasts that sleep:
#   the KILL still lands before the trap forwards, so the child survives. With the stub's pause
#   removed, the trap forwards within that sleep and this mutant survives, so this record is what
#   pins the pause.
case_codex_sched_wrapper_killed_forwards_term() {
  mk_sched sched-wrapper-forward
  build_stub_sched_codex "$sched_stub" forwarder
  build_stub_sched_gh "$sched_stub" ok

  sched_launch "$sched_stub:$PATH" TBF_CODEX_RUN_TIMEOUT=30 TBF_CODEX_RUN_KILL_GRACE=3 --

  if ! sched_await_file "$sched_stub/forwarder-child.pid" 10; then
    __ok=0; __why="${__why}the forwarder stub never started its own child — can't exercise this\n"
    kill_tree "$sched_pid"
    wait "$sched_pid" 2>/dev/null
    return
  fi
  local codex_stub_pid child_pid
  codex_stub_pid="$(cat "$sched_stub/codex.pid")"
  child_pid="$(cat "$sched_stub/forwarder-child.pid")"

  kill -TERM "$sched_pid" 2>/dev/null
  sched_collect 12
  $deadline_overran && return

  expect_rc 1
  expect_sched_out "outcome=died-mid-run"

  local survivors
  survivors="$(sched_await_dead 5 "$codex_stub_pid" "$child_pid")"
  case " $survivors " in
    *" $codex_stub_pid "*)
      __ok=0; __why="${__why}forwarder stub pid $codex_stub_pid still alive after the wrapper was killed\n" ;;
  esac
  case " $survivors " in
    *" $child_pid "*)
      __ok=0; __why="${__why}forwarder's own child pid $child_pid still alive after the wrapper was killed\n" ;;
  esac
  [ -n "$survivors" ] && kill -9 $survivors 2>/dev/null
}

# codex-sched-wrapper-killed-noterm — the codex stub ignores TERM outright (its own disposition set
# to ignore, inherited across its own exec), so unlike codex-sched-wrapper-killed's plain hang stub
# (which dies to TERM alone), only on_wrapper_signal's own post-grace KILL can end it — the actual
# point of this case: codex-sched-wrapper-killed and codex-sched-wrapper-killed-forwards-term both
# use stubs that already die to TERM, so neither one actually exercises this KILL line. Uses the
# hang-noterm-long stub (60s, longer than the bounded wrapper-exit wait below) so bumping into the
# stub's own natural exit is never mistaken for an actual kill. Same sched_launch/sched_await_file/
# sched_collect/sched_await_dead shape as the two cases above; sched_collect's own 12s deadline is
# what now catches a handler that never escalates to KILL, replacing the old ad hoc 20s slice-counted
# wait.
# mutant:427-wrapper-grace-ignored — bin: on_wrapper_signal's grace deadline is pushed far past the
#   stub's own natural hang, so the handler never reaches its KILL. Killed here: the wrapper is still
#   running past sched_collect's own 12s deadline, so this case ends via that overrun instead of
#   reaching its own assertions.
case_codex_sched_wrapper_killed_noterm() {
  mk_sched sched-wrapper-noterm
  build_stub_sched_codex "$sched_stub" hang-noterm-long
  build_stub_sched_gh "$sched_stub" ok

  sched_launch "$sched_stub:$PATH" TBF_CODEX_RUN_TIMEOUT=30 TBF_CODEX_RUN_KILL_GRACE=3 --

  if ! sched_await_file "$sched_stub/codex.pid" 10; then
    __ok=0; __why="${__why}the codex stub never started — can't exercise a mid-run kill\n"
    kill_tree "$sched_pid"
    wait "$sched_pid" 2>/dev/null
    return
  fi
  local codex_stub_pid
  codex_stub_pid="$(cat "$sched_stub/codex.pid")"

  kill -TERM "$sched_pid" 2>/dev/null
  sched_collect 12
  $deadline_overran && return

  expect_rc 1
  expect_sched_out "outcome=died-mid-run"

  local survivors
  survivors="$(sched_await_dead 5 "$codex_stub_pid")"
  if [ -n "$survivors" ]; then
    __ok=0; __why="${__why}TERM-ignoring codex stub pid $codex_stub_pid still alive after the wrapper was killed — post-grace KILL did not run\n"
    kill -9 $survivors 2>/dev/null
  fi
}

# codex-sched-timeout-invalid — TBF_CODEX_RUN_TIMEOUT=abc, then =0, then TBF_CODEX_RUN_KILL_GRACE
# =abc, then =0, then TBF_CODEX_RUN_TIMEOUT=08, then TBF_CODEX_RUN_KILL_GRACE=08: all six give
# preflight-failed reason=bad-timeout, exit 1, no argc (codex never runs in any of the six). The two
# "08" sub-runs come last on purpose: "08" passes the digits-only and "-gt 0" checks, but bash
# arithmetic reads it as octal, so the watchdog (RUN_TIMEOUT) and its post-TERM poll /
# on_wrapper_signal (KILL_GRACE) would abort and leave codex unbounded; under a mutant a launched
# codex stub writes argc, so keeping them last keeps the earlier sub-runs' no-argc checks readable.
# mutant:460-grace-leading-zero-accepted — the leading-zero rejection arm for $grace (`0?*) finish
#   preflight-failed bad-timeout ;;`) deleted: the TBF_CODEX_RUN_KILL_GRACE=08 sub-run now passes
#   preflight step 2, so the run no longer ends preflight-failed reason=bad-timeout with exit 1.
case_codex_sched_timeout_invalid() {
  mk_sched sched-timeout-invalid
  build_stub_sched_codex "$sched_stub" complete
  build_stub_sched_gh "$sched_stub" ok

  run_sched "$sched_stub:$PATH" TBF_CODEX_RUN_TIMEOUT=abc --
  expect_rc 1
  expect_sched_out "outcome=preflight-failed reason=bad-timeout"
  expect_no_file "$sched_stub/argc"

  run_sched "$sched_stub:$PATH" TBF_CODEX_RUN_TIMEOUT=0 --
  expect_rc 1
  expect_sched_out "outcome=preflight-failed reason=bad-timeout"
  expect_no_file "$sched_stub/argc"

  run_sched "$sched_stub:$PATH" TBF_CODEX_RUN_KILL_GRACE=abc --
  expect_rc 1
  expect_sched_out "outcome=preflight-failed reason=bad-timeout"
  expect_no_file "$sched_stub/argc"

  run_sched "$sched_stub:$PATH" TBF_CODEX_RUN_KILL_GRACE=0 --
  expect_rc 1
  expect_sched_out "outcome=preflight-failed reason=bad-timeout"
  expect_no_file "$sched_stub/argc"

  run_sched "$sched_stub:$PATH" TBF_CODEX_RUN_TIMEOUT=08 --
  expect_rc 1
  expect_sched_out "outcome=preflight-failed reason=bad-timeout"
  expect_no_file "$sched_stub/argc"

  run_sched "$sched_stub:$PATH" TBF_CODEX_RUN_KILL_GRACE=08 --
  expect_rc 1
  expect_sched_out "outcome=preflight-failed reason=bad-timeout"
  expect_no_file "$sched_stub/argc"
}

# codex-sched-await-short-circuit — pins sched_await_file's own "OR until $sched_pid has already
# exited" short circuit directly: launches a wrapper that fails preflight validation and exits
# almost immediately (TBF_CODEX_RUN_TIMEOUT=abc, the same shape as codex-sched-timeout-invalid
# above), then calls sched_await_file on a file this run never writes, with a full 10s budget, and
# asserts it returns false well before that budget elapses — not merely that it eventually returns
# false once the deadline itself is reached.
# mutant:463-doctor-sched-await-no-shortcircuit — sched_await_file's own `&& kill -0 "$sched_pid"`
#   clause dropped from its poll condition: the loop can no longer notice the wrapper has already
#   exited, so it waits out its own full SECS budget regardless.
case_codex_sched_await_file_short_circuit() {
  mk_sched sched-await-short-circuit
  build_stub_sched_codex "$sched_stub" complete
  build_stub_sched_gh "$sched_stub" ok

  sched_launch "$sched_stub:$PATH" TBF_CODEX_RUN_TIMEOUT=abc --
  local t0=$SECONDS found
  if sched_await_file "$sched_stub/never-appears" 10; then
    found=true
  else
    found=false
  fi
  local elapsed=$((SECONDS - t0))
  sched_collect 5
  $deadline_overran && return

  if [ "$found" != false ]; then
    __ok=0; __why="${__why}sched_await_file reported the file present when it was never written\n"
  fi
  if [ "$elapsed" -ge 8 ]; then
    __ok=0; __why="${__why}sched_await_file took ${elapsed}s to return -- should have noticed the wrapper had already exited well before its own 10s budget\n"
  fi
}

# codex-sched-prune — 101 pre-created stamp-shaped run directories, one non-matching FILE
# (notes.txt), and two non-matching DIRECTORIES that both sort lexically before every stamp
# ("0-manual", entirely the wrong shape, and "19990101T000000Z-abc", the right date shape but a
# non-digit pid suffix) directly under runs/. After one completed run: exactly 100 stamp-shaped
# directories remain, the two lexically oldest FAKE STAMP ones are gone, the new run's own
# directory survives, and notes.txt plus both non-matching directories are untouched — proving the
# name filter, not merely a directory head-count, decides what is prunable.
# mutant:427-prune-filter — bin: the whole two-stage name filter in prune_runs collapses to
#   `*)` (every directory counts as a run, no digits-only-suffix check). Killed here: both
#   non-matching decoys — sorting before every real stamp — are wrongly swept away as "the oldest".
# mutant:443-prune-gh-out-kept — bin: prune_runs' own rm -f list drops
#   "$runs_root/$old/gh.out": the oldest fake dir's own leftover gh.out (seeded below, #443) then
#   blocks its rmdir, so that directory survives pruning instead of being swept away.
case_codex_sched_prune() {
  mk_sched sched-prune
  build_stub_sched_codex "$sched_stub" complete
  build_stub_sched_gh "$sched_stub" ok

  mkdir -p "$sched_common/trail-blazer/runs"
  local i=1 tf stamp
  while [ "$i" -le 101 ]; do
    tf="$(printf '%06d' "$i")"
    stamp="20000101T${tf}Z-1"
    mkdir -p "$sched_common/trail-blazer/runs/$stamp"
    printf 'outcome=completed\n' > "$sched_common/trail-blazer/runs/$stamp/record.txt"
    i=$((i + 1))
  done
  # #443: the oldest fake run dir also carries a leftover gh.out, the same shape a timed-out
  # tracking call can leave behind — prune_runs must remove it too, or rmdir on this directory
  # fails and it survives pruning it should not.
  : > "$sched_common/trail-blazer/runs/20000101T000001Z-1/gh.out"
  printf 'not a run dir\n' > "$sched_common/trail-blazer/runs/notes.txt"
  mkdir -p "$sched_common/trail-blazer/runs/0-manual"
  mkdir -p "$sched_common/trail-blazer/runs/19990101T000000Z-abc"

  run_sched "$sched_stub:$PATH" --
  expect_rc 0
  expect_sched_out "outcome=completed"

  local remaining_stamped=0 d name suffix new_rd
  for d in "$sched_common/trail-blazer/runs"/*; do
    [ -d "$d" ] || continue
    name="${d##*/}"
    case "$name" in
      [0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9]T[0-9][0-9][0-9][0-9][0-9][0-9]Z-*)
        suffix="${name##*-}"
        case "$suffix" in
          ''|*[!0-9]*) : ;;
          *) remaining_stamped=$((remaining_stamped + 1)) ;;
        esac
        ;;
    esac
  done
  [ "$remaining_stamped" = "100" ] \
    || { __ok=0; __why="${__why}expected exactly 100 stamp-shaped dirs, got $remaining_stamped\n"; }
  new_rd="$(sched_run_dir)"
  [ -d "$new_rd" ] || { __ok=0; __why="${__why}the new run's own directory is missing after pruning\n"; }
  [ -f "$sched_common/trail-blazer/runs/notes.txt" ] \
    || { __ok=0; __why="${__why}notes.txt (non-matching file) was removed\n"; }
  [ -d "$sched_common/trail-blazer/runs/0-manual" ] \
    || { __ok=0; __why="${__why}0-manual (non-matching directory) was removed\n"; }
  [ -d "$sched_common/trail-blazer/runs/19990101T000000Z-abc" ] \
    || { __ok=0; __why="${__why}19990101T000000Z-abc (non-digit-suffix directory) was removed\n"; }
  [ -d "$sched_common/trail-blazer/runs/20000101T000001Z-1" ] \
    && { __ok=0; __why="${__why}oldest fake dir 000001 still present\n"; }
  [ -d "$sched_common/trail-blazer/runs/20000101T000002Z-1" ] \
    && { __ok=0; __why="${__why}oldest fake dir 000002 still present\n"; }
}

# codex-sched-own-dir — a decoy directory first on PATH shadows harness-stop.sh, harness-lock.sh
# and codex-setup.sh, each touching a sentinel and exiting in a way that would block the run.
# Result: completed, and the sentinel is never created — siblings are resolved only from the
# wrapper's own directory, never PATH.
case_codex_sched_own_dir() {
  mk_sched sched-own-dir
  build_stub_sched_codex "$sched_stub" complete
  build_stub_sched_gh "$sched_stub" ok

  local decoy="$tmpbase/sched-own-dir-decoy"
  mkdir -p "$decoy"
  local sentinel="$tmpbase/sched-own-dir-sentinel-hit"
  rm -f "$sentinel"
  local name
  for name in harness-stop.sh harness-lock.sh codex-setup.sh; do
    {
      printf '#!%s\n' "$bash_bin"
      printf ': > %q\n' "$sentinel"
      printf 'exit 9\n'
    } > "$decoy/$name"
    chmod +x "$decoy/$name"
  done

  run_sched "$decoy:$sched_stub:$PATH" --
  expect_rc 0
  expect_sched_out "outcome=completed"
  [ -e "$sentinel" ] && { __ok=0; __why="${__why}a decoy sibling on PATH was executed\n"; }
}

# codex-sched-usage — --help exits 0 naming usage:; --bogus exits 2; outside a repo
# (GIT_CEILING_DIRECTORIES) exits 2 with no trail-blazer directory created anywhere; a closed farm
# with no git exits 2.
case_codex_sched_usage() {
  mk_sched sched-usage
  build_stub_sched_codex "$sched_stub" complete
  build_stub_sched_gh "$sched_stub" ok

  run_sched "$sched_stub:$PATH" -- --help
  expect_rc 0
  expect_sched_out "usage:"

  run_sched "$sched_stub:$PATH" -- --bogus
  expect_rc 2

  local nogit="$tmpbase/sched-usage-nogit"
  mkdir -p "$nogit/home"
  (
    cd "$nogit" &&
    unset CLAUDE_PID &&
    env HOME="$nogit/home" GIT_CEILING_DIRECTORIES="$tmpbase" PATH="$sched_stub:$PATH" \
      TMPDIR="$sched_tmpdir" "$bash_bin" "$sched_plugin/bin/codex-scheduled-run.sh"
  ) >"$tmpbase/sched-nogit-out" 2>"$tmpbase/sched-nogit-err"
  doctor_rc=$?
  sched_out="$(cat "$tmpbase/sched-nogit-out")"
  sched_err="$(cat "$tmpbase/sched-nogit-err")"
  doctor_out="OUT: $sched_out
ERR: $sched_err"
  expect_rc 2
  [ -d "$nogit/trail-blazer" ] && { __ok=0; __why="${__why}a runs directory was created outside a repo\n"; }

  local farm nogit2
  farm="$(mk_farm "$tmpbase/sched-usage-farm" git)"
  nogit2="$tmpbase/sched-usage-nogit2"
  mkdir -p "$nogit2/home"
  (
    cd "$nogit2" &&
    unset CLAUDE_PID &&
    env HOME="$nogit2/home" PATH="$farm" TMPDIR="$sched_tmpdir" "$bash_bin" "$sched_plugin/bin/codex-scheduled-run.sh"
  ) >"$tmpbase/sched-nogit2-out" 2>"$tmpbase/sched-nogit2-err"
  doctor_rc=$?
  sched_out="$(cat "$tmpbase/sched-nogit2-out")"
  sched_err="$(cat "$tmpbase/sched-nogit2-err")"
  doctor_out="OUT: $sched_out
ERR: $sched_err"
  expect_rc 2
}

# --- codex scheduled run failure tracking (I3, #428) --------------------------------------------
# bin/codex-scheduled-run.sh's own de-duplicated needs-human tracking issue: every case here uses
# build_stub_sched_gh's subcommand-aware "ok"/"list-only" modes (never harness-stop.sh's own
# "issue list" call as a stand-in for the failure-tracking step's own calls) and is named
# codex-track-* — outside the codex-sched- substring the #427 mutant records filter on (plan
# ADVISORY Q8), so those records' measured sets aren't widened by anything added here.

# codex-track-first-failure — a first failure with no prior tracking state: exactly one
# `issue create labels=needs-human,no-plan` and no `issue view`, tracking state issue=101/
# streak=failing, record.txt's tracking=created/tracking-issue=101, and an issue body built only
# from wrapper-generated fields (outcome, run id, record path, exit status) with no usage-limit
# hint (the codex stub's own stderr never mentions one).
# mutant:428-tracking-stdin-inherited — bin: bounded_run's own capture-mode launch line's trailing
#   `< /dev/null` becomes `<&0` (#443 — bounded_run now runs every tracking gh call, so the mutant
#   moves from track_create's own former inline redirect to this one shared site). The explicit
#   `<&0` form is needed because a dropped redirect is invisible on an async command in
#   non-interactive bash (#427 Q1). expect_track_stdin_empty catches the run_sched sentinel
#   reaching any recognised call this stub's "ok" mode captures; the "list-only" mode never
#   captures stdin, since it fails every tracking call before the recognised-call handler.
case_codex_track_first_failure() {
  mk_sched track-first-failure
  build_stub_sched_codex "$sched_stub" fail
  build_stub_sched_gh "$sched_stub" ok

  run_sched "$sched_stub:$PATH" --
  expect_rc 1
  expect_sched_out "outcome=failed reason=exit-1"

  local rd
  rd="$(sched_out_rd)"
  [ "$(head -1 "$rd/record.txt" 2>/dev/null)" = "outcome=failed" ] \
    || { __ok=0; __why="${__why}record.txt's first line is not outcome=failed\n"; }
  expect_run_record_line "$rd" "tracking=created"
  expect_run_record_line "$rd" "tracking-issue=101"
  expect_track_state_line "issue=101"
  expect_track_state_line "streak=failing"
  expect_track_calls_only_allowed
  expect_track_stdin_empty

  # gh.calls also carries one "issue list" line from harness-stop.sh's own preflight query, so the
  # assertion below counts the tracking step's own "issue create" call by pattern, not by comparing
  # the whole file.
  [ "$(grep -Fxc 'issue create labels=needs-human,no-plan' "$sched_stub/gh.calls" 2>/dev/null)" = "1" ] \
    || { __ok=0; __why="${__why}gh.calls expected exactly one issue create call: $(cat "$sched_stub/gh.calls" 2>/dev/null)\n"; }
  [ "$(grep -Fc 'issue view' "$sched_stub/gh.calls" 2>/dev/null)" = "0" ] \
    || { __ok=0; __why="${__why}gh.calls unexpectedly has an issue view call\n"; }

  local id body
  id="${rd##*/}"
  body="$(cat "$sched_stub/gh.body.1" 2>/dev/null)"
  case "$body" in
    *'Outcome: `failed`'*) : ;;
    *) __ok=0; __why="${__why}issue body missing Outcome: \`failed\`\n" ;;
  esac
  case "$body" in
    *"Run id: \`$id\`"*) : ;;
    *) __ok=0; __why="${__why}issue body missing the run id\n" ;;
  esac
  case "$body" in
    *"trail-blazer/runs/$id/record.txt"*) : ;;
    *) __ok=0; __why="${__why}issue body missing the record path\n" ;;
  esac
  case "$body" in
    *'Exit status: `1`'*) : ;;
    *) __ok=0; __why="${__why}issue body missing Exit status: \`1\`\n" ;;
  esac
  case "$body" in
    *usage-limit*) __ok=0; __why="${__why}issue body unexpectedly carries a usage-limit hint\n" ;;
  esac
}

# codex-track-repeat — a second failure while the tracked issue is still OPEN and streak=failing:
# exactly one `issue view 101`, no second create or comment, tracking state byte-identical,
# record.txt tracking=repeat — the de-duplication the issue title asks for.
# mutant:428-transition-dropped (required) — bin: the transition
#   `if [ "$st_streak" = failing ]; then` -> `if false; then`. Killed here: the repeat run wrongly
#   posts a second comment instead of doing nothing.
case_codex_track_repeat() {
  mk_sched track-repeat
  build_stub_sched_codex "$sched_stub" fail
  build_stub_sched_gh "$sched_stub" ok

  run_sched "$sched_stub:$PATH" --
  expect_rc 1
  local rd1
  rd1="$(sched_out_rd)"
  expect_run_record_line "$rd1" "tracking=created"

  local state_before
  state_before="$(cat "$sched_common/trail-blazer/scheduled-failure-issue" 2>/dev/null)"

  run_sched "$sched_stub:$PATH" --
  expect_rc 1
  local rd2
  rd2="$(sched_out_rd)"
  expect_run_record_line "$rd2" "tracking=repeat"

  local state_after
  state_after="$(cat "$sched_common/trail-blazer/scheduled-failure-issue" 2>/dev/null)"
  [ "$state_before" = "$state_after" ] \
    || { __ok=0; __why="${__why}tracking state changed on a repeat failure\n"; }

  # gh.calls also carries one "issue list" line per run from harness-stop.sh's own preflight query
  # — the assertions below count the tracking step's own calls by pattern, across both runs.
  [ "$(grep -Fxc 'issue view 101' "$sched_stub/gh.calls" 2>/dev/null)" = "1" ] \
    || { __ok=0; __why="${__why}gh.calls expected exactly one issue view 101 call: $(cat "$sched_stub/gh.calls" 2>/dev/null)\n"; }
  [ "$(grep -Fc 'issue create' "$sched_stub/gh.calls" 2>/dev/null)" = "1" ] \
    || { __ok=0; __why="${__why}gh.calls expected exactly one issue create call total (no second create on repeat)\n"; }
  [ "$(grep -Fc 'issue comment' "$sched_stub/gh.calls" 2>/dev/null)" = "0" ] \
    || { __ok=0; __why="${__why}gh.calls unexpectedly has an issue comment call\n"; }

  expect_track_calls_only_allowed
  expect_track_stdin_empty
}

# codex-track-closed — a failure whose tracked issue has since been closed: a new issue is created
# (issue=102) instead of commenting on the closed one.
# mutant:428-closed-reuse — bin: `OPEN)` -> `OPEN|CLOSED)`. Killed here: the run wrongly comments on
#   the closed issue instead of creating a new one.
case_codex_track_closed() {
  mk_sched track-closed
  build_stub_sched_codex "$sched_stub" fail
  build_stub_sched_gh "$sched_stub" ok

  run_sched "$sched_stub:$PATH" --
  expect_rc 1
  expect_track_state_line "issue=101"

  : > "$sched_stub/gh.closed.101"

  run_sched "$sched_stub:$PATH" --
  expect_rc 1
  local rd2
  rd2="$(sched_out_rd)"
  expect_run_record_line "$rd2" "tracking=created"
  expect_run_record_line "$rd2" "tracking-issue=102"
  expect_track_state_line "issue=102"
  expect_track_state_line "streak=failing"

  expect_track_calls_only_allowed
  expect_track_stdin_empty
}

# codex-track-recovery — fail (creates 101); complete (one issue comment 101 starting "Recovered:",
# streak=recovered, tracking=recovered); complete again (no new gh call at all, tracking=none); fail
# again (issue view then issue comment 101 carrying a "Failing again after a recovery." lead, no
# create, streak=failing, tracking=commented).
# mutant:428-recovery-state-kept — bin: the post-recovery `write_track_state "$st_issue" recovered`
#   -> `:`. Killed here: the third run (complete, streak still "failing" in the on-disk state) wrongly
#   posts another recovery comment instead of making no gh call.
case_codex_track_recovery() {
  mk_sched track-recovery

  build_stub_sched_codex "$sched_stub" fail
  build_stub_sched_gh "$sched_stub" ok
  run_sched "$sched_stub:$PATH" --
  expect_rc 1
  local rd1
  rd1="$(sched_out_rd)"
  expect_run_record_line "$rd1" "tracking=created"
  expect_track_state_line "issue=101"
  expect_track_state_line "streak=failing"

  build_stub_sched_codex "$sched_stub" complete
  run_sched "$sched_stub:$PATH" --
  expect_rc 0
  local rd2
  rd2="$(sched_out_rd)"
  expect_run_record_line "$rd2" "tracking=recovered"
  expect_track_state_line "issue=101"
  expect_track_state_line "streak=recovered"
  # gh.calls also carries one "issue list" line per run from harness-stop.sh's own preflight query
  # — the assertions below count the tracking step's own calls by pattern, cumulative across runs.
  [ "$(grep -Fxc 'issue comment 101' "$sched_stub/gh.calls" 2>/dev/null)" = "1" ] \
    || { __ok=0; __why="${__why}gh.calls expected exactly one issue comment 101 call after recovery: $(cat "$sched_stub/gh.calls" 2>/dev/null)\n"; }
  [ "$(grep -Fc 'issue view' "$sched_stub/gh.calls" 2>/dev/null)" = "0" ] \
    || { __ok=0; __why="${__why}gh.calls unexpectedly has an issue view call after the first recovery\n"; }
  local body2
  body2="$(cat "$sched_stub/gh.body.2" 2>/dev/null)"
  case "$body2" in
    "Recovered:"*) : ;;
    *) __ok=0; __why="${__why}recovery comment body does not start with Recovered:: $body2\n" ;;
  esac

  run_sched "$sched_stub:$PATH" --
  expect_rc 0
  local rd3
  rd3="$(sched_out_rd)"
  expect_run_record_line "$rd3" "tracking=none"
  [ "$(grep -Fxc 'issue comment 101' "$sched_stub/gh.calls" 2>/dev/null)" = "1" ] \
    || { __ok=0; __why="${__why}a streak-free completed run made a new tracking gh call\n"; }

  build_stub_sched_codex "$sched_stub" fail
  run_sched "$sched_stub:$PATH" --
  expect_rc 1
  local rd4
  rd4="$(sched_out_rd)"
  expect_run_record_line "$rd4" "tracking=commented"
  expect_track_state_line "issue=101"
  expect_track_state_line "streak=failing"
  [ "$(grep -Fxc 'issue view 101' "$sched_stub/gh.calls" 2>/dev/null)" = "1" ] \
    || { __ok=0; __why="${__why}gh.calls expected exactly one issue view 101 call: $(cat "$sched_stub/gh.calls" 2>/dev/null)\n"; }
  [ "$(grep -Fxc 'issue comment 101' "$sched_stub/gh.calls" 2>/dev/null)" = "2" ] \
    || { __ok=0; __why="${__why}gh.calls expected exactly 2 issue comment 101 calls total\n"; }
  [ "$(grep -Fc 'issue create' "$sched_stub/gh.calls" 2>/dev/null)" = "1" ] \
    || { __ok=0; __why="${__why}a second issue create happened after a recovery\n"; }
  local body4
  body4="$(cat "$sched_stub/gh.body.3" 2>/dev/null)"
  case "$body4" in
    *"Failing again after a recovery."*) : ;;
    *) __ok=0; __why="${__why}post-recovery comment body missing the lead line\n" ;;
  esac
  case "$body4" in
    *"Outcome:"*) : ;;
    *) __ok=0; __why="${__why}post-recovery comment body missing Outcome:\n" ;;
  esac

  expect_track_calls_only_allowed
  expect_track_stdin_empty
}

# codex-track-forge-argv — a recorder wraps the "ok" gh stub (which answers as before) and logs each
# call's argument list as <arg><arg>..., a --body value as <BODY> (the body text carries the run id
# and times, but it must still be ONE argument: a split body would show as extra groups). Three
# runs, fail / complete / fail, over build_stub_sched_gh's own recovery path: every run makes the
# harness-stop.sh query first, then run 1 makes the one create (title, body, two labels in order),
# run 2 the recovery comment, run 3 the state view (7 arguments, --json state --jq .state) and the
# failing-again comment. Written green against the direct calls, kept green once they went through
# bin/forge.sh.
# mutant:693-codex-view-jq-dropped — the tracking view drops its --jq filter.
# mutant:693-codex-create-label-order — the create swaps its two --label values.
case_codex_track_forge_argv() {
  mk_sched track-forge-argv
  build_stub_sched_gh "$sched_stub" ok
  mv "$sched_stub/gh" "$sched_stub/gh.real"
  {
    printf '#!%s\n' "$bash_bin"
    printf 'log=%q\nreal=%q\n' "$sched_stub/.argv-calls" "$sched_stub/gh.real"
    cat <<'RECEOF'
{
  prev=""
  for a in "$@"; do
    if [ "$prev" = "--body" ]; then printf '<BODY>'; else printf '<%s>' "$a"; fi
    prev="$a"
  done
  printf '\n'
} >> "$log"
exec "$real" "$@"
RECEOF
  } > "$sched_stub/gh"
  chmod +x "$sched_stub/gh"

  build_stub_sched_codex "$sched_stub" fail
  run_sched "$sched_stub:$PATH" --
  expect_rc 1
  expect_run_record_line "$(sched_out_rd)" "tracking=created"
  build_stub_sched_codex "$sched_stub" complete
  run_sched "$sched_stub:$PATH" --
  expect_rc 0
  build_stub_sched_codex "$sched_stub" fail
  run_sched "$sched_stub:$PATH" --
  expect_rc 1
  expect_run_record_line "$(sched_out_rd)" "tracking=commented"

  local stopq='<issue><list><--label><harness-stop><--state><open><--json><number,title,url><--limit><20>'
  local want actual
  want="$stopq
<issue><create><--title><Scheduled Codex runs are failing><--body><BODY><--label><needs-human><--label><no-plan>
$stopq
<issue><comment><101><--body><BODY>
$stopq
<issue><view><101><--json><state><--jq><.state>
<issue><comment><101><--body><BODY>"
  actual="$(cat "$sched_stub/.argv-calls" 2>/dev/null || true)"
  [ "$actual" = "$want" ] \
    || { __ok=0; __why="${__why}argv log differs:\n--- expected\n$want\n--- actual\n$actual\n"; }
}

# codex-track-forge-own-dir — a decoy forge.sh earlier on PATH, which would touch a sentinel and
# fail, is never run: the tracking calls reach forge.sh from the wrapper's own directory only, so
# the failing run still records tracking=created and the sentinel never appears.
# mutant:693-codex-forge-from-path — the wrapper looks forge.sh up on PATH.
case_codex_track_forge_own_dir() {
  mk_sched track-forge-own-dir
  build_stub_sched_codex "$sched_stub" fail
  build_stub_sched_gh "$sched_stub" ok

  local decoy="$tmpbase/track-forge-own-dir-decoy"
  mkdir -p "$decoy"
  local sentinel="$tmpbase/track-forge-own-dir-sentinel-hit"
  rm -f "$sentinel"
  {
    printf '#!%s\n' "$bash_bin"
    printf ': > %q\n' "$sentinel"
    printf 'exit 9\n'
  } > "$decoy/forge.sh"
  chmod +x "$decoy/forge.sh"

  run_sched "$decoy:$sched_stub:$PATH" --
  expect_rc 1
  expect_run_record_line "$(sched_out_rd)" "tracking=created"
  [ -e "$sentinel" ] && { __ok=0; __why="${__why}a decoy forge.sh on PATH was executed\n"; }
}

# codex-track-forge-pinned — the forge backend chosen at preflight is the one the tracking calls use,
# even when the session edits the repository's CLAUDE.md. The fixture repository has a github.com
# origin and HARNESS_FORGE empty, so preflight picks github from the origin; the codex stub then
# appends a Forge section naming gitlab and fails. With the backend pinned the failing run still
# creates its tracking issue; without it the tracking call would re-read CLAUDE.md, find gitlab,
# and record tracking=failed:create-failed.
# mutant:693-codex-forge-pin-dropped — the wrapper no longer exports the backend it recorded.
case_codex_track_forge_pinned() {
  mk_sched track-forge-pinned
  ( cd "$sched_repo" && git remote add origin https://github.com/o/r.git ) >/dev/null 2>&1
  build_stub_sched_codex "$sched_stub" fail-forge-edit
  build_stub_sched_gh "$sched_stub" ok

  run_sched "$sched_stub:$PATH" HARNESS_FORGE= --
  expect_rc 1
  expect_run_record_line "$(sched_out_rd)" "tracking=created"
  expect_track_state_line "issue=101"
  grep -qF -- 'host: gitlab' "$sched_top/CLAUDE.md" \
    || { __ok=0; __why="${__why}the stub did not edit CLAUDE.md, so the case proves nothing\n"; }
}

# codex-track-gh-fail — gh answers only "issue list" (the list-only stub); every failure-tracking
# call itself fails: (a) a first failure's own `issue create` -> tracking=failed:create-failed, exit
# 3, no state file, record.txt keeps outcome=failed first, a stderr line names the failure, and the
# last stdout line is still the outcome=/reason=/record= summary; (b) a seeded failing streak plus a
# completed run's own `issue comment` -> tracking=failed:comment-failed, exit 3, state byte-
# identical; (c) a seeded failing streak plus a failure's own `issue view` -> tracking=
# failed:view-failed, exit 3, no create call.
# mutant:428-gh-fail-silent — bin: `case "$tracking" in failed:*) code=3 ;; esac` -> `:`, so a
#   run whose tracking value is `failed:*` keeps its ordinary 0/1 exit code instead of 3.
# mutant:443-capture-stderr-dropped — bin: bounded_run's own capture-mode launch gains a
#   `2>/dev/null`: the list-only stub's own "stub: gh tracking failure" stderr line no longer
#   reaches this wrapper's own stderr.
case_codex_track_gh_fail() {
  mk_sched track-gh-fail-create
  build_stub_sched_codex "$sched_stub" fail
  build_stub_sched_gh "$sched_stub" list-only

  run_sched "$sched_stub:$PATH" --
  expect_rc 3
  local rd
  rd="$(sched_out_rd)"
  [ "$(head -1 "$rd/record.txt" 2>/dev/null)" = "outcome=failed" ] \
    || { __ok=0; __why="${__why}record.txt's first line is not outcome=failed\n"; }
  expect_run_record_line "$rd" "tracking=failed:create-failed"
  expect "tracking failed"
  expect "stub: gh tracking failure"
  local lastline
  lastline="$(printf '%s\n' "$sched_out" | tail -1)"
  case "$lastline" in
    "outcome=failed reason="*" record="*) : ;;
    *) __ok=0; __why="${__why}last stdout line is not the outcome/reason/record summary: $lastline\n" ;;
  esac
  expect_no_file "$sched_common/trail-blazer/scheduled-failure-issue"
  expect_track_calls_only_allowed
  expect_track_stdin_empty

  mk_sched track-gh-fail-comment
  build_stub_sched_codex "$sched_stub" complete
  build_stub_sched_gh "$sched_stub" list-only
  seed_track_state 555 failing
  local state_before state_after
  state_before="$(cat "$sched_common/trail-blazer/scheduled-failure-issue")"
  run_sched "$sched_stub:$PATH" --
  expect_rc 3
  rd="$(sched_out_rd)"
  expect_run_record_line "$rd" "tracking=failed:comment-failed"
  state_after="$(cat "$sched_common/trail-blazer/scheduled-failure-issue")"
  [ "$state_before" = "$state_after" ] \
    || { __ok=0; __why="${__why}tracking state changed after a failed recovery comment\n"; }
  expect_track_calls_only_allowed
  expect_track_stdin_empty

  mk_sched track-gh-fail-view
  build_stub_sched_codex "$sched_stub" fail
  build_stub_sched_gh "$sched_stub" list-only
  seed_track_state 555 failing
  run_sched "$sched_stub:$PATH" --
  expect_rc 3
  rd="$(sched_out_rd)"
  expect_run_record_line "$rd" "tracking=failed:view-failed"
  if [ -f "$sched_stub/gh.calls" ]; then
    case "$(cat "$sched_stub/gh.calls")" in
      *"issue create"*) __ok=0; __why="${__why}a create call happened despite an existing tracked issue\n" ;;
    esac
  fi
  expect_track_calls_only_allowed
  expect_track_stdin_empty
}

# codex-track-redaction — the launched codex's own stderr carries a fabricated "usage limit" phrase
# alongside a hostname sentinel and a second, unrelated secret sentinel: the tracking issue body
# gets the usage-limit hint, but gh.log and every gh.body.* carry none of the sentinels, the raw
# stderr phrase, or any of this fixture's own absolute paths.
# mutant:428-body-stderr-excerpt — bin: the hint line's own condition/body replaced with
#   a line that `cat`s stderr.log's content straight into the issue body. Killed here: the redacted
#   sentinels leak into gh.body.1.
case_codex_track_redaction() {
  mk_sched track-redaction
  build_stub_sched_codex "$sched_stub" fail-usage
  build_stub_sched_gh "$sched_stub" ok

  run_sched "$sched_stub:$PATH" --
  expect_rc 1

  local body
  body="$(cat "$sched_stub/gh.body.1" 2>/dev/null)"
  case "$body" in
    *usage-limit*) : ;;
    *) __ok=0; __why="${__why}issue body missing the usage-limit hint\n" ;;
  esac

  local f leaked content
  leaked=""
  for f in "$sched_stub/gh.log" "$sched_stub"/gh.body.*; do
    [ -f "$f" ] || continue
    content="$(cat "$f")"
    case "$content" in
      *TRACK-SENTINEL-HOST*|*SECRET-STDERR-SENTINEL*|*"stub: You've hit"*|*"$tmpbase"*|*"$sched_common"*|*"$sched_top"*)
        leaked="${leaked}${leaked:+ }$f"
        ;;
    esac
  done
  [ -z "$leaked" ] || { __ok=0; __why="${__why}gh.log/gh.body leaked a redacted value in: $leaked\n"; }

  expect_track_calls_only_allowed
  expect_track_stdin_empty
}

# codex-track-skipped — a seeded failing streak plus the local stop file: skipped-stop makes no
# failure-tracking gh call of its own — gh.calls holds only harness-stop.sh's own "issue list" —
# tracking state byte-identical, record.txt tracking=none.
case_codex_track_skipped() {
  mk_sched track-skipped
  build_stub_sched_codex "$sched_stub" complete
  build_stub_sched_gh "$sched_stub" ok
  seed_track_state 777 failing
  mkdir -p "$sched_common/trail-blazer"
  touch "$sched_common/trail-blazer/stop"

  local state_before
  state_before="$(cat "$sched_common/trail-blazer/scheduled-failure-issue")"

  run_sched "$sched_stub:$PATH" --
  expect_rc 0
  expect_sched_out "outcome=skipped-stop reason=stop"
  expect_record_line "tracking=none"

  local state_after
  state_after="$(cat "$sched_common/trail-blazer/scheduled-failure-issue")"
  [ "$state_before" = "$state_after" ] \
    || { __ok=0; __why="${__why}tracking state changed on a skipped-stop run\n"; }

  expect_track_calls_only_allowed
  expect_track_stdin_empty
  local calls
  calls="$(cat "$sched_stub/gh.calls" 2>/dev/null)"
  [ "$calls" = "issue list" ] \
    || { __ok=0; __why="${__why}gh.calls expected to hold only issue list, got: $calls\n"; }
}

# codex-track-malformed-state — a tracking state file whose issue= value is non-digit (streak= is
# otherwise well-formed): read_track_state treats the whole file as unreadable/absent, with a
# stderr warning naming the state file, so the run creates a NEW issue exactly like the no-state
# case.
# mutant:428-malformed-state-narrowed — bin: read_track_state's own `''|*[!0-9]*) issue="" ;;` ->
#   `'') issue="" ;;` (only a truly EMPTY issue= is now rejected, a non-digit one is not). Killed
#   here: the run wrongly treats "issue=abc" as a valid tracked issue and calls
#   `gh issue view abc ...` instead of creating a new one — this stub's own digit check on `issue
#   view`'s third argument then makes that call itself fail as "unexpected", giving
#   tracking=failed:view-failed instead of tracking=created.
case_codex_track_malformed_state() {
  mk_sched track-malformed-state
  build_stub_sched_codex "$sched_stub" fail
  build_stub_sched_gh "$sched_stub" ok

  mkdir -p "$sched_common/trail-blazer"
  printf 'issue=abc\nstreak=failing\n' > "$sched_common/trail-blazer/scheduled-failure-issue"

  run_sched "$sched_stub:$PATH" --
  expect_rc 1
  local rd
  rd="$(sched_out_rd)"
  expect_run_record_line "$rd" "tracking=created"
  expect "unreadable tracking state file"
  expect_track_state_line "issue=101"
  expect_track_state_line "streak=failing"
  expect_track_calls_only_allowed
  expect_track_stdin_empty
}

# codex-track-state-write-failed — gh issue create succeeds, but the local state write itself then
# fails (trail-blazer/ made read-only after trail-blazer/runs/ already exists, so only
# write_track_state's own create-then-rename directly inside trail-blazer/ is affected): the
# created issue's number is still announced to this wrapper's own stderr and still lands in
# record.txt's own tracking-issue= line, tracking=failed:state-write-failed, exit 3, and no state
# file is ever written.
case_codex_track_state_write_failed() {
  mk_sched track-state-write-failed
  build_stub_sched_codex "$sched_stub" fail
  build_stub_sched_gh "$sched_stub" ok

  mkdir -p "$sched_common/trail-blazer/runs"
  chmod 555 "$sched_common/trail-blazer"

  run_sched "$sched_stub:$PATH" --
  expect_rc 3
  local rd
  rd="$(sched_out_rd)"
  expect_run_record_line "$rd" "tracking=failed:state-write-failed"
  expect_run_record_line "$rd" "tracking-issue=101"
  expect "created issue #101"
  expect "GitHub WAS updated"
  expect_no_file "$sched_common/trail-blazer/scheduled-failure-issue"
  expect_track_calls_only_allowed
  expect_track_stdin_empty

  chmod 755 "$sched_common/trail-blazer"
}

# --- codex scheduled run gh time bound (#443) ----------------------------------------------------
# bin/codex-scheduled-run.sh's own bounded_run: every `gh` call this wrapper makes (harness-stop.sh's
# preflight query, and each of the four failure-tracking calls) is bounded by TBF_CODEX_GH_TIMEOUT
# (default 120s), never left to hang the launchd job forever. Named codex-ghbound-*, deliberately
# outside the codex-sched-/codex-track- substrings those two mutant families filter on (plan
# ADVISORY Q8's own precedent), so those records' measured sets aren't widened by anything added
# here. Every hang case passes TBF_CODEX_GH_TIMEOUT=2 under a 15s SCHED_DEADLINE (#463), which now
# ends the run directly on overrun rather than merely arriving well before the gh stub's own 30s
# natural lifetime; each case still kills the orphaned gh.hang.pid process itself, since gh's own
# hang stub is a child the wrapper's own bounded_run reaches via the bound, not by outliving it.

# codex-ghbound-stop-hang — harness-stop.sh's own "gh issue list" preflight query hangs forever;
# TBF_CODEX_GH_TIMEOUT=2 bounds the whole harness-stop.sh invocation. harness-stop.sh has no signal
# trap of its own, so the wrapper's TERM ends it well inside the bound; the timeout folds into the
# existing exit-4 path (skipped-stop reason=stop-unknown) and codex is never launched.
# mutant:443-bound-deadline-ignored — bounded_run's own first poll loop's deadline check becomes an
#   always-true condition, so it never times out — this case (and every track-* hang case below)
#   never reaches the 2s bound's own clean timeout, so this case's own 15s SCHED_DEADLINE (#463)
#   kills the whole run as an overrun instead.
# mutant:443-stop-timeout-unmapped — a bounded harness-stop.sh timeout no longer maps to stop_rc=4:
#   its own TERM-killed exit status falls through to preflight-failed harness-stop-exit-<n> instead.
case_codex_ghbound_stop_hang() {
  mk_sched ghbound-stop-hang
  build_stub_sched_codex "$sched_stub" complete
  build_stub_sched_gh "$sched_stub" hang-list

  run_sched "$sched_stub:$PATH" SCHED_DEADLINE=15 TBF_CODEX_GH_TIMEOUT=2 --
  expect_rc 0
  expect_sched_out "outcome=skipped-stop reason=stop-unknown"
  expect_no_file "$sched_stub/argc"
  expect_record_line "tracking=none"

  local rd pf
  rd="$(sched_run_dir)"
  pf="$rd/preflight.log"
  case "$(cat "$pf" 2>/dev/null)" in
    *"did not finish within 2s"*) : ;;
    *) __ok=0; __why="${__why}preflight.log missing the timeout line: $(cat "$pf" 2>/dev/null)\n" ;;
  esac

  if [ -s "$sched_stub/gh.hang.pid" ]; then
    kill -9 "$(cat "$sched_stub/gh.hang.pid")" 2>/dev/null
  fi
}

# codex-ghbound-track-create — a first failure with no prior tracking state whose own `gh issue
# create` hangs forever: tracking=failed:create-timeout, exit 3 (overriding the ordinary 1), no
# state file ever written, and a stderr line saying GitHub may already have been updated. The hang
# stub is dead afterwards — proving KILL ran, since TERM alone is inherited-ignored inside `finish`.
# mutant:443-bound-kill-skipped — bounded_run's own post-grace KILL becomes a no-op: this case (and
#   the other two track-* cases below) never actually ends the hang stub, so it survives until this
#   case's own 15s SCHED_DEADLINE (#463) ends the whole run instead of the bound's own KILL.
# mutant:443-create-timeout-unmapped — track_create's own `if $bounded_timed_out; then` becomes
#   `if false; then`: the timeout falls through to the ordinary `gh_rc`/`create-failed` handling
#   instead of the create-timeout slug.
# mutant:443-gh-out-kept — bounded_run's own capture-mode `rm -f "$file"` becomes `:`: the run
#   directory's own gh.out survives this timed-out call (see codex-ghbound-env for the non-hung
#   half of this same mutant's proof).
case_codex_ghbound_track_create() {
  mk_sched ghbound-track-create
  build_stub_sched_codex "$sched_stub" fail
  build_stub_sched_gh "$sched_stub" hang-create

  run_sched "$sched_stub:$PATH" SCHED_DEADLINE=15 TBF_CODEX_GH_TIMEOUT=2 --
  expect_rc 3
  local rd
  rd="$(sched_out_rd)"
  [ "$(head -1 "$rd/record.txt" 2>/dev/null)" = "outcome=failed" ] \
    || { __ok=0; __why="${__why}record.txt's first line is not outcome=failed\n"; }
  expect_run_record_line "$rd" "tracking=failed:create-timeout"
  local lastline
  lastline="$(printf '%s\n' "$sched_out" | tail -1)"
  case "$lastline" in
    "outcome=failed reason="*" record="*) : ;;
    *) __ok=0; __why="${__why}last stdout line is not the outcome/reason/record summary: $lastline\n" ;;
  esac
  expect "may already have been updated"
  expect_no_file "$sched_common/trail-blazer/scheduled-failure-issue"
  expect_no_file "$rd/gh.out"

  local hpid
  hpid="$(cat "$sched_stub/gh.hang.pid" 2>/dev/null)"
  if [ -z "$hpid" ]; then
    __ok=0; __why="${__why}gh.hang.pid was never written — the create call never reached the hang stub\n"
  elif kill -0 "$hpid" 2>/dev/null; then
    __ok=0; __why="${__why}gh hang pid $hpid still alive after the create-timeout — only KILL should end it\n"
    kill -9 "$hpid" 2>/dev/null
  fi
}

# codex-ghbound-track-view — a seeded failing streak whose own `gh issue view` hangs forever:
# tracking=failed:view-timeout, exit 3, no issue create call, tracking state byte-identical, and
# the generic "GitHub was not updated" stderr wording (view-timeout is not one of the
# may-already-have-been-updated slugs, since a read can't itself have mutated anything).
# mutant:443-view-timeout-unmapped — the view site's own `if $bounded_timed_out; then` becomes
#   `if false; then`: the timeout falls through to the ordinary `gh_rc`/`view-failed` handling.
case_codex_ghbound_track_view() {
  mk_sched ghbound-track-view
  build_stub_sched_codex "$sched_stub" fail
  build_stub_sched_gh "$sched_stub" hang-view
  seed_track_state 555 failing

  local state_before
  state_before="$(cat "$sched_common/trail-blazer/scheduled-failure-issue" 2>/dev/null)"

  run_sched "$sched_stub:$PATH" SCHED_DEADLINE=15 TBF_CODEX_GH_TIMEOUT=2 --
  expect_rc 3
  local rd
  rd="$(sched_out_rd)"
  expect_run_record_line "$rd" "tracking=failed:view-timeout"
  if [ -f "$sched_stub/gh.calls" ]; then
    case "$(cat "$sched_stub/gh.calls")" in
      *"issue create"*) __ok=0; __why="${__why}a create call happened despite a view timeout\n" ;;
    esac
  fi
  local state_after
  state_after="$(cat "$sched_common/trail-blazer/scheduled-failure-issue" 2>/dev/null)"
  [ "$state_before" = "$state_after" ] \
    || { __ok=0; __why="${__why}tracking state changed after a view timeout\n"; }
  expect "GitHub was not updated"

  local hpid
  hpid="$(cat "$sched_stub/gh.hang.pid" 2>/dev/null)"
  if [ -z "$hpid" ]; then
    __ok=0; __why="${__why}gh.hang.pid was never written — the view call never reached the hang stub\n"
  elif kill -0 "$hpid" 2>/dev/null; then
    __ok=0; __why="${__why}gh hang pid $hpid still alive after the view-timeout\n"
    kill -9 "$hpid" 2>/dev/null
  fi
}

# codex-ghbound-track-comment — two sub-runs, both against a hanging `gh issue comment`: (a) a
# seeded failing streak plus a completed run hangs on the RECOVERY comment site; (b) a fresh
# fixture with a seeded recovered streak plus a failure hangs on the FAILING-AGAIN comment site
# (its own preceding `gh issue view` still succeeds — OPEN — under hang-comment, since only the
# comment sub-command is intercepted). Both give tracking=failed:comment-timeout, exit 3
# (overriding 0 in (a)), tracking state byte-identical, and the hang stub dead afterwards.
# mutant:443-comment-timeout-wording-lost — `finish`'s own stderr case arm,
#   `failed:create-timeout|failed:comment-timeout)`, drops `failed:comment-timeout` from the
#   pattern: both sub-runs still get the right tracking=/exit-code slug, but the stderr wording
#   falls through to the generic "GitHub was not updated" line instead of "may already have been
#   updated" — only an assertion on the wording itself catches this.
case_codex_ghbound_track_comment() {
  mk_sched ghbound-track-comment-a
  build_stub_sched_codex "$sched_stub" complete
  build_stub_sched_gh "$sched_stub" hang-comment
  seed_track_state 555 failing

  local state_before_a
  state_before_a="$(cat "$sched_common/trail-blazer/scheduled-failure-issue" 2>/dev/null)"

  run_sched "$sched_stub:$PATH" SCHED_DEADLINE=15 TBF_CODEX_GH_TIMEOUT=2 --
  expect_rc 3
  local rd
  rd="$(sched_out_rd)"
  expect_run_record_line "$rd" "tracking=failed:comment-timeout"
  expect "may already have been updated"
  local state_after_a
  state_after_a="$(cat "$sched_common/trail-blazer/scheduled-failure-issue" 2>/dev/null)"
  [ "$state_before_a" = "$state_after_a" ] \
    || { __ok=0; __why="${__why}(a) tracking state changed after a comment timeout\n"; }
  local hpid_a
  hpid_a="$(cat "$sched_stub/gh.hang.pid" 2>/dev/null)"
  if [ -z "$hpid_a" ]; then
    __ok=0; __why="${__why}(a) gh.hang.pid was never written — the comment call never reached the hang stub\n"
  elif kill -0 "$hpid_a" 2>/dev/null; then
    __ok=0; __why="${__why}(a) gh hang pid $hpid_a still alive after the comment-timeout\n"
    kill -9 "$hpid_a" 2>/dev/null
  fi

  mk_sched ghbound-track-comment-b
  build_stub_sched_codex "$sched_stub" fail
  build_stub_sched_gh "$sched_stub" hang-comment
  seed_track_state 555 recovered

  local state_before_b
  state_before_b="$(cat "$sched_common/trail-blazer/scheduled-failure-issue" 2>/dev/null)"

  run_sched "$sched_stub:$PATH" SCHED_DEADLINE=15 TBF_CODEX_GH_TIMEOUT=2 --
  expect_rc 3
  rd="$(sched_out_rd)"
  expect_run_record_line "$rd" "tracking=failed:comment-timeout"
  expect "may already have been updated"
  local state_after_b
  state_after_b="$(cat "$sched_common/trail-blazer/scheduled-failure-issue" 2>/dev/null)"
  [ "$state_before_b" = "$state_after_b" ] \
    || { __ok=0; __why="${__why}(b) tracking state changed after a comment timeout\n"; }
  local hpid_b
  hpid_b="$(cat "$sched_stub/gh.hang.pid" 2>/dev/null)"
  if [ -z "$hpid_b" ]; then
    __ok=0; __why="${__why}(b) gh.hang.pid was never written — the comment call never reached the hang stub\n"
  elif kill -0 "$hpid_b" 2>/dev/null; then
    __ok=0; __why="${__why}(b) gh hang pid $hpid_b still alive after the comment-timeout\n"
    kill -9 "$hpid_b" 2>/dev/null
  fi
}

# codex-ghbound-wrapper-killed — harness-stop.sh itself replaced with a stub that hangs (the
# codex-sched-stop-exit replaced-sibling idiom, combined with a real background hang, TBF_CODEX_GH_
# TIMEOUT=60 so the bound itself never fires): the wrapper process is sent TERM while its own
# bounded harness-stop.sh child is still running. on_wrapper_signal's own immediate KILL of
# $bounded_pid ends it well inside the wrapper's own kill grace — codex is never launched. Uses
# sched_launch/sched_await_file/sched_collect/sched_await_dead (#463), the same shared shape the
# codex-sched-wrapper-killed* family uses, with a 10s wrapper-exit bound (sched_collect 10).
# mutant:443-wrapper-bounded-orphaned — on_wrapper_signal's own bounded-child KILL line deleted:
#   the harness-stop.sh stub survives the wrapper being killed.
case_codex_ghbound_wrapper_killed() {
  mk_sched ghbound-wrapper-killed
  build_stub_sched_codex "$sched_stub" complete
  build_stub_sched_gh "$sched_stub" ok

  {
    printf '#!%s\n' "$bash_bin"
    printf 'dir=%q\n' "$sched_stub"
    printf 'real_sleep=%q\n' "$(command -v sleep)"
    cat <<'STUBEOF'
printf '%s' "$$" > "$dir/stop.pid"
# 30s: longer than this case's own pid-file wait (10s) + wrapper-exit wait (10s) + survivor poll
# (5s) combined (25s), so a skipped kill leaves this stub still alive when the survivor check runs,
# rather than its own natural exit being mistaken for the kill this case means to prove.
exec "$real_sleep" 30
STUBEOF
  } > "$sched_plugin/bin/harness-stop.sh"
  chmod +x "$sched_plugin/bin/harness-stop.sh"

  sched_launch "$sched_stub:$PATH" TBF_CODEX_RUN_TIMEOUT=30 TBF_CODEX_RUN_KILL_GRACE=5 TBF_CODEX_GH_TIMEOUT=60 --

  if ! sched_await_file "$sched_stub/stop.pid" 10; then
    __ok=0; __why="${__why}the harness-stop.sh stub never started — can't exercise a mid-preflight kill\n"
    kill_tree "$sched_pid"
    wait "$sched_pid" 2>/dev/null
    return
  fi
  local stop_stub_pid
  stop_stub_pid="$(cat "$sched_stub/stop.pid")"

  kill -TERM "$sched_pid" 2>/dev/null
  sched_collect 10
  $deadline_overran && return

  expect_rc 1
  expect_sched_out "outcome=died-mid-run reason=wrapper-signal-15"
  expect_no_file "$sched_stub/argc"

  local survivors
  survivors="$(sched_await_dead 5 "$stop_stub_pid")"
  if [ -n "$survivors" ]; then
    __ok=0; __why="${__why}harness-stop.sh stub pid $stop_stub_pid still alive after the wrapper was killed\n"
    kill -9 $survivors 2>/dev/null
  fi
}

# codex-ghbound-env — a local stop file set, four sequential runs against ONE fixture, each held to
# its own 15s SCHED_DEADLINE (#463): (a) no TBF_CODEX_GH_TIMEOUT override -> skipped-stop
# reason=stop, exit 0 — proving the 120s default validates AND that bounded_run returns as soon as
# harness-stop.sh itself exits, rather than waiting out the bound (the reaping assumption
# bounded_run's own header names) or this case's own deadline; (b) TBF_CODEX_GH_TIMEOUT=abc ->
# preflight-failed reason=bad-timeout, exit 1, tracking=created — the tracking step still runs to
# completion, proving the 120 fallback (gh_timeout stays the literal 120 default until step 1
# accepts an override) is what bounds it, not the invalid raw value, and its own gh.out is cleaned
# up after that ordinary (non-hung) capture call; (c) TBF_CODEX_GH_TIMEOUT=0 -> the same bad-timeout,
# tracking=repeat (against the state (b) just created) — the same 120 fallback bounds this call too;
# (d) TBF_CODEX_GH_TIMEOUT=08 -> the same bad-timeout, and codex is never launched (no argc) — a
# leading zero is rejected outright, before it can ever reach the digits-only/`-gt 0` checks or
# bash's own arithmetic inside bounded_run.
# mutant:443-gh-timeout-fallback — the literal `gh_timeout=120` global becomes
#   `gh_timeout="$gh_timeout_raw"`, losing the safe fallback while validation is still pending: (b)
#   aborts before ever reaching its own outcome line, and the state (b) would have written for (c)
#   to build on is never written.
# mutant:443-bound-waits-full — bounded_run's own first poll loop drops its `kill -0` check, so it
#   waits out the full bound even after its child has already exited: sub-run (a) then overruns its
#   own 15s SCHED_DEADLINE (#463) instead of returning promptly. codex-ghbound-wrapper-killed also
#   fails under this same mutant: once on_wrapper_signal KILLs the bounded harness-stop.sh stub,
#   `finish`'s own tracking-issue creation opens a fresh bounded_run call for `gh issue create` (an
#   "ok" stub that exits almost instantly), but this mutant stalls that call for the full 60s bound
#   too, so the wrapper process itself overruns that case's own 10s sched_collect wait for it to
#   exit.
# mutant:443-gh-out-kept — bounded_run's own capture-mode `rm -f "$file"` becomes `:`: sub-run (b)'s
#   own gh.out (an ordinary, non-hung capture call) survives (see codex-ghbound-track-create for
#   this same mutant's timed-out half).
case_codex_ghbound_env() {
  mk_sched ghbound-env
  build_stub_sched_codex "$sched_stub" complete
  build_stub_sched_gh "$sched_stub" ok
  mkdir -p "$sched_common/trail-blazer"
  touch "$sched_common/trail-blazer/stop"

  run_sched "$sched_stub:$PATH" SCHED_DEADLINE=15 --
  expect_rc 0
  expect_sched_out "outcome=skipped-stop reason=stop"

  local rd
  run_sched "$sched_stub:$PATH" SCHED_DEADLINE=15 TBF_CODEX_GH_TIMEOUT=abc --
  expect_rc 1
  expect_sched_out "outcome=preflight-failed reason=bad-timeout"
  rd="$(sched_out_rd)"
  expect_run_record_line "$rd" "tracking=created"
  expect_no_file "$rd/gh.out"

  run_sched "$sched_stub:$PATH" SCHED_DEADLINE=15 TBF_CODEX_GH_TIMEOUT=0 --
  expect_rc 1
  expect_sched_out "outcome=preflight-failed reason=bad-timeout"
  rd="$(sched_out_rd)"
  expect_run_record_line "$rd" "tracking=repeat"

  run_sched "$sched_stub:$PATH" SCHED_DEADLINE=15 TBF_CODEX_GH_TIMEOUT=08 --
  expect_rc 1
  expect_sched_out "outcome=preflight-failed reason=bad-timeout"
  expect_no_file "$sched_stub/argc"
}

# --- codex scheduled run PATH scrub (#444) --------------------------------------------------
# bin/codex-scheduled-run.sh's own startup PATH scrub, run before any external command. Every case
# here is named `codex-path-*` — deliberately outside the `codex-sched-`/`codex-track-` substrings
# every #427/#428 mutant record filters on (a filter with no leading "=" is a plain substring match,
# in dev/mutant-driver.sh's own name filter and this file's matches_filter alike) — so none of those
# records' measured sets widen.

# plant_path_trap DIR SENTINEL (#444) — writes a trap executable, under DIR, for each external
# command name the wrapper could plausibly reach through PATH before its own scrub runs (dirname,
# git — the two the scrub itself must beat — plus gh, jq, codex, node, and every other external
# command the rest of the script ever calls): each just touches SENTINEL (%q-quoted) and exits 0,
# never doing the real command's own job. A case plants this in a directory it expects the scrub to
# refuse or drop, then asserts SENTINEL is still absent afterward — proving the entry was never
# consulted, not merely that its own answer didn't matter.
plant_path_trap() {
  local dir="$1" sentinel="$2" name
  mkdir -p "$dir"
  for name in dirname git gh jq codex node date mkdir mv rm rmdir sort grep sed head uname ps cat sleep; do
    {
      printf '#!%s\n' "$bash_bin"
      printf ': > %q\n' "$sentinel"
      printf 'exit 0\n'
    } > "$dir/$name"
    chmod +x "$dir/$name"
  done
}

# expect_path_standard SENTINEL (#444) — the four checks every refused codex-path-* run shares:
# SENTINEL was never touched (the refused entry's own trap never ran), $sched_stub/argc was never
# written (codex itself was never launched — preflight stops at step 1, well before "launch"),
# stderr names the refusal, and the run's own outcome/exit code are exactly
# `preflight-failed reason=unsafe-path` / 1.
expect_path_standard() {
  local sentinel="$1"
  expect_no_file "$sentinel"
  expect_no_file "$sched_stub/argc"
  expect "refusing PATH entry"
  expect_sched_out "outcome=preflight-failed reason=unsafe-path"
  expect_rc 1
}

# codex-path-relative — (i) PATH=tools alone (no fallback, no `:`) refuses outright: no safe entry
# survives the scrub at all, so the wrapper exits 2 before ever creating a run directory. (ii)
# `../<name>-reltools`, a SIBLING of the fixture's own repo (so its resolved, physical location is
# not otherwise protected — not under the repo, a git directory, /tmp, or $TMPDIR): only the
# relative-spelling arm can refuse it, never the ancestor walk. (iii) a leading EMPTY PATH entry
# (`:$sched_stub:$PATH`), with the trap planted in the repo itself (the wrapper's own cwd) — proving
# an empty entry is refused outright as relative, never silently treated as "." the way an empty
# PATH component conventionally resolves in a plain command lookup. (ii) also asserts that the
# failure-tracking step still ran (`tracking=created`) through the scrubbed PATH's own gh. (iv) a
# TRAILING empty entry and (v) a DOUBLED `::` are refused the same way — the trailing field goes
# through the split loop's own last-field arm, not the `*:*` arm. (vi) a relative entry containing a
# space, together with an invalid TBF_CODEX_RUN_TIMEOUT: the refusal line names the entry in its
# `%q`-quoted spelling, and `reason=unsafe-path` still wins over bad-timeout (preflight step 1 runs
# first).
# mutant:444-relative-accepted — bin: the relative arm's own `path_refuse "$e"` call -> `:`. Killed
#   here: sub-cases (ii)/(iii) each stop setting path_unsafe for their own relative entry, so the run
#   never reports `reason=unsafe-path` and `expect "refusing PATH entry"` goes missing.
# mutant:444-scrub-not-applied — bin: `PATH="$path_safe"` -> `: "$path_safe"`. Killed across every
#   codex-path-* case (this one included): with the scrub's own result never applied, PATH stays
#   exactly as the fixture handed it to the wrapper, so every planted trap this whole section relies
#   on being unreachable would instead run.
case_codex_path_relative() {
  local name=path-relative
  mk_sched "$name"

  run_sched "tools" --
  expect_rc 2
  expect "no safe PATH entry"
  [ -d "$sched_common/trail-blazer/runs" ] \
    && { __ok=0; __why="${__why}a runs directory was created despite no safe PATH entry surviving\n"; }

  build_stub_sched_codex "$sched_stub" complete
  build_stub_sched_gh "$sched_stub" ok

  local reltools="$tmpbase/$name-reltools" sentinel="$tmpbase/$name-reltools-sentinel"
  plant_path_trap "$reltools" "$sentinel"
  run_sched "../$name-reltools:$sched_stub:$PATH" --
  expect_path_standard "$sentinel"
  expect_run_record_line "$(sched_out_rd)" "tracking=created"

  local leading_sentinel="$tmpbase/$name-leading-sentinel"
  plant_path_trap "$sched_repo" "$leading_sentinel"
  run_sched ":$sched_stub:$PATH" --
  expect_path_standard "$leading_sentinel"

  local trailing_sentinel="$tmpbase/$name-trailing-sentinel"
  plant_path_trap "$sched_repo" "$trailing_sentinel"
  run_sched "$sched_stub:$PATH:" --
  expect_path_standard "$trailing_sentinel"

  local doubled_sentinel="$tmpbase/$name-doubled-sentinel"
  plant_path_trap "$sched_repo" "$doubled_sentinel"
  run_sched "$sched_stub::$PATH" --
  expect_path_standard "$doubled_sentinel"

  run_sched "rel dir:$sched_stub:$PATH" TBF_CODEX_RUN_TIMEOUT=abc --
  expect "refusing PATH entry rel\\ dir"
  expect_sched_out "outcome=preflight-failed reason=unsafe-path"
  expect_rc 1
}

# codex-path-repo (ported from the former codex-track-unsafe-gh) — an entry at or inside the repo
# toplevel is refused however it's reached: (a) the plain in-toplevel path; (b) an upper-cased
# spelling of that same path — only when this fixture's own filesystem is actually case-insensitive
# (skipped, with a visible stderr note, on a case-sensitive one); (c) a symlink from OUTSIDE the
# toplevel pointing AT it; (d) the same plain path, but run from a SUBDIRECTORY of the repo
# (sched_cwd) — proving the work-tree root is discovered upward from the current directory, not
# taken to BE the current directory. All four share one planted-trap directory and one sentinel,
# since every spelling in this case names the very same physical location.
# mutant:444-toplevel-cwd-only — bin: `if [ -e "$path_walk/.git" ]; then path_top="$path_walk";
#   break; fi` -> `break`. Killed by sub-case (d): path_top would stay pinned to the subdirectory
#   itself (never walking up to find `.git`), so the repo-toplevel entry would no longer be an
#   ancestor of it and would wrongly survive.
# mutant:444-unsafe-step-dropped — bin: `$path_unsafe && finish preflight-failed unsafe-path` -> `:`.
#   Killed here (and by codex-path-common-dir/codex-path-tmp): the scrub still refuses the entry and
#   drops it from PATH, but preflight step 1 never reports it, so the run carries on past preflight
#   (every tool is still on the scrubbed PATH here) and never prints `reason=unsafe-path`.
case_codex_path_repo() {
  local name=path-repo
  mk_sched "$name"
  build_stub_sched_codex "$sched_stub" complete
  build_stub_sched_gh "$sched_stub" ok

  local tools="$sched_repo/tools" sentinel="$tmpbase/$name-trap-sentinel"
  plant_path_trap "$tools" "$sentinel"

  run_sched "$tools:$sched_stub:$PATH" --
  expect_path_standard "$sentinel"

  local upper_variant
  upper_variant="$(printf '%s' "$tools" | tr 'a-z' 'A-Z')"
  if [ "$upper_variant" != "$tools" ] && [ -d "$upper_variant" ] && [ "$upper_variant" -ef "$tools" ]; then
    run_sched "$upper_variant:$sched_stub:$PATH" --
    expect_path_standard "$sentinel"
  else
    echo "codex-path-repo: case-variant sub-case (b) skipped — this filesystem is case-sensitive ($upper_variant is not the same file as $tools)" >&2
  fi

  local symlink_dir="$tmpbase/$name-symlink"
  ln -s "$tools" "$symlink_dir"
  run_sched "$symlink_dir:$sched_stub:$PATH" --
  expect_path_standard "$sentinel"

  mkdir -p "$sched_repo/sub"
  sched_cwd="$sched_repo/sub"
  run_sched "$tools:$sched_stub:$PATH" --
  expect_path_standard "$sentinel"
  sched_cwd=""
}

# codex-path-common-dir (ported from the former codex-track-unsafe-gh-common-dir) — a `git worktree
# add` sibling shares the MAIN checkout's own git common dir but has its OWN, different toplevel, so
# a trap planted under the main checkout's `.git` sits outside the worktree's own toplevel yet
# inside the shared common dir; run from the worktree, it is refused anyway. The trap covers `git`
# and `dirname` — the two external commands the wrapper would otherwise reach first — so this proves
# the git-directory identity check (not the toplevel check, which can't see this location at all)
# fires before either one's first call.
# mutant:444-gitdir-unchecked — bin: `[ -f "$1/HEAD" ] && [ -d "$1/objects" ] && [ -d "$1/refs" ] &&
#   return 0` -> `false && return 0`. Killed here: this case's own trap sits outside the worktree's
#   toplevel, so only the git-directory identity check can catch it — with it gone, the entry
#   wrongly survives the scrub.
case_codex_path_common_dir() {
  local name=path-common-dir
  mk_sched "$name"
  build_stub_sched_codex "$sched_stub" complete
  build_stub_sched_gh "$sched_stub" ok

  local wt="$tmpbase/$name-wt"
  ( cd "$sched_repo" && git worktree add -q -b "$name-wt-branch" "$wt" ) >/dev/null 2>&1
  mkdir -p "$wt/home"
  # codex-setup.sh's own compatibility-layer files are uncommitted working-tree writes (run_cx
  # above wrote them only into $sched_repo's own working tree), so a freshly added worktree — a
  # checkout of tracked content only — starts without them; install them here too, independently,
  # so preflight step 4 (codex-setup.sh --check) sees "in sync" from the worktree exactly as it does
  # from the main checkout.
  run_cx "$sched_plugin" "$wt"

  local tools="$sched_common/$name-tools" sentinel="$tmpbase/$name-trap-sentinel"
  plant_path_trap "$tools" "$sentinel"

  local outfile errfile
  outfile="$(mktemp)"; errfile="$(mktemp)"
  (
    cd "$wt" &&
    unset CLAUDE_PID TBF_CODEX_RUN_TIMEOUT TBF_CODEX_RUN_KILL_GRACE &&
    env HOME="$wt/home" XDG_CONFIG_HOME="$wt/home/.config" GIT_CONFIG_NOSYSTEM=1 \
        PATH="$tools:$sched_stub:$PATH" TMPDIR="$sched_tmpdir" TBF_CODEX_RUN_TIMEOUT=20 \
        TBF_CODEX_RUN_KILL_GRACE=5 HARNESS_FORGE=github \
        "$bash_bin" "$sched_plugin/bin/codex-scheduled-run.sh"
  ) < "$sched_sentinel" > "$outfile" 2> "$errfile"
  doctor_rc=$?
  sched_out="$(cat "$outfile")"
  sched_err="$(cat "$errfile")"
  rm -f "$outfile" "$errfile"
  doctor_out="OUT: $sched_out
ERR: $sched_err"

  expect_path_standard "$sentinel"
}

# codex-path-tmp — an entry under `/tmp` or `$TMPDIR` is refused however it's spelled: (a) this
# fixture's own private stand-in for "/tmp" (sched_slashtmp_real), reached by its PHYSICAL path
# while the protected name on file (sched_slashtmp, the mk_sched seam rewrite) is a symlink to it —
# modelling macOS's own `/tmp` -> `/private/tmp` alias; (b) the very same directory, this time
# spelled THROUGH that symlink; (c) an entry under this fixture's own $TMPDIR (sched_tmpdir),
# checked independently of (a)/(b). The real, un-rewritten `/tmp` string is deliberately never
# exercised by any fixture — dev/doctor-tests.sh's own header names this as an honest, reviewable
# limit shared with every other sched fixture.
# mutant:444-tmpdir-unchecked — bin: drop `"${TMPDIR:-}" ` from path_dir_protected's own `for p
#   in` list. Killed by sub-case (c): an entry under $TMPDIR would no longer be checked at all.
case_codex_path_tmp() {
  local name=path-tmp
  mk_sched "$name"
  build_stub_sched_codex "$sched_stub" complete
  build_stub_sched_gh "$sched_stub" ok

  local real_bin="$sched_slashtmp_real/bin" sentinel_a="$tmpbase/$name-sentinel-a"
  plant_path_trap "$real_bin" "$sentinel_a"
  run_sched "$real_bin:$sched_stub:$PATH" --
  expect_path_standard "$sentinel_a"

  run_sched "$sched_slashtmp/bin:$sched_stub:$PATH" --
  expect_path_standard "$sentinel_a"

  local tmpdir_bin="$sched_tmpdir/bin" sentinel_c="$tmpbase/$name-sentinel-c"
  plant_path_trap "$tmpdir_bin" "$sentinel_c"
  run_sched "$tmpdir_bin:$sched_stub:$PATH" --
  expect_path_standard "$sentinel_c"
}

# codex-path-safe — the non-vacuity control, plus the default for a missing entry: (a) a PATH entry
# that doesn't resolve to anything is dropped SILENTLY (never flagged unsafe, never refused) — a run
# with only $sched_stub and a nonexistent leading entry still completes normally; (b) a symlink
# pointing AT $sched_stub, as the only stub entry, still lets the run complete, and the launched
# codex's own captured PATH (path.capture, off build_stub_sched_codex) names $sched_stub's PHYSICAL
# path, never the symlink's own spelling — proving a surviving entry is rewritten to its physical
# form before codex ever sees it, so a symlink an attacker re-points later after this scrub can't
# redirect a later lookup.
# mutant:444-missing-entry-flagged — bin: `[ -n "$d" ] || continue` -> `[ -n "$d" ] || { path_refuse
#   "$e"; continue; }` (adapted to the loop's own `last` handling). Killed by sub-case (a): the
#   nonexistent leading entry would now be flagged unsafe, turning a clean `outcome=completed` run
#   into `preflight-failed reason=unsafe-path`.
case_codex_path_safe() {
  local name=path-safe
  mk_sched "$name"
  build_stub_sched_codex "$sched_stub" complete
  build_stub_sched_gh "$sched_stub" ok

  run_sched "$tmpbase/$name-missing:$sched_stub:$PATH" --
  expect_rc 0
  expect_sched_out "outcome=completed"
  expect_absent "refusing PATH entry"

  local safelink="$tmpbase/$name-safe-link"
  ln -s "$sched_stub" "$safelink"
  run_sched "$safelink:$PATH" --
  expect_rc 0
  expect_sched_out "outcome=completed"

  local physical captured
  physical="$(cd -P "$sched_stub" && pwd -P)"
  captured="$(cat "$sched_stub/path.capture" 2>/dev/null)"
  case "$captured" in
    *"$physical"*) : ;;
    *) __ok=0; __why="${__why}path.capture does not contain the stub's own physical path ($physical): $captured\n" ;;
  esac
  case "$captured" in
    *"$name-safe-link"*) __ok=0; __why="${__why}path.capture still names the symlink spelling, not the physical path: $captured\n" ;;
  esac
}

# --- codex doctor (#410) ----------------------------------------------------------------------
# bin/check-harness.sh --provider codex — a separate check set from the Claude branch above,
# sharing only the preamble (git remote/gh/jq/default-branch/labels/exec-bits/harness-version/
# CLAUDE.md/LESSONS.md), the baseline section, and (with a Codex-specific FAIL arm) the
# branch-protection section. Every fixture isolates CODEX_HOME (never a developer's real Codex
# install) the same way the rest of this suite isolates HOME/CLAUDE_CONFIG_DIR, and every case
# uses a stub `codex` (never the real binary, even when one is on the developer's PATH) so this
# suite can pin exact requests without depending on a live app-server.

# build_stub_codex DIR MODE VERSION_LINE — writes DIR/codex, a stub standing in for the real
# `codex` CLI. `--version` prints VERSION_LINE. `app-server` reads stdin lines (each appended
# verbatim to DIR/requests.log, the request-log pin), replies to an "initialize" line with an
# id-1 result, a remoteControl/status/changed notification, and a non-JSON line (tolerance pins),
# and to a "hooks/list" line depending on MODE: reply (cats DIR/hooks-list.json, built by
# mk_hooks_reply below), error (a JSON-RPC error object), or silent/hang (nothing at all). At
# EOF, every mode but hang exits 0; hang execs the REAL sleep (resolved via `command -v` at BUILD
# time, in this process's own PATH — never the fixture's restricted one) for 30s, standing in for
# an app-server that ignores stdin EOF, so the doctor's own kill fallback is what ends it.
build_stub_codex() {
  local dir="$1" mode="$2" version_line="$3" real_sleep
  real_sleep="$(command -v sleep)"
  cat > "$dir/codex" <<EOF
#!$bash_bin
case "\$1" in
  --version)
    printf '%s\n' "$version_line"
    exit 0
    ;;
  app-server)
    initialized_ok=false
    while IFS= read -r line; do
      printf '%s\n' "\$line" >> "$dir/requests.log"
      case "\$line" in
        *'"method":"initialize"'*)
          case "\$line" in
            *'"clientInfo"'*)
              initialized_ok=true
              printf '%s\n' '{"jsonrpc":"2.0","id":1,"result":{}}'
              printf '%s\n' '{"jsonrpc":"2.0","method":"remoteControl/status/changed","params":{}}'
              printf '%s\n' 'stub: not json'
              ;;
            *)
              printf '%s\n' '{"error":{"code":-32600,"message":"Invalid request: missing field \`clientInfo\`"},"id":1}'
              ;;
          esac
          ;;
        *'"method":"hooks/list"'*)
          if ! \$initialized_ok; then
            printf '%s\n' '{"error":{"code":-32600,"message":"Not initialized"},"id":2}'
          else
            case "$mode" in
              reply) cat "$dir/hooks-list.json" ;;
              error) printf '%s\n' '{"id":2,"error":{"code":-32601,"message":"stub: method not found"}}' ;;
              silent|hang) : ;;
            esac
          fi
          ;;
      esac
    done
    case "$mode" in
      hang) exec "$real_sleep" 30 ;;
      *) exit 0 ;;
    esac
    ;;
esac
EOF
  chmod +x "$dir/codex"
}

# build_stub_sleep_instant DIR — writes DIR/sleep, exiting 0 immediately regardless of its
# argument (the dev/planning-tests.sh build_stub_sleep precedent). Placed first on PATH for the
# hooks-no-reply/hooks-hang cases below, so the doctor's own CODEX_HOOKS_LIST_WAIT-bounded polling
# (and the stub app-server's own writer loop) burns no real wall-clock time; build_stub_codex's
# "hang" exec always resolves the REAL sleep at build time regardless of this stub's PATH position.
build_stub_sleep_instant() {
  local dir="$1"
  mkdir -p "$dir"
  cat > "$dir/sleep" <<EOF
#!$bash_bin
exit 0
EOF
  chmod +x "$dir/sleep"
}

# mk_hooks_reply STUBDIR PLUGIN TOPLEVEL STATUS [JQ_EDIT] — writes STUBDIR/hooks-list.json: the
# id-2 hooks/list result the stub codex's "reply" mode serves, derived from THIS checkout's own
# hooks/hooks.json via jq (never hand-typed), one hooks/list "data" entry for TOPLEVEL (the probed
# reply shape — cwd/hooks/warnings/errors). Each plugin hook's command has
# "${CLAUDE_PLUGIN_ROOT}" replaced by PLUGIN (split/join, no regex needed) and carries
# source:"plugin", pluginId:"trail-blazer-flow@trail-blazer-flow", eventName:"preToolUse",
# enabled:true, isManaged:false, trustStatus:STATUS, and a key in the probed shape
# ("<pluginId>:hooks/hooks.json:pre_tool_use:<i>:0"). JQ_EDIT (default identity) is applied last,
# so a case can add/mutate entries (an extra user/project hook, a config error) without hand-
# building the whole envelope.
mk_hooks_reply() {
  local stubdir="$1" plugin="$2" toplevel="$3" status="$4" jqedit="${5:-.}"
  local hooks_json envelope
  hooks_json="$(jq -c --arg plugin "$plugin" --arg status "$status" '
    [ .hooks[][]?.hooks[]? ] as $entries
    | [ range(0; ($entries|length)) as $i
        | ($entries[$i].command | split("${CLAUDE_PLUGIN_ROOT}") | join($plugin)) as $cmd
        | { command: $cmd, source: "plugin", pluginId: "trail-blazer-flow@trail-blazer-flow",
            eventName: "preToolUse", enabled: true, isManaged: false, trustStatus: $status,
            key: ("trail-blazer-flow@trail-blazer-flow:hooks/hooks.json:pre_tool_use:" + ($i|tostring) + ":0") }
      ]
  ' "$root/hooks/hooks.json")"
  envelope="$(jq -nc --argjson hooks "$hooks_json" --arg cwd "$toplevel" \
    '{"jsonrpc":"2.0","id":2,"result":{"data":[{"cwd":$cwd,"hooks":$hooks,"warnings":[],"errors":[]}]}}')"
  printf '%s\n' "$envelope" | jq -c "$jqedit" > "$stubdir/hooks-list.json"
}

# mk_cx_doctor NAME [ROOTDIR] [REPONAME] — builds one #410 doctor fixture: a fake Codex
# plugin-cache install (mk_cx_plugin, version 3.0.0, at ROOTDIR when given — the whitespace-path
# cases pass one) with THIS checkout's own hooks/hooks.json copied alongside it, and a repo
# (mk_cx_repo, at REPONAME when given — default "NAME-repo") with a fake origin remote. Then
# installs the Codex compatibility layer for real via run_cx (write mode, never --check) so
# "codex setup: in sync" is the default PASS — skipped when ROOTDIR or REPONAME contains
# whitespace, since codex-setup.sh's own path validation would refuse before writing anything.
# Sets globals cx_plugin/cx_repo (mirroring run_cx's cx_out/cx_err/cx_rc idiom) and cx_top (the
# repo's git toplevel via `rev-parse --show-toplevel`, since $tmpbase itself isn't -P-resolved).
cx_plugin=""
cx_repo=""
cx_top=""
mk_cx_doctor() {
  local name="$1" rootdir="${2:-plugins}" reponame="${3:-}"
  [ -n "$reponame" ] || reponame="$name-repo"
  cx_plugin="$(mk_cx_plugin "$name-plugin" 3.0.0 "$rootdir")"
  mkdir -p "$cx_plugin/hooks"
  cp "$root/hooks/hooks.json" "$cx_plugin/hooks/hooks.json"
  cx_repo="$(mk_cx_repo "$reponame")"
  (cd "$cx_repo" && git remote add origin https://example.invalid/acme/demo.git) >/dev/null
  case "$rootdir$reponame" in
    *[[:space:]]*) : ;;
    *) run_cx "$cx_plugin" "$cx_repo" ;;
  esac
  cx_top="$(cd "$cx_repo" && git rev-parse --show-toplevel)"
}

# mk_farm DIR [EXCLUDE…] — symlinks a fixed, closed tool list into DIR (each resolved with
# `command -v` in THIS process's own PATH; only an absolute result is linked; any EXCLUDE name is
# skipped) so a fixture's PATH can be exactly this farm with no fallback to the real PATH — the
# only way to guarantee a tool the case means to test as ABSENT (codex, jq, or git) truly isn't
# reachable, even on a developer machine that has a real one installed. `codex` is never in this
# list, under any circumstance. Prints DIR.
mk_farm() {
  local dir="$1"
  shift
  local excl=" $* "
  mkdir -p "$dir"
  local tools="awk basename bash cat chmod cmp cp cut date dirname env find grep head jq ln ls mkdir mktemp mv ps rm rmdir sed sleep sort tail tr uname wc git"
  local t p
  for t in $tools; do
    case "$excl" in
      *" $t "*) continue ;;
    esac
    p="$(command -v "$t" 2>/dev/null)" || continue
    case "$p" in
      /*) ln -s "$p" "$dir/$t" ;;
    esac
  done
  printf '%s' "$dir"
}

# run_doctor_at PLUGIN REPO PATHVAL ARGS… — same never-a-command-substitution idiom as run_doctor,
# running PLUGIN/bin/check-harness.sh with cwd = REPO, PATH = PATHVAL (no fallback to the real
# PATH unless a caller appends ":$PATH" itself), and HOME/XDG_CONFIG_HOME/CLAUDE_CONFIG_DIR/
# CODEX_HOME all pointed into REPO (so neither a developer's real global git config, Claude
# settings, nor Codex state can ever leak into a verdict) plus GIT_CONFIG_NOSYSTEM=1. Leaves
# $doctor_out/$doctor_rc set, so the existing expect/expect_absent/expect_rc helpers apply
# unchanged.
run_doctor_at() {
  local plugin="$1" repo="$2" pathval="$3"
  shift 3
  doctor_out="$(cd "$repo" && HOME="$repo/home" XDG_CONFIG_HOME="$repo/home/.config" CLAUDE_CONFIG_DIR="$repo/claudecfg" CODEX_HOME="$repo/home/.codex" GIT_CONFIG_NOSYSTEM=1 HARNESS_FORGE="${doctor_forge-github}" PATH="$pathval" "$bash_bin" "$plugin/bin/check-harness.sh" "$@" 2>&1)"
  doctor_rc=$?
}

# codex-doctor-healthy — every #410 check PASSes: version, paths, setup, hook trust, manual
# merge, and (via the shared healthy stub_gh_dir) branch protection; every Claude-only line is
# absent; and the stub's own request log pins the three-request, notification/non-JSON-tolerant
# exchange contract.
# mutant:410-init-clientinfo — dropping clientInfo from the initialize request (#410 kickback
#   finding 1) makes the stub reject it and answer hooks/list with "Not initialized" instead of
#   the trust reply, so this case's "every hook Codex loads for this repo is trusted" PASS and
#   rc 0 both fail.
case_codex_doctor_healthy() {
  mk_cx_doctor cx-doctor-healthy
  local cxstub="$tmpbase/cx-doctor-healthy-stub"
  mkdir -p "$cxstub"
  build_stub_codex "$cxstub" reply "codex-cli 0.157.1"
  mk_hooks_reply "$cxstub" "$cx_plugin" "$cx_top" trusted
  run_doctor_at "$cx_plugin" "$cx_repo" "$cxstub:$stub_gh_dir:$PATH" --provider codex
  expect_rc 0
  expect "codex version: 0.157.1"
  expect "codex plugin paths:"
  expect "codex setup: in sync"
  expect "hook trust: every hook Codex loads for this repo is trusted"
  expect "merge: manual on Codex"
  expect "branch protection enabled on main"
  expect_absent "settings.json"
  expect_absent "merge autonomy:"
  expect_absent "autonomy mode:"
  expect_absent "governance paths:"
  expect_absent "autonomy reserve:"
  expect_absent "test-suite ratchet"
  local reqlog="$cxstub/requests.log" reqcount methods cwd3 clientname
  reqcount="$(grep -c . "$reqlog" 2>/dev/null)"
  [ "$reqcount" = "3" ] || { __ok=0; __why="${__why}requests.log: expected 3 lines, got $reqcount\n"; }
  methods="$(jq -r '.method' "$reqlog" 2>/dev/null | tr '\n' ',')"
  [ "$methods" = "initialize,initialized,hooks/list," ] || { __ok=0; __why="${__why}requests.log methods: $methods\n"; }
  # #410 kickback finding 1: a real codex app-server rejects initialize outright without
  # params.clientInfo, so this must never regress silently.
  clientname="$(sed -n '1p' "$reqlog" | jq -r '.params.clientInfo.name' 2>/dev/null)"
  [ "$clientname" = "check-harness" ] || { __ok=0; __why="${__why}requests.log line 1 clientInfo.name: $clientname (want check-harness)\n"; }
  cwd3="$(sed -n '3p' "$reqlog" | jq -c '.params.cwds' 2>/dev/null)"
  [ "$cwd3" = "[\"$cx_top\"]" ] || { __ok=0; __why="${__why}requests.log line 3 cwds: $cwd3 (want [\"$cx_top\"])\n"; }
}

# codex-doctor-version-floor — exactly at CODEX_MIN_VERSION -> PASS.
# mutant:410-version-inclusive — loosening the final component compare from -ge to -gt makes an
#   exact-floor version FAIL instead of PASS.
case_codex_doctor_version_floor() {
  mk_cx_doctor cx-doctor-version-floor
  local cxstub="$tmpbase/cx-doctor-version-floor-stub"
  mkdir -p "$cxstub"
  build_stub_codex "$cxstub" reply "codex-cli 0.156.1"
  mk_hooks_reply "$cxstub" "$cx_plugin" "$cx_top" trusted
  run_doctor_at "$cx_plugin" "$cx_repo" "$cxstub:$stub_gh_dir:$PATH" --provider codex
  expect "codex version: 0.156.1"
  expect_rc 0
}

# codex-doctor-version-below — one patch under the floor -> FAIL naming the floor.
case_codex_doctor_version_below() {
  mk_cx_doctor cx-doctor-version-below
  local cxstub="$tmpbase/cx-doctor-version-below-stub"
  mkdir -p "$cxstub"
  build_stub_codex "$cxstub" reply "codex-cli 0.156.0"
  mk_hooks_reply "$cxstub" "$cx_plugin" "$cx_top" trusted
  run_doctor_at "$cx_plugin" "$cx_repo" "$cxstub:$stub_gh_dir:$PATH" --provider codex
  expect "codex version: 0.156.0 is below the supported floor 0.156.1"
  expect_rc 1
}

# codex-doctor-version-lexical — 0.99.9 is lexically ABOVE 0.156.1 ('9' > '1') but numerically
# below -> FAIL, proving the compare is numeric, not a string compare.
# mutant:410-version-numeric — a string compare would read 0.99.9 as >= 0.156.1 and PASS.
case_codex_doctor_version_lexical() {
  mk_cx_doctor cx-doctor-version-lexical
  local cxstub="$tmpbase/cx-doctor-version-lexical-stub"
  mkdir -p "$cxstub"
  build_stub_codex "$cxstub" reply "codex-cli 0.99.9"
  mk_hooks_reply "$cxstub" "$cx_plugin" "$cx_top" trusted
  run_doctor_at "$cx_plugin" "$cx_repo" "$cxstub:$stub_gh_dir:$PATH" --provider codex
  expect "codex version: 0.99.9 is below the supported floor 0.156.1"
  expect_rc 1
}

# codex-doctor-version-unparseable — no X.Y.Z triple anywhere on the first line -> FAIL naming
# the parse failure, not a version.
case_codex_doctor_version_unparseable() {
  mk_cx_doctor cx-doctor-version-unparseable
  local cxstub="$tmpbase/cx-doctor-version-unparseable-stub"
  mkdir -p "$cxstub"
  build_stub_codex "$cxstub" reply "codex-cli dev"
  mk_hooks_reply "$cxstub" "$cx_plugin" "$cx_top" trusted
  run_doctor_at "$cx_plugin" "$cx_repo" "$cxstub:$stub_gh_dir:$PATH" --provider codex
  expect "codex version: could not parse"
  expect_rc 1
}

# codex-doctor-version-missing — a closed farm with no codex anywhere on PATH -> FAIL codex not
# installed, and hook trust can't even try.
case_codex_doctor_version_missing() {
  mk_cx_doctor cx-doctor-version-missing
  local farm; farm="$(mk_farm "$tmpbase/cx-doctor-version-missing-farm")"
  run_doctor_at "$cx_plugin" "$cx_repo" "$stub_gh_dir:$farm" --provider codex
  expect "FAIL  codex version: codex not installed"
  expect "FAIL  hook trust: could not check"
  expect_rc 1
}

# codex-doctor-paths-plugin-space — a plugin root containing a space -> FAIL naming the plugin
# root, and codex-setup.sh's own --check (run from that same unsupported path) relays
# unsupported=plugin-root, proving the doctor's own path check and codex-setup.sh's agree.
# mutant:410-paths-whitespace — making cx_has_ws's single shared whitespace-detecting case arm
#   unmatchable breaks detection for BOTH this case and codex-doctor-paths-repo-space, since both
#   calls go through the one function.
case_codex_doctor_paths_plugin_space() {
  mk_cx_doctor cx-doctor-paths-plugin-space "plug ins"
  local cxstub="$tmpbase/cx-doctor-paths-plugin-space-stub"
  mkdir -p "$cxstub"
  build_stub_codex "$cxstub" reply "codex-cli 0.157.1"
  mk_hooks_reply "$cxstub" "$cx_plugin" "$cx_top" trusted
  run_doctor_at "$cx_plugin" "$cx_repo" "$cxstub:$stub_gh_dir:$PATH" --provider codex
  expect "FAIL  codex plugin paths: the plugin root contains whitespace"
  expect "unsupported=plugin-root"
  expect_rc 1
}

# codex-doctor-paths-repo-space — a repo directory whose own path contains a space -> FAIL naming
# the repo path.
case_codex_doctor_paths_repo_space() {
  mk_cx_doctor cx-doctor-paths-repo-space "" "cx doctor repo space"
  local cxstub="$tmpbase/cx-doctor-paths-repo-space-stub"
  mkdir -p "$cxstub"
  build_stub_codex "$cxstub" reply "codex-cli 0.157.1"
  mk_hooks_reply "$cxstub" "$cx_plugin" "$cx_top" trusted
  run_doctor_at "$cx_plugin" "$cx_repo" "$cxstub:$stub_gh_dir:$PATH" --provider codex
  expect "FAIL  codex plugin paths: the repo path contains whitespace"
  expect_rc 1
}

# codex-doctor-setup-drift — a hand-edited installed file after setup -> FAIL naming the exact
# drift= line codex-setup.sh --check reports.
# mutant:410-setup-drift-pass — turning the rc-1 arm's `bad` into `ok` reports drift as a PASS.
case_codex_doctor_setup_drift() {
  mk_cx_doctor cx-doctor-setup-drift
  printf '\n# drift\n' >> "$cx_repo/.codex/agents/planner.toml"
  local cxstub="$tmpbase/cx-doctor-setup-drift-stub"
  mkdir -p "$cxstub"
  build_stub_codex "$cxstub" reply "codex-cli 0.157.1"
  mk_hooks_reply "$cxstub" "$cx_plugin" "$cx_top" trusted
  run_doctor_at "$cx_plugin" "$cx_repo" "$cxstub:$stub_gh_dir:$PATH" --provider codex
  expect "codex setup: out of sync"
  expect "drift=.codex/agents/planner.toml"
  expect_rc 1
}

# codex-doctor-setup-script-missing — the fixture's own bin/codex-setup.sh deleted -> FAIL "could
# not check", never a crash, never a false PASS.
case_codex_doctor_setup_script_missing() {
  mk_cx_doctor cx-doctor-setup-script-missing
  rm -f "$cx_plugin/bin/codex-setup.sh"
  local cxstub="$tmpbase/cx-doctor-setup-script-missing-stub"
  mkdir -p "$cxstub"
  build_stub_codex "$cxstub" reply "codex-cli 0.157.1"
  mk_hooks_reply "$cxstub" "$cx_plugin" "$cx_top" trusted
  run_doctor_at "$cx_plugin" "$cx_repo" "$cxstub:$stub_gh_dir:$PATH" --provider codex
  expect "FAIL  codex setup: could not check"
  expect_rc 1
}

# codex-doctor-hooks-untrusted — every plugin hook untrusted -> FAIL naming the plugin source and
# the untrusted status.
case_codex_doctor_hooks_untrusted() {
  mk_cx_doctor cx-doctor-hooks-untrusted
  local cxstub="$tmpbase/cx-doctor-hooks-untrusted-stub"
  mkdir -p "$cxstub"
  build_stub_codex "$cxstub" reply "codex-cli 0.157.1"
  mk_hooks_reply "$cxstub" "$cx_plugin" "$cx_top" untrusted
  run_doctor_at "$cx_plugin" "$cx_repo" "$cxstub:$stub_gh_dir:$PATH" --provider codex
  expect "hook(s) not trusted"
  expect "plugin:"
  expect "(untrusted)"
  expect_rc 1
}

# codex-doctor-hooks-modified — one plugin hook reports "modified" (Codex's own tamper signal,
# distinct from "untrusted") -> FAIL, proving the not-trusted test isn't narrowed to untrusted
# alone.
# mutant:410-trust-untrusted-only — narrowing the not-trusted test to trustStatus=="untrusted"
#   lets a "modified" plugin hook pass silently.
case_codex_doctor_hooks_modified() {
  mk_cx_doctor cx-doctor-hooks-modified
  local cxstub="$tmpbase/cx-doctor-hooks-modified-stub"
  mkdir -p "$cxstub"
  build_stub_codex "$cxstub" reply "codex-cli 0.157.1"
  mk_hooks_reply "$cxstub" "$cx_plugin" "$cx_top" trusted '.result.data[0].hooks[0].trustStatus="modified"'
  run_doctor_at "$cx_plugin" "$cx_repo" "$cxstub:$stub_gh_dir:$PATH" --provider codex
  expect "hook(s) not trusted"
  expect "(modified)"
  expect_rc 1
}

# codex-doctor-hooks-tolerated — every plugin hook "managed" (not user-trustable, so it must PASS
# same as "trusted"), plus an extra disabled, untrusted, non-plugin ("user") hook, which must be
# ignored because it's disabled -> PASS, rc 0.
# mutant:410-trust-managed — no longer excluding "managed" from the not-trusted test flags every
#   managed plugin hook as untrusted.
case_codex_doctor_hooks_tolerated() {
  mk_cx_doctor cx-doctor-hooks-tolerated
  local cxstub="$tmpbase/cx-doctor-hooks-tolerated-stub"
  mkdir -p "$cxstub"
  build_stub_codex "$cxstub" reply "codex-cli 0.157.1"
  mk_hooks_reply "$cxstub" "$cx_plugin" "$cx_top" managed \
    '.result.data[0].hooks += [{"command":"user hook","source":"user","pluginId":null,"eventName":"preToolUse","enabled":false,"isManaged":false,"trustStatus":"untrusted","key":"user:extra:0"}]'
  run_doctor_at "$cx_plugin" "$cx_repo" "$cxstub:$stub_gh_dir:$PATH" --provider codex
  expect "hook trust: every hook Codex loads for this repo is trusted"
  expect_rc 0
}

# codex-doctor-hooks-user-untrusted — every plugin hook trusted, plus an ENABLED, untrusted
# "user"-source hook -> FAIL naming the user source, proving the trust test isn't restricted to
# plugin hooks.
# mutant:410-trust-plugin-only — restricting the not-trusted test to source=="plugin" lets an
#   enabled untrusted user hook pass silently.
case_codex_doctor_hooks_user_untrusted() {
  mk_cx_doctor cx-doctor-hooks-user-untrusted
  local cxstub="$tmpbase/cx-doctor-hooks-user-untrusted-stub"
  mkdir -p "$cxstub"
  build_stub_codex "$cxstub" reply "codex-cli 0.157.1"
  mk_hooks_reply "$cxstub" "$cx_plugin" "$cx_top" trusted \
    '.result.data[0].hooks += [{"command":"user hook","source":"user","pluginId":null,"eventName":"preToolUse","enabled":true,"isManaged":false,"trustStatus":"untrusted","key":"user:extra:0"}]'
  run_doctor_at "$cx_plugin" "$cx_repo" "$cxstub:$stub_gh_dir:$PATH" --provider codex
  expect "hook(s) not trusted"
  expect "user:"
  expect_rc 1
}

# codex-doctor-hooks-plugin-absent — the push-guard.sh entry deleted from the reply entirely, and
# agent-boundary.sh's entry present but enabled:false -> FAIL naming BOTH scripts as not loaded,
# distinguishing "absent" from "disabled" (both count as "not loaded").
# mutant:410-plugin-expected — neutralising the presence loop (over hooks/hooks.json's own
#   expected names) always reports every plugin hook as loaded, even when it plainly isn't.
case_codex_doctor_hooks_plugin_absent() {
  mk_cx_doctor cx-doctor-hooks-plugin-absent
  local cxstub="$tmpbase/cx-doctor-hooks-plugin-absent-stub"
  mkdir -p "$cxstub"
  build_stub_codex "$cxstub" reply "codex-cli 0.157.1"
  mk_hooks_reply "$cxstub" "$cx_plugin" "$cx_top" trusted \
    '.result.data[0].hooks |= ([.[] | select((.command | contains("push-guard.sh")) | not)] | map(if (.command | contains("agent-boundary.sh")) then .enabled=false else . end))'
  run_doctor_at "$cx_plugin" "$cx_repo" "$cxstub:$stub_gh_dir:$PATH" --provider codex
  expect "hook trust: plugin hook(s) not loaded by Codex:"
  expect "push-guard.sh"
  expect "agent-boundary.sh"
  expect_rc 1
}

# codex-doctor-hooks-no-reply — "silent" mode (app-server never answers hooks/list) with the
# instant sleep stub first on PATH -> FAIL "no hooks/list reply", fast (no real wall-clock wait).
# mutant:410-no-reply-pass — turning the no-reply arm's `bad` into `ok` reports silence as trust,
#   killing both this case and codex-doctor-hooks-hang.
case_codex_doctor_hooks_no_reply() {
  mk_cx_doctor cx-doctor-hooks-no-reply
  local cxstub="$tmpbase/cx-doctor-hooks-no-reply-stub"
  mkdir -p "$cxstub"
  build_stub_codex "$cxstub" silent "codex-cli 0.157.1"
  local sleepstub="$tmpbase/cx-doctor-hooks-no-reply-sleep"
  build_stub_sleep_instant "$sleepstub"
  run_doctor_at "$cx_plugin" "$cx_repo" "$sleepstub:$cxstub:$stub_gh_dir:$PATH" --provider codex
  expect "hook trust: no hooks/list reply"
  expect_rc 1
}

# codex-doctor-hooks-hang — "hang" mode (app-server keeps running past stdin EOF) with the instant
# sleep stub first on PATH -> the SAME FAIL as silent mode, and the suite's own "== summary:"
# footer still prints, proving the doctor's kill fallback actually bounds the exchange rather than
# hanging the whole suite. Deliberately no mutant here: one would remove the kill and hang this
# suite for real, not just fail a case.
case_codex_doctor_hooks_hang() {
  mk_cx_doctor cx-doctor-hooks-hang
  local cxstub="$tmpbase/cx-doctor-hooks-hang-stub"
  mkdir -p "$cxstub"
  build_stub_codex "$cxstub" hang "codex-cli 0.157.1"
  local sleepstub="$tmpbase/cx-doctor-hooks-hang-sleep"
  build_stub_sleep_instant "$sleepstub"
  run_doctor_at "$cx_plugin" "$cx_repo" "$sleepstub:$cxstub:$stub_gh_dir:$PATH" --provider codex
  expect "hook trust: no hooks/list reply"
  expect_rc 1
}

# codex-doctor-hooks-rpc-error — codex app-server itself rejects hooks/list (a JSON-RPC error
# object) -> FAIL naming the rejection, distinct from a plain no-reply.
case_codex_doctor_hooks_rpc_error() {
  mk_cx_doctor cx-doctor-hooks-rpc-error
  local cxstub="$tmpbase/cx-doctor-hooks-rpc-error-stub"
  mkdir -p "$cxstub"
  build_stub_codex "$cxstub" error "codex-cli 0.157.1"
  run_doctor_at "$cx_plugin" "$cx_repo" "$cxstub:$stub_gh_dir:$PATH" --provider codex
  expect "hook trust: codex app-server rejected hooks/list"
  expect_rc 1
}

# codex-doctor-hooks-config-errors — Codex itself reports a per-cwd configuration error (a
# malformed hooks.json, from Codex's point of view) -> FAIL distinct from a trust problem.
# mutant:410-config-errors — skipping the configuration-error check lets a reported error pass
#   through to the trust checks below unnoticed (and, since every hook here is otherwise trusted,
#   the case would wrongly PASS).
case_codex_doctor_hooks_config_errors() {
  mk_cx_doctor cx-doctor-hooks-config-errors
  local cxstub="$tmpbase/cx-doctor-hooks-config-errors-stub"
  mkdir -p "$cxstub"
  build_stub_codex "$cxstub" reply "codex-cli 0.157.1"
  mk_hooks_reply "$cxstub" "$cx_plugin" "$cx_top" trusted \
    '.result.data[0].errors=[{"message":"stub: bad hooks.json","path":"/x"}]'
  run_doctor_at "$cx_plugin" "$cx_repo" "$cxstub:$stub_gh_dir:$PATH" --provider codex
  expect "hook trust: Codex reported hook configuration error(s)"
  expect_rc 1
}

# codex-doctor-hooks-json-missing (#410 kickback finding 4) — the plugin's own hooks/hooks.json
# deleted -> FAIL could not check, before the app-server exchange even starts (no requests.log at
# all would be wrong too, but this case only pins the verdict — codex-doctor-hooks-json-unparseable
# below is the sibling that also proves cx_expected, not just the file's readability, is what
# gates this).
# mutant:410-hooks-json-empty-guard — neutralising the empty-cx_expected gate lets both this case
#   and codex-doctor-hooks-json-unparseable fall through to cx_hooks_list with nothing to compare
#   against.
case_codex_doctor_hooks_json_missing() {
  mk_cx_doctor cx-doctor-hooks-json-missing
  rm -f "$cx_plugin/hooks/hooks.json"
  local cxstub="$tmpbase/cx-doctor-hooks-json-missing-stub"
  mkdir -p "$cxstub"
  build_stub_codex "$cxstub" reply "codex-cli 0.157.1"
  run_doctor_at "$cx_plugin" "$cx_repo" "$cxstub:$stub_gh_dir:$PATH" --provider codex
  expect "FAIL  hook trust: could not check"
  expect_rc 1
}

# codex-doctor-hooks-json-unparseable (#410 kickback finding 4) — the plugin's own hooks.json
# replaced with invalid JSON -> the same FAIL as a missing file, proving the guard is "can jq
# derive at least one expected hook name", not merely "does the file exist".
case_codex_doctor_hooks_json_unparseable() {
  mk_cx_doctor cx-doctor-hooks-json-unparseable
  printf 'not valid json{{{\n' > "$cx_plugin/hooks/hooks.json"
  local cxstub="$tmpbase/cx-doctor-hooks-json-unparseable-stub"
  mkdir -p "$cxstub"
  build_stub_codex "$cxstub" reply "codex-cli 0.157.1"
  run_doctor_at "$cx_plugin" "$cx_repo" "$cxstub:$stub_gh_dir:$PATH" --provider codex
  expect "FAIL  hook trust: could not check"
  expect_rc 1
}

# codex-doctor-hooks-key-sanitize (#410 kickback finding 7) — an untrusted entry's key contains a
# space and a '$', both outside the doctor's own [A-Za-z0-9._:/@-] allow-set: the
# printed line must carry the '?'-substituted form and never the raw key (a literal '$' or space
# in a FAIL line is, at minimum, confusing to a shell that copy-pastes it; at worst, in a
# differently-quoted context, live).
# mutant:410-key-sanitize — dropping the gsub prints the raw, unsanitised key instead.
case_codex_doctor_hooks_key_sanitize() {
  mk_cx_doctor cx-doctor-hooks-key-sanitize
  local cxstub="$tmpbase/cx-doctor-hooks-key-sanitize-stub"
  mkdir -p "$cxstub"
  build_stub_codex "$cxstub" reply "codex-cli 0.157.1"
  mk_hooks_reply "$cxstub" "$cx_plugin" "$cx_top" trusted \
    '.result.data[0].hooks[0].trustStatus="untrusted" | .result.data[0].hooks[0].key="plugin key$value"'
  run_doctor_at "$cx_plugin" "$cx_repo" "$cxstub:$stub_gh_dir:$PATH" --provider codex
  expect 'plugin?key?value'
  expect_absent 'plugin key$value'
  expect_rc 1
}

# codex-doctor-manual-merge — CLAUDE.md declares both 'Merge autonomy policy' and 'Autonomy mode'
# (mode: autonomous) -> PASS naming both section titles as not applying on Codex, rc 0, and
# neither Claude-only verdict line (merge autonomy:, autonomy mode: autonomous) ever prints.
case_codex_doctor_manual_merge() {
  mk_cx_doctor cx-doctor-manual-merge
  cat >> "$cx_repo/CLAUDE.md" <<'EOF'

## Merge autonomy policy

The cycle may merge fixture PRs. (fixture stub policy)

## Autonomy mode
```
mode: autonomous
```
EOF
  local cxstub="$tmpbase/cx-doctor-manual-merge-stub"
  mkdir -p "$cxstub"
  build_stub_codex "$cxstub" reply "codex-cli 0.157.1"
  mk_hooks_reply "$cxstub" "$cx_plugin" "$cx_top" trusted
  run_doctor_at "$cx_plugin" "$cx_repo" "$cxstub:$stub_gh_dir:$PATH" --provider codex
  expect_rc 0
  expect "merge: manual on Codex"
  expect "'Merge autonomy policy'"
  expect "'Autonomy mode'"
  expect_absent "merge autonomy:"
  expect_absent "autonomy mode: autonomous"
}

# codex-doctor-reserve-malformed — #627: an Autonomy reserve section with an unreadable entry is
# the same malformed WARN on Codex as on Claude (rc stays 0), and a prose-only Governance paths
# section, malformed on Claude, draws no governance line: that validator is Claude-only.
# mutant:627-reserve-codex-off — dropping the Codex call site of the reserve check reproduces #627:
#   a malformed section gets a clean Codex doctor run.
case_codex_doctor_reserve_malformed() {
  mk_cx_doctor cx-doctor-reserve-malformed
  local cxstub="$tmpbase/cx-doctor-reserve-malformed-stub"
  mkdir -p "$cxstub"
  build_stub_codex "$cxstub" reply "codex-cli 0.157.1"
  mk_hooks_reply "$cxstub" "$cx_plugin" "$cx_top" trusted
  cat >> "$cx_repo/CLAUDE.md" <<'EOF'

## Autonomy reserve
```
src/[0-9]*.sql
```

## Governance paths

Prose only, no fenced list.
EOF
  run_doctor_at "$cx_plugin" "$cx_repo" "$cxstub:$stub_gh_dir:$PATH" --provider codex
  expect_rc 0
  expect "codex version:"
  expect "WARN  autonomy reserve: section is malformed (unreadable-glob: src/[0-9]*.sql)"
  expect_absent "governance paths:"
  expect_absent "schema path(s)"
}

# codex-doctor-reserve-declared — #627: a well-formed reserve PASSes on Codex with its glob count,
# and with no auto-approval and no schema file tracked there is no schema line.
case_codex_doctor_reserve_declared() {
  mk_cx_doctor cx-doctor-reserve-declared
  local cxstub="$tmpbase/cx-doctor-reserve-declared-stub"
  mkdir -p "$cxstub"
  build_stub_codex "$cxstub" reply "codex-cli 0.157.1"
  mk_hooks_reply "$cxstub" "$cx_plugin" "$cx_top" trusted
  cn_contract "$cx_repo"
  run_doctor_at "$cx_plugin" "$cx_repo" "$cxstub:$stub_gh_dir:$PATH" --provider codex
  expect_rc 0
  expect "PASS  autonomy reserve: 1 glob(s), 0 'not reserved:' line(s)"
  expect_absent "schema path(s)"
}

# codex-doctor-reserve-schema — #627: on Codex the schema advice turns on only under a declared
# "Plan auto-approval policy" section; `mode: autonomous` alone (read as absent on Codex) leaves a
# tracked migration with no reserve line at all.
# mutant:627-reserve-codex-auto-always — passing true instead of the Codex-side policy-section test
#   turns the advice on for `mode: autonomous`-only and even reserve-less repos.
case_codex_doctor_reserve_schema() {
  local row cxstub
  for row in mode policy; do
    mk_cx_doctor "cx-doctor-reserve-schema-$row"
    cxstub="$tmpbase/cx-doctor-reserve-schema-$row-stub"
    mkdir -p "$cxstub"
    build_stub_codex "$cxstub" reply "codex-cli 0.157.1"
    mk_hooks_reply "$cxstub" "$cx_plugin" "$cx_top" trusted
    mkdir -p "$cx_repo/db/migrations"
    printf 'select 1;\n' > "$cx_repo/db/migrations/0001_init.sql"
    (cd "$cx_repo" && git add db/migrations) >/dev/null
    if [ "$row" = mode ]; then
      printf '\n## Autonomy mode\n```\nmode: autonomous\n```\n' >> "$cx_repo/CLAUDE.md"
    else
      printf '\n## Plan auto-approval policy\n\nFixture stub policy.\n' >> "$cx_repo/CLAUDE.md"
    fi
    run_doctor_at "$cx_plugin" "$cx_repo" "$cxstub:$stub_gh_dir:$PATH" --provider codex
    expect_rc 0
    if [ "$row" = mode ]; then
      expect_absent "autonomy reserve:"
    else
      expect "WARN  autonomy reserve: 1 schema path(s) outside the reserve while plan auto-approval is on: db/migrations/0001_init.sql"
    fi
  done
}

# codex-doctor-protection-missing — the branch-protection endpoint call itself fails (no document
# at all) -> FAIL naming the branch, and rc 1 (a hard floor on Codex, unlike Claude's WARN).
# mutant:410-protection-fail — turning the Codex arm's `bad` into `wrn` demotes every fixture that
#   reaches this line back to a WARN, so rc stays 0.
case_codex_doctor_protection_missing() {
  mk_cx_doctor cx-doctor-protection-missing
  local ghdir="$tmpbase/cx-doctor-protection-missing-gh"
  build_stub_gh "$ghdir" main "" fail
  local cxstub="$tmpbase/cx-doctor-protection-missing-stub"
  mkdir -p "$cxstub"
  build_stub_codex "$cxstub" reply "codex-cli 0.157.1"
  mk_hooks_reply "$cxstub" "$cx_plugin" "$cx_top" trusted
  run_doctor_at "$cx_plugin" "$cx_repo" "$cxstub:$ghdir:$PATH" --provider codex
  expect "no branch protection detected on main"
  expect_rc 1
}

# codex-doctor-protection-unknown — gh installed but never authenticates, so gh_ready is false and
# the default branch is never determined -> FAIL "could not check", never a silent skip (unlike
# Claude, where the whole section is simply skipped).
# mutant:410-protection-unknown — removing the added `elif [ "$provider" = codex ]` clause drops
#   this FAIL entirely, so the section prints nothing and rc goes back to 0.
case_codex_doctor_protection_unknown() {
  mk_cx_doctor cx-doctor-protection-unknown
  local ghdir="$tmpbase/cx-doctor-protection-unknown-gh"
  mkdir -p "$ghdir"
  cat > "$ghdir/gh" <<EOF
#!$bash_bin
exit 1
EOF
  chmod +x "$ghdir/gh"
  local cxstub="$tmpbase/cx-doctor-protection-unknown-stub"
  mkdir -p "$cxstub"
  build_stub_codex "$cxstub" reply "codex-cli 0.157.1"
  mk_hooks_reply "$cxstub" "$cx_plugin" "$cx_top" trusted
  run_doctor_at "$cx_plugin" "$cx_repo" "$cxstub:$ghdir:$PATH" --provider codex
  expect "branch protection: could not check"
  expect_rc 1
}

# codex-doctor-protection-ruleset — the classic protection endpoint fails but the branch's
# effective ruleset rules include a qualifying required_status_checks rule -> PASS labelled "(via
# rulesets)", not a FAIL, and rc 0 (#418).
# mutant:418-rules-fallback-dropped — see the protection-ruleset-* fixtures near
#   case_protection_ruleset_healthy.
case_codex_doctor_protection_ruleset() {
  mk_cx_doctor cx-doctor-protection-ruleset
  local ghdir="$tmpbase/cx-doctor-protection-ruleset-gh"
  build_stub_gh "$ghdir" main "" rules-healthy
  local cxstub="$tmpbase/cx-doctor-protection-ruleset-stub"
  mkdir -p "$cxstub"
  build_stub_codex "$cxstub" reply "codex-cli 0.157.1"
  mk_hooks_reply "$cxstub" "$cx_plugin" "$cx_top" trusted
  run_doctor_at "$cx_plugin" "$cx_repo" "$cxstub:$ghdir:$PATH" --provider codex
  expect "branch protection enabled on main (via rulesets)"
  expect_absent "no branch protection detected"
  expect_rc 0
}

# codex-doctor-protection-ruleset-403 — both the classic call and the rules call fail with HTTP 403
# (a plan without rulesets): exactly today's FAIL, never a PASS, and rc 1 (#418).
# mutant:410-protection-fail — see case_codex_doctor_protection_missing above.
case_codex_doctor_protection_ruleset_403() {
  mk_cx_doctor cx-doctor-protection-ruleset-403
  local ghdir="$tmpbase/cx-doctor-protection-ruleset-403-gh"
  build_stub_gh "$ghdir" main "" rules-403
  local cxstub="$tmpbase/cx-doctor-protection-ruleset-403-stub"
  mkdir -p "$cxstub"
  build_stub_codex "$cxstub" reply "codex-cli 0.157.1"
  mk_hooks_reply "$cxstub" "$cx_plugin" "$cx_top" trusted
  run_doctor_at "$cx_plugin" "$cx_repo" "$cxstub:$ghdir:$PATH" --provider codex
  expect "no branch protection detected on main"
  expect_absent "branch protection enabled on main"
  expect_rc 1
}

# codex-doctor-protection-ruleset-exit1 — the rules call prints a qualifying array (rules-healthy's)
# but exits 1: only the call's own exit status rejects it, so the verdict is exactly today's FAIL,
# never a PASS, rc 1 (#418). The 403 case above can't pin that gate on its own — its object body
# already counts as zero through the array guard and the objects filter.
# mutant:418-rules-exit-gate — the rules call's exit status is ignored, so a failed call's
# qualifying stdout reaches the PASS.
case_codex_doctor_protection_ruleset_exit1() {
  mk_cx_doctor cx-doctor-protection-ruleset-exit1
  local ghdir="$tmpbase/cx-doctor-protection-ruleset-exit1-gh"
  build_stub_gh "$ghdir" main "" rules-exit1
  local cxstub="$tmpbase/cx-doctor-protection-ruleset-exit1-stub"
  mkdir -p "$cxstub"
  build_stub_codex "$cxstub" reply "codex-cli 0.157.1"
  mk_hooks_reply "$cxstub" "$cx_plugin" "$cx_top" trusted
  run_doctor_at "$cx_plugin" "$cx_repo" "$cxstub:$ghdir:$PATH" --provider codex
  expect "no branch protection detected on main"
  expect_absent "branch protection enabled on main"
  expect_rc 1
}

# codex-doctor-jq-missing — a closed farm with no jq, but the stub codex still first on PATH -> the
# Codex-specific hooks/planner-guard.sh clause on the jq FAIL, and hook trust can't even try.
case_codex_doctor_jq_missing() {
  mk_cx_doctor cx-doctor-jq-missing
  local cxstub="$tmpbase/cx-doctor-jq-missing-stub"
  mkdir -p "$cxstub"
  build_stub_codex "$cxstub" reply "codex-cli 0.157.1"
  local farm; farm="$(mk_farm "$tmpbase/cx-doctor-jq-missing-farm" jq)"
  run_doctor_at "$cx_plugin" "$cx_repo" "$cxstub:$stub_gh_dir:$farm" --provider codex
  expect "FAIL  jq not installed"
  expect "fail open without it"
  expect "FAIL  hook trust: could not check"
  expect_rc 1
}

# codex-doctor-git-missing — a closed farm with no git anywhere on PATH -> the doctor's Codex-only
# git precheck FAILs and exits before anything else runs.
case_codex_doctor_git_missing() {
  mk_cx_doctor cx-doctor-git-missing
  local farm; farm="$(mk_farm "$tmpbase/cx-doctor-git-missing-farm" git)"
  run_doctor_at "$cx_plugin" "$cx_repo" "$farm" --provider codex
  expect "git not installed"
  expect_rc 1
}

# codex-doctor-usage — run on a plain mk_repo fixture (plugin and repo are the same dir, since
# this is an argument-parsing pin, not a Codex-specific one): an unknown --provider value names
# the bad token and exits 2; an unrelated unknown flag exits 2; a bare --provider with no
# following value exits 2 naming the missing value (#410 kickback finding 6); --help exits 0
# naming --provider; and --provider claude still exits 0 with the unchanged Claude branch's
# output (no "codex version" line).
case_codex_doctor_usage() {
  local dir; dir="$(mk_repo cx-doctor-usage base verbatim)"
  run_doctor_at "$dir" "$dir" "$stub_gh_dir:$PATH" --provider bogus
  expect_rc 2
  expect "bogus"

  run_doctor_at "$dir" "$dir" "$stub_gh_dir:$PATH" --frobnicate
  expect_rc 2

  run_doctor_at "$dir" "$dir" "$stub_gh_dir:$PATH" --provider
  expect_rc 2
  expect "--provider needs a value"

  run_doctor_at "$dir" "$dir" "$stub_gh_dir:$PATH" --help
  expect_rc 0
  expect "--provider"

  run_doctor_at "$dir" "$dir" "$stub_gh_dir:$PATH" --provider claude
  expect_rc 0
  expect "settings.json permissions match"
  expect_absent "codex version"
}

# build_recording_wrapper WRAPDIR GHDIR — an executable WRAPDIR/gh that appends each call's argv to
# WRAPDIR/.argv-calls (one line per call, as <arg><arg>..., so an argument boundary is visible) and
# then execs GHDIR/gh, the unchanged stub build_stub_gh wrote. Put WRAPDIR ahead of GHDIR on PATH.
build_recording_wrapper() {
  local wrap="$1" ghdir="$2"
  mkdir -p "$wrap"
  printf '#!%s\n' "$bash_bin" > "$wrap/gh"
  printf 'log=%q\nstub=%q\n' "$wrap/.argv-calls" "$ghdir/gh" >> "$wrap/gh"
  cat >> "$wrap/gh" <<'GHEOF'
{ printf '<%s>' "$@"; printf '\n'; } >> "$log"
exec "$stub" "$@"
GHEOF
  chmod +x "$wrap/gh"
}

# expect_argv_log WRAPDIR EXPECTED — WRAPDIR/.argv-calls equals EXPECTED byte for byte.
expect_argv_log() {
  local actual
  actual="$(cat "$1/.argv-calls" 2>/dev/null || true)"
  [ "$actual" = "$2" ] || { __ok=0; __why="${__why}argv log differs:\n--- expected\n$2\n--- actual\n$actual\n"; }
}

# doctor-forge-argv-healthy — a healthy GitHub repo run through the doctor reaches gh with exactly
# the five calls it always made, in order: auth status, the default branch, the label list, the
# repo slug, and the classic branch-protection document.
# mutant:690-doctor-label-limit — the label list drops --limit 200.
# mutant:690-doctor-protection-swap — the protection path swaps the slug and the branch.
case_doctor_forge_argv_healthy() {
  local dir; dir="$(mk_repo doctor-forge-argv-healthy merge verbatim)"
  local ghdir="$tmpbase/doctor-forge-argv-healthy-gh" wrap="$tmpbase/doctor-forge-argv-healthy-wrap"
  build_stub_gh "$ghdir" main "" healthy
  build_recording_wrapper "$wrap" "$ghdir"
  run_doctor "$dir" "$wrap:$ghdir:$PATH"
  expect_rc 0
  expect_argv_log "$wrap" '<auth><status>
<repo><view><--json><defaultBranchRef><--jq><.defaultBranchRef.name>
<label><list><--limit><200><--json><name><--jq><.[].name>
<repo><view><--json><nameWithOwner><--jq><.nameWithOwner>
<api><repos/acme/demo/branches/main/protection>'
}

# doctor-forge-argv-rules — when the classic protection call fails, the doctor falls back to the
# branch's effective rules: the same four calls, the failed classic call, then the rules path.
# mutant:690-doctor-rules-ignored — the rules lookup asks for the classic path again.
case_doctor_forge_argv_rules() {
  local dir; dir="$(mk_repo doctor-forge-argv-rules merge verbatim)"
  local ghdir="$tmpbase/doctor-forge-argv-rules-gh" wrap="$tmpbase/doctor-forge-argv-rules-wrap"
  build_stub_gh "$ghdir" main "" rules-healthy
  build_recording_wrapper "$wrap" "$ghdir"
  run_doctor "$dir" "$wrap:$ghdir:$PATH"
  expect_rc 0
  expect_argv_log "$wrap" '<auth><status>
<repo><view><--json><defaultBranchRef><--jq><.defaultBranchRef.name>
<label><list><--limit><200><--json><name><--jq><.[].name>
<repo><view><--json><nameWithOwner><--jq><.nameWithOwner>
<api><repos/acme/demo/branches/main/protection>
<api><repos/acme/demo/rules/branches/main?per_page=100>'
}

# doctor-forge-no-backend — with no HARNESS_FORGE and an origin forge.sh does not recognise
# (every fixture's is example.invalid), the doctor prints one FAIL naming the cause and the fix,
# none of the three gh auth lines, and every gh-dependent check takes its "gh not ready" branch.
# mutant:690-doctor-nocheck — skips the backend check, so the doctor reaches gh anyway.
# mutant:695-doctor-line-without-backend — the backend line is printed with no usable backend.
case_doctor_forge_no_backend() {
  local dir; dir="$(mk_repo doctor-forge-no-backend merge verbatim)"
  doctor_forge=""
  run_doctor "$dir" "$stub_gh_dir:$PATH"
  expect_rc 1
  expect "FAIL  no usable forge backend"
  expect "origin host is not github.com or gitlab.com"
  expect_absent "forge backend: github"
  expect_absent "forge backend: could not tell"
  expect_absent "gh installed and authenticated"
  expect_absent "gh installed but not authenticated"
  expect_absent "gh (GitHub CLI) not installed"
  expect "skipped label check (gh not ready)"
}

# expect_backend_line LINE — the doctor printed exactly LINE as its one "forge backend:" line.
expect_backend_line() {
  local got
  needle_required expect_backend_line "$1" || return 0
  got="$(grep -F "forge backend:" <<<"$doctor_out" || true)"
  [ "$got" = "$1" ] || { __ok=0; __why="${__why}forge backend line: expected '$1', got '$got'\n"; }
}

# doctor-backend-env — the fixtures' default HARNESS_FORGE=github: one PASS naming the variable.
# mutant:695-doctor-env-origin-swapped — the env and origin messages trade places.
# mutant:695-doctor-backend-line-dropped — the doctor prints no backend line.
case_doctor_backend_env() {
  local dir; dir="$(mk_repo doctor-backend-env merge verbatim)"
  run_doctor "$dir" "$stub_gh_dir:$PATH"
  expect_backend_line "  PASS  forge backend: github (chosen by the HARNESS_FORGE environment variable)"
}

# doctor-backend-section — no override and a `## Forge` section naming github: one PASS naming the
# section.
# mutant:695-doctor-section-origin-swapped — the section and origin messages trade places.
case_doctor_backend_section() {
  local dir; dir="$(mk_repo doctor-backend-section merge verbatim)"
  printf '\n## Forge\n\n```\nhost: github\n```\n' >> "$dir/CLAUDE.md"
  doctor_forge=""
  run_doctor "$dir" "$stub_gh_dir:$PATH"
  expect_backend_line "  PASS  forge backend: github (chosen by the '## Forge' section of CLAUDE.md)"
}

# doctor-backend-origin — no override and no section, with a github.com origin: one PASS naming
# the origin host.
# mutant:695-doctor-env-origin-swapped — the same swap, seen from the other arm.
# mutant:695-doctor-section-origin-swapped — the same swap, seen from the other arm.
case_doctor_backend_origin() {
  local dir; dir="$(mk_repo doctor-backend-origin merge verbatim)"
  (cd "$dir" && git remote set-url origin https://github.com/acme/demo.git)
  doctor_forge=""
  run_doctor "$dir" "$stub_gh_dir:$PATH"
  expect_backend_line "  PASS  forge backend: github (chosen by the origin remote's host)"
}

# doctor-backend-unreadable — a forge.sh beside the doctor that answers `backend --how` with the
# bare name and passes every other call to the real one: a WARN saying so, no PASS line, and the
# auth check still runs.
# mutant:695-doctor-unreadable-silent — an unrecognised answer prints nothing.
case_doctor_backend_unreadable() {
  local dir; dir="$(mk_repo doctor-backend-unreadable merge verbatim)"
  mv "$dir/bin/forge.sh" "$dir/bin/forge-real.sh"
  {
    printf '#!%s\n' "$bash_bin"
    printf 'if [ "$*" = "backend --how" ]; then echo github; exit 0; fi\n'
    printf 'exec %q "$@"\n' "$dir/bin/forge-real.sh"
  } > "$dir/bin/forge.sh"
  chmod +x "$dir/bin/forge.sh"
  run_doctor "$dir" "$stub_gh_dir:$PATH"
  expect_backend_line "  WARN  forge backend: could not tell how it was chosen"
  expect "PASS  gh installed and authenticated"
}

# doctor-gh-not-installed — a PATH holding no gh at all: the auth check exits 127 and the doctor
# prints its not-installed FAIL, not the not-authenticated one.
# mutant:690-doctor-auth-arms-swapped — the 127 arm and the default arm trade messages.
case_doctor_gh_not_installed() {
  local dir; dir="$(mk_repo doctor-gh-not-installed merge verbatim)"
  local farm; farm="$(mk_farm "$tmpbase/doctor-gh-not-installed-farm")"
  run_doctor "$dir" "$farm"
  expect_rc 1
  expect "FAIL  gh (GitHub CLI) not installed"
  expect_absent "gh installed but not authenticated"
  expect_absent "gh installed and authenticated"
}

# doctor-gh-not-authenticated — a gh whose `auth status` exits 1: the doctor prints the
# not-authenticated FAIL naming the fix, and skips the gh-dependent checks.
# mutant:690-doctor-auth-arms-swapped — the same swap, seen from the other arm.
case_doctor_gh_not_authenticated() {
  local dir; dir="$(mk_repo doctor-gh-not-authenticated merge verbatim)"
  local ghdir="$tmpbase/doctor-gh-not-authenticated-gh"
  mkdir -p "$ghdir"
  printf '#!%s\ncase "$1" in auth) exit 1 ;; *) exit 1 ;; esac\n' "$bash_bin" > "$ghdir/gh"
  chmod +x "$ghdir/gh"
  run_doctor "$dir" "$ghdir:$PATH"
  expect_rc 1
  expect "FAIL  gh installed but not authenticated — run: gh auth login"
  expect_absent "gh (GitHub CLI) not installed"
  expect "skipped label check (gh not ready)"
}

# doctor-forge-decoy-not-run — the doctor runs forge.sh from its own directory only: a copy with no
# forge.sh beside it FAILs the backend check, and a decoy forge.sh earlier on PATH, which would
# answer it, never runs.
# mutant:690-doctor-path-first — looks forge.sh up on PATH before the script's own directory.
case_doctor_forge_decoy_not_run() {
  local dir; dir="$(mk_repo doctor-forge-decoy-not-run merge verbatim)"
  local decoy="$tmpbase/doctor-forge-decoy-not-run-decoy"
  mkdir -p "$decoy"
  rm -f "$dir/bin/forge.sh"
  printf '#!%s\ntouch %q\nexit 0\n' "$bash_bin" "$decoy/.ran" > "$decoy/forge.sh"
  chmod +x "$decoy/forge.sh"
  run_doctor "$dir" "$decoy:$stub_gh_dir:$PATH"
  expect_rc 1
  expect "FAIL  no usable forge backend"
  expect_absent "gh installed and authenticated"
  expect_no_file "$decoy/.ran"
}

# ---------------------------------------------------------------------------------------------
# The doctor on GitLab (#721): mk_repo's "merge" fixture with the GitLab backend beside the doctor,
# a gitlab.com origin and a fake glab first on PATH. run_gl_doctor runs it with HARNESS_FORGE=gitlab
# unless the case set $doctor_forge.

# build_doctor_glab DIR — an executable DIR/glab that accepts only `api <path> --method GET
# [--paginate]` for the reads the doctor makes, serving DIR/user.json, project.json, labels.json and
# protected.json. A read fails when DIR/reject-user, reject-project, reject-labels or
# reject-protected exists.
build_doctor_glab() {
  local dir="$1"
  { printf '#!%s\nd=%q\n' "$bash_bin" "$dir"; cat <<'EOF'
{ printf '<%s>' "$@"; printf '\n'; } >> "$d/.glab-calls"
[ "$1" = "api" ] && [ "$3" = "--method" ] && [ "$4" = "GET" ] || exit 1
case "${2%%\?*}" in
  user) site=user ;;
  projects/:id) site=project ;;
  projects/:id/labels) site=labels ;;
  projects/:id/protected_branches) site=protected ;;
  *) exit 1 ;;
esac
[ ! -f "$d/reject-$site" ] || { echo "fake-glab: HTTP 401" >&2; exit 1; }
cat "$d/$site.json"
EOF
  } > "$dir/glab"
  chmod +x "$dir/glab"
}

# mk_gl_repo NAME — the fixture: every lifecycle label, a protected main, a CI file, and a project
# whose settings pass every check. Prints the repository path; the fake glab is in its glab/.
mk_gl_repo() {
  local dir
  dir="$(mk_repo "$1" merge merge-allow-only)"
  cp "$root/bin/forge-gitlab.sh" "$dir/bin/forge-gitlab.sh"
  chmod +x "$dir/bin/forge-gitlab.sh"
  (cd "$dir" && git remote set-url origin https://gitlab.com/o/r.git)
  mkdir -p "$dir/glab"
  build_doctor_glab "$dir/glab"
  printf '{"id":1,"username":"alice"}\n' > "$dir/glab/user.json"
  printf '{"id":7,"path_with_namespace":"o/r","web_url":"https://gitlab.com/o/r","default_branch":"main","merge_method":"ff","squash_option":"default_on","autoclose_referenced_issues":true,"only_allow_merge_if_pipeline_succeeds":true,"ci_config_path":null}\n' > "$dir/glab/project.json"
  sed -nE 's/^create_or_update "([^"]+)".*/\1/p' "$root/bin/setup-labels.sh" \
    | jq -R -s -c 'split("\n") | map(select(length > 0) | {name: ., color: "#000000", description: null})' > "$dir/glab/labels.json"
  printf '[{"name":"main","allow_force_push":false,"push_access_levels":[{"access_level":40}],"merge_access_levels":[{"access_level":40}]}]\n' > "$dir/glab/protected.json"
  : > "$dir/.gitlab-ci.yml"
  printf '%s' "$dir"
}

# gl_settings DIR FILTER — rewrites the fixture's project through jq.
gl_settings() {
  jq -c "$2" "$1/glab/project.json" > "$1/glab/project.tmp" && mv "$1/glab/project.tmp" "$1/glab/project.json"
}

run_gl_doctor() {
  local dir="$1" forge="${doctor_forge-gitlab}"
  local doctor_forge="$forge"
  rm -f "$dir/glab/.glab-calls"
  run_doctor "$dir" "$dir/glab:$PATH"
}

# expect_one_line PREFIX LINE — exactly one line of the doctor's output holds PREFIX, and it is LINE.
expect_one_line() {
  local got
  needle_required expect_one_line "$1" || return 0
  got="$(grep -F -- "$1" <<<"$doctor_out" || true)"
  [ "$got" = "$2" ] || { __ok=0; __why="${__why}line '$1': expected '$2', got '$got'\n"; }
}

gl_merge_ok="  PASS  GitLab merge method: fast-forward"
gl_merge_bad="  FAIL  GitLab merge method: not fast-forward — choose \"Fast-forward merge\" under Settings > Merge requests"
gl_merge_unread="  WARN  GitLab merge method: could not read it"
gl_squash_ok="  PASS  GitLab squash setting: squashing is allowed"
gl_squash_bad="  FAIL  GitLab squash setting: \"Do not allow\" — allow squashing under Settings > Merge requests"
gl_squash_unread="  WARN  GitLab squash setting: could not read it, or it is not one this doctor knows"
gl_close_ok="  PASS  GitLab auto-close: a merged merge request closes its issue"
gl_close_off="  WARN  GitLab auto-close: off, so a merged merge request does not close its issue — turn on \"Auto-close referenced issues on default branch\" under Settings > Repository"
gl_close_unread="  WARN  GitLab auto-close: could not read it"
gl_ci_off="  PASS  GitLab CI file: none needed, \"Pipelines must succeed\" is off"
gl_ci_unread="  WARN  GitLab CI file: could not read \"Pipelines must succeed\""
gl_ci_unchecked="  WARN  GitLab CI file: the configured path is a URL, in another project or not a plain path, so it was not checked"
gl_ci_found() { printf '  PASS  GitLab CI file: %s exists ("Pipelines must succeed" is on)' "$1"; }
gl_ci_missing() { printf '  FAIL  GitLab CI file: "Pipelines must succeed" is on and there is no %s, so no merge request can merge' "$1"; }

# expect_gl_checks MERGE SQUASH CLOSE CI — the four settings lines, one each.
expect_gl_checks() {
  expect_one_line "GitLab merge method:" "$1"
  expect_one_line "GitLab squash setting:" "$2"
  expect_one_line "GitLab auto-close:" "$3"
  expect_one_line "GitLab CI file:" "$4"
}

# doctor-gl-healthy — a GitLab project set up as the harness needs: the backend and sign-in lines in
# GitLab words, the labels and branch protection read through the backend, one PASS for each of the
# four settings, and no .github/workflows note; then an unprotected branch.
# mutant:721-doctor-gl-env-line — no line for a backend chosen by the variable.
# mutant:721-doctor-gl-detect — a GitLab backend is not recognised.
# mutant:721-doctor-glab-ok — the sign-in line names gh.
# mutant:721-doctor-gl-workflow-note — the .github/workflows note is printed on GitLab.
case_doctor_gl_healthy() {
  local dir; dir="$(mk_gl_repo doctor-gl-healthy)"
  run_gl_doctor "$dir"
  expect_rc 0
  expect_backend_line "  PASS  forge backend: gitlab (chosen by the HARNESS_FORGE environment variable)"
  expect "  PASS  glab installed and authenticated"
  expect_absent "gh installed"
  expect "  PASS  default branch: main"
  expect "  PASS  all 13 lifecycle labels exist"
  expect "  PASS  branch protection enabled on main"
  expect "  PASS  branch protection: up-to-date branches are required"
  expect "  PASS  branch protection: 1 required status check context(s)"
  expect "  PASS  branch protection: required PR reviews are not configured"
  expect "merge autonomy: active"
  expect_absent "no .github/workflows file"
  expect_gl_checks "$gl_merge_ok" "$gl_squash_ok" "$gl_close_ok" "$(gl_ci_found .gitlab-ci.yml)"
  printf '[]\n' > "$dir/glab/protected.json"
  run_gl_doctor "$dir"
  expect "  WARN  no branch protection detected on main"
}

# doctor-gl-backend — a `## Forge` section or a gitlab.com origin chooses the backend: one PASS
# naming which.
# mutant:721-doctor-gl-section-line — no line for a backend chosen by the section.
# mutant:721-doctor-gl-origin-line — no line for a backend chosen by the origin.
case_doctor_gl_backend() {
  local dir doctor_forge=""; dir="$(mk_gl_repo doctor-gl-backend)"
  run_gl_doctor "$dir"
  expect_backend_line "  PASS  forge backend: gitlab (chosen by the origin remote's host)"
  expect_gl_checks "$gl_merge_ok" "$gl_squash_ok" "$gl_close_ok" "$(gl_ci_found .gitlab-ci.yml)"
  printf '\n## Forge\n\n```\nhost: gitlab\n```\n' >> "$dir/CLAUDE.md"
  run_gl_doctor "$dir"
  expect_backend_line "  PASS  forge backend: gitlab (chosen by the '## Forge' section of CLAUDE.md)"
}

# doctor-gl-method-squash — the merge method must be ff, and squash not "never"; a value that cannot
# be read, or a squash setting the doctor does not know, is a WARN.
# mutant:721-doctor-merge-any — a merge commit passes.
# mutant:721-doctor-merge-unread — a missing merge method is a FAIL.
# mutant:721-doctor-merge-soft — another merge method is only a WARN.
# mutant:721-doctor-squash-always — `always` is not recognised.
# mutant:721-doctor-squash-default-on — `default_on` is not recognised.
# mutant:721-doctor-squash-default-off — `default_off` is not recognised.
# mutant:721-doctor-squash-never — `never` is only a WARN.
# mutant:721-doctor-squash-unknown — an unknown squash setting passes.
case_doctor_gl_method_squash() {
  local dir value; dir="$(mk_gl_repo doctor-gl-method-squash)"
  for value in merge rebase_merge; do
    gl_settings "$dir" ".merge_method = \"$value\""
    run_gl_doctor "$dir"
    expect_rc 1
    expect_one_line "GitLab merge method:" "$gl_merge_bad"
  done
  for value in always default_on default_off; do
    gl_settings "$dir" ".squash_option = \"$value\""
    run_gl_doctor "$dir"
    expect_one_line "GitLab squash setting:" "$gl_squash_ok"
  done
  gl_settings "$dir" '.merge_method = "ff" | .squash_option = "never"'
  run_gl_doctor "$dir"
  expect_rc 1
  expect_one_line "GitLab squash setting:" "$gl_squash_bad"
  gl_settings "$dir" '.squash_option = "sometimes"'
  run_gl_doctor "$dir"
  expect_one_line "GitLab squash setting:" "$gl_squash_unread"
  gl_settings "$dir" 'del(.merge_method, .squash_option)'
  run_gl_doctor "$dir"
  expect_rc 0
  expect_one_line "GitLab merge method:" "$gl_merge_unread"
  expect_one_line "GitLab squash setting:" "$gl_squash_unread"
}

# doctor-gl-autoclose — auto-close off, or unreadable, is a WARN.
# mutant:721-doctor-close-off — auto-close off passes.
# mutant:721-doctor-close-unread — a missing setting passes.
case_doctor_gl_autoclose() {
  local dir; dir="$(mk_gl_repo doctor-gl-autoclose)"
  gl_settings "$dir" '.autoclose_referenced_issues = false'
  run_gl_doctor "$dir"
  expect_rc 0
  expect_one_line "GitLab auto-close:" "$gl_close_off"
  gl_settings "$dir" 'del(.autoclose_referenced_issues)'
  run_gl_doctor "$dir"
  expect_one_line "GitLab auto-close:" "$gl_close_unread"
}

# doctor-gl-ci-file — with "Pipelines must succeed" on, the CI file at ciConfigPath, or
# .gitlab-ci.yml, must exist; off, none is needed; unreadable is a WARN.
# mutant:721-doctor-ci-off — a project that does not require a pipeline is checked for a file.
# mutant:721-doctor-ci-missing — a missing file is only a WARN.
# mutant:721-doctor-ci-configured — the configured path is ignored.
# mutant:721-doctor-ci-directory — a directory at the path counts as the file.
# mutant:721-doctor-ci-empty — an empty path is not the default name.
# mutant:721-doctor-ci-unread — an unreadable pipeline setting passes.
case_doctor_gl_ci_file() {
  local dir; dir="$(mk_gl_repo doctor-gl-ci-file)"
  rm -f "$dir/.gitlab-ci.yml"
  run_gl_doctor "$dir"
  expect_rc 1
  expect_one_line "GitLab CI file:" "$(gl_ci_missing .gitlab-ci.yml)"
  gl_settings "$dir" '.only_allow_merge_if_pipeline_succeeds = false'
  run_gl_doctor "$dir"
  expect_rc 0
  expect_one_line "GitLab CI file:" "$gl_ci_off"
  gl_settings "$dir" '.only_allow_merge_if_pipeline_succeeds = true | .ci_config_path = "ci/build.yml"'
  run_gl_doctor "$dir"
  expect_one_line "GitLab CI file:" "$(gl_ci_missing ci/build.yml)"
  mkdir -p "$dir/ci"
  : > "$dir/ci/build.yml"
  run_gl_doctor "$dir"
  expect_one_line "GitLab CI file:" "$(gl_ci_found ci/build.yml)"
  gl_settings "$dir" '.ci_config_path = "ci"'
  run_gl_doctor "$dir"
  expect_rc 1
  expect_one_line "GitLab CI file:" "$(gl_ci_missing ci)"
  : > "$dir/.gitlab-ci.yml"
  gl_settings "$dir" '.ci_config_path = ""'
  run_gl_doctor "$dir"
  expect_one_line "GitLab CI file:" "$(gl_ci_found .gitlab-ci.yml)"
  gl_settings "$dir" 'del(.only_allow_merge_if_pipeline_succeeds)'
  run_gl_doctor "$dir"
  expect_one_line "GitLab CI file:" "$gl_ci_unread"
}

# doctor-gl-ci-path — a CI path that is a URL, names another project, is absolute, holds `..` or any
# other character, or is not a string is not looked up, though a file is there to find.
# mutant:721-doctor-ci-absolute — an absolute path is looked up.
# mutant:721-doctor-ci-dots — a path with `..` is looked up.
# mutant:721-doctor-ci-chars — a path with any character is looked up.
# mutant:721-doctor-ci-type — a path that is not a string reads as the default name.
case_doctor_gl_ci_path() {
  local dir value; dir="$(mk_gl_repo doctor-gl-ci-path)"
  mkdir -p "$dir/sub"
  : > "$dir/a b.yml"
  : > "$dir/ci.yml@group"
  for value in '"https://example.invalid/ci.yml"' '".gitlab-ci.yml@group/project"' '"ci.yml@group"' '"/.gitlab-ci.yml"' \
      '"sub/../.gitlab-ci.yml"' '"a b.yml"' '5'; do
    gl_settings "$dir" ".ci_config_path = $value"
    run_gl_doctor "$dir"
    expect_rc 0
    expect_one_line "GitLab CI file:" "$gl_ci_unchecked"
  done
}

# doctor-gl-crlf — a jq that ends its lines with CRLF reads the four settings alike.
# mutant:721-doctor-gl-crlf — the settings are read with bare jq.
case_doctor_gl_crlf() {
  local dir jqdir="$tmpbase/doctor-gl-crlf-jq" doctor_forge=gitlab; dir="$(mk_gl_repo doctor-gl-crlf)"
  build_stub_crlf_jq "$jqdir"
  run_doctor "$dir" "$jqdir:$dir/glab:$PATH"
  expect_gl_checks "$gl_merge_ok" "$gl_squash_ok" "$gl_close_ok" "$(gl_ci_found .gitlab-ci.yml)"
}

# doctor-gl-signed-out — a failed sign-in: the GitLab FAIL line, each of the four settings a WARN,
# and no project read.
# mutant:721-doctor-glab-auth-arms — the two failure lines are swapped.
# mutant:721-doctor-gl-not-ready — the settings are read although sign-in failed.
case_doctor_gl_signed_out() {
  local dir; dir="$(mk_gl_repo doctor-gl-signed-out)"
  : > "$dir/glab/reject-user"
  run_gl_doctor "$dir"
  expect_rc 1
  expect "  FAIL  glab installed but not authenticated — run: glab auth login"
  expect_absent "gh auth login"
  expect_absent "not installed"
  expect_gl_checks "$gl_merge_unread" "$gl_squash_unread" "$gl_close_unread" "$gl_ci_unread"
  [ "$(cat "$dir/glab/.glab-calls")" = "<api><user><--method><GET>" ] \
    || { __ok=0; __why="${__why}calls: $(cat "$dir/glab/.glab-calls")\n"; }
}

# doctor-gl-not-installed — no glab on PATH: the not-installed FAIL and four WARNs.
# mutant:721-doctor-glab-auth-arms — the same swap, seen from the other arm.
case_doctor_gl_not_installed() {
  local dir farm doctor_forge=gitlab; dir="$(mk_gl_repo doctor-gl-not-installed)"
  farm="$(mk_farm "$tmpbase/doctor-gl-not-installed-farm")"
  run_doctor "$dir" "$farm"
  expect_rc 1
  expect "  FAIL  glab (GitLab CLI) not installed"
  expect_absent "not authenticated"
  expect_gl_checks "$gl_merge_unread" "$gl_squash_unread" "$gl_close_unread" "$gl_ci_unread"
}

# doctor-gl-not-on-github — a GitHub repository gets none of the four lines, no GitLab wording, and
# keeps the .github/workflows note.
# mutant:721-doctor-gl-always — the GitLab checks run on every backend.
case_doctor_gl_not_on_github() {
  local dir; dir="$(mk_repo doctor-gl-not-on-github merge merge-allow-only)"
  run_doctor "$dir" "$stub_gh_dir:$PATH"
  expect_rc 0
  expect "  PASS  gh installed and authenticated"
  expect "no .github/workflows file"
  expect_absent "GitLab"
  expect_absent "glab"
}

# record-forge-argv — check-decision-record.sh, run end to end against the recording wrapper, reaches
# gh with exactly the one body read it always made, through forge.sh and its backend.
# mutant:691-record-field — the body read asks for more fields than the body.
case_record_forge_argv() {
  local dir; dir="$(mk_repo record-forge-argv scoped verbatim)"
  local ghdir="$tmpbase/record-forge-argv-gh" wrap="$tmpbase/record-forge-argv-wrap"
  build_stub_gh "$ghdir"
  build_recording_wrapper "$wrap" "$ghdir"
  write_record_body "$ghdir" '## Binding decisions

### Escalation triggers
text

### Migration posture
text

### Worked example
text'
  run_record_check "$dir" "$wrap:$ghdir:$PATH" 42
  expect_rc 0
  expect "PASS  section: Binding decisions"
  expect_argv_log "$wrap" '<issue><view><42><--json><body>'
}

# record-forge-no-backend — with no HARNESS_FORGE and an origin forge.sh does not recognise, the
# checker exits 2 before it fetches anything: forge.sh's own message and the checker's own line,
# no report, and no gh call. The runner merges stdout and stderr, so no stream is claimed.
# mutant:691-record-nocheck — deletes the up-front check, so the fetch runs against the unusable backend.
case_record_forge_no_backend() {
  local dir; dir="$(mk_repo record-forge-no-backend scoped verbatim)"
  local ghdir="$tmpbase/record-forge-no-backend-gh" wrap="$tmpbase/record-forge-no-backend-wrap"
  local doctor_forge=""
  build_stub_gh "$ghdir"
  build_recording_wrapper "$wrap" "$ghdir"
  write_record_body "$ghdir" '## Binding decisions

### Escalation triggers
text'
  run_record_check "$dir" "$wrap:$ghdir:$PATH" 42
  expect_rc 2
  expect "check-decision-record.sh: no usable forge backend"
  expect "origin host is not github.com or gitlab.com"
  expect_absent "== decision record"
  expect_no_file "$wrap/.argv-calls"
}

# record-forge-decoy-not-run — check-decision-record.sh runs forge.sh from its own directory only: a
# copy with no forge.sh beside it exits 2, and a decoy forge.sh earlier on PATH, which would answer
# the check, never runs.
# mutant:691-record-path-first — looks forge.sh up on PATH before the script's own directory.
case_record_forge_decoy_not_run() {
  local dir; dir="$(mk_repo record-forge-decoy-not-run scoped verbatim)"
  local ghdir="$tmpbase/record-forge-decoy-not-run-gh" decoy="$tmpbase/record-forge-decoy-not-run-decoy"
  build_stub_gh "$ghdir"
  mkdir -p "$decoy"
  rm -f "$dir/bin/forge.sh"
  printf '#!%s\ntouch %q\nexit 0\n' "$bash_bin" "$decoy/.ran" > "$decoy/forge.sh"
  chmod +x "$decoy/forge.sh"
  run_record_check "$dir" "$decoy:$ghdir:$PATH" 42
  expect_rc 2
  expect "check-decision-record.sh: no usable forge backend"
  expect_no_file "$decoy/.ran"
}

# template-forge-merge-denied — the merge verb stays denied under the forge layer as it is under the
# forge CLI: the permission template's deny list carries the forge.sh change merge entry, and the
# Codex rules template forbids the same three-word prefix.
# mutant:691-template-deny-dropped — drops the entry from the permission template's deny list.
# mutant:691-rules-forbid-dropped — drops the forbidden rule from the Codex rules template.
case_template_forge_merge_denied() {
  local hits
  hits="$(jq -r '.permissions.deny[] | select(. == "Bash(forge.sh change merge:*)")' "$root/templates/repo-settings.json")"
  [ "$hits" = "Bash(forge.sh change merge:*)" ] || { __ok=0; __why="${__why}the deny entry is missing from the permission template\n"; }
  grep -qF -- 'prefix_rule(pattern = ["forge.sh", "change", "merge"], decision = "forbidden"' "$root/templates/codex.rules" \
    || { __ok=0; __why="${__why}the forbidden rule is missing from the Codex rules template\n"; }
}

# scratch-roots-* (#742) — the doctor's scratch-root report, on both providers. The sibling
# bin/harness-scratch.sh is run by a fixed path, so a case that needs a given total replaces the
# fixture's own copy with a stub; scratch-roots-none and -unknown run the real script.
# scratch_stub PLUGIN_DIR RC [LINE...] — replace PLUGIN_DIR/bin/harness-scratch.sh with a stub that
# prints each LINE and exits RC.
scratch_stub() {
  local f="$1/bin/harness-scratch.sh" rc="$2" line
  shift 2
  {
    printf '#!%s\n' "$bash_bin"
    for line in "$@"; do printf "printf '%%s\\\\n' '%s'\n" "$line"; done
    printf 'exit %s\n' "$rc"
  } > "$f"
  chmod +x "$f"
}

# mutant:742-doctor-section-dropped — the doctor never runs the scratch script.
case_scratch_roots_none() {
  local dir; dir="$(mk_repo scratch-roots-none base verbatim)"
  run_doctor "$dir" "$stub_gh_dir:$PATH"
  expect_rc 0
  expect "PASS  scratch roots: none"
}

# mutant:742-doctor-warn-at-limit — a total equal to the limit is reported as over it.
case_scratch_roots_within() {
  local dir; dir="$(mk_repo scratch-roots-within base verbatim)"
  scratch_stub "$dir" 0 "root run-id=a size-kb=10485759 path=/x/one" "root run-id=b size-kb=1 path=/x/two" \
    "roots=2 total-kb=10485760"
  run_doctor "$dir" "$stub_gh_dir:$PATH"
  expect_rc 0
  expect "PASS  scratch roots: 2 root(s), 10240 MB in total"
  expect_absent "WARN  scratch roots"
}

# mutant:742-doctor-limit-raised — the warning limit is far above 10 GB.
# mutant:742-doctor-paths-dropped — the over-limit warning names no path.
case_scratch_roots_over() {
  local dir; dir="$(mk_repo scratch-roots-over base verbatim)"
  scratch_stub "$dir" 0 "root run-id=a size-kb=10485760 path=/x/one two" "root run-id=b size-kb=1 path=/x/three" \
    "roots=2 total-kb=10485761"
  run_doctor "$dir" "$stub_gh_dir:$PATH"
  expect_rc 0
  expect "WARN  scratch roots: 2 root(s) hold 10240 MB, over the 10 GB warning limit"
  expect "more than 3 days after"
  expect "/x/one two, /x/three"
  expect_absent "PASS  scratch roots"
}

# mutant:742-doctor-unknown-ignored — a root whose size cannot be read passes.
case_scratch_roots_unknown() {
  local dir id="run-20260101T000000Z-111"; dir="$(mk_repo scratch-roots-unknown base verbatim)"
  mkdir -p "$dir/.git/trail-blazer/scratch"
  printf 'not a record\n' > "$dir/.git/trail-blazer/scratch/$id"
  run_doctor "$dir" "$stub_gh_dir:$PATH"
  expect_rc 0
  expect "WARN  scratch roots: could not read the size of 1 of 1 root(s)"
  expect_absent "PASS  scratch roots"
}

# mutant:742-doctor-unreadable-pass — a missing, failing or unparseable status passes.
case_scratch_roots_missing() {
  local dir variant
  for variant in missing failing garbled; do
    dir="$(mk_repo "scratch-roots-$variant" base verbatim)"
    case "$variant" in
      missing) rm "$dir/bin/harness-scratch.sh" ;;
      failing) scratch_stub "$dir" 2 "roots=0 total-kb=0" ;;
      garbled) scratch_stub "$dir" 0 "roots=0 total-kb=unknown" ;;
    esac
    run_doctor "$dir" "$stub_gh_dir:$PATH"
    expect_rc 0
    expect "WARN  scratch roots: size could not be read"
    expect_absent "PASS  scratch roots"
  done
}

# mutant:742-doctor-claude-only — the scratch section is skipped under --provider codex.
case_scratch_roots_codex() {
  mk_cx_doctor cx-doctor-scratch-roots
  local cxstub="$tmpbase/cx-doctor-scratch-roots-stub"
  mkdir -p "$cxstub"
  build_stub_codex "$cxstub" reply "codex-cli 0.157.1"
  mk_hooks_reply "$cxstub" "$cx_plugin" "$cx_top" trusted
  scratch_stub "$cx_plugin" 0 "root run-id=a size-kb=10485761 path=/x/one" "roots=1 total-kb=10485761"
  run_doctor_at "$cx_plugin" "$cx_repo" "$cxstub:$stub_gh_dir:$PATH" --provider codex
  expect_rc 0
  expect "WARN  scratch roots: 1 root(s) hold 10240 MB"
}

# name|fn|desc
# --- integration branches (#761) ---------------------------------------------------------------
# The doctor's report for the "Integration branches" section and for --integration-branch. The
# fixture's origin is a bare repository beside it, so bin/integration-base.sh's ls-remote and fetch
# are real; gh is a stub.

int_section_text() {
  printf '\n## Integration branches\n\n```\n%s\n```\n' "$1"
}

# mk_int_origin DIR NAME OWN — commits DIR/CLAUDE.md, with the declaration of integration/v5
# appended, to main on a new bare origin. OWN: declared (integration/v5 holds the section), bare (it
# was cut before the section) or missing (no such branch).
mk_int_origin() {
  local dir="$1" origin="$tmpbase/$2-origin.git" own="$3"
  (
    cd "$dir" &&
    git init -q --bare "$origin" &&
    { git remote get-url origin >/dev/null 2>&1 || git remote add origin "$origin"; } &&
    git remote set-url origin "$origin" &&
    git config user.name "doctor-tests" &&
    git config user.email "doctor-tests@example.invalid" &&
    git config commit.gpgsign false &&
    git symbolic-ref HEAD refs/heads/main &&
    git add CLAUDE.md &&
    git commit -q -m base || exit 1
    if [ "$own" = bare ]; then git push -q origin HEAD:refs/heads/integration/v5 || exit 1; fi
    int_section_text 'milestone: v5.0.0 = integration/v5' >> CLAUDE.md
    git commit -q -a -m declare &&
    git push -q origin HEAD:refs/heads/main || exit 1
    if [ "$own" = declared ]; then git push -q origin HEAD:refs/heads/integration/v5 || exit 1; fi
  ) >/dev/null 2>&1
}

mk_int_doctor() {
  local dir
  dir="$(mk_repo "$1" base verbatim)"
  mk_int_origin "$dir" "$1" "$2"
  printf '%s' "$dir"
}

int_workflow() {
  mkdir -p "$1/.github/workflows"
  printf '%b' "$2" > "$1/.github/workflows/${3:-ci.yml}"
}

# int_gh GHDIR MODE — the healthy stub gh, with integration/v5's protection answered by MODE
# (classic, ruleset or none) and every api path logged to GHDIR/api-calls.
int_gh() {
  local ghdir="$1" mode="$2"
  build_stub_gh "$ghdir" main "" healthy
  mv "$ghdir/gh" "$ghdir/gh-inner"
  {
    printf '#!%s\n' "$bash_bin"
    printf 'here=%q\nmode=%q\n' "$ghdir" "$mode"
    cat <<'EOF'
if [ "$1" = api ]; then
  printf '%s\n' "$2" >> "$here/api-calls"
  case "$2" in
    repos/acme/demo/branches/integration/v5/protection)
      if [ "$mode" = classic ]; then cat "$here/gh-protection.json"; exit 0; fi
      exit 1 ;;
    "repos/acme/demo/rules/branches/integration/v5?per_page=100")
      if [ "$mode" = ruleset ]; then echo '[{"type":"pull_request","parameters":{}}]'; exit 0; fi
      exit 1 ;;
  esac
fi
exec "$here/gh-inner" "$@"
EOF
  } > "$ghdir/gh"
  chmod +x "$ghdir/gh"
}

# int_line TEXT — one report line of integration/v5.
int_line() { expect "integration branch integration/v5: $1"; }

# integration-doctor-absent — no section, then one only inside a comment: not one line about it.
# mutant:761-doctor-absent-report — reports a branch although nothing is declared.
case_integration_doctor_absent() {
  local dir ghdir="$tmpbase/int-doctor-absent-gh"
  dir="$(mk_repo int-doctor-absent base verbatim)"
  build_stub_gh "$ghdir" main "" healthy
  run_doctor "$dir" "$ghdir:$PATH"
  expect_rc 0
  expect_absent "integration branch"
  expect_absent "Integration branches"
  { printf '\n<!--'; int_section_text 'milestone: v5.0.0 = integration/v5'; printf -- '-->\n'; } >> "$dir/CLAUDE.md"
  run_doctor "$dir" "$ghdir:$PATH"
  expect_rc 0
  expect_absent "integration branch"
  expect_absent "Integration branches"
}

# integration-doctor-declared — a declared, synced, protected branch with CI: four PASS lines, and
# the default branch's own protection line as before.
# mutant:761-doctor-report-dropped — the full run never reports the declared branches.
# mutant:761-doctor-protection-default — the integration branch's lookup asks for the default branch.
case_integration_doctor_declared() {
  local dir ghdir="$tmpbase/int-doctor-declared-gh"
  dir="$(mk_int_doctor int-doctor-declared declared)"
  int_workflow "$dir" 'on:\n  pull_request:\n    branches: [main, "integration/*"]\n'
  int_gh "$ghdir" classic
  run_doctor "$dir" "$ghdir:$PATH"
  expect_rc 0
  expect "branch protection enabled on main"
  int_line "exists on origin"
  int_line "its own CLAUDE.md holds the section"
  int_line "CI runs on pull requests against it"
  int_line "branch protection enabled"
  expect "  PASS  integration branch integration/v5: branch protection enabled"
  grep -qxF -- 'repos/acme/demo/branches/integration/v5/protection' "$ghdir/api-calls" \
    || { __ok=0; __why="${__why}integration/v5's protection was not read\n"; }
}

# integration-doctor-ruleset — protection found through a ruleset.
case_integration_doctor_ruleset() {
  local dir ghdir="$tmpbase/int-doctor-ruleset-gh"
  dir="$(mk_int_doctor int-doctor-ruleset declared)"
  int_gh "$ghdir" ruleset
  run_doctor "$dir" "$ghdir:$PATH"
  expect_rc 0
  int_line "branch protection enabled (via rulesets)"
}

# integration-doctor-unprotected — Claude Code warns; the default branch's own line stays a PASS.
# mutant:761-doctor-unprotected-pass — an unprotected integration branch passes.
case_integration_doctor_unprotected() {
  local dir ghdir="$tmpbase/int-doctor-unprotected-gh"
  dir="$(mk_int_doctor int-doctor-unprotected declared)"
  int_gh "$ghdir" none
  run_doctor "$dir" "$ghdir:$PATH"
  expect_rc 0
  expect "  WARN  integration branch integration/v5: no branch protection detected (or no admin scope to check)"
  expect "branch protection enabled on main"
}

# integration-doctor-codex — under --provider codex an unprotected integration branch is a FAIL, and
# so is one whose protection cannot be checked.
# mutant:761-doctor-codex-warn — Codex warns instead.
case_integration_doctor_codex() {
  mk_cx_doctor int-doctor-codex
  mk_int_origin "$cx_repo" int-doctor-codex declared
  local ghdir="$tmpbase/int-doctor-codex-gh"
  int_gh "$ghdir" none
  local cxstub="$tmpbase/int-doctor-codex-stub"
  mkdir -p "$cxstub"
  build_stub_codex "$cxstub" reply "codex-cli 0.157.1"
  mk_hooks_reply "$cxstub" "$cx_plugin" "$cx_top" trusted
  run_doctor_at "$cx_plugin" "$cx_repo" "$cxstub:$ghdir:$PATH" --provider codex
  expect_rc 1
  expect "  FAIL  integration branch integration/v5: no branch protection detected (or no admin scope to check) — on Codex this is a FAIL"
  int_line "exists on origin"
  printf '#!%s\nexit 1\n' "$bash_bin" > "$ghdir/gh"
  run_doctor_at "$cx_plugin" "$cx_repo" "$cxstub:$ghdir:$PATH" --provider codex --integration-branch integration/v5
  expect_rc 1
  expect "  FAIL  integration branch integration/v5: could not check branch protection (gh not ready)"
}

# integration-doctor-missing — a declared branch that origin does not have.
case_integration_doctor_missing() {
  local dir ghdir="$tmpbase/int-doctor-missing-gh"
  dir="$(mk_int_doctor int-doctor-missing missing)"
  int_gh "$ghdir" none
  run_doctor "$dir" "$ghdir:$PATH"
  expect_rc 0
  expect "  WARN  integration branch integration/v5: not on origin"
  expect "  WARN  integration branch integration/v5: its own CLAUDE.md was not checked (no such branch on origin)"
}

# integration-doctor-unsynced — the branch was cut before the declaration.
# mutant:761-doctor-unsynced-pass — a declared branch without the section passes.
case_integration_doctor_unsynced() {
  local dir ghdir="$tmpbase/int-doctor-unsynced-gh"
  dir="$(mk_int_doctor int-doctor-unsynced bare)"
  int_gh "$ghdir" classic
  run_doctor "$dir" "$ghdir:$PATH"
  expect_rc 0
  int_line "exists on origin"
  expect "  WARN  integration branch integration/v5: its own CLAUDE.md does not hold the section"
}

# integration-doctor-malformed — one WARN naming the token, and no per-branch line.
# mutant:761-doctor-malformed-silent — a malformed section is not reported.
case_integration_doctor_malformed() {
  local dir ghdir="$tmpbase/int-doctor-malformed-gh"
  dir="$(mk_repo int-doctor-malformed base verbatim)"
  int_section_text 'milestone: v5.0.0 = feature/v5' >> "$dir/CLAUDE.md"
  build_stub_gh "$ghdir" main "" healthy
  run_doctor "$dir" "$ghdir:$PATH"
  expect_rc 0
  expect "  WARN  integration branches: the 'Integration branches' section of CLAUDE.md is malformed (bad-branch)"
  expect_absent "integration branch integration/"
}

# int_tree DIR — every file outside .git with its checksum, and the executable ones.
int_tree() {
  (cd "$1" && find . -path ./.git -prune -o -type f -print | sort | while IFS= read -r f; do
    printf '%s %s %s\n' "$f" "$(cksum < "$f")" "$([ -x "$f" ] && echo x || echo -)"
  done)
}

# integration-doctor-flag — --integration-branch on a declared branch: the remote, forge, sign-in, jq
# and default branch lines and the four report lines, nothing else, and neither automatic fix.
# mutant:761-doctor-flag-no-stop — the flag runs the whole doctor too.
# mutant:761-doctor-flag-declared-lost — a listed branch is treated as undeclared.
case_integration_doctor_flag() {
  local dir ghdir="$tmpbase/int-doctor-flag-gh" before lines
  dir="$(mk_int_doctor int-doctor-flag bare)"
  int_gh "$ghdir" classic
  chmod -x "$dir/bin/harness-version.sh"
  rm -f "$dir/.claude/LESSONS.md"
  before="$(int_tree "$dir")"
  run_doctor_at "$dir" "$dir" "$ghdir:$PATH" --integration-branch integration/v5
  expect_rc 0
  expect "git remote 'origin' configured"
  expect "forge backend: github"
  expect "gh installed and authenticated"
  expect "jq installed"
  expect "default branch: main"
  expect "  WARN  integration branch integration/v5: its own CLAUDE.md does not hold the section"
  int_line "branch protection enabled"
  lines="$(grep -cE '^  (PASS|WARN|FAIL)  ' <<<"$doctor_out")"
  [ "$lines" = 9 ] || { __ok=0; __why="${__why}expected 9 verdict lines, got $lines\n"; }
  [ "$before" = "$(int_tree "$dir")" ] || { __ok=0; __why="${__why}a file of the repository changed\n"; }
  [ ! -e "$dir/.claude/LESSONS.md" ] || { __ok=0; __why="${__why}LESSONS.md was seeded\n"; }
}

# integration-doctor-flag-undeclared — a branch the checkout does not declare: a missing section on
# it is information, and a missing branch still warns.
# mutant:761-doctor-flag-undeclared-warn — an undeclared branch warns for a missing section.
case_integration_doctor_flag_undeclared() {
  local dir ghdir="$tmpbase/int-doctor-flag-u-gh"
  dir="$(mk_int_doctor int-doctor-flag-u declared)"
  int_gh "$ghdir" classic
  (cd "$dir" && git push -q origin HEAD~1:refs/heads/integration/other) >/dev/null 2>&1
  run_doctor "$dir" "$ghdir:$PATH"
  run_doctor_at "$dir" "$dir" "$ghdir:$PATH" --integration-branch integration/other
  expect "  PASS  integration branch integration/other: exists on origin"
  expect "  PASS  integration branch integration/other: its own CLAUDE.md does not hold the section (this checkout does not declare the branch)"
  run_doctor_at "$dir" "$dir" "$ghdir:$PATH" --integration-branch integration/none
  expect "  WARN  integration branch integration/none: not on origin"
}

# integration-doctor-flag-name — a name outside the grammar, or no name, exits 2 before any check.
# mutant:761-doctor-name-unchecked — any name is accepted.
case_integration_doctor_flag_name() {
  local dir name
  dir="$(mk_repo int-doctor-flag-name base verbatim)"
  for name in main integration/ integration/a/b integration/a..b integration/a.lock integration/.a \
              "integration/$(printf '%0100d' 0)" ''; do
    run_doctor_at "$dir" "$dir" "$PATH" --integration-branch "$name"
    [ "$doctor_rc" -eq 2 ] || { __ok=0; __why="${__why}[$name]: rc $doctor_rc, expected 2\n"; }
    expect_absent "  PASS  "
  done
  run_doctor_at "$dir" "$dir" "$PATH" --integration-branch
  expect_rc 2
  expect "usage: check-harness.sh"
}

# int_ci WANT WORKFLOW — the CI line for integration/v5 with WORKFLOW as the one workflow file.
# $int_dir and $int_path are the case's fixture.
int_ci() {
  local want line
  int_workflow "$int_dir" "$2"
  run_doctor_at "$int_dir" "$int_dir" "$int_path" --integration-branch integration/v5
  case "$1" in
    yes) want="  PASS  integration branch integration/v5: CI runs on pull requests against it" ;;
    no) want="  WARN  integration branch integration/v5: CI does not run on pull requests against it" ;;
    *) want="  WARN  integration branch integration/v5: could not tell whether CI runs on pull requests against it" ;;
  esac
  grep -qF -- "$want" <<<"$doctor_out" && return 0
  line="$(grep -F -- 'pull requests against it' <<<"$doctor_out")"
  __ok=0; __why="${__why}[$2]: expected $1, got: $line\n"
}

# int_ci_fixture NAME — sets int_dir and int_path; the branch is not on origin, so no fetch runs.
int_ci_fixture() {
  int_dir="$(mk_int_doctor "$1" missing)"
  int_gh "$tmpbase/$1-gh" none
  int_path="$tmpbase/$1-gh:$PATH"
}

# integration-doctor-ci-yes — the shapes that certainly run CI on a pull request into the branch.
# mutant:761-doctor-ci-exact — a branches list holding the exact name no longer counts.
case_integration_doctor_ci_yes() {
  local int_dir int_path
  int_ci_fixture int-doctor-ci-yes
  int_ci yes 'on: pull_request\n'
  int_ci yes 'name: ci\n"on": [push, pull_request]\n'
  int_ci yes 'on:\n  - push\n  - pull_request\n'
  int_ci yes "on:\n  push:\n    branches: [main]\n  pull_request:   # every base, don't filter\n"
  int_ci yes 'on:\r\n  pull_request:\r\n    branches: [main, integration/v5]\r\njobs: {}\r\n'
  int_ci yes "on:\n  pull_request:\n    branches: ['**']\n"
  int_ci yes 'on:\n  pull_request:\n    branches:\n      - main\n      - "integration/**"\n'
  int_ci yes 'on:\n  pull_request:\n    branches:\n    - integration/*\n  workflow_dispatch:\n'
}

# integration-doctor-ci-no — no pull_request trigger, or only other literal branch names.
# mutant:761-doctor-ci-no-as-yes — a list of other names counts.
case_integration_doctor_ci_no() {
  local int_dir int_path
  int_ci_fixture int-doctor-ci-no
  int_ci no 'on: push\n'
  int_ci no 'on:\n  push:\n    branches: [integration/v5]\n'
  int_ci no 'on:\n  pull_request:\n    branches: [main]\n'
  int_ci no 'on:\n  pull_request:\n    branches:\n      - main\n      - release/v1\n'
  int_ci no 'on: [push, workflow_dispatch]\njobs:\n  pull_request:\n    runs-on: x\n'
}

# integration-doctor-ci-unknown — every other shape, no workflow at all, and two files of which none
# says yes.
# mutant:761-doctor-ci-negation — a negated item no longer makes the answer unknown.
# mutant:761-doctor-ci-filtered — another filter under pull_request is ignored.
case_integration_doctor_ci_unknown() {
  local int_dir int_path
  int_ci_fixture int-doctor-ci-unknown
  run_doctor_at "$int_dir" "$int_dir" "$int_path" --integration-branch integration/v5
  int_line "could not tell whether CI runs on pull requests against it"
  int_ci unknown "on:\n  pull_request:\n    branches: ['**', '!integration/v5']\n"
  int_ci unknown "on:\n  pull_request:\n    branches: ['release/*']\n"
  int_ci unknown 'on:\n  pull_request:\n    paths: [src/**]\n'
  int_ci unknown 'on:\n  pull_request:\n    branches-ignore: [main]\n'
  int_ci unknown 'on:\n  pull_request:\n    branches: []\n'
  int_ci unknown 'on: pull_request_target\n'
  int_ci unknown 'on:\n  pull_request_target:\n'
  int_ci unknown 'on: {pull_request: {}}\n'
  int_ci unknown 'on:\n  pull_request: &pr\n'
  int_ci unknown 'on:\n\tpull_request:\n'
  int_ci unknown 'name: ci\n'
  int_ci unknown 'on:\n  pull_request:\n    branches: *shared\n'
  int_workflow "$int_dir" 'on: push\n' other.yaml
  int_ci no 'on: push\n'
  int_ci unknown 'on: {pull_request: {}}\n'
  int_ci yes 'on: pull_request\n'
}

# integration-doctor-gitlab — on GitLab the CI line is always could not tell, even beside a GitHub
# workflow; protection is read from the project's protected branches.
# mutant:761-doctor-gitlab-ci — GitLab reads the GitHub workflows.
case_integration_doctor_gitlab() {
  local dir doctor_forge=gitlab origin real_git stubs="$tmpbase/int-doctor-gl-git"
  dir="$(mk_gl_repo int-doctor-gl)"
  cp "$root/bin/integration-base.sh" "$dir/bin/integration-base.sh"
  mk_int_origin "$dir" int-doctor-gl declared
  origin="$tmpbase/int-doctor-gl-origin.git"
  # The origin url names gitlab.com, which the backend checks answers against; only the reader's
  # ls-remote and fetch are sent to the bare repository.
  (cd "$dir" && git remote set-url origin https://gitlab.com/o/r.git)
  real_git="$(command -v git)"
  mkdir -p "$stubs"
  printf '#!%s\ncase "$1" in ls-remote|fetch) exec %q -c url.%q.insteadOf=https://gitlab.com/o/r.git "$@" ;; esac\nexec %q "$@"\n' \
    "$bash_bin" "$real_git" "$origin" "$real_git" > "$stubs/git"
  chmod +x "$stubs/git"
  int_workflow "$dir" 'on: pull_request\n'
  run_doctor "$dir" "$stubs:$dir/glab:$PATH"
  int_line "exists on origin"
  int_line "its own CLAUDE.md holds the section"
  int_line "could not tell whether CI runs on pull requests against it"
  int_line "no branch protection detected"
  printf '[{"name":"integration/*","allow_force_push":false,"push_access_levels":[{"access_level":40}],"merge_access_levels":[{"access_level":40}]}]\n' > "$dir/glab/protected.json"
  run_doctor "$dir" "$stubs:$dir/glab:$PATH"
  expect "  PASS  integration branch integration/v5: branch protection enabled"
}

cases=(
  "settings-missing|case_settings_missing|settings block: file missing"
  "settings-unparseable|case_settings_unparseable|settings block: invalid JSON"
  "settings-parsed|case_settings_parsed|settings block: verbatim template (clean control)"
  "drift-missing-entries|case_drift_missing_entries|template-diff: one allow + one deny entry missing"
  "drift-missing-ask|case_drift_missing_ask|#761: a missing ask entry is a WARN, and the template is not reported as matched"
  "drift-merge-deny-lifted|case_drift_merge_deny_lifted|template-diff: merge deny excluded from drift"
  "template-missing|case_template_missing|template-diff: fixture's own template deleted"
  "ratchet-never-executes|case_ratchet_never_executes|ratchet measurement command is looked up, never executed"
  "merge-allow-only|case_merge_allow_only|entry_has: merge rule in allow only"
  "merge-postdeploy|case_merge_postdeploy|post-merge verification sub-block: identical merge-autonomy verdict, declared command never executed, declared-state count correct across a fence-internal comment"
  "postdeploy-no-fence|case_postdeploy_no_fence|post-merge verification: heading present but no fenced commands -> WARN"
  "postdeploy-absent|case_postdeploy_absent|post-merge verification: no sub-heading at all -> informational PASS, not declared"
  "merge-ci-present|case_merge_ci_present|merge verdict: no-CI note absent when a workflow file exists"
  "ci-uses-tag-pinned|case_ci_uses_tag_pinned|CI action pinning: tag-pinned uses: ref under merge autonomy -> WARN naming file:ref"
  "ci-uses-sha-pinned|case_ci_uses_sha_pinned|CI action pinning: SHA-pinned uses: ref, commented-out unpinned line -> PASS, comment-stripping control"
  "ci-uses-no-merge-policy|case_ci_uses_no_merge_policy|CI action pinning: tag-pinned uses: ref with no Merge autonomy policy section -> no output at all"
  "ci-uses-composite-tag-pinned|case_ci_uses_composite_tag_pinned|CI action pinning: local composite action's tag-pinned uses: ref surfaced (#179 repro), local-to-local ref skipped"
  "ci-uses-composite-sha-pinned|case_ci_uses_composite_sha_pinned|CI action pinning: workflow + composite-action refs share one counter, commented-out uses: line inside action file excluded by the anchored extraction grep"
  "ci-uses-composite-nested|case_ci_uses_composite_nested|CI action pinning: action.yml two levels below .github/actions/ still scanned"
  "ci-uses-outside-actions-dir|case_ci_uses_outside_actions_dir|CI action pinning: local composite action outside .github/actions/ (#186 repro) surfaced, workflow's own ./… ref stays skipped"
  "ci-uses-unreferenced-action-yaml|case_ci_uses_unreferenced_action_yaml|CI action pinning: action.yaml with no .github/ directory and no workflow reference still scanned"
  "ci-uses-pruned-paths|case_ci_uses_pruned_paths|CI action pinning: .git/ and node_modules/ prunes exclude action.yml files by count and by absence"
  "ci-uses-workflow-named-action-yml|case_ci_uses_workflow_named_action_yml|CI action pinning: .github/workflows prune stops a workflow literally named action.yml from being double-counted"
  "merge-deny-only|case_merge_deny_only|entry_has: merge rule in deny only"
  "merge-deny-local-only|case_merge_deny_local_only|merge verdict: half-activated remediation names the file holding the deny (settings.local.json)"
  "merge-mention-only|case_merge_mention_only|entry_has: 'only' inside an unrelated JSON string"
  "merge-deny-forge-only|case_merge_deny_forge_only|#694: merge verdict: only the forge.sh merge deny standing -> half-activated naming it"
  "merge-old-allow-only|case_merge_old_allow_only|#694: merge verdict: the host CLI's merge allow no longer counts"
  "merge-off-forge-deny|case_merge_off_forge_deny|#694: merge verdict: no policy, only the forge.sh merge deny -> off"
  "merge-lifted-no-policy|case_merge_lifted_no_policy|#694: merge verdict: both denies lifted with no policy"
  "doctor-forge-allow-missing|case_doctor_forge_allow_missing|#694: a pre-upgrade settings file -> every added forge.sh entry named"
  "doctor-forge-allow-cap|case_doctor_forge_allow_cap|#694: forge.sh entries are never cut; the others are capped at six with the hidden count"
  "doctor-forge-deny-drift|case_doctor_forge_deny_drift|#694: the forge.sh merge deny is drift only while the gh merge deny stands"
  "template-forge-allow-set|case_template_forge_allow_set|#694: the settings template allows forge.sh per verb only and no host CLI command"
  "guard-coverage-offbranch|case_guard_coverage_offbranch|default-branch guard coverage: WARN when the repo's default branch is one the template doesn't guard"
  "verify-path-grant-missing|case_verify_path_grant_missing|path-qualified verification interpreter with no literal-path grant -> WARN, reassuring PASS suppressed"
  "verify-path-grant-present|case_verify_path_grant_present|path-qualified verification interpreter with a literal-path grant -> PASS, Python toolchain WARN suppressed with no bare-name entry"
  "verify-path-grant-local-only|case_verify_path_grant_local_only|path-qualified verification interpreter: literal-path grant lives only in .claude/settings.local.json -> PASS, three-file union covers it"
  "verify-bare-command|case_verify_bare_command|control: bare-name-only verification command -> unchanged behaviour, neither new stem prints"
  "toolchain-grant-local-only|case_toolchain_grant_local_only|bare-name toolchain allow-list check: grant lives only in .claude/settings.local.json -> PASS, three-file union covers it"
  "toolchain-grant-absent|case_toolchain_grant_absent|bare-name toolchain allow-list check: non-vacuity control, no grant anywhere -> Python WARN, toolchain PASS absent"
  "record-complete|case_record_complete|check-decision-record.sh: every declared element present, rc 0"
  "record-missing-element|case_record_missing_element|check-decision-record.sh: one declared element missing, rc 1, named"
  "record-no-declaration|case_record_no_declaration|check-decision-record.sh: no 'Autonomy decision record' section, rc 2"
  "record-comment-preserved|case_record_comment_preserved|check-decision-record.sh: a '#' comment inside the fenced block does not truncate it, later elements still checked"
  "record-fenced-body|case_record_fenced_body|check-decision-record.sh: record lives only inside a fenced code block -> every heading FAILs as absent"
  "record-empty-element|case_record_empty_element|check-decision-record.sh: element heading present but no content under it -> FAIL, distinct message from heading-absent"
  "record-nested-content|case_record_nested_content|check-decision-record.sh: content under a deeper sub-heading counts toward the parent element's span -> PASS"
  "record-fenced-content|case_record_fenced_content|check-decision-record.sh: content inside a fenced block counts, and an in-fence '#' line is not read as a heading -> PASS"
  "record-no-space-heading|case_record_no_space_heading|check-decision-record.sh: no whitespace after the '#' run means no heading, matching claude_md_block/claude_md_section"
  "record-element-outside-section|case_record_element_outside_section|check-decision-record.sh: element heading found only outside the record section's span -> distinct FAIL, other elements still PASS"
  "record-element-sibling-depth|case_record_element_sibling_depth|check-decision-record.sh: element heading as a same-depth sibling of the record section -> not nested, same distinct FAIL"
  "record-tilde-fence|case_record_tilde_fence|check-decision-record.sh: whole record inside a '~~~' block -> every heading FAILs as absent"
  "record-nested-fence|case_record_nested_fence|check-decision-record.sh: whole record inside a four-backtick block flanked by unmatched inner three-backtick lines -> every heading FAILs as absent"
  "record-indented-fence|case_record_indented_fence|check-decision-record.sh: whole record inside a 2-space-indented fence -> every heading FAILs as absent"
  "record-fence-close-rules|case_record_fence_close_rules|control: an info-string run and a wrong-character run never close a fence early -> all three elements PASS"
  "scoped-declared|case_scoped_declared|scoped autonomy: declared PASS when both declarations and the grant label exist"
  "scoped-reserve-missing|case_scoped_reserve_missing|scoped autonomy: WARN when the reserve declaration is missing, rc still 0"
  "ratchet-fence-comment|case_ratchet_fence_comment|test-suite ratchet: fence-aware section slice + fence-delimiter-skip span hunt find the command past an in-fence comment"
  "postdeploy-grant-missing|case_postdeploy_grant_missing|post-merge verification: declared command with no matching allow entry -> WARN naming the entry to add"
  "postdeploy-grant-present|case_postdeploy_grant_present|post-merge verification: every declared command has a matching allow entry -> PASS, never executed"
  "postdeploy-grant-local-only|case_postdeploy_grant_local_only|post-merge verification: grant lives only in .claude/settings.local.json -> PASS, three-file union covers it"
  "postdeploy-grant-user-only|case_postdeploy_grant_user_only|post-merge verification: grant lives only in the user-level settings file -> PASS, three-file union covers it"
  "baseline-short-sha|case_baseline_short_sha|verification baseline: 7-hex-char recorded value that prefixes the remote tip -> recorded, not behind"
  "baseline-behind|case_baseline_behind|verification baseline: 7-hex-char recorded value that does NOT prefix the remote tip -> still behind"
  "baseline-too-short|case_baseline_too_short|verification baseline: recorded value under 7 hex characters -> malformed WARN, not recorded, not behind"
  "baseline-integration-branch|case_baseline_integration_branch|#761: a baseline on an integration branch is compared with that branch's tip on origin, current and behind"
  "baseline-no-branch-line|case_baseline_no_branch_line|#761: with no - branch: line the baseline is compared with the default branch's tip"
  "hooks-disabled|case_hooks_disabled|disableAllHooks: true in settings.local.json -> WARN naming the file, the guard-hook consequence, and the agent-boundary hook's silent-absence consequence"
  "scratch-roots-none|case_scratch_roots_none|#742: no recorded scratch root -> PASS"
  "scratch-roots-within|case_scratch_roots_within|#742: a total of exactly 10 GB -> PASS with the count and size"
  "scratch-roots-over|case_scratch_roots_over|#742: a total above 10 GB -> WARN naming the paths and the 3-day rule, never a FAIL"
  "scratch-roots-unknown|case_scratch_roots_unknown|#742: a root whose size cannot be read -> WARN"
  "scratch-roots-missing|case_scratch_roots_missing|#742: the script missing, failing or printing no total -> WARN, never a FAIL"
  "scratch-roots-codex|case_scratch_roots_codex|#742: --provider codex reports scratch roots too"
  "stale-c-allows|case_stale_c_allows|legacy Bash(git -C * ...) allow entries still present -> WARN naming them and the guard hook that supersedes them"
  "version-report|case_version_report|harness version: bin/harness-version.sh's printed line reported verbatim as a PASS"
  "version-unresolvable|case_version_unresolvable|harness version: no .claude-plugin/plugin.json -> WARN, never FAIL"
  "version-cache-under-repo|case_version_cache_under_repo|harness-version.sh's .git-presence guard: a cache-shaped copy nested inside an enclosing repo prints '<version> -', never that repo's short sha (#262-2)"
  "version-plugin-root-checkout|case_version_plugin_root_checkout|non-vacuity control: the plugin root itself a checkout prints '<version> <that checkout's short sha>' (#262-2)"
  "protection-strict-true|case_protection_strict_true|branch protection (#234): healthy document -> strict PASS, both WARN stems absent, reviews configured"
  "protection-strict-false|case_protection_strict_false|branch protection (#234): strict false -> strict WARN, contexts WARN absent, reviews not configured"
  "protection-zero-contexts|case_protection_zero_contexts|branch protection (#234): zero required contexts -> contexts WARN, strict WARN absent"
  "protection-no-status-checks|case_protection_no_status_checks|branch protection (#234): required_status_checks key absent -> both WARN stems"
  "protection-no-policy|case_protection_no_policy|branch protection (#234): no Merge autonomy policy section -> neither WARN stem, today's PASS line unchanged"
  "protection-endpoint-fails|case_protection_endpoint_fails|branch protection (#234): protection endpoint call fails -> today's WARN only"
  "protection-no-claude-md|case_protection_no_claude_md|branch protection (#234): no CLAUDE.md at all -> set -u hoist proven by the summary footer still printing"
  "protection-ruleset-healthy|case_protection_ruleset_healthy|branch protection (#418): classic call fails, a qualifying pull_request + required_status_checks rule exists -> PASS (via rulesets), same three sub-check lines"
  "protection-ruleset-multi|case_protection_ruleset_multi|branch protection (#418): two required_status_checks rules -> strict if any, contexts as the unique union (2, not 3), reviews not configured"
  "protection-ruleset-no-checks|case_protection_ruleset_no_checks|branch protection (#418): only non-qualifying rules (deletion, non_fast_forward) -> no branch protection detected, same as empty"
  "protection-ruleset-empty|case_protection_ruleset_empty|branch protection (#418): rules endpoint returns [] -> no branch protection detected"
  "protection-ruleset-pr-only|case_protection_ruleset_pr_only|branch protection (#418): only a qualifying pull_request rule -> PASS (via rulesets), no-checks WARNs, reviews configured"
  "protection-ruleset-update-only|case_protection_ruleset_update_only|branch protection (#418): only a qualifying update rule -> PASS (via rulesets), no-checks WARNs, reviews not configured"
  "doctor-forge-argv-healthy|case_doctor_forge_argv_healthy|a healthy GitHub repo reaches gh with exactly the five calls the doctor always made, in order"
  "doctor-forge-argv-rules|case_doctor_forge_argv_rules|a failed classic protection call is followed by the rules-path call, after the same four calls"
  "doctor-forge-no-backend|case_doctor_forge_no_backend|an unusable forge backend is one FAIL naming the cause, no gh auth line, and gh-dependent checks skipped"
  "doctor-gh-not-installed|case_doctor_gh_not_installed|no gh on PATH prints the not-installed FAIL"
  "doctor-gh-not-authenticated|case_doctor_gh_not_authenticated|a gh whose auth status fails prints the not-authenticated FAIL naming gh auth login"
  "doctor-forge-decoy-not-run|case_doctor_forge_decoy_not_run|the doctor runs forge.sh from its own directory only, never a decoy on PATH"
  "doctor-backend-env|case_doctor_backend_env|#695: HARNESS_FORGE chose the backend -> one PASS naming the variable"
  "doctor-backend-section|case_doctor_backend_section|#695: a Forge section chose the backend -> one PASS naming the section"
  "doctor-backend-origin|case_doctor_backend_origin|#695: the origin host chose the backend -> one PASS naming it"
  "doctor-backend-unreadable|case_doctor_backend_unreadable|#695: an unrecognised backend --how answer -> one WARN, the auth check still runs"
  "doctor-gl-healthy|case_doctor_gl_healthy|#721: a GitLab project set up as needed: GitLab sign-in lines and one PASS per setting"
  "doctor-gl-backend|case_doctor_gl_backend|#721: the backend line for a GitLab section or origin"
  "doctor-gl-method-squash|case_doctor_gl_method_squash|#721: merge method and squash: PASS, FAIL and unreadable"
  "doctor-gl-autoclose|case_doctor_gl_autoclose|#721: auto-close off or unreadable is a WARN"
  "doctor-gl-ci-file|case_doctor_gl_ci_file|#721: the CI file is needed only while pipelines must succeed"
  "doctor-gl-ci-path|case_doctor_gl_ci_path|#721: a CI path that is not a plain relative one is not looked up"
  "doctor-gl-crlf|case_doctor_gl_crlf|#721: a CRLF jq reads the settings alike"
  "doctor-gl-signed-out|case_doctor_gl_signed_out|#721: a failed GitLab sign-in: four WARNs and no project read"
  "doctor-gl-not-installed|case_doctor_gl_not_installed|#721: no GitLab CLI: the not-installed FAIL and four WARNs"
  "doctor-gl-not-on-github|case_doctor_gl_not_on_github|#721: a GitHub repository gets no GitLab line"
  "record-forge-argv|case_record_forge_argv|check-decision-record.sh reaches gh with exactly the one issue body read it always made"
  "record-forge-no-backend|case_record_forge_no_backend|check-decision-record.sh exits 2 before any fetch when the backend is unusable"
  "record-forge-decoy-not-run|case_record_forge_decoy_not_run|check-decision-record.sh runs forge.sh from its own directory only, never a decoy on PATH"
  "template-forge-merge-denied|case_template_forge_merge_denied|the permission template denies forge.sh change merge and the Codex rules template forbids it"
  "crlf-jq-stub-control|case_crlf_jq_stub_control|CR-emitting jq stub (#674): appends a CR to every output line and keeps the real jq's non-zero exit"
  "crlf-jq-deny-filter|case_crlf_jq_deny_filter|CR-emitting jq (#674): the template's merge deny entry is still filtered out, so a lifted merge deny is not reported missing"
  "crlf-jq-drift-allow|case_crlf_jq_drift_allow|CR-emitting jq (#674): the allow-list drift WARN names the missing entry without a trailing CR"
  "crlf-jq-stale-c|case_crlf_jq_stale_c|CR-emitting jq (#674): the stale 'git -C' list names its entries without a trailing CR"
  "crlf-jq-guard-coverage|case_crlf_jq_guard_coverage|CR-emitting jq (#674): default-branch guard coverage is still computed, not vacuously passed"
  "crlf-jq-scalars|case_crlf_jq_scalars|CR-emitting jq (#674): disableAllHooks and defaultMode scalars still compare as true and a bare word"
  "crlf-jq-protection|case_crlf_jq_protection|CR-emitting jq (#674): branch-protection sub-checks read strict, context count and reviews correctly"
  "crlf-jq-protection-ruleset|case_crlf_jq_protection_ruleset|CR-emitting jq (#674): the ruleset fallback counts qualifying rules correctly"
  "autonomy-mode-off|case_autonomy_mode_off|autonomy mode (#311): no 'Autonomy mode' section -> PASS off, no permissions.defaultMode line"
  "autonomy-mode-deny-in-place|case_autonomy_mode_deny_in_place|autonomy mode (#311): mode: autonomous with no Merge autonomy policy section and the deny still in place -> half-activated WARN and CI pinning WARN fire from the implied activation, post-merge verification stays silent"
  "autonomy-mode-active|case_autonomy_mode_active|autonomy mode (#311): mode: autonomous plus a lifted deny and allow entry -> merge autonomy: active"
  "autonomy-mode-protection|case_autonomy_mode_protection|autonomy mode (#311): mode: autonomous with no Merge autonomy policy section -> branch-protection gate still fires from the implied activation"
  "autonomy-mode-unfenced|case_autonomy_mode_unfenced|autonomy mode (#311): a bare mode: autonomous line outside the fenced block -> inert; only the first fence is read"
  "autonomy-mode-inert|case_autonomy_mode_inert|autonomy mode (#311): a section with no 'mode: autonomous' line -> inert WARN, none of the implied gates activate"
  "autonomy-mode-budget|case_autonomy_mode_budget|autonomy mode (#311): kickback-budget: 3 -> PASS names the declared budget"
  "autonomy-mode-budget-out-of-range|case_autonomy_mode_budget_out_of_range|autonomy mode (#311): kickback-budget: 9 -> WARN naming the bad value, default budget 2 applies"
  "autonomy-mode-default-mode|case_autonomy_mode_default_mode|autonomy mode (#311): permissions.defaultMode reported per settings file, sanitised to a bare word or '(unset)'/'(unrecognised value)'"
  "empty-needle-guard|case_empty_needle_guard|#262: expect/expect_absent both refuse an empty needle rather than degenerating into an unconditional match/never-match"
  "deadline-kill-tree|case_deadline_kill_tree|#463: wait_deadline/kill_tree's shared mechanism against a synthetic TERM-ignoring root+child tree -> overrun detected, case failed and told why, returns in under 8s (not the child's own 15s lifetime), both pids dead afterwards"
  "codex-sched-overran-skip|case_codex_sched_overran_skip|#463: sched_launch's own already-overran short-circuit, forced directly via sched_overran=true -> no process started (sched_pid empty), no trail-blazer/runs directory ever appears"
  "gov-none|case_gov_none|governance-paths.sh floor mode: no governance path changed -> verdict=none, empty stderr"
  "gov-builtin-rules|case_gov_builtin_rules|governance-paths.sh floor mode: every built-in alternative fires, the near-misses stay changed: -> verdict=hold"
  "gov-github-renamed|case_gov_github_renamed|governance-paths.sh floor mode: --no-renames prints both the old and new path of a rename regardless of diff.renames"
  "gov-case-varied-claude-dir|case_gov_case_varied_claude_dir|governance-paths.sh floor mode: .Claude/LESSONS.md is governance (case-insensitive built-in match) but not lessons-only (case-sensitive exact-set compare) -> hold"
  "gov-lessons-only|case_gov_lessons_only|governance-paths.sh floor mode: .claude/LESSONS.md alone (plus a non-governance path) -> verdict=lessons-only"
  "gov-lessons-plus-other|case_gov_lessons_plus_other|governance-paths.sh floor mode: a LESSONS.md append plus another governance path -> verdict=hold, not lessons-only"
  "gov-declared-globs|case_gov_declared_globs|governance-paths.sh floor mode: declared globs (fence-internal comment skipped) OR the built-in rule, both fire on the same PR -> verdict=hold"
  "gov-declared-from-base|case_gov_declared_from_base|governance-paths.sh floor mode: declared globs are read from the BASE tip's CLAUDE.md even after the head deletes the section"
  "gov-section-negation|case_gov_section_negation|governance-paths.sh floor mode: a '!'-prefixed declared line -> verdict=error, negation, no changed: line printed"
  "gov-section-no-fence|case_gov_section_no_fence|governance-paths.sh floor mode: a 'Governance paths' section with prose only -> verdict=error, no-fence"
  "gov-empty-diff|case_gov_empty_diff|governance-paths.sh floor mode: an empty diff (allow-empty head commit) -> verdict=error, not verdict=none"
  "gov-bad-args|case_gov_bad_args|governance-paths.sh floor mode: a --output= argument injection attempt -> rc 2, verdict=error, before any git call (no file written)"
  "gov-missing-object|case_gov_missing_object|governance-paths.sh floor mode: a well-formed but nonexistent head object -> verdict=error, quoting git diff's own failure"
  "gov-control-char-path|case_gov_control_char_path|governance-paths.sh floor mode: a changed path containing an embedded newline -> verdict=error, no changed: line printed (buffered output, forged-line guard)"
  "gov-sha256-arg|case_gov_sha256_arg|governance-paths.sh floor mode: a 64-hex base passes argument validation (rc 1, base not found), never the rc 2 usage error"
  "gov-diff-relative|case_gov_diff_relative|governance-paths.sh floor mode: run from a subdirectory with diff.relative=true still lists paths outside it (cd to the toplevel)"
  "gov-check-unreadable|case_gov_check_unreadable|governance-paths.sh --check on a missing file -> rc 2 with empty stdout, never 'absent'"
  "gov-base-no-claude-md|case_gov_base_no_claude_md|governance-paths.sh floor mode: no CLAUDE.md at all at the base tip -> not an error, built-in rules only, verdict=none"
  "gov-doctor-absent|case_gov_doctor_absent|governance-paths.sh --check via the doctor: no 'Governance paths' section -> PASS none declared"
  "gov-doctor-declared|case_gov_doctor_declared|governance-paths.sh --check via the doctor: a well-formed section with a fence-internal comment -> PASS 3 declared glob(s)"
  "gov-doctor-empty|case_gov_doctor_empty|governance-paths.sh --check via the doctor: a fenced block with no globs -> WARN malformed (no-globs), never FAIL"
  "gov-doctor-unterminated|case_gov_doctor_unterminated|governance-paths.sh --check via the doctor: an opening fence never closed -> WARN malformed (unterminated-fence), never FAIL"
  "gov-doctor-leading-slash|case_gov_doctor_leading_slash|governance-paths.sh --check via the doctor: a glob starting '/' -> WARN malformed (leading-slash), never FAIL"
  "gov-doctor-script-missing|case_gov_doctor_script_missing|governance-paths.sh --check via the doctor: the fixture's own bin/governance-paths.sh deleted -> WARN could not validate, never FAIL"
  "governance-symlink-claude-md|case_governance_symlink_claude_md|#596, #597: governance-paths.sh floor mode follows a CLAUDE.md symlink in the base tree one hop (plain, with one or two leading ./ segments, or into a subdirectory) so the declared section holds and --check agrees; a target without a section means built-in rules only (verdict=none, --check absent)"
  "governance-symlink-error|case_governance_symlink_error|#596: governance-paths.sh floor mode: an absolute, escaping, missing, missing-directory, inner-dot-segment, bare ./, .//, symlinked-directory, case-mismatched, self, chained, directory or control-character link, and a CLAUDE.md directory, is verdict=error rc 1 alone on stdout, never built-in-only"
  "governance-route-brackets|case_governance_route_brackets|#595: governance-paths.sh: a route-parameter bracket group ([id], [...slug], [[id]], [[...slug]]) in a declared glob matches literally, never as a character class; * and ? keep their meaning beside a group; a bracket in a comment line is ignored"
  "governance-bracket-malformed|case_governance_bracket_malformed|#595: governance-paths.sh: a bracket outside a route-parameter group, or a backslash in an entry holding a bracket, makes the whole section malformed -> --check prints malformed bracket, floor mode verdict=error rc 1 alone on stdout, stderr names bracket and never the entry"
  "governance-bracket-sed-fails|case_governance_bracket_sed_fails|#595: governance-paths.sh: a sed that exits 2 while checking an entry's brackets, or while rewriting them as literals, makes the section malformed (bracket) in both modes, never declared"
  "governance-paths-mode-verdicts|case_governance_paths_mode_verdicts|#659: governance-paths.sh --paths: built-in and declared rules, input-order lines, lessons-only, a last path with no trailing newline, no git run, and stdout byte-identical to floor mode for the same paths"
  "governance-paths-mode-errors|case_governance_paths_mode_errors|#659: governance-paths.sh --paths: empty stdin, a blank line, a CR or TAB in a path and a malformed section exit 1, a missing FILE or wrong argument count exit 2, each with verdict=error alone on stdout"
  "governance-behind-none|case_governance_behind_none|#680: governance-paths.sh floor mode: a head behind the base lists only its own changes (verdict=none despite base-side CLAUDE.md and ADR edits), and an ancestor head is verdict=error"
  "governance-behind-own-governance|case_governance_behind_own_governance|#680: governance-paths.sh floor mode: a head behind the base still reports its own governance path (hold), and a LESSONS.md-only change stays lessons-only"
  "governance-behind-no-single-base|case_governance_behind_no_single_base|#680: governance-paths.sh floor mode: with two merge bases or none the diff falls back to the base tip"
  "reserve-dialect|case_reserve_dialect|#552: reserve-paths.sh diff mode: one base section with every dialect clause (case fold, unanchored any-depth match, * crossing /, trailing-slash and **/ forms, segment alignment, literal route brackets, a not reserved: line ignored) and a head with one path per clause plus a rename out of a reserved directory -> exactly the reserved paths print, in diff order"
  "reserve-none|case_reserve_none|#552: reserve-paths.sh diff mode: a declared section that matches nothing that changed -> verdict=none alone, empty stderr"
  "reserve-absent|case_reserve_absent|#552: reserve-paths.sh: no section, or no CLAUDE.md, at the base -> verdict=absent alone, rc 0; --check on a section-less file prints absent"
  "reserve-from-base|case_reserve_from_base|#552: reserve-paths.sh diff mode: the head deletes the section and adds a path the base reserved -> still reserved, the base's section applies"
  "reserve-symlink-claude-md|case_reserve_symlink_claude_md|#552: reserve-paths.sh diff mode: a CLAUDE.md symlink in the base tree is followed one hop (beside it, in a subdirectory, or written with one or two leading ./ segments) and --check agrees; a target without a section is absent; an absolute, escaping, missing, self, chained, directory, inner-dot-segment, bare ./, .//, symlinked-directory, case-mismatched or control-character link, and a CLAUDE.md directory, is verdict=error rc 1, never absent"
  "reserve-capture-fails-closed|case_reserve_capture_fails_closed|#552: reserve-paths.sh: awk, sed or tr replaced by a stub that exits 2, or a single awk call (heading, slice, fence, body, matcher) failing or, for the heading and fence checks, printing nothing -> diff mode verdict=error rc 1 (never absent, none or reserved) and --check exits non-zero with empty stdout"
  "reserve-section-shape|case_reserve_section_shape|#552: reserve-paths.sh: a title at depth three with a deeper sub-heading inside it is read, only its first fenced block counts, a sibling heading ends it before any fence (no-fence), and a title with trailing text is not the section (absent)"
  "reserve-diff-relative|case_reserve_diff_relative|#552: reserve-paths.sh: run from a subdirectory with diff.relative=true, diff mode still lists a reserved path outside it and --check a schema path outside it (cd to the toplevel)"
  "reserve-unreadable|case_reserve_unreadable|#552: reserve-paths.sh: every unreadable entry (class, ?, braces, backslash, !, leading slash, ./, .., //, a mid-glob **, an inline comment, a backtick, a space, a control byte, a not reserved: line with a class) and each section fault (no-fence, unterminated-fence, no-globs) -> --check malformed naming it, diff mode verdict=error rc 1 with no reserved: line"
  "reserve-bad-args|case_reserve_bad_args|#552: reserve-paths.sh: a --output= argument, a wrong argument count, a short hash and an upper-case hash -> rc 2, verdict=error, before any git call (no file written)"
  "reserve-git-error|case_reserve_git_error|#552: reserve-paths.sh diff mode: a well-formed but nonexistent head object -> verdict=error rc 1, quoting the first line of git diff's own failure"
  "reserve-control-char-path|case_reserve_control_char_path|#552: reserve-paths.sh diff mode: a changed path holding an embedded newline, a tab or an escape byte, next to a sorted-first reserved path -> verdict=error rc 1 and no reserved: line (buffered output)"
  "reserve-read-only|case_reserve_read_only|#552: reserve-paths.sh: a diff-mode run and a --check run with TMPDIR at an empty directory leave it empty and leave the repository listing and file checksums unchanged; the source holds no here-string or here-document, and (where sandbox-exec works) a run denied every temp write gives the ordinary verdict"
  "reserve-check-scan|case_reserve_check_scan|#552: reserve-paths.sh --check: the built-in schema globs are classified as covered (no line), acknowledged: or schema:, non-schema paths are never listed, and a control byte in a tracked path is shown as ?"
  "reserve-check-unreadable-file|case_reserve_check_unreadable_file|#552: reserve-paths.sh --check on a missing file, a directory or a device -> rc 2 with empty stdout, never absent"
  "reserve-check-git-error|case_reserve_check_git_error|#552: reserve-paths.sh --check: a corrupt index, or a directory outside any repository -> rc 1 with empty stdout and a reason on stderr"
  "changelog-merge-rebuild-top|case_changelog_merge_rebuild_top|#631: changelog-merge.sh: base and lane each add a bullet at the section's top -> verdict=updated with the exact stdout, parents head then base tip, the base's bullet kept under the lane's, both sides' other files present, refs/index/status unchanged, no temp left"
  "changelog-merge-bottom-append|case_changelog_merge_bottom_append|#631: changelog-merge.sh: the lane appends at the section's bottom -> the block lands after the base's last bullet, before the closing blank line"
  "changelog-merge-not-shared|case_changelog_merge_not_shared|#631: changelog-merge.sh: the lane leaves the changelog alone -> resolved=not-shared, base tree plus the lane's changes (deletion and executable mode included)"
  "changelog-merge-overlap-outside|case_changelog_merge_overlap_outside|#631: changelog-merge.sh: both sides change src/a.txt -> hold, overlap: src/a.txt, reason=overlap, no new-head, nothing left in TMPDIR"
  "changelog-merge-lane-outside-section|case_changelog_merge_lane_outside_section|#631: changelog-merge.sh: the lane edits a line under an older section -> hold outside-section"
  "changelog-merge-lane-edits-in-section|case_changelog_merge_lane_edits_in_section|#631: changelog-merge.sh: the lane rewrites or deletes an existing bullet (with or without adding one) -> hold not-an-insertion"
  "changelog-merge-mid-section|case_changelog_merge_mid_section|#631: changelog-merge.sh: the lane inserts between two existing bullets -> hold mid-section"
  "changelog-merge-section-missing|case_changelog_merge_section_missing|#631: changelog-merge.sh: the base tip retitles or repeats the section heading -> hold section-missing / section-repeated"
  "changelog-merge-no-final-newline|case_changelog_merge_no_final_newline|#631: changelog-merge.sh: the merge base's, head's or base tip's changelog lacks a final newline -> hold no-final-newline"
  "changelog-merge-binary-file|case_changelog_merge_binary_file|#631: changelog-merge.sh: a NUL byte in only the merge base's, head's or base tip's changelog -> hold binary-file"
  "changelog-merge-dir-file|case_changelog_merge_dir_file|#631: changelog-merge.sh: a lane directory against a base file of the same name, and the reverse -> hold overlap naming the file"
  "changelog-merge-tree-check|case_changelog_merge_tree_check|#631: changelog-merge.sh: a git wrapper makes update-index a no-op so the lane's changes never reach the tree -> hold tree-check, no new-head"
  "changelog-merge-submodule|case_changelog_merge_submodule|#631: changelog-merge.sh: both sides bump a gitlink that .gitmodules or diff.ignoreSubmodules says to ignore -> hold overlap: sub; a lane-only bump lands at the lane's pointer"
  "changelog-merge-declaration-from-base|case_changelog_merge_declaration_from_base|#631: changelog-merge.sh: the declaration is read at the base tip -> a lane adding the section gets verdict=absent, a lane deleting it is still rebuilt"
  "changelog-merge-declared|case_changelog_merge_declared|#631: changelog-merge.sh --declared: a well-formed section (also nested at depth three) prints three lines; a missing section, a heading only inside a fence, and no CLAUDE.md print changelog=absent"
  "changelog-merge-declaration-malformed|case_changelog_merge_declaration_malformed|#631: changelog-merge.sh: no-fence, unknown-key, no-file, multiple-files, bad-file, no-section, bad-section and a symlinked CLAUDE.md -> --declared rc 1 with the token, merge mode a hold with malformed-declaration"
  "changelog-merge-head-moved|case_changelog_merge_head_moved|#631: changelog-merge.sh: origin's branch at another commit -> hold head-moved; missing -> hold no-remote-branch"
  "changelog-merge-bad-args|case_changelog_merge_bad_args|#631: changelog-merge.sh: short and upper-case hashes, --output=, a wrong argument count and four bad branch names -> rc 2, verdict=error, nothing written; --declared with an argument -> rc 2"
  "changelog-merge-control-char-path|case_changelog_merge_control_char_path|#631: changelog-merge.sh: a lane path holding an embedded newline -> hold control-char-path"
  "changelog-merge-identity-fallback|case_changelog_merge_identity_fallback|#631: changelog-merge.sh: no committer identity configured or detectable -> the commit is still built, authored by the script's fallback identity"
  "changelog-merge-empty-section|case_changelog_merge_empty_section|#757: changelog-merge.sh: lane and base each add a bullet to an empty section -> resolved=rebuilt, the lane's bullet above the base's"
  "own-changelog-declaration|case_own_changelog_declaration|#757: this repo's own CLAUDE.md declares CHANGELOG.md's heading, the heading occurs once, and two bullets added to the real changelog are settled"
  "reserve-doctor-schema-warn|case_reserve_doctor_schema_warn|#552: the doctor under mode: autonomous, no reserve section, eight tracked migrations -> one WARN with the count, six paths and (+2 more), rc 0"
  "reserve-doctor-acknowledged|case_reserve_doctor_acknowledged|#552: the doctor under a Plan auto-approval policy section, a reserve with a not reserved: line over the migrations directory -> the declared PASS counts both kinds of line, one acknowledged PASS carries the count, six paths and (+2 more), no schema WARN"
  "reserve-doctor-declared-quiet|case_reserve_doctor_declared_quiet|#552: the doctor with a declared reserve and auto-approval off -> the declared PASS and no schema line for a tracked migration"
  "reserve-doctor-inactive|case_reserve_doctor_inactive|#552: the doctor with no reserve section and auto-approval off -> no autonomy reserve line at all, whatever is tracked"
  "reserve-doctor-malformed|case_reserve_doctor_malformed|#552: the doctor with a reserve entry in a character class, auto-approval off -> WARN section is malformed naming the token and the entry, rc 0, no schema line"
  "reserve-doctor-script-missing|case_reserve_doctor_script_missing|#552: the doctor with the fixture's reserve-paths.sh deleted, exiting non-zero, or printing an unknown first line -> WARN could not validate each time, rc 0"
  "contract-name-case-variant|case_contract_name_case_variant|#614: the doctor with the index holding only claude.md or Claude.md next to a readable CLAUDE.md -> one FAIL naming the name and its git mv, rc 1, no governance paths or autonomy reserve line even with both sections declared"
  "contract-name-exact|case_contract_name_exact|#614: the doctor with the index holding exactly CLAUDE.md, as a regular file and as a symlink to a tracked AGENTS.md -> no contract file line, rc 0, both PASS lines unchanged"
  "contract-name-untracked|case_contract_name_untracked|#614: the doctor with CLAUDE.md untracked, or only a nested docs/claude.md and a claude.md.bak tracked -> no contract file line, rc 0, both PASS lines unchanged"
  "contract-name-git-error|case_contract_name_git_error|#614: the doctor with a corrupt index -> WARN could not check, no contract file FAIL, rc 0, no governance paths or autonomy reserve line"
  "contract-link-rejected|case_contract_link_rejected|#613: the doctor with a committed CLAUDE.md symlink the one-hop read rejects (absolute, escapes, inner dot segment, .//, linked directory, chained, missing, case-mismatched) -> a contract file FAIL naming the link and the reason, rc 1, no governance paths or autonomy reserve line"
  "contract-link-followed|case_contract_link_followed|#613: the doctor with a committed CLAUDE.md symlink the one-hop read follows -> the link PASS, both validator PASS lines, rc 0; a malformed reserve in the target keeps the reserve WARN and adds no contract file WARN; a regular file draws no contract file line"
  "contract-link-unchecked|case_contract_link_unchecked|#613: the doctor with a followable committed symlink whose probe cannot conclude (reserve-paths.sh deleted, or printing an unknown output) -> WARN could not check, no FAIL, rc 0, no governance paths or autonomy reserve line"
  "codex-doctor-contract-case|case_codex_doctor_contract_case|#617: --provider codex with the index holding only claude.md -> the contract file name FAIL, rc 1, only the reserve check claimed skipped even with a reserve declared, no governance claim"
  "codex-doctor-contract-symlink|case_codex_doctor_contract_symlink|#613: --provider codex with a committed CLAUDE.md symlink chain -> the contract file symlink FAIL, rc 1, only the reserve check claimed skipped even with a reserve declared, no governance claim"
  "codex-setup-fresh|case_codex_setup_fresh|#408: no AGENTS.md: rc 0, all five files wrote=, no AGENTS.md created, config.toml carries the CLAUDE.md fallback, and the three next: lines including codex --no-daemon"
  "codex-setup-idempotent|case_codex_setup_idempotent|#408: a second run gives only unchanged= lines and byte-identical files; --check afterward is rc 0 with no drift="
  "codex-setup-agents-roundtrip|case_codex_setup_agents_roundtrip|#408: each agent TOML's name/description/developer_instructions round-trips against agents/*.md, byte-identical body, no tools/model lines"
  "codex-setup-agents-triple-quote-refused|case_codex_setup_agents_triple_quote_refused|#408: a ''' in planner.md's body: rc 2 naming planner.md, no .codex created"
  "codex-setup-agents-triple-quote-verifier|case_codex_setup_agents_triple_quote_verifier|#408 kickback: a ''' in verifier.md (the LAST role): rc 2 naming verifier.md, no .codex created — proves planner/implementer's already-generated TOMLs are never installed"
  "codex-setup-dest-not-a-file|case_codex_setup_dest_not_a_file|#485: a directory at verifier.toml, at the rules file, or at config.toml: write rc 2 naming it, nothing else created, directory still empty; --check rc 1 reason=not-a-file"
  "codex-setup-mv-failure|case_codex_setup_mv_failure|#485: a PATH-shimmed mv fails on the rules file: rc 3, wrote= only for the three agent TOMLs, no next:, stderr report names the rules file and the written list"
  "codex-setup-mv-noop|case_codex_setup_mv_noop|#485: a PATH-shimmed mv that exits 0 but moves nothing: rc 3, no wrote= for the rules file, report step is not a regular file after mv"
  "codex-setup-mkdir-failure|case_codex_setup_mkdir_failure|#485: a PATH-shimmed mkdir -p fails on .codex/rules: rc 3, wrote= only for the three agent TOMLs, report step is mkdir -p failed"
  "codex-setup-first-file-failure|case_codex_setup_first_file_failure|#485: a PATH-shimmed mv fails on the first queued file: rc 3, no wrote= at all, report says written this run: none"
  "codex-setup-rules-content|case_codex_setup_rules_content|#408: every ADVISORY-Q1 allow line present; forbidden token-list set == templates/repo-settings.json's bare deny entries (jq-derived); no @PLUGIN_BIN@ literal remains"
  "codex-setup-rules-gated|case_codex_setup_rules_gated|#408: the allow-rule .sh names and host_executable names both equal the listed scripts, each path <plugin>/bin/<s>, each name exists under bin/; codex-setup.sh/harness-version.sh/governance-paths.sh/reserve-paths.sh/codex-scheduled-run.sh/integration-setup.sh absent from both"
  "codex-setup-contract-agents-md|case_codex_setup_contract_agents_md|#408: a pre-existing AGENTS.md keeps its content, gains exactly one begin marker naming CLAUDE.md, no fallback key in config.toml, still one marker after a second run; --check before it pins reason=missing-pointer"
  "codex-setup-agents-md-malformed|case_codex_setup_agents_md_malformed|#408 kickback: non-exact or unpaired marker shapes (trailing text or CR on either or both markers, a prose mention of either marker, an unpaired begin) refuse (rc 2, byte-identical, tail content preserved, no .codex) and --check reports reason=malformed-pointer"
  "codex-setup-config-merge|case_codex_setup_config_merge|#408: a pre-existing config.toml with a top-level key plus a [profiles.x] table: the fallback key is inserted above the first table, both originals survive; --check before it pins reason=missing-fallback"
  "codex-setup-config-conflict|case_codex_setup_config_conflict|#408: a top-level project_doc_fallback_filenames not naming CLAUDE.md: write refuses (rc 2, unchanged, .codex/agents and .codex/rules absent); --check reports reason=fallback-conflict"
  "codex-setup-config-no-newline|case_codex_setup_config_no_newline|#484: a config.toml holding only the exact fallback key line with no final newline: --check ok, write unchanged and byte-identical with one key line, a later --check ok"
  "codex-setup-config-refusals|case_codex_setup_config_refusals|#484: space-indented, tab-indented, duplicated, multi-line-array, single-quoted value, quoted key name and quoted-after-bare key shapes: write refuses (rc 2, byte-identical, .codex/agents and .codex/rules absent, stderr names the cause); --check reports reason=fallback-conflict"
  "codex-setup-config-not-key|case_codex_setup_config_not_key|#484: a # comment carrying the key text (bare or quoted) and a key inside a [profiles.x] table (bare or quoted) are not the top-level key: --check reports missing-fallback, write adds one key above the first table, a later --check is ok"
  "codex-setup-check-drift|case_codex_setup_check_drift|#408: --check on a fresh repo: rc 1, reason=missing per file, no .codex created; after setup, a hand-edited agent TOML gives reason=differs for exactly that file"
  "codex-setup-check-stale-version|case_codex_setup_check_stale_version|#408: rules generated from 2.9.0, then --checked from a 3.0.0 copy: reason=stale-plugin-path, proven to write nothing via a find-listing plus checksums; a write from 3.0.0 then --check is rc 0"
  "codex-setup-whitespace-plugin-root|case_codex_setup_whitespace_plugin_root|#408: a plugin root containing a space: write rc 2 nothing written; --check rc 1 unsupported=plugin-root reason=whitespace"
  "codex-setup-whitespace-repo|case_codex_setup_whitespace_repo|#408: a repo path containing a space: write rc 2; --check rc 1 unsupported=repo-path reason=whitespace"
  "codex-setup-unsupported-character|case_codex_setup_unsupported_character|#408: a plugin root containing '&': write rc 2, nothing written"
  "codex-setup-usage|case_codex_setup_usage|#408: --help rc 0; an unknown flag rc 2; run outside a git repository rc 2"
  "codex-doctor-healthy|case_codex_doctor_healthy|#410: --provider codex, healthy install: every check PASSes, every Claude-only line absent, requests.log pins the three-request exchange"
  "codex-doctor-version-floor|case_codex_doctor_version_floor|#410: codex version exactly at the floor (0.156.1) -> PASS"
  "codex-doctor-version-below|case_codex_doctor_version_below|#410: codex version one patch under the floor -> FAIL naming the floor"
  "codex-doctor-version-lexical|case_codex_doctor_version_lexical|#410: codex version 0.99.9 (lexically above the floor, numerically below) -> FAIL, proving the compare is numeric"
  "codex-doctor-version-unparseable|case_codex_doctor_version_unparseable|#410: codex --version prints no X.Y.Z triple -> FAIL could not parse"
  "codex-doctor-version-missing|case_codex_doctor_version_missing|#410: no codex anywhere on a closed PATH -> FAIL codex not installed, hook trust could not check"
  "codex-doctor-paths-plugin-space|case_codex_doctor_paths_plugin_space|#410: a plugin root containing a space -> FAIL naming the plugin root; codex-setup.sh --check relays unsupported=plugin-root"
  "codex-doctor-paths-repo-space|case_codex_doctor_paths_repo_space|#410: a repo path containing a space -> FAIL naming the repo path"
  "codex-doctor-setup-drift|case_codex_doctor_setup_drift|#410: a hand-edited installed file -> FAIL out of sync naming the drift= line"
  "codex-doctor-setup-script-missing|case_codex_doctor_setup_script_missing|#410: the fixture's own bin/codex-setup.sh deleted -> FAIL could not check"
  "codex-doctor-hooks-untrusted|case_codex_doctor_hooks_untrusted|#410: every plugin hook untrusted -> FAIL naming the plugin source and status"
  "codex-doctor-hooks-modified|case_codex_doctor_hooks_modified|#410: one plugin hook reports modified -> FAIL, not narrowed to untrusted alone"
  "codex-doctor-hooks-tolerated|case_codex_doctor_hooks_tolerated|#410: every plugin hook managed, plus a disabled untrusted user hook -> PASS, rc 0"
  "codex-doctor-hooks-user-untrusted|case_codex_doctor_hooks_user_untrusted|#410: every plugin hook trusted plus an enabled untrusted user hook -> FAIL naming the user source"
  "codex-doctor-hooks-plugin-absent|case_codex_doctor_hooks_plugin_absent|#410: one plugin hook entry missing, another present but disabled -> FAIL naming both scripts as not loaded"
  "codex-doctor-hooks-no-reply|case_codex_doctor_hooks_no_reply|#410: app-server never answers hooks/list -> FAIL no hooks/list reply (instant sleep stub, no real wait)"
  "codex-doctor-hooks-hang|case_codex_doctor_hooks_hang|#410: app-server ignores stdin EOF -> the same FAIL via the kill fallback, and the suite's own summary still prints"
  "codex-doctor-hooks-rpc-error|case_codex_doctor_hooks_rpc_error|#410: app-server rejects hooks/list with a JSON-RPC error -> FAIL naming the rejection"
  "codex-doctor-hooks-config-errors|case_codex_doctor_hooks_config_errors|#410: Codex reports a per-cwd hook configuration error -> FAIL distinct from a trust problem"
  "codex-doctor-hooks-json-missing|case_codex_doctor_hooks_json_missing|#410 kickback: the plugin's own hooks/hooks.json deleted -> FAIL could not check, before the app-server exchange starts"
  "codex-doctor-hooks-json-unparseable|case_codex_doctor_hooks_json_unparseable|#410 kickback: the plugin's own hooks.json replaced with invalid JSON -> the same FAIL as a missing file"
  "codex-doctor-hooks-key-sanitize|case_codex_doctor_hooks_key_sanitize|#410 kickback: an untrusted entry's key contains a space and a '\$' -> the printed line carries the '?'-substituted form, never the raw key"
  "codex-doctor-manual-merge|case_codex_doctor_manual_merge|#410: CLAUDE.md declares Merge autonomy policy and Autonomy mode -> PASS naming both as not applying on Codex; neither Claude-only verdict line prints"
  "codex-doctor-reserve-malformed|case_codex_doctor_reserve_malformed|#627: --provider codex with an unreadable Autonomy reserve entry -> the malformed WARN, rc 0; a malformed Governance paths section draws no line"
  "codex-doctor-reserve-declared|case_codex_doctor_reserve_declared|#627: --provider codex with a well-formed Autonomy reserve -> the PASS naming the glob count"
  "codex-doctor-reserve-schema|case_codex_doctor_reserve_schema|#627: --provider codex schema advice only under a Plan auto-approval policy section; mode: autonomous alone prints no reserve line"
  "codex-doctor-protection-missing|case_codex_doctor_protection_missing|#410: the branch-protection endpoint call fails -> FAIL (hard floor on Codex, unlike Claude's WARN)"
  "codex-doctor-protection-unknown|case_codex_doctor_protection_unknown|#410: gh never authenticates, default branch unknown -> FAIL could not check, never a silent skip"
  "codex-doctor-protection-ruleset|case_codex_doctor_protection_ruleset|#418: classic call fails, a qualifying ruleset rule exists -> PASS (via rulesets), not a FAIL, rc 0"
  "codex-doctor-protection-ruleset-403|case_codex_doctor_protection_ruleset_403|#418: both the classic and rules calls fail with HTTP 403 -> exactly today's FAIL, rc 1"
  "codex-doctor-protection-ruleset-exit1|case_codex_doctor_protection_ruleset_exit1|#418: the rules call prints a qualifying array but exits 1 -> exactly today's FAIL, rc 1"
  "codex-doctor-jq-missing|case_codex_doctor_jq_missing|#410: no jq anywhere on a closed PATH -> the Codex-specific hooks/planner-guard.sh clause on the jq FAIL, hook trust could not check"
  "codex-doctor-git-missing|case_codex_doctor_git_missing|#410: no git anywhere on a closed PATH -> the Codex-only git precheck FAILs and exits before anything else runs"
  "codex-doctor-usage|case_codex_doctor_usage|#410: --provider bogus and an unrelated unknown flag exit 2; --help exits 0 naming --provider; --provider claude is unchanged (no codex version line)"
  "codex-sched-completed|case_codex_sched_completed|#427: a clean pass: outcome=completed on stdout and as record.txt's first line, the exact 9-element argv with the marker prompt, stdin.capture empty, the repo tree untouched outside .git, gh.log holds only issue list, the lock stays free; (I3, #428) no tracking state file, record.txt shows tracking=none"
  "codex-sched-claude-pid|case_codex_sched_claude_pid|#427: CLAUDE_PID set (even to empty) refuses before any side effect: exit 2, stderr names CLAUDE_PID, no argc/gh.log/runs directory"
  "codex-sched-stop-local|case_codex_sched_stop_local|#427: the local stop file set, with the wrapper's own production TIMEOUT/GRACE defaults (no fixture override) -> skipped-stop reason=stop, exit 0, no argc, record.txt shows timeout-seconds=14400"
  "codex-sched-stop-unknown|case_codex_sched_stop_unknown|#427: gh fails both harness-stop.sh attempts -> skipped-stop reason=stop-unknown, exit 0, no argc"
  "codex-sched-lock-live|case_codex_sched_lock_live|#427: a live same-host lock holder -> skipped-busy reason=live-holder, exit 0, no argc, lock files byte-identical afterwards"
  "codex-sched-lock-stale|case_codex_sched_lock_stale|#427: a dead same-host lock holder -> completed (the launched session reclaims it), lock files byte-identical afterwards — the wrapper never touches the lock"
  "codex-sched-lock-other-host|case_codex_sched_lock_other_host|#427: a real lock whose host file is rewritten to a foreign hostname -> skipped-busy reason=other-host, exit 0, no argc"
  "codex-sched-lock-unreadable|case_codex_sched_lock_unreadable|#427: a real lock whose pid file is rewritten to a non-digit value -> skipped-busy reason=unreadable-holder, exit 0, no argc"
  "codex-sched-preflight-tools|case_codex_sched_preflight_tools|#427: exactly one of codex/gh/jq missing on the combined PATH each gives preflight-failed reason=missing-tool:<name>, no argc; missing-tool:jq/:codex still exit 1 (gh is present, so I3/#428's tracking step succeeds), missing-tool:gh exits 3 with tracking=failed:gh-not-found"
  "codex-sched-preflight-drift|case_codex_sched_preflight_drift|#427: a hand-edited .codex/agents/planner.toml -> preflight-failed reason=codex-setup-drift, preflight.log names the drift, no argc, gh.calls has no issue list line (stop is never reached, even though I3/#428 now makes one issue create)"
  "codex-sched-setup-error|case_codex_sched_setup_error|#427: codex-setup.sh replaced with a stub exiting 3 -> preflight-failed reason=codex-setup-error, no argc"
  "codex-sched-stop-exit|case_codex_sched_stop_exit|#427: harness-stop.sh replaced with a stub exiting 2 -> preflight-failed reason=harness-stop-exit-2, no argc; the stub's own stderr line lands in preflight.log (#443, bounded_run's own append-mode redirect)"
  "codex-sched-rundir-uncreatable|case_codex_sched_rundir_uncreatable|#427: trail-blazer/runs pre-created as a regular file -> mkdir -p fails, exit 2, no argc (the same failure shape a read-only .git under Codex produces)"
  "codex-sched-failed|case_codex_sched_failed|#427: the launched codex exits 1 -> failed reason=exit-1, stderr.log non-empty; a no-final-message run -> failed reason=no-final-message"
  "codex-sched-unattended-stop|case_codex_sched_unattended_stop|#427: last-message.md's only line is exactly \"Unattended stop: permission-denied\" -> failed reason=unattended-stop-permission-denied; the same phrase embedded mid-line -> completed; #496: a line that is exactly \"Unattended stop: preflight\" -> failed reason=unattended-stop-preflight with its tracking issue created, the same phrase embedded mid-line -> completed, and with both lines present permission-denied wins"
  "codex-sched-died|case_codex_sched_died|#427: the launched codex is SIGKILLed -> died-mid-run reason=signal-9"
  "codex-sched-timeout|case_codex_sched_timeout|#427: a 1s timeout against a stub that takes the default TERM action -> timed-out, watchdog-fired present, the stub pid no longer alive"
  "codex-sched-timeout-kill|case_codex_sched_timeout_kill|#427: a stub that ignores TERM -> the kill-grace KILL ends it -> timed-out, the stub pid dead"
  "codex-sched-wrapper-killed|case_codex_sched_wrapper_killed|#427: the wrapper process itself is sent TERM mid-run (codex hung) -> outcome=died-mid-run, exit 1, and the launched codex stub does not survive it"
  "codex-sched-wrapper-killed-forwards-term|case_codex_sched_wrapper_killed_forwards_term|#427: the codex stub forwards TERM to its own child (models the real Node launcher) -> the wrapper's TERM-then-poll-then-KILL gives it time to react, so neither the stub nor its child survives"
  "codex-sched-wrapper-killed-noterm|case_codex_sched_wrapper_killed_noterm|#427: the codex stub ignores TERM outright -> on_wrapper_signal's own post-grace KILL is the only thing that can end it, and does, well inside the bounded poll"
  "codex-sched-timeout-invalid|case_codex_sched_timeout_invalid|#427/#460: TBF_CODEX_RUN_TIMEOUT=abc/=0/=08 and TBF_CODEX_RUN_KILL_GRACE=abc/=0/=08 -> all six preflight-failed reason=bad-timeout, no argc"
  "codex-sched-await-short-circuit|case_codex_sched_await_file_short_circuit|#463: sched_await_file's own already-exited short-circuit, against a wrapper that fails preflight almost instantly -> returns false well before its own 10s budget elapses"
  "codex-sched-prune|case_codex_sched_prune|#427: 101 pre-seeded run directories (the oldest carrying a leftover gh.out, #443) plus a non-matching file and two non-matching directories (wrong shape; right shape but non-digit suffix), all sorting before every stamp -> exactly 100 stamp-shaped dirs remain after one run, the two oldest stamp dirs (and their gh.out) gone, the new run's directory present, every non-matching entry untouched"
  "codex-sched-own-dir|case_codex_sched_own_dir|#427: a decoy directory first on PATH shadows every sibling script -> completed, the decoy's sentinel is never created — siblings resolve only from the wrapper's own directory"
  "codex-sched-usage|case_codex_sched_usage|#427: --help exits 0 naming usage:; --bogus exits 2; outside a repo or with no git on PATH exits 2, no trail-blazer directory created"
  "codex-track-first-failure|case_codex_track_first_failure|I3, #428: a first failure with no prior state -> exactly one issue create labels=needs-human,no-plan and no issue view, state issue=101/streak=failing, record.txt tracking=created, and a redacted body naming the outcome/run id/record path/exit status with no usage-limit hint"
  "codex-track-repeat|case_codex_track_repeat|I3, #428: a second failure with the tracked issue still OPEN and streak=failing -> exactly one issue view 101, no second create or comment, tracking state byte-identical, record.txt tracking=repeat"
  "codex-track-closed|case_codex_track_closed|I3, #428: a failure whose tracked issue has since been closed -> a new issue is created and recorded (issue=102/streak=failing) instead of commenting on the closed one"
  "codex-track-recovery|case_codex_track_recovery|I3, #428: fail (creates 101) -> complete (one issue comment 101 starting Recovered:, streak=recovered, tracking=recovered) -> complete again (no new gh call, tracking=none) -> fail again (issue view then issue comment 101 with a Failing again after a recovery. lead, no create, streak=failing, tracking=commented)"
  "codex-track-forge-argv|case_codex_track_forge_argv|#693: fail / complete / fail runs reach gh with the exact ordered argument lists the wrapper has always sent: the stop query, the create with two ordered labels, the recovery comment, the 7-argument state view and the failing-again comment, each body one argument"
  "codex-track-forge-own-dir|case_codex_track_forge_own_dir|#693: a decoy forge.sh earlier on PATH is never run; the tracking calls reach forge.sh from the wrapper's own directory only"
  "codex-track-forge-pinned|case_codex_track_forge_pinned|#693: the forge backend recorded at preflight is pinned for the tracking calls, so a session that edits CLAUDE.md to name another backend cannot redirect them"
  "codex-track-gh-fail|case_codex_track_gh_fail|I3, #428: gh answers only issue list (list-only stub) -> a create failure, a recovery-comment failure, and a view failure each exit 3 with the matching tracking=failed:<slug> line, a stderr line naming it, the run record kept, and the failing gh call's own stderr text reaching this wrapper's own stderr (#443)"
  "codex-track-redaction|case_codex_track_redaction|I3, #428: the launched codex's stderr carries a usage-limit phrase plus a hostname and a secret sentinel -> the tracking issue body gets the usage-limit hint, but gh.log and every gh.body.* carry none of the sentinels or any fixture absolute path"
  "codex-track-skipped|case_codex_track_skipped|I3, #428: a seeded failing streak plus the local stop file -> skipped-stop makes no failure-tracking gh call of its own (gh.calls holds only harness-stop.sh's own issue list), tracking state byte-identical, record.txt tracking=none"
  "codex-track-malformed-state|case_codex_track_malformed_state|I3, #428: a tracking state file with a non-digit issue= value is treated as absent (with a stderr warning), so a new issue is created exactly like the no-state case"
  "codex-track-state-write-failed|case_codex_track_state_write_failed|I3, #428: gh issue create succeeds but the local state write then fails (trail-blazer/ made read-only) -> the created issue number is still announced to stderr and recorded as record.txt's own tracking-issue=, tracking=failed:state-write-failed, exit 3, no state file written"
  "codex-ghbound-stop-hang|case_codex_ghbound_stop_hang|#443: harness-stop.sh's own gh issue list preflight query hangs -> TBF_CODEX_GH_TIMEOUT=2 bounds the whole call, skipped-stop reason=stop-unknown, exit 0, no argc, preflight.log names the 2s bound, tracking=none, the whole run held to a 15s SCHED_DEADLINE (#463)"
  "codex-ghbound-track-create|case_codex_ghbound_track_create|#443: a first failure's own gh issue create hangs -> tracking=failed:create-timeout, exit 3, no state file, stderr says GitHub may already have been updated, gh.out removed despite the timeout, the hang stub is dead afterwards (KILL, since TERM is inherited-ignored inside finish)"
  "codex-ghbound-track-view|case_codex_ghbound_track_view|#443: a seeded failing streak's own gh issue view hangs -> tracking=failed:view-timeout, exit 3, no create call, state byte-identical, stderr says GitHub was not updated"
  "codex-ghbound-track-comment|case_codex_ghbound_track_comment|#443: (a) a seeded failing streak plus a completed run hangs on the recovery comment; (b) a seeded recovered streak plus a failure hangs on the failing-again comment (its own preceding issue view still succeeds) -> both give tracking=failed:comment-timeout, exit 3, state byte-identical, stderr says GitHub may already have been updated"
  "codex-ghbound-wrapper-killed|case_codex_ghbound_wrapper_killed|#443: harness-stop.sh replaced with a stub that hangs, TBF_CODEX_GH_TIMEOUT=60 (never fires) -> the wrapper itself sent TERM mid-preflight gives died-mid-run reason=wrapper-signal-15, exit 1, no argc, and on_wrapper_signal's own immediate KILL of the bounded child ends the hung harness-stop.sh stub"
  "codex-ghbound-env|case_codex_ghbound_env|#443: a local stop file set; (a) no TBF_CODEX_GH_TIMEOUT override -> skipped-stop reason=stop, proving the 120s default validates and bounded_run returns once its child exits, never waiting out the default under a 15s SCHED_DEADLINE (#463); (b) =abc -> preflight-failed bad-timeout, tracking=created under the 120 fallback, gh.out removed after that ordinary capture call; (c) =0 -> the same bad-timeout, tracking=repeat against (b)'s own state; (d) =08 -> the same bad-timeout, no argc — a leading zero is rejected before it can reach bash's own arithmetic"
  "codex-path-relative|case_codex_path_relative|#444: PATH=tools alone leaves no safe entry -> exit 2, no runs directory; a sibling ../<name>-reltools entry is refused only by the relative-spelling arm; a leading empty PATH entry with a trap in the repo itself (the cwd) is refused outright rather than treated as \".\"; a trailing and a doubled empty entry are refused the same way; tracking still runs after the refusal; a relative entry with a space is named %q-quoted and unsafe-path wins over bad-timeout"
  "codex-path-repo|case_codex_path_repo|#444: an entry at the repo toplevel, its case-variant spelling (filesystem permitting), a symlink from outside pointing at it, and the same path run from a subdirectory (proving the work-tree root is discovered upward) are all refused -> preflight-failed reason=unsafe-path, exit 1, codex never launched"
  "codex-path-common-dir|case_codex_path_common_dir|#444: a git worktree add sibling shares the main checkout's git common dir but has its own toplevel; a trap planted under the main checkout's .git sits outside the worktree's toplevel but inside the shared common dir -> refused anyway (the git-directory identity check, not the toplevel check, catches it), preflight-failed reason=unsafe-path, exit 1"
  "codex-path-tmp|case_codex_path_tmp|#444: an entry under this fixture's own /tmp stand-in (by its physical path, and via the symlink the mk_sched seam rewrite points at) and an entry under this fixture's own \$TMPDIR are both refused -> preflight-failed reason=unsafe-path, exit 1"
  "codex-path-safe|case_codex_path_safe|#444: a PATH entry that doesn't resolve is dropped silently (no refusal, outcome=completed) and a symlink to the stub directory, as the only stub entry, still completes -> the launched codex's own captured PATH names the stub's physical path, never the symlink's spelling"
  "integration-doctor-absent|case_integration_doctor_absent|#761: no section, no line"
  "integration-doctor-declared|case_integration_doctor_declared|#761: a declared, protected branch with CI is four PASS lines"
  "integration-doctor-ruleset|case_integration_doctor_ruleset|#761: an integration branch protected by a ruleset"
  "integration-doctor-unprotected|case_integration_doctor_unprotected|#761: an unprotected integration branch warns on Claude Code"
  "integration-doctor-codex|case_integration_doctor_codex|#761: an unprotected or uncheckable integration branch fails on Codex"
  "integration-doctor-missing|case_integration_doctor_missing|#761: a declared branch that is not on origin"
  "integration-doctor-unsynced|case_integration_doctor_unsynced|#761: a declared branch without the section warns"
  "integration-doctor-malformed|case_integration_doctor_malformed|#761: a malformed section is one WARN naming the token"
  "integration-doctor-flag|case_integration_doctor_flag|#761: --integration-branch reports that branch only and changes no file"
  "integration-doctor-flag-undeclared|case_integration_doctor_flag_undeclared|#761: --integration-branch on an undeclared branch"
  "integration-doctor-flag-name|case_integration_doctor_flag_name|#761: --integration-branch refuses a name outside the grammar with exit 2"
  "integration-doctor-ci-yes|case_integration_doctor_ci_yes|#761: the workflow shapes that certainly run CI"
  "integration-doctor-ci-no|case_integration_doctor_ci_no|#761: the workflow shapes that certainly do not"
  "integration-doctor-ci-unknown|case_integration_doctor_ci_unknown|#761: every other shape is could not tell"
  "integration-doctor-gitlab|case_integration_doctor_gitlab|#761: GitLab: CI could not tell, protection from protected branches"
)

# ---------------------------------------------------------------------------------------------
# Pool scheduler (#616) — copied from dev/selfcheck-tests.sh (#336, #472), adapted to the
# name|fn|desc rows above. See the file header's "Concurrency" paragraph.

# run_case NAME FN DESC [INJECT_FAIL] — runs one cases=() row in the CURRENT shell, which is always
# a dispatch_case child, and returns 0 iff the row passed: the verdict is a function result, not a
# counter side effect. case_ok/case_bad still print their own PASS/FAIL line and still increment
# the $pass/$fail globals, but those increments happen in the child and are inert there — the
# parent's $pass/$fail are advanced only by collect_case, which reads each case's verdict file
# back. The per-case globals (__ok, __why, sched_overran, and the doctor_out/doctor_rc every run_*
# helper leaves behind) are reset here so a row never reads a value only a sibling set; they live
# and die in the child either way. A nonzero INJECT_FAIL (DOCTOR_TESTS_FAULT=fail:<name>) fails
# the row after its function ran, for harness-fail-verdict only.
run_case() {
  local name="$1" fn="$2" desc="$3" inject="${4:-0}"
  __ok=1; __why=""
  sched_overran=false
  doctor_out=""; doctor_rc=0
  # mutant:383-fn-doctor — renames a cases=() row's target function in a scratch copy of this
  #   suite; this declare -F guard must report that row FAIL naming the missing function, instead
  #   of a silent PASS the row would otherwise get by falling through with $__ok unchanged.
  if declare -F "$fn" >/dev/null 2>&1; then
    "$fn"
  else
    __ok=0; __why="${__why}case function '$fn' is not defined (deleted or renamed?) — this row never ran\n"
  fi
  if [ "$inject" -ne 0 ]; then
    __ok=0; __why="${__why}injected failure (DOCTOR_TESTS_FAULT=fail:$name)\n"
  fi
  if [ "$__ok" -eq 1 ]; then
    case_ok "$name" "$desc"
  else
    case_bad "$name" "$desc"
    printf '%b' "$__why" | sed 's/^/    /'
    # #255 — bounded diagnostics: surface the doctor/check-decision-record script's own captured
    # output (never a full-consumption `head`) so a shell-level diagnostic (e.g. a broken-pipe
    # message) that leaked into $doctor_out isn't silently discarded.
    if [ -n "$doctor_out" ]; then
      printf '%s\n' "$doctor_out" | sed -n '1,40p' | sed 's/^/    | /'
    fi
  fi
  [ "$__ok" -eq 1 ]
}

# dispatch_case IDX NAME FN DESC — runs one row as a background child (always invoked as
# `dispatch_case ... &`, even at jobs=1 — see launch_case). FIRST statement: `trap - EXIT`,
# unconditionally (see the file header's concurrency comment). Then a harness-internal fault hook,
# read from DOCTOR_TESTS_FAULT (self-tests only; no cases=() row ever sets this): "die:<name>"
# exits with status 9 after the case's .out/.err captures are opened and before the case runs, so
# this case writes no .verdict (a verdict written ahead of the case would already exist by then,
# and harness-dead-case would see the death counted as a pass); "slow:<name>" sleeps 2 seconds
# before running the case, inverting completion order without changing the case's own outcome;
# "fail:<name>" runs the case normally and then fails it with an injected reason, so its verdict
# is fail while its own function passed.
# No case name contains ':', so the colon-delimited fault forms never collide with a case's own
# name. run_case's stdout and stderr are captured to SEPARATE files (never `2>&1` — a merged
# stream could never prove a stream-specific claim like "usage on stderr"), and the verdict
# ("pass"/"fail") is written to $IDX.verdict as the LAST action, so a child that dies mid-run
# leaves that file absent rather than half-written.
dispatch_case() {
  trap - EXIT
  local idx="$1" name="$2" fn="$3" desc="$4"
  local fault="${DOCTOR_TESTS_FAULT:-}"
  local inject=0 die=0
  case "$fault" in
    "die:$name") die=1 ;;
    "slow:$name") sleep 2 ;;
    "fail:$name") inject=1 ;;
  esac
  {
    [ "$die" -eq 0 ] || exit 9
    run_case "$name" "$fn" "$desc" "$inject"
  } > "$resdir/$idx.out" 2> "$resdir/$idx.err"
  local rc=$?
  if [ "$rc" -eq 0 ]; then
    printf 'pass' > "$resdir/$idx.verdict"
  else
    printf 'fail' > "$resdir/$idx.verdict"
  fi
}

# Pool scheduler state: plain indexed arrays (no declare -A), one entry per enqueued case, 1-based
# and keyed by case_no (also each case's result-file stem). job_name/job_fn/job_desc hold each
# case's own dispatch_case arguments; job_state[idx] moves "pending" -> "running" -> "done".
# next_launch is the lowest not-yet-launched index; next_print is the lowest not-yet-printed
# index. slot_idx/slot_pid track which case (if any) occupies each of the $jobs slots. n_jobs is
# set once, after the enqueue loop below finishes, to the highest case_no enqueued (0 for a filter
# that matches only self-tests, e.g. "harness-dead").
case_no=0
n_jobs=0
next_launch=1
next_print=1
running=0
reaped=0
slot_idx=()
slot_pid=()
job_name=()
job_fn=()
job_desc=()
job_state=()

# launch_case IDX SLOT — forks dispatch_case for job IDX into slot SLOT, records its pid, and
# marks the job running.
launch_case() {
  local idx="$1" slot="$2"
  dispatch_case "$idx" "${job_name[$idx]}" "${job_fn[$idx]}" "${job_desc[$idx]}" &
  slot_pid[$slot]="$!"
  slot_idx[$slot]="$idx"
  job_state[$idx]=running
  running=$((running+1))
}

# fill_slots — for each free slot, launches the next not-yet-launched case (in declared order) if
# one remains. A slot stays free once every case has already been launched.
fill_slots() {
  local s
  s=0
  while [ "$s" -lt "$jobs" ]; do
    if [ -z "${slot_idx[$s]:-}" ] && [ "$next_launch" -le "$n_jobs" ]; then
      launch_case "$next_launch" "$s"
      next_launch=$((next_launch+1))
    fi
    s=$((s+1))
  done
}

# reap_slots — a busy slot is finished once its .verdict file exists (the child's last write) or
# its pid is no longer alive (kill -0 fails — a dead child with no verdict). Either way, wait reaps
# it (returns at once; the process has already exited or is about to), the slot frees up, and
# job_state flips to "done" so fill_slots and print_ready can both see it. Sets $reaped so run_pool
# knows whether this pass made progress.
reap_slots() {
  local s idx pid
  reaped=0
  s=0
  while [ "$s" -lt "$jobs" ]; do
    idx="${slot_idx[$s]:-}"
    if [ -n "$idx" ]; then
      pid="${slot_pid[$s]}"
      if [ -e "$resdir/$idx.verdict" ] || ! kill -0 "$pid" 2>/dev/null; then
        wait "$pid" 2>/dev/null
        job_state[$idx]=done
        slot_idx[$s]=""
        slot_pid[$s]=""
        running=$((running-1))
        reaped=1
      fi
    fi
    s=$((s+1))
  done
}

# collect_case IDX — reads IDX's result files and either tallies a pass/fail and replays its
# captured stdout/stderr, or, when no verdict file exists, counts and reports it as a dead case.
# Called only from print_ready, and only once IDX's job_state is "done" — i.e. only after
# reap_slots has already wait'ed on its child, so its .verdict file (the child's LAST write, see
# dispatch_case's own comment) is always complete by the time this reads it, never seen mid-write.
# No file test on a result path — a missing file yields the empty string from `cat`, and that
# empty string alone is what routes a dead case to the no-verdict branch below.
collect_case() {
  local idx="$1" v out err
  v="$(cat "$resdir/$idx.verdict" 2>/dev/null)"
  out="$(cat "$resdir/$idx.out" 2>/dev/null)"
  err="$(cat "$resdir/$idx.err" 2>/dev/null)"
  [ "$v" = pass ] || runlog_fail "${job_name[$idx]}"
  case "$v" in
    pass)
      pass=$((pass+1))
      [ -n "$out" ] && printf '%s\n' "$out"
      [ -n "$err" ] && printf '%s\n' "$err" 1>&2
      ;;
    fail)
      fail=$((fail+1))
      [ -n "$out" ] && printf '%s\n' "$out"
      [ -n "$err" ] && printf '%s\n' "$err" 1>&2
      ;;
    *)
      fail=$((fail+1))
      echo "  FAIL  ${job_name[$idx]} — ${job_desc[$idx]}"
      echo "    this case produced no verdict — it died before reporting and is counted as a failure"
      [ -n "$out" ] && printf '%s\n' "$out" | sed -n '1,40p'
      [ -n "$err" ] && printf '%s\n' "$err" | sed -n '1,40p' 1>&2
      ;;
  esac
}

# print_ready — collects and prints every already-done case starting at next_print, in declared
# order, stopping at the first index that isn't done yet (or past the end).
print_ready() {
  while [ "$next_print" -le "$n_jobs" ] && [ "${job_state[$next_print]}" = "done" ]; do
    collect_case "$next_print"
    next_print=$((next_print+1))
  done
}

# run_pool — drives the pool until every case has been printed. With n_jobs=0 (e.g. the
# "harness-dead" filter, which matches only a self-test and enqueues nothing) the loop body never
# runs.
run_pool() {
  while [ "$next_print" -le "$n_jobs" ]; do
    fill_slots
    reap_slots
    print_ready
    [ "$reaped" -eq 0 ] && sleep 0.1
  done
}

# Pool self-tests (#616). Each runs a real, nested invocation of THIS SAME script with the job
# count and DOCTOR_TESTS_FAULT set explicitly and a name filter that matches only cheap, pure-shell
# rows, then pins that run's stdout+stderr and exit code. They prove exactly the properties named
# in the file header's Concurrency paragraph, one injected fault each, and nothing beyond them.

# mutant:616-doctor-pool-noverdict — collapsing collect_case's no-verdict arm to an unconditional
# pass makes a dead child counted as a silent pass instead of a reported FAIL; harness-dead-case is
# the only self-test this trips (harness-accounting stays clean, since the mutation misclassifies a
# verdict rather than dropping one from the pass+fail total).
# harness-dead-case — proves a child that dies without writing a verdict is reported as a FAIL
# naming the case and the missing-verdict wording, never silently omitted from the totals. The
# die fault exits before the case's function ever runs, so this nested run costs essentially
# nothing; "empty-needle-guard" matches exactly one cases=() row and no self-test. The die falls
# after the child's output captures are opened, where a verdict written ahead of the case would
# already exist, so this self-test also fails if the verdict stops being the child's last write.
# It does not pin reap_slots' own `! kill -0` half (a dead pid, the other way besides a .verdict
# file that a slot is recognized as finished): no registry record mutates it either, because
# removing only that clause makes a dead child's slot never reap and this self-test's own nested
# run hang instead of failing fast — only a CI job timeout would show that regression.
run_deadcase_selftest() {
  local out rc bad
  out="$(DOCTOR_TESTS_JOBS=2 DOCTOR_TESTS_FAULT="die:empty-needle-guard" "$bash_bin" "$root/dev/doctor-tests.sh" empty-needle-guard 2>&1)"
  rc=$?
  bad=""
  [ "$rc" -eq 1 ] || bad="$bad rc: expected 1, got $rc;"
  grep -qE '^  FAIL  empty-needle-guard ' <<<"$out" || bad="$bad missing the '  FAIL  empty-needle-guard ' line;"
  grep -qF -- "produced no verdict" <<<"$out" || bad="$bad missing the no-verdict wording;"
  grep -qF -- "== summary: 0 pass, 1 fail ==" <<<"$out" || bad="$bad missing footer '== summary: 0 pass, 1 fail ==';"
  if [ -z "$bad" ]; then
    case_ok "harness-dead-case" "a child that dies without writing a verdict (DOCTOR_TESTS_FAULT=die:<case>) is reported as a FAIL naming the case, never silently omitted from the totals"
  else
    case_bad "harness-dead-case" "a child that dies without writing a verdict (DOCTOR_TESTS_FAULT=die:<case>) is reported as a FAIL naming the case, never silently omitted from the totals"
    echo "    $bad"
    printf '%s\n' "$out" | sed -n '1,40p' | sed 's/^/    | /'
  fi
}

# mutant:616-doctor-pool-order — moving the print call from print_ready into reap_slots (and
# turning print_ready's own call into a no-op) makes cases print at reap time, in completion order,
# instead of declared order; harness-order is the only self-test this trips.
# harness-order — proves declared order, not completion order, decides the PASS/FAIL line
# sequence and the totals. Runs a nested invocation (two jobs, a slow: fault on the FIRST of
# exactly three cases the "settings-" filter matches, in declared order settings-missing /
# settings-unparseable / settings-parsed) and extracts the case-name sequence from the
# "  PASS  "/"  FAIL  " lines, requiring it to equal the declared order even though the delayed
# case finishes last among its own pool-mates. Covers one injected inversion only.
run_order_selftest() {
  local out rc seq expected_seq bad
  out="$(DOCTOR_TESTS_JOBS=2 DOCTOR_TESTS_FAULT="slow:settings-missing" "$bash_bin" "$root/dev/doctor-tests.sh" settings- 2>&1)"
  rc=$?
  seq="$(printf '%s\n' "$out" | sed -n -E 's/^  (PASS|FAIL)  ([^ ]*) .*/\2/p' | tr '\n' ' ' | sed 's/[[:space:]]*$//')"
  expected_seq="settings-missing settings-unparseable settings-parsed"
  bad=""
  [ "$rc" -eq 0 ] || bad="$bad rc: expected 0, got $rc;"
  [ "$seq" = "$expected_seq" ] || bad="$bad case-name sequence: expected '$expected_seq', got '$seq';"
  grep -qF -- "== summary: 3 pass, 0 fail ==" <<<"$out" || bad="$bad missing footer '== summary: 3 pass, 0 fail ==';"
  if [ -z "$bad" ]; then
    case_ok "harness-order" "declared order, not completion order, decides the PASS/FAIL line sequence and the totals (DOCTOR_TESTS_FAULT=slow:<case> delays the first-declared case past its pool-mates)"
  else
    case_bad "harness-order" "declared order, not completion order, decides the PASS/FAIL line sequence and the totals (DOCTOR_TESTS_FAULT=slow:<case> delays the first-declared case past its pool-mates)"
    echo "    $bad"
    printf '%s\n' "$out" | sed -n '1,40p' | sed 's/^/    | /'
  fi
}

# mutant:616-doctor-pool-fail-tally — counting a fail-verdict case as a pass in collect_case's fail
# arm leaves its FAIL line printed but turns the totals and the exit status green; harness-fail-
# verdict is the only self-test this trips.
# harness-fail-verdict — proves a case whose verdict file says fail (here forced by a fail: fault,
# since every real row passes) is replayed — its FAIL line, its indented reason lines, and its
# bounded `    | ` doctor_out dump — is tallied as a failure, and makes the suite exit 1. The
# "empty-needle-guard" row sets $doctor_out itself, so the dump is non-empty. This nested run
# covers the fail verdict only; the dead-child path is harness-dead-case's.
run_failverdict_selftest() {
  local out rc bad
  out="$(DOCTOR_TESTS_JOBS=2 DOCTOR_TESTS_FAULT="fail:empty-needle-guard" "$bash_bin" "$root/dev/doctor-tests.sh" empty-needle-guard 2>&1)"
  rc=$?
  bad=""
  [ "$rc" -eq 1 ] || bad="$bad rc: expected 1, got $rc;"
  grep -qE '^  FAIL  empty-needle-guard ' <<<"$out" || bad="$bad missing the '  FAIL  empty-needle-guard ' line;"
  grep -qE '^    injected failure' <<<"$out" || bad="$bad missing the indented injected-failure reason line;"
  grep -qF -- "    | fixture output for the empty-needle guard" <<<"$out" || bad="$bad missing the doctor_out dump line;"
  grep -qF -- "== summary: 0 pass, 1 fail ==" <<<"$out" || bad="$bad missing footer '== summary: 0 pass, 1 fail ==';"
  if [ -z "$bad" ]; then
    case_ok "harness-fail-verdict" "a case whose verdict is fail (DOCTOR_TESTS_FAULT=fail:<case>) is replayed with its reason lines and doctor_out dump, tallied as a failure, and makes the suite exit 1"
  else
    case_bad "harness-fail-verdict" "a case whose verdict is fail (DOCTOR_TESTS_FAULT=fail:<case>) is replayed with its reason lines and doctor_out dump, tallied as a failure, and makes the suite exit 1"
    echo "    $bad"
    printf '%s\n' "$out" | sed -n '1,40p' | sed 's/^/    | /'
  fi
}

# harness-cli — proves the command line and environment resolve to the right job count and
# fail the right way, each against a real nested invocation whose filter ("zz-no-such-case")
# matches no row, so nothing but the CLI, the banner and the no-match exit is exercised. stdout and
# stderr are captured to SEPARATE files: (a) -j 0 prints usage on stderr, nothing on stdout, and
# exits 2 before the banner; (b) a non-numeric DOCTOR_TESTS_JOBS exits 2; (c) --serial wins over
# DOCTOR_TESTS_JOBS=5 and the banner says 1 job, ahead of the no-match message and exit 1; (d) -j 3
# wins over DOCTOR_TESTS_JOBS=5; (e) DOCTOR_TESTS_JOBS=4 alone is used; (f) with neither, a stub
# sysctl answering above the clamp yields 16; (g) with neither and every probe stubbed to answer
# nothing usable, the count falls back to 2; (h) -h exits 0 with the usage on stdout. The stubs
# stand in for the host's own probes, so the real core count never decides a verdict; the order in
# which the three real probes are tried is not exercised.
run_cli_selftest() {
  local o e rc bad first stubdir
  bad=""
  o="$(DOCTOR_TESTS_JOBS=2 "$bash_bin" "$root/dev/doctor-tests.sh" -j 0 zz-no-such-case 2>"$tmpbase/cli.err")"
  rc=$?
  e="$(cat "$tmpbase/cli.err")"
  [ "$rc" -eq 2 ] || bad="$bad (a) rc: expected 2, got $rc;"
  grep -qF -- "usage: dev/doctor-tests.sh" <<<"$e" || bad="$bad (a) stderr lacks the usage line;"
  [ -z "$o" ] || bad="$bad (a) stdout not empty;"
  o="$(DOCTOR_TESTS_JOBS=abc "$bash_bin" "$root/dev/doctor-tests.sh" zz-no-such-case 2>"$tmpbase/cli.err")"
  rc=$?
  [ "$rc" -eq 2 ] || bad="$bad (b) rc: expected 2, got $rc;"
  o="$(DOCTOR_TESTS_JOBS=5 "$bash_bin" "$root/dev/doctor-tests.sh" --serial zz-no-such-case 2>"$tmpbase/cli.err")"
  rc=$?
  first="$(printf '%s\n' "$o" | sed -n '1p')"
  [ "$rc" -eq 1 ] || bad="$bad (c) rc: expected 1, got $rc;"
  [ "$first" = "== doctor-tests: 1 jobs ==" ] || bad="$bad (c) first line: expected '== doctor-tests: 1 jobs ==', got '$first';"
  grep -qF -- "no case name contains 'zz-no-such-case'" <<<"$o" || bad="$bad (c) missing the no-match message;"
  o="$(DOCTOR_TESTS_JOBS=5 "$bash_bin" "$root/dev/doctor-tests.sh" -j 3 zz-no-such-case 2>"$tmpbase/cli.err")"
  first="$(printf '%s\n' "$o" | sed -n '1p')"
  [ "$first" = "== doctor-tests: 3 jobs ==" ] || bad="$bad (d) first line: expected '== doctor-tests: 3 jobs ==', got '$first';"
  o="$(DOCTOR_TESTS_JOBS=4 "$bash_bin" "$root/dev/doctor-tests.sh" zz-no-such-case 2>"$tmpbase/cli.err")"
  first="$(printf '%s\n' "$o" | sed -n '1p')"
  [ "$first" = "== doctor-tests: 4 jobs ==" ] || bad="$bad (e) first line: expected '== doctor-tests: 4 jobs ==', got '$first';"
  # (f)/(g): with neither a flag nor DOCTOR_TESTS_JOBS the count comes from detect_jobs. A stub
  # sysctl first on the nested run's PATH answers with a count above the clamp, which must come
  # back as 16; stubs for all three probes that answer nothing usable (empty, "0", non-digits)
  # must fall back to 2.
  stubdir="$tmpbase/cli-probe-clamp"
  mkdir -p "$stubdir"
  printf '#!/bin/sh\necho 64\n' > "$stubdir/sysctl"
  chmod +x "$stubdir/sysctl"
  o="$(DOCTOR_TESTS_JOBS= PATH="$stubdir:$PATH" "$bash_bin" "$root/dev/doctor-tests.sh" zz-no-such-case 2>"$tmpbase/cli.err")"
  first="$(printf '%s\n' "$o" | sed -n '1p')"
  [ "$first" = "== doctor-tests: 16 jobs ==" ] || bad="$bad (f) first line: expected '== doctor-tests: 16 jobs ==', got '$first';"
  stubdir="$tmpbase/cli-probe-none"
  mkdir -p "$stubdir"
  printf '#!/bin/sh\nexit 0\n' > "$stubdir/sysctl"
  printf '#!/bin/sh\necho 0\n' > "$stubdir/nproc"
  printf '#!/bin/sh\necho abc\n' > "$stubdir/getconf"
  chmod +x "$stubdir/sysctl" "$stubdir/nproc" "$stubdir/getconf"
  o="$(DOCTOR_TESTS_JOBS= PATH="$stubdir:$PATH" "$bash_bin" "$root/dev/doctor-tests.sh" zz-no-such-case 2>"$tmpbase/cli.err")"
  first="$(printf '%s\n' "$o" | sed -n '1p')"
  [ "$first" = "== doctor-tests: 2 jobs ==" ] || bad="$bad (g) first line: expected '== doctor-tests: 2 jobs ==', got '$first';"
  # (h): -h prints the usage on stdout and exits 0.
  o="$(DOCTOR_TESTS_JOBS=abc "$bash_bin" "$root/dev/doctor-tests.sh" -h 2>"$tmpbase/cli.err")"
  rc=$?
  [ "$rc" -eq 0 ] || bad="$bad (h) rc: expected 0, got $rc;"
  grep -qF -- "usage: dev/doctor-tests.sh" <<<"$o" || bad="$bad (h) stdout lacks the usage line;"
  if [ -z "$bad" ]; then
    case_ok "harness-cli" "-j/--serial beat DOCTOR_TESTS_JOBS, which beats detect_jobs (clamped to 16, 2 when no probe answers); the banner states the resolved count; an invalid -j or DOCTOR_TESTS_JOBS prints usage on stderr and exits 2; -h exits 0; a filter matching nothing exits 1"
  else
    case_bad "harness-cli" "-j/--serial beat DOCTOR_TESTS_JOBS, which beats detect_jobs (clamped to 16, 2 when no probe answers); the banner states the resolved count; an invalid -j or DOCTOR_TESTS_JOBS prints usage on stderr and exits 2; -h exits 0; a filter matching nothing exits 1"
    echo "    $bad"
  fi
}

# ---------------------------------------------------------------------------------------------
matched=0

# Enqueue: fills the job_* arrays only; nothing runs until run_pool below.
for row in "${cases[@]}"; do
  name="${row%%|*}"
  matches_filter "$name" || continue
  matched=$((matched+1))
  rest="${row#*|}"
  fn="${rest%%|*}"
  desc="${rest#*|}"
  case_no=$((case_no+1))
  job_name[$case_no]="$name"
  job_fn[$case_no]="$fn"
  job_desc[$case_no]="$desc"
  job_state[$case_no]=pending
done
n_jobs=$case_no
run_pool

if matches_filter "harness-dead-case"; then matched=$((matched+1)); run_deadcase_selftest; fi
if matches_filter "harness-order"; then matched=$((matched+1)); run_order_selftest; fi
if matches_filter "harness-fail-verdict"; then matched=$((matched+1)); run_failverdict_selftest; fi
if matches_filter "harness-cli"; then matched=$((matched+1)); run_cli_selftest; fi

if [ "$matched" -eq 0 ]; then
  echo "no case name contains '$filter'"
  exit 1
fi

accounting_bad=0
if [ "$((pass+fail))" -ne "$matched" ]; then
  echo "  FAIL  harness-accounting — pass ($pass) + fail ($fail) = $((pass+fail)), expected $matched matched work items; a case vanished from the totals"
  runlog_fail harness-accounting
  accounting_bad=1
fi

echo
echo "== summary: $pass pass, $fail fail =="
runlog_end
if [ "$fail" -gt 0 ] || [ "$accounting_bad" -eq 1 ]; then
  exit 1
fi
exit 0
