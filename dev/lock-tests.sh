#!/usr/bin/env bash
#
# lock-tests.sh — fixture-based negative-test harness for bin/harness-lock.sh (#232) and
# bin/harness-scratch.sh (#742; its own runner and helpers are under SCRATCH ROOTS below).
#
# Usage: bash dev/lock-tests.sh [name-filter] — same output contract as dev/cleanup-tests.sh and
# dev/doctor-tests.sh: one PASS/FAIL line per case, a `== summary: N pass, M fail ==` footer,
# exit 0 iff nothing failed; a filter with no match exits 1. The name-filter is a substring of case
# names; "=<name>" runs exactly the case with that name.
#
# Every write happens under one `mktemp -d` root, removed via an EXIT trap, apart from the run's
# line in the local suite log (dev/local/run-log.sh). Each fixture is a
# real, throwaway git repo (mk_repo: one empty commit on a branch renamed to "main"), with its
# own HOME/XDG_CONFIG_HOME. $tmpbase itself is resolved through `pwd -P` right after mktemp — on
# macOS, mktemp -d lives under /var, a symlink to /private/var, and bin/harness-lock.sh's own
# `checkout-path` field and its not-a-git-repo check both resolve paths with `pwd -P` too; without
# this, a fixture path comparison could spuriously fail purely on an unresolved symlink prefix,
# not a real behavior difference (case 13, case 17).
#
# RUNNER SHAPE — deliberately NOT dev/cleanup-tests.sh's run_cleanup idiom
# (`cleanup_out="$(cd "$dir" && … 2>&1)"`, which captures the whole compound command through
# `$(…)`): run_lock() below does a plain `cd "$dir"` statement (not a subshell), invokes
# bin/harness-lock.sh with stdout and stderr redirected straight to two separate files
# (`.lock-out` / `.lock-err`, #232 kickback 1 finding 2 — see the runner's own comment below),
# reads $? into $lock_rc, cds back, then reads those files into $lock_stdout/$lock_stderr (plus
# $lock_out, the two concatenated). Two reasons for the no-subshell shape: (1) the general shape
# matches the RESOLVED runner idiom for this file; (2) bash's own `$$` parameter resolves to the
# INVOKING shell's pid even inside a `( … )` subshell (a subshell's real OS pid is $BASHPID, not
# $$) — so wrapping the invocation in a subshell would fork an extra process whose pid becomes
# bin/harness-lock.sh's own $PPID, which would never equal this file's own top-level $$, breaking
# cases 19/20's fallback-pid assertion (case 19's own comment below records the measured proof).
# Avoiding subshells everywhere (not just for 19/20) keeps one runner for the cases that drive
# the script synchronously; not-a-git-repo and release-race-lax-mkdir need another environment and
# invoke the script directly, also outside any subshell. The one exception is the race cases (#482's reclaim races and #809's
# lax-`mkdir` acquire and reclaim races): they need two real `acquire` processes alive at once, held
# at barriers, so start_contender launches those as backgrounded processes instead (see RECLAIM RACE
# HARNESS below); reclaim-marker-dead stays on run_lock.
#
# CLAUDE_PID PER FIXTURE (RESOLVED): every case passes an explicit CLAUDE_PID value to run_lock —
# live-holder fixtures pass "$$" (this harness's own pid, alive for the whole run), stale
# fixtures use an exited-and-reaped pid (dead_pid(): a backgrounded subshell that exits on its
# own, waited on immediately, so its pid is guaranteed dead and not yet recycled). The two fallback
# cases (19, 20) are the only ones that depend on invocation shape instead of an explicit value:
# 19 passes the sentinel "UNSET", routing run_lock through
# `bash -c 'unset CLAUDE_PID; exec "$@"' _ bash harness-lock.sh acquire` (exec keeps the same
# pid, so bin/harness-lock.sh's own $PPID is this file's $$); 20 passes the literal garbage value
# "not-a-pid" through the normal direct-invocation branch. The race contenders (#482, #809) are
# the other exception: each is launched with its own live owner pid, passed both as CLAUDE_PID and
# as --owner-pid, never this harness's $$.
#
# LIVE PROBE (mandatory per the plan, LESSON 2026-09-01): measured 2026-09-08 in this real
# checkout, from two separate Bash tool invocations. Call 1 printed CLAUDE_PID=99359 (that call's
# own $PPID/$$ were 99359/35146 — different from each other and from call 2's), then
# `bash bin/harness-lock.sh acquire` printed `run-id=run-20260908T002144Z-99359` (rc 0). Call 2
# printed the SAME CLAUDE_PID=99359 (its own $PPID/$$ were 99359/35243 — a fresh shell again),
# then `bash bin/harness-lock.sh acquire` again printed the holder record
# (run-id=run-20260908T002144Z-99359, pid=99359, host=Marks-MacBook-Pro.local, harness-version
# 2.6.1, checkout-path=/Users/kermit/Development/Kermit/trail-blazer-flow) and exited 3 (refused,
# not reclaimed) — the required outcome. `bash bin/harness-lock.sh release --force` then cleared
# it (confirmed via `status` -> state=free immediately after). The recorded pid equalled
# CLAUDE_PID in both calls, confirming the session process (not the per-call shell, whose own
# $$ differed between the two calls: 35146 vs 35243) is what gets recorded.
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

tmpbase="$(mktemp -d)"
tmpbase="$(cd "$tmpbase" && pwd -P)"
cleanup() {
  if [ -n "$tmpbase" ] && [ -d "$tmpbase" ]; then
    # A failed scratch case can leave a read-only folder behind.
    find "$tmpbase" -type d -exec chmod u+rwx {} + 2>/dev/null
    rm -rf "$tmpbase"
  fi
}
trap cleanup EXIT

if ! command -v jq >/dev/null 2>&1; then
  echo "  FAIL  jq not installed — required by dev/lock-tests.sh's harness-version comparison"
  exit 1
fi

bash_bin="$(command -v bash)"
# Absolute paths of the real binaries the reclaim-race shims forward to, captured before any
# PATH change so a shim can never find itself.
real_mkdir="$(command -v mkdir)"
real_rm="$(command -v rm)"
real_sleep="$(command -v sleep)"
real_find="$(command -v find)"
real_git="$(command -v git)"
real_pwd="$(type -P pwd)"
real_cp="$(command -v cp)"

pass=0; fail=0
case_ok()  { echo "  PASS  $1 — $2"; pass=$((pass+1)); }
case_bad() { echo "  FAIL  $1 — $2"; fail=$((fail+1)); runlog_fail "$1"; }

# ---------------------------------------------------------------------------------------------
# Fixture builders.

# mk_repo NAME — a fresh, throwaway git repo under $tmpbase/NAME: one empty commit on a branch
# renamed to "main", local identity + gpgsign off, its own home/xdgcfg dirs. No remote. Prints
# the fixture path (already under the resolved $tmpbase).
mk_repo() {
  # Two statements on purpose: in one `local name=… dir="…$name"` the second expansion would read the
  # runner loop's global $name, not this argument, and a case calling mk_repo twice would get one dir.
  local name="$1"
  local dir="$tmpbase/$name"
  mkdir -p "$dir/home" "$dir/xdgcfg"
  (
    cd "$dir" &&
    git init -q &&
    git config user.name "lock-tests" &&
    git config user.email "lock-tests@example.invalid" &&
    git config commit.gpgsign false &&
    git symbolic-ref HEAD refs/heads/main &&
    git commit -q --allow-empty -m init
  )
  printf '%s' "$dir"
}

# dead_pid — a pid guaranteed dead and not yet recycled: backgrounds a subshell that exits on its
# own, waits on it, and prints its pid. The wait guarantees the child has exited and been reaped
# before its pid is handed out: bin/harness-lock.sh's pid_alive checks `kill -0` and then `ps -p`,
# and a child that is still running, or exited but not yet reaped, passes both. Call it as
# `$(dead_pid)` — the background job and the wait both happen inside the one subshell the command
# substitution forks, which has its own job table.
# It must not go back to starting a long-lived child and killing it straight away: the TERM can
# land while the freshly forked child is still a bash resetting the signal handlers it inherited
# (this suite's `trap cleanup EXIT` makes bash catch TERM; traced with bash 5.2 on Linux), where
# it is recorded and then dropped at the exec — the child outlives the kill and `wait` blocks for
# its whole lifetime. Nothing is signalled here, so there is no such window.
dead_pid() {
  ( exit 0 ) &
  local p=$!
  wait "$p" 2>/dev/null
  printf '%s' "$p"
}

# write_lock DIR RUNID PID HOST STARTED VERSION CHECKOUT — writes a lock directly under
# DIR/.git/trail-blazer/lock (every DIR here is a plain, non-worktree mk_repo fixture, so its
# git-common-dir is always DIR/.git), in the same six-file layout bin/harness-lock.sh itself
# writes — bypassing `acquire` so a malformed/stale record can be constructed directly. Any field
# given as the literal string OMIT is not written at all (cases 6/7 need an incomplete record).
write_lock() {
  local dir="$1" runid="$2" pid="$3" host="$4" started="$5" version="$6" checkout="$7"
  local ld="$dir/.git/trail-blazer/lock"
  mkdir -p "$ld"
  [ "$runid" = "OMIT" ]    || printf '%s' "$runid"    > "$ld/run-id"
  [ "$pid" = "OMIT" ]      || printf '%s' "$pid"      > "$ld/pid"
  [ "$host" = "OMIT" ]     || printf '%s' "$host"     > "$ld/host"
  [ "$started" = "OMIT" ]  || printf '%s' "$started"  > "$ld/started-at"
  [ "$version" = "OMIT" ]  || printf '%s' "$version"  > "$ld/harness-version"
  [ "$checkout" = "OMIT" ] || printf '%s' "$checkout" > "$ld/checkout-path"
}

lockdir_of() { printf '%s/.git/trail-blazer/lock' "$1"; }
reclaimdir_of() { printf '%s/.git/trail-blazer/reclaim' "$1"; }

# ---------------------------------------------------------------------------------------------
# Runner + assertion helpers.

# run_lock DIR CLAUDE_PID_VALUE ARGS... — see the header's "RUNNER SHAPE" note. CLAUDE_PID_VALUE
# is either a literal value to export as CLAUDE_PID, or the sentinel "UNSET" (case 19 only) to
# route through the documented `bash -c 'unset CLAUDE_PID; exec "$@"'` idiom instead. stdout and
# stderr are captured to SEPARATE files (`.lock-out` / `.lock-err`, #232 kickback 1 finding 2) so
# a case can assert on one stream specifically — most of bin/harness-lock.sh's diagnostic text
# (usage, refusal messages, the not-a-git-repo message) is written to stderr, while only
# `run-id=`, `state=`/`lock-path=`/the holder record on a clean `status`, `released=`, and the
# `stale reclaim:` audit line are stdout. Of those, only the fresh-acquire `run-id=` line is
# actually asserted per-stream — case_acquire_fresh (#232 kickback 2, see the
# expect_last_line_prefix/run_id_from_out note below) — because it is the only one an acceptance
# criterion in this file names a stream for; `state=`/`lock-path=`, `released=`, and the
# `stale reclaim:` audit line stay asserted only against the merged capture. Leaves
# $lock_rc/$lock_stdout/$lock_stderr set as globals, plus $lock_out — the two streams concatenated
# (stdout then stderr) — kept for the cases that only ever assert presence and don't care which
# stream carries it.
#
# TBF_OWNER_PID CONTROL (#408): run_lock also always exports TBF_OWNER_PID="$lock_tbf_owner" — a
# new global, reset to "" by the runner loop before every case — to BOTH branches below, including
# the UNSET one. An empty value means unset to bin/harness-lock.sh itself (its own check is
# `[ -n "${TBF_OWNER_PID:-}" ]`), so a case that never sets $lock_tbf_owner runs exactly as before
# #408; explicitly assigning it every time (rather than leaving it to inherit) keeps a developer's
# own real TBF_OWNER_PID, if any, from ever leaking into a fixture.
#
# CLAUDE_CODE_SESSION_ID CONTROL (#251): run_lock likewise always exports
# CLAUDE_CODE_SESSION_ID="$lock_session_id" to both branches, a global reset to "" by the runner
# loop before every case. An empty value is what the run journal records as `session: ""`, so a
# case that never sets it never inherits the developer's own real session id; the journal-session-id
# case assigns it explicitly to pin what is recorded.
lock_rc=0
lock_out=""
lock_stdout=""
lock_stderr=""
lock_tbf_owner=""
lock_session_id=""
run_lock() {
  local dir="$1" pidval="$2"; shift 2
  local orig; orig="$(pwd)"
  cd "$dir" || { lock_rc=90; lock_out="cd $dir failed"; lock_stdout=""; lock_stderr=""; return; }
  if [ "$pidval" = "UNSET" ]; then
    HOME="$dir/home" XDG_CONFIG_HOME="$dir/xdgcfg" TBF_OWNER_PID="$lock_tbf_owner" \
      CLAUDE_CODE_SESSION_ID="$lock_session_id" \
      "$bash_bin" -c 'unset CLAUDE_PID; exec "$@"' _ "$bash_bin" "$root/bin/harness-lock.sh" "$@" \
      > "$dir/.lock-out" 2> "$dir/.lock-err"
  else
    HOME="$dir/home" XDG_CONFIG_HOME="$dir/xdgcfg" CLAUDE_PID="$pidval" TBF_OWNER_PID="$lock_tbf_owner" \
      CLAUDE_CODE_SESSION_ID="$lock_session_id" \
      "$bash_bin" "$root/bin/harness-lock.sh" "$@" \
      > "$dir/.lock-out" 2> "$dir/.lock-err"
  fi
  lock_rc=$?
  cd "$orig" || true
  lock_stdout="$(cat "$dir/.lock-out" 2>/dev/null)"
  lock_stderr="$(cat "$dir/.lock-err" 2>/dev/null)"
  lock_out="$(cat "$dir/.lock-out" "$dir/.lock-err" 2>/dev/null)"
}

# expect/expect_absent/expect_rc/expect_count — assert against $lock_out (stdout+stderr
# concatenated) /$lock_rc. All set $__ok=0 and append to $__why on failure. ASCII-only short
# stems.
#
# expect_out/expect_err/expect_absent_out/expect_absent_err/expect_count_err — the
# stream-specific siblings (#232 kickback 1 finding 2), asserting against $lock_stdout /
# $lock_stderr alone so a case can pin WHICH stream carries a message, not merely that it
# appears somewhere in the process's total output.
#
# expect_last_line_prefix/run_id_from_out both read $lock_stdout alone too (#232 kickback 2 —
# the only acceptance criterion in this file naming a specific stream, "run-id=<id> as the LAST
# line of stdout", was previously checked against the merged $lock_out, which a mutant moving
# that echo to stderr survived whenever stdout happened to be otherwise empty). case_acquire_fresh
# additionally asserts `expect_out "run-id="` and `expect_absent_err "run-id="` directly, so the
# fresh-acquire acceptance criterion is pinned three ways. run-id= is the ONLY one of the streams
# named in the runner-shape comment above that is asserted per-stream this way; state=/lock-path=,
# released=, and the stale-reclaim audit line are still asserted only against the merged $lock_out
# (see that comment) because no acceptance criterion in this file names a stream for them.
# needle_required NAME NEEDLE (#262) — guards every needle-taking helper below: an empty NEEDLE
# degenerates `grep -qF -- ""`/`grep -cF -- ""` into an unconditional match (and, for
# expect_last_line_prefix, `case "$last" in ""*)` degenerates to the unconditional `*)`), so treat
# an empty needle as a harness bug IN THE CASE, not a fact about the script under test. Sets
# $__ok=0, appends "<NAME>: empty needle (harness bug)\n" to $__why, and returns 1; returns 0 when
# the needle is non-empty. Callers do `needle_required <own-name> "$1" || return 0` — returning 0
# to the CALLER's caller (not 1), so a guarded helper never leaves a stray non-zero exit status
# behind for an `&&`/`||`/`if` chain built on it.
needle_required() {
  if [ -z "$2" ]; then
    __ok=0
    __why="${__why}$1: empty needle (harness bug)\n"
    return 1
  fi
  return 0
}

# All nine needle-taking helpers below are guarded by needle_required (#262). expect/
# expect_absent/expect_out/expect_err/expect_absent_out/expect_absent_err are fed via a
# here-string (`<<<"$lock_out"`/`<<<"$lock_stdout"`/`<<<"$lock_stderr"`, #255) rather than piping a
# `printf '%s\n' ...` writer into `grep`'s quiet mode: that early-exit reader exits on its first
# match, which can send the printf writer SIGPIPE and, under this file's `set -uo pipefail`, turn
# a genuine match into a reported pipeline failure — a here-string has no writer process, so no
# SIGPIPE is possible, and it appends exactly one trailing newline, the same as the piped printf
# did, so grep's fixed-string semantics are unchanged. expect_count/expect_count_err's `-cF`
# counters move to the same here-string idiom for uniformity — they are not early-exit readers, so
# not a SIGPIPE exposure.
expect() {
  needle_required expect "$1" || return 0
  grep -qF -- "$1" <<<"$lock_out" || { __ok=0; __why="${__why}missing: $1\n"; }
}
expect_absent() {
  needle_required expect_absent "$1" || return 0
  grep -qF -- "$1" <<<"$lock_out" && { __ok=0; __why="${__why}unexpected: $1\n"; }
}
expect_out() {
  needle_required expect_out "$1" || return 0
  grep -qF -- "$1" <<<"$lock_stdout" || { __ok=0; __why="${__why}missing on stdout: $1\n"; }
}
expect_err() {
  needle_required expect_err "$1" || return 0
  grep -qF -- "$1" <<<"$lock_stderr" || { __ok=0; __why="${__why}missing on stderr: $1\n"; }
}
expect_absent_out() {
  needle_required expect_absent_out "$1" || return 0
  grep -qF -- "$1" <<<"$lock_stdout" && { __ok=0; __why="${__why}unexpected on stdout: $1\n"; }
}
expect_absent_err() {
  needle_required expect_absent_err "$1" || return 0
  grep -qF -- "$1" <<<"$lock_stderr" && { __ok=0; __why="${__why}unexpected on stderr: $1\n"; }
}
expect_rc() {
  [ "$lock_rc" -eq "$1" ] || { __ok=0; __why="${__why}rc: expected $1, got $lock_rc\n"; }
}
expect_count() {
  local needle="$1" want="$2" got
  needle_required expect_count "$needle" || return 0
  got="$(grep -cF -- "$needle" <<<"$lock_out")"
  [ "$got" -eq "$want" ] || { __ok=0; __why="${__why}count: expected $want of '$needle', got $got\n"; }
}
expect_count_err() {
  local needle="$1" want="$2" got
  needle_required expect_count_err "$needle" || return 0
  got="$(grep -cF -- "$needle" <<<"$lock_stderr")"
  [ "$got" -eq "$want" ] || { __ok=0; __why="${__why}count(stderr): expected $want of '$needle', got $got\n"; }
}
expect_last_line_prefix() {
  needle_required expect_last_line_prefix "$1" || return 0
  local last
  last="$(printf '%s\n' "$lock_stdout" | grep -v '^$' | tail -1)"
  case "$last" in
    "$1"*) : ;;
    *) __ok=0; __why="${__why}last line of stdout: expected prefix '$1', got '$last'\n" ;;
  esac
}
run_id_from_out() { printf '%s\n' "$lock_stdout" | sed -n 's/^run-id=//p' | tail -1; }

# ---------------------------------------------------------------------------------------------
# RECLAIM RACE HARNESS (#482). Two real `acquire` processes are held at barriers inside
# bin/harness-lock.sh, so the interleaving is decided by files, never by sleeps. A barrier is a
# PATH shim for `mkdir` or `rm` that, only for one command of the script (in mk_barrier_shims:
# mkdir of .../trail-blazer/reclaim, and remove_lock's rm, whose arguments include
# .../trail-blazer/lock/run-id), writes `arrived-<point>-<id>` into $dir/.barrier, then waits for
# `go-<point>-<id>` and finally `exec`s the real binary with its argv unchanged. That shim only ever
# delays: every other mkdir/rm call (and a gated one, once released) is the real binary.
# `arrived-mkdir-a` AND `arrived-mkdir-b` both existing proves both contenders passed the stale
# check before either took the marker. The #809 race cases replace the `mkdir` shim with
# mk_lax_mkdir's, which also gates the lock's own mkdir (point `mkdir-lock`) and, unlike the other,
# changes what a gated call reports. Every wait polls in 1s slices against a $SECONDS deadline; a
# timeout fails the case, releases every barrier and reaps every contender and owner.

# mk_barrier_shims DIR — writes DIR/.shims/{mkdir,rm} and DIR/.barrier. Built with printf lines;
# the real binaries' absolute paths are substituted in at build time.
mk_barrier_shims() {
  local dir="$1" cmd real key f
  mkdir -p "$dir/.shims" "$dir/.barrier"
  for cmd in mkdir rm; do
    if [ "$cmd" = mkdir ]; then
      real="$real_mkdir"; key='*/trail-blazer/reclaim'
    else
      real="$real_rm"; key='*/trail-blazer/lock/run-id'
    fi
    f="$dir/.shims/$cmd"
    {
      printf '%s\n' "#!$bash_bin"
      printf '%s\n' 'point="${0##*/}"'
      printf '%s\n' 'gate=0'
      printf '%s\n' 'case " ${LOCK_BARRIER_POINTS:-} " in'
      printf '%s\n' '  *" $point "*)'
      printf '%s\n' '    for a in "$@"; do'
      printf '%s\n' "      case \"\$a\" in $key) gate=1 ;; esac"
      printf '%s\n' '    done ;;'
      printf '%s\n' 'esac'
      printf '%s\n' 'if [ "$gate" -eq 1 ]; then'
      printf '%s\n' '  : > "$LOCK_BARRIER_DIR/arrived-$point-$LOCK_BARRIER_ID"'
      printf '%s\n' '  deadline=$((SECONDS+60))'
      printf '%s\n' '  while [ ! -e "$LOCK_BARRIER_DIR/go-$point-$LOCK_BARRIER_ID" ] && [ "$SECONDS" -lt "$deadline" ]; do'
      printf '%s\n' "    \"$real_sleep\" 1"
      printf '%s\n' '  done'
      printf '%s\n' 'fi'
      printf '%s\n' "exec \"$real\" \"\$@\""
    } > "$f"
    chmod +x "$f"
  done
}

# mk_lax_mkdir DIR — replaces DIR/.shims/mkdir (call it after mk_barrier_shims) with a `mkdir` that
# reports success to two racing calls, as uutils' can. It treats .../trail-blazer/lock and
# .../trail-blazer/reclaim specially: a call that starts while the path is absent stops at its
# barrier (`mkdir-lock` for the lock, `mkdir` for the marker) when LOCK_BARRIER_POINTS names it,
# then runs the real `mkdir -p`, which succeeds even if the other contender made the directory
# meanwhile. A call that finds the path present, and every other call, is the real `mkdir` with its
# arguments unchanged.
mk_lax_mkdir() {
  local f="$1/.shims/mkdir"
  {
    printf '%s\n' "#!$bash_bin"
    printf '%s\n' 'point=""'
    printf '%s\n' 'path=""'
    printf '%s\n' 'for a in "$@"; do'
    printf '%s\n' '  case "$a" in'
    printf '%s\n' '    */trail-blazer/lock) point=mkdir-lock; path="$a" ;;'
    printf '%s\n' '    */trail-blazer/reclaim) point=mkdir; path="$a" ;;'
    printf '%s\n' '  esac'
    printf '%s\n' 'done'
    printf '%s\n' "if [ -z \"\$point\" ] || [ -e \"\$path\" ]; then exec \"$real_mkdir\" \"\$@\"; fi"
    printf '%s\n' 'case " ${LOCK_BARRIER_POINTS:-} " in'
    printf '%s\n' '  *" $point "*)'
    printf '%s\n' '    : > "$LOCK_BARRIER_DIR/arrived-$point-$LOCK_BARRIER_ID"'
    printf '%s\n' '    deadline=$((SECONDS+60))'
    printf '%s\n' '    while [ ! -e "$LOCK_BARRIER_DIR/go-$point-$LOCK_BARRIER_ID" ] && [ "$SECONDS" -lt "$deadline" ]; do'
    printf '%s\n' "      \"$real_sleep\" 1"
    printf '%s\n' '    done ;;'
    printf '%s\n' 'esac'
    printf '%s\n' "exec \"$real_mkdir\" -p \"\$@\""
  } > "$f"
  chmod +x "$f"
}

# mk_rival_rm DIR — writes DIR/.shims/rm, an `rm` that deletes its arguments one at a time, in
# order, and right after deleting .../trail-blazer/lock/run-id writes a second holder's full record
# (each file holding `rival-<name>`) into that directory.
mk_rival_rm() {
  local f="$1/.shims/rm"
  mkdir -p "$1/.shims"
  {
    printf '%s\n' "#!$bash_bin"
    printf '%s\n' 'flags=""'
    printf '%s\n' 'for a in "$@"; do'
    printf '%s\n' '  case "$a" in'
    printf '%s\n' '    -*) flags="$a" ;;'
    printf '%s\n' '    *)'
    printf '%s\n' "      \"$real_rm\" \$flags \"\$a\""
    printf '%s\n' '      case "$a" in'
    printf '%s\n' '        */trail-blazer/lock/run-id)'
    printf '%s\n' '          for n in run-id pid host started-at harness-version checkout-path; do'
    printf '%s\n' '            printf "%s" "rival-$n" > "${a%/run-id}/$n"'
    printf '%s\n' '          done ;;'
    printf '%s\n' '      esac ;;'
    printf '%s\n' '  esac'
    printf '%s\n' 'done'
  } > "$f"
  chmod +x "$f"
}

# start_contender DIR ID OWNER POINTS — backgrounds one `acquire --owner-pid OWNER` in DIR behind
# the shims, with LOCK_BARRIER_POINTS naming the barrier commands it stops at. `exec` makes the
# recorded $! the script's own pid. Sets $contender_pid. stdout/stderr go to DIR/.out-ID/.err-ID.
contender_pid=""
start_contender() {
  local dir="$1" id="$2" owner="$3" points="$4"
  ( cd "$dir" && exec env PATH="$dir/.shims:$PATH" HOME="$dir/home" XDG_CONFIG_HOME="$dir/xdgcfg" \
      CLAUDE_PID="$owner" TBF_OWNER_PID="" LOCK_BARRIER_DIR="$dir/.barrier" LOCK_BARRIER_ID="$id" \
      LOCK_BARRIER_POINTS="$points" \
      "$bash_bin" "$root/bin/harness-lock.sh" acquire --owner-pid "$owner" \
      > "$dir/.out-$id" 2> "$dir/.err-$id" ) &
  contender_pid=$!
}

# release_all_barriers DIR — lets every possible barrier through.
release_all_barriers() {
  local dir="$1" c i
  for c in mkdir mkdir-lock rm; do
    for i in a b; do
      : > "$dir/.barrier/go-$c-$i"
    done
  done
}

# await_file PATH SECS — polls in 1s slices against a $SECONDS deadline; 1 on timeout.
await_file() {
  local path="$1" deadline=$((SECONDS+$2))
  while [ ! -e "$path" ]; do
    [ "$SECONDS" -lt "$deadline" ] || return 1
    sleep 1
  done
  return 0
}

# await_exit PID SECS DIR — polls `kill -0` in 1s slices against a $SECONDS deadline, then reaps
# PID and leaves its exit status in $await_rc. On a timeout it fails the case, releases every
# barrier and terminates PID first.
await_rc=0
await_exit() {
  local pid="$1" deadline=$((SECONDS+$2)) dir="$3"
  while kill -0 "$pid" 2>/dev/null; do
    if [ "$SECONDS" -ge "$deadline" ]; then
      __ok=0; __why="${__why}contender pid $pid did not exit within $2s\n"
      release_all_barriers "$dir"
      kill -TERM "$pid" 2>/dev/null
      break
    fi
    sleep 1
  done
  wait "$pid" 2>/dev/null
  await_rc=$?
}

# load_capture DIR ID — loads one contender's captured streams into the lock_* globals, so the
# usual expect_* helpers can assert on it.
load_capture() {
  lock_stdout="$(cat "$1/.out-$2" 2>/dev/null)"
  lock_stderr="$(cat "$1/.err-$2" 2>/dev/null)"
  lock_out="$(cat "$1/.out-$2" "$1/.err-$2" 2>/dev/null)"
}

# race_cleanup DIR PA PB OA OB — every path out of a race case: release the barriers, terminate
# and reap any contender still running, then kill and reap the owners. A pid argument is "" once
# it has already been reaped, so a recycled pid is never signalled.
race_cleanup() {
  local dir="$1" p
  release_all_barriers "$dir"
  for p in "$2" "$3"; do
    if [ -n "$p" ]; then
      kill -TERM "$p" 2>/dev/null
      wait "$p" 2>/dev/null
    fi
  done
  for p in "$4" "$5"; do
    if [ -n "$p" ]; then
      kill "$p" 2>/dev/null
      wait "$p" 2>/dev/null
    fi
  done
}

# reclaim_race MODE — the shared body of the three reclaim-race cases and of
# reclaim-marker-lax-mkdir. MODE is serial, replaced, concurrent or lax (see each case); lax is the
# concurrent order behind mk_lax_mkdir's `mkdir`. A stale lock (dead holder, this host) is contended
# by A and B, each with its own live owner process; both are held at the reclaim-marker mkdir.
reclaim_race() {
  local mode="$1" dir host dead oa ob pa pb rca=0 rcb=0 ld rid f pts_a rd
  dir="$(mk_repo "reclaim-race-$mode")"
  ld="$(lockdir_of "$dir")"
  rd="$(reclaimdir_of "$dir")"
  host="$(uname -n)"
  dead="$(dead_pid)"
  write_lock "$dir" "run-old-$dead" "$dead" "$host" "2020-01-01T00:00:00Z" "0.0.0" "/nowhere"
  mk_barrier_shims "$dir"
  [ "$mode" = lax ] && mk_lax_mkdir "$dir"
  sleep 60 &
  oa=$!
  sleep 60 &
  ob=$!
  pts_a="mkdir"
  case "$mode" in concurrent|lax) pts_a="mkdir rm" ;; esac
  start_contender "$dir" a "$oa" "$pts_a"
  pa="$contender_pid"
  start_contender "$dir" b "$ob" mkdir
  pb="$contender_pid"
  local oa_pid="$oa"

  if ! await_file "$dir/.barrier/arrived-mkdir-a" 20 || ! await_file "$dir/.barrier/arrived-mkdir-b" 20; then
    __ok=0; __why="${__why}a contender never reached the reclaim-marker barrier\n"
    race_cleanup "$dir" "$pa" "$pb" "$oa" "$ob"
    return
  fi

  case "$mode" in
    serial|replaced)
      : > "$dir/.barrier/go-mkdir-a"
      await_exit "$pa" 20 "$dir"; rca=$await_rc; pa=""
      if [ "$mode" = replaced ]; then
        kill "$oa" 2>/dev/null
        wait "$oa" 2>/dev/null
        oa=""
      fi
      : > "$dir/.barrier/go-mkdir-b"
      await_exit "$pb" 20 "$dir"; rcb=$await_rc; pb=""
      ;;
    concurrent|lax)
      : > "$dir/.barrier/go-mkdir-a"
      if ! await_file "$dir/.barrier/arrived-rm-a" 20; then
        __ok=0; __why="${__why}contender a never reached the remove_lock barrier\n"
        race_cleanup "$dir" "$pa" "$pb" "$oa" "$ob"
        return
      fi
      : > "$dir/.barrier/go-mkdir-b"
      await_exit "$pb" 20 "$dir"; rcb=$await_rc; pb=""
      [ "$(cat "$rd/pid" 2>/dev/null)" = "$pa" ] \
        || { __ok=0; __why="${__why}marker not still held by contender a (pid $pa) after b's refusal: '$(cat "$rd/pid" 2>/dev/null)'\n"; }
      : > "$dir/.barrier/go-rm-a"
      await_exit "$pa" 20 "$dir"; rca=$await_rc; pa=""
      ;;
  esac
  race_cleanup "$dir" "$pa" "$pb" "$oa" "$ob"

  [ "$rca" -eq 0 ] || { __ok=0; __why="${__why}contender a rc: expected 0, got $rca\n"; }
  [ "$rcb" -eq 3 ] || { __ok=0; __why="${__why}contender b rc: expected 3, got $rcb\n"; }
  for f in run-id pid host started-at harness-version checkout-path; do
    [ -s "$ld/$f" ] || { __ok=0; __why="${__why}missing/empty record file: $f\n"; }
  done
  [ "$(cat "$ld/pid" 2>/dev/null)" = "$oa_pid" ] \
    || { __ok=0; __why="${__why}recorded pid: expected a's owner $oa_pid, got '$(cat "$ld/pid" 2>/dev/null)'\n"; }
  rid="$(cat "$ld/run-id" 2>/dev/null)"
  case "$rid" in
    *"-$oa_pid") : ;;
    *) __ok=0; __why="${__why}run-id does not end with -$oa_pid: '$rid'\n" ;;
  esac
  [ -e "$rd" ] && { __ok=0; __why="${__why}reclaim marker still present: $rd\n"; }
  load_capture "$dir" a
  expect_last_line_prefix "run-id=$rid"
  load_capture "$dir" b
  expect_absent_out "run-id="
  case "$mode" in
    concurrent|lax) expect_err "release --force" ;;
  esac
}

# race_record_is LOCKDIR OWNER — the six files are all there, the recorded pid is OWNER and the
# run-id ends with it.
race_record_is() {
  local ld="$1" owner="$2" f rid
  for f in run-id pid host started-at harness-version checkout-path; do
    [ -s "$ld/$f" ] || { __ok=0; __why="${__why}missing/empty record file: $f\n"; }
  done
  [ "$(cat "$ld/pid" 2>/dev/null)" = "$owner" ] \
    || { __ok=0; __why="${__why}recorded pid: expected $owner, got '$(cat "$ld/pid" 2>/dev/null)'\n"; }
  rid="$(cat "$ld/run-id" 2>/dev/null)"
  case "$rid" in
    *"-$owner") : ;;
    *) __ok=0; __why="${__why}run-id does not end with -$owner: '$rid'\n" ;;
  esac
}

# ---------------------------------------------------------------------------------------------
# The cases. Each is run by the plain-statement runner in run_lock() above (no `$(…)` command
# substitution around the script invocation itself — see the "RUNNER SHAPE" header note; case 19
# below pins that this is load-bearing, not just style). Each case's own comment records a
# measured mutation proof: the single-clause mutant actually applied to bin/harness-lock.sh (or,
# for case 19, to this file's own run_lock), the resulting `bash dev/lock-tests.sh` summary line,
# and the exact set of cases that failed — measured 2026-09-08 in this checkout, one mutant at a
# time: fresh `cp` backup immediately before the edit, `diff`/md5 confirming a byte-identical
# restore immediately after recording the result before moving to the next mutant. Several
# clauses are shared by more than one case, so a mutant can fail more than its own case; a mutant
# migrated into dev/mutants/lock-tests.json carries its measured failing set there, as an
# `expect_fail` list, instead of in prose.

# 1. acquire-fresh (control). Mutant: write_record — drop the `pid` file (delete
# `printf '%s' "$p" > "$lockdir/pid"`), so the recorded pid is never written to disk at all.
#
# Second mutant (#232 kickback 2 finding — the "run-id=<id> as the LAST line of stdout"
# acceptance criterion was only checked against the merged stdout+stderr capture, so a mutant
# moving the fresh-acquire echo to stderr survived): the fresh-acquire
# `echo "run-id=$(cat "$lockdir/run-id")"` -> `... >&2`. Fixed by pointing `expect_last_line_prefix`
# and `run_id_from_out` at $lock_stdout alone (both were reading the merged $lock_out before) and
# adding `expect_out "run-id="` / `expect_absent_err "run-id="` here.
case_acquire_fresh() {
  local dir; dir="$(mk_repo acquire-fresh)"
  run_lock "$dir" "$$" acquire
  expect_rc 0
  expect_last_line_prefix "run-id="
  expect_out "run-id="
  expect_absent_err "run-id="
  local ld; ld="$(lockdir_of "$dir")"
  [ -d "$ld" ] || { __ok=0; __why="${__why}lock dir missing: $ld\n"; }
  local f
  for f in run-id pid host started-at harness-version checkout-path; do
    [ -s "$ld/$f" ] || { __ok=0; __why="${__why}missing/empty file: $f\n"; }
  done
  local recorded_pid; recorded_pid="$(cat "$ld/pid" 2>/dev/null)"
  [ "$recorded_pid" = "$$" ] || { __ok=0; __why="${__why}pid: expected $$, got '$recorded_pid'\n"; }
  local rid; rid="$(cat "$ld/run-id" 2>/dev/null)"
  case "$rid" in
    *"-$$") : ;;
    *) __ok=0; __why="${__why}run-id does not end with -$$: '$rid'\n" ;;
  esac
}

# 2. acquire-twice-refused. A second acquire reaches the already-held branch (reclaim rule,
# refuse-foreign-host, refuse-live-pid, refuse-incomplete-record, refuse-unparseable-pid) only if
# create_exclusive refuses it, and either of its two steps does: the plain `mkdir` on the existing
# directory, or `set -C` on the existing run-id.
# mutant:809-create-always-succeeds — `mkdir -p` and no `set -C` in create_exclusive, so the second
#   acquire takes the held lock.
case_acquire_twice_refused() {
  local dir; dir="$(mk_repo acquire-twice-refused)"
  local ld; ld="$(lockdir_of "$dir")"
  run_lock "$dir" "$$" acquire
  expect_rc 0
  local first_runid; first_runid="$(cat "$ld/run-id" 2>/dev/null)"
  run_lock "$dir" "$$" acquire
  expect_rc 3
  expect "$first_runid"
  local now_runid; now_runid="$(cat "$ld/run-id" 2>/dev/null)"
  [ "$now_runid" = "$first_runid" ] || { __ok=0; __why="${__why}stored run-id changed\n"; }
}

# 3. reclaim-stale-same-host. Mutant: delete the `stale reclaim: run-id=…` audit-line echo in
# reclaim_stale. Fails exactly: THIS case (no other case asserts the audit line).
case_reclaim_stale_same_host() {
  local dir; dir="$(mk_repo reclaim-stale-same-host)"
  local dead host
  dead="$(dead_pid)"
  host="$(uname -n)"
  write_lock "$dir" "run-old-$dead" "$dead" "$host" "2020-01-01T00:00:00Z" "0.0.0" "/nowhere"
  run_lock "$dir" "$$" acquire
  expect_rc 0
  expect_count "stale reclaim:" 1
  expect "run-old-$dead"
  expect "pid=$dead"
  local last; last="$(printf '%s\n' "$lock_out" | grep -v '^$' | tail -1)"
  case "$last" in
    "run-id=run-old-$dead") __ok=0; __why="${__why}run-id did not change on reclaim\n" ;;
    run-id=*) : ;;
    *) __ok=0; __why="${__why}last line not run-id=...: '$last'\n" ;;
  esac
}

# 4. refuse-foreign-host — pins the host conjunct. Mutant: `if [ "$held_host" != "$this_host" ]`
# -> `if false`. Fails exactly: THIS case.
case_refuse_foreign_host() {
  local dir; dir="$(mk_repo refuse-foreign-host)"
  local dead; dead="$(dead_pid)"
  write_lock "$dir" "run-foreign" "$dead" "other.invalid" "2020-01-01T00:00:00Z" "0.0.0" "/nowhere"
  run_lock "$dir" "$$" acquire
  expect_rc 3
  expect "run-foreign"
  local ld rid; ld="$(lockdir_of "$dir")"; rid="$(cat "$ld/run-id" 2>/dev/null)"
  [ "$rid" = "run-foreign" ] || { __ok=0; __why="${__why}lock was touched: run-id now '$rid'\n"; }
}

# 5. refuse-live-pid-same-host — pins the liveness conjunct. Mutant: pid_alive() body replaced
# with `return 1` unconditionally (never alive). Fails this case and the others that depend on a
# live-pid refusal.
case_refuse_live_pid_same_host() {
  local dir; dir="$(mk_repo refuse-live-pid-same-host)"
  local host; host="$(uname -n)"
  write_lock "$dir" "run-live" "$$" "$host" "2020-01-01T00:00:00Z" "0.0.0" "/nowhere"
  run_lock "$dir" "$$" acquire
  expect_rc 3
  expect "run-live"
}

# 6. refuse-incomplete-record — pins the empty-pid detection. The standalone
# `[ -n "$held_pid" ] || bad_record=true` check and the case statement's own `''` alternative are
# redundant with each other (either alone still catches an empty pid file), so isolating this
# case requires disabling both together: delete the standalone check line AND drop the `''|`
# alternative from `case "$held_pid" in ''|*[!0-9]*) …`. Fails exactly: THIS case.
case_refuse_incomplete_record() {
  local dir; dir="$(mk_repo refuse-incomplete-record)"
  write_lock "$dir" "run-incomplete" OMIT "$(uname -n)" "2020-01-01T00:00:00Z" "0.0.0" "/nowhere"
  run_lock "$dir" "$$" acquire
  expect_rc 3
  expect "release --force"
  local ld rid; ld="$(lockdir_of "$dir")"; rid="$(cat "$ld/run-id" 2>/dev/null)"
  [ "$rid" = "run-incomplete" ] || { __ok=0; __why="${__why}lock was touched\n"; }
}

# 7. refuse-unparseable-pid — pins the *[!0-9]* arm. Mutant: delete
# `case "$held_pid" in ''|*[!0-9]*) bad_record=true ;; esac` entirely (the standalone
# `[ -n "$held_pid" ]`/`[ -n "$held_host" ]` checks stay, so this isolates the non-digits arm from
# case 6's empty-pid guard). Fails exactly: THIS case.
case_refuse_unparseable_pid() {
  local dir; dir="$(mk_repo refuse-unparseable-pid)"
  write_lock "$dir" "run-unparseable" "not-a-pid" "$(uname -n)" "2020-01-01T00:00:00Z" "0.0.0" "/nowhere"
  run_lock "$dir" "$$" acquire
  expect_rc 3
  expect "release --force"
  local ld rid; ld="$(lockdir_of "$dir")"; rid="$(cat "$ld/run-id" 2>/dev/null)"
  [ "$rid" = "run-unparseable" ] || { __ok=0; __why="${__why}lock was touched\n"; }
}

# 8. release-own-run-id. Mutant: remove_lock — drop the `rmdir "$lockdir"` call (and its warning
# branch), so the lock dir's six files are removed but the now-empty directory itself is left
# behind. A reclaim's own take_lock after remove_lock then loses to the leftover empty dir (its
# `mkdir` fails), so every case that reclaims fails too, alongside this case and release-force.
case_release_own_run_id() {
  local dir; dir="$(mk_repo release-own-run-id)"
  run_lock "$dir" "$$" acquire
  expect_rc 0
  local rid; rid="$(run_id_from_out)"
  run_lock "$dir" "$$" release "$rid"
  expect_rc 0
  [ -d "$(lockdir_of "$dir")" ] && { __ok=0; __why="${__why}lock dir still present\n"; }
}

# 9. release-wrong-run-id. Mutant: cmd_release's `if [ "$stored" = "$arg" ]; then` -> `if true;
# then` (mismatch is never detected). Fails exactly: THIS case.
case_release_wrong_run_id() {
  local dir; dir="$(mk_repo release-wrong-run-id)"
  run_lock "$dir" "$$" acquire
  expect_rc 0
  local rid; rid="$(run_id_from_out)"
  run_lock "$dir" "$$" release "not-the-real-id"
  expect_rc 3
  expect "$rid"
  local ld now; ld="$(lockdir_of "$dir")"
  [ -d "$ld" ] || { __ok=0; __why="${__why}lock dir missing after mismatch\n"; }
  now="$(cat "$ld/run-id" 2>/dev/null)"
  [ "$now" = "$rid" ] || { __ok=0; __why="${__why}run-id changed on mismatch\n"; }
}

# 10. release-force. Same mutant as case 8 (remove_lock's `rmdir` dropped).
case_release_force() {
  local dir; dir="$(mk_repo release-force)"
  run_lock "$dir" "$$" acquire
  expect_rc 0
  local rid; rid="$(run_id_from_out)"
  run_lock "$dir" "$$" release --force
  expect_rc 0
  expect "$rid"
  [ -d "$(lockdir_of "$dir")" ] && { __ok=0; __why="${__why}lock dir still present after --force\n"; }
}

# 11. release-no-lock. Mutant: cmd_release — delete the `if [ ! -d "$lockdir" ]; then echo
# "released=none"; exit 0; fi` shortcut entirely. Fails exactly: THIS case.
case_release_no_lock() {
  local dir; dir="$(mk_repo release-no-lock)"
  run_lock "$dir" "$$" release some-run-id
  expect_rc 0
  expect "released=none"
}

# 12. release-missing-argument — usage on stderr, not stdout (#232 kickback 1 finding 2: the
# runner now captures the two streams separately, so this and case 16 can pin which stream). Mutant:
# cmd_release's own `usage >&2` call site -> `usage` (case 16's dispatch call site is untouched).
# Fails exactly: THIS case.
case_release_missing_argument() {
  local dir; dir="$(mk_repo release-missing-argument)"
  run_lock "$dir" "$$" release
  expect_rc 2
  expect_err "usage"
  expect_absent_out "usage"
}

# 13. worktree-shares-lock. Mutant: --git-common-dir -> --git-dir. Fails exactly: THIS case.
case_worktree_shares_lock() {
  local dir; dir="$(mk_repo worktree-shares-lock)"
  local wt="$tmpbase/worktree-shares-lock-wt"
  ( cd "$dir" && git worktree add -q -b wt-branch "$wt" ) >/dev/null 2>&1
  mkdir -p "$wt/home" "$wt/xdgcfg"
  run_lock "$dir" "$$" acquire
  expect_rc 0
  run_lock "$wt" "$$" acquire
  expect_rc 3
  expect "$dir"
}

# 14. status-free-and-held — the safety pin that no case can touch this repo's own .git. Mutant:
# cmd_status — delete the free-branch's `echo "lock-path=$lockdir"` line. Fails exactly: THIS
# case.
case_status_free_and_held() {
  local dir; dir="$(mk_repo status-free-and-held)"
  run_lock "$dir" "$$" status
  expect_rc 0
  expect "state=free"
  expect "lock-path=$(lockdir_of "$dir")"
  case "$lock_out" in
    *"$root/.git"*) __ok=0; __why="${__why}status leaked this repo's own .git path\n" ;;
  esac
  run_lock "$dir" "$$" acquire
  expect_rc 0
  local rid; rid="$(run_id_from_out)"
  run_lock "$dir" "$$" status
  expect_rc 0
  expect "state=held"
  expect "$rid"
}

# 15. help-exit-0. Mutant: usage()'s heredoc — delete the "Recorded pid precedence: `--owner-pid
# <pid>` > `TBF_OWNER_PID` > `${CLAUDE_PID:-$PPID}` …" paragraph (the only place `CLAUDE_PID` or
# `--owner-pid` appears in the help text). Fails exactly: THIS case.
case_help_exit_0() {
  local dir; dir="$(mk_repo help-exit-0)"
  run_lock "$dir" "$$" --help
  expect_rc 0
  expect "acquire"
  expect "release"
  expect "status"
  expect "CLAUDE_PID"
  expect "--owner-pid"
  expect "TBF_OWNER_PID"
  expect "journal"
  expect "stop-unknown"
}

# 16. unknown-subcommand — usage on stderr, not stdout (see case 12's note on the runner's split
# streams). Mutant: the dispatch's own `usage >&2` call site -> `usage` (`*) usage >&2; exit 2
# ;;`; case 12's cmd_release call site is untouched). Fails exactly: THIS case.
case_unknown_subcommand() {
  local dir; dir="$(mk_repo unknown-subcommand)"
  run_lock "$dir" "$$" frobnicate
  expect_rc 2
  expect_err "usage"
  expect_absent_out "usage"
  [ -e "$dir/.git/trail-blazer" ] && { __ok=0; __why="${__why}lock dir created despite unknown subcommand\n"; }
}

# 17. not-a-git-repo — the exit-2 message names the cause, on stderr. Mutant: blank the "not
# inside a git repository (git rev-parse --git-common-dir failed)" message text down to
# "harness-lock.sh: error". Fails exactly: THIS case.
case_not_a_git_repo() {
  local dir="$tmpbase/not-a-git-repo"
  mkdir -p "$dir/home" "$dir/xdgcfg"
  local orig; orig="$(pwd)"
  cd "$dir" || { __ok=0; __why="${__why}cd failed\n"; return; }
  GIT_CEILING_DIRECTORIES="$tmpbase" HOME="$dir/home" XDG_CONFIG_HOME="$dir/xdgcfg" CLAUDE_PID="$$" \
    "$bash_bin" "$root/bin/harness-lock.sh" acquire > "$dir/.lock-out" 2> "$dir/.lock-err"
  lock_rc=$?
  cd "$orig" || true
  lock_stdout="$(cat "$dir/.lock-out" 2>/dev/null)"
  lock_stderr="$(cat "$dir/.lock-err" 2>/dev/null)"
  lock_out="$(cat "$dir/.lock-out" "$dir/.lock-err" 2>/dev/null)"
  expect_rc 2
  expect_err "not inside a git repository"
  [ -e "$dir/.git" ] && { __ok=0; __why="${__why}.git unexpectedly created\n"; }
  [ -e "$dir/trail-blazer" ] && { __ok=0; __why="${__why}trail-blazer dir unexpectedly created\n"; }
}

# 18. harness-version-recorded. Mutant: `[ -n "$v" ] && [ "$v" != "null" ] && version="$v"` ->
# `false && version="$v"`, so `version` stays "unknown" regardless of plugin.json (whose real
# version, 2.6.1, is neither empty nor "unknown"). Fails exactly: THIS case.
case_harness_version_recorded() {
  local dir; dir="$(mk_repo harness-version-recorded)"
  run_lock "$dir" "$$" acquire
  expect_rc 0
  local want got
  want="$(jq -r '.version // "unknown"' "$root/.claude-plugin/plugin.json" 2>/dev/null)"
  [ -n "$want" ] || want="unknown"
  got="$(cat "$(lockdir_of "$dir")/harness-version" 2>/dev/null)"
  [ "$got" = "$want" ] || { __ok=0; __why="${__why}harness-version: expected '$want', got '$got'\n"; }
}

# 19. fallback-ppid-when-unset — pins step 9's no-command-substitution rule; the one case that
# depends on the runner invoking the script directly. Mutant applied to THIS FILE's own run_lock
# (not bin/harness-lock.sh): the UNSET branch's invocation rewrapped in a `$(…)` command
# substitution instead of a plain redirected statement — the exact thing the "RUNNER SHAPE"
# header note says must not happen, since a forked subshell's real OS pid differs from this
# file's own top-level $$, which resolved_pid()'s $PPID fallback then records instead of $$.
# Fails exactly: THIS case.
case_fallback_ppid_when_unset() {
  local dir; dir="$(mk_repo fallback-ppid-when-unset)"
  run_lock "$dir" UNSET acquire
  expect_rc 0
  expect_absent_err "note="
  local got; got="$(cat "$(lockdir_of "$dir")/pid" 2>/dev/null)"
  [ "$got" = "$$" ] || { __ok=0; __why="${__why}pid: expected \$\$ ($$), got '$got'\n"; }
}

# 20. fallback-ppid-when-garbage — pins the read AND write arms of the digits-only guard on the
# CLAUDE_PID value itself (cases 6/7 pin the same guard on the STORED record's pid instead). The
# `note=` line is on stderr (resolved_pid's non-digits arm), asserted there. Mutant: resolved_pid's
# `*[!0-9]*)` case-arm pattern changed to `*ZZZNEVERMATCHZZZ*)` so it never matches (falls through
# to the catch-all `*)` arm, which prints the garbage value as-is instead of falling back to
# $PPID). Fails exactly: THIS case.
case_fallback_ppid_when_garbage() {
  local dir; dir="$(mk_repo fallback-ppid-when-garbage)"
  run_lock "$dir" "not-a-pid" acquire
  expect_rc 0
  expect_count_err "note=" 1
  expect_err "not-a-pid"
  local got; got="$(cat "$(lockdir_of "$dir")/pid" 2>/dev/null)"
  [ "$got" = "$$" ] || { __ok=0; __why="${__why}pid: expected \$\$ ($$), got '$got'\n"; }
}

# 21. empty-needle-guard (#262-1) — exercises every guarded helper in this file (expect,
# expect_absent, expect_out, expect_err, expect_absent_out, expect_absent_err, expect_count,
# expect_count_err, expect_last_line_prefix) with an empty needle, and asserts the guard fired for
# each: sets $lock_out/$lock_stdout/$lock_stderr to fixed non-empty values first (so a
# non-guarded regression couldn't pass vacuously against empty captured output), calls all nine
# with "", then checks the ACCUMULATED __ok/__why saved off before this case's own __ok/__why are
# reset by the runner loop. Mutant: delete `needle_required expect_last_line_prefix "$1"
# || return 0` from expect_last_line_prefix only — fails exactly: empty-needle-guard (saved_why no
# longer names "expect_last_line_prefix:").
case_empty_needle_guard() {
  local saved_ok saved_why
  lock_out="fixture output for the empty-needle guard (#262)"
  lock_stdout="fixture stdout for the empty-needle guard (#262)"
  lock_stderr="fixture stderr for the empty-needle guard (#262)"
  __ok=1; __why=""
  expect ""
  expect_absent ""
  expect_out ""
  expect_err ""
  expect_absent_out ""
  expect_absent_err ""
  expect_count "" 0
  expect_count_err "" 0
  expect_last_line_prefix ""
  saved_ok="$__ok"
  saved_why="$__why"
  __ok=1; __why=""
  if [ "$saved_ok" -ne 0 ]; then
    __ok=0; __why="${__why}empty-needle guard never fired (saved_ok=$saved_ok)\n"
  fi
  local helper
  for helper in expect expect_absent expect_out expect_err expect_absent_out expect_absent_err \
                expect_count expect_count_err expect_last_line_prefix; do
    case "$saved_why" in
      *"$helper: empty needle"*) : ;;
      *) __ok=0; __why="${__why}$helper's empty-needle guard did not name itself: '$saved_why'\n" ;;
    esac
  done
}

# 22. owner-pid-flag (#408) — --owner-pid outranks CLAUDE_PID: CLAUDE_PID is set to a dead pid
# (which would be recorded if the flag weren't honored), --owner-pid $$ is live. Expect rc 0,
# recorded pid == $$, run-id ending -$$.
# mutant:408-lock-flag-ignored — bypasses the --owner-pid resolution branch in
#   bin/harness-lock.sh's cmd_acquire, falling through to TBF_OWNER_PID/CLAUDE_PID instead.
case_owner_pid_flag() {
  local dir; dir="$(mk_repo owner-pid-flag)"
  local dead; dead="$(dead_pid)"
  run_lock "$dir" "$dead" acquire --owner-pid "$$"
  expect_rc 0
  local got; got="$(cat "$(lockdir_of "$dir")/pid" 2>/dev/null)"
  [ "$got" = "$$" ] || { __ok=0; __why="${__why}pid: expected \$\$ ($$), got '$got'\n"; }
  local rid; rid="$(run_id_from_out)"
  case "$rid" in
    *"-$$") : ;;
    *) __ok=0; __why="${__why}run-id does not end with -$$: '$rid'\n" ;;
  esac
}

# 23. owner-pid-env (#408) — TBF_OWNER_PID outranks CLAUDE_PID with no --owner-pid flag given:
# same dead-CLAUDE_PID setup as owner-pid-flag. Expect rc 0, recorded pid == $$.
# mutant:408-lock-env-ignored — bypasses the TBF_OWNER_PID resolution branch in
#   bin/harness-lock.sh's cmd_acquire, falling through to CLAUDE_PID instead.
case_owner_pid_env() {
  local dir; dir="$(mk_repo owner-pid-env)"
  local dead; dead="$(dead_pid)"
  lock_tbf_owner="$$"
  run_lock "$dir" "$dead" acquire
  expect_rc 0
  local got; got="$(cat "$(lockdir_of "$dir")/pid" 2>/dev/null)"
  [ "$got" = "$$" ] || { __ok=0; __why="${__why}pid: expected \$\$ ($$), got '$got'\n"; }
}

# 24. owner-pid-flag-beats-env (#408) — pins the flag-over-env precedence directly: TBF_OWNER_PID
# names a LIVE background sleep (never $$), and --owner-pid $$ must still win. Expect pid == $$;
# the background sleep is killed and reaped afterward.
case_owner_pid_flag_beats_env() {
  local dir; dir="$(mk_repo owner-pid-flag-beats-env)"
  sleep 30 &
  local live=$!
  lock_tbf_owner="$live"
  run_lock "$dir" "$$" acquire --owner-pid "$$"
  expect_rc 0
  local got; got="$(cat "$(lockdir_of "$dir")/pid" 2>/dev/null)"
  [ "$got" = "$$" ] || { __ok=0; __why="${__why}pid: expected \$\$ ($$), got '$got'\n"; }
  kill "$live" 2>/dev/null
  wait "$live" 2>/dev/null
}

# 25. owner-pid-nondigits (#408) — a non-digits --owner-pid value, and a bare --owner-pid with no
# following value: both rc 2, no lock directory created; the first names the bad value on
# stderr, the second prints usage.
# mutant:408-lock-owner-digits — neutralises the digits-only case-arm on the --owner-pid value in
#   bin/harness-lock.sh's cmd_acquire, so a non-digits value is accepted instead of refused.
case_owner_pid_nondigits() {
  local dir; dir="$(mk_repo owner-pid-nondigits)"
  run_lock "$dir" "$$" acquire --owner-pid abc
  expect_rc 2
  expect_err "abc"
  [ -e "$dir/.git/trail-blazer" ] && { __ok=0; __why="${__why}lock dir created for a non-digits --owner-pid value\n"; }
  run_lock "$dir" "$$" acquire --owner-pid
  expect_rc 2
  expect_err "usage"
  [ -e "$dir/.git/trail-blazer" ] && { __ok=0; __why="${__why}lock dir created for a bare --owner-pid with no value\n"; }
}

# 26. owner-pid-env-nondigits (#408) — TBF_OWNER_PID=abc: rc 2, no lock directory created. Same
# digits-only guard as owner-pid-nondigits, applied to the env var instead of the flag.
case_owner_pid_env_nondigits() {
  local dir; dir="$(mk_repo owner-pid-env-nondigits)"
  lock_tbf_owner="abc"
  run_lock "$dir" "$$" acquire
  expect_rc 2
  expect_err "abc"
  [ -e "$dir/.git/trail-blazer" ] && { __ok=0; __why="${__why}lock dir created for a non-digits TBF_OWNER_PID\n"; }
}

# 27. owner-daemon-refused (#408) — a background process whose own command line contains
# "app-server" (a Codex managed app-server daemon's own tell): --owner-pid names it. Expect rc 2,
# stderr naming `codex --no-daemon`, and no lock directory created. The trailing `:` after
# `sleep 30` stops bash from exec-optimising the sleep into its own argv slot, so the extra
# "tbf-fake-app-server" argv element (itself containing "app-server" as a substring) stays visible
# to `ps -o command=`.
# mutant:408-lock-daemon-check — neutralises the "app-server" case-arm match in
#   bin/harness-lock.sh's cmd_acquire, so a daemon owner is never refused.
case_owner_daemon_refused() {
  local dir; dir="$(mk_repo owner-daemon-refused)"
  "$bash_bin" -c 'sleep 30; :' tbf-fake-app-server &
  local fake=$!
  run_lock "$dir" "$$" acquire --owner-pid "$fake"
  expect_rc 2
  expect_err "codex --no-daemon"
  [ -e "$dir/.git/trail-blazer" ] && { __ok=0; __why="${__why}lock dir created for a daemon owner\n"; }
  kill "$fake" 2>/dev/null
  wait "$fake" 2>/dev/null
}

# 28. owner-unknown-flag (#408) — an unrecognised acquire flag: rc 2, usage on stderr, no lock
# directory created.
case_owner_unknown_flag() {
  local dir; dir="$(mk_repo owner-unknown-flag)"
  run_lock "$dir" "$$" acquire --bogus
  expect_rc 2
  expect_err "usage"
  [ -e "$dir/.git/trail-blazer" ] && { __ok=0; __why="${__why}lock dir created for an unknown flag\n"; }
}

# 29. reclaim-race-serial (#482) — the issue's acceptance scenario. Two contenders, each with its
# own live owner, both judged the same stale holder stale (both are stopped at the marker mkdir,
# which comes after the stale check). A is released and runs to completion, then B. A must win
# (rc 0, the record names A's owner) and B must refuse (rc 3, no `run-id=` on its stdout) instead
# of deleting A's live record; no marker remains.
# mutant:482-lock-reread-skipped — neutralises both the record re-read comparison and the liveness
#   re-check in reclaim_stale, so B deletes A's live record and takes the lock itself.
# mutant:482-lock-marker-leaked — drops the remove_reclaim call after reclaim_stale in
#   cmd_acquire, so a finished reclaim leaves the marker behind (the marker-absent assertion).
case_reclaim_race_serial() {
  reclaim_race serial
}

# 30. reclaim-race-replaced (#482) — as reclaim-race-serial, but A's owner is killed and reaped
# before B is released, so under the marker B finds a dead pid in a record that is no longer the
# one it judged stale: only the run-id/pid re-read stops it (the liveness re-check alone would
# let B through).
# mutant:482-lock-ident-unchecked — neutralises only the record re-read comparison in
#   reclaim_stale; with A's owner dead, B then reclaims A's record.
case_reclaim_race_replaced() {
  reclaim_race replaced
}

# 31. reclaim-race-concurrent (#482) — A holds the marker, paused at remove_lock's rm; B is
# released meanwhile. B must refuse at once (rc 3, stderr names `release --force`) without
# touching the marker or the lock; A then finishes (rc 0) and its record stands.
# mutant:482-lock-arbiter-bypassed — replaces the marker's create_exclusive with `mkdir -p` and a
#   plain write of pid, both of which succeed on an existing marker, so B enters the critical
#   section beside A.
case_reclaim_race_concurrent() {
  reclaim_race concurrent
}

# 32. reclaim-marker-dead (#482) — a stale lock plus a reclaim marker whose pid is dead (an
# acquire killed mid-reclaim): acquire refuses (rc 3, names `release --force`) and changes
# neither; status reports the marker; `release --force` clears lock and marker and prints what it
# cleared; the next acquire succeeds. A marker with no lock directory is cleared by
# `release --force` too.
# mutant:482-lock-force-keeps-marker — drops the marker's remove_reclaim call from cmd_release's
#   --force branch, so `release --force` reports the marker cleared but leaves it behind.
case_reclaim_marker_dead() {
  local dir; dir="$(mk_repo reclaim-marker-dead)"
  local dead dead2 host ld rd
  dead="$(dead_pid)"
  dead2="$(dead_pid)"
  host="$(uname -n)"
  ld="$(lockdir_of "$dir")"
  rd="$(reclaimdir_of "$dir")"
  write_lock "$dir" "run-old-$dead" "$dead" "$host" "2020-01-01T00:00:00Z" "0.0.0" "/nowhere"
  mkdir -p "$rd"
  printf '%s' "$dead2" > "$rd/pid"

  run_lock "$dir" "$$" acquire
  expect_rc 3
  expect_err "release --force"
  expect_err "reclaim"
  expect_absent_out "run-id=run-"
  [ "$(cat "$ld/run-id" 2>/dev/null)" = "run-old-$dead" ] || { __ok=0; __why="${__why}lock run-id changed\n"; }
  [ "$(cat "$rd/pid" 2>/dev/null)" = "$dead2" ] || { __ok=0; __why="${__why}marker pid changed\n"; }

  run_lock "$dir" "$$" status
  expect_rc 0
  expect_out "reclaim=held"
  expect_out "reclaim-pid=$dead2"

  run_lock "$dir" "$$" release --force
  expect_rc 0
  expect_out "reclaim=cleared"
  expect_out "reclaim-pid=$dead2"
  [ -d "$ld" ] && { __ok=0; __why="${__why}lock dir still present after --force\n"; }
  [ -d "$rd" ] && { __ok=0; __why="${__why}marker still present after --force\n"; }

  run_lock "$dir" "$$" status
  expect_rc 0
  expect_absent "reclaim="

  run_lock "$dir" "$$" acquire
  expect_rc 0
  expect_out "run-id="

  # A marker with no lock directory at all.
  run_lock "$dir" "$$" release --force
  expect_rc 0
  mkdir -p "$rd"
  printf '%s' "$dead2" > "$rd/pid"
  run_lock "$dir" "$$" release --force
  expect_rc 0
  expect_out "reclaim=cleared"
  expect_out "released=none"
  [ -d "$rd" ] && { __ok=0; __why="${__why}marker-only fixture: marker still present after --force\n"; }
}

# 32b. acquire-race-lax-mkdir (#809) — no lock, two contenders, and a `mkdir` that tells both they
# made the lock directory. A runs to completion, then B: B must refuse (rc 3, no `run-id=` on its
# stdout), leave A's record and write no journal file.
# mutant:809-create-not-exclusive — drops `set -C` from create_exclusive, so the second create
#   overwrites the first and both contenders take what the lax `mkdir` offered them.
case_acquire_race_lax_mkdir() {
  local dir oa ob pa pb rca=0 rcb=0 ld rid
  dir="$(mk_repo acquire-race-lax-mkdir)"
  ld="$(lockdir_of "$dir")"
  mk_barrier_shims "$dir"
  mk_lax_mkdir "$dir"
  sleep 60 &
  oa=$!
  sleep 60 &
  ob=$!
  start_contender "$dir" a "$oa" mkdir-lock
  pa="$contender_pid"
  start_contender "$dir" b "$ob" mkdir-lock
  pb="$contender_pid"

  if ! await_file "$dir/.barrier/arrived-mkdir-lock-a" 20 || ! await_file "$dir/.barrier/arrived-mkdir-lock-b" 20; then
    __ok=0; __why="${__why}a contender never reached the lock mkdir barrier\n"
    race_cleanup "$dir" "$pa" "$pb" "$oa" "$ob"
    return
  fi
  : > "$dir/.barrier/go-mkdir-lock-a"
  await_exit "$pa" 20 "$dir"; rca=$await_rc; pa=""
  : > "$dir/.barrier/go-mkdir-lock-b"
  await_exit "$pb" 20 "$dir"; rcb=$await_rc; pb=""
  race_cleanup "$dir" "$pa" "$pb" "$oa" "$ob"

  [ "$rca" -eq 0 ] || { __ok=0; __why="${__why}contender a rc: expected 0, got $rca\n"; }
  [ "$rcb" -eq 3 ] || { __ok=0; __why="${__why}contender b rc: expected 3, got $rcb\n"; }
  race_record_is "$ld" "$oa"
  rid="$(cat "$ld/run-id" 2>/dev/null)"
  [ "$(ls "$(journal_dir_of "$dir")" 2>/dev/null)" = "$rid.jsonl" ] \
    || { __ok=0; __why="${__why}journal files: expected only $rid.jsonl, got '$(ls "$(journal_dir_of "$dir")" 2>/dev/null)'\n"; }
  load_capture "$dir" a
  expect_last_line_prefix "run-id=$rid"
  load_capture "$dir" b
  expect_absent_out "run-id="
}

# 32c. reclaim-marker-lax-mkdir (#809) — reclaim-race-concurrent's order with a `mkdir` that tells
# both contenders they made reclaim/. B must refuse while A is paused inside remove_lock, with the
# marker still naming A; A then finishes and its record stands.
case_reclaim_marker_lax_mkdir() {
  reclaim_race lax
}

# 32d. reclaim-lock-lax-mkdir (#809) — A reclaims a stale lock and is held at its own re-create of
# it, after the stale directory is gone; a fresh acquirer B then takes the free lock and finishes;
# A's `mkdir` is then told it succeeded too. A must refuse as having lost the race, leave B's record
# and remove its marker. A's stdout carries the stale-reclaim audit line, which quotes a run-id, so
# only a line starting `run-id=` counts against it.
# mutant:809-reclaim-lock-mkdir-only — the reclaimer's re-create goes back to a bare `mkdir` and a
#   plain write of run-id, so A overwrites B's record.
case_reclaim_lock_lax_mkdir() {
  local dir host dead oa ob pa pb rca=0 rcb=0 ld rd rid
  dir="$(mk_repo reclaim-lock-lax-mkdir)"
  ld="$(lockdir_of "$dir")"
  rd="$(reclaimdir_of "$dir")"
  host="$(uname -n)"
  dead="$(dead_pid)"
  write_lock "$dir" "run-old-$dead" "$dead" "$host" "2020-01-01T00:00:00Z" "0.0.0" "/nowhere"
  mk_barrier_shims "$dir"
  mk_lax_mkdir "$dir"
  sleep 60 &
  oa=$!
  sleep 60 &
  ob=$!
  start_contender "$dir" a "$oa" mkdir-lock
  pa="$contender_pid"
  if ! await_file "$dir/.barrier/arrived-mkdir-lock-a" 20; then
    __ok=0; __why="${__why}the reclaimer never reached the lock mkdir barrier\n"
    race_cleanup "$dir" "$pa" "" "$oa" "$ob"
    return
  fi
  [ -e "$ld" ] && { __ok=0; __why="${__why}stale lock still there at the reclaimer's re-create\n"; }
  start_contender "$dir" b "$ob" mkdir-lock
  pb="$contender_pid"
  if ! await_file "$dir/.barrier/arrived-mkdir-lock-b" 20; then
    __ok=0; __why="${__why}the fresh acquirer never reached the lock mkdir barrier\n"
    race_cleanup "$dir" "$pa" "$pb" "$oa" "$ob"
    return
  fi
  : > "$dir/.barrier/go-mkdir-lock-b"
  await_exit "$pb" 20 "$dir"; rcb=$await_rc; pb=""
  : > "$dir/.barrier/go-mkdir-lock-a"
  await_exit "$pa" 20 "$dir"; rca=$await_rc; pa=""
  race_cleanup "$dir" "$pa" "$pb" "$oa" "$ob"

  [ "$rcb" -eq 0 ] || { __ok=0; __why="${__why}fresh acquirer rc: expected 0, got $rcb\n"; }
  [ "$rca" -eq 3 ] || { __ok=0; __why="${__why}reclaimer rc: expected 3, got $rca\n"; }
  race_record_is "$ld" "$ob"
  rid="$(cat "$ld/run-id" 2>/dev/null)"
  [ -e "$rd" ] && { __ok=0; __why="${__why}reclaim marker still present: $rd\n"; }
  load_capture "$dir" b
  expect_last_line_prefix "run-id=$rid"
  load_capture "$dir" a
  expect_err "lost the race"
  case $'\n'"$lock_stdout" in
    *$'\n'"run-id="*) __ok=0; __why="${__why}the reclaimer printed a run-id= line\n" ;;
  esac
}

# 32e. release-race-lax-mkdir (#809) — a second holder's record appears the moment `release` removes
# run-id (mk_rival_rm): all six of its files must survive the rest of that release.
# mutant:809-run-id-removed-first — remove_lock removes run-id first again, so the rm that follows
#   takes the new holder's other files.
case_release_race_lax_mkdir() {
  local dir ld rid f orig
  dir="$(mk_repo release-race-lax-mkdir)"
  ld="$(lockdir_of "$dir")"
  run_lock "$dir" "$$" acquire
  expect_rc 0
  rid="$(run_id_from_out)"
  mk_rival_rm "$dir"
  orig="$(pwd)"
  cd "$dir" || { __ok=0; __why="${__why}cd failed\n"; return; }
  PATH="$dir/.shims:$PATH" HOME="$dir/home" XDG_CONFIG_HOME="$dir/xdgcfg" CLAUDE_PID="$$" \
    TBF_OWNER_PID="" "$bash_bin" "$root/bin/harness-lock.sh" release "$rid" \
    > "$dir/.lock-out" 2> "$dir/.lock-err"
  lock_rc=$?
  cd "$orig" || true
  lock_stdout="$(cat "$dir/.lock-out" 2>/dev/null)"
  lock_stderr="$(cat "$dir/.lock-err" 2>/dev/null)"
  lock_out="$(cat "$dir/.lock-out" "$dir/.lock-err" 2>/dev/null)"
  expect_rc 0
  for f in run-id pid host started-at harness-version checkout-path; do
    [ "$(cat "$ld/$f" 2>/dev/null)" = "rival-$f" ] \
      || { __ok=0; __why="${__why}new holder's file lost: $f\n"; }
  done
}

# 32f. refuse-empty-lock-dir (#809) — an existing, empty lock/ counts as held: rc 3, reported as an
# unreadable record (what a contender also reads while a winner is still writing its own), naming
# `release --force`, and nothing is written into it. The exclusive create of run-id would succeed
# there, so it is the plain `mkdir` that this pins.
# mutant:809-mkdir-existing-accepted — `mkdir` becomes `mkdir -p` in create_exclusive, so an empty
#   lock/ is taken.
case_refuse_empty_lock_dir() {
  local dir ld
  dir="$(mk_repo refuse-empty-lock-dir)"
  ld="$(lockdir_of "$dir")"
  mkdir -p "$ld"
  run_lock "$dir" "$$" acquire
  expect_rc 3
  expect_err "unreadable record"
  expect_err "release --force"
  expect_absent_out "run-id="
  [ -d "$ld" ] || { __ok=0; __why="${__why}lock dir gone\n"; }
  [ -z "$(ls -A "$ld" 2>/dev/null)" ] || { __ok=0; __why="${__why}lock dir no longer empty: '$(ls -A "$ld")'\n"; }
}


# ---------------------------------------------------------------------------------------------
# RUN JOURNAL (#251). Records are JSONL under <git-common-dir>/trail-blazer/journal/<run-id>.jsonl;
# every fixture asserts them with jq. Run ids the script did not mint use the run-id shape
# run-<8 digits>T<6 digits>Z-<digits>.

# jq_ok FILE LINE EXPR [JQ-ARGS...] — line LINE of FILE parses as JSON and satisfies EXPR
# (jq -e). Not a needle-taking helper.
jq_ok() {
  local f="$1" n="$2" expr="$3"; shift 3
  sed -n "${n}p" "$f" 2>/dev/null | jq -e "$@" "$expr" >/dev/null 2>&1 \
    || { __ok=0; __why="${__why}jq check failed on line $n of ${f##*/}: $expr\n"; }
}
# jlines FILE — the number of lines in FILE (0 when absent).
jlines() { if [ -f "$1" ]; then wc -l < "$1" | tr -d ' '; else printf '0'; fi; }
journal_dir_of() { printf '%s/.git/trail-blazer/journal' "$1"; }

# 33. journal-acquire-release — a fresh acquire appends exactly one valid acquire record with the
# exact key order, run_id equal to the printed id and pid equal to the recorded pid; stdout keeps
# run-id= as its last line and carries no journal text. release <id> appends a release record; a
# mismatched release and released=none append nothing.
# mutant:251-journal-acquire-dropped — removes the fresh-path journal_lock_event call from
#   cmd_acquire, so no acquire record is written.
case_journal_acquire_release() {
  local dir; dir="$(mk_repo journal-acquire-release)"
  run_lock "$dir" "$$" acquire
  expect_rc 0
  expect_last_line_prefix "run-id="
  expect_absent_out "journal"
  local rid; rid="$(run_id_from_out)"
  local jf; jf="$(journal_dir_of "$dir")/$rid.jsonl"
  [ "$(jlines "$jf")" = "1" ] || { __ok=0; __why="${__why}acquire: expected 1 journal line, got $(jlines "$jf")\n"; }
  jq_ok "$jf" 1 '(keys_unsorted == ["v","ts","run_id","event","session","host","pid","harness_version"]) and .v == 1 and .run_id == $rid and .event == "acquire" and .pid == $pid and (.ts | test("^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z$"))' --arg rid "$rid" --arg pid "$$"
  run_lock "$dir" "$$" release "$rid"
  expect_rc 0
  [ "$(jlines "$jf")" = "2" ] || { __ok=0; __why="${__why}release: expected 2 journal lines, got $(jlines "$jf")\n"; }
  jq_ok "$jf" 2 '.event == "release" and .run_id == $rid and .v == 1' --arg rid "$rid"
  run_lock "$dir" "$$" release "$rid"
  expect "released=none"
  [ "$(jlines "$jf")" = "2" ] || { __ok=0; __why="${__why}released=none appended a record\n"; }
  run_lock "$dir" "$$" acquire
  local rid2; rid2="$(run_id_from_out)"
  local jf2; jf2="$(journal_dir_of "$dir")/$rid2.jsonl"
  local before; before="$(jlines "$jf2")"
  run_lock "$dir" "$$" release run-20200101T000000Z-1
  expect_rc 3
  [ "$(jlines "$jf2")" = "$before" ] || { __ok=0; __why="${__why}mismatched release appended a record\n"; }
}

# 34. journal-stage-record — `journal` appends one stage record with the fixed key order and JSON
# numbers for issue/pr/retries; a minimal call omits every optional key.
case_journal_stage_record() {
  local dir; dir="$(mk_repo journal-stage-record)"
  run_lock "$dir" "$$" acquire
  local rid; rid="$(run_id_from_out)"
  local jf; jf="$(journal_dir_of "$dir")/$rid.jsonl"
  run_lock "$dir" "$$" journal "$rid" stage=verifier issue=12 outcome=pass retries=0 pr=34 branch=claude/12-x reason=r harness=3.3.2 deploy=verified
  expect_rc 0
  expect_out "journal=written"
  expect_count "journal" 1
  jq_ok "$jf" 2 '(keys_unsorted == ["v","ts","run_id","event","session","stage","issue","outcome","retries","deploy","harness","pr","branch","reason"]) and .event == "stage" and .stage == "verifier" and .issue == 12 and (.issue | type) == "number" and .retries == 0 and (.retries | type) == "number" and .pr == 34 and (.pr | type) == "number" and .branch == "claude/12-x" and .reason == "r" and .harness == "3.3.2" and .deploy == "verified" and .outcome == "pass" and .run_id == $rid' --arg rid "$rid"
  run_lock "$dir" "$$" journal "$rid" stage=planner issue=7 outcome=plan-posted
  expect_rc 0
  jq_ok "$jf" 3 '(keys_unsorted == ["v","ts","run_id","event","session","stage","issue","outcome"])'
}

# 34b. journal-run-stop-record — `stage=run` accepts each reason of the closed vocabulary (typed out
# here, so dropping one from the script fails), writes no issue key and keeps the fixed key order;
# a per-issue skipped record still writes with issue between stage and outcome.
# mutant:533-run-reason-dropped — removes red-baseline from RUN_STOP_REASONS, so that reason is refused.
# mutant:635-run-reason-post-merge-ci-dropped — removes post-merge-ci from RUN_STOP_REASONS, so that reason is refused.
case_journal_run_stop_record() {
  local dir; dir="$(mk_repo journal-run-stop-record)"
  run_lock "$dir" "$$" acquire
  local rid; rid="$(run_id_from_out)"
  local jf; jf="$(journal_dir_of "$dir")/$rid.jsonl"
  local r n=1
  for r in red-baseline dirty-tree stop-switch stop-unknown nothing-to-do preflight permission-denied post-merge-ci; do
    run_lock "$dir" "$$" journal "$rid" stage=run outcome=stopped "reason=$r"
    expect_rc 0
    expect_out "journal=written"
    n=$((n + 1))
    jq_ok "$jf" "$n" '(keys_unsorted == ["v","ts","run_id","event","session","stage","outcome","reason"]) and .event == "stage" and .stage == "run" and .outcome == "stopped" and .reason == $r and (has("issue") | not) and .run_id == $rid' --arg rid "$rid" --arg r "$r"
  done
  run_lock "$dir" "$$" journal "$rid" stage=implementer issue=5 outcome=skipped reason=foreign-worktree
  expect_rc 0
  jq_ok "$jf" 10 '(keys_unsorted == ["v","ts","run_id","event","session","stage","issue","outcome","reason"]) and .issue == 5 and .outcome == "skipped" and .reason == "foreign-worktree"'
  [ "$(jlines "$jf")" = "10" ] || { __ok=0; __why="${__why}expected 10 journal lines, got $(jlines "$jf")\n"; }
}

# 35. journal-rejects-unsafe-values — every row exits 2 with a reason on stderr and leaves the
# journal file and the whole trail-blazer tree untouched (no new file anywhere, including a
# traversal target).
# mutant:251-journal-value-unchecked — neuters the slug character-set check in journal_value_ok, so
#   a value with a space or a quote is accepted.
# mutant:251-journal-runid-unchecked — neuters journal_runid_ok, so a malformed run id passes.
jr_file=""
jr_dir=""
journal_rejects() {
  local label="$1" ridarg="$2"; shift 2
  local before after tree_before tree_after
  before="$(cksum < "$jr_file")"
  tree_before="$(cd "$jr_dir" && find . -path ./.git/objects -prune -o -path ./.git/refs -prune -o -type f -print | LC_ALL=C sort)"
  run_lock "$jr_dir" "$$" journal "$ridarg" "$@"
  after="$(cksum < "$jr_file")"
  tree_after="$(cd "$jr_dir" && find . -path ./.git/objects -prune -o -path ./.git/refs -prune -o -type f -print | LC_ALL=C sort)"
  [ "$lock_rc" -eq 2 ] || { __ok=0; __why="${__why}$label: expected rc 2, got $lock_rc\n"; }
  [ -n "$lock_stderr" ] || { __ok=0; __why="${__why}$label: no stderr reason\n"; }
  [ "$before" = "$after" ] || { __ok=0; __why="${__why}$label: journal file changed\n"; }
  [ "$tree_before" = "$tree_after" ] || { __ok=0; __why="${__why}$label: a file appeared or vanished\n"; }
}
case_journal_rejects_unsafe_values() {
  local dir; dir="$(mk_repo journal-rejects-unsafe-values)"
  run_lock "$dir" "$$" acquire
  local rid; rid="$(run_id_from_out)"
  jr_dir="$dir"
  jr_file="$(journal_dir_of "$dir")/$rid.jsonl"
  local long41; long41="$(printf '%041d' 0 | tr 0 a)"
  local long101; long101="$(printf '%0101d' 0 | tr 0 a)"
  journal_rejects "unknown-key" "$rid" stage=a issue=1 outcome=b body=x
  journal_rejects "duplicate-key" "$rid" stage=a stage=b issue=1 outcome=b
  journal_rejects "missing-outcome" "$rid" stage=a issue=1 retries=0
  journal_rejects "space-in-value" "$rid" stage=a issue=1 "outcome=a b"
  journal_rejects "quote-in-value" "$rid" stage=a issue=1 'outcome=a"b'
  journal_rejects "uppercase-slug" "$rid" stage=A issue=1 outcome=b
  journal_rejects "leading-zero-issue" "$rid" stage=a issue=012 outcome=b
  journal_rejects "nondigit-issue" "$rid" stage=a issue=x outcome=b
  journal_rejects "zero-pr" "$rid" stage=a issue=1 outcome=b pr=0
  journal_rejects "long-stage" "$rid" "stage=$long41" issue=1 outcome=b
  journal_rejects "long-branch" "$rid" stage=a issue=1 outcome=b "branch=$long101"
  journal_rejects "dash-branch" "$rid" stage=a issue=1 outcome=b branch=-x
  journal_rejects "dotdot-branch" "$rid" stage=a issue=1 outcome=b branch=a/../b
  journal_rejects "retries-leading-zero" "$rid" stage=a issue=1 outcome=b retries=01
  journal_rejects "retries-nondigit" "$rid" stage=a issue=1 outcome=b retries=a
  journal_rejects "reason-prose" "$rid" stage=a issue=1 outcome=b 'reason=a b"c'
  journal_rejects "deploy-space" "$rid" stage=a issue=1 outcome=b "deploy=a b"
  journal_rejects "branch-quote" "$rid" stage=a issue=1 outcome=b 'branch=a"b'
  journal_rejects "bad-harness" "$rid" stage=a issue=1 outcome=b "harness=3 3"
  journal_rejects "runid-foo" "run-foo" stage=a issue=1 outcome=b
  journal_rejects "runid-traversal" "../../evil" stage=a issue=1 outcome=b
  journal_rejects "runid-slash" "run-20200101T000000Z-1/../../x" stage=a issue=1 outcome=b
  local stray; stray="$(find "$dir" -name 'evil*' -o -name 'x.jsonl' 2>/dev/null)"
  [ -z "$stray" ] || { __ok=0; __why="${__why}stray traversal file: $stray\n"; }
}

# 35b. journal-run-stop-rejects — a stage=run record with an unknown or substring reason, another
# outcome, an issue or any other key, and a non-run stage without issue, all exit 2 and change nothing.
# mutant:533-run-reason-unchecked — neuters the RUN_STOP_REASONS membership check.
# mutant:533-run-reason-substring — drops the spaces around the reason in the membership pattern, so
#   a substring such as `red` matches.
# mutant:533-run-outcome-unchecked — drops the outcome=stopped requirement for stage=run.
# mutant:533-run-extra-keys-allowed — drops the no-other-key clause for stage=run.
# mutant:533-run-keys-partial — the no-other-key clause checks only issue and pr, so retries, deploy,
#   harness and branch pass.
# mutant:533-issue-optional-everywhere — a non-run stage stops requiring issue.
case_journal_run_stop_rejects() {
  local dir; dir="$(mk_repo journal-run-stop-rejects)"
  run_lock "$dir" "$$" acquire
  local rid; rid="$(run_id_from_out)"
  jr_dir="$dir"
  jr_file="$(journal_dir_of "$dir")/$rid.jsonl"
  journal_rejects "run-unknown-reason" "$rid" stage=run outcome=stopped reason=bogus
  journal_rejects "run-substring-reason" "$rid" stage=run outcome=stopped reason=red
  journal_rejects "run-no-reason" "$rid" stage=run outcome=stopped
  journal_rejects "run-other-outcome" "$rid" stage=run outcome=died reason=red-baseline
  journal_rejects "run-with-issue" "$rid" stage=run issue=1 outcome=stopped reason=red-baseline
  journal_rejects "run-with-pr" "$rid" stage=run outcome=stopped reason=red-baseline pr=3
  journal_rejects "run-with-retries" "$rid" stage=run outcome=stopped reason=red-baseline retries=0
  journal_rejects "run-with-deploy" "$rid" stage=run outcome=stopped reason=red-baseline deploy=ok
  journal_rejects "run-with-harness" "$rid" stage=run outcome=stopped reason=red-baseline harness=3.5.0
  journal_rejects "run-with-branch" "$rid" stage=run outcome=stopped reason=red-baseline branch=claude/1-x
  journal_rejects "missing-issue" "$rid" stage=a outcome=b retries=0
}

# 36. journal-requires-run-file — `journal` never creates a run's file (rc 1, nothing created); a
# symlink at the file path, or at the journal directory, is refused and its target stays untouched.
# mutant:251-journal-symlink-followed — drops the symlink refusal from both cmd_journal and
#   journal_append, so a symlinked run file is appended to through the link.
case_journal_requires_run_file() {
  local dir; dir="$(mk_repo journal-requires-run-file)"
  run_lock "$dir" "$$" journal run-20200101T000000Z-123 stage=a issue=1 outcome=b
  expect_rc 1
  expect_err "journal"
  [ -e "$dir/.git/trail-blazer" ] && { __ok=0; __why="${__why}journal created trail-blazer for a missing run file\n"; }
  run_lock "$dir" "$$" acquire
  local rid; rid="$(run_id_from_out)"
  local jd; jd="$(journal_dir_of "$dir")"
  run_lock "$dir" "$$" journal run-20200101T000000Z-123 stage=a issue=1 outcome=b
  expect_rc 1
  [ -e "$jd/run-20200101T000000Z-123.jsonl" ] && { __ok=0; __why="${__why}journal created the run file\n"; }
  printf 'original\n' > "$dir/target.txt"
  ln -s "$dir/target.txt" "$jd/run-20200101T000000Z-456.jsonl"
  local before; before="$(cksum < "$dir/target.txt")"
  run_lock "$dir" "$$" journal run-20200101T000000Z-456 stage=a issue=1 outcome=b
  expect_rc 1
  [ "$before" = "$(cksum < "$dir/target.txt")" ] || { __ok=0; __why="${__why}symlink target was written through\n"; }
  # A symlinked journal directory: acquire stays rc 0 and writes nothing through the link.
  local dir2; dir2="$(mk_repo journal-requires-run-file-dirlink)"
  mkdir -p "$dir2/.git/trail-blazer" "$dir2/elsewhere"
  ln -s "$dir2/elsewhere" "$dir2/.git/trail-blazer/journal"
  run_lock "$dir2" "$$" acquire
  expect_rc 0
  expect_last_line_prefix "run-id="
  [ -z "$(ls -A "$dir2/elsewhere")" ] || { __ok=0; __why="${__why}acquire wrote through a symlinked journal dir\n"; }
}

# 37. journal-best-effort — with the journal path blocked by a regular file, acquire and release
# keep their exit status, stdout and lock files and add exactly one warning line; `journal` exits 1.
# mutant:251-journal-fatal — makes journal_lock_event's append failure exit the script non-zero.
case_journal_best_effort() {
  local dir; dir="$(mk_repo journal-best-effort)"
  mkdir -p "$dir/.git/trail-blazer"
  printf 'not a directory\n' > "$dir/.git/trail-blazer/journal"
  run_lock "$dir" "$$" acquire
  expect_rc 0
  expect_last_line_prefix "run-id="
  expect_absent_out "journal"
  expect_count_err "warning: journal" 1
  local rid; rid="$(run_id_from_out)"
  local f
  for f in run-id pid host started-at harness-version checkout-path; do
    [ -f "$(lockdir_of "$dir")/$f" ] || { __ok=0; __why="${__why}lock file $f missing\n"; }
  done
  run_lock "$dir" "$$" journal "$rid" stage=a issue=1 outcome=b
  expect_rc 1
  expect_absent_out "journal=written"
  run_lock "$dir" "$$" release "$rid"
  expect_rc 0
  [ -d "$(lockdir_of "$dir")" ] && { __ok=0; __why="${__why}lock still present after release\n"; }
  [ "$(cat "$dir/.git/trail-blazer/journal")" = "not a directory" ] || { __ok=0; __why="${__why}blocking journal file was modified\n"; }
}

# 38. journal-session-id — CLAUDE_CODE_SESSION_ID is recorded verbatim only when wholly
# [A-Za-z0-9-]{1,64}; anything else (or unset) is recorded as "", never a sanitized fragment.
# mutant:251-journal-session-raw — journal_session accepts any value, so the raw value is recorded.
case_journal_session_id() {
  local dir rid jf
  dir="$(mk_repo journal-session-ok)"
  lock_session_id="0b9a6f3e-1c2d-4e5f-8a7b-9c0d1e2f3a4b"
  run_lock "$dir" "$$" acquire
  rid="$(run_id_from_out)"
  jf="$(journal_dir_of "$dir")/$rid.jsonl"
  run_lock "$dir" "$$" journal "$rid" stage=a issue=1 outcome=b
  jq_ok "$jf" 1 '.session == $s' --arg s "$lock_session_id"
  jq_ok "$jf" 2 '.session == $s' --arg s "$lock_session_id"

  dir="$(mk_repo journal-session-bad)"
  lock_session_id='a b"c'
  run_lock "$dir" "$$" acquire
  rid="$(run_id_from_out)"
  jf="$(journal_dir_of "$dir")/$rid.jsonl"
  run_lock "$dir" "$$" journal "$rid" stage=a issue=1 outcome=b
  jq_ok "$jf" 1 '.session == ""'
  jq_ok "$jf" 2 '.session == ""'
  [ "$(grep -cF 'b"c' "$jf")" = "0" ] || { __ok=0; __why="${__why}raw session value leaked into the journal\n"; }

  dir="$(mk_repo journal-session-long)"
  lock_session_id="$(printf '%065d' 0 | tr 0 a)"
  run_lock "$dir" "$$" acquire
  rid="$(run_id_from_out)"
  jf="$(journal_dir_of "$dir")/$rid.jsonl"
  jq_ok "$jf" 1 '.session == ""'

  dir="$(mk_repo journal-session-unset)"
  lock_session_id=""
  run_lock "$dir" "$$" acquire
  rid="$(run_id_from_out)"
  jf="$(journal_dir_of "$dir")/$rid.jsonl"
  jq_ok "$jf" 1 '.session == ""'
}

# 39. journal-reclaim-links-prior — a stale-holder reclaim writes the new run's acquire record with
# reclaimed_run_id equal to the stale holder's id; a holder id that is not run-id-shaped omits it.
# mutant:251-journal-reclaim-unlinked — drops the reclaimed run id argument from reclaim_stale's
#   journal_lock_event call.
case_journal_reclaim_links_prior() {
  local dir dead host rid jf
  host="$(uname -n)"
  dir="$(mk_repo journal-reclaim-links-prior)"
  dead="$(dead_pid)"
  write_lock "$dir" "run-20200101T000000Z-$dead" "$dead" "$host" "2020-01-01T00:00:00Z" "0.0.0" "/nowhere"
  run_lock "$dir" "$$" acquire
  expect_rc 0
  rid="$(run_id_from_out)"
  jf="$(journal_dir_of "$dir")/$rid.jsonl"
  [ "$(jlines "$jf")" = "1" ] || { __ok=0; __why="${__why}expected 1 acquire record, got $(jlines "$jf")\n"; }
  jq_ok "$jf" 1 '.event == "acquire" and .reclaimed_run_id == $old and (keys_unsorted | last) == "reclaimed_run_id"' --arg old "run-20200101T000000Z-$dead"

  dir="$(mk_repo journal-reclaim-unshaped)"
  dead="$(dead_pid)"
  write_lock "$dir" "run-old-$dead" "$dead" "$host" "2020-01-01T00:00:00Z" "0.0.0" "/nowhere"
  run_lock "$dir" "$$" acquire
  expect_rc 0
  rid="$(run_id_from_out)"
  jf="$(journal_dir_of "$dir")/$rid.jsonl"
  jq_ok "$jf" 1 '.event == "acquire" and (has("reclaimed_run_id") | not)'
}

# 40. journal-release-force — a forced release appends release-force to the removed holder's file;
# a holder whose id is not run-id-shaped gets no journal file; stdout and rc are unchanged.
case_journal_release_force() {
  local dir; dir="$(mk_repo journal-release-force)"
  run_lock "$dir" "$$" acquire
  local rid; rid="$(run_id_from_out)"
  local jf; jf="$(journal_dir_of "$dir")/$rid.jsonl"
  run_lock "$dir" "$$" release --force
  expect_rc 0
  expect "$rid"
  expect_absent_out "journal="
  [ "$(jlines "$jf")" = "2" ] || { __ok=0; __why="${__why}expected 2 journal lines, got $(jlines "$jf")\n"; }
  jq_ok "$jf" 2 '.event == "release-force" and .run_id == $rid' --arg rid "$rid"
  local jd; jd="$(journal_dir_of "$dir")"
  local listing; listing="$(ls "$jd")"
  write_lock "$dir" "run-foreign" "$$" "$(uname -n)" "2020-01-01T00:00:00Z" "0.0.0" "/nowhere"
  run_lock "$dir" "$$" release --force
  expect_rc 0
  expect "run-foreign"
  [ -e "$jd/run-foreign.jsonl" ] && { __ok=0; __why="${__why}a journal file was created for a non-shaped holder id\n"; }
  [ "$listing" = "$(ls "$jd")" ] || { __ok=0; __why="${__why}journal directory changed for a non-shaped holder id\n"; }
}

# 41. journal-prune — acquire keeps the newest JOURNAL_KEEP shaped run files, removes the oldest
# beyond that, never removes the current run's file even when it sorts oldest, and leaves
# non-matching names and directories alone.
# mutant:251-journal-prune-current — drops prune_journal's skip-the-current-file guard.
case_journal_prune() {
  local keep; keep="$(sed -nE 's/^JOURNAL_KEEP=([0-9]+)$/\1/p' "$root/bin/harness-lock.sh")"
  if [ -z "$keep" ]; then
    __ok=0; __why="${__why}could not extract JOURNAL_KEEP from bin/harness-lock.sh\n"
    return 0
  fi
  local dir jd i rid count
  dir="$(mk_repo journal-prune)"
  jd="$(journal_dir_of "$dir")"
  mkdir -p "$jd/stray-dir"
  i=1
  while [ "$i" -le $((keep + 1)) ]; do
    : > "$jd/run-20200101T000000Z-$(printf '%05d' "$i").jsonl"
    i=$((i + 1))
  done
  printf 'x\n' > "$jd/notes.txt"
  printf 'x\n' > "$jd/run-foo.jsonl"
  run_lock "$dir" "$$" acquire
  expect_rc 0
  rid="$(run_id_from_out)"
  count="$(find "$jd" -mindepth 1 -maxdepth 1 | grep -cE '/run-[0-9]{8}T[0-9]{6}Z-[0-9]+\.jsonl$')"
  [ "$count" = "$keep" ] || { __ok=0; __why="${__why}shaped files after prune: expected $keep, got $count\n"; }
  [ -e "$jd/run-20200101T000000Z-00001.jsonl" ] && { __ok=0; __why="${__why}oldest file survived\n"; }
  [ -e "$jd/run-20200101T000000Z-00002.jsonl" ] && { __ok=0; __why="${__why}second-oldest file survived\n"; }
  [ -e "$jd/run-20200101T000000Z-00003.jsonl" ] || { __ok=0; __why="${__why}third-oldest file was removed\n"; }
  [ -f "$jd/$rid.jsonl" ] || { __ok=0; __why="${__why}current run's file missing\n"; }
  [ -f "$jd/notes.txt" ] && [ -f "$jd/run-foo.jsonl" ] && [ -d "$jd/stray-dir" ] \
    || { __ok=0; __why="${__why}a non-matching name was touched\n"; }

  # The current run's file sorts oldest here (every other file is dated in the future): it must
  # survive, and the prune takes the next-oldest file instead.
  dir="$(mk_repo journal-prune-current)"
  jd="$(journal_dir_of "$dir")"
  mkdir -p "$jd"
  i=1
  while [ "$i" -le "$keep" ]; do
    : > "$jd/run-29991231T235959Z-$(printf '%05d' "$i").jsonl"
    i=$((i + 1))
  done
  run_lock "$dir" "$$" acquire
  expect_rc 0
  rid="$(run_id_from_out)"
  [ -f "$jd/$rid.jsonl" ] || { __ok=0; __why="${__why}current run's file was pruned while oldest\n"; }
  count="$(find "$jd" -mindepth 1 -maxdepth 1 | grep -cE '/run-[0-9]{8}T[0-9]{6}Z-[0-9]+\.jsonl$')"
  [ "$count" = "$keep" ] || { __ok=0; __why="${__why}future-dated fixture: expected $keep shaped files, got $count\n"; }
}

# 42. journal-worktree-shared — acquire and `journal` from a linked worktree write under the main
# checkout's common dir, and nothing under the worktree's own gitdir.
case_journal_worktree_shared() {
  local dir; dir="$(mk_repo journal-worktree-shared)"
  local wt="$tmpbase/journal-worktree-shared-wt"
  ( cd "$dir" && git worktree add -q -b wt-branch "$wt" ) >/dev/null 2>&1
  mkdir -p "$wt/home" "$wt/xdgcfg"
  run_lock "$wt" "$$" acquire
  expect_rc 0
  local rid; rid="$(run_id_from_out)"
  local jf; jf="$(journal_dir_of "$dir")/$rid.jsonl"
  [ -f "$jf" ] || { __ok=0; __why="${__why}acquire from a worktree wrote no journal under the main checkout\n"; }
  run_lock "$wt" "$$" journal "$rid" stage=a issue=1 outcome=b
  expect_rc 0
  [ "$(jlines "$jf")" = "2" ] || { __ok=0; __why="${__why}expected 2 journal lines, got $(jlines "$jf")\n"; }
  local stray; stray="$(find "$dir/.git/worktrees" -name 'trail-blazer' 2>/dev/null)"
  [ -z "$stray" ] || { __ok=0; __why="${__why}journal written under the worktree gitdir: $stray\n"; }
  [ -e "$wt/.git/trail-blazer" ] && { __ok=0; __why="${__why}trail-blazer created inside the worktree\n"; }
}

# 43. journal-record-size — a stage record with every field at its maximum length is one line under
# 1024 bytes and still parses; so does an acquire record with the longest pid.
case_journal_record_size() {
  local dir; dir="$(mk_repo journal-record-size)"
  lock_session_id="$(printf '%064d' 0 | tr 0 a)"
  run_lock "$dir" "$$" acquire --owner-pid 9999999999
  expect_rc 0
  local rid; rid="$(run_id_from_out)"
  local jf; jf="$(journal_dir_of "$dir")/$rid.jsonl"
  local s40 h32 b100
  s40="$(printf '%040d' 0 | tr 0 a)"
  h32="$(printf '%032d' 0 | tr 0 1)"
  b100="$(printf '%0100d' 0 | tr 0 b)"
  run_lock "$dir" "$$" journal "$rid" "stage=$s40" issue=9999999999 "outcome=$s40" retries=999 "deploy=$s40" "harness=$h32" pr=9999999999 "branch=$b100" "reason=$s40"
  expect_rc 0
  [ "$(jlines "$jf")" = "2" ] || { __ok=0; __why="${__why}expected 2 journal lines, got $(jlines "$jf")\n"; }
  local n
  for n in 1 2; do
    local bytes; bytes="$(sed -n "${n}p" "$jf" | wc -c | tr -d ' ')"
    [ "$bytes" -lt 1024 ] || { __ok=0; __why="${__why}line $n is $bytes bytes\n"; }
    jq_ok "$jf" "$n" '.v == 1'
  done
  jq_ok "$jf" 2 '(.branch | length) == 100 and (.stage | length) == 40 and (.session | length) == 64'
}

# waves_in FILE — the number of lines of FILE holding a wave record, found by the same fixed string
# full-auto.md's report searches for.
waves_in() { grep -cF '"stage":"wave"' "$1" 2>/dev/null; }

# 44. journal-wave-record — a wave of two, then a wave of one, leave exactly two wave records with
# the fixed key order, JSON numbers and both arrays present; the path that kept an issue out of the
# first is in that record's left_out and in the second's waited. The second call gives its keys in
# reverse order.
# mutant:755-wave-waited-dropped — writes an empty waited array whatever the arguments were.
case_journal_wave_record() {
  local dir; dir="$(mk_repo journal-wave-record)"
  run_lock "$dir" "$$" acquire
  local rid; rid="$(run_id_from_out)"
  local jf; jf="$(journal_dir_of "$dir")/$rid.jsonl"
  local keys='(keys_unsorted == ["v","ts","run_id","event","session","stage","outcome","wave","issues","waited","left_out"]) and .v == 1 and .event == "stage" and .stage == "wave" and .outcome == "cut" and .run_id == $rid'
  run_lock "$dir" "$$" journal "$rid" stage=wave outcome=cut wave=1 issues=12,13 left=14:overlap:bin/forge.sh left=15:not-ready
  expect_rc 0
  expect_out "journal=written"
  expect_absent_err "journal"
  jq_ok "$jf" 2 "$keys"' and .wave == 1 and .issues == [12,13] and .waited == [] and .left_out == [{"issue":14,"reason":"overlap","path":"bin/forge.sh"},{"issue":15,"reason":"not-ready"}] and (.left_out[0] | keys_unsorted) == ["issue","reason","path"] and (.left_out[1] | keys_unsorted) == ["issue","reason"]' --arg rid "$rid"
  run_lock "$dir" "$$" journal "$rid" waited=14:overlap:bin/forge.sh issues=14 wave=2 outcome=cut stage=wave
  expect_rc 0
  expect_out "journal=written"
  jq_ok "$jf" 3 "$keys"' and .wave == 2 and .issues == [14] and .left_out == [] and .waited == [{"issue":14,"reason":"overlap","path":"bin/forge.sh"}] and (.waited[0] | keys_unsorted) == ["issue","reason","path"]' --arg rid "$rid"
  [ "$(waves_in "$jf")" = "2" ] || { __ok=0; __why="${__why}expected 2 wave records, got $(waves_in "$jf")\n"; }
}

# 45. journal-wave-single — three waves of one issue each leave one record per wave, and each issue
# that waited has its reason in the earlier left_out and in its own waited. Then every reason of the
# closed vocabulary (typed out here) is accepted, the path forms `./` and every allowed punctuation
# character among them, and --help lists the vocabulary.
# mutant:755-wave-reason-dropped — removes doubt from WAVE_REASONS, so that reason is refused.
case_journal_wave_single() {
  local dir; dir="$(mk_repo journal-wave-single)"
  run_lock "$dir" "$$" acquire
  local rid; rid="$(run_id_from_out)"
  local jf; jf="$(journal_dir_of "$dir")/$rid.jsonl"
  run_lock "$dir" "$$" journal "$rid" stage=wave outcome=cut wave=1 issues=21 left=22:no-affected-areas left=23:no-affected-areas
  expect_rc 0
  run_lock "$dir" "$$" journal "$rid" stage=wave outcome=cut wave=2 issues=22 waited=22:no-affected-areas left=23:doubt
  expect_rc 0
  run_lock "$dir" "$$" journal "$rid" stage=wave outcome=cut wave=3 issues=23 waited=23:doubt
  expect_rc 0
  [ "$(waves_in "$jf")" = "3" ] || { __ok=0; __why="${__why}expected 3 wave records, got $(waves_in "$jf")\n"; }
  jq_ok "$jf" 2 '.wave == 1 and .issues == [21] and .waited == [] and .left_out == [{"issue":22,"reason":"no-affected-areas"},{"issue":23,"reason":"no-affected-areas"}]'
  jq_ok "$jf" 3 '.wave == 2 and .issues == [22] and .waited == [{"issue":22,"reason":"no-affected-areas"}] and .left_out == [{"issue":23,"reason":"doubt"}]'
  jq_ok "$jf" 4 '.wave == 3 and .issues == [23] and .waited == [{"issue":23,"reason":"doubt"}] and .left_out == []'
  local entry reason path n=4
  for entry in overlap:./ behind-open-pr:app/@scope/A_b+c-9.ts doubt no-affected-areas wave-full not-ready fix-forward; do
    reason="${entry%%:*}"
    path=""
    case "$entry" in *:*) path="${entry#*:}" ;; esac
    run_lock "$dir" "$$" journal "$rid" stage=wave outcome=cut wave=4 issues=31 "left=32:$entry"
    expect_rc 0
    expect_out "journal=written"
    n=$((n + 1))
    jq_ok "$jf" "$n" '.left_out[0].issue == 32 and .left_out[0].reason == $r and (.left_out[0].path // "") == $p' --arg r "$reason" --arg p "$path"
  done
  run_lock "$dir" "$$" --help
  expect_out "Wave reasons (stage=wave): overlap behind-open-pr doubt no-affected-areas wave-full not-ready fix-forward"
}

# 46. journal-wave-rejects — every row exits 2 with a reason on stderr and leaves the journal and
# the tree untouched: the keys of the wave form, the issues list, each entry rule on both left= and
# waited=, the path rule, and a wave key on another stage. A control call with the same base
# arguments is accepted first.
# mutant:755-wave-path-unchecked — drops the character set from the path kind of journal_value_ok.
# mutant:755-wave-path-optional — an overlap or behind-open-pr entry with no path, or an empty one,
#   is accepted.
# mutant:755-wave-path-extra — the other reasons stop refusing a path.
# mutant:755-wave-reason-unchecked — neuters the WAVE_REASONS membership check.
# mutant:755-wave-left-member — drops the check that a left= issue is outside the wave.
# mutant:755-wave-waited-nonmember — drops the check that a waited= issue is in the wave.
# mutant:755-wave-duplicate-entry — drops both repeated-issue checks, of left= and of waited=.
# mutant:755-wave-issue-cap — raises WAVE_MAX_ISSUES by one.
case_journal_wave_rejects() {
  local dir; dir="$(mk_repo journal-wave-rejects)"
  run_lock "$dir" "$$" acquire
  local rid; rid="$(run_id_from_out)"
  jr_dir="$dir"
  jr_file="$(journal_dir_of "$dir")/$rid.jsonl"
  local w=(stage=wave outcome=cut wave=1 issues=12)
  run_lock "$dir" "$$" journal "$rid" "${w[@]}" waited=12:overlap:a left=14:doubt
  expect_rc 0

  journal_rejects "wave-no-outcome" "$rid" stage=wave wave=1 issues=12
  journal_rejects "wave-no-wave" "$rid" stage=wave outcome=cut issues=12
  journal_rejects "wave-no-issues" "$rid" stage=wave outcome=cut wave=1
  journal_rejects "wave-two-stages" "$rid" "${w[@]}" stage=wave
  journal_rejects "wave-other-stage-first" "$rid" stage=verifier "${w[@]}"
  journal_rejects "wave-empty-stage-first" "$rid" stage= "${w[@]}"
  journal_rejects "wave-two-outcomes" "$rid" "${w[@]}" outcome=cut
  journal_rejects "wave-two-numbers" "$rid" "${w[@]}" wave=2
  journal_rejects "wave-two-issues-keys" "$rid" "${w[@]}" issues=13
  journal_rejects "wave-other-outcome" "$rid" stage=wave outcome=done wave=1 issues=12
  journal_rejects "wave-zero" "$rid" stage=wave outcome=cut wave=0 issues=12
  journal_rejects "wave-nondigit" "$rid" stage=wave outcome=cut wave=x issues=12
  journal_rejects "wave-bare-word" "$rid" "${w[@]}" stray
  local other
  for other in issue=1 retries=0 deploy=ok harness=4.0.0 pr=3 branch=claude/1-x reason=doubt body=x; do
    journal_rejects "wave-with-${other%%=*}" "$rid" "${w[@]}" "$other"
  done

  local list
  for list in "" "12," ",13" "12,,13" "a" "012" "12 13" "12,12" "12,13,14,15,16"; do
    journal_rejects "issues-[$list]" "$rid" stage=wave outcome=cut wave=1 "issues=$list"
  done

  # Each entry rule on both keys: 12 is in the wave (waited=), 14 is not (left=).
  local pair key n bad
  for pair in left:14 waited:12; do
    key="${pair%%:*}"
    n="${pair#*:}"
    for bad in "$n" "$n:" "$n:bogus" "$n:full" "$n:doubt no-affected-areas" "x:doubt" ":doubt" "0$n:doubt" \
               "$n:overlap" "$n:overlap:" "$n:behind-open-pr" "$n:behind-open-pr:" \
               "$n:doubt:" "$n:doubt:a" "$n:no-affected-areas:a" "$n:wave-full:a" "$n:not-ready:a" "$n:fix-forward:a"; do
      journal_rejects "$key-[$bad]" "$rid" "${w[@]}" "$key=$bad"
    done
    journal_rejects "$key-repeated" "$rid" "${w[@]}" "$key=$n:doubt" "$key=$n:wave-full"
  done
  journal_rejects "left-issue-in-wave" "$rid" "${w[@]}" left=12:doubt
  journal_rejects "left-before-issues" "$rid" stage=wave outcome=cut wave=1 left=12:doubt issues=12
  journal_rejects "waited-issue-outside-wave" "$rid" "${w[@]}" waited=14:doubt

  local long201; long201="$(printf '%0201d' 0 | tr 0 a)"
  local p
  for p in 'a b' 'a"b' 'a\b' 'a$b' 'a`b' $'a\nb' $'a\tb' 'a:b' 'a(b' 'a*b' 'a;b' "a'b" /a -a a/../b '..' a//b "$long201"; do
    journal_rejects "path-[$p]" "$rid" "${w[@]}" "left=14:overlap:$p"
  done

  local many=() i=1
  while [ "$i" -le 101 ]; do
    many+=("left=$((100 + i)):doubt")
    i=$((i + 1))
  done
  journal_rejects "left-101-entries" "$rid" "${w[@]}" "${many[@]}"

  local wavekey
  for wavekey in wave=1 issues=1 waited=1:doubt left=2:doubt; do
    journal_rejects "verifier-with-${wavekey%%=*}" "$rid" stage=verifier issue=1 outcome=pass "$wavekey"
    journal_rejects "run-with-${wavekey%%=*}" "$rid" stage=run outcome=stopped reason=red-baseline "$wavekey"
  done
}

# 47. journal-wave-size — a wave record at every limit (WAVE_MAX_ISSUES ten-digit issues, each with
# a waited entry, and 100 left entries, all with 200-character paths) is accepted as one line that
# parses.
case_journal_wave_size() {
  local dir; dir="$(mk_repo journal-wave-size)"
  run_lock "$dir" "$$" acquire
  local rid; rid="$(run_id_from_out)"
  local jf; jf="$(journal_dir_of "$dir")/$rid.jsonl"
  local p200; p200="$(printf '%0200d' 0 | tr 0 a)"
  local args=(stage=wave outcome=cut wave=9999999999 issues=9999999991,9999999992,9999999993,9999999994)
  local i=1
  while [ "$i" -le 4 ]; do
    args+=("waited=999999999$i:behind-open-pr:$p200")
    i=$((i + 1))
  done
  i=1
  while [ "$i" -le 100 ]; do
    args+=("left=$((1000000000 + i)):behind-open-pr:$p200")
    i=$((i + 1))
  done
  run_lock "$dir" "$$" journal "$rid" "${args[@]}"
  expect_rc 0
  expect_out "journal=written"
  [ "$(jlines "$jf")" = "2" ] || { __ok=0; __why="${__why}expected 2 journal lines, got $(jlines "$jf")\n"; }
  jq_ok "$jf" 2 '.wave == 9999999999 and (.issues | length) == 4 and (.waited | length) == 4 and (.left_out | length) == 100 and (.left_out[99].path | length) == 200 and .left_out[99].issue == 1000000100'
}

# ---------------------------------------------------------------------------------------------
# SCRATCH ROOTS (#742) — bin/harness-scratch.sh. run_scratch sets the same
# $lock_rc/$lock_stdout/$lock_stderr/$lock_out globals run_lock does, so the expect* helpers above
# apply unchanged. Every run gets TMPDIR="<fixture>/tmp dir" (the space is deliberate) unless a
# case sets $scratch_tmpdir; a case that needs a shimmed cp/du/find/git/pwd/rmdir sets
# $scratch_shim to a directory put first on PATH. Ages are set with `touch -t` in UTC, after the contents are written.
# No fixture reaches the owner check or a mounted filesystem.
RID_A="run-20260101T000000Z-111"
RID_B="run-20260102T000000Z-222"
RID_C="run-20260103T000000Z-333"
scratch_shim=""
scratch_tmpdir=""

# mk_scratch NAME — mk_repo plus the fixture's own temp folder.
mk_scratch() {
  local dir
  dir="$(mk_repo "$1")"
  mkdir -p "$dir/tmp dir"
  printf '%s' "$dir"
}

# hold_lock DIR RUNID — make RUNID the holder of the checkout's lock (only run-id is read).
hold_lock() { write_lock "$1" "$2" OMIT OMIT OMIT OMIT OMIT; }

run_scratch() {
  local dir="$1"; shift
  local orig; orig="$(pwd)"
  cd "$dir" || { lock_rc=90; lock_out="cd $dir failed"; lock_stdout=""; lock_stderr=""; return; }
  HOME="$dir/home" XDG_CONFIG_HOME="$dir/xdgcfg" TMPDIR="${scratch_tmpdir:-$dir/tmp dir}" \
    PATH="${scratch_shim:+$scratch_shim:}$PATH" \
    "$bash_bin" "$root/bin/harness-scratch.sh" "$@" > "$dir/.lock-out" 2> "$dir/.lock-err"
  lock_rc=$?
  cd "$orig" || true
  lock_stdout="$(cat "$dir/.lock-out" 2>/dev/null)"
  lock_stderr="$(cat "$dir/.lock-err" 2>/dev/null)"
  lock_out="$(cat "$dir/.lock-out" "$dir/.lock-err" 2>/dev/null)"
}

# scratch_path — the path on the last stdout line of a `start`.
scratch_path() { printf '%s\n' "$lock_stdout" | tail -1 | sed -n 's/^scratch=//p'; }

# make_root DIR RUNID — give RUNID the lock and start it, leaving the root's path in $made.
made=""
make_root() {
  hold_lock "$1" "$2"
  run_scratch "$1" start "$2"
  made="$(scratch_path)"
  [ -n "$made" ] && [ -d "$made" ] || { __ok=0; __why="${__why}start $2 made no root: $lock_out\n"; }
}

record_of() { printf '%s/.git/trail-blazer/scratch/%s' "$1" "$2"; }
# record_body RUNID PATH GITDIR — a record's (and a marker's) expected four lines.
record_body() { printf 'trail-blazer-flow scratch root v1\nrun-id=%s\npath=%s\ngit-dir=%s\n' "$1" "$2" "$3"; }
journal_of() { printf '%s/.git/trail-blazer/journal/%s.jsonl' "$1" "$2"; }

stamp_hours_ago() {
  TZ=UTC date -v-"$1"H +%Y%m%d%H%M 2>/dev/null || TZ=UTC date -d "$1 hours ago" +%Y%m%d%H%M
}
age_path() { TZ=UTC touch -t "$(stamp_hours_ago "$2")" "$1"; }
# age_run DIR RUNID ROOT HOURS — the root and the run's journal both HOURS old.
age_run() {
  mkdir -p "$1/.git/trail-blazer/journal"
  : >> "$(journal_of "$1" "$2")"
  age_path "$(journal_of "$1" "$2")" "$4"
  age_path "$3" "$4"
}

# tree_of PATH... — every name under each PATH, each regular file's checksum and each link's target.
tree_of() {
  local d l
  for d in "$@"; do
    find "$d" ! -name .lock-out ! -name .lock-err ! -path '*/.git/objects*' | sort
    find "$d" -type f ! -name .lock-out ! -name .lock-err ! -path '*/.git/objects*' -exec cksum {} + | sort -k3
    find "$d" -type l | sort | while IFS= read -r l; do readlink "$l"; done
  done
}

expect_exists() { { [ -e "$1" ] || [ -L "$1" ]; } || { __ok=0; __why="${__why}should exist: $1\n"; }; }
expect_gone() { { [ -n "$1" ] && [ ! -e "$1" ] && [ ! -L "$1" ]; } || { __ok=0; __why="${__why}should be gone: $1\n"; }; }
expect_stdout_is() {
  [ "$lock_stdout" = "$1" ] || { __ok=0; __why="${__why}stdout: expected '$1', got '$lock_stdout'\n"; }
}
expect_last_is() {
  local last
  last="$(printf '%s\n' "$lock_stdout" | tail -1)"
  [ "$last" = "$1" ] || { __ok=0; __why="${__why}last stdout line: expected '$1', got '$last'\n"; }
}
expect_no_stderr() { [ -z "$lock_stderr" ] || { __ok=0; __why="${__why}stderr not empty: $lock_stderr\n"; }; }
expect_unchanged() {
  [ "$1" = "$2" ] || { __ok=0; __why="${__why}$3 changed the tree\n"; }
}

# refused_end DIR SLUG PATHSHOWN [TREE...] — `end` for RID_A exits 1, prints exactly the kept
# line, and changes nothing under DIR or any TREE.
refused_end() {
  local dir="$1" slug="$2" shown="$3" before
  shift 3
  before="$(tree_of "$dir" "$@")"
  run_scratch "$dir" end "$RID_A"
  expect_rc 1
  expect_stdout_is "kept run-id=$RID_A reason=$slug path=$shown"
  expect_unchanged "$before" "$(tree_of "$dir" "$@")" "a refused removal ($slug)"
}

# mutant:742-start-name — the run id is left out of the root's name.
# mutant:742-marker-not-written — the root is made without its marker.
case_scratch_start() {
  local dir r want
  dir="$(mk_scratch scratch-start)"
  make_root "$dir" "$RID_A"; r="$made"
  expect_rc 0
  expect_no_stderr
  expect_last_is "scratch=$r"
  case "$r" in
    "$dir/tmp dir/tbf-scratch-$RID_A."??????) ;;
    *) __ok=0; __why="${__why}unexpected root path: $r\n" ;;
  esac
  want="$(record_body "$RID_A" "$r" "$dir/.git")"
  [ "$(cat "$r/.tbf-scratch-root" 2>/dev/null)" = "$want" ] || { __ok=0; __why="${__why}marker content wrong\n"; }
  cmp -s "$r/.tbf-scratch-root" "$(record_of "$dir" "$RID_A")" || { __ok=0; __why="${__why}record differs from marker\n"; }
}

# mutant:742-reuse-skipped — a second start makes a second root.
case_scratch_start_twice() {
  local dir r
  dir="$(mk_scratch scratch-twice)"
  make_root "$dir" "$RID_A"; r="$made"
  run_scratch "$dir" start "$RID_A"
  expect_rc 0
  expect_stdout_is "scratch=$r"
  [ "$(find "$dir/tmp dir" -mindepth 1 -maxdepth 1 | wc -l | tr -d ' ')" = "1" ] ||
    { __ok=0; __why="${__why}more than one root after two starts\n"; }
}

# mutant:742-reuse-unchecked — start hands back its recorded root without checking it.
case_scratch_reuse_refused() {
  local dir r before
  dir="$(mk_scratch scratch-reuse-refused)"
  make_root "$dir" "$RID_A"; r="$made"
  rm "$r/.tbf-scratch-root"
  before="$(tree_of "$dir")"
  run_scratch "$dir" start "$RID_A"
  expect_rc 1
  expect_stdout_is "kept run-id=$RID_A reason=marker path=$r"
  expect_unchanged "$before" "$(tree_of "$dir")" "a refused reuse"
}

# mutant:742-gone-own-reused — start does not notice that its own root is gone.
# mutant:742-gone-sweep — the sweep does not drop the record of a root that is gone.
# mutant:742-gone-end — end does not treat a path that no longer exists as no root.
case_scratch_gone() {
  local dir r
  dir="$(mk_scratch scratch-gone)"
  make_root "$dir" "$RID_B"; r="$made"
  rm -r "$r"
  make_root "$dir" "$RID_A"
  expect_stdout_is "scratch=$made"
  expect_gone "$(record_of "$dir" "$RID_B")"
  r="$made"
  rm -r "$r"
  make_root "$dir" "$RID_A"
  expect_rc 0
  [ "$made" != "$r" ] || { __ok=0; __why="${__why}a gone root's path was handed out again\n"; }
  rm -r "$made"
  run_scratch "$dir" end "$RID_A"
  expect_rc 0
  expect_stdout_is "removed=none"
  expect_gone "$(record_of "$dir" "$RID_A")"
}

# mutant:742-lock-start — start no longer requires the lock.
# mutant:742-lock-end — end no longer requires the lock.
case_scratch_lock_required() {
  local dir sub state before
  dir="$(mk_scratch scratch-lock)"
  make_root "$dir" "$RID_A"
  for state in free other; do
    rm -rf "$(lockdir_of "$dir")"
    [ "$state" = free ] || hold_lock "$dir" "$RID_B"
    for sub in start end; do
      before="$(tree_of "$dir")"
      run_scratch "$dir" "$sub" "$RID_A"
      expect_rc 3
      expect_stdout_is ""
      expect_err "not held by run $RID_A"
      expect_unchanged "$before" "$(tree_of "$dir")" "$sub with a $state lock"
    done
  done
}

# mutant:742-no-chmod-retry — the second pass runs without granting rwx first.
# mutant:742-chmod-skips-root — the rwx grant leaves out the root itself.
# mutant:742-record-kept — a removed root's record stays.
# mutant:742-leftover-unlisted — what is left is never listed, so the retry never runs.
case_scratch_end() {
  local dir r re
  dir="$(mk_scratch scratch-end)"
  make_root "$dir" "$RID_A"; r="$made"
  mkdir -p "$r/a/b/c" "$r/ro/inner" "$r/a/.hidden"
  printf 'x' > "$r/a/b/c/file"
  printf 'x' > "$r/ro/inner/file"
  printf 'x' > "$r/a/.tbf-scratch-root"
  chmod a-w "$r/ro/inner" "$r/ro" "$r"
  run_scratch "$dir" end "$RID_A"
  expect_rc 0
  expect_no_stderr
  re="^removed run-id=$RID_A freed-kb=[0-9]+ path="
  [[ "$lock_stdout" =~ $re ]] || { __ok=0; __why="${__why}removed line wrong: $lock_stdout\n"; }
  case "$lock_stdout" in *" path=$r") ;; *) __ok=0; __why="${__why}removed line lacks the path\n" ;; esac
  expect_gone "$r"
  expect_gone "$(record_of "$dir" "$RID_A")"
}

# mutant:742-end-none-status — end with no root exits non-zero.
case_scratch_end_none() {
  local dir
  dir="$(mk_scratch scratch-end-none)"
  hold_lock "$dir" "$RID_A"
  run_scratch "$dir" end "$RID_A"
  expect_rc 0
  expect_no_stderr
  expect_stdout_is "removed=none"
}

# mutant:742-keep-days-short — the keep limit is two days.
case_scratch_next_day() {
  local dir r hours
  for hours in 24 70; do
    dir="$(mk_scratch "scratch-next-day-$hours")"
    make_root "$dir" "$RID_A"; r="$made"
    printf 'x' > "$r/file"
    age_run "$dir" "$RID_A" "$r" "$hours"
    make_root "$dir" "$RID_B"
    expect_rc 0
    expect_stdout_is "kept run-id=$RID_A reason=recent path=$r
scratch=$made"
    expect_exists "$r/file"
  done
}

# mutant:742-keep-days-long — the keep limit is four days.
# mutant:742-freed-zero — the removed line does not report the measured size.
# mutant:742-freed-constant — the removed line reports a constant size.
case_scratch_expired() {
  local dir r hours line
  for hours in 74 96; do
    dir="$(mk_scratch "scratch-expired-$hours")"
    make_root "$dir" "$RID_A"; r="$made"
    head -c 65536 /dev/zero | tr '\0' 'x' > "$r/file"
    age_run "$dir" "$RID_A" "$r" "$hours"
    make_root "$dir" "$RID_B"
    expect_rc 0
    line="$(printf '%s\n' "$lock_stdout" | sed -n "s/^removed run-id=$RID_A freed-kb=\([0-9]*\) path=.*/\1/p")"
    [ -n "$line" ] && [ "$line" -ge 64 ] || { __ok=0; __why="${__why}no removed line with freed-kb of 64 or more: $lock_stdout\n"; }
    expect_out " path=$r"
    expect_last_is "scratch=$made"
    expect_gone "$r"
    expect_gone "$(record_of "$dir" "$RID_A")"
  done
}

# mutant:742-root-mtime-ignored — only the journal's mtime decides the age.
case_scratch_root_recent() {
  local dir r
  dir="$(mk_scratch scratch-root-recent)"
  make_root "$dir" "$RID_A"; r="$made"
  age_run "$dir" "$RID_A" "$r" 96
  age_path "$r" 1
  make_root "$dir" "$RID_B"
  expect_out "kept run-id=$RID_A reason=recent path=$r"
  expect_exists "$r/.tbf-scratch-root"
}

# mutant:742-journal-mtime-ignored — only the root's mtime decides the age.
case_scratch_journal_recent() {
  local dir r
  dir="$(mk_scratch scratch-journal-recent)"
  make_root "$dir" "$RID_A"; r="$made"
  age_run "$dir" "$RID_A" "$r" 96
  age_path "$(journal_of "$dir" "$RID_A")" 1
  make_root "$dir" "$RID_B"
  expect_out "kept run-id=$RID_A reason=recent path=$r"
  expect_exists "$r/.tbf-scratch-root"
}

# mutant:742-age-error-old — an age test that errors counts as old.
case_scratch_age_unreadable() {
  local dir r
  dir="$(mk_scratch scratch-age-unreadable)"
  make_root "$dir" "$RID_A"; r="$made"
  age_run "$dir" "$RID_A" "$r" 96
  mkdir -p "$dir/.shim"
  {
    printf '#!%s\n' "$bash_bin"
    printf '%s\n' 'case " $* " in *" -mmin "*) exit 1 ;; esac'
    printf 'exec "%s" "$@"\n' "$real_find"
  } > "$dir/.shim/find"
  chmod +x "$dir/.shim/find"
  scratch_shim="$dir/.shim"
  make_root "$dir" "$RID_B"
  expect_out "kept run-id=$RID_A reason=recent path=$r"
  expect_exists "$r/.tbf-scratch-root"
}

# mutant:742-sweeps-own — the sweep no longer skips the calling run's own root.
case_scratch_own_old() {
  local dir r
  dir="$(mk_scratch scratch-own-old)"
  make_root "$dir" "$RID_A"; r="$made"
  printf 'x' > "$r/file"
  age_run "$dir" "$RID_A" "$r" 96
  run_scratch "$dir" start "$RID_A"
  expect_rc 0
  expect_stdout_is "scratch=$r"
  expect_exists "$r/file"
}

# mutant:742-sweeps-temp-folder — the sweep also reaches roots it has no record of.
case_scratch_other_checkout() {
  local one two r
  one="$(mk_scratch scratch-other-one)"
  two="$(mk_scratch scratch-other-two)"
  scratch_tmpdir="$one/tmp dir"
  make_root "$two" "$RID_A"; r="$made"
  age_run "$two" "$RID_A" "$r" 96
  make_root "$one" "$RID_B"
  expect_rc 0
  expect_stdout_is "scratch=$made"
  expect_exists "$r/.tbf-scratch-root"
  expect_exists "$(record_of "$two" "$RID_A")"
}

# mutant:742-end-refusal-status — end exits 0 after refusing to remove.
# mutant:742-marker-unchecked — the marker is not looked at before removal.
case_scratch_marker_missing() {
  local dir r
  dir="$(mk_scratch scratch-marker-missing)"
  make_root "$dir" "$RID_A"; r="$made"
  printf 'x' > "$r/file"
  rm "$r/.tbf-scratch-root"
  refused_end "$dir" marker "$r"
}

# mutant:742-marker-content — the marker's content is not compared with the record.
# mutant:742-marker-no-gitdir — a marker with no git-dir line is reported as other-checkout.
case_scratch_marker_wrong() {
  local dir r
  dir="$(mk_scratch scratch-marker-wrong)"
  make_root "$dir" "$RID_A"; r="$made"
  printf 'x' > "$r/file"
  printf 'something else\n' > "$r/.tbf-scratch-root"
  refused_end "$dir" marker "$r"
}

# mutant:742-marker-link — a symlinked marker is followed.
case_scratch_marker_link() {
  local dir r
  dir="$(mk_scratch scratch-marker-link)"
  make_root "$dir" "$RID_A"; r="$made"
  printf 'x' > "$r/file"
  cp "$r/.tbf-scratch-root" "$dir/copy"
  rm "$r/.tbf-scratch-root"
  ln -s "$dir/copy" "$r/.tbf-scratch-root"
  refused_end "$dir" marker "$r"
}

# mutant:742-link-unchecked — neither link test runs.
case_scratch_root_link() {
  local dir r
  dir="$(mk_scratch scratch-root-link)"
  make_root "$dir" "$RID_A"; r="$made"
  printf 'x' > "$r/file"
  mv "$r" "$dir/moved"
  ln -s "$dir/moved" "$r"
  refused_end "$dir" link "$r"
}

# mutant:742-parent-link — the physical path inside the root is not compared with the record.
case_scratch_parent_link() {
  local dir r
  dir="$(mk_scratch scratch-parent-link)"
  make_root "$dir" "$RID_A"; r="$made"
  printf 'x' > "$r/file"
  mv "$dir/tmp dir" "$dir/tmp real"
  ln -s "$dir/tmp real" "$dir/tmp dir"
  refused_end "$dir" link "$r"
}

# mutant:742-delete-follows-links — the removal empties what a link points at.
# mutant:742-chmod-follows-links — the rwx grant walks through links.
# mutant:742-chmod-non-dirs — the rwx grant reaches a link itself, and so the file it points at.
case_scratch_link_inside() {
  local dir r before mode
  dir="$(mk_scratch scratch-link-inside)"
  make_root "$dir" "$RID_A"; r="$made"
  mkdir -p "$dir/outside/sub" "$r/a" "$r/ro"
  printf 'keep' > "$dir/outside/file"
  printf 'keep' > "$dir/outside/sub/file"
  # A link in a read-only folder survives the first pass, so the rwx grant meets it.
  ln -s "$dir/outside" "$r/ro/to-folder"
  printf 'keep' > "$dir/outside-readonly"
  chmod 440 "$dir/outside-readonly"
  ln -s "$dir/outside-readonly" "$r/ro/to-readonly-file"
  chmod a-w "$r/ro"
  mode="$(ls -l "$dir/outside-readonly" | cut -c1-10)"
  printf 'keep' > "$dir/outside-file"
  ln -s "$dir/outside" "$r/a/to-folder"
  ln -s "$dir/outside-file" "$r/to-file"
  chmod a-w "$dir/outside/sub"
  before="$(tree_of "$dir/outside" "$dir/outside-file"; ls -ld "$dir/outside/sub" | cut -c1-10)"
  run_scratch "$dir" end "$RID_A"
  expect_rc 0
  expect_gone "$r"
  expect_unchanged "$before" "$(tree_of "$dir/outside" "$dir/outside-file"; ls -ld "$dir/outside/sub" | cut -c1-10)" \
    "removing a root that links out"
  [ "$(ls -l "$dir/outside-readonly" | cut -c1-10)" = "$mode" ] ||
    { __ok=0; __why="${__why}the mode of a file linked from a read-only folder changed\n"; }
  chmod u+w "$dir/outside/sub"
}

# forge_root DIR RECORDEDPATH REALDIR — a record and a marker that agree with each other, naming
# RECORDEDPATH for RID_A, with the marker in REALDIR.
forge_root() {
  mkdir -p "$1/.git/trail-blazer/scratch" "$3"
  record_body "$RID_A" "$2" "$1/.git" > "$(record_of "$1" "$RID_A")"
  cp "$(record_of "$1" "$RID_A")" "$3/.tbf-scratch-root"
  printf 'x' > "$3/file"
}

# mutant:742-name-unchecked — any last path part is accepted.
# mutant:742-suffix-charset — the six-character suffix may hold anything.
# mutant:742-relative-path — a relative recorded path is accepted.
case_scratch_name_mismatch() {
  local dir name n=0
  for name in "other-$RID_A.abcdef" "tbf-scratch-$RID_B.abcdef" "tbf-scratch-$RID_A.abcde" \
    "tbf-scratch-$RID_A.abcdefg" "tbf-scratch-$RID_A.abc-ef"; do
    n=$((n + 1))
    dir="$(mk_scratch "scratch-name-$n")"
    hold_lock "$dir" "$RID_A"
    forge_root "$dir" "$dir/tmp dir/$name" "$dir/tmp dir/$name"
    refused_end "$dir" bad-name "$dir/tmp dir/$name"
  done
  dir="$(mk_scratch scratch-name-relative)"
  hold_lock "$dir" "$RID_A"
  forge_root "$dir" "tmp dir/tbf-scratch-$RID_A.abcdef" "$dir/tmp dir/tbf-scratch-$RID_A.abcdef"
  refused_end "$dir" bad-name "tmp dir/tbf-scratch-$RID_A.abcdef"
}

# mutant:742-record-not-exact — the record's other lines are not compared.
# mutant:742-record-link — a symlinked record is followed.
# mutant:742-record-dir-link — a symlinked record directory is followed.
# mutant:742-record-control — a recorded path holding a control character is accepted.
# mutant:742-gitdir-relative — a git-dir line that is not an absolute path is accepted as one.
# mutant:742-gitdir-control — a git-dir line holding a control character is accepted as one.
case_scratch_record_tampered() {
  local dir r rec variant
  for variant in extra-line wrong-run-id control-char gitdir-missing gitdir-relative gitdir-control link dir-link; do
    dir="$(mk_scratch "scratch-record-$variant")"
    make_root "$dir" "$RID_A"; r="$made"
    printf 'x' > "$r/file"
    rec="$(record_of "$dir" "$RID_A")"
    case "$variant" in
      extra-line)
        printf 'extra=1\n' >> "$rec"; cp "$rec" "$r/.tbf-scratch-root" ;;
      wrong-run-id)
        record_body "$RID_B" "$r" "$dir/.git" > "$rec"
        cp "$rec" "$r/.tbf-scratch-root" ;;
      control-char)
        record_body "$RID_A" "$r	" "$dir/.git" > "$rec"
        cp "$rec" "$r/.tbf-scratch-root" ;;
      gitdir-missing)
        printf 'trail-blazer-flow scratch root v1\nrun-id=%s\npath=%s\n' "$RID_A" "$r" > "$rec"
        cp "$rec" "$r/.tbf-scratch-root" ;;
      gitdir-relative)
        record_body "$RID_A" "$r" ".git" > "$rec"
        cp "$rec" "$r/.tbf-scratch-root" ;;
      gitdir-control)
        record_body "$RID_A" "$r" "$dir/.git	" > "$rec"
        cp "$rec" "$r/.tbf-scratch-root" ;;
      link)
        mv "$rec" "$dir/record-copy"; ln -s "$dir/record-copy" "$rec" ;;
      dir-link)
        mv "$dir/.git/trail-blazer/scratch" "$dir/records"
        ln -s "$dir/records" "$dir/.git/trail-blazer/scratch" ;;
    esac
    refused_end "$dir" bad-record unknown
  done
}

# mutant:742-scratchdir-link-start — start writes a record through a symlinked record directory.
case_scratch_record_dir_link_start() {
  local dir before
  dir="$(mk_scratch scratch-recdir-start)"
  hold_lock "$dir" "$RID_A"
  mkdir -p "$dir/elsewhere"
  ln -s "$dir/elsewhere" "$dir/.git/trail-blazer/scratch"
  before="$(tree_of "$dir")"
  run_scratch "$dir" start "$RID_A"
  expect_rc 1
  expect_stdout_is ""
  expect_err "is a symlink"
  expect_unchanged "$before" "$(tree_of "$dir")" "a start with a symlinked record directory"
}

# mutant:742-worktree-unchecked — the worktree check is skipped.
# mutant:742-worktree-at-root — a worktree at the root itself is not seen.
# mutant:742-worktree-raw — only the resolved path of a listed worktree is compared.
# mutant:742-worktree-resolved — only the listed path of a worktree is compared.
case_scratch_worktree_inside() {
  local dir r variant
  for variant in under at deleted linked; do
    dir="$(mk_scratch "scratch-wt-$variant")"
    make_root "$dir" "$RID_A"; r="$made"
    case "$variant" in
      under) git -C "$dir" worktree add -q "$r/sub/wt" -b "wt-$variant" ;;
      at)
        rm "$r/.tbf-scratch-root"
        git -C "$dir" worktree add -q "$r" -b "wt-$variant"
        cp "$(record_of "$dir" "$RID_A")" "$r/.tbf-scratch-root" ;;
      deleted)
        git -C "$dir" worktree add -q "$r/wt" -b "wt-$variant"
        rm -r "$r/wt" ;;
      linked)
        git -C "$dir" worktree add -q "$dir/wt" -b "wt-$variant"
        mv "$dir/wt" "$r/wt"
        ln -s "$r/wt" "$dir/wt" ;;
    esac
    refused_end "$dir" worktree "$r"
    if [ "$variant" = under ]; then
      git -C "$dir" worktree remove "$r/sub/wt"
      run_scratch "$dir" end "$RID_A"
      expect_rc 0
      expect_gone "$r"
    fi
  done
}

# mutant:742-worktree-list-error — a worktree listing that fails counts as empty.
case_scratch_worktree_unlisted() {
  local dir r
  dir="$(mk_scratch scratch-wt-unlisted)"
  make_root "$dir" "$RID_A"; r="$made"
  printf 'x' > "$r/file"
  mkdir -p "$dir/.shim"
  {
    printf '#!%s\n' "$bash_bin"
    printf '%s\n' 'case "${1:-}" in worktree) exit 128 ;; esac'
    printf 'exec "%s" "$@"\n' "$real_git"
  } > "$dir/.shim/git"
  chmod +x "$dir/.shim/git"
  scratch_shim="$dir/.shim"
  refused_end "$dir" worktree "$r"
}

# mk_find_shim DIR — a find whose -delete does nothing and exits 0, as macOS find does after a
# failed delete; every other find call is the real one.
mk_find_shim() {
  mkdir -p "$1/.shim"
  {
    printf '#!%s\n' "$bash_bin"
    printf '%s\n' 'case " $* " in *" -delete "*) exit 0 ;; esac'
    printf 'exec "%s" "$@"\n' "$real_find"
  } > "$1/.shim/find"
  chmod +x "$1/.shim/find"
}

case_scratch_undeletable() {
  local dir r rec
  dir="$(mk_scratch scratch-undeletable)"
  make_root "$dir" "$RID_A"; r="$made"
  printf 'x' > "$r/file"
  rec="$(record_of "$dir" "$RID_A")"
  mk_find_shim "$dir"
  scratch_shim="$dir/.shim"
  run_scratch "$dir" end "$RID_A"
  expect_rc 1
  expect_stdout_is "kept run-id=$RID_A reason=undeletable path=$r"
  expect_exists "$r/file"
  cmp -s "$rec" "$r/.tbf-scratch-root" || { __ok=0; __why="${__why}marker or record not kept\n"; }
  scratch_shim=""
  run_scratch "$dir" end "$RID_A"
  expect_rc 0
  expect_gone "$r"
  expect_gone "$rec"
}

# mutant:742-marker-not-restored — a failed rmdir leaves the root without its marker.
case_scratch_rmdir_fails() {
  local dir r rec
  dir="$(mk_scratch scratch-rmdir-fails)"
  make_root "$dir" "$RID_A"; r="$made"
  rec="$(record_of "$dir" "$RID_A")"
  mkdir -p "$dir/.shim"
  printf '#!%s\nexit 1\n' "$bash_bin" > "$dir/.shim/rmdir"
  chmod +x "$dir/.shim/rmdir"
  scratch_shim="$dir/.shim"
  run_scratch "$dir" end "$RID_A"
  expect_rc 1
  expect_stdout_is "kept run-id=$RID_A reason=undeletable path=$r"
  cmp -s "$rec" "$r/.tbf-scratch-root" || { __ok=0; __why="${__why}marker or record not kept\n"; }
  scratch_shim=""
  run_scratch "$dir" end "$RID_A"
  expect_rc 0
  expect_gone "$r"
}

# mutant:742-sweep-status — a root the sweep keeps fails start.
case_scratch_sweep_problem() {
  local dir r1 r2 r3
  dir="$(mk_scratch scratch-sweep-problem)"
  make_root "$dir" "$RID_A"; r1="$made"
  make_root "$dir" "$RID_C"; r2="$made"
  rm "$r1/.tbf-scratch-root"
  printf 'extra=1\n' >> "$(record_of "$dir" "$RID_C")"
  age_run "$dir" "$RID_A" "$r1" 120
  make_root "$dir" "$RID_B"; r3="$made"
  expect_rc 0
  expect_stdout_is "kept run-id=$RID_A reason=marker path=$r1
kept run-id=$RID_C reason=bad-record path=unknown
scratch=$r3"
  expect_exists "$r1"
  expect_exists "$r2/.tbf-scratch-root"
}

# mutant:742-private-gitdir — a linked worktree looks in its own git dir, not the common one.
case_scratch_shared_worktree() {
  local dir r
  dir="$(mk_scratch scratch-shared)"
  git -C "$dir" worktree add -q "$dir/linked" -b linked
  hold_lock "$dir" "$RID_A"
  mkdir -p "$dir/linked/home"
  scratch_tmpdir="$dir/tmp dir"
  run_scratch "$dir/linked" start "$RID_A"
  expect_rc 0
  r="$(scratch_path)"
  expect_exists "$r/.tbf-scratch-root"
  expect_exists "$(record_of "$dir" "$RID_A")"
  run_scratch "$dir" end "$RID_A"
  expect_rc 0
  expect_gone "$r"
}

# mutant:742-status-measures-invalid — a root that fails a check is measured anyway.
# mutant:742-status-total — the total leaves the sizes out.
case_scratch_status() {
  local dir r1 r2 r3 before size
  dir="$(mk_scratch scratch-status)"
  hold_lock "$dir" "$RID_A"
  run_scratch "$dir" status
  expect_rc 0
  expect_stdout_is "roots=0 total-kb=0"
  make_root "$dir" "$RID_A"; r1="$made"
  make_root "$dir" "$RID_B"; r2="$made"
  make_root "$dir" "$RID_C"; r3="$made"
  head -c 65536 /dev/zero | tr '\0' 'x' > "$r1/file"
  rm "$r2/.tbf-scratch-root"
  rm -r "$r3"
  rm -rf "$(lockdir_of "$dir")"
  before="$(tree_of "$dir")"
  run_scratch "$dir" status
  expect_rc 0
  expect_no_stderr
  size="$(printf '%s\n' "$lock_stdout" | sed -n "s/^root run-id=$RID_A size-kb=\([0-9]*\) .*/\1/p")"
  [ -n "$size" ] && [ "$size" -ge 64 ] || { __ok=0; __why="${__why}size of the good root: '$size'\n"; }
  expect_stdout_is "root run-id=$RID_A size-kb=$size path=$r1
root run-id=$RID_B size-kb=unknown path=$r2
root run-id=$RID_C size-kb=0 path=$r3
roots=3 total-kb=$size"
  expect_unchanged "$before" "$(tree_of "$dir")" "status"
}

# mutant:742-usage-stdout — a usage error prints its usage on stdout.
case_scratch_usage() {
  local dir args
  dir="$(mk_scratch scratch-usage)"
  hold_lock "$dir" "$RID_A"
  for args in "" "bogus" "start" "end" "start not-a-run-id" "end $RID_A extra" "status extra"; do
    # Unquoted on purpose: each entry is a whole argument list.
    run_scratch "$dir" $args
    expect_rc 2
    expect_stdout_is ""
    expect_err "usage: harness-scratch.sh start <run-id>"
  done
  run_scratch "$dir" --help
  expect_rc 0
  expect_out "usage: harness-scratch.sh start <run-id>"
  expect_no_stderr
  mkdir -p "$tmpbase/scratch-nogit/home"
  GIT_CEILING_DIRECTORIES="$tmpbase" run_scratch "$tmpbase/scratch-nogit" status
  expect_rc 2
  expect_err "not inside a git repository"
}

# mutant:742-control-path — a root whose path holds a control character is accepted.
# mutant:742-write-failure-root — a start that cannot write its record leaves the root behind.
case_scratch_bad_tmpdir() {
  local dir tab_dir
  dir="$(mk_scratch scratch-bad-tmpdir)"
  hold_lock "$dir" "$RID_A"
  scratch_tmpdir="$dir/no-such-folder"
  run_scratch "$dir" start "$RID_A"
  expect_rc 1
  expect_stdout_is ""
  expect_err "could not create the scratch root"
  expect_gone "$(record_of "$dir" "$RID_A")"
  tab_dir="$dir/tab	dir"
  mkdir -p "$tab_dir"
  scratch_tmpdir="$tab_dir"
  run_scratch "$dir" start "$RID_A"
  expect_rc 1
  expect_stdout_is ""
  expect_gone "$(record_of "$dir" "$RID_A")"
  [ -z "$(find "$tab_dir" -mindepth 1)" ] || { __ok=0; __why="${__why}a root was left under the tab folder\n"; }
  scratch_tmpdir=""
  mkdir -p "$dir/.git/trail-blazer/scratch"
  chmod a-w "$dir/.git/trail-blazer/scratch"
  run_scratch "$dir" start "$RID_A"
  chmod u+w "$dir/.git/trail-blazer/scratch"
  expect_rc 1
  expect_stdout_is ""
  [ -z "$(find "$dir/tmp dir" -mindepth 1)" ] || { __ok=0; __why="${__why}a root was left after a failed write\n"; }
}

# copy_checkout DIR NAME — a `cp -Rp` copy of a fixture checkout, its records and lock included.
copy_checkout() { cp -Rp "$1" "$tmpbase/$2" && printf '%s' "$tmpbase/$2"; }

# mutant:742-other-checkout-unchecked — a record made under another git common dir is accepted.
# mutant:742-other-checkout-gone — another checkout's record is dropped when its path is gone.
case_scratch_copied_sweep() {
  local dir copy r gone
  dir="$(mk_scratch scratch-copied-sweep)"
  make_root "$dir" "$RID_C"; gone="$made"
  make_root "$dir" "$RID_A"; r="$made"
  printf 'x' > "$r/file"
  age_run "$dir" "$RID_A" "$r" 120
  rm -r "$gone"
  copy="$(copy_checkout "$dir" scratch-copied-sweep-copy)"
  scratch_tmpdir="$dir/tmp dir"
  make_root "$copy" "$RID_B"
  expect_rc 0
  expect_stdout_is "kept run-id=$RID_A reason=other-checkout path=$r
kept run-id=$RID_C reason=other-checkout path=$gone
scratch=$made"
  expect_exists "$r/file"
  expect_exists "$(record_of "$copy" "$RID_A")"
  expect_exists "$(record_of "$copy" "$RID_C")"
}

case_scratch_copied_end() {
  local dir copy r before state line
  dir="$(mk_scratch scratch-copied-end)"
  make_root "$dir" "$RID_A"; r="$made"
  printf 'x' > "$r/file"
  copy="$(copy_checkout "$dir" scratch-copied-end-copy)"
  scratch_tmpdir="$dir/tmp dir"
  line="kept run-id=$RID_A reason=other-checkout path=$r"
  for state in there gone; do
    [ "$state" = there ] || rm -r "$r"
    before="$(tree_of "$dir" "$copy")"
    run_scratch "$copy" end "$RID_A"
    expect_rc 1
    expect_stdout_is "$line"
    run_scratch "$copy" start "$RID_A"
    expect_rc 1
    expect_stdout_is "$line"
    run_scratch "$copy" status
    expect_rc 0
    expect_stdout_is "root run-id=$RID_A size-kb=unknown path=$r
roots=1 total-kb=0"
    expect_unchanged "$before" "$(tree_of "$dir" "$copy")" "a copied checkout ($state)"
  done
}

# mutant:742-other-checkout-marker — a marker naming another git common dir is only `marker`.
case_scratch_marker_other_checkout() {
  local dir r
  dir="$(mk_scratch scratch-marker-other)"
  make_root "$dir" "$RID_A"; r="$made"
  printf 'x' > "$r/file"
  record_body "$RID_A" "$r" "$tmpbase/elsewhere/.git" > "$r/.tbf-scratch-root"
  refused_end "$dir" other-checkout "$r"
}

# mutant:742-common-control — a root is made for a checkout whose path holds a control character.
# The temp folder is outside that path, so only the common dir holds the character.
case_scratch_gitdir_control() {
  local dir before
  dir="$(mk_scratch "scratch-tab	repo")"
  hold_lock "$dir" "$RID_A"
  scratch_tmpdir="$tmpbase/scratch-tab-repo-tmp"
  mkdir -p "$scratch_tmpdir"
  before="$(tree_of "$dir" "$scratch_tmpdir")"
  run_scratch "$dir" start "$RID_A"
  expect_rc 1
  expect_stdout_is ""
  expect_err "the git common dir's path holds a control character"
  expect_unchanged "$before" "$(tree_of "$dir" "$scratch_tmpdir")" "a refused start"
}

# mutant:742-nested-unchecked — a root holding another recorded root is removed.
# The caller's new root, made with TMPDIR inside its own expired one.
case_scratch_nested_own() {
  local dir r inner
  dir="$(mk_scratch scratch-nested-own)"
  make_root "$dir" "$RID_A"; r="$made"
  mkdir "$r/sub"
  age_run "$dir" "$RID_A" "$r" 120
  scratch_tmpdir="$r/sub"
  make_root "$dir" "$RID_B"; inner="$made"
  expect_rc 0
  expect_stdout_is "kept run-id=$RID_A reason=nested path=$r
scratch=$inner"
  expect_exists "$inner/.tbf-scratch-root"
}

# mutant:742-nested-under — only a record naming the root itself counts.
# Another run's recent root inside an expired one: kept by the sweep, and by `end`.
case_scratch_nested_other() {
  local dir r inner
  dir="$(mk_scratch scratch-nested-other)"
  make_root "$dir" "$RID_A"; r="$made"
  mkdir "$r/sub"
  scratch_tmpdir="$r/sub"
  make_root "$dir" "$RID_C"; inner="$made"
  scratch_tmpdir=""
  age_run "$dir" "$RID_A" "$r" 120
  make_root "$dir" "$RID_B"
  expect_rc 0
  expect_stdout_is "kept run-id=$RID_A reason=nested path=$r
kept run-id=$RID_C reason=recent path=$inner
scratch=$made"
  expect_exists "$inner/.tbf-scratch-root"
  hold_lock "$dir" "$RID_A"
  refused_end "$dir" nested "$r"
}

# mutant:742-nested-at — a record naming the root itself does not count.
# mutant:742-nested-good-records-only — only records that read as one are compared.
# mutant:742-nested-third-line — only a path on the third line is compared.
case_scratch_nested_bad_record() {
  local dir r variant
  for variant in at under; do
    dir="$(mk_scratch "scratch-nested-record-$variant")"
    make_root "$dir" "$RID_A"; r="$made"
    printf 'x' > "$r/file"
    case "$variant" in
      at) printf 'path=%s\n' "$r" > "$(record_of "$dir" "$RID_C")" ;;
      under) printf 'junk\npath=%s/sub\n' "$r" > "$(record_of "$dir" "$RID_C")" ;;
    esac
    refused_end "$dir" nested "$r"
  done
}

# mutant:742-nested-prefix — a sibling whose name only starts with the root's counts as inside it.
case_scratch_nested_sibling() {
  local dir r
  dir="$(mk_scratch scratch-nested-sibling)"
  make_root "$dir" "$RID_A"; r="$made"
  record_body "$RID_C" "${r}x" "$dir/.git" > "$(record_of "$dir" "$RID_C")"
  run_scratch "$dir" end "$RID_A"
  expect_rc 0
  expect_gone "$r"
}

# mutant:742-nested-special-file — a record that is no regular file is read.
# The writer is released only by a reader, who is then handed a path inside the root.
case_scratch_nested_fifo() {
  local dir r fifo writer
  dir="$(mk_scratch scratch-nested-fifo)"
  make_root "$dir" "$RID_A"; r="$made"
  fifo="$(record_of "$dir" "$RID_C")"
  mkfifo "$fifo"
  "$bash_bin" -c 'printf "path=%s/sub\n" "$1" > "$2"' _ "$r" "$fifo" &
  writer=$!
  run_scratch "$dir" end "$RID_A"
  kill "$writer" 2>/dev/null
  wait "$writer" 2>/dev/null
  expect_rc 0
  expect_gone "$r"
}

# mutant:742-gone-unsearchable — below a folder without search permission counts as gone.
# mutant:742-gone-non-directory — below a file counts as gone.
# mutant:742-gone-dangling — the walk passes over a dangling link.
# The permission part needs a non-root user, like the suite's other permission fixtures.
case_scratch_unreachable_end() {
  local dir r rec state
  dir="$(mk_scratch scratch-unreachable-end)"
  make_root "$dir" "$RID_A"; r="$made"
  printf 'x' > "$r/file"
  rec="$(record_of "$dir" "$RID_A")"
  for state in unsearchable file dangling; do
    case "$state" in
      unsearchable) chmod 000 "$dir/tmp dir" ;;
      file)
        mv "$dir/tmp dir" "$dir/tmp real"
        printf 'x' > "$dir/tmp dir"
        chmod 755 "$dir/tmp dir" ;;
      dangling)
        rm "$dir/tmp dir"
        ln -s "$dir/nowhere" "$dir/tmp dir" ;;
    esac
    run_scratch "$dir" end "$RID_A"
    expect_rc 1
    expect_stdout_is "kept run-id=$RID_A reason=link path=$r"
    run_scratch "$dir" status
    expect_stdout_is "root run-id=$RID_A size-kb=unknown path=$r
roots=1 total-kb=0"
    expect_exists "$rec"
    [ "$state" != unsearchable ] || chmod 755 "$dir/tmp dir"
  done
  expect_exists "$dir/tmp real/${r##*/}/file"
}

# mutant:742-sweep-unreachable-recent — the sweep ages a root it cannot reach and calls it recent.
case_scratch_unreachable_sweep() {
  local dir r
  dir="$(mk_scratch scratch-unreachable-sweep)"
  mkdir -p "$dir/old tmp"
  scratch_tmpdir="$dir/old tmp"
  make_root "$dir" "$RID_A"; r="$made"
  printf 'x' > "$r/file"
  scratch_tmpdir=""
  chmod 000 "$dir/old tmp"
  make_root "$dir" "$RID_B"
  chmod 755 "$dir/old tmp"
  expect_rc 0
  expect_stdout_is "kept run-id=$RID_A reason=link path=$r
scratch=$made"
  expect_exists "$r/file"
  expect_exists "$(record_of "$dir" "$RID_A")"
}

# mutant:742-gone-one-level — only the root's own parent is looked at.
# A temp folder that was itself deleted still leaves its roots gone, for the sweep and for `end`.
case_scratch_temp_gone() {
  local dir
  dir="$(mk_scratch scratch-temp-gone)"
  scratch_tmpdir="$dir/old/tmp"
  mkdir -p "$scratch_tmpdir"
  make_root "$dir" "$RID_C"
  make_root "$dir" "$RID_A"
  rm -r "$dir/old"
  run_scratch "$dir" end "$RID_A"
  expect_rc 0
  expect_stdout_is "removed=none"
  expect_gone "$(record_of "$dir" "$RID_A")"
  scratch_tmpdir=""
  make_root "$dir" "$RID_B"
  expect_rc 0
  expect_stdout_is "scratch=$made"
  expect_gone "$(record_of "$dir" "$RID_C")"
}

# mk_pwd_shim DIR PATTERN STATUS — a `pwd` that prints nothing and exits STATUS inside a directory
# matching PATTERN, and is the real one everywhere else.
mk_pwd_shim() {
  mkdir -p "$1/.shim"
  {
    printf '#!%s\n' "$bash_bin"
    printf 'case "$(pwd -P)" in %s) exit %s ;; esac\n' "$2" "$3"
    printf 'exec "%s" "$@"\n' "$real_pwd"
  } > "$1/.shim/pwd"
  chmod +x "$1/.shim/pwd"
}

# mutant:742-pwd-builtin — every physical path comes from the shell built-in.
# mutant:742-pwd-empty-accepted — a `pwd` that prints nothing counts as having answered.
# mutant:742-pwd-worktree-failure — a listed worktree that cannot be resolved counts as elsewhere.
# The system's `pwd` is the one asked, on any disk, and each place fails safe when it gives nothing.
case_scratch_pwd_unusable() {
  local dir r status sub before
  for status in 1 0; do
    dir="$(mk_scratch "scratch-pwd-$status")"
    hold_lock "$dir" "$RID_A"

    mk_pwd_shim "$dir" '*/.git' "$status"
    scratch_shim="$dir/.shim"
    before="$(tree_of "$dir")"
    for sub in "start $RID_A" status; do
      # Unquoted on purpose: each entry is a whole argument list.
      run_scratch "$dir" $sub
      expect_rc 2
      expect_stdout_is ""
      expect_err "could not resolve the git common dir"
    done
    expect_unchanged "$before" "$(tree_of "$dir")" "no common dir path"

    mk_pwd_shim "$dir" '*/tbf-scratch-*' "$status"
    run_scratch "$dir" start "$RID_A"
    expect_rc 1
    expect_stdout_is ""
    expect_err "unusable temp folder path"
    expect_gone "$(record_of "$dir" "$RID_A")"
    [ -z "$(find "$dir/tmp dir" -mindepth 1)" ] || { __ok=0; __why="${__why}a root with no path was left\n"; }

    scratch_shim=""
    make_root "$dir" "$RID_A"; r="$made"
    scratch_shim="$dir/.shim"
    refused_end "$dir" link "$r"

    git -C "$dir" worktree add -q "$dir/linked" -b linked
    mk_pwd_shim "$dir" '*/linked' "$status"
    refused_end "$dir" worktree "$r"
    scratch_shim=""
    run_scratch "$dir" end "$RID_A"
    expect_rc 0
    expect_gone "$r"
  done
}

# other_case PATH — PATH with its last part upper-cased if that names the same folder, which it
# does only on a case-insensitive disk; else nothing.
other_case() {
  local up
  up="${1%/*}/$(printf '%s' "${1##*/}" | tr 'abcdefghijklmnopqrstuvwxyz' 'ABCDEFGHIJKLMNOPQRSTUVWXYZ')"
  [ "$up" -ef "$1" ] && printf '%s' "$up"
}

# mutant:742-pwd-builtin-common — the common dir's path comes from the shell built-in.
# The checkout entered in another letter case. On a case-sensitive disk there is no such path and
# the case does nothing; scratch-pwd-unusable kills the built-in mutants on any disk.
case_scratch_letter_case() {
  local dir up r
  dir="$(mk_scratch scratch-letter-case)"
  up="$(other_case "$dir")"
  [ -n "$up" ] || { __note="no-op: this disk is case-sensitive"; return 0; }
  make_root "$dir" "$RID_A"; r="$made"
  run_scratch "$up" start "$RID_A"
  expect_rc 0
  expect_stdout_is "scratch=$r"
  age_run "$dir" "$RID_A" "$r" 120
  make_root "$up" "$RID_B"
  expect_out "removed run-id=$RID_A "
  expect_gone "$r"
  run_scratch "$up" status
  expect_rc 0
  expect_out "root run-id=$RID_B size-kb="
  expect_absent "size-kb=unknown"
  run_scratch "$up" end "$RID_B"
  expect_rc 0
  expect_gone "$made"
}

# mutant:742-pwd-builtin-root — a new root's path comes from the shell built-in.
# TMPDIR in another letter case, inside the caller's own expired root; a no-op like the case above.
case_scratch_letter_case_nested() {
  local dir up r inner
  dir="$(mk_scratch scratch-letter-case-nested)"
  up="$(other_case "$dir/tmp dir")"
  [ -n "$up" ] || { __note="no-op: this disk is case-sensitive"; return 0; }
  make_root "$dir" "$RID_A"; r="$made"
  mkdir "$r/sub"
  age_run "$dir" "$RID_A" "$r" 120
  scratch_tmpdir="$up/${r##*/}/sub"
  make_root "$dir" "$RID_B"; inner="$made"
  expect_rc 0
  expect_stdout_is "kept run-id=$RID_A reason=nested path=$r
scratch=$inner"
  expect_exists "$inner/.tbf-scratch-root"
}

# mutant:742-nested-unreadable — a record that cannot be read does not keep the root.
# Needs a non-root user, like the suite's other permission fixtures.
case_scratch_nested_unreadable() {
  local dir r inner rec
  dir="$(mk_scratch scratch-nested-unreadable)"
  make_root "$dir" "$RID_A"; r="$made"
  mkdir "$r/sub"
  scratch_tmpdir="$r/sub"
  make_root "$dir" "$RID_C"; inner="$made"
  scratch_tmpdir=""
  rec="$(record_of "$dir" "$RID_C")"
  age_run "$dir" "$RID_A" "$r" 120
  chmod 000 "$rec"
  make_root "$dir" "$RID_B"
  expect_rc 0
  expect_stdout_is "kept run-id=$RID_A reason=nested path=$r
kept run-id=$RID_C reason=bad-record path=unknown
scratch=$made"
  hold_lock "$dir" "$RID_A"
  run_scratch "$dir" end "$RID_A"
  chmod 644 "$rec"
  expect_rc 1
  expect_stdout_is "kept run-id=$RID_A reason=nested path=$r"
  expect_exists "$inner/.tbf-scratch-root"
}

# ---------------------------------------------------------------------------------------------
# COPIES (#816) — `harness-scratch.sh copy`, run through run_scratch. Each checkout is
# $tmpbase/<case>/co, so a sibling of it lives inside the fixture, and, except in
# copy-root-in-checkout, the temp folder is outside it: a mutant that copied the checkout's parent
# could not copy into its own output.

# copy_fixture NAME — a checkout with a file `f` and a folder `d`, its path in $copy_dir, and a root
# for RID_A, its path in $made. Call it directly, never in a subshell.
copy_dir=""
copy_fixture() {
  copy_dir="$(mk_repo "$1/co")"
  scratch_tmpdir="$tmpbase/$1-tmp dir"
  mkdir -p "$scratch_tmpdir" "$copy_dir/d"
  printf 'x\n' > "$copy_dir/f"
  printf 'y\n' > "$copy_dir/d/g"
  make_root "$copy_dir" "$RID_A"
}

# refused_copy RC REASON ARGS... — `copy ARGS` from $copy_dir exits RC with nothing on stdout and
# REASON on stderr, and changes nothing in the fixture or under the temp folder.
refused_copy() {
  local rc="$1" why="$2" before
  shift 2
  before="$(tree_of "${copy_dir%/co}" "$scratch_tmpdir")"
  run_scratch "$copy_dir" copy "$@"
  expect_rc "$rc"
  expect_stdout_is ""
  expect_err "$why"
  expect_unchanged "$before" "$(tree_of "${copy_dir%/co}" "$scratch_tmpdir")" "a refused copy ($why)"
}

# entries_of DIR — how many entries DIR holds.
entries_of() { find "$1" -mindepth 1 -maxdepth 1 | wc -l | tr -d ' '; }

# mutant:816-git-copied — the top-level .git is copied too.
# mutant:816-hidden-glob-dropped — hidden names are left out.
# mutant:816-dotdot-glob-dropped — names starting with two dots are left out.
# mutant:816-dangling-skipped — a link with no target is left out.
# mutant:816-links-followed — cp copies what a link points at.
# mutant:816-copy-line-first — the copy= line is not the last one.
case_copy_tree() {
  local r c sib before name first
  copy_fixture copy-tree; r="$made"
  sib="$tmpbase/copy-tree/sib"
  mkdir -p "$sib" "$copy_dir/.hid dir"
  printf 'SECRET-SIBLING\n' > "$sib/.env"
  printf 'h\n' > "$copy_dir/.hidden"
  printf 'i\n' > "$copy_dir/.hid dir/in"
  printf 's\n' > "$copy_dir/a name"
  printf 'o\n' > "$copy_dir/..odd"
  printf 'r\n' > "$copy_dir/run"
  chmod +x "$copy_dir/run"
  ln -s ../sib "$copy_dir/link"
  ln -s nowhere "$copy_dir/dangling"
  before="$(tree_of "$tmpbase/copy-tree")"
  run_scratch "$copy_dir" copy "$r" me-1
  expect_rc 0
  expect_no_stderr
  c="$r/me-1/repo"
  expect_last_is "copy=$c"
  first="$(printf '%s\n' "$lock_stdout" | sed -n 1p)"
  case "$first" in
    "from=$copy_dir source-kb="[0-9]*" copy-kb="[0-9]*) ;;
    *) __ok=0; __why="${__why}first stdout line wrong: $first\n" ;;
  esac
  [ "$(printf '%s\n' "$lock_stdout" | wc -l | tr -d ' ')" = "2" ] ||
    { __ok=0; __why="${__why}stdout is not two lines: $lock_stdout\n"; }
  for name in f d/g .hidden ".hid dir/in" "a name" ..odd run; do
    cmp -s "$copy_dir/$name" "$c/$name" || { __ok=0; __why="${__why}not copied: $name\n"; }
  done
  [ -x "$c/run" ] || { __ok=0; __why="${__why}executable bit lost\n"; }
  { [ -L "$c/link" ] && [ "$(readlink "$c/link")" = "../sib" ]; } ||
    { __ok=0; __why="${__why}the link to the sibling was not copied as a link\n"; }
  [ -L "$c/dangling" ] || { __ok=0; __why="${__why}the dangling link was not copied\n"; }
  expect_gone "$c/.git"
  [ -z "$(find "$r" -type f -exec grep -l SECRET-SIBLING {} +)" ] ||
    { __ok=0; __why="${__why}the sibling's content is in the root\n"; }
  expect_unchanged "$before" "$(tree_of "$tmpbase/copy-tree")" "copy"
  run_scratch "$copy_dir" end "$RID_A"
  expect_rc 0
  expect_gone "$r"
  # end drops its own record under .git/trail-blazer; everything else is as it was.
  expect_unchanged "$(grep -v '/trail-blazer' <<<"$before")" \
    "$(tree_of "$tmpbase/copy-tree" | grep -v '/trail-blazer')" "end after a copy"
}

# mutant:816-named-ignored — names given, the whole checkout is copied.
# mutant:816-named-dangling — a named link with no target counts as missing.
case_copy_named() {
  local r c
  copy_fixture copy-named; r="$made"
  printf 's\n' > "$copy_dir/a name"
  ln -s nowhere "$copy_dir/dangling"
  run_scratch "$copy_dir" copy "$r" me-1 f "a name" dangling
  expect_rc 0
  c="$r/me-1/repo"
  expect_last_is "copy=$c"
  [ "$(entries_of "$c")" = "3" ] || { __ok=0; __why="${__why}expected 3 entries, got $(entries_of "$c")\n"; }
  cmp -s "$copy_dir/f" "$c/f" && cmp -s "$copy_dir/a name" "$c/a name" && [ -L "$c/dangling" ] ||
    { __ok=0; __why="${__why}a named entry is missing\n"; }
}

# mutant:816-name-empty — an empty name is accepted.
# mutant:816-name-dot — `.` is accepted as a name.
# mutant:816-name-dotdot — `..` is accepted as a name.
# mutant:816-name-slash — a name with a `/` is accepted.
# mutant:816-name-git — `.git` is accepted as a name.
# mutant:816-name-git-case — only the lower-case `.git` is refused.
# mutant:816-name-missing — a named entry that does not exist is passed over.
# mutant:816-nothing-to-copy — a checkout with nothing but .git gives an empty copy.
case_copy_names_refused() {
  local r name empty out
  copy_fixture copy-names-refused; r="$made"
  mkdir "$tmpbase/copy-names-refused/sib"
  for name in "" . .. d/g ../sib .git .GIT; do
    refused_copy 2 "not a top-level name: '$name'" "$r" me-1 f "$name"
  done
  refused_copy 1 "the checkout has no entry 'nosuch'" "$r" me-1 f nosuch

  # A checkout holding nothing but .git: run directly, so that no output file lands in it.
  empty="$(mk_repo copy-empty/co)"
  rmdir "$empty/home" "$empty/xdgcfg"
  make_root "$empty" "$RID_B"
  rm "$empty/.lock-out" "$empty/.lock-err"
  out="$tmpbase/copy-empty"
  ( cd "$empty" && HOME="$out" XDG_CONFIG_HOME="$out" \
      "$bash_bin" "$root/bin/harness-scratch.sh" copy "$made" me-1 ) > "$out/out" 2> "$out/err"
  lock_rc=$?
  lock_stdout="$(cat "$out/out")"
  lock_stderr="$(cat "$out/err")"
  expect_rc 1
  expect_stdout_is ""
  expect_err "no copy made: nothing to copy in $empty"
  expect_gone "$made/me-1"
}

# mutant:816-root-unequal — any path naming the run is taken for its recorded root.
# mutant:816-runid-unchecked — a path naming no run id gets as far as the lock.
# mutant:816-checks-skipped — a root that fails a check is copied into.
case_copy_wrong_root() {
  local r rb other arg
  copy_fixture copy-wrong-root; r="$made"
  other="$tmpbase/copy-wrong-root/elsewhere/${r##*/}"
  mkdir -p "$other" "$r/sub"
  cp "$r/.tbf-scratch-root" "$other/"
  for arg in "$other" "$r/sub" "$r/"; do
    refused_copy 1 "no copy made: not this run's recorded scratch root: $arg" "$arg" me-1
  done
  for arg in "$scratch_tmpdir" "$scratch_tmpdir/tbf-scratch-bogus.abcdef"; do
    refused_copy 2 "not a scratch root path: '$arg'" "$arg" me-1
  done
  make_root "$copy_dir" "$RID_B"; rb="$made"
  hold_lock "$copy_dir" "$RID_A"
  refused_copy 3 "not held by run $RID_B" "$rb" me-1
  rm "$r/.tbf-scratch-root"
  refused_copy 1 "fails its checks (reason=marker)" "$r" me-1
}

# mutant:816-folder-empty — an empty folder name is accepted.
# mutant:816-folder-dash — a folder name starting with `-` is accepted.
# mutant:816-folder-charset — any character is accepted in a folder name.
# mutant:816-folder-link — a folder that is a symlink is followed.
# mutant:816-folder-unmade — a folder that cannot be made is not reported as such.
# mutant:816-dest-unchecked — where the new folder resolves to is not checked.
case_copy_folder_refused() {
  local r name target
  copy_fixture copy-folder-refused; r="$made"
  for name in "" A a_b "a b" a/b -x . ..; do
    refused_copy 2 "not a folder name: '$name'" "$r" "$name"
  done
  target="$tmpbase/copy-folder-refused/target"
  mkdir "$target"
  printf 'keep\n' > "$target/k"
  ln -s "$target" "$r/ln"
  refused_copy 1 "the folder ln is a symlink" "$r" ln
  printf 'x\n' > "$r/plain"
  refused_copy 1 "cannot make the folder plain" "$r" plain

  mk_pwd_shim "$copy_dir" '*/me-1/repo' 1
  scratch_shim="$copy_dir/.shim"
  run_scratch "$copy_dir" copy "$r" me-1
  expect_rc 1
  expect_stdout_is ""
  expect_err "me-1/repo does not resolve to a folder in the scratch root"
  expect_gone "$r/me-1/repo"
}

# mutant:816-lock — copy no longer requires the lock.
case_copy_lock_required() {
  local r state
  copy_fixture copy-lock-required; r="$made"
  for state in free other; do
    rm -rf "$(lockdir_of "$copy_dir")"
    [ "$state" = free ] || hold_lock "$copy_dir" "$RID_B"
    refused_copy 3 "not held by run $RID_A" "$r" me-1
  done
}

# mutant:816-taken — a folder that already holds repo is copied into.
case_copy_taken() {
  local r
  copy_fixture copy-taken; r="$made"
  mkdir "$r/me-1"
  printf 'notes\n' > "$r/me-1/notes"
  run_scratch "$copy_dir" copy "$r" me-1 f
  expect_rc 0
  expect_exists "$r/me-1/repo/f"
  refused_copy 1 "a folder that already holds repo is taken" "$r" me-1
}

# mutant:816-root-in-checkout — a root inside the checkout is copied into.
# The entry is named, so that a mutant copies only that file and never the root into itself.
case_copy_root_in_checkout() {
  copy_dir="$(mk_repo copy-root-in-checkout/co)"
  scratch_tmpdir="$copy_dir/tmp dir"
  mkdir "$scratch_tmpdir"
  printf 'x\n' > "$copy_dir/f"
  make_root "$copy_dir" "$RID_A"
  refused_copy 1 "the scratch root is inside the checkout $copy_dir" "$made" me-1 f
}

# mk_du_shim DIR COPYKB [FAILS] — DIR/.shim/du: COPYKB for a path ending in /repo, 100 for any
# other; exits 1 for a last argument matching the pattern FAILS.
mk_du_shim() {
  mkdir -p "$1/.shim"
  {
    printf '#!%s\n' "$bash_bin"
    printf '%s\n' 'for last in "$@"; do :; done'
    [ -z "${3:-}" ] || printf 'case "$last" in %s) exit 1 ;; esac\n' "$3"
    printf 'case "$last" in */repo) kb="%s" ;; *) kb=100 ;; esac\n' "$2"
    printf '%s\n' 'printf "%s\t%s\n" "$kb" "$last"'
  } > "$1/.shim/du"
  chmod +x "$1/.shim/du"
}

# mutant:816-limit-inclusive — a copy exactly at the limit is refused.
# mutant:816-limit-dropped — no copy is too large.
# mutant:816-limit-factor — the source counts three times in the limit.
# mutant:816-limit-margin — the margin is doubled.
# mutant:816-source-sum — the source is the last entry's size alone.
# mutant:816-source-size-ignored — an entry whose size cannot be read counts as nothing.
# mutant:816-empty-size-accepted — a `du` that prints no number counts as having answered.
# mutant:816-copy-size-unread — a copy whose size cannot be read is kept.
# Two named entries of 100 KB each, so the limit is 2 x 200 + 10240.
case_copy_size_limit() {
  local r
  copy_fixture copy-size-limit; r="$made"
  scratch_shim="$copy_dir/.shim"
  mk_du_shim "$copy_dir" 10640
  run_scratch "$copy_dir" copy "$r" at-limit f d
  expect_rc 0
  expect_stdout_is "from=$copy_dir source-kb=200 copy-kb=10640
copy=$r/at-limit/repo"

  mk_du_shim "$copy_dir" 10641
  run_scratch "$copy_dir" copy "$r" over f d
  expect_rc 1
  expect_stdout_is ""
  expect_err "no copy made: the copy is 10641 KB, over the limit of 10640 KB for 200 KB of source"
  expect_absent_err "part of it is left"
  expect_gone "$r/over/repo"

  mk_du_shim "$copy_dir" 1 '*/repo'
  run_scratch "$copy_dir" copy "$r" unread f d
  expect_rc 1
  expect_stdout_is ""
  expect_err "cannot read the size of the copy"
  expect_gone "$r/unread/repo"

  mk_du_shim "$copy_dir" 1 '*/f'
  refused_copy 1 "cannot read the size of $copy_dir/f" "$r" source f d

  printf '#!%s\nexit 0\n' "$bash_bin" > "$copy_dir/.shim/du"
  refused_copy 1 "cannot read the size of $copy_dir/f" "$r" silent f d
}

# mutant:816-cp-status-ignored — a failing cp is not noticed.
# mutant:816-failed-copy-kept — what a failed copy wrote stays.
# mutant:816-drop-no-chmod — a read-only folder in a failed copy is not emptied.
# mutant:816-left-unsaid — what could not be removed is not mentioned.
# The shim copies for real and then fails for the read-only folder, so there is something to remove.
case_copy_cp_fails() {
  local r
  copy_fixture copy-cp-fails; r="$made"
  mkdir "$copy_dir/ro"
  printf 'x\n' > "$copy_dir/ro/inner"
  chmod a-w "$copy_dir/ro"
  mkdir "$copy_dir/.shim"
  {
    printf '#!%s\n' "$bash_bin"
    printf '"%s" "$@" || exit\n' "$real_cp"
    printf '%s\n' 'case "$2" in */ro) exit 1 ;; esac'
  } > "$copy_dir/.shim/cp"
  chmod +x "$copy_dir/.shim/cp"
  scratch_shim="$copy_dir/.shim"
  run_scratch "$copy_dir" copy "$r" me-1 f ro
  expect_rc 1
  expect_stdout_is ""
  expect_err "no copy made: cp failed on $copy_dir/ro"
  expect_absent_err "part of it is left"
  expect_gone "$r/me-1/repo"

  printf '#!%s\nexit 1\n' "$bash_bin" > "$copy_dir/.shim/rmdir"
  chmod +x "$copy_dir/.shim/rmdir"
  run_scratch "$copy_dir" copy "$r" me-2 f ro
  expect_rc 1
  expect_stdout_is ""
  expect_err "part of it is left in $r/me-2/repo until end removes the root"
  scratch_shim=""
  run_scratch "$copy_dir" end "$RID_A"
  expect_rc 0
  expect_gone "$r"
}

# mutant:816-source-common-dir — the checkout is taken from the git common dir, not the worktree.
# mutant:816-checkout-none — outside a work tree, the current folder is copied.
# mutant:816-checkout-unresolved — a checkout path that cannot be resolved is not reported as such.
case_copy_worktree() {
  local r main wt c
  copy_fixture copy-worktree; r="$made"; main="$copy_dir"
  wt="$tmpbase/copy-worktree/wt"
  git -C "$main" worktree add -q "$wt" -b linked
  printf 'm\n' > "$main/main-only"
  printf 'w\n' > "$wt/wt-only"
  run_scratch "$wt" copy "$r" me-1
  expect_rc 0
  c="$r/me-1/repo"
  expect_out "from=$wt source-kb="
  expect_exists "$c/wt-only"
  expect_gone "$c/main-only"
  expect_gone "$c/.git"

  run_scratch "$main/.git" copy "$r" me-2
  expect_rc 1
  expect_stdout_is ""
  expect_err "no copy made: no checkout here"
  rm "$main/.git/.lock-out" "$main/.git/.lock-err"

  mk_pwd_shim "$main" '*/co' 1
  scratch_shim="$main/.shim"
  refused_copy 1 "no copy made: the checkout's path cannot be resolved" "$r" me-3
}

# mutant:816-usage-operands — too few operands are not refused as usage.
# mutant:816-usage-stdout — copy's usage error goes to stdout.
case_copy_usage() {
  local r
  copy_fixture copy-usage; r="$made"
  refused_copy 2 "usage: harness-scratch.sh start <run-id>"
  refused_copy 2 "harness-scratch.sh copy <scratch root> <folder>" "$r"
  run_scratch "$copy_dir" --help
  expect_rc 0
  expect_out "harness-scratch.sh copy <scratch root> <folder> [<top-level name>...]"
}

# ---------------------------------------------------------------------------------------------
# name|fn|desc
cases=(
  "acquire-fresh|case_acquire_fresh|control: rc 0, run-id= last line, all six files written, pid == fixture's CLAUDE_PID"
  "acquire-twice-refused|case_acquire_twice_refused|second acquire with the same live CLAUDE_PID=\$\$: rc 3, holder record printed, stored run-id unchanged"
  "reclaim-stale-same-host|case_reclaim_stale_same_host|pre-written lock, same host, exited-and-reaped pid: rc 0, one audit line, new run-id"
  "refuse-foreign-host|case_refuse_foreign_host|same fixture but host=other.invalid, pid dead: rc 3, lock untouched"
  "refuse-live-pid-same-host|case_refuse_live_pid_same_host|host from uname -n, pid=\$\$: rc 3"
  "refuse-incomplete-record|case_refuse_incomplete_record|lock dir with no pid file: rc 3, names release --force"
  "refuse-unparseable-pid|case_refuse_unparseable_pid|pid file contains not-a-pid: rc 3, never a reclaim"
  "release-own-run-id|case_release_own_run_id|acquire, release with the printed id: rc 0, lock gone"
  "release-wrong-run-id|case_release_wrong_run_id|rc 3, holder record printed, lock still present with the original run-id"
  "release-force|case_release_force|rc 0, prints the removed record, lock gone"
  "release-no-lock|case_release_no_lock|rc 0, prints released=none"
  "release-missing-argument|case_release_missing_argument|rc 2, usage on stderr"
  "worktree-shares-lock|case_worktree_shares_lock|git worktree add a sibling; acquire in main, then from the worktree: rc 3, holder's checkout-path names the main checkout"
  "status-free-and-held|case_status_free_and_held|before acquire: state=free; after: state=held + record; lock-path never this repo's own .git"
  "help-exit-0|case_help_exit_0|--help rc 0, output names acquire, release, status, journal, CLAUDE_PID, --owner-pid, and TBF_OWNER_PID"
  "unknown-subcommand|case_unknown_subcommand|rc 2, usage on stderr, no lock created"
  "not-a-git-repo|case_not_a_git_repo|run under GIT_CEILING_DIRECTORIES with no .git present: rc 2, message names the cause, nothing written"
  "harness-version-recorded|case_harness_version_recorded|after acquire, harness-version equals jq -r .version of .claude-plugin/plugin.json"
  "fallback-ppid-when-unset|case_fallback_ppid_when_unset|acquire with CLAUDE_PID unset via bash -c 'unset …; exec \"\$@\"': rc 0, recorded pid == this harness's own \$\$"
  "fallback-ppid-when-garbage|case_fallback_ppid_when_garbage|CLAUDE_PID=not-a-pid: rc 0, recorded pid == this harness's own \$\$, exactly one note= line"
  "empty-needle-guard|case_empty_needle_guard|#262: all nine needle-taking helpers refuse an empty needle"
  "owner-pid-flag|case_owner_pid_flag|#408: --owner-pid \$\$ outranks a dead CLAUDE_PID: rc 0, recorded pid == \$\$"
  "owner-pid-env|case_owner_pid_env|#408: TBF_OWNER_PID=\$\$ outranks a dead CLAUDE_PID with no flag: rc 0, recorded pid == \$\$"
  "owner-pid-flag-beats-env|case_owner_pid_flag_beats_env|#408: --owner-pid \$\$ outranks a live TBF_OWNER_PID: rc 0, recorded pid == \$\$"
  "owner-pid-nondigits|case_owner_pid_nondigits|#408: --owner-pid abc and a bare --owner-pid both rc 2, no lock dir created"
  "owner-pid-env-nondigits|case_owner_pid_env_nondigits|#408: TBF_OWNER_PID=abc: rc 2, no lock dir created"
  "owner-daemon-refused|case_owner_daemon_refused|#408: --owner-pid names a process whose command line contains app-server: rc 2, stderr names codex --no-daemon, no lock dir created"
  "owner-unknown-flag|case_owner_unknown_flag|#408: acquire --bogus: rc 2, usage on stderr, no lock created"
  "reclaim-race-serial|case_reclaim_race_serial|#482: two contenders both judged one holder stale; A reclaims, then B is released: A rc 0, B rc 3 with no run-id= on stdout, record names A's owner, no marker left"
  "reclaim-race-replaced|case_reclaim_race_replaced|#482: as serial, but A's owner dies before B is released: B still rc 3 (only the record re-read stops it), record still A's"
  "reclaim-race-concurrent|case_reclaim_race_concurrent|#482: B is released while A holds the marker paused inside remove_lock: B rc 3 naming release --force, marker untouched, then A rc 0"
  "reclaim-marker-dead|case_reclaim_marker_dead|#482: stale lock plus a marker with a dead pid: acquire rc 3, status shows reclaim=held, release --force clears both, next acquire rc 0; a marker-only fixture is cleared too"
  "acquire-race-lax-mkdir|case_acquire_race_lax_mkdir|#809: no lock and a mkdir that reports success to both contenders: A rc 0, B rc 3 with no run-id= on stdout, record still A's, only A has a journal file"
  "reclaim-marker-lax-mkdir|case_reclaim_marker_lax_mkdir|#809: both contenders told they created reclaim/: B rc 3 while A is paused inside remove_lock and the marker still names A, then A rc 0, no marker left"
  "reclaim-lock-lax-mkdir|case_reclaim_lock_lax_mkdir|#809: a fresh acquirer takes the lock before the reclaimer's re-create, whose mkdir falsely succeeds: reclaimer rc 3 lost the race, the acquirer's record intact, no marker left"
  "release-race-lax-mkdir|case_release_race_lax_mkdir|#809: a new holder's record appearing right after release removes run-id keeps all six files"
  "refuse-empty-lock-dir|case_refuse_empty_lock_dir|#809: an existing empty lock/: rc 3, names release --force, stays empty"
  "journal-acquire-release|case_journal_acquire_release|#251: acquire appends one valid acquire record, stdout keeps run-id= last; release appends one; a mismatch and released=none append none"
  "journal-stage-record|case_journal_stage_record|#251: journal appends a stage record with fixed key order and numeric issue/pr/retries; a minimal call omits optional keys"
  "journal-rejects-unsafe-values|case_journal_rejects_unsafe_values|#251: unknown/duplicate/missing keys, out-of-set or over-long values and malformed run ids exit 2 and change nothing"
  "journal-run-stop-record|case_journal_run_stop_record|#533: stage=run accepts each reason of the closed vocabulary, writes no issue key, keeps the fixed key order; a per-issue skipped record still writes normally"
  "journal-run-stop-rejects|case_journal_run_stop_rejects|#533: stage=run with an unknown or substring reason, another outcome, an issue or any other key, and a non-run stage without issue, all exit 2 and change nothing"
  "journal-requires-run-file|case_journal_requires_run_file|#251: journal never creates a run file (rc 1); a symlinked run file or journal dir is refused untouched"
  "journal-best-effort|case_journal_best_effort|#251: a blocked journal path leaves acquire/release rc, stdout and lock files unchanged with one warning; journal exits 1"
  "journal-session-id|case_journal_session_id|#251: a UUID-shaped session id is recorded verbatim; an unsafe, over-long or unset one is recorded as an empty string"
  "journal-reclaim-links-prior|case_journal_reclaim_links_prior|#251: a stale reclaim records reclaimed_run_id; a non-shaped stale id omits it"
  "journal-release-force|case_journal_release_force|#251: release --force appends release-force to the holder's file; a non-shaped holder id writes no file"
  "journal-prune|case_journal_prune|#251: acquire prunes to JOURNAL_KEEP shaped files, never the current one, never non-matching names"
  "journal-worktree-shared|case_journal_worktree_shared|#251: acquire and journal from a linked worktree write under the main checkout's common dir"
  "journal-record-size|case_journal_record_size|#251: a maximum-length stage record is one line under 1024 bytes and parses"
  "journal-wave-record|case_journal_wave_record|#755: a wave of two then a wave of one leave two wave records with fixed key order; the second names the path in waited, the first in left_out"
  "journal-wave-single|case_journal_wave_single|#755: waves of one leave one record each with the reason; every reason of the closed vocabulary is accepted and --help lists it"
  "journal-wave-rejects|case_journal_wave_rejects|#755: a bad key, issues list, entry, reason or path, and a wave key on another stage, exit 2 and change nothing"
  "journal-wave-size|case_journal_wave_size|#755: a wave record at every limit is one line that parses"
  "scratch-start|case_scratch_start|#742: start makes a marked root named after the run; scratch= is the last stdout line, record equals marker"
  "scratch-start-twice|case_scratch_start_twice|#742: a second start prints the same path and makes no second root"
  "scratch-reuse-refused|case_scratch_reuse_refused|#742: start refuses (rc 1) to reuse a recorded root that fails a check"
  "scratch-gone|case_scratch_gone|#742: a root that no longer exists has its record dropped by sweep and end, and replaced by start"
  "scratch-lock-required|case_scratch_lock_required|#742: start and end with a free lock or another run's lock: rc 3, nothing changed"
  "scratch-end|case_scratch_end|#742: end removes a nested tree with read-only folders, the root and the record"
  "scratch-end-none|case_scratch_end_none|#742: end with no root prints removed=none, rc 0"
  "scratch-next-day|case_scratch_next_day|#742: another run's root changed within three days is kept with reason=recent"
  "scratch-expired|case_scratch_expired|#742: another run's root older than three days is removed, naming the freed space"
  "scratch-root-recent|case_scratch_root_recent|#742: an old journal but a recent root mtime keeps the root"
  "scratch-journal-recent|case_scratch_journal_recent|#742: an old root but a recent journal mtime keeps the root"
  "scratch-age-unreadable|case_scratch_age_unreadable|#742: an age test that errors counts as recent"
  "scratch-own-old|case_scratch_own_old|#742: the calling run's own old root is never swept"
  "scratch-other-checkout|case_scratch_other_checkout|#742: another checkout's root in the same temp folder is untouched"
  "scratch-marker-missing|case_scratch_marker_missing|#742: no marker: kept, reason=marker"
  "scratch-marker-wrong|case_scratch_marker_wrong|#742: marker content differs from the record: kept, reason=marker"
  "scratch-marker-link|case_scratch_marker_link|#742: symlinked marker with matching content: kept, reason=marker"
  "scratch-root-link|case_scratch_root_link|#742: root replaced by a symlink to it: kept, reason=link"
  "scratch-parent-link|case_scratch_parent_link|#742: parent of the root replaced by a symlink: kept, reason=link"
  "scratch-link-inside|case_scratch_link_inside|#742: links inside the root are unlinked, their targets unchanged"
  "scratch-name-mismatch|case_scratch_name_mismatch|#742: record and marker agree on a wrong or relative path: kept, reason=bad-name"
  "scratch-record-tampered|case_scratch_record_tampered|#742: altered record, symlinked record or record directory: kept, reason=bad-record"
  "scratch-record-dir-link-start|case_scratch_record_dir_link_start|#742: start refuses a symlinked record directory and creates nothing"
  "scratch-worktree-inside|case_scratch_worktree_inside|#742: a registered worktree under, at or linking into the root keeps it"
  "scratch-worktree-unlisted|case_scratch_worktree_unlisted|#742: a failing worktree listing keeps the root"
  "scratch-undeletable|case_scratch_undeletable|#742: a deletion that does nothing keeps marker and record; the next call finishes"
  "scratch-rmdir-fails|case_scratch_rmdir_fails|#742: a failing rmdir puts the marker back; the next call finishes"
  "scratch-sweep-problem|case_scratch_sweep_problem|#742: roots the sweep cannot remove leave start's rc and last line unchanged"
  "scratch-shared-worktree|case_scratch_shared_worktree|#742: start from a linked worktree, end from the main checkout"
  "scratch-status|case_scratch_status|#742: status lists each record with its size and a total, and changes nothing"
  "scratch-usage|case_scratch_usage|#742: usage errors rc 2 with usage on stderr only; outside a repo rc 2"
  "scratch-bad-tmpdir|case_scratch_bad_tmpdir|#742: a start that cannot create or record its root exits 1 and leaves nothing"
  "scratch-copied-sweep|case_scratch_copied_sweep|#742: a copied checkout's sweep keeps the original's roots and records, reason=other-checkout"
  "scratch-copied-end|case_scratch_copied_end|#742: end, a reusing start and status in a copied checkout leave the original's root alone"
  "scratch-marker-other-checkout|case_scratch_marker_other_checkout|#742: a marker naming another git common dir: kept, reason=other-checkout"
  "scratch-gitdir-control|case_scratch_gitdir_control|#742: start refuses a git common dir path holding a control character and creates nothing"
  "scratch-nested-own|case_scratch_nested_own|#742: the caller's new root inside an expired one keeps both, reason=nested"
  "scratch-nested-other|case_scratch_nested_other|#742: another run's recent root inside an expired one keeps both, for the sweep and end"
  "scratch-nested-bad-record|case_scratch_nested_bad_record|#742: an unreadable record naming the root or a path under it still keeps the root"
  "scratch-nested-sibling|case_scratch_nested_sibling|#742: a record naming a path that only shares the root's prefix does not keep it"
  "scratch-nested-fifo|case_scratch_nested_fifo|#742: a FIFO among the records is not read by the nesting check"
  "scratch-unreachable-end|case_scratch_unreachable_end|#742: a root under an unsearchable, replaced or dangling parent keeps its record, reason=link"
  "scratch-unreachable-sweep|case_scratch_unreachable_sweep|#742: the sweep keeps a root it cannot reach, reason=link"
  "scratch-temp-gone|case_scratch_temp_gone|#742: a root whose temp folder was deleted counts as gone"
  "scratch-pwd-unusable|case_scratch_pwd_unusable|#742: paths come from the system pwd; one that fails or prints nothing creates and removes nothing"
  "scratch-letter-case|case_scratch_letter_case|#742: a checkout entered in another letter case reuses, sweeps, measures and ends its own roots"
  "scratch-letter-case-nested|case_scratch_letter_case_nested|#742: TMPDIR in another letter case inside an expired root keeps both, reason=nested"
  "scratch-nested-unreadable|case_scratch_nested_unreadable|#742: another record that cannot be read keeps the root, reason=nested"
  "copy-tree|case_copy_tree|#816: copy takes every entry but .git, links as links, nothing outside the checkout; end removes it"
  "copy-named|case_copy_named|#816: with names, only those entries"
  "copy-names-refused|case_copy_names_refused|#816: a refused name form is a usage error; a missing name or nothing to copy exits 1"
  "copy-wrong-root|case_copy_wrong_root|#816: only the recorded root of the run holding the lock, passing its checks, is copied into"
  "copy-folder-refused|case_copy_folder_refused|#816: a bad folder name, a symlinked or unusable folder and a destination resolving elsewhere are refused"
  "copy-lock-required|case_copy_lock_required|#816: a free lock or another run's lock: rc 3, nothing changed"
  "copy-taken|case_copy_taken|#816: a folder holding notes is used; one that already holds repo is refused unchanged"
  "copy-root-in-checkout|case_copy_root_in_checkout|#816: a root inside the checkout is refused"
  "copy-size-limit|case_copy_size_limit|#816: a copy at the limit passes, one KB over is removed, an unreadable size refuses"
  "copy-cp-fails|case_copy_cp_fails|#816: a failing cp leaves no repo folder, or says what is left"
  "copy-worktree|case_copy_worktree|#816: a linked worktree is copied as itself; no checkout, or an unresolvable one, refuses"
  "copy-usage|case_copy_usage|#816: too few operands: rc 2, usage on stderr only"
)

matched=0
for row in "${cases[@]}"; do
  name="${row%%|*}"
  matches_filter "$name" || continue
  matched=$((matched+1))
  rest="${row#*|}"
  fn="${rest%%|*}"
  desc="${rest#*|}"
  __ok=1; __why=""; __note=""
  lock_tbf_owner=""
  lock_session_id=""
  scratch_shim=""
  scratch_tmpdir=""
  # mutant:383-fn-lock — renames a cases=() row's target function in a scratch copy of this
  #   suite; this declare -F guard must report that row FAIL naming the missing function, instead
  #   of a silent PASS the row would otherwise get by falling through with $__ok unchanged.
  if declare -F "$fn" >/dev/null 2>&1; then
    "$fn"
  else
    __ok=0; __why="${__why}case function '$fn' is not defined (deleted or renamed?) — this row never ran\n"
  fi
  if [ "$__ok" -eq 1 ]; then
    case_ok "$name" "$desc${__note:+ ($__note)}"
  else
    case_bad "$name" "$desc"
    printf '%b' "$__why" | sed 's/^/    /'
    # #255 — bounded diagnostics: surface bin/harness-lock.sh's own captured stderr (never a
    # full-consumption `head`) so a shell-level diagnostic that leaked there isn't silently
    # discarded.
    if [ -n "$lock_stderr" ]; then
      printf '%s\n' "$lock_stderr" | sed -n '1,40p' | sed 's/^/    | /'
    fi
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
