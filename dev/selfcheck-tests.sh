#!/usr/bin/env bash
#
# selfcheck-tests.sh — negative-test harness for dev/selfcheck.sh (the gate).
#
# Usage: bash dev/selfcheck-tests.sh [-j <n>|--serial] [name-filter]
#   -j <n>       run <n> cases concurrently (a positive integer; an invalid value prints usage
#                on stderr and exits 2).
#   --serial     equivalent to -j 1 — one case at a time, in declared order.
#   name-filter  run only the cases whose name contains this substring, or, written "=<name>", only
#                the case with exactly that name (a non-zero exit if the filter matches nothing).
#   With no -j/--serial, the job count comes from SELFCHECK_TESTS_JOBS if set (env var), else
#   from detect_jobs (the host's core count via sysctl/nproc/getconf, clamped to at most 16,
#   falling back to 2 if none answers — see detect_jobs's own comment below). A command-line
#   -j/--serial always wins over SELFCHECK_TESTS_JOBS. The resolved count is printed as this
#   run's first stdout line, `== selfcheck-tests: <N> jobs ==`, so every recorded run states its
#   own concurrency.
#   SELFCHECK_TESTS_SHARD (env var) <i>/<n>, with 1 <= i <= n, runs every n-th matched work item
#               (case rows first, in declared order, then the harness-* self-tests), starting at
#               the i-th, so the n shards together run each matched item exactly once. A sharded run
#               prints `== selfcheck-tests: shard <i>/<n>: <selected> of <matched> cases ==`
#               before the footer, and a shard left empty exits 0. Unset or empty means no
#               sharding; a malformed value prints usage on stderr and exits 2 before any case
#               runs. The variable is unset once read, so a nested run does not inherit it.
#
# Contract, one row per case: apply ONE documented perturbation to a throwaway copy of this
# repo, run the PRISTINE gate (dev/selfcheck.sh, from this checkout — never the copy's own,
# perturbed version of it) against that copy, and assert that the gate's failing-assertion-id
# set exactly equals the case's declared expected set, that at least one of those ids' "  FAIL
# <id> " lines is present verbatim, and that the exit code is 1 (0 for the declared control
# cases, whose expected set is empty and which exist to prove a perturbation is NOT falsely
# flagged). Same output contract as the gate: one PASS/FAIL line per case, in DECLARED case
# order regardless of which case's child finishes first (see the pool scheduler below), a
# `== summary: N pass, M fail ==` footer, exit 0 iff nothing failed. A failing case ALSO prints
# (bounded, #255) any captured gate line that is neither a PASS/FAIL line nor one of the gate's
# own banners nor blank — surfacing a shell-level diagnostic (e.g. a SIGPIPE broken-pipe message)
# that the FAIL-line dump alone would otherwise discard.
#
# Concurrency (#336, #472): cases run through a pool of up to $jobs
# concurrent children — a new case starts as soon as a running one finishes, never waiting for the
# rest of a batch to drain. The main loop (below the case table) only enqueues: it fills the
# parallel indexed arrays job_name/job_expected/job_perturb/job_desc/job_state (1-based, keyed by
# case_no) and then calls run_pool once, as a plain statement in the parent shell — never inside
# `$( )` or a pipeline, the same reason run_gate's own comment below gives. run_pool loops calling
# fill_slots (launches `dispatch_case ... &` into any free slot — each child runs run_case in its
# own subshell, writes run_case's captured stdout/stderr to $resdir/<idx>.out / <idx>.err, and
# writes "pass" or "fail" to $resdir/<idx>.verdict as its LAST action), reap_slots (a slot is
# finished once its .verdict file exists or its pid is no longer alive per `kill -0`; bash 3.2 has
# no `wait -n`, so completion is polled in short `sleep 0.1` slices, and a finished slot's `wait`
# reaps it at once), and print_ready (collects and prints every already-done case starting at
# next_print, IN DECLARED ORDER, stopping at the first case that isn't done yet — so output order
# and the totals never depend on completion order). A child that dies before writing its verdict —
# the .verdict file is simply absent, no file test needed to tell — is reported as a FAIL naming
# the case and stating it produced no verdict, and is counted as a failure, never silently omitted
# (proven by the harness-dead-case self-test below). Every dispatch_case child's FIRST statement
# is `trap - EXIT`: measured (sheet B1), a backgrounded `( ... ) &` subshell that exits on its own
# does NOT invoke the parent's EXIT trap under bash 3.2 — only the parent's own exit runs it — so
# this line is not required for that measured behaviour, but it is kept anyway as insurance: it
# costs nothing, and it closes off any future or platform-specific drift in trap-inheritance
# semantics that would otherwise let a child race cleanup()'s `rm -rf "$tmpbase"` against a
# sibling still writing under it. With `jobs=1` there is one slot, so `--serial` runs the identical
# launch/reap/print code path, one case at a time. No per-case timeout exists (BSD has no portable
# `timeout`): a hung gate run still keeps the whole suite from finishing — print_ready cannot cross
# a not-yet-done case — but the OTHER slots
# keep launching and finishing cases around it while it hangs. Three of the self-tests below, driven
# by an env-var-injected SELFCHECK_TESTS_FAULT (harness-internal, never a case-table perturbation),
# prove exactly three properties mechanically — a `die:<case>` fault (a dead case is counted as a
# FAIL), a `slow:<case>` fault (declared order survives an out-of-order finish), and a
# `refill:<waiter>:<starter>` fault (a freed slot is refilled by a later-declared case rather than
# waiting for the whole batch to drain) — and prove nothing beyond those three: not every real
# death mode, not scheduling behaviour under an externally loaded runner, and not cross-run
# reproducibility of wall-clock timings. The fourth, harness-shard, injects no fault: it runs this
# script again with SELFCHECK_TESTS_SHARD set and pins which work items each shard runs.
#
# This is one of several dev/*.sh scripts that write files — dev/doctor-tests.sh,
# dev/hook-tests.sh, dev/cleanup-tests.sh, dev/planning-tests.sh, dev/lock-tests.sh, and
# dev/stop-tests.sh also do
# (the consumer doctor bin/check-harness.sh also seeds .claude/LESSONS.md when absent). Every one
# of them writes only under its own single `mktemp -d` root, removed via a trap on EXIT; nothing
# outside that root is ever touched, apart from the run's line in the local suite log
# (dev/local/run-log.sh) — the per-case result files above are no exception: $resdir is
# a subdirectory of that same one root. By
# convention (CLAUDE.md), no perturbation helper here uses `sed -i` either — plain `sed` writing
# to a sibling temp file, same idiom as the rest of this repo.
#
# Case coverage policy: a case is required for any assertion that parses structure out of a
# file, compares two extracted sets, or exercises script behavior; fixed-string and
# numeric-threshold assertions are exempt (one reason each): 1.2 (two fixed-string comparisons
# per file), 2.2 (one regex over one jq scalar — the 2.1 case proves the jq read), 2.3 (equality
# of two jq scalars; 2.1's expected set already includes it),
# 3.1 (frontmatter_text is exercised by 4.2-empty-desc; 3.1's own clauses are key-presence
# greps), 3.7 (fence_lines is exercised by the 3.4 case; 3.7 itself is a fixed-string grep
# inside the slice), 4.1, 4.5, 4.7, 4.8, 4.23 (fixed-string presence checks). 4.9 left this list
# when it became a bijection (see the 4.9-missing-step/4.9-orphan-step/4.9-uneven-jobs cases
# below).
set -uo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"

# The local suite log (#826): one line for this run.
. "$root/dev/local/run-log.sh"
runlog_start "$@"

# detect_jobs — the default worker count when neither -j/--serial nor SELFCHECK_TESTS_JOBS is
# given. Tries, in order, `sysctl -n hw.ncpu`, `nproc`, `getconf _NPROCESSORS_ONLN`, each
# command -v-guarded first and its own output digits-validated (empty, non-digit, or "0" output is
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
  echo "usage: dev/selfcheck-tests.sh [-j <n>|--serial] [name-filter] -- $1" >&2
  exit 2
}

# Option parsing: -j <n> / --serial / -h|--help, consumed before the positional filter. A case
# name never starts with '-' (see the case table below), so a leading-dash filter needs no
# support — any other dash-prefixed token is an unknown option, not a filter. Precedence: a
# command-line -j/--serial flag > SELFCHECK_TESTS_JOBS > detect_jobs.
jobs_flag=""
while [ "$#" -gt 0 ]; do
  case "$1" in
    -h|--help)
      cat <<'EOF'
usage: dev/selfcheck-tests.sh [-j <n>|--serial] [name-filter]

  -j <n>       run <n> cases concurrently (a positive integer)
  --serial     equivalent to -j 1 -- one case at a time, in declared order
  name-filter  run only the cases whose name contains this substring, or, written "=<name>",
               only the case with exactly that name

With no name-filter, runs every case. SELFCHECK_TESTS_JOBS overrides the detected default when
neither -j nor --serial is given. SELFCHECK_TESTS_SHARD=<i>/<n> (1 <= i <= n) runs every n-th
matched case, starting at the i-th.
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
elif [ -n "${SELFCHECK_TESTS_JOBS:-}" ]; then
  jobs="$SELFCHECK_TESTS_JOBS"
  case "$jobs" in
    ''|*[!0-9]*|0) usage_die "SELFCHECK_TESTS_JOBS must be a positive integer, got '$jobs'" ;;
  esac
else
  jobs="$(detect_jobs)"
fi

# Sharding (#728): read once, then unset, because the self-tests below run this script again and
# those nested runs must not inherit it. The accepted shape is dev/mutant-driver.sh's own --shard.
shard_spec="${SELFCHECK_TESTS_SHARD:-}"
unset SELFCHECK_TESTS_SHARD
shard_where="SELFCHECK_TESTS_SHARD must be <i>/<n> with 1 <= i <= n"
shard_i=""; shard_n=""
if [ -n "$shard_spec" ]; then
  case "$shard_spec" in
    */*/*) usage_die "$shard_where, got '$shard_spec'" ;;
    */*) ;;
    *) usage_die "$shard_where, got '$shard_spec'" ;;
  esac
  shard_i="${shard_spec%%/*}"
  shard_n="${shard_spec#*/}"
  case "$shard_i" in
    ''|*[!0-9]*|0*) usage_die "$shard_where, got '$shard_spec'" ;;
  esac
  case "$shard_n" in
    ''|*[!0-9]*|0*) usage_die "$shard_where, got '$shard_spec'" ;;
  esac
  if [ "$shard_i" -gt "$shard_n" ]; then
    usage_die "$shard_where, got '$shard_spec'"
  fi
fi

# in_shard K — true when this run takes the K-th matched work item (1-based): every item when not
# sharded.
in_shard() { [ -z "$shard_n" ] || [ $(( ($1 - 1) % shard_n + 1 )) -eq "$shard_i" ]; }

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

echo "== selfcheck-tests: $jobs jobs =="

pass=0; fail=0
case_ok()  { echo "  PASS  $1 — $2"; pass=$((pass+1)); }
case_bad() { echo "  FAIL  $1 — $2"; fail=$((fail+1)); runlog_fail "$1"; }

# ---------------------------------------------------------------------------------------------
# Portable helpers. No sed -i anywhere (see header note above).

# fresh_copy NAME — copies this repo (everything except .git) into $tmpbase/NAME; prints the
# path. A fresh copy per case, so perturbations never accumulate across cases.
fresh_copy() {
  local dst="$tmpbase/$1"
  mkdir -p "$dst"
  local e base
  for e in "$root"/* "$root"/.[!.]*; do
    [ -e "$e" ] || continue
    base="$(basename "$e")"
    case "$base" in .git) continue ;; esac
    cp -R "$e" "$dst/"
  done
  printf '%s' "$dst"
}

# edit FILE SCRIPT — a sed edit without -i: write to a sibling temp file, then move it over
# FILE. SCRIPT is plain (basic-regex) sed, matching how the rest of this repo writes sed.
edit() {
  sed "$2" "$1" > "$1.tmp" && mv "$1.tmp" "$1"
}

# drop FILE ERE — remove every line matching ERE.
drop() {
  grep -vE "$2" "$1" > "$1.tmp" && mv "$1.tmp" "$1"
}

# append FILE — appends stdin to FILE.
append() {
  cat >> "$1"
}

# run_gate DIR — runs THIS checkout's pristine gate against DIR, leaving $gate_out (combined
# stdout+stderr) and $gate_rc (exit code) set as globals. Deliberately NOT invoked via command
# substitution ("$(run_gate ...)") — that would fork a subshell, and the $? capture inside would
# never make it back to the caller. Call it as a plain statement and read the globals after.
# Since #336, run_case (which calls this) itself runs inside dispatch_case's own backgrounded
# child — a separate process per case, so these two globals are each child's own private copy,
# never shared across concurrent cases — and the verdict crosses back out to the PARENT shell only
# through the per-case result files print_ready reads (see the concurrency comment in the file
# header), never through these variables, which do not survive past the child that set them.
gate_out=""
gate_rc=0
run_gate() {
  gate_out="$(bash "$root/dev/selfcheck.sh" "$1" 2>&1)"
  gate_rc=$?
}

# fail_ids OUTPUT — the sorted, de-duplicated, space-joined set of assertion ids from OUTPUT's
# "  FAIL  <id> " lines.
fail_ids() {
  printf '%s\n' "$1" | sed -n 's/^  FAIL  \([0-9][0-9]*\.[0-9][0-9]*\) .*/\1/p' | sort -u | tr '\n' ' ' | sed 's/[[:space:]]*$//'
}

# normalize_ids STR — whitespace-collapsed, sorted, de-duplicated, space-joined id set, so an
# expected-set literal and an observed-set extraction compare equal regardless of spacing/order.
normalize_ids() {
  printf '%s\n' "$1" | tr ' ' '\n' | grep -v '^$' | sort -u | tr '\n' ' ' | sed 's/[[:space:]]*$//'
}

# ---------------------------------------------------------------------------------------------
# Perturbation functions. Each takes the copy's root directory as $1 and mutates only inside it.

p_1_1()            { printf 'if [\n' | append "$1/bin/harness-status.sh"; }
p_1_1_dev()         { printf 'if [\n' | append "$1/dev/selfcheck-tests.sh"; }
p_1_4_mapfile()    { printf 'mapfile -t x < /dev/null\n' | append "$1/bin/harness-status.sh"; }
p_1_4_comment() {
  printf '# mentions mapfile, readarray, sed -i, grep -P, readlink -f, declare -A here\n' \
    | append "$1/bin/harness-status.sh"
}
p_1_5()               { printf 'git branch -D "$stale" >/dev/null\n' | append "$1/bin/harness-status.sh"; }
p_1_5_guarded()        { printf 'git branch -D "$stale" || true\n' | append "$1/bin/harness-status.sh"; }
# p_1_8 (#362) — lengthen one label description past GitHub's 100-character limit by inserting
# characters INSIDE the quoted field (never a trailing suffix outside it), so 1.8's per-line length
# check trips on exactly that label; the padded text is prose, so no other assertion reads it.
p_1_8()               { edit "$1/bin/setup-labels.sh" 's/^create_or_update "multi-pr"        "C5DEF5" "Multi-PR issue: /create_or_update "multi-pr"        "C5DEF5" "Multi-PR issue (this description is deliberately padded well past the one-hundred-character limit): /'; }
p_1_9()                { printf 'gh issue close "$n" >/dev/null\n' | append "$1/bin/harness-status.sh"; }
p_1_9_guarded()         { printf 'gh issue close "$n" || true\n' | append "$1/bin/harness-status.sh"; }
# p_1_9_forge_* (#692) — the forge layer's spelling of the same writes: a bare "$FORGE" issue
# comment|close|label-add|label-remove at command position. The guarded control carries a '||'.
p_1_9_forge_comment()      { printf '"$FORGE" issue comment "$n" --body hi >/dev/null\n' | append "$1/bin/harness-status.sh"; }
p_1_9_forge_close()        { printf '"$FORGE" issue close "$n" >/dev/null\n' | append "$1/bin/harness-status.sh"; }
p_1_9_forge_label_add()    { printf '"$FORGE" issue label-add "$n" no-plan >/dev/null\n' | append "$1/bin/harness-status.sh"; }
p_1_9_forge_label_remove() { printf '"$FORGE" issue label-remove "$n" pr-open >/dev/null\n' | append "$1/bin/harness-status.sh"; }
p_1_9_forge_guarded()      { printf '"$FORGE" issue close "$n" || true\n' | append "$1/bin/harness-status.sh"; }
# p_1_10* (#669) — pin assertion 1.10, the top-level `export LC_ALL=C` ahead of a script's first
# bracket range or POSIX class. p_1_10 removes the export from a script that has ranges; p_1_10_late
# appends a range to a script's own set line, ahead of its export, so the export exists but comes
# too late; p_1_10_class is the POSIX-class shape in a script with no export; p_1_10_explicit_script
# is a range in the one script that spells ranges as explicit lists and so carries no export. The
# two controls are a comment naming a range and a quoted test operand holding a hyphen, neither of
# which the heuristic may flag.
p_1_10()               { drop "$1/bin/tracker-sync.sh" '^export LC_ALL=C$'; }
p_1_10_late()          { edit "$1/bin/merge-floor.sh" 's/^set -uo pipefail$/set -uo pipefail; case "${1:-}" in *[!0-9]*) : ;; esac/'; }
p_1_10_hook()          { drop "$1/hooks/claude-dir-guard.sh" '^export LC_ALL=C$'; }
p_1_10_class()         { printf 'case "$x" in *[[:space:]]*) : ;; esac\n' | append "$1/bin/harness-version.sh"; }
p_1_10_explicit_script() { printf 'case "$x" in *[!0-9]*) : ;; esac\n' | append "$1/bin/codex-scheduled-run.sh"; }
p_1_10_comment()       { printf '# example only: case "$x" in *[a-z]*) : ;; esac (comment text, not code)\n' | append "$1/bin/harness-version.sh"; }
p_1_10_test_bracket()  { printf '[ "$a" = "b-c" ] || :\n' | append "$1/bin/harness-version.sh"; }
# p_1_11* (#695) — pin assertion 1.11, no gh or glab command outside the forge backends. Each
# plants one call: in one scanned place, or in one shape. `gh extension list` uses a subcommand the
# assertion does not list, so it is caught by the command-position rule alone; the wrapper cases
# are caught by the other rule alone, one per kind of next word. The quoting cases put the call
# behind a construct the quote walk has to get through: an escaped quote, a backslash in single
# quotes, a nested parenthesis, a closed substitution, a '#' that is no comment. The controls plant
# shapes the assertion must leave alone.
# mutant:695-sc-111-line-start — a command at a line start is no longer in command position.
# mutant:695-sc-111-separators — no separator puts the next word in command position.
# mutant:695-sc-111-paren — a '(' no longer puts the next word in command position.
# mutant:695-sc-111-paren-word — any '(' counts, so a permission literal is read as a call.
# mutant:695-sc-111-reentry-paren — a dollar-paren inside double quotes stays hidden text.
# mutant:695-sc-111-reentry-backtick — a backtick inside double quotes stays hidden text.
# mutant:695-sc-111-paren-depth — a subshell's ')' closes the substitution around it.
# mutant:695-sc-111-paren-pop — a quoted dollar-paren substitution never closes.
# mutant:695-sc-111-backtick-pop — a quoted backtick substitution never closes.
# mutant:695-sc-111-subst-placeholder — a closed substitution leaves its ')' behind, which reads as a case arm.
# mutant:695-sc-111-backslash — an escaped quote ends the string.
# mutant:695-sc-111-single-backslash — a backslash escapes inside single quotes too.
# mutant:695-sc-111-comment-cut — a trailing comment is read as code.
# mutant:695-sc-111-comment-boundary — any unquoted '#' ends the line.
# mutant:695-sc-111-elsewhere — only command position is checked, so no wrapped call is seen.
# mutant:695-sc-111-next-subcommand — a wrapped call's subcommand no longer counts.
# mutant:695-sc-111-subcommand-boundary — a word that only starts with a subcommand counts as one.
# mutant:695-sc-111-next-option — a wrapped call's option no longer counts.
# mutant:695-sc-111-next-variable — a wrapped call's unquoted variable no longer counts.
# mutant:695-sc-111-next-quoted — a wrapped call's quoted argument no longer counts.
# mutant:695-sc-111-path — a path-qualified gh is not a command word.
# mutant:695-sc-111-glab — glab is not a command word.
# mutant:695-sc-111-word-end — gh needs nothing after it, so a case pattern is read as a call.
# mutant:695-sc-111-word-end-eol — gh at the end of a line is not a command word.
# mutant:695-sc-111-backend-glob — the backend exclusion also swallows bin/forge.sh.
# mutant:695-sc-111-json-mode — JSON is read as shell code, where a command value is a string.
# mutant:695-sc-111-json-unescape — a command value keeps its JSON escapes, so its strings stop hiding text.
# mutant:695-sc-111-fence — no fence is tracked, so fenced code is read as prose.
# mutant:695-sc-111-fence-indent — an indented fence is not recognised.
# mutant:695-sc-111-fence-reset — fence state carries into the next file.
# mutant:695-sc-111-heading — the comment filter also drops Markdown headings.
# mutant:695-sc-111-span — a backtick directly followed by gh is not a hit.
# mutant:695-sc-111-chained — a call chained inside a span is not a hit.
# mutant:695-sc-111-exempt-file — an exempt span text is exempt in every file, once each.
# mutant:695-sc-111-exempt-text — any one span is exempt in a file the table names.
# mutant:695-sc-111-exempt-once — an exempt span may be repeated.
# mutant:695-sc-111-scan-status — a scan that did not finish is judged by the hits it printed.
# mutant:695-sc-111-hooks-unscanned — hooks/ is left out of the scan.
# mutant:695-sc-111-exempt-required — an exempt span that is absent is a hit.
p_1_11()               { printf 'gh extension list\n' | append "$1/bin/harness-status.sh"; }
p_1_11_separator()     { printf 'true && gh extension list\n' | append "$1/bin/harness-status.sh"; }
p_1_11_semicolon()     { printf 'true; gh extension list\n' | append "$1/bin/harness-status.sh"; }
p_1_11_pipe()          { printf 'true | gh extension list\n' | append "$1/bin/harness-status.sh"; }
p_1_11_brace()         { printf '{ gh extension list; }\n' | append "$1/bin/harness-status.sh"; }
p_1_11_bang()          { printf '! gh extension list\n' | append "$1/bin/harness-status.sh"; }
p_1_11_case_arm()      { printf 'case x in x) gh extension list ;; esac\n' | append "$1/bin/harness-status.sh"; }
p_1_11_subst()         { printf 'x="$(gh extension list)"\n' | append "$1/bin/harness-status.sh"; }
p_1_11_backtick()      { printf 'x="`gh extension list`"\n' | append "$1/bin/harness-status.sh"; }
p_1_11_nested_paren()  { printf 'x="$( (true); gh extension list)"\n' | append "$1/bin/harness-status.sh"; }
p_1_11_after_subst()   { printf 'y="$(date)" z="`date`"; gh extension list\n' | append "$1/bin/harness-status.sh"; }
p_1_11_escaped_quote() { printf 'x="a\\"b"; gh extension list\n' | append "$1/bin/harness-status.sh"; }
p_1_11_single_backslash() { printf '%s\n' "x='a\\'; gh extension list" | append "$1/bin/harness-status.sh"; }
p_1_11_hash()          { printf 'n=${#x}; gh extension list\n' | append "$1/bin/harness-status.sh"; }
p_1_11_wrapper()       { printf 'bounded_run capture /dev/null gh pr view 5\n' | append "$1/bin/harness-status.sh"; }
p_1_11_wrapper_variable()      { printf 'exec gh "$@"\n' | append "$1/bin/harness-status.sh"; }
p_1_11_wrapper_bare_variable() { printf 'exec gh $args\n' | append "$1/bin/harness-status.sh"; }
p_1_11_wrapper_option()        { printf 'exec gh --version\n' | append "$1/bin/harness-status.sh"; }
p_1_11_path()          { printf '/usr/local/bin/gh extension list\n' | append "$1/bin/harness-status.sh"; }
p_1_11_glab()          { printf 'glab mr list\n' | append "$1/bin/harness-status.sh"; }
p_1_11_dispatcher()    { printf 'gh extension list\n' | append "$1/bin/forge.sh"; }
p_1_11_no_extension()  { printf '#!/usr/bin/env bash\ngh extension list\n' > "$1/bin/tool"; }
p_1_11_hook()          { printf 'gh extension list\n' | append "$1/hooks/git-c-guard.sh"; }
p_1_11_hooks_json() {
  edit "$1/hooks/hooks.json" 's#"command": "bash \\"${CLAUDE_PLUGIN_ROOT}/hooks/git-c-guard.sh\\""#"command": "gh extension list"#'
}
# A top-level "command" key no other assertion reads: its value holds the call inside an escaped
# string, which is hidden only if the value is unescaped before the quote walk.
p_1_11_hooks_json_control() {
  local f="$1/hooks/hooks.json"
  awk 'NR == 1 { print; print "  \"command\": \"echo \\\"x; gh extension list\\\"\","; next } { print }' "$f" > "$f.tmp" && mv "$f.tmp" "$f"
}
p_1_11_skill_fence()   { printf '\n```bash\ngh extension list\n```\n' | append "$1/skills/issue-implementer/references/worktree-mode.md"; }
p_1_11_skill_span()    { printf '\nThen run `gh extension list`.\n' | append "$1/skills/issue-implementer/references/worktree-mode.md"; }
p_1_11_agent_fence()   { printf '\n  ```bash\n  gh extension list\n  ```\n' | append "$1/agents/planner.md"; }
p_1_11_agent_span()    { printf '\nThen run `gh extension list`.\n' | append "$1/agents/planner.md"; }
p_1_11_span_chained()  { printf '\nThen run `git push && gh extension list`.\n' | append "$1/skills/issue-implementer/references/worktree-mode.md"; }
p_1_11_span_chained_pipe()      { printf '\nThen run `echo x | gh extension list`.\n' | append "$1/skills/issue-implementer/references/worktree-mode.md"; }
p_1_11_span_chained_semicolon() { printf '\nThen run `cd x; gh extension list`.\n' | append "$1/skills/issue-implementer/references/worktree-mode.md"; }
# The dollar-paren also trips 4.15, hence that case's two-id expected set.
p_1_11_span_chained_subst()     { printf '\nThen run `x=$(gh api user)`.\n' | append "$1/skills/issue-implementer/references/worktree-mode.md"; }
p_1_11_span_wrapped()  { printf '\nThen run `gh\nextension list` once.\n' | append "$1/skills/issue-implementer/references/worktree-mode.md"; }
p_1_11_span_heading()  { printf '\n## Run `gh extension list`\n' | append "$1/skills/issue-implementer/references/worktree-mode.md"; }
p_1_11_exempt_twice()     { printf '\nThe canary is `gh --version`.\n' | append "$1/agents/planner.md"; }
p_1_11_exempt_elsewhere() { printf '\nThe canary is `gh --version`.\n' | append "$1/skills/issue-implementer/references/worktree-mode.md"; }
p_1_11_exempt_reworded()  { edit "$1/skills/project-kickoff/references/dependencies.md" 's/--add-blocked-by <m>/--add-blokced-by <m>/'; }
p_1_11_exempt_absent()    { edit "$1/agents/planner.md" 's/`gh --version`/the version canary/'; }
# An unreadable file makes awk exit non-zero. Root reads it anyway, so run this suite unprivileged.
p_1_11_scan_failed()   { printf 'x\n' > "$1/bin/tool"; chmod 000 "$1/bin/tool"; }
p_1_11_shell_control() {
  append "$1/bin/harness-status.sh" <<'EOF'
command -v gh >/dev/null 2>&1 || :
for tool in jq gh git; do :; done
echo "run gh pr view; gh auth login" >&2
printf 'run: gh pr view\n'
for t in "$(date)" gh jq; do :; done
allow="Bash(gh pr merge:*)"
case "$allow" in
  gh|glab) : ;;
esac
true # then run gh pr view
cat <<'USAGE'
  Bash(gh pr view:*)
  see the gh repository page
USAGE
EOF
}
p_1_11_markdown_control() {
  append "$1/skills/issue-implementer/references/worktree-mode.md" <<'EOF'

Use the `gh` CLI. The deny is `Bash(gh pr merge:*)`. Run gh pr view by hand only if told.

```bash
true # then run gh pr view
```
EOF
}
# An unclosed fence in one file, then an unformatted line in a later one: find walks agents/ before
# skills/, so a fence state carried across files would read that prose line as fenced code.
p_1_11_fence_reset() {
  printf '\n  ```text\n' | append "$1/agents/planner.md"
  printf '\ngh extension list\n' | append "$1/skills/issue-implementer/references/worktree-mode.md"
}
p_1_1_hooks()          { printf 'if [\n' | append "$1/hooks/git-c-guard.sh"; }
p_1_6()                { printf 'eval "$x"\n' | append "$1/hooks/git-c-guard.sh"; }
p_1_6_comment() {
  printf '# mentions eval here only, in a comment\n' | append "$1/hooks/git-c-guard.sh"
}
# p_1_6_prefix_words_subst/p_1_6_prefix_words_tail (#403 amendment A1) -- pin how narrow 1.6's new
# PREFIX_WORDS exemption is: a command substitution inside the quotes, and a same-line tail after
# the closing quote, are each still flagged, because the exempt shape
# (^PREFIX_WORDS="[^"$`]*"$) excludes '$'/backtick from the character class and anchors the line's
# own end at the closing quote.
p_1_6_prefix_words_subst() {
  printf 'PREFIX_WORDS="$(eval x)"\n' | append "$1/hooks/git-c-guard.sh"
}
p_1_6_prefix_words_tail() {
  printf 'PREFIX_WORDS="a"; eval "$x"\n' | append "$1/hooks/git-c-guard.sh"
}
# p_1_7/p_1_7_dev inject a live printf writer piped into grep's quiet mode (#255's banned shape)
# into a throwaway target file. The injected text is built from a format string whose OWN literal source
# (right here, in this file) never carries the pipe character immediately next to the word
# "grep" — "grep" is substituted in at runtime via %s — so this perturbation function's own
# source line stays clean of the very shape 1.7 forbids, and running assertion 1.7 against THIS
# checkout (not just the perturbed copy) never self-flags this file.
p_1_7()     { printf 'printf "%%s" "$x" | %s -qF -- "y"\n' grep | append "$1/bin/harness-status.sh"; }
# p_1_7_dev is not a twin of p_1_7: it is the only case that proves 1.7's loop scans the dev/*.sh
# glob too, not just bin/*.sh — 1.4 deliberately does NOT scan dev/*.sh (its own comment says why),
# so this is the novel half of 1.7's coverage versus 1.4/1.5/1.6's bin/hooks-only scope.
p_1_7_dev() { printf 'printf "%%s" "$x" | %s -qF -- "y"\n' grep | append "$1/dev/selfcheck-tests.sh"; }
# p_1_7_comment — same obfuscation trick, so the CONTROL fixture's injected comment line (which
# must contain the literal banned shape, for 1.4/1.6-comment's same reason) doesn't make this
# perturbation function's own source line trip 1.7 either.
p_1_7_comment() {
  printf '# example only: "$x" %s grep -q "y" (comment text, not real code)\n' '|' \
    | append "$1/bin/harness-status.sh"
}
p_2_1() {
  # PREPEND the stray '{' (not append): jq streams top-level values, so appending garbage
  # after an already-complete, valid document still lets '.plugins[0].name' resolve from that
  # first value — only corrupting the document before/around the value being read actually
  # blanks the jq read, which is what forces 2.3 to fail alongside 2.1 (see the case's comment
  # in the table below; this was checked with a throwaway jq probe, not assumed).
  local f="$1/.claude-plugin/marketplace.json"
  { printf '{\n'; cat "$f"; } > "$f.tmp" && mv "$f.tmp" "$f"
}
p_2_1_hooks() {
  # Same "prepend a stray '{'" idiom as p_2_1, applied to hooks/hooks.json — trips 2.1 (invalid
  # JSON) and, since 2.7 also jq-parses this same file, 2.7 alongside it.
  local f="$1/hooks/hooks.json"
  { printf '{\n'; cat "$f"; } > "$f.tmp" && mv "$f.tmp" "$f"
}
p_2_4_missing_grant() { drop "$1/templates/repo-settings.json" '"Bash\(harness-status\.sh:\*\)"'; }
p_2_4_orphan_grant() {
  local f="$1/templates/repo-settings.json"
  awk '{print} /"Bash\(harness-status\.sh:\*\)",/ && !done {print "      \"Bash(nonexistent.sh:*)\","; done=1}' "$f" > "$f.tmp" && mv "$f.tmp" "$f"
}
p_2_4_verb_grants_dropped() { drop "$1/templates/repo-settings.json" '"Bash\(forge\.sh '; }
p_2_4_blanket_with_verbs() {
  local f="$1/templates/repo-settings.json"
  awk '{print} /"Bash\(harness-status\.sh:\*\)",/ && !done {print "      \"Bash(forge.sh:*)\","; done=1}' "$f" > "$f.tmp" && mv "$f.tmp" "$f"
}
p_2_4_backend_grant() {
  local f="$1/templates/repo-settings.json"
  awk '{print} /"Bash\(harness-status\.sh:\*\)",/ && !done {print "      \"Bash(forge-github.sh:*)\","; done=1}' "$f" > "$f.tmp" && mv "$f.tmp" "$f"
}
p_2_4_verb_orphan() {
  local f="$1/templates/repo-settings.json"
  awk '{print} /"Bash\(harness-status\.sh:\*\)",/ && !done {print "      \"Bash(nonexistent.sh issue list:*)\","; done=1}' "$f" > "$f.tmp" && mv "$f.tmp" "$f"
}
# A script whose name only resembles a backend (no hyphen after "forge") is not exempt from the
# grant requirement: a widening of the exemption glob to forge*.sh would let it through.
p_2_4_backend_exemption_narrow() {
  printf '#!/usr/bin/env bash\nset -eu\n' > "$1/bin/forgery.sh"
  chmod +x "$1/bin/forgery.sh"
}
p_2_5_missing_bare()  { drop "$1/templates/repo-settings.json" '"Bash\(git commit:\*\)"'; }
p_2_5_c_allow_returns() {
  # Re-insert one of the nine legacy -C allow entries #150 deleted — 2.5's clause (c) pin.
  local f="$1/templates/repo-settings.json"
  awk '{print} /"Bash\(git reset --soft:\*\)",/ && !done {print "      \"Bash(git -C * status *)\","; done=1}' "$f" > "$f.tmp" && mv "$f.tmp" "$f"
}
p_2_5_extraction() { edit "$1/hooks/git-c-guard.sh" 's/GIT_C_SUBCOMMANDS/GIT_C_SUBCOMMAND_LIST/g'; }
p_2_7_missing_script() {
  # Repoint hooks.json's command at a nonexistent file — deliberately NOT deleting
  # hooks/git-c-guard.sh itself, which would also trip 1.1/1.2/2.5 and widen the expected set
  # beyond {2.7}.
  edit "$1/hooks/hooks.json" 's#git-c-guard\.sh#nonexistent.sh#'
}
p_2_7_if_value()   { edit "$1/hooks/hooks.json" 's/Bash(git -C \*)/Bash(git *)/'; }
p_2_7_if_missing() { edit "$1/hooks/hooks.json" 's/"if":/"iff":/'; }
# p_2_7_boundary_if_added (#235) — add an "if" key to the SECOND (agent-boundary.sh) handler
# only, located by the literal substring "agent-boundary.sh" (present nowhere else in
# hooks/hooks.json), so the git-c-guard.sh handler's own "if" stays untouched. Reworked 2.7's
# basename-keyed table expects "-none-" for agent-boundary.sh (the if field is permission-rule
# syntax over tool input and cannot see agent_type — see the hook's own header), so any if value
# here trips clause (c).
p_2_7_boundary_if_added() {
  local f="$1/hooks/hooks.json"
  awk '{print} /"command":.*agent-boundary\.sh/ && !done {print "            \"if\": \"Bash(git *)\","; done=1}' "$f" > "$f.tmp" && mv "$f.tmp" "$f"
}
# p_2_7_boundary_missing_script (#235) — repoint the SECOND handler's command at a nonexistent
# file, the mirror of p_2_7_missing_script (which targets the FIRST/git-c-guard.sh handler) —
# "agent-boundary.sh" is unique to that one handler's command string.
p_2_7_boundary_missing_script() { edit "$1/hooks/hooks.json" 's#agent-boundary\.sh#nonexistent-boundary.sh#'; }
# p_2_7_matcher (#235) — change ONLY the SECOND '"matcher": "Bash"' occurrence (an awk counter,
# not a blanket sed, since the plain string "Bash" also now appears inside hooks.json's
# .description prose) to "Write", tripping reworked 2.7's new every-entry matcher clause (a)
# without touching the first entry's matcher or any command/if text.
p_2_7_matcher() {
  local f="$1/hooks/hooks.json"
  awk '{ if ($0 ~ /"matcher": "Bash"/) { n++; if (n == 2) sub(/"Bash"/, "\"Write\"") } print }' "$f" > "$f.tmp" && mv "$f.tmp" "$f"
}
# p_2_7_orphan_hook_script (#235) — add a NEW hooks/*.sh file that hooks.json never registers.
# Deliberately shaped to still pass 1.1 (bash -n), 1.2 (shebang + 'set -' line), 1.4 (no
# GNU-only construct), and 1.6 (no eval), so its expected failing set is exactly {2.7} — reworked
# 2.7's new hooks/*.sh-to-registration reverse-bijection clause (d) is the only assertion an
# unregistered-but-otherwise-conforming hook script can trip.
p_2_7_orphan_hook_script() {
  local f="$1/hooks/orphan-hook.sh"
  {
    printf '#!/usr/bin/env bash\n'
    printf 'set -uo pipefail\n'
    printf 'exit 0\n'
  } > "$f"
  chmod +x "$f"
}
# p_4_39_* (#235) — perturbations named directly in the approved plan (LESSON 2026-09-04b:
# characters changed inside the identifier, never a suffix appended): AGENT_TYPES_IMPLEMENTOR,
# verifer, trail-blazer-flo:implementer.
p_4_39_extraction() { edit "$1/hooks/agent-boundary.sh" 's/AGENT_TYPES_IMPLEMENTER/AGENT_TYPES_IMPLEMENTOR/g'; }
p_4_39_unknown_agent() { edit "$1/hooks/agent-boundary.sh" 's/^AGENT_TYPES_VERIFIER="verifier trail-blazer-flow:verifier"$/AGENT_TYPES_VERIFIER="verifer trail-blazer-flow:verifier"/'; }
p_4_39_namespace() { edit "$1/hooks/agent-boundary.sh" 's/trail-blazer-flow:implementer/trail-blazer-flo:implementer/'; }
p_4_39_missing_spelling() { edit "$1/hooks/agent-boundary.sh" 's/^AGENT_TYPES_IMPLEMENTER="implementer trail-blazer-flow:implementer"$/AGENT_TYPES_IMPLEMENTER="implementer"/'; }
# p_4_39_planner_unknown (#407) — 4.39's extension to hooks/planner-guard.sh's own
# AGENT_TYPES_PLANNER: typo the bare spelling to "planer" (characters changed inside the token, not
# a suffix appended, LESSON 2026-09-04b), naming an agents/*.md file that doesn't exist.
p_4_39_planner_unknown() { edit "$1/hooks/planner-guard.sh" 's/^AGENT_TYPES_PLANNER="planner trail-blazer-flow:planner"$/AGENT_TYPES_PLANNER="planer trail-blazer-flow:planner"/'; }
# p_2_7_pushguard_if_added / p_2_7_pushguard_missing_script (#260) — the same two templates as
# p_2_7_boundary_if_added/p_2_7_boundary_missing_script above, retargeted at the THIRD
# (push-guard.sh) handler, located by the literal substring "push-guard.sh" (present nowhere else
# in hooks/hooks.json, same as "agent-boundary.sh" is unique to the second handler).
p_2_7_pushguard_if_added() {
  local f="$1/hooks/hooks.json"
  awk '{print} /"command":.*push-guard\.sh/ && !done {print "            \"if\": \"Bash(git push:*)\","; done=1}' "$f" > "$f.tmp" && mv "$f.tmp" "$f"
}
p_2_7_pushguard_missing_script() { edit "$1/hooks/hooks.json" 's#push-guard\.sh#nonexistent-push.sh#'; }
# p_4_40_* (#260) — rename characters INSIDE the identifier/value, never append a suffix (LESSON
# 2026-09-04b).
p_4_40_extraction() { edit "$1/hooks/push-guard.sh" 's/PUSH_DEFAULT_BRANCH_FALLBACK/PUSH_DEFAULT_BRANCH_FALBACK/g'; }
# p_4_40_template_branch rewrites BOTH the bare deny entry and its -C mirror (characters changed
# inside the branch name, not a suffix) so assertion 2.6's bare<->-C mirror bijection stays green
# (both sides still agree with each other, just on "trunk" instead of "main") and only 4.40's
# JSON<->script agreement — "trunk" is not a member of push-guard.sh's own
# PUSH_DEFAULT_BRANCH_FALLBACK — trips.
p_4_40_template_branch() {
  edit "$1/templates/repo-settings.json" 's/"Bash(git push origin main:\*)"/"Bash(git push origin trunk:*)"/'
  edit "$1/templates/repo-settings.json" 's/"Bash(git -C \* push origin main\*)"/"Bash(git -C * push origin trunk*)"/'
}
p_4_40_prefix_words() { edit "$1/hooks/push-guard.sh" 's/stdbuf/stdbf/'; }
# p_4_41_* (#275/#281) — rename characters INSIDE the identifier/value, never append a suffix
# (LESSON 2026-09-04b).
p_4_41_drift()      { edit "$1/bin/find-implementation-work.sh" 's/startswith/beginswith/g'; }
p_4_41_extraction() { edit "$1/bin/find-planning-work.sh" 's/\$planC/\$plnC/g'; }
# p_4_42_* (#269) — rename characters INSIDE the identifier/value, never append a suffix (LESSON
# 2026-09-04b). p_4_42_extraction renames PATH_ERE to PATH_RE at BOTH its declaration and its one
# use site in hooks/git-c-guard.sh, so that script keeps working (validate_segment's grep still
# references a real variable) while the gate's anchored extraction of the literal "PATH_ERE="
# prefix comes back empty. p_4_42_drift alters one character inside hooks/push-guard.sh's OWN
# PATH_ERE value (the digit class, not the identifier) — verified below to occur exactly once in
# that file (the header prose spells this shape "-wt-<n>", never the bracket form).
p_4_42_extraction() { edit "$1/hooks/git-c-guard.sh" 's/PATH_ERE/PATH_RE/g'; }
p_4_42_drift()      { edit "$1/hooks/push-guard.sh" 's/-wt-\[0-9\]/-wt-[0-8]/'; }
# p_4_44 (#308) — append a line applying no-auto-approve via --label to bin/harness-status.sh, so
# assertion 4.44 clause (a)'s ERE scan finds a match in bin/*.sh. The line is a bare gh command, so
# 1.11 flags it too.
p_4_44() { printf 'gh issue create --title x --label no-auto-approve\n' | append "$1/bin/harness-status.sh"; }
# p_4_44_label_add / p_4_49_label_remove / p_4_50_label_add (#694) — the same labels named by the
# forge layer's label verbs, appended to a skill reference (unbudgeted, and outside 1.9's scan).
p_4_44_label_add()    { printf 'forge.sh issue label-add 1 no-auto-approve\n' | append "$1/skills/issue-implementer/references/worktree-mode.md"; }
p_4_49_label_remove() { printf 'forge.sh issue label-remove <number> harness-stop\n' | append "$1/skills/issue-implementer/references/worktree-mode.md"; }
p_4_50_label_add()    { printf 'forge.sh issue label-add "$n" triaged-held\n' | append "$1/skills/issue-implementer/references/worktree-mode.md"; }
# p_2_7_cdg_matcher / p_2_7_plg_matcher (#327; retargeted #407) — since #407's Bash apply_patch-
# shim amendment widened claude-dir-guard.sh's own matcher to the SAME string planner-guard.sh's
# fifth handler carries, '"matcher": "Bash|Edit|Write|apply_patch"' now appears TWICE in
# hooks/hooks.json (the FOURTH handler, claude-dir-guard.sh, then the FIFTH, planner-guard.sh) —
# the description prose spells the bare string "Bash|Edit|Write|apply_patch" too, but never inside
# a quoted "matcher": key, so it does not add a third occurrence. An awk counter (the same idiom
# p_2_7_matcher above already uses for "matcher": "Bash", which repeats three times) targets the
# FIRST occurrence (claude-dir-guard.sh) or the SECOND (planner-guard.sh) specifically, flipping
# only that one handler's matcher to "Bash" and tripping reworked 2.7's basename-keyed matcher
# table's clause (a) for exactly that basename, without touching the other handler's matcher/if/
# command text.
p_2_7_cdg_matcher() {
  local f="$1/hooks/hooks.json"
  awk '{ if ($0 ~ /"matcher": "Bash\|Edit\|Write\|apply_patch"/) { n++; if (n == 1) sub(/"Bash\|Edit\|Write\|apply_patch"/, "\"Bash\"") } print }' "$f" > "$f.tmp" && mv "$f.tmp" "$f"
}
p_2_7_plg_matcher() {
  local f="$1/hooks/hooks.json"
  awk '{ if ($0 ~ /"matcher": "Bash\|Edit\|Write\|apply_patch"/) { n++; if (n == 2) sub(/"Bash\|Edit\|Write\|apply_patch"/, "\"Bash\"") } print }' "$f" > "$f.tmp" && mv "$f.tmp" "$f"
}
# p_4_45_* (#327) — rename characters INSIDE the identifier/value, never append a suffix (LESSON
# 2026-09-04b). p_4_45_drift alters hooks/claude-dir-guard.sh's own AGENT_TYPES_VERIFIER value
# (characters changed inside the namespaced token, not a suffix) so it no longer agrees with
# hooks/agent-boundary.sh's; p_4_45_extraction renames hooks/claude-dir-guard.sh's
# AGENT_TYPES_IMPLEMENTER identifier throughout so the gate's anchored extraction comes back empty.
p_4_45_drift() { edit "$1/hooks/claude-dir-guard.sh" 's/AGENT_TYPES_VERIFIER="verifier trail-blazer-flow:verifier"/AGENT_TYPES_VERIFIER="verifier trail-blazer-flow:verifer"/'; }
p_4_45_extraction() { edit "$1/hooks/claude-dir-guard.sh" 's/AGENT_TYPES_IMPLEMENTER/AGENT_TYPES_IMPLEMENTOR/g'; }
# p_4_46_* (#321) — rename characters INSIDE the identifier/value, never append a suffix (LESSON
# 2026-09-04b). p_4_46_extraction renames HARNESS_RECORD_MARKERS to HARNESS_RECORD_MARKS
# throughout bin/find-planning-work.sh (both the declaration and its one --arg use site), so that
# script keeps working (the jq --arg still references a real variable) while the gate's anchored
# extraction of the literal "HARNESS_RECORD_MARKERS=" prefix comes back empty. p_4_46_drift alters
# one character inside bin/find-implementation-work.sh's OWN HARNESS_RECORD_MARKERS block (the
# $VERDICT_MARKER reference on the block's second line, anchored to the WHOLE line so the
# standalone VERDICT_MARKER="..." declaration and the --arg v "$VERDICT_MARKER" use site elsewhere
# in the file are untouched) so the two scripts' blocks disagree while bash -n stays clean.
p_4_46_extraction() { edit "$1/bin/find-planning-work.sh" 's/HARNESS_RECORD_MARKERS/HARNESS_RECORD_MARKS/g'; }
p_4_46_drift()      { edit "$1/bin/find-implementation-work.sh" 's/^\$VERDICT_MARKER$/\$VERDICT_MARKR/'; }
# p_4_47 (#334) — rename characters INSIDE the token, never append a suffix (LESSON 2026-09-04b):
# alters bin/cleanup-after-merge.sh's own harness-orphan-notice marker literal so it no longer
# agrees with README.md's copy of the same prefix.
p_4_47() { edit "$1/bin/cleanup-after-merge.sh" 's/harness-orphan-notice/harness-orphannotice/g'; }
# p_4_48_* (#309) — four clauses, four perturbations, characters changed INSIDE the token, never a
# suffix (LESSON 2026-09-04b). p_4_48_disagree alters bin/harness-status.sh's OWN ESCALATION_LABEL
# value (a two-letter swap inside the token) so it no longer agrees with the other two scripts'
# byte-identical declarations (clause a). p_4_48_not_created renames the label INSIDE
# bin/setup-labels.sh's create_or_update call only (its OWN value, not the ESCALATION_LABEL
# declarations elsewhere), so the value the three scripts agree on is no longer among the labels
# setup-labels.sh actually creates (clause b) — measured to ALSO trip 4.6's pre-existing label
# bijection, since the same edit removes the doctor-required "needs-human" label from what
# setup-labels.sh creates. p_4_48_missing_token deletes the ` --without-label "$ESCALATION_LABEL"`
# token from exactly ONE of the forge intent lines in bin/find-planning-work.sh — a whole-line
# anchored match on the needs_initial_plan query's FIRST (non-retry, two-space-indented)
# occurrence only, which distinguishes it from the byte-identical four-space-indented retry
# duplicate immediately below it — tripping clause (c)'s per-script count-agreement check without
# needing every line to lose it. p_4_48_missing_token_masked (#309 kickback K1) applies the
# identical missing-token edit and then appends one comment line carrying the token
# (`--without-label "$ESCALATION_LABEL"`) to the end of the SAME file: clause (c) counts the token
# within the extracted query lines only, never the whole file, so the appended comment's own
# occurrence cannot stand in for the one deleted from the real line; this case pins that the
# extraction still fails it, identically to p_4_48_missing_token's own message.
# p_4_48_missing_impl_token is the same edit on bin/find-implementation-work.sh's first
# (four-space-indented) forge intent line, the ready query. p_4_48_missing_search_token is the
# --search kind of the check: no discovery script builds its own search string any more, so it
# appends a `--search "` line lacking ` -label:$ESCALATION_LABEL` to bin/find-implementation-work.sh,
# which clause (c) must count and fail. p_4_48_forge_extraction misspells `--state` in
# bin/find-planning-work.sh's intent lines so the script yields no query line of either kind:
# without the per-script floor the other script's intent lines alone would let the check pass.
# p_4_48_no_skill_mention replaces every occurrence of "needs-human" in
# skills/issue-implementer/SKILL.md with a near-miss spelling, so the literal value no longer
# appears anywhere in the one instruction surface clause (d) checks.
p_4_48_disagree()      { edit "$1/bin/harness-status.sh" 's/^ESCALATION_LABEL="needs-human"$/ESCALATION_LABEL="needs-huamn"/'; }
p_4_48_not_created()   { edit "$1/bin/setup-labels.sh" 's/create_or_update "needs-human"/create_or_update "needs-huamn"/'; }
p_4_48_missing_token() { edit "$1/bin/find-planning-work.sh" 's/^  --state open --without-label plan-proposed --without-label plan-approved --without-label no-plan --without-label "\$ESCALATION_LABEL" \\$/  --state open --without-label plan-proposed --without-label plan-approved --without-label no-plan \\/'; }
p_4_48_missing_token_masked() {
  edit "$1/bin/find-planning-work.sh" 's/^  --state open --without-label plan-proposed --without-label plan-approved --without-label no-plan --without-label "\$ESCALATION_LABEL" \\$/  --state open --without-label plan-proposed --without-label plan-approved --without-label no-plan \\/'
  printf '%s\n' '# every query passes --without-label "$ESCALATION_LABEL"' | append "$1/bin/find-planning-work.sh"
}
p_4_48_missing_impl_token() { edit "$1/bin/find-implementation-work.sh" 's/^    --state open --label plan-approved --without-label pr-open --without-label impl-blocked --without-label "\$ESCALATION_LABEL" \\$/    --state open --label plan-approved --without-label pr-open --without-label impl-blocked \\/'; }
p_4_48_missing_search_token() { printf '    --search "is:open is:issue label:plan-approved -label:pr-open" \\\n' | append "$1/bin/find-implementation-work.sh"; }
p_4_48_forge_extraction() { edit "$1/bin/find-planning-work.sh" 's/--state open/--sate open/g'; }
p_4_48_no_skill_mention() { edit "$1/skills/issue-implementer/SKILL.md" 's/needs-human/needs-huamn/g'; }
# p_4_49_* (#310) — rename/alter characters INSIDE the identifier/value, never append a suffix
# (LESSON 2026-09-04b). p_4_49_drift alters bin/harness-stop.sh's OWN STOP_LABEL value
# (characters changed inside the token, not a suffix) so it is no longer among the labels
# bin/setup-labels.sh creates (clause a's membership half). p_4_49_extraction renames the
# STOP_LABEL identifier throughout bin/harness-stop.sh so the gate's anchored extraction of the
# literal "STOP_LABEL=" prefix comes back empty (clause a's extraction half). p_4_49_applied
# appends a line applying the stop label via --add-label to bin/harness-status.sh, so clause (b)'s
# ERE scan finds a match in bin/*.sh. That same bare 'gh issue edit ...' line also trips assertion
# 1.9 (the unguarded-write scan) and 1.11 (the call scan), so the 4.49-applied case row expects all
# three.
p_4_49_drift()      { edit "$1/bin/harness-stop.sh" 's/^STOP_LABEL="harness-stop"$/STOP_LABEL="harness-stpo"/'; }
p_4_49_extraction() { edit "$1/bin/harness-stop.sh" 's/STOP_LABEL/STOP_LBEL/g'; }
p_4_49_applied()    { printf 'gh issue edit 1 --add-label harness-stop\n' | append "$1/bin/harness-status.sh"; }
# p_4_50_* (#346) — rename/alter characters INSIDE the identifier/value, never append a suffix
# (LESSON 2026-09-04b), the 4.49 idiom reused. p_4_50_extraction renames the TRIAGED_HELD_LABEL
# identifier throughout bin/harness-status.sh (both the declaration and its list_followups() use
# site) so the gate's anchored extraction of the literal "TRIAGED_HELD_LABEL=" prefix comes back
# empty (clause a). p_4_50_drift alters bin/harness-status.sh's own TRIAGED_HELD_LABEL value
# (characters changed inside the token, not a suffix) so it is no longer among the labels
# bin/setup-labels.sh creates (clause b). p_4_50_missing_token deletes the
# ' --without-label "$TRIAGED_HELD_LABEL"' token from list_followups()'s own forge intent line,
# leaving it the only '--label no-plan' line lacking the token (clause c, forge kind).
# p_4_50_missing_search_token is the --search kind of clause (c): it appends a `--search "` line
# naming 'is:issue label:no-plan' without the token to bin/harness-status.sh. p_4_50_applied appends a line
# applying the triaged-held label via --add-label to bin/harness-status.sh, so clause (d)'s ERE
# scan finds a match in bin/*.sh. That same bare 'gh issue edit ...' line also trips assertions 1.9
# and 1.11, so the 4.50-applied case row expects all three.
p_4_50_extraction()     { edit "$1/bin/harness-status.sh" 's/TRIAGED_HELD_LABEL/TRIAGED_HELD_LBEL/g'; }
p_4_50_drift()          { edit "$1/bin/harness-status.sh" 's/^TRIAGED_HELD_LABEL="triaged-held"$/TRIAGED_HELD_LABEL="triaged-hled"/'; }
p_4_50_missing_token()  { edit "$1/bin/harness-status.sh" 's/^    --state open --label no-plan --without-label "\$TRIAGED_HELD_LABEL" \\$/    --state open --label no-plan \\/'; }
p_4_50_missing_search_token() { printf '    --search "is:open is:issue label:no-plan" \\\n' | append "$1/bin/harness-status.sh"; }
p_4_50_applied()        { printf 'gh issue edit 1 --add-label triaged-held\n' | append "$1/bin/harness-status.sh"; }
# p_4_51_* (#353) — rename/alter characters INSIDE the identifier/value, never append a suffix
# (LESSON 2026-09-04b). Both mutate bin/harness-status.sh (the extraction source for both of
# 4.51's clauses), never bin/harness-stop.sh (the fixed-string check target). p_4_51_extraction
# renames the STOP_ROUTE_PREFIX identifier throughout bin/harness-status.sh (both the declaration
# and its jq --arg use site), so the gate's anchored extraction of the literal
# "STOP_ROUTE_PREFIX=" prefix comes back empty (clause a). p_4_51_drift alters
# bin/harness-status.sh's own STOP_STATE_UNKNOWN value (characters removed inside the token, not a
# suffix) so the STOP_STATE_PREFIX+STOP_STATE_UNKNOWN concatenation ("stop=unkown") no longer
# appears as a fixed string in bin/harness-stop.sh, whose own literal is "stop=unknown" (clause b).
p_4_51_extraction() { edit "$1/bin/harness-status.sh" 's/STOP_ROUTE_PREFIX/STOP_ROUTE_PREFX/g'; }
p_4_51_drift()      { edit "$1/bin/harness-status.sh" 's/^STOP_STATE_UNKNOWN="unknown"$/STOP_STATE_UNKNOWN="unkown"/'; }
# p_4_52_* (#359) — the mutant:<name> comment token <-> dev/mutants/*.json registry record
# cross-check. p_4_52_token_without_record appends a comment line naming a ghost mutant (the
# literal token text lives in the function body below, not in this paragraph, so this explanatory
# comment itself never becomes a stray citation) to dev/planning-tests.sh: a comment-side token
# with no registry record naming it. p_4_52_record_without_token adds a new, otherwise well-formed
# record named "ghost-record" (suite dev/planning-tests.sh) to dev/mutants/planning-tests.json via
# jq into a temp file, then `cat` back over the original (no `sed -i`, the repo's own
# convention) — a registry-side record with no citing comment. p_4_52_noncomment_token is the
# non-vacuity control: it appends a plain variable assignment (never a comment — the line does not
# start with '#') that happens to contain the same ghost-mutant token text, proving assertion
# 4.52's extraction is comment-line-scoped rather than a whole-file grep.
p_4_52_token_without_record() {
  printf '# mutant:ghost — a comment token with no registry record\n' | append "$1/dev/planning-tests.sh"
}
p_4_52_record_without_token() {
  local f="$1/dev/mutants/planning-tests.json"
  jq '.mutants += [{"name":"ghost-record","target":"bin/harness-status.sh","suite":"dev/planning-tests.sh","filter":"status-","edits":[{"from":"LIMIT=100","to":"LIMIT=100 "}],"expect_fail":["status-own-queries-healthy"]}]' "$f" > "$f.tmp"
  cat "$f.tmp" > "$f"
  rm -f "$f.tmp"
}
p_4_52_noncomment_token() {
  printf 'x="mutant:ghost — not a comment, never extracted"\n' | append "$1/dev/planning-tests.sh"
}
# p_4_53_* (#340, absorbs #341) — the GUARDED_TOOLS="..." <-> agents/*.md tools: cross-check.
# p_4_53_unguarded_tool appends MultiEdit to agents/implementer.md's tools: line (characters
# appended after the existing comma-separated list, not altered inside it) without touching
# GUARDED_TOOLS — clause (b): a tool on a role's tools: line that is neither guarded nor exempt.
# p_4_53_stale_guard appends NotebookEdit to hooks/claude-dir-guard.sh's own GUARDED_TOOLS value
# without either role ever gaining that tool — clause (a): a GUARDED_TOOLS member on neither role's
# tools: line. p_4_53_extraction renames the GUARDED_TOOLS identifier itself throughout
# hooks/claude-dir-guard.sh so the gate's anchored extraction comes back empty — clause (c).
p_4_53_unguarded_tool() { edit "$1/agents/implementer.md" 's/^tools: Read, Write, Edit, Grep, Glob, Bash$/tools: Read, Write, Edit, Grep, Glob, Bash, MultiEdit/'; }
p_4_53_stale_guard()    { edit "$1/hooks/claude-dir-guard.sh" 's/^GUARDED_TOOLS="Edit Write"$/GUARDED_TOOLS="Edit Write NotebookEdit"/'; }
p_4_53_extraction()     { edit "$1/hooks/claude-dir-guard.sh" 's/GUARDED_TOOLS/GUARDED_TOLS/g'; }

# p_4_54_* (#486) — nobody reads the informational `building` label. p_4_54_not_created changes
# characters inside the label name on bin/setup-labels.sh's create_or_update line (not a suffix),
# so the label is no longer created: 4.54 clause (a) and, because the doctor loop still names it,
# 4.6. p_4_54_search_reader appends a `label:building` search qualifier, in a gh command (so 1.11
# flags it too), to bin/harness-status.sh.
# p_4_54_filter_reader_skill appends a `--label building` list filter to the unbudgeted
# worktree-mode.md (so 4.14 stays quiet). p_4_54_quoted_literal appends a quoted "building" to
# bin/harness-status.sh (a jq/shell test of the name). p_4_54_sweep_reworded respells the
# sanctioned sweep line's filter as -l (not a clause (b) shape), so only clause (d)'s whole-line
# count of zero catches the dead exemption. p_4_54_sweep_duplicated appends a second byte-equal
# copy of the sanctioned line to SKILL.md: clause (b) exempts both, so only (d)'s exactly-once
# count catches it. p_4_54_reader_in_sweep_file appends a non-sanctioned --label reader to SKILL.md
# itself (the exemption is the whole line, not the file), and p_4_54_sanctioned_elsewhere appends
# the sanctioned literal to worktree-mode.md (the exemption is that file only).
# p_4_54_setter_control appends the setter shapes, which no clause may flag.
# mutant:486-sc-454-exempt-anyline — dropping 4.54's whole-line equality exempts every hit in
# SKILL.md; killed by 4.54-reader-in-sweep-file.
# mutant:486-sc-454-exempt-anyfile — dropping 4.54's file check exempts the sanctioned line in any
# scanned file; killed by 4.54-sanctioned-elsewhere.
# mutant:486-sc-454-count-atleast — relaxing clause (d) to at-least-once lets a second copy of the
# sanctioned line through; killed by 4.54-sweep-duplicated.
# mutant:486-sc-454-count-off — deleting clause (d); killed by 4.54-sweep-duplicated and
# 4.54-sweep-reworded.
p_4_54_not_created()           { edit "$1/bin/setup-labels.sh" 's/^create_or_update "building"/create_or_update "biulding"/'; }
p_4_54_search_reader()         { printf 'gh issue list --search "is:open label:building" --json number\n' | append "$1/bin/harness-status.sh"; }
p_4_54_filter_reader_skill()   { printf 'gh issue list --label building --json number\n' | append "$1/skills/issue-implementer/references/worktree-mode.md"; }
p_4_54_quoted_literal()        { printf 'x="building"\n' | append "$1/bin/harness-status.sh"; }
p_4_54_sweep_reworded()        { edit "$1/skills/issue-implementer/SKILL.md" 's/--label building --limit 100/-l building --limit 100/'; }
p_4_54_sweep_duplicated()      { printf '%s\n' "forge.sh issue list --direct --state open --label building --limit 100 --json number --jq '.[].number'" | append "$1/skills/issue-implementer/SKILL.md"; }
p_4_54_reader_in_sweep_file()  { printf 'gh issue list --label building --json number\n' | append "$1/skills/issue-implementer/SKILL.md"; }
p_4_54_sanctioned_elsewhere()  { printf '%s\n' "forge.sh issue list --direct --state open --label building --limit 100 --json number --jq '.[].number'" | append "$1/skills/issue-implementer/references/worktree-mode.md"; }
p_4_54_setter_control()        { printf 'gh issue edit 1 --remove-label building\nforge.sh issue label-add 1 building\nforge.sh issue label-remove 1 building\n' | append "$1/skills/issue-implementer/references/worktree-mode.md"; }
p_2_6()               { drop "$1/templates/repo-settings.json" '"Bash\(git -C \* clean\*\)"'; }
p_3_4()               { edit "$1/agents/planner.md" 's/retries=<k>/retries=<kk>/'; }
p_4_2_empty_desc() {
  local f="$1/skills/project-kickoff/SKILL.md"
  awk '
    /^description: >$/ { print; skip=1; next }
    skip && /^---$/ { skip=0; print; next }
    skip { next }
    { print }
  ' "$f" > "$f.tmp" && mv "$f.tmp" "$f"
}
p_4_6()               { drop "$1/bin/setup-labels.sh" '^create_or_update "plan-proposed"'; }
p_4_9_missing_step()   { drop "$1/.github/workflows/selfcheck.yml" 'dev/doctor-tests\.sh'; }
p_4_9_orphan_step() {
  printf '      - run: bash dev/nonexistent.sh\n' | append "$1/.github/workflows/selfcheck.yml"
}
p_4_9_one_job_only() { edit "$1/.github/workflows/selfcheck.yml" '$d'; }
# p_4_9_split_job_dropped — drops the driver's own run step from inside the split job only, so
# the selfcheck-macos group (selfcheck-macos and the jobs folded into it) loses its one
# dev/mutant-driver.sh coverage (mutant-driver.sh stays covered on ubuntu, so the set bijection
# alone would not catch this).
p_4_9_split_job_dropped() {
  local f="$1/.github/workflows/selfcheck.yml"
  awk '
    /^  [A-Za-z0-9_-]+:[[:space:]]*$/ { job = $0; sub(/^  /, "", job); sub(/:.*/, "", job) }
    job == "selfcheck-macos-driver" && /run: bash dev\/mutant-driver\.sh/ { next }
    { print }
  ' "$f" > "$f.tmp" && mv "$f.tmp" "$f"
}
# p_4_9_ubuntu_split_job_dropped — the ubuntu twin of the case above: drops the driver's run step
# from inside selfcheck-driver only, so the selfcheck group (the part jobs plus selfcheck-driver)
# loses its one dev/mutant-driver.sh coverage (the macOS group still runs it, so the set bijection alone would
# not catch this).
p_4_9_ubuntu_split_job_dropped() {
  local f="$1/.github/workflows/selfcheck.yml"
  awk '
    /^  [A-Za-z0-9_-]+:[[:space:]]*$/ { job = $0; sub(/^  /, "", job); sub(/:.*/, "", job) }
    job == "selfcheck-driver" && /run: bash dev\/mutant-driver\.sh/ { next }
    { print }
  ' "$f" > "$f.tmp" && mv "$f.tmp" "$f"
}
# p_4_9_cross_job_move — moves the doctor-tests.sh run step out of the selfcheck-suites job and into
# selfcheck-macos-driver: the script's TOTAL run-step count across the whole file is unchanged
# (still 2), but it is now 0 in the selfcheck group and 2 in the selfcheck-macos group. A
# total-count check would pass this; the per-group rule must not.
p_4_9_cross_job_move() {
  local f="$1/.github/workflows/selfcheck.yml"
  awk '
    /^  [A-Za-z0-9_-]+:[[:space:]]*$/ { job = $0; sub(/^  /, "", job); sub(/:.*/, "", job) }
    job == "selfcheck-suites" && /run: bash dev\/doctor-tests\.sh/ { next }
    job == "selfcheck-macos-driver" && /run: bash dev\/mutant-driver\.sh/ { print "      - run: bash dev/doctor-tests.sh" }
    { print }
  ' "$f" > "$f.tmp" && mv "$f.tmp" "$f"
}
# mutant:728-sc-ungated-off — 4.9 no longer requires a selfcheck-group script step to be in a job
# the selfcheck job needs.
# mutant:825-sc-driver-exempt — 4.9 passes over mutant-driver.sh's step when it asks whether a
# step's job is needed.
# mutant:825-sc-driver-job-shared — 4.9 accepts a script other than mutant-driver.sh in
# selfcheck-driver when the selfcheck job needs that job.
# p_4_9_ungated_part — takes one part job out of the selfcheck job's needs: list, so that job's
# script runs outside the required check while every group count still holds.
p_4_9_ungated_part() { edit "$1/.github/workflows/selfcheck.yml" 's/^\(    needs: \[.*\), selfcheck-planning\]/\1]/'; }
# p_4_9_ungated_driver — takes selfcheck-driver out of the selfcheck job's needs: list, so the
# driver's own step runs outside the required check while every group count still holds.
p_4_9_ungated_driver() { edit "$1/.github/workflows/selfcheck.yml" 's/^\(    needs: \[.*\) selfcheck-driver,/\1/'; }
# p_4_9_ungated_move — moves the hook-tests.sh run step out of selfcheck-suites-2 into
# selfcheck-driver, which folds into the same coverage group and is in needs:, but is skipped on a
# push, so the script would not run there. Every group count and the set bijection still hold.
p_4_9_ungated_move() {
  local f="$1/.github/workflows/selfcheck.yml"
  awk '
    /^  [A-Za-z0-9_-]+:[[:space:]]*$/ { job = $0; sub(/^  /, "", job); sub(/:.*/, "", job) }
    job == "selfcheck-suites-2" && /run: bash dev\/hook-tests\.sh/ { next }
    job == "selfcheck-driver" && /run: bash dev\/mutant-driver\.sh/ { print "      - run: bash dev/hook-tests.sh" }
    { print }
  ' "$f" > "$f.tmp" && mv "$f.tmp" "$f"
}
# p_4_9_job_extraction — re-indents every two-space `key:` line (job keys included) to four
# spaces, so the gate's job-key parser matches zero job keys under `jobs:`. Only the parsed-jobs
# vs runs-on: cross-check can catch this: with zero groups, the per-group loop finds nothing to
# report and would otherwise pass vacuously.
p_4_9_job_extraction() { edit "$1/.github/workflows/selfcheck.yml" 's/^  \([A-Za-z0-9_-]*\):$/    \1:/'; }
# p_4_9_duplicate_in_group — adds a second dev/mutant-driver-tests.sh run step inside
# selfcheck-macos-driver, so that script runs twice in the selfcheck-macos group while every group
# still runs every script at least once and the set bijection holds. Only the exactly-once upper
# bound catches this; it is what keeps a widened split_jobs entry (folding two full jobs into one
# group) from passing.
p_4_9_duplicate_in_group() {
  local f="$1/.github/workflows/selfcheck.yml"
  awk '
    /^  [A-Za-z0-9_-]+:[[:space:]]*$/ { job = $0; sub(/^  /, "", job); sub(/:.*/, "", job) }
    job == "selfcheck-macos-driver" && /run: bash dev\/mutant-driver\.sh/ { print "      - run: bash dev/mutant-driver-tests.sh" }
    { print }
  ' "$f" > "$f.tmp" && mv "$f.tmp" "$f"
}
p_4_11_local()         { printf 'sed -n "1p" "$settings_local" >/dev/null\n' | append "$1/bin/check-harness.sh"; }
p_4_11_comment() {
  printf '  # note: grep "$settings" here is prose in a comment, never executed\n' \
    | append "$1/bin/check-harness.sh"
}
p_4_13_script()       { edit "$1/bin/reconcile-ledger.sh" 's/^STAGES="seed planner implementer verifier merge"$/STAGES="seed planner implementer verifier merge docs"/'; }
p_4_13_skill()        { edit "$1/skills/issue-implementer/SKILL.md" 's/stage=<planner|implementer|verifier|merge>/stage=<planner|implementer|verifier|merge|docs>/'; }
p_4_13_outcome()      { edit "$1/agents/verifier.md" 's/outcome=<pass|fail|incomplete|died>/outcome=<pass|fail|incomplete|died|bogus-outcome>/'; }
p_4_13_extraction()   { edit "$1/bin/reconcile-ledger.sh" 's/STAGES/STAGE_LIST/g'; }
p_4_13_deploy_script() { edit "$1/bin/reconcile-ledger.sh" 's/^DEPLOY_OUTCOMES="verified pending failed"$/DEPLOY_OUTCOMES="verified pending failed extra"/'; }
p_4_13_deploy_skill() { edit "$1/skills/issue-implementer/SKILL.md" 's/deploy=<verified|pending|failed>/deploy=<verified|pending|failed|extra>/'; }
# p_5_3: break ONLY the deploy-only sed's capture (its literal "(deploy=[^ ]+) -->" text, matched
# via -E since escaping that as BRE data would be unreadable — this text is unique to the
# deploy-only pass; the both-fields pass has a harness= capture between deploy= and " -->", so it
# doesn't share this literal substring) so a verbatim deploy-only status line no longer matches
# any of the four passes and falls through to the malformed-line die — the plain-field 5.1/5.2/5.4
# ledger forms never touch this sed at all, so they're unaffected. Also trips 5.13's
# legacy-deploy-only sub-check (same sed, same fixture shape), hence the {5.3 5.13} expected set.
p_5_3() {
  local f="$1/bin/reconcile-ledger.sh"
  sed -E 's/\(deploy=\[\^ \]\+\) -->/(deployX=[^ ]+) -->/' "$f" > "$f.tmp" && mv "$f.tmp" "$f"
}
p_5_4()               { edit "$1/bin/reconcile-ledger.sh" 's/is not in the deploy vocabulary/is not part of the deploy vocabulary/'; }
# p_5_16_ledger_guard (#336) — removes the ' || die "cannot read ledger file: $ledger_src"'
# clause from the ledger read (characters removed from inside the guard, never a suffix appended
# — LESSON 2026-09-04b), leaving a still-valid script whose unreadable-ledger path no longer dies
# (the read is silently attempted and its failure discarded instead).
p_5_16_ledger_guard() {
  edit "$1/bin/reconcile-ledger.sh" 's/ || die "cannot read ledger file: \$ledger_src"//'
}
p_4_14_oversize() {
  local i=0
  { while [ "$i" -lt 300 ]; do echo "filler line $i"; i=$((i+1)); done; } | append "$1/skills/harness-setup/SKILL.md"
}
p_4_15()              { printf 'x=$(echo hi)\n' | append "$1/skills/harness-setup/SKILL.md"; }
p_4_16()              { edit "$1/bin/cleanup-after-merge.sh" 's/harness-follow-up/harness-followup/g'; }
p_4_16_status()        { edit "$1/bin/harness-status.sh" 's/harness-follow-up/harness-followup/g'; }
p_4_17()              { edit "$1/bin/cleanup-after-merge.sh" 's/harness-multi-pr/harness-multipr/g'; }
p_4_18()              { edit "$1/bin/merge-floor.sh" 's/stage=verifier/stage=verified/g'; }
p_4_19()              { edit "$1/bin/merge-floor.sh" 's/verifier-verdict/verifier-verdictx/g'; }
p_4_21()               { edit "$1/agents/verifier.md" 's/Autonomy reserve/Autonomy Reserve/g'; }
p_4_22()               { edit "$1/skills/issue-cycle/SKILL.md" 's/Post-merge verification/Post-Merge Verification/g'; }
p_4_24_tag_pin()       { edit "$1/.github/workflows/selfcheck.yml" 's|actions/checkout@[0-9a-f]*|actions/checkout@v4|'; }
p_4_24_no_uses()       { drop "$1/.github/workflows/selfcheck.yml" '^[[:space:]]*-[[:space:]]*uses:'; }
p_4_24_comment() {
  printf '      # historical: this step read "uses: actions/checkout@v4"\n' | append "$1/.github/workflows/selfcheck.yml"
}
p_4_25_missing()       { rm -f "$1/.github/dependabot.yml"; }
p_4_25_ecosystem()     { edit "$1/.github/dependabot.yml" 's/github-actions/npm/'; }
p_4_25_commented_out() { edit "$1/.github/dependabot.yml" 's|^\( *\)- package-ecosystem:|\1#- package-ecosystem:|'; }
p_4_25_interval()      { drop "$1/.github/dependabot.yml" '^[[:space:]]*interval:'; }
p_4_26_drift()      { edit "$1/bin/find-implementation-work.sh" 's/^TRUSTED_ASSOCIATIONS="OWNER MEMBER COLLABORATOR"$/TRUSTED_ASSOCIATIONS="OWNER MEMBER"/'; }
p_4_26_extraction() { edit "$1/bin/find-planning-work.sh" 's/TRUSTED_ASSOCIATIONS/TRUSTED_ASSOCIATION_LIST/g'; }
p_4_26_drift_cleanup()      { edit "$1/bin/cleanup-after-merge.sh" 's/^TRUSTED_ASSOCIATIONS="OWNER MEMBER COLLABORATOR"$/TRUSTED_ASSOCIATIONS="OWNER MEMBER"/'; }
p_4_26_extraction_cleanup() { edit "$1/bin/cleanup-after-merge.sh" 's/TRUSTED_ASSOCIATIONS/TRUSTED_ASSOCIATION_LIST/g'; }
p_4_26_drift_floor()      { edit "$1/bin/merge-floor.sh" 's/^TRUSTED_ASSOCIATIONS="OWNER MEMBER COLLABORATOR"$/TRUSTED_ASSOCIATIONS="OWNER MEMBER"/'; }
p_4_26_extraction_floor() { edit "$1/bin/merge-floor.sh" 's/TRUSTED_ASSOCIATIONS/TRUSTED_ASSOCIATION_LIST/g'; }
p_4_35_drift()      { edit "$1/bin/cleanup-after-merge.sh" 's/^MULTI_PR_LABEL="multi-pr"$/MULTI_PR_LABEL="mlti-pr"/'; }
p_4_35_extraction() { edit "$1/bin/cleanup-after-merge.sh" 's/MULTI_PR_LABEL/MULTI_PR_LABEL_NAME/g'; }
p_4_27()            { edit "$1/bin/cleanup-after-merge.sh" 's/harness-audit/harness-audited/g'; }
p_4_29_drift()      { edit "$1/bin/find-implementation-work.sh" 's/has_harness_marker/has_harness_flag/g'; }
p_4_29_extraction() { edit "$1/bin/find-planning-work.sh" 's/has_plan_marker/HAS_PLAN_MARKER/g; s/has_harness_marker/HAS_HARNESS_MARKER/g'; }
p_4_30()            { edit "$1/bin/merge-floor.sh" 's/covered_by_approval/coveredby_approval/g'; }
p_4_31()            { edit "$1/dev/planning-tests.sh" 's/#issuecomment-7001/#c9/'; }
p_4_31_extraction() { edit "$1/dev/planning-tests.sh" 's/example\.invalid/example.test/g'; }
p_4_31_prose() {
  printf '      # historical: this fixture used to carry the old `#c1` shape\n' | append "$1/dev/planning-tests.sh"
}
p_4_32()            { edit "$1/bin/merge-floor.sh" 's/approved_at_history/approved_athistory/g'; }
p_4_33()            { edit "$1/skills/issue-implementer/SKILL.md" 's/approval-label-absent/approval-label-missing/g'; }
p_4_34()            { edit "$1/skills/issue-implementer/SKILL.md" 's/decision-edited-after-approval/decision-edited-post-approval/g'; }
p_4_36_rename()          { edit "$1/skills/issue-cycle/SKILL.md" 's/harness-lock\.sh release/harness-lock.sh relase/g'; }
p_4_36_missing_acquire() { drop "$1/skills/issue-planner/SKILL.md" 'harness-lock\.sh acquire'; }
p_4_36_extraction()      { edit "$1/bin/harness-lock.sh" 's/LOCK_SUBCOMMANDS/LOCK_SUBCOMMAND_LIST/g'; }
# rewrite characters INSIDE the token, never append a suffix (LESSON 2026-09-04b). p_4_37_stem
# and p_4_37_field each target ONE writer file only, so the gate's missing-list names exactly
# that one site.
p_4_37_stem()       { edit "$1/skills/issue-planner/SKILL.md" 's/<!-- harness-version:/<!-- harnessversion:/'; }
p_4_37_field()      { edit "$1/skills/issue-cycle/SKILL.md" 's/harness=<version>/harness_<version>/g'; }
p_4_37_extraction() { edit "$1/bin/harness-version.sh" 's/HARNESS_VERSION_STEM/HARNESS_VERSION_STEMX/g'; }
# p_4_38_stem rewrites characters INSIDE the strict WARN stem (protection -> protecton), scoped
# to the exact stem phrase so unrelated "branch protection" mentions elsewhere in
# dev/doctor-tests.sh stay untouched, and to dev/doctor-tests.sh only, never
# bin/check-harness.sh's own definition (LESSON 2026-09-04b: characters changed inside the
# token, not a suffix appended).
p_4_38_stem()       { edit "$1/dev/doctor-tests.sh" 's/branch protection: up-to-date branches are not required/branch protecton: up-to-date branches are not required/g'; }
p_4_38_extraction() { edit "$1/bin/check-harness.sh" 's/PROTECTION_STRICT_WARN_STEM/PROTECTION_STRICT_WARN_STEMX/g'; }
# p_5_13_harness_pass / p_5_13_deploy_harness_pass: disable exactly ONE of the four-pass sed
# ladder's two NEW passes (bin/reconcile-ledger.sh), each located by a literal substring unique
# to that one pass's regex (never the other three) via awk's index(), so the other pass and the
# two pre-existing passes are untouched. Disabling either pass makes its own line fall through
# every remaining pass (a harness-bearing line never matches the plain/no-harness passes either,
# since those require " -->" immediately after retries=, not "... harness=<v> -->") straight into
# the malformed-line die — same failure mode as p_5_3 above, on the two new forms instead of the
# pre-existing deploy-only one.
p_5_13_harness_pass() {
  local f="$1/bin/reconcile-ledger.sh"
  awk '
    index($0, "retries=([^ ]+) (harness=") > 0 { gsub(/harness=/, "harnessX=") }
    { print }
  ' "$f" > "$f.tmp" && mv "$f.tmp" "$f"
}
p_5_13_deploy_harness_pass() {
  local f="$1/bin/reconcile-ledger.sh"
  awk '
    index($0, "(deploy=[^ ]+) (harness=") > 0 { gsub(/harness=/, "harnessX=") }
    { print }
  ' "$f" > "$f.tmp" && mv "$f.tmp" "$f"
}
# p_5_14_reasons_unread: rename the executable identifier degraded_reasons -> degraded_raesons
# throughout bin/reconcile-ledger.sh (characters swapped inside the token, not a suffix — LESSON
# 2026-09-04b), so the script's own jq read now targets a key no fixture ever sets: `$r` always
# defaults to `[]` via `// []`, so `$refuse` is always empty too, regardless of the STATUS JSON's
# real degraded_reasons content. The elif backstop (`.degraded == true` — a SEPARATE field this
# rename never touches — `and` `$r`'s now-permanent zero length) then fires on every fixture whose
# top-level `degraded` is `true`, collapsing it to a bare "unspecified" line no matter what its
# real reasons were; the malformed-degraded_reasons die at c7 is reached the identical way — its
# read target is absent too, so `// []` supplies a harmless empty array before the type check ever
# sees the real (malformed) value, and the intended `die` never fires -- measured: every sub-check
# whose fixture carries a real (non-empty) degraded_reasons array fails this way, collapsing to the
# same "unspecified" line regardless of its own content: c1, c2, c3, c4, c6, c8, c9, c10, and c11.
# c7 fails too, but for the die-suppression reason above, not the collapse (its fixture has no
# top-level `degraded: true` at all, so neither branch fires and it goes silent/rc=0 instead of
# dying). c0 has no top-level `degraded: true` either, so the backstop never fires and it stays
# correctly silent. c5's own fixture already IS degraded:true with empty reasons, so it keeps
# expecting "unspecified" and passes on the same value for the wrong reason.
p_5_14_reasons_unread() {
  edit "$1/bin/reconcile-ledger.sh" 's/degraded_reasons/degraded_raesons/g'
}
# p_5_14_status_filter: rewrite the "status." exclusion literal to "stat_us." (characters changed
# inside the token) so a genuine "status.<key>" reason no longer matches the exclusion and is
# treated as a refusing reason instead -- measured: c3 (status.-only reasons no longer stay
# silent) and c4 (both reasons refuse instead of only the planning one) fail.
p_5_14_status_filter() {
  edit "$1/bin/reconcile-ledger.sh" 's/startswith("status\.")/startswith("stat_us.")/'
}
# p_5_14_backstop: rewrite the degraded:true equality test from `== true` to `== "yes"` so a
# real JSON `true` no longer satisfies it -- the "unspecified" backstop can never fire -- measured:
# c5 (a degraded:true document with empty degraded_reasons goes back to silent/rc=0) fails alone.
p_5_14_backstop() {
  edit "$1/bin/reconcile-ledger.sh" 's/\.degraded == true/.degraded == "yes"/'
}
# p_5_14_short_circuit: locate the degraded-emit block's own end-delimiter comment via awk's
# index() (never a line-number offset, which the diff above already shifted once) and insert an
# early `exit 1` immediately after it, guarded on `$found` -- so a run that printed at least one
# degraded line exits before the per-issue loop below ever executes -- measured: c6 (the degraded
# line prints, then the per-issue stage-skipped comparison never runs) fails alone.
p_5_14_short_circuit() {
  local f="$1/bin/reconcile-ledger.sh"
  awk '
    { print }
    index($0, "degraded-emit-end") > 0 { print "[ \"$found\" -eq 1 ] && exit 1" }
  ' "$f" > "$f.tmp" && mv "$f.tmp" "$f"
}
# p_5_14_escline: delete the escline mapping the degraded-lines jq program applies to each
# refusing entry (`($refuse[] | escline)` -> bare `$refuse[]`), reverting to the pre-fix behavior
# where a refusing entry reaches emit() RAW instead of rendered: an empty-string reason once again
# becomes a silently-dropped blank line, a reason carrying an embedded newline once again splits
# raw across two lines instead of rendering on one escaped line, and a reason that is a single NUL
# byte is silently dropped by bash's own command substitution (which cannot hold a NUL) the same
# way the empty string is -- measured: c8, c9, c10, and c11 fail (every other sub-check's own
# fixtures carry only plain ASCII reasons with no control characters, so escline is a no-op on
# them and they pass unaffected).
p_5_14_escline() {
  edit "$1/bin/reconcile-ledger.sh" 's/(\$refuse\[\] | escline)/$refuse[]/'
}
# mutant:694-sc-454-setter-flagged — 4.54 reads the forge label-add setter as a reader.
# mutant:694-sc-420-merge-deny-unchecked — 4.20 no longer requires the gh merge deny.
# mutant:694-sc-420-forge-deny-unchecked — 4.20 no longer requires the forge.sh merge deny.
# mutant:694-sc-420-verb-direction-off — a skill verb with no allow entry passes.
# mutant:694-sc-420-grant-direction-off — an allow entry no skill names passes.
# mutant:694-sc-444-label-verb-unseen — 4.44 reads only the --label/--add-label shapes.
# mutant:694-sc-449-label-verb-unseen — 4.49 reads only the flag shapes.
# mutant:694-sc-450-label-verb-unseen — 4.50 reads only the flag shapes.
p_4_20_missing_grant() { drop "$1/templates/repo-settings.json" '"Bash\(forge\.sh change edit:\*\)"'; }
p_4_20_orphan_grant() {
  local f="$1/templates/repo-settings.json"
  awk '{print} /"Bash\(forge\.sh change edit:\*\)",/ && !done {print "      \"Bash(forge.sh change close:*)\","; done=1}' "$f" > "$f.tmp" && mv "$f.tmp" "$f"
}
p_4_20_hyphen_missing_grant() { drop "$1/templates/repo-settings.json" '"Bash\(forge\.sh change update-branch:\*\)"'; }
p_4_20_merge_deny_dropped() { drop "$1/templates/repo-settings.json" '"Bash\(gh pr merge:\*\)"'; }
p_4_20_forge_merge_deny_dropped() { drop "$1/templates/repo-settings.json" '"Bash\(forge\.sh change merge:\*\)"'; }
p_5_1()               { edit "$1/bin/reconcile-ledger.sh" 's/blocked incomplete died/blocked incomplete/'; }
p_5_2()               { edit "$1/bin/reconcile-ledger.sh" 's/stage-skipped issue/stage_skipped issue/'; }
p_5_5()               { edit "$1/bin/merge-floor.sh" '/^ARCHIVE_JQ=/s/sort_by(.createdAt) | //'; }
p_5_6()               { edit "$1/bin/merge-floor.sh" '/^ARCHIVE_JQ=/s/ + " -->"//'; }
p_5_5_trust()         { edit "$1/bin/merge-floor.sh" '/^ARCHIVE_JQ=/s/ and (((.authorAssociation \/\/ "") | ascii_upcase) as $a | ($trusted | split(" ") | index($a)) != null)//'; }
p_5_5_author()        { edit "$1/bin/merge-floor.sh" '/^ARCHIVE_JQ=/s/ and ((.author.login \/\/ "") == $author)//'; }
p_5_7()               { edit "$1/skills/issue-implementer/SKILL.md" 's/verifier-verdict-branch: claude/verifier-verdict-branch:claude/'; }
p_5_8()               { edit "$1/bin/merge-floor.sh" '/^PROVENANCE_JQ=/s/ + " ")/)/'; }
p_5_9()               { edit "$1/bin/merge-floor.sh" '/^BODY_CONTAINS_JQ=/s/(\.body \/\/ "")/(.bodyText \/\/ "")/'; }
p_5_15_extract()      { edit "$1/bin/merge-floor.sh" 's/^LESSONS_FILES_JQ=/LESSONS_FILE_JQ=/'; }
p_5_15_complete()     { edit "$1/bin/merge-floor.sh" '/^LESSONS_FILES_JQ=/s/(\.files | length) != \.changedFiles/false/'; }
p_5_15_renamed()      { edit "$1/bin/merge-floor.sh" '/^LESSONS_FILES_JQ=/s/select(\.changeType == "RENAMED")/select(.changeType == "NEVERMATCH")/'; }
p_5_15_casefold()     { edit "$1/bin/merge-floor.sh" '/^LESSONS_FILES_JQ=/s/ascii_downcase | //'; }
p_5_15_deletions()    { edit "$1/bin/merge-floor.sh" '/^LESSONS_FILES_JQ=/s/ or \$c\[0\]\.deletions != 0//'; }
p_5_15_bound()        { edit "$1/bin/merge-floor.sh" '/^LESSONS_FILES_JQ=/s/> 40/> 4/'; }
p_5_15_precedence()   { edit "$1/bin/merge-floor.sh" '/^LESSONS_FILES_JQ=/s/if (\.files | length) != \.changedFiles then "incomplete" elif (\[\.files\[\] | select(\.changeType == "RENAMED")\] | length) > 0 then "renamed"/if (\[\.files\[\] | select(\.changeType == "RENAMED")\] | length) > 0 then "renamed" elif (\.files | length) != \.changedFiles then "incomplete"/'; }
p_5_11_trust() {
  edit "$1/skills/issue-planner/SKILL.md" \
    '/harness-staleness/s/"OWNER","MEMBER","COLLABORATOR"/"OWNER","MEMBER","COLLABORATOR","NONE"/'
}
p_5_11_order()        { edit "$1/skills/issue-planner/SKILL.md" '/harness-staleness/s/sort_by(.createdAt) | //'; }
p_5_11_shadow()       { edit "$1/skills/issue-planner/SKILL.md" 's# | select((\.body // "") | contains("<!-- harness-staleness:"))##'; }
p_5_11_key()          { edit "$1/skills/issue-planner/SKILL.md" 's/<!-- harness-staleness: issue=/<!-- harness-staleness-key: issue=/'; }
p_5_11_needle() {
  edit "$1/skills/issue-planner/SKILL.md" \
    '/--json comments --jq /s/<!-- harness-staleness:/<!-- harness-/g'
}
p_5_12_trust() {
  edit "$1/skills/issue-implementer/SKILL.md" \
    '/harness-hold/s/"OWNER","MEMBER","COLLABORATOR"/"OWNER","MEMBER","COLLABORATOR","NONE"/'
}
p_5_12_order()        { edit "$1/skills/issue-implementer/SKILL.md" '/harness-hold/s/sort_by(.createdAt) | //'; }
p_5_12_shadow()       { edit "$1/skills/issue-implementer/SKILL.md" 's# | select((\.body // "") | contains("<!-- harness-hold:"))##'; }
p_5_12_key()          { edit "$1/skills/issue-implementer/SKILL.md" 's/<!-- harness-hold: issue=/<!-- harness-hold-key: issue=/'; }
p_5_12_needle() {
  edit "$1/skills/issue-implementer/SKILL.md" \
    '/--json comments --jq /s/<!-- harness-hold:/<!-- harness-/g'
}

# ---------------------------------------------------------------------------------------------
# Case table: name|expected-ids (space-separated, empty for a control case)|perturb function
# name ("none" for no perturbation)|one-line description. Every id not listed here is on the
# coverage-exemption list in the header comment above.
cases=(
  "control-clean||none|pristine copy, no perturbation: the gate must be all-green"
  "1.1|1.1|p_1_1|append a stray 'if [' to bin/harness-status.sh (syntax error)"
  # 1.1-dev is not a twin of 1.1: it is the only case that proves 1.1's loop still scans the
  # dev/*.sh glob, not just bin/*.sh.
  "1.1-dev|1.1|p_1_1_dev|append a stray 'if [' to dev/selfcheck-tests.sh itself (syntax error)"
  "1.4-mapfile|1.4|p_1_4_mapfile|append a bare 'mapfile' invocation to bin/harness-status.sh"
  "1.4-mentions||p_1_4_comment|control: a single #-comment naming all five constructs"
  "1.5|1.5|p_1_5|append a bare, unchecked 'git branch -D' to bin/harness-status.sh"
  "1.5-guarded||p_1_5_guarded|control: the same delete with a '|| true' fallback is not flagged"
  "1.8|1.8|p_1_8|pad one create_or_update description in bin/setup-labels.sh past GitHub's 100-character limit (characters inserted inside the quoted field) -- measured: \"1.8 label description(s) in bin/setup-labels.sh exceed GitHub's 100-character limit — gh label create/edit returns HTTP 422 and setup-labels.sh aborts there: multi-pr(147)\" (79 pass, 1 fail)"
  "1.9|1.9 1.11|p_1_9|append a bare, unchecked 'gh issue close' to bin/harness-status.sh (#355), which is also a gh command outside the backends"
  "1.9-guarded|1.11|p_1_9_guarded|the same write with a '|| true' fallback passes 1.9; only 1.11 flags it"
  "1.9-forge-comment|1.9|p_1_9_forge_comment|append a bare '\"\$FORGE\" issue comment' to bin/harness-status.sh (#692)"
  "1.9-forge-close|1.9|p_1_9_forge_close|append a bare '\"\$FORGE\" issue close' to bin/harness-status.sh (#692)"
  "1.9-forge-label-add|1.9|p_1_9_forge_label_add|append a bare '\"\$FORGE\" issue label-add' to bin/harness-status.sh (#692)"
  "1.9-forge-label-remove|1.9|p_1_9_forge_label_remove|append a bare '\"\$FORGE\" issue label-remove' to bin/harness-status.sh (#692)"
  "1.9-forge-guarded||p_1_9_forge_guarded|control: the same forge write with a '|| true' fallback is not flagged"
  "1.10|1.10|p_1_10|remove the top-level export LC_ALL=C line from bin/tracker-sync.sh (#669)"
  "1.10-hook|1.10|p_1_10_hook|remove the top-level export LC_ALL=C line from hooks/claude-dir-guard.sh (the hooks/ scan)"
  "1.10-late|1.10|p_1_10_late|append a bracket range to bin/merge-floor.sh's set line, ahead of its export LC_ALL=C"
  "1.10-class|1.10|p_1_10_class|append a [[:space:]] class test to bin/harness-version.sh, which has no export"
  "1.10-explicit-script|1.10|p_1_10_explicit_script|append a [!0-9] range to bin/codex-scheduled-run.sh, which uses explicit lists and has no export"
  "1.10-comment||p_1_10_comment|control: a single #-comment naming a bracket range is not flagged"
  "1.10-test-bracket||p_1_10_test_bracket|control: a [ ] test with a quoted hyphenated operand is not flagged"
  "1.11|1.11|p_1_11|append 'gh extension list' at a line start in bin/harness-status.sh (#695)"
  "1.11-separator|1.11|p_1_11_separator|the call after '&&'"
  "1.11-semicolon|1.11|p_1_11_semicolon|the call after ';'"
  "1.11-pipe|1.11|p_1_11_pipe|the call after '|'"
  "1.11-brace|1.11|p_1_11_brace|the call after '{'"
  "1.11-bang|1.11|p_1_11_bang|the call after '!'"
  "1.11-case-arm|1.11|p_1_11_case_arm|the call after a case arm's ')'"
  "1.11-subst|1.11|p_1_11_subst|the call in a dollar-paren substitution inside double quotes"
  "1.11-backtick|1.11|p_1_11_backtick|the call in a backtick substitution inside double quotes"
  "1.11-subst-nested-paren|1.11|p_1_11_nested_paren|the call after a subshell inside a quoted substitution"
  "1.11-after-subst|1.11|p_1_11_after_subst|the call after both kinds of quoted substitution have closed"
  "1.11-escaped-quote|1.11|p_1_11_escaped_quote|the call after a string holding an escaped quote"
  "1.11-single-quoted-backslash|1.11|p_1_11_single_backslash|the call after a single-quoted string ending in a backslash"
  "1.11-after-hash|1.11|p_1_11_hash|the call on a line whose earlier '#' starts no comment"
  "1.11-wrapper|1.11|p_1_11_wrapper|a wrapper's argument followed by a listed subcommand"
  "1.11-wrapper-variable|1.11|p_1_11_wrapper_variable|a wrapper's argument followed by a quoted variable"
  "1.11-wrapper-bare-variable|1.11|p_1_11_wrapper_bare_variable|a wrapper's argument followed by an unquoted variable"
  "1.11-wrapper-option|1.11|p_1_11_wrapper_option|a wrapper's argument followed by an option"
  "1.11-path|1.11|p_1_11_path|a path-qualified gh"
  "1.11-glab|1.11|p_1_11_glab|a glab call"
  "1.11-dispatcher|1.11|p_1_11_dispatcher|a call in bin/forge.sh, which is not a backend"
  "1.11-no-extension|1.11|p_1_11_no_extension|a call in a new extensionless file in bin/"
  "1.11-hook|1.11|p_1_11_hook|a call in hooks/git-c-guard.sh"
  "1.11-hooks-json|1.11 2.7|p_1_11_hooks_json|a hooks.json handler command replaced by a gh call, which also leaves that hook script unregistered"
  "1.11-hooks-json-control||p_1_11_hooks_json_control|control: a gh call inside an escaped string of a hooks.json command value"
  "1.11-skill-fence|1.11|p_1_11_skill_fence|a call in a fenced block of a skill reference"
  "1.11-skill-span|1.11|p_1_11_skill_span|a call in an inline span of a skill reference"
  "1.11-agent-fence|1.11|p_1_11_agent_fence|a call in an indented fenced block of an agent file"
  "1.11-agent-span|1.11|p_1_11_agent_span|a call in an inline span of an agent file"
  "1.11-span-chained|1.11|p_1_11_span_chained|a span chaining the call after '&&'"
  "1.11-span-chained-pipe|1.11|p_1_11_span_chained_pipe|a span chaining the call after '|'"
  "1.11-span-chained-semicolon|1.11|p_1_11_span_chained_semicolon|a span chaining the call after ';'"
  "1.11-span-chained-subst|1.11 4.15|p_1_11_span_chained_subst|a span holding the call in a dollar-paren substitution"
  "1.11-span-wrapped|1.11|p_1_11_span_wrapped|a span wrapped after gh, its subcommand on the next line"
  "1.11-span-heading|1.11|p_1_11_span_heading|a span in a Markdown heading, which is not a shell comment line"
  "1.11-exempt-twice|1.11|p_1_11_exempt_twice|a second copy of an exempt span in its own file"
  "1.11-exempt-elsewhere|1.11|p_1_11_exempt_elsewhere|an exempt span text in a file it is not exempt in"
  "1.11-exempt-reworded|1.11|p_1_11_exempt_reworded|an exempt span reworded inside one word"
  "1.11-exempt-absent||p_1_11_exempt_absent|control: an exempt span removed from its file"
  "1.11-scan-failed|1.11|p_1_11_scan_failed|a file the scan cannot read fails closed"
  "1.11-shell-control||p_1_11_shell_control|control: presence checks, tool lists, message strings, permission literals, a case pattern, heredoc text and a trailing comment"
  "1.11-markdown-control||p_1_11_markdown_control|control: a bare gh span, a permission-literal span, unformatted prose and a comment inside a fence"
  "1.11-fence-reset||p_1_11_fence_reset|control: a fence left open in one file does not carry into the next"
  "1.1-hooks|1.1|p_1_1_hooks|append a stray 'if [' to hooks/git-c-guard.sh (proves the glob extension)"
  "1.6|1.6|p_1_6|append a bare 'eval \"\$x\"' line to hooks/git-c-guard.sh"
  "1.6-comment||p_1_6_comment|control: a single #-comment naming eval is not flagged"
  "1.6-prefix-words-subst|1.6|p_1_6_prefix_words_subst|append PREFIX_WORDS=\"\$(eval x)\" to hooks/git-c-guard.sh -- the exempt shape excludes '\$', so a command substitution inside the quotes still fails"
  "1.6-prefix-words-tail|1.6|p_1_6_prefix_words_tail|append PREFIX_WORDS=\"a\"; eval \"\$x\" to hooks/git-c-guard.sh -- a same-line tail after the closing quote still fails, since the exempt shape's \$ anchor requires nothing after it"
  "1.7|1.7|p_1_7|append a live printf writer piped into grep's quiet mode to bin/harness-status.sh (#255's banned shape)"
  # 1.7-dev is not a twin of 1.7: it is the only case that proves 1.7's loop still scans the
  # dev/*.sh glob, unlike 1.4/1.5/1.6 which are bin/hooks-only by design.
  "1.7-dev|1.7|p_1_7_dev|append the same pipeline to dev/selfcheck-tests.sh itself (proves the dev/ glob extension)"
  "1.7-comment||p_1_7_comment|control: a single #-comment naming the pipe-into-grep-q shape is not flagged"
  "2.1|2.1 2.3|p_2_1|prepend a stray '{' to marketplace.json (invalid JSON; blanks 2.3's jq read too)"
  "2.1-hooks|2.1 2.7|p_2_1_hooks|prepend a stray '{' to hooks/hooks.json (invalid JSON; blanks 2.7's jq read too, now against reworked 2.7) -- re-measured post-#235: '2.7 hooks/hooks.json structure: .hooks.PreToolUse extraction failed or came back empty (structure changed)'"
  "2.4-missing-grant|2.4|p_2_4_missing_grant|drop the Bash(harness-status.sh:*) allow entry"
  "2.4-orphan-grant|2.4|p_2_4_orphan_grant|add an allow entry for a bin/ script that doesn't exist"
  "2.4-verb-grants-dropped|2.4 4.20|p_2_4_verb_grants_dropped|drop every per-verb Bash(forge.sh <verb>:*) entry, leaving bin/forge.sh with no grant of either form; the forge.sh change entries 4.20 pairs with the skills go with them"
  "2.4-blanket-with-verbs|2.4|p_2_4_blanket_with_verbs|add a blanket Bash(forge.sh:*) entry alongside the per-verb ones, which would grant every verb including any later write verb"
  "2.4-backend-grant|2.4|p_2_4_backend_grant|add an allow entry for the backend bin/forge-github.sh, which is exempt from the bijection and must never be granted"
  "2.4-verb-orphan|2.4|p_2_4_verb_orphan|add a per-verb allow entry for a bin/ script that doesn't exist"
  "2.4-backend-exemption-narrow|2.4|p_2_4_backend_exemption_narrow|add bin/forgery.sh, whose name only resembles a backend, so it needs its own allow entry"
  "2.5-missing-bare|2.5|p_2_5_missing_bare|drop the Bash(git commit:*) allow entry"
  "2.5-c-allow-returns|2.5|p_2_5_c_allow_returns|re-insert a legacy Bash(git -C * status *) allow entry #150 deleted"
  "2.5-extraction|2.5|p_2_5_extraction|rename hooks/git-c-guard.sh's GIT_C_SUBCOMMANDS= line so the gate's extraction comes back empty"
  "2.7-missing-script|2.7|p_2_7_missing_script|repoint hooks.json's git-c-guard.sh command at a nonexistent script -- re-measured against reworked 2.7: now also trips the new reverse-bijection clause (d), since git-c-guard.sh's real file on disk is no longer named by any handler -- measured: '2.7 hooks/hooks.json structure broken: command handler(s) resolve to a nonexistent file: .../hooks/nonexistent.sh; hooks/*.sh file(s) not registered by any handler: git-c-guard.sh;'"
  "2.7-if-value|2.7|p_2_7_if_value|widen hooks.json's git-c-guard.sh handler's if filter to Bash(git *) -- re-measured against reworked 2.7's basename-keyed table: measured: \"2.7 hooks/hooks.json structure broken: git-c-guard.sh's if is 'Bash(git *)', expected 'Bash(git -C *)';\""
  "2.7-if-missing|2.7|p_2_7_if_missing|rename the git-c-guard.sh handler's \"if\" key so the gate's extraction defaults it to \"-none-\" -- re-measured against reworked 2.7 (no longer a length mismatch, since a missing if now defaults cleanly to \"-none-\"; it fails via the basename-keyed table's mismatch instead): measured: \"2.7 hooks/hooks.json structure broken: git-c-guard.sh's if is '-none-', expected 'Bash(git -C *)';\""
  "2.7-boundary-if-added|2.7|p_2_7_boundary_if_added|add an \"if\" key to hooks.json's agent-boundary.sh handler, which reworked 2.7 expects to carry none (\"-none-\")"
  "2.7-boundary-missing-script|2.7|p_2_7_boundary_missing_script|repoint hooks.json's agent-boundary.sh handler at a nonexistent script"
  "2.7-matcher|2.7|p_2_7_matcher|change the second PreToolUse entry's matcher from Bash to Write -- re-measured against reworked 2.7's basename-keyed matcher table: measured: \"2.7 hooks/hooks.json structure broken: agent-boundary.sh's matcher is 'Write', expected 'Bash';\" (72 pass, 1 fail)"
  "2.7-orphan-hook-script|2.7|p_2_7_orphan_hook_script|add a syntactically valid hooks/*.sh file that hooks.json never registers (1.1/1.2/1.4/1.6 stay green)"
  "2.6|2.6|p_2_6|drop the Bash(git -C * clean*) deny entry"
  "3.4|3.4|p_3_4|agents/planner.md's harness-status line: retries=<k> becomes retries=<kk>"
  "4.2-empty-desc|4.2|p_4_2_empty_desc|delete project-kickoff/SKILL.md's folded description body"
  "4.6|4.6|p_4_6|drop a label bin/setup-labels.sh creates from the doctor's required list"
  "4.9-missing-step|4.9|p_4_9_missing_step|drop the 'bash dev/doctor-tests.sh' run step from the workflow"
  "4.9-orphan-step|4.9|p_4_9_orphan_step|add a CI run step for a nonexistent dev/nonexistent.sh"
  "4.9-uneven-jobs|4.9|p_4_9_one_job_only|delete the workflow's last line (the selfcheck-macos job's dev/mutant-driver-tests.sh step, #359), leaving that script covered on ubuntu only"
  "4.9-split-job-dropped|4.9|p_4_9_split_job_dropped|drop dev/mutant-driver.sh's run step from the selfcheck-macos-driver job only, leaving it uncovered in that job's group"
  "4.9-ubuntu-split-job-dropped|4.9|p_4_9_ubuntu_split_job_dropped|drop dev/mutant-driver.sh's run step from the selfcheck-driver job only, leaving the selfcheck group without driver coverage"
  "4.9-cross-job-move|4.9|p_4_9_cross_job_move|move the doctor-tests.sh run step from selfcheck-suites into selfcheck-macos-driver: total count unchanged, per-group coverage broken"
  "4.9-job-extraction|4.9|p_4_9_job_extraction|re-indent every job key so the gate parses zero jobs under jobs: (runs-on cross-check)"
  "4.9-ungated-part|4.9|p_4_9_ungated_part|take selfcheck-planning out of the selfcheck job's needs: list, so its script runs outside the required check"
  "4.9-ungated-driver|4.9|p_4_9_ungated_driver|take selfcheck-driver out of the selfcheck job's needs: list, so the driver runs outside the required check"
  "4.9-ungated-move|4.9|p_4_9_ungated_move|move the hook-tests.sh run step into selfcheck-driver, which a push skips: per-group coverage unchanged"
  "4.9-duplicate-in-group|4.9|p_4_9_duplicate_in_group|run dev/mutant-driver-tests.sh twice in the selfcheck-macos group (a second step inside selfcheck-macos-driver): every group still covers every script at least once"
  "4.11-local|4.11|p_4_11_local|reintroduce a raw sed of \"\$settings_local\" in bin/check-harness.sh"
  "4.11-comment||p_4_11_comment|control: an indented comment mentioning grep and quoting \"\$settings\" is not flagged"
  "4.13-script|4.13|p_4_13_script|add a 'docs' stage to reconcile-ledger.sh's STAGES= list only"
  "4.13-skill|4.13|p_4_13_skill|add a 'docs' alternative to issue-implementer/SKILL.md's status-line stage grammar only"
  "4.13-outcome|4.13|p_4_13_outcome|add an undocumented outcome alternative to agents/verifier.md's status line"
  "4.13-extraction|4.13|p_4_13_extraction|rename reconcile-ledger.sh's STAGES= line so the gate's extraction comes back empty"
  "4.13-deploy-script|4.13 5.4|p_4_13_deploy_script|add an 'extra' deploy outcome to reconcile-ledger.sh's DEPLOY_OUTCOMES= list only (also changes 5.4's printed vocabulary, so both trip)"
  "4.13-deploy-skill|4.13|p_4_13_deploy_skill|add an 'extra' deploy alternative to issue-implementer/SKILL.md's status-line grammar only"
  "4.14|4.14|p_4_14_oversize|append 300 filler lines to skills/harness-setup/SKILL.md"
  "4.15|4.15|p_4_15|append a real dollar-paren command to skills/harness-setup/SKILL.md"
  "4.16|4.16|p_4_16|rename the follow-up marker in cleanup-after-merge.sh so the skill and the script disagree"
  "4.16-status|4.16|p_4_16_status|rename the follow-up marker in bin/harness-status.sh so the writer and the status reader disagree"
  "4.17|4.17|p_4_17|rename the multi-pr marker in cleanup-after-merge.sh so the script and the docs disagree"
  "4.18|4.18 5.8|p_4_18|rename the verifier status-line needle in bin/merge-floor.sh so the writer and the checker disagree (also renames stage=verifier inside PROVENANCE_JQ, so 5.8's unrenamed fixtures no longer match)"
  "4.19|4.19 5.5 5.6 5.7|p_4_19|rename the verifier-verdict marker throughout bin/merge-floor.sh so the writer and the checker disagree (also renames both needles inside ARCHIVE_JQ, so 5.5/5.6/5.7 no longer match the unrenamed fixtures and fail alongside it)"
  "4.20-missing-grant|4.20|p_4_20_missing_grant|drop the Bash(forge.sh change edit:*) allow entry while a skill still names 'forge.sh change edit'"
  "4.20-orphan-grant|4.20|p_4_20_orphan_grant|add a Bash(forge.sh change close:*) allow entry no skill names"
  "4.20-hyphen-missing-grant|4.20|p_4_20_hyphen_missing_grant|drop the Bash(forge.sh change update-branch:*) allow entry while a skill still names 'forge.sh change update-branch' (hyphenated verb)"
  "4.20-merge-deny-dropped|4.20|p_4_20_merge_deny_dropped|drop the Bash(gh pr merge:*) deny entry: the merge exception must stay denied under both spellings"
  "4.20-forge-merge-deny-dropped|4.20|p_4_20_forge_merge_deny_dropped|drop the Bash(forge.sh change merge:*) deny entry: the merge exception must stay denied under both spellings"
  "4.21|4.21|p_4_21|re-case 'Autonomy reserve' to 'Autonomy Reserve' in agents/verifier.md so the case-sensitive marker no longer matches"
  "4.22|4.22|p_4_22|re-case 'Post-merge verification' to 'Post-Merge Verification' in skills/issue-cycle/SKILL.md so the case-sensitive marker no longer matches"
  "4.24-tag-pin|4.24|p_4_24_tag_pin|rewrite the checkout SHA pin back to the mutable @v4 tag"
  "4.24-extraction|4.24|p_4_24_no_uses|drop every 'uses:' line from the workflow so the gate's extraction comes back empty"
  "4.24-comment||p_4_24_comment|control: a #-comment quoting an unpinned 'uses: actions/checkout@v4' is not flagged"
  "4.25-missing|4.25|p_4_25_missing|delete .github/dependabot.yml so nothing bumps the actions/checkout SHA pin forward"
  "4.25-ecosystem|4.25|p_4_25_ecosystem|rewrite package-ecosystem from github-actions to npm"
  "4.25-commented-out|4.25|p_4_25_commented_out|comment out the package-ecosystem line so the declaration no longer counts"
  "4.25-interval|4.25|p_4_25_interval|drop the schedule's interval: line"
  "4.26-drift|4.26|p_4_26_drift|drop COLLABORATOR from bin/find-implementation-work.sh's TRUSTED_ASSOCIATIONS= value only"
  "4.26-extraction|4.26|p_4_26_extraction|rename bin/find-planning-work.sh's TRUSTED_ASSOCIATIONS= line so the gate's extraction comes back empty"
  "4.26-drift-cleanup|4.26|p_4_26_drift_cleanup|drop COLLABORATOR from bin/cleanup-after-merge.sh's TRUSTED_ASSOCIATIONS= value only"
  "4.26-extraction-cleanup|4.26|p_4_26_extraction_cleanup|rename bin/cleanup-after-merge.sh's TRUSTED_ASSOCIATIONS= line so the gate's extraction comes back empty"
  "4.26-drift-floor|4.26|p_4_26_drift_floor|drop COLLABORATOR from bin/merge-floor.sh's TRUSTED_ASSOCIATIONS= value only (5.5's fixtures use OWNER, so 5.5 stays green)"
  "4.26-extraction-floor|4.26 5.5 5.6 5.7|p_4_26_extraction_floor|rename bin/merge-floor.sh's TRUSTED_ASSOCIATIONS= line so the gate's extraction comes back empty (5.5/5.6/5.7 bind \$trusted from the same line, so every archive fixture then resolves to none and they fail alongside it)"
  "4.27|4.27|p_4_27|rename the harness-audit marker in bin/cleanup-after-merge.sh only, so the writers and consumers disagree"
  "4.29-drift|4.29|p_4_29_drift|rename has_harness_marker to has_harness_flag in bin/find-implementation-work.sh only"
  "4.29-extraction|4.29|p_4_29_extraction|rename both has_*marker field declarations in bin/find-planning-work.sh so the gate's extraction comes back empty"
  "4.30|4.30|p_4_30|rename covered_by_approval in bin/merge-floor.sh only, so the merge floor's reader and bin/find-implementation-work.sh's writer disagree"
  "4.31|4.31|p_4_31|rewrite one normalised fixture comment url in dev/planning-tests.sh back to an invented #c<n> fragment"
  "4.31-extraction|4.31|p_4_31_extraction|rewrite the fixture url host in dev/planning-tests.sh so the gate's extraction comes back empty"
  "4.31-prose||p_4_31_prose|control: a #-comment mentioning the invented \`#c1\` shape in prose is not flagged"
  "4.32|4.32|p_4_32|rename approved_at_history in bin/merge-floor.sh only, so the merge floor's reader and bin/find-implementation-work.sh's writer disagree"
  "4.33|4.33|p_4_33|rename the approval-label-absent reason in skills/issue-implementer/SKILL.md only, so the reader and bin/find-implementation-work.sh's writer disagree"
  "4.34|4.34|p_4_34|rename the decision-edited-after-approval reason in skills/issue-implementer/SKILL.md only, so the reader and bin/find-implementation-work.sh's writer disagree"
  "4.35-drift|4.35|p_4_35_drift|rewrite bin/cleanup-after-merge.sh's MULTI_PR_LABEL value to a label bin/setup-labels.sh doesn't create (characters changed inside the token, not a suffix)"
  "4.35-extraction|4.35|p_4_35_extraction|rename bin/cleanup-after-merge.sh's MULTI_PR_LABEL identifier so the gate's extraction comes back empty"
  "4.36-rename|4.36|p_4_36_rename|rewrite 'release' to 'relase' inside every 'harness-lock.sh release' mention in skills/issue-cycle/SKILL.md only, so the script's subcommand list and that skill's invocations disagree (characters changed inside the token, not a suffix)"
  "4.36-missing-acquire|4.36|p_4_36_missing_acquire|delete every 'harness-lock.sh acquire' line from skills/issue-planner/SKILL.md so it never names the acquire subcommand"
  "4.36-extraction|4.36|p_4_36_extraction|rename bin/harness-lock.sh's LOCK_SUBCOMMANDS= line so the gate's extraction comes back empty"
  "4.37-stem|4.37|p_4_37_stem|rewrite '<!-- harness-version:' to '<!-- harnessversion:' in skills/issue-planner/SKILL.md only -- measured: '4.37 harness-version literal(s) missing from: skills/issue-planner/SKILL.md(stem);'"
  "4.37-field|4.37|p_4_37_field|rewrite 'harness=<version>' to 'harness_<version>' throughout skills/issue-cycle/SKILL.md only (scoped there, so 3.4's agent-template grammar check is unaffected) -- measured: '4.37 harness-version literal(s) missing from: skills/issue-cycle/SKILL.md(field);'"
  "4.37-extraction|4.37|p_4_37_extraction|rename bin/harness-version.sh's HARNESS_VERSION_STEM identifier throughout so the gate's anchored extraction comes back empty -- measured: '4.37 bin/harness-version.sh's HARNESS_VERSION_STEM= or HARNESS_STATUS_FIELD= line didn't match (structure changed) — extraction failed'"
  "4.38-stem|4.38|p_4_38_stem|rewrite 'protection' to 'protecton' inside every occurrence of the strict WARN stem in dev/doctor-tests.sh only (characters changed inside the token, not a suffix) -- measured: '4.38 branch-protection WARN stem literal(s) missing from: dev/doctor-tests.sh(strict);'"
  "4.38-extraction|4.38|p_4_38_extraction|rename bin/check-harness.sh's PROTECTION_STRICT_WARN_STEM identifier throughout so the gate's anchored extraction comes back empty -- measured: '4.38 bin/check-harness.sh's PROTECTION_STRICT_WARN_STEM= or PROTECTION_CHECKS_WARN_STEM= line didn't match (structure changed) — extraction failed'"
  "4.39-extraction|4.39 4.45|p_4_39_extraction|rename hooks/agent-boundary.sh's AGENT_TYPES_IMPLEMENTER identifier throughout so the gate's anchored extraction comes back empty -- since #327, 4.45's OWN extraction from this same file also comes back empty (4.45 reads hooks/agent-boundary.sh's AGENT_TYPES_* lines directly, never through 4.39's variables), so both fail together -- measured: 71 pass, 2 fail"
  "4.39-unknown-agent|4.39 4.45|p_4_39_unknown_agent|typo AGENT_TYPES_VERIFIER's bare spelling to 'verifer', naming an agents/*.md file that doesn't exist -- since #327, this also makes hooks/agent-boundary.sh's AGENT_TYPES_VERIFIER disagree with hooks/claude-dir-guard.sh's untouched copy, so 4.45 fails alongside 4.39 -- measured: 71 pass, 2 fail"
  "4.39-namespace|4.39 4.45|p_4_39_namespace|typo the namespaced spelling's plugin-name prefix to 'trail-blazer-flo', no longer matching plugin.json's .name -- since #327, this also makes hooks/agent-boundary.sh's AGENT_TYPES_IMPLEMENTER disagree with hooks/claude-dir-guard.sh's untouched copy, so 4.45 fails alongside 4.39 -- measured: 71 pass, 2 fail"
  "4.39-missing-spelling|4.39 4.45|p_4_39_missing_spelling|drop the namespaced spelling from AGENT_TYPES_IMPLEMENTER, leaving only the bare form -- since #327, this also makes hooks/agent-boundary.sh's AGENT_TYPES_IMPLEMENTER disagree with hooks/claude-dir-guard.sh's untouched copy, so 4.45 fails alongside 4.39 -- measured: 71 pass, 2 fail"
  "4.39-planner-unknown|4.39|p_4_39_planner_unknown|typo hooks/planner-guard.sh's AGENT_TYPES_PLANNER bare spelling to 'planer', naming an agents/*.md file that doesn't exist -- unlike the agent-boundary.sh perturbations above, planner-guard.sh's own vocabulary has no hooks/claude-dir-guard.sh-style byte-identical copy elsewhere, so no other assertion fails alongside it -- measured: \"4.39 agent_type vocabulary disagreement: AGENT_TYPES_PLANNER value 'planer' names agents/planer.md, which doesn't exist;\""
  "5.13-harness-pass|5.13|p_5_13_harness_pass|disable only the harness-only sed pass in bin/reconcile-ledger.sh (retries=([^ ]+) (harness= anchor) so a harness-only status line falls through to the malformed-line die -- measured: 'harness-only planner line: expected silence/rc=0, got rc=2 output=...malformed harness-status line...'"
  "5.13-deploy-harness-pass|5.13|p_5_13_deploy_harness_pass|disable only the deploy+harness sed pass in bin/reconcile-ledger.sh ((deploy=[^ ]+) (harness= anchor) so a deploy+harness status line falls through to the malformed-line die -- measured: 'deploy+harness merge line: expected silence/rc=0, got rc=2 output=...malformed harness-status line...'"
  "5.1|5.1|p_5_1|drop 'died' from reconcile-ledger.sh's implementer outcome vocabulary -- measured: 5.1's own accounted-for ledger now reports an unknown-outcome discrepancy instead of staying silent; 5.14's c0 uses a DIFFERENT ledger+status fixture pair (a seed-only ledger with no implementer row, against the empty-queue fixture) that this mutation never reaches, so 5.14 stays green"
  "5.2|5.2 5.14|p_5_2|rename reconcile-ledger.sh's 'stage-skipped' emit to 'stage_skipped' -- also trips 5.14's c6 sub-check (#298), which reuses this same emit to prove a degraded line never cuts the per-issue comparison short: c6's own expected literal still reads 'stage-skipped', so the renamed emit no longer matches it -- measured"
  "5.3|5.3 5.13|p_5_3|break the deploy-bearing sed's capture so a verbatim deploy status line dies again -- measured (post-#233): this same pass also serves 5.13's 'legacy merge line with deploy= only' sub-check, so it fails alongside 5.3 now"
  "5.4|5.4|p_5_4|reword the deploy-specific unknown-outcome explanation 5.4 compares literally"
  "5.5|5.5|p_5_5|drop the sort_by(.createdAt) clause from ARCHIVE_JQ so array order, not recency, picks the winner"
  "5.5-trust|5.5|p_5_5_trust|drop the authorAssociation clause from ARCHIVE_JQ so a CONTRIBUTOR's or an unassociated verdict comment matches"
  "5.5-author|5.5|p_5_5_author|drop the author-equals-PR-author clause from ARCHIVE_JQ so a trusted account's verdict on someone else's PR matches"
  "5.6|5.6|p_5_6|drop the archived-verdict key needle's trailing ' -->' so a shorter branch name substring-matches a longer sibling branch's key line"
  "5.7|5.7|p_5_7|remove the space after the colon in the writer's verifier-verdict-branch key-line template so it no longer matches the checker's needle"
  "5.8|5.8|p_5_8|delete the trailing space after outcome=pass in the verdict-provenance needle so a longer outcome token (outcome=passed) substring-matches"
  "5.9|5.9|p_5_9|rename .body to .bodyText in BODY_CONTAINS_JQ so the extracted program reads a field gh never returns"
  "5.15-extract|5.15|p_5_15_extract|rename the LESSONS_FILES_JQ constant (LESSONS_FILES_JQ -> LESSONS_FILE_JQ) so the gate's anchored extraction finds no such line -- measured: 'expected exactly one LESSONS_FILES_JQ= line in bin/merge-floor.sh, found 0'"
  "5.15-complete|5.15|p_5_15_complete|replace the files-check's (.files | length) != .changedFiles test with a bare false (address-scoped to the LESSONS_FILES_JQ line only) so a truncated files list is no longer caught -- measured: F2 (files list truncated: changedFiles 3 != files|length 2) returns 'lessons-append' instead of 'incomplete', and F13 (an incomplete list AND a RENAMED file both true) now falls through to the renamed clause, returning 'renamed' instead of 'incomplete'"
  "5.15-renamed|5.15|p_5_15_renamed|neutralise the files-check's RENAMED select (changeType == \"RENAMED\" -> changeType == \"NEVERMATCH\") so a renamed file elsewhere in the list is never caught -- measured: F3 (a RENAMED file present elsewhere in the list) returns 'lessons-append' instead of 'renamed', and F14 (a RENAMED file AND a second .claude/ path both true) now falls through to the not-lessons-only clause, returning 'not-lessons-only' instead of 'renamed'"
  "5.15-casefold|5.15|p_5_15_casefold|delete the 'ascii_downcase | ' pipe stage from the files-check's path-prefix test so a case-varied .claude/ path evades it -- measured: F5 (a case-varied .Claude/ path) returns 'lessons-append' instead of 'not-lessons-only'"
  "5.15-deletions|5.15|p_5_15_deletions|delete the ' or \$c[0].deletions != 0' disjunct from the files-check's add-only test so a LESSONS.md edit that also carries deletions is no longer caught -- measured: F8 (LESSONS.md itself has a deletion) returns 'lessons-append' instead of 'not-add-only', and F16 (LESSONS.md's own deletion AND additions==41 both true) now falls through to the too-large clause, returning 'too-large' instead of 'not-add-only'"
  "5.15-bound|5.15|p_5_15_bound|lower the files-check's too-large threshold from > 40 to > 4 so the 40-line size bound narrows to 4 -- measured: F0 (baseline, 9 additions), F1 (ADDED-type, 8 additions) and F11 (the 40-addition boundary fixture) all now return 'too-large' instead of 'lessons-append'"
  "5.15-precedence|5.15|p_5_15_precedence|swap the files-check's incomplete and renamed clauses (address-scoped to the LESSONS_FILES_JQ line only) so the RENAMED test runs before the file-count test, matching #307 kickback finding 2's own measured survivor -- measured: F13 (an incomplete list AND a RENAMED file both true) returns 'renamed' instead of 'incomplete'; F0-F12 and F14-F16 are unaffected since only F13 makes the incomplete/renamed pair simultaneously true"
  "5.11-trust|5.11|p_5_11_trust|widen the staleness guard's trust list to include NONE (staleness line only) -- measured: the forged-key-from-NONE-author fixture returns the key instead of 'none'"
  "5.11-order|5.11|p_5_11_order|drop the sort_by(.createdAt) clause from the staleness de-dup --jq program (staleness line only) so array order, not recency, picks the winner -- measured: the newest-wins-out-of-array-order fixture returns the older prs=12,14 key instead of the newer prs=12,14,16 key"
  "5.11-shadow|5.11|p_5_11_shadow|delete the inner select((.body // \"\") | contains(\"<!-- harness-staleness:\")) from the candidate array so sort_by/last picks the newest comment of ANY kind -- measured: the newer-keyless-comment-does-not-shadow fixture returns 'none' instead of the staleness key"
  "5.11-key|5.11|p_5_11_key|rename the staleness writer's key-line template only (harness-staleness -> harness-staleness-key) so the checker's round-trip needle no longer selects it -- measured: round-trip reports 'found 0'"
  "5.11-needle|5.11|p_5_11_needle|widen the staleness guard's own contains()/startswith() needles from '<!-- harness-staleness:' to '<!-- harness-' (this file's only '--json comments --jq ' line) -- measured: two fixtures fail together -- audit-marker-without-key now returns the bare '<!-- harness-audit -->' line (it starts with the widened prefix) and cross-marker-escalation-key now returns the durable record's own key line, '<!-- harness-escalation-key: issue=7 stage=plan-revision reason=stalled-dispatch comments=none -->' (its comment now also matches the widened contains()); extraction itself is unaffected because selection is a plain positive match on '--json comments --jq '"
  "5.12-trust|5.12|p_5_12_trust|widen the hold guard's trust list to include NONE (hold line only) -- measured: the forged-key-from-NONE-author fixture returns the key instead of 'none'"
  "5.12-order|5.12|p_5_12_order|drop the sort_by(.createdAt) clause from the hold de-dup --jq program (hold line only) so array order, not recency, picks the winner -- measured: the newest-wins-out-of-array-order fixture returns the older stage=2a key instead of the newer stage=2e key"
  "5.12-shadow|5.12|p_5_12_shadow|delete the inner select((.body // \"\") | contains(\"<!-- harness-hold:\")) from the candidate array so sort_by/last picks the newest comment of ANY kind -- measured: the newer-keyless-comment-does-not-shadow-hold fixture returns 'none' instead of the hold key"
  "5.12-key|5.12|p_5_12_key|rename the hold writer's key-line template only (harness-hold -> harness-hold-key) so the checker's round-trip needle no longer selects it -- measured: round-trip reports 'found 0', same failure mode as 5.11-key"
  "5.12-needle|5.12|p_5_12_needle|widen the hold guard's own contains()/startswith() needles from '<!-- harness-hold:' to '<!-- harness-' (the guard's own line, this file's only such line) -- measured: two fixtures fail together -- audit-comment-without-key now returns the bare '<!-- harness-audit -->' line (it starts with the widened prefix) and cross-marker-staleness-key now returns the staleness note's own key line (its comment now also matches the widened contains()); extraction itself is unaffected since selection is a plain positive match on '--json comments --jq ', not on the harness-hold marker"
  "2.7-pushguard-if-added|2.7|p_2_7_pushguard_if_added|add an \"if\" key to the THIRD (push-guard.sh) handler only, located by the literal substring \"push-guard.sh\" -- measured: \"2.7 hooks/hooks.json structure broken: push-guard.sh's if is 'Bash(git push:*)', expected '-none-';\""
  "2.7-pushguard-missing-script|2.7|p_2_7_pushguard_missing_script|repoint the THIRD handler's command at a nonexistent file, the mirror of p_2_7_boundary_missing_script -- measured: \"2.7 hooks/hooks.json structure broken: command handler(s) resolve to a nonexistent file: .../hooks/nonexistent-push.sh; hooks/*.sh file(s) not registered by any handler: push-guard.sh;\""
  "4.40-extraction|4.40|p_4_40_extraction|rename hooks/push-guard.sh's PUSH_DEFAULT_BRANCH_FALLBACK identifier (characters changed inside the token, not a suffix) so the gate's anchored extraction comes back empty -- measured: \"4.40 hooks/push-guard.sh's PUSH_DEFAULT_BRANCH_FALLBACK= line didn't match (structure changed) — extraction failed\""
  "4.40-template-branch|4.40|p_4_40_template_branch|rewrite BOTH templates/repo-settings.json default-branch deny entries (bare and -C mirror) from main to trunk, so 2.6's bijection stays green -- measured: \"4.40 push-guard vocabulary disagreement: templates/repo-settings.json deny branch(es) not in PUSH_DEFAULT_BRANCH_FALLBACK ('main master'): trunk;\""
  "4.40-prefix-words|4.40|p_4_40_prefix_words|alter one word inside hooks/push-guard.sh's PREFIX_WORDS (stdbuf -> stdbf), so it no longer agrees with hooks/agent-boundary.sh's -- measured: \"4.40 push-guard vocabulary disagreement: PREFIX_WORDS differs between hooks/push-guard.sh (...stdbf...) and hooks/agent-boundary.sh (...stdbuf...);\""
  "4.41-drift|4.41|p_4_41_drift|rewrite startswith to beginswith in bin/find-implementation-work.sh, whose only startswith in executable code is the \$planC filter, so the two scripts' plan-candidate filters disagree -- measured: \"4.41 \$planC plan-candidate-set expression disagrees: bin/find-planning-work.sh has '| (\$trustedC | map(select(.body | startswith(\$m)))) as \$planC', bin/find-implementation-work.sh has '| (\$trustedC | map(select(.body | beginswith(\$m)))) as \$planC'\""
  "4.41-extraction|4.41|p_4_41_extraction|rename the \$planC binding in bin/find-planning-work.sh so the gate's extraction comes back empty -- measured: \"4.41 bin/find-planning-work.sh's or bin/find-implementation-work.sh's '... as \$planC' line didn't match (structure changed) — extraction failed\""
  "4.42-extraction|4.42|p_4_42_extraction|rename hooks/git-c-guard.sh's PATH_ERE identifier to PATH_RE (both declaration and use, characters changed inside the token) so the gate's anchored extraction comes back empty -- measured: \"4.42 hooks/git-c-guard.sh's or hooks/push-guard.sh's PATH_ERE='...' line didn't match (structure changed) — extraction failed\""
  "4.42-drift|4.42|p_4_42_drift|alter one character inside hooks/push-guard.sh's own PATH_ERE value (the digit class [0-9] -> [0-8]), so it no longer agrees with hooks/git-c-guard.sh's -- measured: \"4.42 PATH_ERE predicate disagrees: hooks/git-c-guard.sh has '^([A-Za-z]:/|/|\\.\\./)([A-Za-z0-9._ +-]+/)*[A-Za-z0-9._+-]+-wt-[0-9]+/?\$', hooks/push-guard.sh has '^([A-Za-z]:/|/|\\.\\./)([A-Za-z0-9._ +-]+/)*[A-Za-z0-9._+-]+-wt-[0-8]+/?\$'\""
  "4.44|1.11 4.44|p_4_44|append a line applying no-auto-approve via --label to bin/harness-status.sh; the planted gh command also trips 1.11"
  "4.44-label-add|4.44|p_4_44_label_add|append a forge.sh issue label-add of no-auto-approve to a skill reference"
  "4.49-label-remove|4.49|p_4_49_label_remove|append a forge.sh issue label-remove of the stop label to a skill reference"
  "4.50-label-add|4.50|p_4_50_label_add|append a forge.sh issue label-add of the triaged-held label to a skill reference"
  "5.14-reasons-unread|5.14|p_5_14_reasons_unread|rename degraded_reasons -> degraded_raesons throughout bin/reconcile-ledger.sh (characters swapped, not a suffix) so the script's own read targets a key no fixture sets -- measured: c1, c2, c3, c4, c6, c8, c9, c10, and c11 all collapse to the same 'unspecified' line, and c7 goes silent/rc=0 instead of dying (see the perturbation function's own comment above for the full mechanism)"
  "5.14-status-filter|5.14|p_5_14_status_filter|rewrite the \"status.\" exclusion literal to \"stat_us.\" inside bin/reconcile-ledger.sh's own jq program (characters changed inside the token) so a genuine status.<key> reason no longer matches the exclusion -- measured: c3 (status.-only reasons no longer stay silent) and c4 (both reasons refuse instead of only the planning one) fail"
  "5.14-backstop|5.14|p_5_14_backstop|rewrite the degraded:true equality test from == true to == \"yes\" inside bin/reconcile-ledger.sh so a real JSON true no longer satisfies it -- measured: c5 (a degraded:true document with empty degraded_reasons goes back to silent/rc=0) fails alone"
  "5.14-short-circuit|5.14|p_5_14_short_circuit|locate the degraded-emit block's own end-delimiter comment via awk's index() and insert an early '[ \"\$found\" -eq 1 ] && exit 1' immediately after it in bin/reconcile-ledger.sh, so a run that printed a degraded line exits before the per-issue loop ever runs -- measured: c6 (the degraded line prints, then the per-issue stage-skipped comparison never runs) fails alone"
  "5.14-escline|5.14|p_5_14_escline|delete the escline mapping bin/reconcile-ledger.sh's degraded-lines jq program applies to each refusing entry ('(\$refuse[] | escline)' -> bare '\$refuse[]'), so a refusing entry reaches emit() raw instead of rendered -- measured: c8 (an empty-string reason once again prints as a silently-dropped blank line), c9 (a reason carrying an embedded newline once again splits raw across two lines), c10 (a NUL-only reason is once again silently dropped by bash's command substitution), and c11 (the same NUL-only entry silently dropped out of a two-reason mixed list) all fail"
  "5.16-ledger-guard|5.16|p_5_16_ledger_guard|remove the ' || die \"cannot read ledger file: \$ledger_src\"' clause from bin/reconcile-ledger.sh's ledger read (characters removed from inside the guard, not a suffix appended) so an unreadable ledger path no longer dies -- measured failing set: {5.16} (71 pass, 1 fail)"
  "2.7-cdg-matcher|2.7|p_2_7_cdg_matcher|change the FOURTH (claude-dir-guard.sh) handler's matcher from Bash|Edit|Write|apply_patch to Bash (an awk counter targeting the FIRST of the two identical occurrences) -- measured: \"2.7 hooks/hooks.json structure broken: claude-dir-guard.sh's matcher is 'Bash', expected 'Bash|Edit|Write|apply_patch';\""
  "2.7-plg-matcher|2.7|p_2_7_plg_matcher|change the FIFTH (planner-guard.sh) handler's matcher from Bash|Edit|Write|apply_patch to Bash (an awk counter targeting the SECOND of the two identical occurrences, leaving claude-dir-guard.sh's own matcher untouched) -- measured: \"2.7 hooks/hooks.json structure broken: planner-guard.sh's matcher is 'Bash', expected 'Bash|Edit|Write|apply_patch';\""
  "4.45-drift|4.45|p_4_45_drift|alter one character inside hooks/claude-dir-guard.sh's own AGENT_TYPES_VERIFIER value (characters changed inside the token, not a suffix) so it no longer agrees with hooks/agent-boundary.sh's -- measured: \"4.45 AGENT_TYPES_* vocabulary disagrees: hooks/agent-boundary.sh has AGENT_TYPES_IMPLEMENTER='implementer trail-blazer-flow:implementer' AGENT_TYPES_VERIFIER='verifier trail-blazer-flow:verifier', hooks/claude-dir-guard.sh has AGENT_TYPES_IMPLEMENTER='implementer trail-blazer-flow:implementer' AGENT_TYPES_VERIFIER='verifier trail-blazer-flow:verifer'\" (72 pass, 1 fail)"
  "4.45-extraction|4.45|p_4_45_extraction|rename hooks/claude-dir-guard.sh's AGENT_TYPES_IMPLEMENTER identifier throughout so the gate's anchored extraction comes back empty -- measured: \"4.45 hooks/agent-boundary.sh's or hooks/claude-dir-guard.sh's AGENT_TYPES_IMPLEMENTER= or AGENT_TYPES_VERIFIER= line didn't match (structure changed) — extraction failed\" (72 pass, 1 fail)"
  "4.46-extraction|4.46|p_4_46_extraction|rename HARNESS_RECORD_MARKERS to HARNESS_RECORD_MARKS throughout bin/find-planning-work.sh (both the declaration and its --arg use site, characters removed inside the token, not a suffix) so the gate's anchored extraction comes back empty -- measured: \"4.46 bin/find-planning-work.sh's or bin/find-implementation-work.sh's HARNESS_RECORD_MARKERS=\"...\" block didn't match (structure changed) — extraction failed\" (74 pass, 1 fail)"
  "4.46-drift|4.46|p_4_46_drift|alter one character inside bin/find-implementation-work.sh's own HARNESS_RECORD_MARKERS block (its \$VERDICT_MARKER middle line, anchored to the whole line — now bare, with no trailing quote, since #309 added a third line ending in \$ESCALATION_MARKER\" — so the standalone VERDICT_MARKER declaration and its other use site are untouched), so it no longer agrees with bin/find-planning-work.sh's -- measured: \"4.46 HARNESS_RECORD_MARKERS declaration disagrees: bin/find-planning-work.sh has 'HARNESS_RECORD_MARKERS=\"\$AUDIT_MARKER|\$VERDICT_MARKER|\$ESCALATION_MARKER\"|', bin/find-implementation-work.sh has 'HARNESS_RECORD_MARKERS=\"\$AUDIT_MARKER|\$VERDICT_MARKR|\$ESCALATION_MARKER\"|'\" (74 pass, 1 fail)"
  "4.47|4.47|p_4_47|rename the orphan-notice marker in cleanup-after-merge.sh so the script and the docs disagree -- measured: \"4.47 '<!-- harness-orphan-notice: PR #' missing from: bin/cleanup-after-merge.sh\" (76 pass, 1 fail)"
  "4.48-disagree|4.48|p_4_48_disagree|alter one character inside bin/harness-status.sh's own ESCALATION_LABEL value (characters changed inside the token, not a suffix) so it no longer agrees with bin/find-planning-work.sh's and bin/find-implementation-work.sh's byte-identical declarations -- measured: \"4.48 ESCALATION_LABEL disagrees: bin/find-planning-work.sh='needs-human' bin/find-implementation-work.sh='needs-human' bin/harness-status.sh='needs-huamn'\" (74 pass, 1 fail)"
  "4.48-not-created|4.6 4.48|p_4_48_not_created|rename the label inside bin/setup-labels.sh's create_or_update call only (characters changed inside the token, not a suffix), so the value the three ESCALATION_LABEL declarations agree on is no longer among the labels setup-labels.sh creates -- measured: 4.6's pre-existing label bijection ALSO fails (the same edit removes 'needs-human' from what setup-labels.sh creates while bin/check-harness.sh's doctor loop still requires it) alongside \"4.48 ESCALATION_LABEL ('needs-human') is not among the labels bin/setup-labels.sh creates\" (73 pass, 2 fail)"
  "4.48-missing-token|4.48|p_4_48_missing_token|delete the --without-label \"\$ESCALATION_LABEL\" token from exactly ONE of the forge intent lines in bin/find-planning-work.sh (the needs_initial_plan query, the first/non-retry two-space-indented occurrence only, distinguished from its byte-identical four-space-indented retry duplicate by indentation) -- measured: \"4.48 1 of N discovery query lines lack the escalation exclusion\""
  "4.48-missing-token-masked|4.48|p_4_48_missing_token_masked|the identical missing-token edit as 4.48-missing-token, PLUS one appended comment line carrying the token elsewhere in bin/find-planning-work.sh (non-vacuity: the extraction counts the token within the extracted query lines only, so the comment cannot stand in for the deleted occurrence) -- measured: the same \"discovery query lines lack the escalation exclusion\" message"
  "4.48-missing-impl-token|4.48|p_4_48_missing_impl_token|delete the --without-label \"\$ESCALATION_LABEL\" token from the first (four-space-indented) forge intent line of bin/find-implementation-work.sh, the ready query -- the same \"discovery query lines lack the escalation exclusion\" message"
  "4.48-missing-search-token|4.48|p_4_48_missing_search_token|append a --search \" line lacking the -label:\$ESCALATION_LABEL token to bin/find-implementation-work.sh, the --search kind of the same check -- the same \"discovery query lines lack the escalation exclusion\" message"
  "4.48-forge-extraction|4.48|p_4_48_forge_extraction|misspell --state in bin/find-planning-work.sh's intent lines so it yields no query line of either kind (the per-script floor: the other script's intent lines alone must not let the check pass) -- \"no discovery query lines ... found in: bin/find-planning-work.sh (structure changed)\""
  "4.48-no-skill-mention|4.48|p_4_48_no_skill_mention|replace every occurrence of 'needs-human' in skills/issue-implementer/SKILL.md with a near-miss spelling (characters changed inside the token, not a suffix) -- measured: \"4.48 ESCALATION_LABEL value ('needs-human') not found in skills/issue-implementer/SKILL.md\" (74 pass, 1 fail)"
  "4.49-drift|4.49|p_4_49_drift|alter one character inside bin/harness-stop.sh's own STOP_LABEL value (characters changed inside the token, not a suffix) so it is no longer among the labels bin/setup-labels.sh creates -- measured: \"4.49 STOP_LABEL ('harness-stpo') is not among the labels bin/setup-labels.sh creates\" (75 pass, 1 fail)"
  "4.49-extraction|4.49|p_4_49_extraction|rename STOP_LABEL to STOP_LBEL throughout bin/harness-stop.sh (both the declaration and its usage()-text use site) so the gate's anchored extraction comes back empty -- measured: \"4.49 bin/harness-stop.sh's STOP_LABEL=\\\"...\\\" line didn't match (structure changed) — extraction failed\" (75 pass, 1 fail)"
  "4.49-applied|1.9 1.11 4.49|p_4_49_applied|append 'gh issue edit 1 --add-label harness-stop' to bin/harness-status.sh — the same bare unguarded write also trips the gh-issue-write scan (1.9) and the call scan (1.11)"
  "4.50-extraction|4.50|p_4_50_extraction|rename TRIAGED_HELD_LABEL to TRIAGED_HELD_LBEL throughout bin/harness-status.sh (both the declaration and its list_followups() use site) so the gate's anchored extraction comes back empty -- measured: \"4.50 bin/harness-status.sh's TRIAGED_HELD_LABEL=\\\"...\\\" line didn't match (structure changed) — extraction failed\" (77 pass, 1 fail)"
  "4.50-drift|4.50|p_4_50_drift|alter one character inside bin/harness-status.sh's own TRIAGED_HELD_LABEL value (characters changed inside the token, not a suffix) so it is no longer among the labels bin/setup-labels.sh creates -- measured: \"4.50 TRIAGED_HELD_LABEL ('triaged-hled') is not among the labels bin/setup-labels.sh creates\" (77 pass, 1 fail)"
  "4.50-missing-token|4.50|p_4_50_missing_token|delete the --without-label \"\$TRIAGED_HELD_LABEL\" token from list_followups()'s own forge intent line in bin/harness-status.sh, the only '--label no-plan' intent line in that script -- \"4.50 1 of 1 held-follow-up query lines in bin/harness-status.sh lack the triaged-held exclusion\""
  "4.50-missing-search-token|4.50|p_4_50_missing_search_token|append a --search \" line naming 'is:issue label:no-plan' without the -label:\$TRIAGED_HELD_LABEL token to bin/harness-status.sh, the --search kind of clause (c) -- \"4.50 1 of 2 held-follow-up query lines in bin/harness-status.sh lack the triaged-held exclusion\""
  "4.50-applied|1.9 1.11 4.50|p_4_50_applied|append 'gh issue edit 1 --add-label triaged-held' to bin/harness-status.sh — the same bare unguarded write also trips the gh-issue-write scan (1.9) and the call scan (1.11)"
  "4.51-extraction|4.51|p_4_51_extraction|rename STOP_ROUTE_PREFIX to STOP_ROUTE_PREFX throughout bin/harness-status.sh (both the declaration and its jq --arg use site) so the gate's anchored extraction comes back empty -- measured: \"4.51 a STOP_*_PREFIX or STOP_STATE_{SET,CLEAR,UNKNOWN} declaration didn't match (structure changed) in bin/harness-status.sh — extraction failed\" (78 pass, 1 fail)"
  "4.51-drift|4.51|p_4_51_drift|alter one character inside bin/harness-status.sh's own STOP_STATE_UNKNOWN value (characters removed inside the token, not a suffix) so the stop=<state> concatenation no longer appears as a fixed string in bin/harness-stop.sh -- measured: \"4.51 bin/harness-stop.sh is missing one or more of bin/harness-status.sh's own stop-grammar tokens as fixed strings: 'stop=unkown'\" (78 pass, 1 fail)"
  "4.52-token-without-record|4.52|p_4_52_token_without_record|append a '# mutant:ghost' comment to dev/planning-tests.sh: a comment-side token with no dev/mutants/*.json record naming it"
  "4.52-record-without-token|4.52|p_4_52_record_without_token|add a well-formed 'ghost-record' record (suite dev/planning-tests.sh) to dev/mutants/planning-tests.json via jq into a temp file then cat back: a registry-side record with no citing comment"
  "4.52-noncomment-token||p_4_52_noncomment_token|control: a plain (non-comment) variable assignment containing the substring 'mutant:ghost' — assertion 4.52's comment-line-scoped extraction must not be tripped by it"
  "4.53-unguarded-tool|4.53|p_4_53_unguarded_tool|append MultiEdit to agents/implementer.md's tools: line without touching GUARDED_TOOLS: a tool on a role's tools: line that is neither guarded nor exempt"
  "4.53-stale-guard|4.53|p_4_53_stale_guard|append NotebookEdit to hooks/claude-dir-guard.sh's own GUARDED_TOOLS value without either role ever gaining that tool: a GUARDED_TOOLS member on neither role's tools: line"
  "4.53-extraction|4.53|p_4_53_extraction|rename GUARDED_TOOLS to GUARDED_TOLS throughout hooks/claude-dir-guard.sh so the gate's anchored extraction comes back empty"
  "4.54-not-created|4.6 4.54|p_4_54_not_created|alter characters inside the building label name on bin/setup-labels.sh's create_or_update line: the label is no longer created while the doctor loop still names it"
  "4.54-search-reader|1.11 4.54|p_4_54_search_reader|append a gh issue list --search with a label:building qualifier to bin/harness-status.sh: a search-qualifier reader in bin/"
  "4.54-filter-reader-skill|4.54|p_4_54_filter_reader_skill|append a gh issue list --label building filter to skills/issue-implementer/references/worktree-mode.md: a list-filter reader in a skill reference"
  "4.54-quoted-literal|4.54|p_4_54_quoted_literal|append x=\"building\" to bin/harness-status.sh: a quoted label-name literal in a script"
  "4.54-sweep-reworded|4.54|p_4_54_sweep_reworded|respell the step-0 sweep line's filter as -l in skills/issue-implementer/SKILL.md: the sanctioned whole line no longer appears, so the exemption is dead (clause (d) only)"
  "4.54-sweep-duplicated|4.54|p_4_54_sweep_duplicated|append a second copy of the sanctioned sweep line to skills/issue-implementer/SKILL.md: the exemption covers exactly one line (clause (d) only)"
  "4.54-reader-in-sweep-file|4.54|p_4_54_reader_in_sweep_file|append a --label building reader to skills/issue-implementer/SKILL.md itself: the exemption is the sanctioned whole line, not the file"
  "4.54-sanctioned-elsewhere|4.54|p_4_54_sanctioned_elsewhere|append the sanctioned sweep line to skills/issue-implementer/references/worktree-mode.md: the exemption holds only in skills/issue-implementer/SKILL.md"
  "4.54-setter-control||p_4_54_setter_control|control: append the building setter shapes (--remove-label, issue label-add, issue label-remove) to worktree-mode.md; no 4.54 clause may flag a setter"
)

# ---------------------------------------------------------------------------------------------
# run_case NAME EXPECTED PERTURB DESC — returns 0 on pass, 1 on fail: the verdict is a function
# result, not a counter side effect. case_ok/case_bad still print their own PASS/FAIL line and
# still increment the $pass/$fail globals, but since #336 those increments happen inside
# dispatch_case's own backgrounded child and are therefore inert there — the parent's $pass/$fail
# are instead advanced by collect_case (called from print_ready), which reads each case's verdict
# file back (see below).
run_case() {
  local name="$1" expected="$2" perturb="$3" desc="$4"
  local dir out observed exp_norm obs_norm literal_ok eid diag
  # mutant:383-fn-selfcheck-tests — renames a row's perturbation function in a scratch copy of
  #   this suite; this declare -F guard must report that row FAIL naming the missing function,
  #   instead of a silent PASS a control row (empty expected set) would otherwise get when its
  #   perturbation never runs and the fresh copy stays pristine.
  if [ "$perturb" != "none" ] && ! declare -F "$perturb" >/dev/null 2>&1; then
    case_bad "$name" "$desc"
    echo "    perturbation function '$perturb' is not defined (deleted or renamed?) — this case never ran"
    return 1
  fi
  dir="$(fresh_copy "$name")"
  if [ "$perturb" != "none" ]; then
    "$perturb" "$dir"
  fi
  run_gate "$dir"
  out="$gate_out"
  observed="$(fail_ids "$out")"
  exp_norm="$(normalize_ids "$expected")"
  obs_norm="$(normalize_ids "$observed")"

  local ok=1
  [ "$exp_norm" = "$obs_norm" ] || ok=0
  if [ -z "$exp_norm" ]; then
    [ "$gate_rc" -eq 0 ] || ok=0
  else
    [ "$gate_rc" -eq 1 ] || ok=0
    literal_ok=0
    for eid in $exp_norm; do
      # Here-string, not a `printf` writer piped into `grep`'s quiet mode (#255): that early-exit
      # reader exits on its first match, which can send the printf writer SIGPIPE and, under this
      # file's `set -uo pipefail` (line 75), turn a genuine MATCH into a reported pipeline failure
      # (CI run 34268473009 caught this exact line: "printf: write error: Broken pipe" immediately
      # before a spurious FAIL). `<<<"$out"` is fed to grep directly — no writer process, so no
      # SIGPIPE is possible — and appends exactly one trailing newline, the same as the piped
      # printf did, so grep's regex/quiet semantics are unchanged.
      grep -qE "^  FAIL  ${eid} " <<<"$out" && { literal_ok=1; break; }
    done
    [ "$literal_ok" -eq 1 ] || ok=0
  fi

  if [ "$ok" -eq 1 ]; then
    case_ok "$name" "$desc"
  else
    case_bad "$name" "$desc"
    echo "    expected: {$exp_norm}  observed: {$obs_norm}  rc=$gate_rc"
    printf '%s\n' "$out" | grep '^  FAIL  ' | sed 's/^/    /'
    # #255 — bounded diagnostics: surface any gate-emitted line that is NEITHER a "  PASS  "/
    # "  FAIL  " line NOR one of the gate's own "=="/"--" banners NOR blank, so a shell-level
    # diagnostic (e.g. the SIGPIPE-under-pipefail broken-pipe message CI run 34268473009 caught,
    # which today's `case_bad`/FAIL-line dump above would silently discard) reaches this harness's
    # own output. Bounded to 40 lines via a full-consumption `sed -n '1,40p'` (never `head`),
    # printed only when non-empty.
    diag="$(grep -vE '^(  (PASS|FAIL)  |==|--)' <<<"$out" | grep -v '^[[:space:]]*$')"
    if [ -n "$diag" ]; then
      printf '%s\n' "$diag" | sed -n '1,40p' | sed 's/^/    | /'
    fi
  fi
  [ "$ok" -eq 1 ]
}

# dispatch_case IDX NAME EXPECTED PERTURB DESC — runs one case as a background child (always
# invoked as `dispatch_case ... &`, even at jobs=1 — see the pool scheduler below, launched from
# launch_case). FIRST statement: `trap - EXIT`, unconditionally (see the file header's concurrency
# comment for why this insurance line stays even though sheet B1 measured it isn't required for
# correctness). Then a harness-internal fault hook, read from SELFCHECK_TESTS_FAULT (self-tests
# only; no case-table perturbation ever sets this): "die:<name>" exits before any work at all, so
# this case writes neither an .out/.err file nor a .verdict; "slow:<name>" sleeps 2 seconds before
# running the case, inverting completion order without changing the case's own outcome;
# "refill:<waiter>:<starter>" is a third, test-only form for harness-pool-refill (below): when NAME
# is <waiter>, this case polls for $resdir/refill-started in bounded `sleep 0.1` slices (exiting 9,
# leaving no verdict, if it never appears within the bound) before running its case normally; when
# NAME is <starter>, this case writes that one marker file — always under this script's single
# `mktemp -d` root, alongside every other per-case result file — then runs its case normally. No
# case name contains ':', so the two colon-delimited fault forms never collide with a case's own
# name. run_case's stdout and stderr are captured to SEPARATE files (never `2>&1` — a merged stream
# could never prove a stream-specific claim like "usage on stderr" — LESSON 2026-09-08b), and the
# verdict ("pass"/"fail") is written to $IDX.verdict as the LAST action, so a child that dies
# mid-run leaves that file absent rather than half-written.
dispatch_case() {
  trap - EXIT
  local idx="$1" name="$2" expected="$3" perturb="$4" desc="$5"
  local fault="${SELFCHECK_TESTS_FAULT:-}"
  local waited
  case "$fault" in
    "die:$name") exit 9 ;;
    "slow:$name") sleep 2 ;;
    "refill:$name:"*)
      waited=0
      while [ ! -e "$resdir/refill-started" ]; do
        [ "$waited" -lt 600 ] || exit 9
        sleep 0.1
        waited=$((waited+1))
      done
      ;;
    "refill:"*":$name")
      : > "$resdir/refill-started"
      ;;
  esac
  run_case "$name" "$expected" "$perturb" "$desc" > "$resdir/$idx.out" 2> "$resdir/$idx.err"
  local rc=$?
  if [ "$rc" -eq 0 ]; then
    printf 'pass' > "$resdir/$idx.verdict"
  else
    printf 'fail' > "$resdir/$idx.verdict"
  fi
}

# Pool scheduler state (#472): plain indexed arrays (no declare -A), one entry per enqueued case,
# 1-based and keyed by case_no (also each case's result-file stem). job_name/job_expected/
# job_perturb/job_desc hold each case's own dispatch_case arguments; job_state[idx] moves
# "pending" -> "running" -> "done". next_launch is the lowest not-yet-launched index; next_print is
# the lowest not-yet-printed index. slot_idx/slot_pid track which case (if any) occupies each of
# the $jobs slots. n_jobs is set once, after the case table's enqueue loop below finishes, to the
# highest case_no enqueued (0 when no case row is enqueued: a filter that matches only self-tests,
# e.g. "harness-dead", or a shard that takes no row).
case_no=0
n_jobs=0
next_launch=1
next_print=1
running=0
reaped=0
slot_idx=()
slot_pid=()
job_name=()
job_expected=()
job_perturb=()
job_desc=()
job_state=()

# launch_case IDX SLOT — forks dispatch_case for job IDX into slot SLOT, records its pid, and
# marks the job running.
launch_case() {
  local idx="$1" slot="$2"
  dispatch_case "$idx" "${job_name[$idx]}" "${job_expected[$idx]}" "${job_perturb[$idx]}" "${job_desc[$idx]}" &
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

# mutant:472-sct-noverdict — collapsing collect_case's no-verdict arm to an unconditional pass
# makes a dead child counted as a silent pass instead of a reported FAIL; harness-dead-case is the
# only self-test this trips (harness-accounting stays clean, since the mutation misclassifies a
# verdict rather than dropping one from the pass+fail total).
# harness-dead-case (#336) — proves a child that dies without writing a verdict is reported as a
# FAIL naming the case and the missing-verdict wording, never silently omitted from the totals.
# Runs a real, nested invocation of THIS SAME script (SELFCHECK_TESTS_JOBS=2, a die: fault on
# exactly one matched case — "1.1-hooks" matches exactly one case row and no self-test) and
# pins its stdout+rc. The die fault exits before any gate ever runs, so this nested run costs
# essentially nothing. See the file header's "what these self-tests do NOT prove" note: this
# covers one injected death mode only, never every real death mode. This self-test is also the
# ONLY thing pinning reap_slots' own `! kill -0` half (a dead pid, the other way besides a
# .verdict file that a slot is recognized as finished): no registry record exercises it, because
# removing only that clause makes a dead child's slot never reap and this self-test's own nested
# run hang instead of failing fast — the only symptom of that regression is a CI job timeout, the
# same gap as the driver's own reap_slots, whose kill -0 half no drv-* record mutates either.
run_deadcase_selftest() {
  local out rc bad
  out="$(SELFCHECK_TESTS_JOBS=2 SELFCHECK_TESTS_FAULT="die:1.1-hooks" bash "$root/dev/selfcheck-tests.sh" 1.1-hooks 2>&1)"
  rc=$?
  bad=""
  [ "$rc" -eq 1 ] || bad="$bad rc: expected 1, got $rc;"
  grep -qE '^  FAIL  1\.1-hooks ' <<<"$out" || bad="$bad missing the '  FAIL  1.1-hooks ' line;"
  grep -qF -- "produced no verdict" <<<"$out" || bad="$bad missing the no-verdict wording;"
  grep -qF -- "== summary: 0 pass, 1 fail ==" <<<"$out" || bad="$bad missing footer '== summary: 0 pass, 1 fail ==';"
  if [ -z "$bad" ]; then
    case_ok "harness-dead-case" "a child that dies without writing a verdict (SELFCHECK_TESTS_FAULT=die:<case>) is reported as a FAIL naming the case, never silently omitted from the totals"
  else
    case_bad "harness-dead-case" "a child that dies without writing a verdict (SELFCHECK_TESTS_FAULT=die:<case>) is reported as a FAIL naming the case, never silently omitted from the totals"
    echo "    $bad"
    printf '%s\n' "$out" | sed -n '1,40p' | sed 's/^/    | /'
  fi
}

# mutant:472-sct-order — moving the print call from print_ready into reap_slots (and turning
# print_ready's own call into a no-op) makes cases print at reap time, in completion order, instead
# of declared order; harness-order is the only self-test this trips.
# harness-order (#336) — proves declared order, not completion order, decides the PASS/FAIL line
# sequence and the totals. Runs a nested invocation (SELFCHECK_TESTS_JOBS=2, a slow: fault on the
# FIRST of exactly three cases the "1.7" filter matches, in declared order 1.7 / 1.7-dev /
# 1.7-comment) and extracts the case-name sequence from the "  PASS  "/"  FAIL  " lines, requiring
# it to equal the declared order even though the delayed case finishes last among its own pool
# slot-mates. Covers one injected inversion only — see the file header's "what these self-tests do
# NOT prove" note.
run_order_selftest() {
  local out rc seq expected_seq bad
  out="$(SELFCHECK_TESTS_JOBS=2 SELFCHECK_TESTS_FAULT="slow:1.7" bash "$root/dev/selfcheck-tests.sh" 1.7 2>&1)"
  rc=$?
  seq="$(printf '%s\n' "$out" | sed -n -E 's/^  (PASS|FAIL)  ([^ ]*) .*/\2/p' | tr '\n' ' ' | sed 's/[[:space:]]*$//')"
  expected_seq="1.7 1.7-dev 1.7-comment"
  bad=""
  [ "$rc" -eq 0 ] || bad="$bad rc: expected 0, got $rc;"
  [ "$seq" = "$expected_seq" ] || bad="$bad case-name sequence: expected '$expected_seq', got '$seq';"
  grep -qF -- "== summary: 3 pass, 0 fail ==" <<<"$out" || bad="$bad missing footer '== summary: 3 pass, 0 fail ==';"
  if [ -z "$bad" ]; then
    case_ok "harness-order" "declared order, not completion order, decides the PASS/FAIL line sequence and the totals (SELFCHECK_TESTS_FAULT=slow:<case> delays the first-declared case past its pool-mate)"
  else
    case_bad "harness-order" "declared order, not completion order, decides the PASS/FAIL line sequence and the totals (SELFCHECK_TESTS_FAULT=slow:<case> delays the first-declared case past its pool-mate)"
    echo "    $bad"
    printf '%s\n' "$out" | sed -n '1,40p' | sed 's/^/    | /'
  fi
}

# mutant:472-sct-barrier — adding a guard at the top of fill_slots that refuses to launch anything
# while any slot is still running restores barrier-wave behaviour; harness-pool-refill's waiter
# times out with no verdict, since the slot 1.7-dev frees is never refilled while 1.7 is still
# polling.
# harness-pool-refill (#472) — proves a freed slot is refilled by a later-declared case rather than
# waiting for the whole batch to drain, using a marker file, not a clock. Runs a nested invocation
# (SELFCHECK_TESTS_JOBS=2, filter "1.7", matching exactly the three cases 1.7 / 1.7-dev /
# 1.7-comment) with SELFCHECK_TESTS_FAULT="refill:1.7:1.7-comment": 1.7 (the waiter) and 1.7-dev
# fill both slots; 1.7-dev finishes at once and frees a slot. Under a pool, 1.7-comment starts in
# that freed slot and writes the marker while 1.7 is still polling for it, so 1.7 sees the marker
# and finishes normally. Under barrier waves, 1.7-comment could not start until 1.7's own wave
# ended, so 1.7 would time out with no verdict instead — the pass path therefore has no wall-clock
# threshold of its own; only the waiter's bounded poll (600 slices of sleep 0.1, comfortably above
# one gate run even under a loaded runner) ends the regression path. This self-test deliberately
# does not check the PASS/FAIL line sequence — harness-order already owns that — which keeps each
# record's own failing set crisp.
run_refill_selftest() {
  local out rc bad
  out="$(SELFCHECK_TESTS_JOBS=2 SELFCHECK_TESTS_FAULT="refill:1.7:1.7-comment" bash "$root/dev/selfcheck-tests.sh" 1.7 2>&1)"
  rc=$?
  bad=""
  [ "$rc" -eq 0 ] || bad="$bad rc: expected 0, got $rc;"
  grep -qF -- "== summary: 3 pass, 0 fail ==" <<<"$out" || bad="$bad missing footer '== summary: 3 pass, 0 fail ==';"
  grep -qF -- "produced no verdict" <<<"$out" && bad="$bad output contains 'produced no verdict' — the waiter's freed slot was not refilled in time;"
  if [ -z "$bad" ]; then
    case_ok "harness-pool-refill" "a freed slot is refilled by a later-declared case rather than waiting for the whole batch to drain (SELFCHECK_TESTS_FAULT=refill:<waiter>:<starter>)"
  else
    case_bad "harness-pool-refill" "a freed slot is refilled by a later-declared case rather than waiting for the whole batch to drain (SELFCHECK_TESTS_FAULT=refill:<waiter>:<starter>)"
    echo "    $bad"
    printf '%s\n' "$out" | sed -n '1,40p' | sed 's/^/    | /'
  fi
}

# shard_run SPEC FILTER — one nested, one-job run of THIS SAME script with SELFCHECK_TESTS_SHARD set
# to SPEC. Leaves its stdout in $shard_out, its stderr in $shard_err (kept apart, so the malformed
# specs can pin which stream carries the message), its exit status in $shard_rc, and the case names
# of its PASS/FAIL lines, space-separated in order, in $shard_seq.
shard_run() {
  shard_out="$(SELFCHECK_TESTS_JOBS=1 SELFCHECK_TESTS_SHARD="$1" bash "$root/dev/selfcheck-tests.sh" "$2" 2>"$tmpbase/shard.err")"
  shard_rc=$?
  shard_err="$(cat "$tmpbase/shard.err")"
  shard_seq="$(printf '%s\n' "$shard_out" | sed -n -E 's/^  (PASS|FAIL)  ([^ ]*) .*/\2/p' | tr '\n' ' ' | sed 's/[[:space:]]*$//')"
}

# shard_expect SPEC FILTER NAMES LINE [FOOTER] — one shard_run that must run exactly NAMES in that
# order and print LINE as a whole line (an empty LINE means: no shard line at all). With FOOTER, it
# must also exit 0 and print FOOTER as a whole line; without it, no verdict is judged, for a run
# that executes another self-test, whose own verdict is that self-test's business. Appends what
# differs to $shard_bad.
shard_expect() {
  shard_run "$1" "$2"
  [ "$shard_seq" = "$3" ] || shard_bad="$shard_bad '$1' $2: ran '$shard_seq', expected '$3';"
  if [ -n "$4" ]; then
    grep -qxF -- "$4" <<<"$shard_out" || shard_bad="$shard_bad '$1' $2: missing line '$4';"
  else
    grep -qF -- "selfcheck-tests: shard" <<<"$shard_out" && shard_bad="$shard_bad '$1' $2: printed a shard line;"
  fi
  [ -n "${5:-}" ] || return 0
  [ "$shard_rc" -eq 0 ] || shard_bad="$shard_bad '$1' $2: rc $shard_rc;"
  grep -qxF -- "$5" <<<"$shard_out" || shard_bad="$shard_bad '$1' $2: missing footer '$5';"
}

# mutant:728-sct-shard-last — in_shard's remainder is taken without the offset of one, so the last
# shard of any split never matches and its work items run in no shard.
# harness-shard (#728) — proves SELFCHECK_TESTS_SHARD splits the matched work items with none lost
# or repeated: the filter "1.7" (case rows 1.7, 1.7-dev, 1.7-comment) and the filter "harness-dead"
# (one self-test, so one shard of two is left empty), an empty value behaving as unset, and each
# malformed spec exiting 2 with nothing on stdout. The nested runs use one job, so nothing here
# depends on the pool's ordering or refilling, which the self-tests above own.
run_shard_selftest() {
  local spec desc
  shard_bad=""
  desc="SELFCHECK_TESTS_SHARD=<i>/<n> runs each matched work item in exactly one shard, and a malformed value exits 2 before any case"
  shard_expect "1/2" 1.7 "1.7 1.7-comment" "== selfcheck-tests: shard 1/2: 2 of 3 cases ==" "== summary: 2 pass, 0 fail =="
  shard_expect "2/2" 1.7 "1.7-dev" "== selfcheck-tests: shard 2/2: 1 of 3 cases ==" "== summary: 1 pass, 0 fail =="
  shard_expect "1/2" harness-dead "harness-dead-case" "== selfcheck-tests: shard 1/2: 1 of 1 cases =="
  shard_expect "2/2" harness-dead "" "== selfcheck-tests: shard 2/2: 0 of 1 cases ==" "== summary: 0 pass, 0 fail =="
  shard_expect "" harness-dead "harness-dead-case" ""
  for spec in 0/2 3/2 2 1/2/3 a/2 01/2; do
    shard_run "$spec" 1.7
    [ "$shard_rc" -eq 2 ] || shard_bad="$shard_bad '$spec': rc $shard_rc, expected 2;"
    [ -z "$shard_out" ] || shard_bad="$shard_bad '$spec': printed on stdout;"
    grep -qF -- "SELFCHECK_TESTS_SHARD must be <i>/<n>" <<<"$shard_err" || shard_bad="$shard_bad '$spec': no message on stderr;"
  done
  if [ -z "$shard_bad" ]; then
    case_ok "harness-shard" "$desc"
  else
    case_bad "harness-shard" "$desc"
    echo "    $shard_bad"
  fi
}

# ---------------------------------------------------------------------------------------------
matched=0
selected=0

for row in "${cases[@]}"; do
  name="${row%%|*}"
  matches_filter "$name" || continue
  matched=$((matched+1))
  in_shard "$matched" || continue
  selected=$((selected+1))
  rest="${row#*|}"
  expected="${rest%%|*}"
  rest="${rest#*|}"
  perturb="${rest%%|*}"
  desc="${rest#*|}"
  case_no=$((case_no+1))
  job_name[$case_no]="$name"
  job_expected[$case_no]="$expected"
  job_perturb[$case_no]="$perturb"
  job_desc[$case_no]="$desc"
  job_state[$case_no]=pending
done
n_jobs=$case_no
run_pool

# run_selftest NAME FN — counts the self-test NAME as one more matched work item when the filter
# matches it, and runs FN when that item falls in this run's shard.
run_selftest() {
  matches_filter "$1" || return 0
  matched=$((matched+1))
  in_shard "$matched" || return 0
  selected=$((selected+1))
  "$2"
}

run_selftest "harness-dead-case" run_deadcase_selftest
run_selftest "harness-order" run_order_selftest
run_selftest "harness-pool-refill" run_refill_selftest
run_selftest "harness-shard" run_shard_selftest

if [ "$matched" -eq 0 ]; then
  echo "no case name contains '$filter'"
  exit 1
fi

accounting_bad=0
if [ "$((pass+fail))" -ne "$selected" ]; then
  echo "  FAIL  harness-accounting — pass ($pass) + fail ($fail) = $((pass+fail)), expected $selected selected work items; a case vanished from the totals"
  runlog_fail harness-accounting
  accounting_bad=1
fi

echo
[ -z "$shard_n" ] || echo "== selfcheck-tests: shard $shard_i/$shard_n: $selected of $matched cases =="
echo "== summary: $pass pass, $fail fail =="
runlog_end
if [ "$fail" -gt 0 ] || [ "$accounting_bad" -eq 1 ]; then
  exit 1
fi
exit 0
