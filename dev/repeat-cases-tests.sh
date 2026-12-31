#!/usr/bin/env bash
#
# repeat-cases-tests.sh — fixture harness for dev/repeat-cases.sh (#789).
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
# checkout, and real-select copies them into a fixture repo.
#
# needle_required NAME NEEDLE (#262) — guards every needle-taking helper: an empty NEEDLE would
# match everything, so it fails the case instead.
set -uo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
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
case_bad() { echo "  FAIL  $1 — $2"; fail=$((fail+1)); }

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

# The case records what a run sees: the forge, inherited variables and whether stdin holds anything.
case_run_environment() {
  local functions rows
  functions="$(printf '%s\n' \
    'case_env() {' \
    '  seen="$(compgen -e | grep -E "^REPEAT_CASES_|_TESTS_SHARD$" | tr "\n" " ")"' \
    '  input=empty; if read -r line; then input=data; fi' \
    '  note "forge=${HARNESS_FORGE:-unset} seen=[$seen] stdin=$input"' \
    '}')"
  rows='  "env|case_env|records"'
  new_repo run-environment "$functions" "$rows"
  write_suite "$suite" "$functions" '  "env|case_env|edited"'
  commit
  set_runs=1
  set_since="$base"
  out="$(cd "$repo" && echo data | HARNESS_FORGE=gitlab PLANNING_TESTS_SHARD=1/2 DOCTOR_TESTS_SHARD=1/2 \
    REPEAT_CASES_SINCE="$set_since" REPEAT_CASES_RUNS=1 REPEAT_CASES_JOBS=2 REPEAT_CASES_BUDGET=600 \
    "$bash_bin" dev/repeat-cases.sh 2>"$repo.err")"
  rc=$?
  expect_rc 0
  expect_log "forge=github seen=[] stdin=empty"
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

# exact_case SUITE NAME — "=NAME" runs that case alone, "=" with NAME's last character dropped
# matches nothing, and the dropped form without "=" still runs it.
exact_case() {
  local suite_name="$1" want="$2" short="${2%?}" got lines
  got="$(HARNESS_FORGE=github "$bash_bin" "$root/dev/$suite_name" "=$want" 2>&1)"
  rc=$?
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
if [ "$fail" -gt 0 ]; then
  exit 1
fi
exit 0
