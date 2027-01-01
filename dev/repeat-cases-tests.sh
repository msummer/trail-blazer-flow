#!/usr/bin/env bash
#
# repeat-cases-tests.sh — fixture harness for dev/repeat-cases.sh (#789) and for the local suite log,
# dev/local/run-log.sh (#826).
#
# Usage: bash dev/repeat-cases-tests.sh [name-filter] — same output contract as dev/stop-tests.sh:
# one PASS/FAIL line per case, a `== summary: N pass, M fail ==` footer, exit 0 iff nothing failed;
# a filter with no match exits 1. The name-filter is a substring of case names; "=<name>" runs
# exactly the case with that name.
#
# Most cases build a throwaway git repo under one `mktemp -d` root, holding a copy of this
# checkout's dev/repeat-cases.sh and a small synthetic suite whose cases log each run to the repo's
# runs.log, then change the suite and run the copy. HOME and the git config are isolated. The
# synthetic suites are written with printf, so that this file's only line reading "cases=(" is its
# own table. Where the time budget matters a stub `date` reads a clock that the fixture's cases
# advance, so no verdict there depends on real time. The exact-* cases run the real suites of this
# checkout, and real-select copies them into a fixture repo. The runlog-* cases run copies of
# dev/local/run-log.sh beside synthetic suites, or real suites with one case each, over links to this
# checkout where a suite has to be changed; each sets or unsets TBF_RUN_LOG and CI for the run it
# checks, and where seconds are checked a stub `date` gives both readings.
#
# needle_required NAME NEEDLE (#262) — guards every needle-taking helper: an empty NEEDLE would
# match everything, so it fails the case instead.
set -uo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"

# The local suite log (#826): one line for this run.
. "$root/dev/local/run-log.sh"
runlog_start "$@"
filter="${1:-}"
# matches_filter NAME: "=<name>" selects exactly that case; anything else is a substring match.
matches_filter() {
  case "$filter" in
    =*) [ "$1" = "${filter#=}" ] ;;
    *) case "$1" in *"$filter"*) return 0 ;; *) return 1 ;; esac ;;
  esac
}

# Settings of the caller's own must reach neither the script under test nor a real suite.
for var in $(compgen -e); do
  case "$var" in REPEAT_CASES_*|*_TESTS_SHARD) unset "$var" ;; esac
done
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE

tmpbase="$(mktemp -d)"
cleanup() {
  if [ -n "$tmpbase" ] && [ -d "$tmpbase" ]; then
    rm -rf "$tmpbase"
  fi
}
trap cleanup EXIT

mkdir -p "$tmpbase/home"
export HOME="$tmpbase/home" XDG_CONFIG_HOME="$tmpbase/home" GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1

bash_bin="$(command -v bash)"

pass=0; fail=0
case_ok()  { echo "  PASS  $1 — $2"; pass=$((pass+1)); }
case_bad() { echo "  FAIL  $1 — $2"; fail=$((fail+1)); runlog_fail "$1"; }

# why TEXT — fails the running case with TEXT as a reason.
why() { __ok=0; __why="${__why}$1\n"; }

needle_required() {
  if [ -z "$2" ]; then
    why "$1: empty needle (harness bug)"
    return 1
  fi
  return 0
}
expect_rc() { [ "$rc" -eq "$1" ] || why "exit status: expected $1, got $rc"; }
# expect_out / expect_no_out / expect_err — NEEDLE is a substring of the run's stdout or stderr.
expect_out() {
  needle_required expect_out "$1" || return 0
  grep -qF -- "$1" <<<"$out" || why "stdout lacks: $1"
}
expect_no_out() {
  needle_required expect_no_out "$1" || return 0
  grep -qF -- "$1" <<<"$out" && why "stdout holds: $1"
  return 0
}
expect_err() {
  needle_required expect_err "$1" || return 0
  grep -qF -- "$1" <<<"$err" || why "stderr lacks: $1"
}
# expect_line LINE — LINE is a whole line of stdout.
expect_line() {
  needle_required expect_line "$1" || return 0
  grep -qxF -- "$1" <<<"$out" || why "stdout lacks the line: $1"
}
# expect_stdout TEXT — stdout is exactly TEXT.
expect_stdout() {
  needle_required expect_stdout "$1" || return 0
  [ "$out" = "$1" ] || why "stdout: expected '$1', got '$out'"
}
# expect_log TEXT — the fixture's runs, one line each and sorted, are exactly TEXT.
expect_log() {
  needle_required expect_log "$1" || return 0
  local got
  got="$(LC_ALL=C sort "$repo/runs.log" 2>/dev/null)"
  [ "$got" = "$1" ] || why "runs: expected '$1', got '$got'"
}
expect_no_runs() { [ ! -e "$repo/runs.log" ] || why "a case ran: $(cat "$repo/runs.log")"; }

# ---------------------------------------------------------------------------------------------
# Fixture suites. The shared head defines what a suite needs; write_suite adds the case functions,
# the table and the loop.

# write_suite FILE FUNCTIONS ROWS — FUNCTIONS and ROWS are newline-separated blocks.
write_suite() {
  {
    printf '%s\n' \
      '#!/usr/bin/env bash' \
      'set -uo pipefail' \
      'froot="$(cd "$(dirname "$0")/.." && pwd)"' \
      'filter="${1:-}"' \
      'pass=0; fail=0' \
      'case_ok()  { echo "  PASS  $1 — $2"; pass=$((pass+1)); }' \
      'case_bad() { echo "  FAIL  $1 — $2"; fail=$((fail+1)); }' \
      'matches_filter() { case "$filter" in =*) [ "$1" = "${filter#=}" ] ;; *) case "$1" in *"$filter"*) return 0 ;; *) return 1 ;; esac ;; esac; }' \
      'note() { printf "%s\n" "$1" >> "$froot/runs.log"; }' \
      '' \
      "$2" \
      '' \
      'cases=(' \
      '  # a comment inside the table' \
      "$3" \
      ')' \
      '' \
      'matched=0' \
      'for row in "${cases[@]}"; do' \
      '  name="${row%%|*}"' \
      '  matches_filter "$name" || continue' \
      '  matched=$((matched+1))' \
      '  rest="${row#*|}"; fn="${rest%%|*}"; __ok=1' \
      '  case "$fn" in [0-9]*|"") rest="${rest#*|}"; fn="${rest%%|*}" ;; esac' \
      '  [ "$fn" = none ] || "$fn"' \
      '  if [ "$__ok" -eq 1 ]; then case_ok "$name" d; else case_bad "$name" d; fi' \
      'done' \
      '[ "$matched" -ne 0 ] || { echo "no case matches"; exit 1; }' \
      '[ "$fail" -eq 0 ]'
  } > "$1"
}

std_functions="$(printf '%s\n' \
  '# a comment above the first case' \
  'case_alpha() {' \
  '  note alpha' \
  '  : extra' \
  '}' \
  '' \
  'case_alpha_long() {' \
  '  note alpha-long' \
  '}' \
  '' \
  'case_shared() {' \
  '  note "$name"' \
  '}' \
  '' \
  'case_one()          { note one; }' \
  '# a comment after the one-line case' \
  '' \
  'case_doc() {' \
  '  note doc' \
  "  cat > /dev/null <<'EOF'" \
  '}' \
  'foo() {' \
  'EOF' \
  '  : below' \
  '}' \
  '' \
  'case_quoted() {' \
  "  note 'quoted" \
  "two'; : ; }" \
  '# a comment after the last case')"

std_rows="$(printf '%s\n' \
  '  "alpha|case_alpha|first"' \
  '  "alpha-long|case_alpha_long|second"' \
  '  "shared-a|case_shared|third"' \
  '  "shared-b|case_shared|fourth"' \
  '  "one|case_one|fifth"' \
  '  "doc|case_doc|sixth"' \
  '  "quoted|case_quoted|seventh"')"

# git in the fixture repo, with its own identity.
g() { git -C "$repo" -c user.name=fixture -c user.email=fixture@example.invalid -c commit.gpgsign=false "$@"; }
commit() { g add -A && g commit -q -m fixture; }

# empty_repo NAME — a fixture repo holding the script, nothing committed yet. Sets $repo and
# resets the settings the repeat helper passes on.
empty_repo() {
  repo="$tmpbase/$1"
  mkdir -p "$repo/dev" "$repo/bin"
  cp "$root/dev/repeat-cases.sh" "$repo/dev/repeat-cases.sh"
  g init -q
  g symbolic-ref HEAD refs/heads/main
  set_since=""; set_runs=2; set_jobs=2; set_budget=600; stubdir=""
}

# new_repo NAME [FUNCTIONS ROWS] — empty_repo plus a committed suite, dev/fix-tests.sh (the standard
# one when no blocks are given). Sets $suite and $base.
new_repo() {
  empty_repo "$1"
  suite="$repo/dev/fix-tests.sh"
  write_suite "$suite" "${2:-$std_functions}" "${3:-$std_rows}"
  commit
  base="$(g rev-parse HEAD)"
}

# edit_line FILE LINE NEW — replaces the one line equal to LINE with NEW; drop_line removes it.
edit_line() {
  FROM="$2" TO="$3" awk '$0 == ENVIRON["FROM"] { print ENVIRON["TO"]; n++; next } { print } END { exit (n == 1) ? 0 : 1 }' \
    "$1" > "$1.tmp" || why "edit_line: not exactly one line '$2'"
  cat "$1.tmp" > "$1"
  rm -f "$1.tmp"
}
drop_line() {
  FROM="$2" awk '$0 == ENVIRON["FROM"] { n++; next } { print } END { exit (n == 1) ? 0 : 1 }' \
    "$1" > "$1.tmp" || why "drop_line: not exactly one line '$2'"
  cat "$1.tmp" > "$1"
  rm -f "$1.tmp"
}

# repeat ARGS... — runs the fixture's copy of the script from the fixture repo; stdout in $out,
# stderr in $err, exit status in $rc. An empty set_* value leaves the script's own default, and
# $stubdir, when set, goes first on PATH.
repeat() {
  out="$(cd "$repo" && REPEAT_CASES_SINCE="$set_since" REPEAT_CASES_RUNS="$set_runs" \
    REPEAT_CASES_JOBS="$set_jobs" REPEAT_CASES_BUDGET="$set_budget" \
    PATH="${stubdir:+$stubdir:}$PATH" "$bash_bin" dev/repeat-cases.sh "$@" 2>"$repo.err")"
  rc=$?
  err="$(cat "$repo.err")"
}

# expect_selected NAMES... — --list against $base names exactly these cases of the fixture suite, in
# this order.
expect_selected() {
  local want="" name
  for name in "$@"; do
    want="${want:+$want
}dev/fix-tests.sh $name"
  done
  repeat --since "$base" --list
  expect_rc 0
  [ "$out" = "$want" ] || why "selected: expected '$*', got '$out'"
  expect_no_runs
}

# stub_clock — a `date` on PATH that prints the fixture's clock file, started at 1000.
stub_clock() {
  stubdir="$repo.stub"
  mkdir -p "$stubdir"
  echo 1000 > "$repo/clock"
  printf '#!/bin/sh\ncat "%s"\n' "$repo/clock" > "$stubdir/date"
  chmod +x "$stubdir/date"
}

# ---------------------------------------------------------------------------------------------
# Nothing to do.

case_nothing_no_base() {
  new_repo nothing-no-base
  edit_line "$suite" '  note alpha' '  note alpha  # edited'
  repeat
  expect_rc 0
  expect_stdout "repeat-cases: no base given, nothing to repeat"
  repeat --list
  expect_rc 0
  [ -z "$out" ] || why "--list with no base printed: $out"
  expect_no_runs
}

case_nothing_other_file() {
  new_repo nothing-other-file
  echo 'echo changed' > "$repo/bin/thing.sh"
  commit
  repeat --since "$base"
  expect_rc 0
  expect_stdout "repeat-cases: no test case changed since $base, nothing to repeat"
  expect_no_runs
}

case_nothing_helper() {
  new_repo nothing-helper
  edit_line "$suite" 'note() { printf "%s\n" "$1" >> "$froot/runs.log"; }' \
    'note() { printf "%s\n" "$1" >>"$froot/runs.log"; }'
  edit_line "$suite" '# a comment above the first case' '# another comment above the first case'
  edit_line "$suite" '# a comment after the last case' '# another comment after the last case'
  commit
  repeat --since "$base"
  expect_rc 0
  expect_line "note: dev/fix-tests.sh: 3 changed line(s) outside every case row and case function, not repeated"
  expect_line "repeat-cases: no test case changed since $base, nothing to repeat"
  expect_no_runs
}

# ---------------------------------------------------------------------------------------------
# Selection.

case_select_body() {
  new_repo select-body
  edit_line "$suite" '  note alpha' '  note alpha  # edited'
  commit
  expect_selected alpha
}

case_select_added() {
  new_repo select-added
  write_suite "$suite" "$std_functions
case_new() {
  note new
}" "$std_rows
  \"new|case_new|added\""
  commit
  expect_selected new
}

# mutant:789-no-row-select — a changed line on a row no longer selects that row, so an edited row
# with an unchanged function is never repeated.
case_select_row() {
  new_repo select-row
  edit_line "$suite" '  "alpha-long|case_alpha_long|second"' '  "alpha-long|case_alpha_long|second, reworded"'
  commit
  expect_selected alpha-long
}

# mutant:789-no-shared — a changed function is consumed by the first row that names it, so the other
# rows sharing it are not repeated.
case_select_shared() {
  new_repo select-shared
  edit_line "$suite" '  note "$name"' '  note "$name"  # edited'
  commit
  expect_selected shared-a shared-b
}

case_select_table_field() {
  local functions rows
  functions="$(printf '%s\n' 'p_one() { note p1; }' 'p_two() {' '  note p2' '}')"
  rows="$(printf '%s\n' '  "ctl||none|control"' '  "x.1|1.1|p_one|one"' '  "x.2|1.1,2.2|p_two|two"')"
  new_repo select-table-field "$functions" "$rows"
  edit_line "$suite" '  note p2' '  note p2  # edited'
  commit
  expect_selected x.2
  edit_line "$suite" '  "ctl||none|control"' '  "ctl||none|control, reworded"'
  commit
  expect_selected ctl x.2
}

case_select_one_line() {
  new_repo select-one-line
  edit_line "$suite" '# a comment after the one-line case' '# another comment after the one-line case'
  commit
  expect_selected
  edit_line "$suite" 'case_one()          { note one; }' 'case_one()          { note one; : ; }'
  commit
  expect_selected one
}

# mutant:789-no-deletion — a hunk that only deletes lines is skipped, so a case that lost a line is
# never repeated.
case_select_deletion() {
  new_repo select-deletion
  # A line deleted right after a function's last line belongs to no case.
  drop_line "$suite" '# a comment after the one-line case'
  commit
  expect_selected
  drop_line "$suite" '  : extra'
  commit
  expect_selected alpha
}

case_select_deleted_case() {
  new_repo select-deleted-case
  drop_line "$suite" 'case_alpha_long() {'
  drop_line "$suite" '  note alpha-long'
  drop_line "$suite" '  "alpha-long|case_alpha_long|second"'
  # the closing brace and the blank line after the deleted function's body
  awk 'prev == "" && $0 == "}" { getline; next } { print; prev = $0 }' "$suite" > "$suite.tmp"
  cat "$suite.tmp" > "$suite"
  rm -f "$suite.tmp"
  "$bash_bin" -n "$suite" || why "the fixture suite no longer parses"
  commit
  repeat --since "$base"
  expect_rc 0
  expect_line "note: dev/fix-tests.sh: 5 changed line(s) outside every case row and case function, not repeated"
  expect_line "repeat-cases: no test case changed since $base, nothing to repeat"
  expect_no_runs
}

# mutant:789-first-brace — a function ends at the first later line that starts or ends with "}",
# parsed or not, so a "}" inside a heredoc cuts the case short and an edit below it selects nothing.
case_select_heredoc() {
  new_repo select-heredoc
  edit_line "$suite" '  : below' '  : below  # edited'
  commit
  expect_selected doc
}

case_select_brace_at_line_end() {
  new_repo select-brace-at-line-end
  edit_line "$suite" '# a comment after the last case' '# another comment after the last case'
  commit
  expect_selected
  edit_line "$suite" "two'; : ; }" "two'; :; }"
  commit
  expect_selected quoted
}

case_select_uncommitted() {
  new_repo select-uncommitted
  edit_line "$suite" '  note alpha-long' '  note alpha-long  # edited'
  expect_selected alpha-long
}

case_select_untracked() {
  new_repo select-untracked
  write_suite "$repo/dev/new-tests.sh" "$(printf '%s\n' 'case_new() { note new; }')" '  "new|case_new|added"'
  repeat --since "$base" --list
  expect_rc 0
  expect_stdout "dev/new-tests.sh new"
}

case_select_env_base() {
  new_repo select-env-base
  edit_line "$suite" '  note alpha' '  note alpha  # edited'
  commit
  set_since="$base"
  repeat --list
  expect_rc 0
  expect_stdout "dev/fix-tests.sh alpha"
  repeat --since HEAD
  expect_rc 0
  expect_stdout "repeat-cases: no test case changed since HEAD, nothing to repeat"
  expect_no_runs
}

case_select_merge_base() {
  local moved
  new_repo select-merge-base
  g checkout -q -b topic
  edit_line "$suite" '  note alpha' '  note alpha  # edited'
  commit
  g checkout -q main
  edit_line "$suite" '  note alpha-long' '  note alpha-long  # edited on main'
  commit
  moved="$(g rev-parse HEAD)"
  g checkout -q topic
  base="$moved"
  expect_selected alpha
}

# Copies of the real suites as the base, one function definition line edited in each.
case_real_select() {
  local pair file fn
  empty_repo real-select
  cp "$root"/dev/*-tests.sh "$repo/dev/"
  commit
  base="$(g rev-parse HEAD)"
  for pair in \
    'cleanup-tests.sh case_empty_needle_guard' \
    'doctor-tests.sh case_empty_needle_guard' \
    'hook-tests.sh case_status_abs' \
    'lock-tests.sh case_empty_needle_guard' \
    'mutant-driver-tests.sh case_empty_needle_guard' \
    'planning-tests.sh case_po_internal' \
    'selfcheck-tests.sh p_1_7_comment' \
    'stop-tests.sh case_help'
  do
    file="$repo/dev/${pair% *}"
    fn="${pair#* }"
    awk -v def="$fn()" 'index($0, def) == 1 { print $0 " # edited"; n++; next } { print } END { exit (n == 1) ? 0 : 1 }' \
      "$file" > "$file.tmp" || why "no single definition of $fn in ${pair% *}"
    cat "$file.tmp" > "$file"
    rm -f "$file.tmp"
  done
  commit
  repeat --since "$base" --list
  expect_rc 0
  expect_stdout "$(printf '%s\n' \
    'dev/cleanup-tests.sh empty-needle-guard' \
    'dev/doctor-tests.sh empty-needle-guard' \
    'dev/hook-tests.sh status-abs' \
    'dev/lock-tests.sh empty-needle-guard' \
    'dev/mutant-driver-tests.sh empty-needle-guard' \
    'dev/planning-tests.sh plan-overlap-internal' \
    'dev/selfcheck-tests.sh 1.7-comment' \
    'dev/stop-tests.sh help')"
}

# ---------------------------------------------------------------------------------------------
# Running.

case_run_exact_name() {
  new_repo run-exact-name
  edit_line "$suite" '  note alpha' '  note alpha  # edited'
  commit
  set_runs=3
  repeat --since "$base"
  expect_rc 0
  expect_log "$(printf '%s\n' alpha alpha alpha)"
  expect_line "  case dev/fix-tests.sh alpha"
  expect_line "  PASS  alpha — dev/fix-tests.sh: 3 of 3 runs passed"
  expect_line "== summary: 1 pass, 0 fail =="
}

# The flaky case fails its first two runs, counted by directories, and prints many lines.
case_run_count_failures() {
  local functions rows
  functions="$(printf '%s\n' \
    'case_flaky() {' \
    '  n=1' \
    '  while ! mkdir "$froot/count.$n" 2>/dev/null; do n=$((n+1)); done' \
    '  [ "$n" -le 2 ] || return 0' \
    '  __ok=0' \
    '  echo "flaky attempt $n"' \
    '  i=2' \
    '  while [ "$i" -le 60 ]; do echo "line $i"; i=$((i+1)); done' \
    '}' \
    'case_steady() { note steady; }')"
  rows="$(printf '%s\n' '  "flaky|case_flaky|fails twice"' '  "steady|case_steady|passes"')"
  new_repo run-count-failures "$functions" "$rows"
  edit_line "$suite" '  "flaky|case_flaky|fails twice"' '  "flaky|case_flaky|fails two times"'
  edit_line "$suite" '  "steady|case_steady|passes"' '  "steady|case_steady|always passes"'
  commit
  set_runs=5; set_jobs=1
  repeat --since "$base"
  expect_rc 1
  expect_line "  FAIL  flaky — dev/fix-tests.sh: 2 of 5 runs failed"
  expect_line "  PASS  steady — dev/fix-tests.sh: 5 of 5 runs passed"
  expect_line "    output of run 1, the first that failed:"
  expect_line "    | flaky attempt 1"
  expect_line "    | line 40"
  expect_no_out "| line 41"
  expect_no_out "flaky attempt 2"
  expect_line "    reproduce: bash dev/repeat-cases.sh --case dev/fix-tests.sh flaky"
  expect_line "== summary: 1 pass, 1 fail =="
  repeat --case dev/fix-tests.sh flaky
  expect_rc 0
  expect_line "  PASS  flaky — dev/fix-tests.sh: 5 of 5 runs passed"
}

# mutant:789-exit-only — a run is judged by the suite's exit status alone, so a suite that exits 0
# before printing its PASS line passes.
case_run_needs_pass_line() {
  local functions rows
  functions="$(printf '%s\n' 'case_quiet() { exit 0; }' 'case_late() { trap "exit 1" EXIT; }')"
  rows="$(printf '%s\n' '  "quiet|case_quiet|exits before any line"' '  "late|case_late|prints PASS, exits 1"')"
  new_repo run-needs-pass-line "$functions" "$rows"
  write_suite "$suite" "$functions" "$(printf '%s\n' '  "quiet|case_quiet|edited"' '  "late|case_late|edited"')"
  commit
  repeat --since "$base"
  expect_rc 1
  expect_line "  FAIL  quiet — dev/fix-tests.sh: 2 of 2 runs failed"
  expect_line "  FAIL  late — dev/fix-tests.sh: 2 of 2 runs failed"
  expect_line "== summary: 0 pass, 2 fail =="
}

# mutant:789-missing-result — a run with no result file is counted as not started, so a run that
# died leaves no failure behind.
# The doomed case kills the process that runs it; the runs queued behind it still happen.
case_run_no_result() {
  local functions rows
  functions="$(printf '%s\n' 'case_doomed() { kill -9 "$PPID"; }' 'case_steady() { note steady; }')"
  rows="$(printf '%s\n' '  "doomed|case_doomed|kills its worker"' '  "steady|case_steady|passes"')"
  new_repo run-no-result "$functions" "$rows"
  write_suite "$suite" "$functions" "$(printf '%s\n' '  "doomed|case_doomed|edited"' '  "steady|case_steady|edited"')"
  commit
  set_runs=1; set_jobs=1
  repeat --since "$base"
  expect_rc 1
  expect_line "  FAIL  doomed — dev/fix-tests.sh: 1 of 1 runs failed"
  expect_line "    run 1 left no result"
  expect_line "  PASS  steady — dev/fix-tests.sh: 1 of 1 runs passed"
  expect_log steady
}

# Each run leaves a marker named by its process id and waits, for a bounded number of polls, until
# two exist, so the first run can pass only if the second starts before the first gives up. The
# marker needs no exclusive create: uutils mkdir, the default on Ubuntu 26.04, can report success
# to two racing calls on one path.
# mutant:807-one-job — the runs go one at a time, so the first run waits out its bound alone and fails.
case_run_parallel() {
  local functions rows
  functions="$(printf '%s\n' \
    'case_meet() {' \
    '  : > "$froot/meet.$$"; i=0' \
    '  while set -- "$froot"/meet.*; [ "$#" -lt 2 ]; do' \
    '    [ "$i" -lt 600 ] || { __ok=0; return 0; }' \
    '    sleep 0.1; i=$((i+1))' \
    '  done' \
    '}')"
  rows='  "meet|case_meet|meets the other run"'
  new_repo run-parallel "$functions" "$rows"
  write_suite "$suite" "$functions" '  "meet|case_meet|edited"'
  commit
  repeat --since "$base"
  expect_rc 0
  expect_line "  PASS  meet — dev/fix-tests.sh: 2 of 2 runs passed"
}

# mutant:789-no-round-robin — the queue holds all runs of one case before the next case's, so a
# budget cut leaves the later case with no run.
# Each run advances the stub clock by 10, so the budget alone decides how many runs start.
case_run_budget() {
  local functions rows
  functions="$(printf '%s\n' \
    'tick() { note "$1"; t="$(cat "$froot/clock")"; echo $((t+10)) > "$froot/clock"; }' \
    'case_a() { tick a; }' \
    'case_b() { tick b; }')"
  rows="$(printf '%s\n' '  "a|case_a|ticks"' '  "b|case_b|ticks"')"
  new_repo run-budget "$functions" "$rows"
  write_suite "$suite" "$functions" "$(printf '%s\n' '  "a|case_a|edited"' '  "b|case_b|edited"')"
  commit
  stub_clock
  set_runs=3; set_jobs=1; set_budget=25
  repeat --since "$base"
  expect_rc 0
  [ "$(tr '\n' ' ' < "$repo/runs.log")" = "a b a " ] || why "run order: $(tr '\n' ' ' < "$repo/runs.log")"
  expect_line "  PASS  a — dev/fix-tests.sh: 2 of 2 runs passed (time budget: 2 of 3 runs started)"
  expect_line "  PASS  b — dev/fix-tests.sh: 1 of 1 runs passed (time budget: 1 of 3 runs started)"
  # A budget that the first run uses up leaves the second case with no run: reported, not failed.
  rm -f "$repo/runs.log"
  echo 1000 > "$repo/clock"
  set_budget=5
  repeat --since "$base"
  expect_rc 0
  expect_log a
  expect_line "  SKIP  b — dev/fix-tests.sh: 0 of 3 runs started before the time budget"
  expect_line "== repeat-cases: 1 case(s) got no run =="
  expect_line "== summary: 1 pass, 0 fail =="
}

case_run_defaults() {
  new_repo run-defaults
  edit_line "$suite" '  note alpha' '  note alpha  # edited'
  commit
  stub_clock
  set_runs=""; set_jobs=""; set_budget=""
  repeat --since "$base"
  expect_rc 0
  expect_line "== repeat-cases: 1 case(s), 40 runs each, 12 at a time, no new run after 90 s =="
  expect_line "  PASS  alpha — dev/fix-tests.sh: 40 of 40 runs passed"
  [ "$(grep -cx alpha "$repo/runs.log")" -eq 40 ] || why "expected 40 runs of alpha"
}

case_run_formula() {
  local functions="" rows="" edited="" i=1
  while [ "$i" -le 17 ]; do
    functions="${functions}case_n$i() { :; }
"
    rows="${rows}  \"n$i|case_n$i|d\"
"
    edited="${edited}  \"n$i|case_n$i|edited\"
"
    i=$((i+1))
  done
  new_repo run-formula "$functions" "${rows%?}"
  write_suite "$suite" "$functions" "$(printf '%s' "$edited" | sed -n '1,2p'; printf '%s' "$rows" | sed -n '3,17p')"
  stub_clock
  set_runs=1; set_budget=""
  repeat --since "$base"
  expect_rc 0
  expect_line "== repeat-cases: 2 case(s), 1 runs each, 2 at a time, no new run after 120 s =="
  write_suite "$suite" "$functions" "${edited%?}"
  repeat --since "$base"
  expect_rc 0
  expect_line "== repeat-cases: 17 case(s), 1 runs each, 2 at a time, no new run after 300 s =="
  expect_line "== summary: 17 pass, 0 fail =="
}

# The case records what a run sees: the forge, inherited variables, whether stdin holds anything and
# the suite log setting.
# mutant:826-repeat-recorded — a run inherits the caller's TBF_RUN_LOG, so every repeat is recorded.
case_run_environment() {
  local functions rows
  functions="$(printf '%s\n' \
    'case_env() {' \
    '  seen="$(compgen -e | grep -E "^REPEAT_CASES_|_TESTS_SHARD$" | tr "\n" " ")"' \
    '  input=empty; if read -r line; then input=data; fi' \
    '  note "forge=${HARNESS_FORGE:-unset} seen=[$seen] stdin=$input log=${TBF_RUN_LOG:-unset}"' \
    '}')"
  rows='  "env|case_env|records"'
  new_repo run-environment "$functions" "$rows"
  write_suite "$suite" "$functions" '  "env|case_env|edited"'
  commit
  set_runs=1
  set_since="$base"
  out="$(cd "$repo" && echo data | HARNESS_FORGE=gitlab PLANNING_TESTS_SHARD=1/2 DOCTOR_TESTS_SHARD=1/2 \
    TBF_RUN_LOG="$repo.log" \
    REPEAT_CASES_SINCE="$set_since" REPEAT_CASES_RUNS=1 REPEAT_CASES_JOBS=2 REPEAT_CASES_BUDGET=600 \
    "$bash_bin" dev/repeat-cases.sh 2>"$repo.err")"
  rc=$?
  expect_rc 0
  expect_log "forge=github seen=[] stdin=empty log=off"
}

# ---------------------------------------------------------------------------------------------
# Refusals: exit 2 with nothing run.

# refused WHAT — the last run refused, naming WHAT on stderr, and ran nothing.
refused() {
  expect_rc 2
  expect_err "$1"
  [ -z "$out" ] || why "stdout not empty: $out"
  expect_no_runs
}

# mutant:789-bad-base — a base that is not a commit ends the run as if no case had changed.
case_refuse_base() {
  local orphan
  new_repo refuse-base
  edit_line "$suite" '  note alpha' '  note alpha  # edited'
  commit
  g checkout -q --orphan other
  g commit -q -m orphan
  orphan="$(g rev-parse HEAD)"
  g checkout -q main
  repeat --since no-such-ref
  refused "'no-such-ref' is not a commit here"
  repeat --since -x
  refused "a base must not start with '-'"
  repeat --since "$orphan"
  refused "no merge base"
  set_since=no-such-ref
  repeat
  refused "'no-such-ref' is not a commit here"
}

# broken_suite NAME WHAT — runs against $base after the fixture suite was broken and expects a
# refusal naming WHAT.
broken_suite() {
  repeat --since "$base"
  refused "$1"
}

case_refuse_table() {
  new_repo refuse-no-table
  drop_line "$suite" 'cases=('
  broken_suite "dev/fix-tests.sh: no cases=( table"
  new_repo refuse-two-tables
  edit_line "$suite" '# a comment above the first case' 'cases=('
  broken_suite "more than one cases=( table"
  new_repo refuse-open-table
  drop_line "$suite" ')'
  broken_suite "the cases=( table never ends"
  new_repo refuse-no-function
  edit_line "$suite" '  "one|case_one|fifth"' '  "one|case_missing|fifth"'
  broken_suite "row one (line"
  expect_err "names no function defined in the file"
  new_repo refuse-not-a-row
  edit_line "$suite" '  "one|case_one|fifth"' "  'one|case_one|fifth'"
  broken_suite "of the case table is not a row"
  new_repo refuse-no-end
  edit_line "$suite" '  note alpha' '  fi'
  broken_suite "has no end that parses"
}

case_refuse_args() {
  local args
  new_repo refuse-args
  edit_line "$suite" '  note alpha' '  note alpha  # edited'
  commit
  set_since="$base"
  for args in '--bogus' '--since' '--case dev/fix-tests.sh' '--case dev/no-tests.sh alpha' \
    '--case dev/repeat-cases.sh alpha' '--case dev/fix-tests.sh alpha --list' \
    "--case dev/fix-tests.sh alpha --since $base" extra
  do
    # shellcheck disable=SC2086
    repeat $args
    [ "$rc" -eq 2 ] || why "'$args': exit $rc"
    grep -qF -- "usage: bash dev/repeat-cases.sh" <<<"$err" || why "'$args': no usage on stderr"
    [ -z "$out" ] || why "'$args': stdout not empty"
  done
  repeat --since ''
  refused "--since needs a ref"
  for args in runs=0 runs=abc runs=08 jobs=0 jobs=x budget=x budget=05; do
    set_runs=1; set_jobs=1; set_budget=600
    case "$args" in
      runs=*) set_runs="${args#*=}" ;;
      jobs=*) set_jobs="${args#*=}" ;;
      *) set_budget="${args#*=}" ;;
    esac
    repeat
    [ "$rc" -eq 2 ] || why "'$args': exit $rc"
    grep -qF -- "usage: bash dev/repeat-cases.sh" <<<"$err" || why "'$args': no usage on stderr"
    [ -z "$out" ] || why "'$args': stdout not empty"
  done
  expect_no_runs
}

case_help() {
  empty_repo help
  repeat -h
  expect_rc 0
  expect_out "usage: bash dev/repeat-cases.sh"
  repeat --help
  expect_rc 0
  expect_out "--case <suite> <name>"
}

# ---------------------------------------------------------------------------------------------
# The local suite log, dev/local/run-log.sh (#826). This suite's own run exports TBF_RUN_LOG=off, so
# every run checked here sets or unsets TBF_RUN_LOG and CI itself.

tab="$(printf '\t')"

# phys DIR — DIR as the log writes a checkout path: with every symlink resolved.
phys() { (cd "$1" && env pwd -P); }

# logged_suite FILE BODY — a synthetic suite wired as the real ones are; BODY reports its cases.
logged_suite() {
  printf '%s\n' \
    '#!/usr/bin/env bash' \
    'set -uo pipefail' \
    'froot="$(cd "$(dirname "$0")/.." && pwd)"' \
    '. "$froot/dev/local/run-log.sh"' \
    'runlog_start "$@"' \
    'pass=0; fail=0' \
    'case_ok()  { echo "  PASS  $1 — $2"; pass=$((pass+1)); }' \
    'case_bad() { echo "  FAIL  $1 — $2"; fail=$((fail+1)); runlog_fail "$1"; }' \
    "$2" \
    'echo' \
    'echo "== summary: $pass pass, $fail fail =="' \
    'runlog_end' \
    '[ "$fail" -eq 0 ]' > "$1"
}

# logged_dir DIR [BODY] — DIR with this checkout's run-log.sh and a logged suite, dev/fix-tests.sh.
logged_dir() {
  mkdir -p "$1/dev/local"
  cp "$root/dev/local/run-log.sh" "$1/dev/local/run-log.sh"
  logged_suite "$1/dev/fix-tests.sh" "${2:-case_ok alpha d}"
}

# logged_repo NAME [BODY] — logged_dir committed in its own git repo. Sets $repo and $log.
logged_repo() {
  repo="$tmpbase/$1"
  log="$tmpbase/$1.log"
  stubdir=""
  logged_dir "$repo" "${2:-}"
  g init -q
  g symbolic-ref HEAD refs/heads/main
  commit
}

# env_run DIR LOG CI SCRIPT [ARGS...] — runs DIR's SCRIPT from DIR with TBF_RUN_LOG=LOG and CI=CI,
# "-" leaving the variable unset. Stdout in $out, stderr in $err, exit status in $rc.
env_run() {
  local dir="$1" setting="$2" ci="$3" script="$4"
  shift 4
  out="$(
    cd "$dir" || exit 99
    unset TBF_RUN_LOG CI
    [ "$setting" = - ] || export TBF_RUN_LOG="$setting"
    [ "$ci" = - ] || export CI="$ci"
    PATH="${stubdir:+$stubdir:}$PATH" "$bash_bin" "$script" "$@" 2>"$tmpbase/env-run.err"
  )"
  rc=$?
  err="$(cat "$tmpbase/env-run.err")"
}

# logged_run DIR LOG CI [ARGS...] — env_run of DIR's dev/fix-tests.sh.
logged_run() {
  local dir="$1" setting="$2" ci="$3"
  shift 3
  env_run "$dir" "$setting" "$ci" dev/fix-tests.sh "$@"
}

# line_count FILE — its number of lines, 0 when there is no file.
line_count() { if [ -f "$1" ]; then awk 'END { print NR }' "$1"; else echo 0; fi; }
expect_lines() { [ "$(line_count "$1")" -eq "$2" ] || why "$1: expected $2 line(s), got $(line_count "$1")"; }
# log_fields FILE NUMBERS — those tab-separated fields of the last line, joined by "|"; NUMBERS is an
# awk list such as "3 4".
log_fields() {
  awk -F'\t' -v want="$2" 'END { n = split(want, w, " "); s = $(w[1]); for (i = 2; i <= n; i++) s = s "|" $(w[i]); print s }' "$1" 2>/dev/null
}
# expect_fields FILE NUMBERS TEXT — the last line's fields NUMBERS read TEXT.
expect_fields() {
  local got
  got="$(log_fields "$1" "$2")"
  [ "$got" = "$3" ] || why "$1 fields $2: expected '$3', got '$got'"
}

# stub_times START END — a `date` on PATH: the start reading is START with a fixed UTC time, the end
# reading is END.
stub_times() {
  stubdir="$repo.stub"
  mkdir -p "$stubdir"
  printf '#!/bin/sh\ncase "$*" in *%%Y*) echo "%s 2027-01-01T00:00:00Z" ;; *) echo "%s" ;; esac\n' \
    "$1" "$2" > "$stubdir/date"
  chmod +x "$stubdir/date"
}

case_runlog_line() {
  local want
  logged_repo runlog-line 'case_ok alpha d
case_ok beta d'
  stub_times 1000 1042
  logged_run "$repo" "$log" -
  expect_rc 0
  want="2027-01-01T00:00:00Z${tab}42${tab}dev/fix-tests.sh${tab}pass${tab}2${tab}0${tab}$(phys "$repo")${tab}-${tab}-"
  [ "$(cat "$log")" = "$want" ] || why "line: expected '$want', got '$(cat "$log")'"
  # A tab and a newline in an argument become spaces, so the line keeps its nine fields.
  rm -f "$log"
  logged_run "$repo" "$log" - alpha "x${tab}y
z"
  expect_lines "$log" 1
  expect_fields "$log" 8 "alpha x y z"
  [ "$(awk -F'\t' '{ print NF }' "$log")" = 9 ] || why "not nine fields: $(cat "$log")"
  # An end reading that is not a number gives 0 seconds and ends nothing.
  rm -f "$log"
  stub_times 1000 soon
  logged_run "$repo" "$log" -
  expect_rc 0
  [ -z "$err" ] || why "stderr: $err"
  expect_fields "$log" "2 4" "0|pass"
  # A run that ends before its footer leaves no line.
  rm -f "$log"
  logged_suite "$repo/dev/fix-tests.sh" 'case_ok alpha d
exit 3'
  logged_run "$repo" "$log" -
  expect_rc 3
  expect_lines "$log" 0
  # A relative path is taken from where the run started, wherever the suite is when it ends.
  logged_suite "$repo/dev/fix-tests.sh" 'case_ok alpha d
cd /'
  logged_run "$repo" rel/log.tsv -
  expect_lines "$repo/rel/log.tsv" 1
}

# mutant:826-name-dropped — each failing name replaces the ones before it.
case_runlog_names() {
  logged_repo runlog-names 'case_bad bad-one d
case_ok good d
case_bad "bad two" d'
  logged_run "$repo" "$log" -
  expect_rc 1
  expect_fields "$log" "4 5 6 9" "fail|1|2|bad-one bad_two"
  # A recorded name fails the run even when the fail count is 0.
  logged_repo runlog-names-uncounted 'case_ok alpha d
runlog_fail harness-accounting'
  logged_run "$repo" "$log" -
  expect_fields "$log" "4 5 6 9" "fail|1|0|harness-accounting"
}

# mutant:826-exit-status — runlog_end ends the suite with status 0, so a failing run passes.
case_runlog_same_output() {
  local body off_out off_err off_rc n=0
  for body in 'case_ok alpha d' 'case_bad beta d
echo noise >&2'; do
    n=$((n+1))
    logged_repo "runlog-same-$n" "$body"
    logged_run "$repo" off -
    off_out="$out"; off_err="$err"; off_rc="$rc"
    expect_lines "$log" 0
    logged_run "$repo" "$log" -
    expect_lines "$log" 1
    [ "$out" = "$off_out" ] || why "stdout differs: '$off_out' / '$out'"
    [ "$err" = "$off_err" ] || why "stderr differs: '$off_err' / '$err'"
    [ "$rc" -eq "$off_rc" ] || why "status differs: $off_rc / $rc"
  done
}

# mutant:826-write-fatal — a write that fails ends the suite with status 1.
# mutant:826-write-noisy — the error of a failed write reaches stderr.
case_runlog_unwritable() {
  local body target off_out off_err off_rc line n=0
  for body in 'case_ok alpha d' 'case_bad beta d'; do
    n=$((n+1))
    logged_repo "runlog-unwritable-$n" "$body"
    mkdir "$repo/adir"
    echo text > "$repo/afile"
    logged_run "$repo" off -
    off_out="$out"; off_err="$err"; off_rc="$rc"
    for target in "$repo/adir" "$repo/afile/log.tsv"; do
      logged_run "$repo" "$target" -
      [ "$out" = "$off_out" ] || why "$target: stdout differs: '$out'"
      [ "$err" = "$off_err" ] || why "$target: stderr differs: '$err'"
      [ "$rc" -eq "$off_rc" ] || why "$target: status $rc, expected $off_rc"
    done
    [ "$(cat "$repo/afile")" = text ] || why "the file in the way was changed"
  done
  # A path that is not a regular file is left alone. The FIFO is held open for reading and writing,
  # so a write to it would not block and would be read back ahead of the marker.
  mkfifo "$repo/afifo"
  exec 9<> "$repo/afifo"
  logged_run "$repo" "$repo/afifo" -
  echo marker >&9
  IFS= read -r line <&9
  exec 9>&-
  [ "$line" = marker ] || why "the log was written to a FIFO: $line"
}

# mutant:826-nested-recorded — runlog_start leaves TBF_RUN_LOG as it found it, so a suite started by
# a suite records too.
case_runlog_nested() {
  logged_repo runlog-nested 'bash "$froot/dev/inner-tests.sh" >/dev/null 2>&1
case_ok outer d'
  logged_suite "$repo/dev/inner-tests.sh" 'case_ok inner-one d
case_ok inner-two d'
  logged_run "$repo" "$log" -
  expect_rc 0
  expect_lines "$log" 1
  expect_fields "$log" "3 5" "dev/fix-tests.sh|1"
}

case_runlog_find_checkout() {
  logged_repo runlog-find-checkout
  logged_run "$repo" - -
  expect_rc 0
  expect_lines "$repo/.git/trail-blazer/suite-runs.tsv" 1
  expect_fields "$repo/.git/trail-blazer/suite-runs.tsv" 7 "$(phys "$repo")"
  # An empty TBF_RUN_LOG is the same as none.
  logged_run "$repo" "" -
  expect_lines "$repo/.git/trail-blazer/suite-runs.tsv" 2
}

# mutant:826-worktree-lost — a .git file counts as no checkout, so a linked worktree records nothing.
case_runlog_find_worktree() {
  local main wt="$tmpbase/runlog-find-worktree.wt"
  logged_repo runlog-find-worktree
  main="$repo/.git/trail-blazer/suite-runs.tsv"
  g worktree add -q -b side "$wt" || why "no worktree"
  logged_run "$wt" - -
  expect_rc 0
  expect_lines "$main" 1
  expect_fields "$main" 7 "$(phys "$wt")"
  # A git variable of the caller's does not move the log.
  mkdir -p "$tmpbase/runlog-elsewhere"
  export GIT_COMMON_DIR="$tmpbase/runlog-elsewhere"
  logged_run "$wt" - -
  unset GIT_COMMON_DIR
  expect_lines "$main" 2
}

# scratch_root DIR GITDIR — a folder marked as harness-scratch.sh marks its roots.
scratch_root() {
  mkdir -p "$1"
  printf '%s\n' 'trail-blazer-flow scratch root v1' 'run-id=fixture' "path=$1" "git-dir=$2" > "$1/.tbf-scratch-root"
}

# mutant:826-scratch-lost — the scratch root's marker is not read, so a copy records nothing.
case_runlog_find_scratch() {
  local main scratch="$tmpbase/tbf-scratch-run-fixture.abc123" linked="$tmpbase/tbf-scratch-run-fixture.def456"
  logged_repo runlog-find-scratch
  main="$repo/.git/trail-blazer/suite-runs.tsv"
  scratch_root "$scratch" "$(phys "$repo")/.git"
  logged_dir "$scratch/implementer-1/repo"
  logged_run "$scratch/implementer-1/repo" - -
  expect_rc 0
  expect_lines "$main" 1
  expect_fields "$main" 7 "$(phys "$scratch/implementer-1/repo")"
  # A marker that is a symlink is not followed.
  mkdir -p "$linked"
  ln -s "$scratch/.tbf-scratch-root" "$linked/.tbf-scratch-root"
  logged_dir "$linked/implementer-1/repo"
  logged_run "$linked/implementer-1/repo" - -
  expect_rc 0
  expect_lines "$main" 1
}

# mutant:826-any-copy — a folder with no .git of its own asks git, which finds the repository around
# it.
case_runlog_find_none() {
  local found
  logged_repo runlog-find-none
  logged_dir "$repo/sub/copy"
  logged_run "$repo/sub/copy" - -
  expect_rc 0
  [ -z "$err" ] || why "stderr: $err"
  found="$(find "$repo" -name suite-runs.tsv)"
  [ -z "$found" ] || why "a log was written: $found"
}

# mutant:826-ci-recorded — CI no longer turns recording off.
case_runlog_ci() {
  local main
  logged_repo runlog-ci
  main="$repo/.git/trail-blazer/suite-runs.tsv"
  logged_run "$repo" - true
  expect_rc 0
  expect_lines "$main" 0
  logged_run "$repo" "$log" true
  expect_lines "$log" 1
  logged_run "$repo" off -
  expect_lines "$main" 0
  [ ! -e "$repo/off" ] || why "off was taken for a file name"
}

# link_farm DIR — DIR as this checkout looks: a symlink to every top-level entry but .git and dev,
# and to every entry of dev/.
link_farm() {
  local dir="$1" e
  mkdir -p "$dir/dev"
  for e in "$root"/* "$root"/.[!.]*; do
    [ -e "$e" ] || continue
    case "${e##*/}" in .git|dev) continue ;; esac
    ln -s "$e" "$dir/${e##*/}"
  done
  for e in "$root"/dev/*; do ln -s "$e" "$dir/dev/${e##*/}"; done
}

# farm_suite DIR SUITE FROM TO — replaces DIR's link to SUITE with a copy in which the lines that
# hold FROM hold TO instead. The link goes first, so that no write reaches this checkout.
farm_suite() {
  rm "$1/dev/$2" && FROM="$3" TO="$4" awk '
    (at = index($0, ENVIRON["FROM"])) {
      $0 = substr($0, 1, at - 1) ENVIRON["TO"] substr($0, at + length(ENVIRON["FROM"])); n++
    }
    { print }
    END { exit n ? 0 : 1 }' "$root/dev/$2" > "$1/dev/$2" || why "farm_suite: '$3' not replaced in $2"
}

case_runlog_plain_names() {
  local pair suite name farm="$tmpbase/runlog-farm" log="$tmpbase/runlog-plain.log"
  stubdir=""
  link_farm "$farm"
  for pair in \
    'hook-tests.sh status-abs case_status_abs' \
    'cleanup-tests.sh empty-needle-guard case_empty_needle_guard' \
    'planning-tests.sh empty-needle-guard case_empty_needle_guard' \
    'lock-tests.sh empty-needle-guard case_empty_needle_guard' \
    'stop-tests.sh help case_help' \
    'mutant-driver-tests.sh empty-needle-guard case_empty_needle_guard' \
    'repeat-cases-tests.sh empty-needle-guard case_empty_needle_guard'
  do
    # shellcheck disable=SC2086
    set -- $pair
    suite="$1"; name="$2"
    farm_suite "$farm" "$suite" "$3()" "$3_gone()"
    rm -f "$log"
    env_run "$farm" "$log" - "dev/$suite" "=$name"
    expect_rc 1
    expect_lines "$log" 1
    expect_fields "$log" "3 4 5 6 9" "dev/$suite|fail|0|1|$name"
  done
}

# mutant:826-pool-name — doctor-tests does not record a pooled case's name, which its own case_bad
# sees only in the child.
case_runlog_pool_names() {
  local fault farm="$tmpbase/runlog-pool-farm" log="$tmpbase/runlog-pool.log"
  stubdir=""
  for fault in fail die; do
    rm -f "$log"
    export DOCTOR_TESTS_FAULT="$fault:empty-needle-guard"
    env_run "$root" "$log" - dev/doctor-tests.sh =empty-needle-guard
    unset DOCTOR_TESTS_FAULT
    expect_rc 1
    expect_fields "$log" "3 4 5 6 9" "dev/doctor-tests.sh|fail|0|1|empty-needle-guard"
  done
  export SELFCHECK_TESTS_FAULT="die:1.1-hooks"
  rm -f "$log"
  env_run "$root" "$log" - dev/selfcheck-tests.sh =1.1-hooks
  expect_fields "$log" "3 4 5 6 9" "dev/selfcheck-tests.sh|fail|0|1|1.1-hooks"
  # With the accounting check turned round it reports a sound run, and that name is recorded too.
  link_farm "$farm"
  farm_suite "$farm" selfcheck-tests.sh '-ne "$selected"' '-eq "$selected"'
  farm_suite "$farm" doctor-tests.sh '-ne "$matched" ]; then' '-eq "$matched" ]; then'
  rm -f "$log"
  env_run "$farm" "$log" - dev/selfcheck-tests.sh =1.1-hooks
  expect_fields "$log" 9 "1.1-hooks harness-accounting"
  unset SELFCHECK_TESTS_FAULT
  rm -f "$log"
  env_run "$farm" "$log" - dev/doctor-tests.sh =empty-needle-guard
  expect_fields "$log" "4 5 6 9" "fail|1|0|harness-accounting"
}

case_runlog_gate() {
  local farm="$tmpbase/runlog-gate-farm" log="$tmpbase/runlog-gate.log" ids
  stubdir=""
  link_farm "$farm"
  rm "$farm/README.md" && : > "$farm/README.md"
  env_run "$root" "$log" - dev/selfcheck.sh "$farm"
  expect_rc 1
  ids="$(sed -n 's/^  FAIL  \([^ ]*\).*/\1/p' <<<"$out" | tr '\n' ' ')"
  [ -n "$ids" ] || why "the gate failed nothing"
  expect_lines "$log" 1
  expect_fields "$log" "3 4 8 9" "dev/selfcheck.sh|fail|$farm|${ids% }"
}

# mutant:826-summary-copies — a failure in a scratch copy is not counted apart.
case_runlog_summary() {
  local copy=/tmp/tbf-scratch-run-1.abc123/a/repo want
  logged_repo runlog-summary
  {
    printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
      2027-01-01T10:00:00Z 5 dev/lock-tests.sh pass 3 0 /w/repo - - \
      2027-01-02T10:00:00Z 7 dev/hook-tests.sh fail 1 2 /w/repo - 'zeta alpha' \
      2027-01-01T09:00:00Z 4 dev/hook-tests.sh fail 2 1 "$copy" =x zeta
    echo 'not a line'
    printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
      2027-01-03T10:00:00Z 1 dev/lock-tests.sh pass 3 0 "$copy" - - \
      2027-01-01T11:00:00Z 2 dev/hook-tests.sh fail 0 11 /w/repo - 'Beta t t t t t t t t t t'
  } > "$log"
  want="== suite runs: 5 from 2027-01-01T09:00:00Z to 2027-01-03T10:00:00Z, $log ==
dev/hook-tests.sh runs=3 failed=3 in-copies=1 seconds=13
    10 t
    2 zeta
    1 Beta
    1 alpha
dev/lock-tests.sh runs=2 failed=0 in-copies=0 seconds=6
unreadable lines: 1"
  env_run "$repo" "$log" true dev/local/run-log.sh
  expect_rc 0
  expect_stdout "$want"
  # With TBF_RUN_LOG unset it reads the checkout's own log, CI set or not; off means the same here.
  mkdir -p "$repo/.git/trail-blazer"
  printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
    2027-01-01T10:00:00Z 5 dev/lock-tests.sh pass 3 0 /w/repo - - > "$repo/.git/trail-blazer/suite-runs.tsv"
  want="== suite runs: 1 from 2027-01-01T10:00:00Z to 2027-01-01T10:00:00Z, $(phys "$repo")/.git/trail-blazer/suite-runs.tsv ==
dev/lock-tests.sh runs=1 failed=0 in-copies=0 seconds=5"
  env_run "$repo" - true dev/local/run-log.sh
  expect_stdout "$want"
  env_run "$repo" off - dev/local/run-log.sh
  expect_stdout "$want"
  env_run "$repo" "$repo/none.tsv" - dev/local/run-log.sh
  expect_rc 0
  expect_stdout "no suite runs recorded in $repo/none.tsv"
  env_run "$repo" "$log" - dev/local/run-log.sh --bogus
  expect_rc 2
  expect_err "usage: bash dev/local/run-log.sh"
  [ -z "$out" ] || why "--bogus: stdout: $out"
  env_run "$repo" "$log" - dev/local/run-log.sh --help
  expect_rc 0
  expect_out "usage: bash dev/local/run-log.sh"
  logged_dir "$tmpbase/runlog-summary-bare"
  env_run "$tmpbase/runlog-summary-bare" - - dev/local/run-log.sh
  expect_rc 1
  expect_err "no suite log location"
  [ -z "$out" ] || why "no location: stdout: $out"
}

# ---------------------------------------------------------------------------------------------
# This file's own helpers.

case_empty_needle_guard() {
  local helper saved_ok saved_why
  empty_repo empty-needle-guard
  out="fixture stdout"; err="fixture stderr"; rc=0
  for helper in expect_out expect_no_out expect_err expect_line expect_stdout expect_log; do
    saved_ok="$__ok"; saved_why="$__why"
    __ok=1; __why=""
    "$helper" ""
    if [ "$__ok" -eq 1 ]; then
      saved_ok=0; saved_why="${saved_why}$helper accepted an empty needle\n"
    fi
    __ok="$saved_ok"; __why="$saved_why"
  done
}

# ---------------------------------------------------------------------------------------------
# The exact-name filter of the real suites.
# mutant:826-stop-unwired — stop-tests never ends its log entry, so its run leaves no line.

# exact_case SUITE NAME — "=NAME" runs that case alone, "=" with NAME's last character dropped
# matches nothing, and the dropped form without "=" still runs it. The first run also records one
# line in the local suite log, which shows that SUITE is wired to it.
exact_case() {
  local suite_name="$1" want="$2" short="${2%?}" got lines log="$tmpbase/exact-$1.log"
  got="$(TBF_RUN_LOG="$log" HARNESS_FORGE=github "$bash_bin" "$root/dev/$suite_name" "=$want" 2>&1)"
  rc=$?
  expect_lines "$log" 1
  expect_fields "$log" "3 4 5 6 8 9" "dev/$suite_name|pass|1|0|=$want|-"
  [ "$rc" -eq 0 ] || why "$suite_name =$want: exit $rc"
  lines="$(grep -cE '^  (PASS|FAIL)  ' <<<"$got")"
  [ "$lines" -eq 1 ] || why "$suite_name =$want: $lines case lines"
  grep -qF -- "  PASS  $want — " <<<"$got" || why "$suite_name =$want: no PASS line"
  got="$(HARNESS_FORGE=github "$bash_bin" "$root/dev/$suite_name" "=$short" 2>&1)"
  rc=$?
  [ "$rc" -eq 1 ] || why "$suite_name =$short: exit $rc"
  grep -qF -- "no case name contains '=$short'" <<<"$got" || why "$suite_name =$short: matched a case"
  got="$(HARNESS_FORGE=github "$bash_bin" "$root/dev/$suite_name" "$short" 2>&1)"
  grep -qF -- "  PASS  $want — " <<<"$got" || why "$suite_name $short: did not run $want"
}

# self_test_case SUITE — the same for a harness-* self-test, which is no table row.
self_test_case() {
  local got
  got="$("$bash_bin" "$root/dev/$1" =harness-dead-cas 2>&1)"
  grep -qF -- "no case name contains '=harness-dead-cas'" <<<"$got" || why "$1: a truncated self-test name matched"
  got="$("$bash_bin" "$root/dev/$1" =harness-dead-case 2>&1)"
  [ "$(grep -cE '^  (PASS|FAIL)  ' <<<"$got")" -eq 1 ] || why "$1 =harness-dead-case: not one case line"
  grep -qF -- "  PASS  harness-dead-case — " <<<"$got" || why "$1 =harness-dead-case: no PASS line"
}

case_exact_selfcheck() { exact_case selfcheck-tests.sh 1.7-comment; self_test_case selfcheck-tests.sh; }
case_exact_doctor()    { exact_case doctor-tests.sh empty-needle-guard; self_test_case doctor-tests.sh; }
case_exact_hook()      { exact_case hook-tests.sh status-abs; }
case_exact_cleanup()   { exact_case cleanup-tests.sh empty-needle-guard; }
case_exact_planning()  { exact_case planning-tests.sh empty-needle-guard; }
case_exact_lock()      { exact_case lock-tests.sh empty-needle-guard; }
case_exact_stop()      { exact_case stop-tests.sh help; }
case_exact_driver()    { exact_case mutant-driver-tests.sh empty-needle-guard; }
case_exact_repeat()    { exact_case repeat-cases-tests.sh help; }

# ---------------------------------------------------------------------------------------------
cases=(
  "nothing-no-base|case_nothing_no_base|with no base no case runs: one line, exit 0, and --list prints nothing"
  "nothing-other-file|case_nothing_other_file|a change outside the suites runs nothing and says so in one line"
  "nothing-helper|case_nothing_helper|a changed helper and comment run nothing and are counted in a note"
  "select-body|case_select_body|an edited case body selects that case alone"
  "select-added|case_select_added|an added case is selected"
  "select-row|case_select_row|an edited row selects its case"
  "select-shared|case_select_shared|a changed function selects every row that names it"
  "select-table-field|case_select_table_field|a four-field table names the function in its third field; a none row is selected by its row alone"
  "select-one-line|case_select_one_line|a function complete on one line ends there: its edit selects it, a later comment does not"
  "select-deletion|case_select_deletion|a line deleted inside a body selects the case; one deleted just after it does not"
  "select-deleted-case|case_select_deleted_case|a case deleted whole selects nothing"
  "select-heredoc|case_select_heredoc|an edit below a heredoc holding a brace and a definition belongs to the case"
  "select-brace-at-line-end|case_select_brace_at_line_end|a body closed at the end of a line ends there, so a later comment selects nothing"
  "select-uncommitted|case_select_uncommitted|an uncommitted edit is compared"
  "select-untracked|case_select_untracked|every case of an untracked suite is selected"
  "select-env-base|case_select_env_base|REPEAT_CASES_SINCE gives the base and --since wins over it"
  "select-merge-base|case_select_merge_base|the comparison starts at the merge base, not at the base's tip"
  "real-select|case_real_select|one edited function in each real suite selects exactly that case"
  "run-exact-name|case_run_exact_name|a case whose name is part of another's runs alone"
  "run-count-failures|case_run_count_failures|failures are counted, the first one's output is capped and a reproduce line that works is printed"
  "run-needs-pass-line|case_run_needs_pass_line|a run passes only with exit 0 and the case's PASS line"
  "run-no-result|case_run_no_result|a run that leaves no result failed, and the other runs still happen"
  "run-parallel|case_run_parallel|two jobs run two runs at once"
  "run-budget|case_run_budget|no run starts past the budget, the runs alternate between cases and a shortfall is printed"
  "run-defaults|case_run_defaults|40 runs, 12 at a time, when nothing is set"
  "run-formula|case_run_formula|the budget is 60 plus 30 a case, at most 300"
  "run-environment|case_run_environment|a run sees the github forge, no REPEAT_CASES_ or shard variable and an empty stdin"
  "refuse-base|case_refuse_base|a base that cannot be used exits 2 with nothing run"
  "refuse-table|case_refuse_table|a changed suite that cannot be parsed exits 2 with nothing run"
  "refuse-args|case_refuse_args|a bad flag or number exits 2 with usage on stderr"
  "help|case_help|-h and --help print the usage"
  "runlog-line|case_runlog_line|a run appends one line of nine fields, with the seconds between two date readings"
  "runlog-names|case_runlog_names|every failing name is on the line, in order"
  "runlog-same-output|case_runlog_same_output|recording changes neither stdout, stderr nor the exit status"
  "runlog-unwritable|case_runlog_unwritable|a log that cannot be written changes nothing and prints nothing"
  "runlog-nested|case_runlog_nested|only the outermost run records"
  "runlog-find-checkout|case_runlog_find_checkout|with no TBF_RUN_LOG the line goes into the checkout's git common dir"
  "runlog-find-worktree|case_runlog_find_worktree|a linked worktree records in the main checkout's git common dir"
  "runlog-find-scratch|case_runlog_find_scratch|a scratch copy records in the git common dir its root's marker names"
  "runlog-find-none|case_runlog_find_none|a copy with no .git and no marker records nothing, even inside a repository"
  "runlog-ci|case_runlog_ci|CI and TBF_RUN_LOG=off record nothing; an explicit path records under CI"
  "runlog-plain-names|case_runlog_plain_names|each unpooled suite records the name of a failing case"
  "runlog-pool-names|case_runlog_pool_names|the pooled suites record a failed case, a dead one and harness-accounting"
  "runlog-gate|case_runlog_gate|the gate records the ids of its failing assertions"
  "runlog-summary|case_runlog_summary|the summary counts runs, failures, copy failures and failed cases per command"
  "empty-needle-guard|case_empty_needle_guard|every needle-taking helper refuses an empty needle"
  "exact-selfcheck|case_exact_selfcheck|selfcheck-tests runs exactly the case or self-test written =<name>"
  "exact-doctor|case_exact_doctor|doctor-tests runs exactly the case or self-test written =<name>"
  "exact-hook|case_exact_hook|hook-tests runs exactly the case written =<name>"
  "exact-cleanup|case_exact_cleanup|cleanup-tests runs exactly the case written =<name>"
  "exact-planning|case_exact_planning|planning-tests runs exactly the case written =<name>"
  "exact-lock|case_exact_lock|lock-tests runs exactly the case written =<name>"
  "exact-stop|case_exact_stop|stop-tests runs exactly the case written =<name>"
  "exact-driver|case_exact_driver|mutant-driver-tests runs exactly the case written =<name>"
  "exact-repeat|case_exact_repeat|this suite runs exactly the case written =<name>"
)

matched=0
for row in "${cases[@]}"; do
  name="${row%%|*}"
  matches_filter "$name" || continue
  matched=$((matched+1))
  rest="${row#*|}"
  fn="${rest%%|*}"
  desc="${rest#*|}"
  __ok=1; __why=""
  out=""; err=""; rc=0
  # mutant:789-fn-guard — renames a cases=() row's target function in a scratch copy of this
  #   suite; this declare -F guard must report that row FAIL naming the missing function.
  if declare -F "$fn" >/dev/null 2>&1; then
    "$fn"
  else
    __ok=0; __why="${__why}case function '$fn' is not defined (deleted or renamed?) — this row never ran\n"
  fi
  if [ "$__ok" -eq 1 ]; then
    case_ok "$name" "$desc"
  else
    case_bad "$name" "$desc"
    printf '%b' "$__why" | sed 's/^/    /'
    printf '%s\n' "$out" | sed -n '1,40p' | sed 's/^/    | /'
    printf '%s\n' "$err" | sed -n '1,20p' | sed 's/^/    ! /'
  fi
done

if [ "$matched" -eq 0 ]; then
  echo "no case name contains '$filter'"
  exit 1
fi

echo
echo "== summary: $pass pass, $fail fail =="
runlog_end
if [ "$fail" -gt 0 ]; then
  exit 1
fi
exit 0
