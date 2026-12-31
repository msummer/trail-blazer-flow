#!/usr/bin/env bash
#
# harness-lock.sh — single-flight lock: at most one active harness cycle per checkout.
#
# Usage:
#   harness-lock.sh acquire [--owner-pid <pid>]
#   harness-lock.sh release <run-id> | release --force
#   harness-lock.sh status
#   harness-lock.sh journal <run-id> stage=<s> issue=<n> outcome=<o> [retries=<k>] [deploy=<d>]
#                           [harness=<v>] [pr=<n>] [branch=<b>] [reason=<r>]
#   harness-lock.sh journal <run-id> stage=run outcome=stopped reason=<r>
#   harness-lock.sh journal <run-id> stage=wave outcome=cut wave=<k> issues=<n>[,<n>...]
#                           [waited=<n>:<reason>[:<path>]]... [left=<n>:<reason>[:<path>]]...
#   harness-lock.sh --help
#
# The lock is the directory <git-common-dir>/trail-blazer/lock (git rev-parse --git-common-dir, so
# every worktree of one checkout shares a single lock — never inside the tracked tree, never
# committed). It holds six plain files: run-id, pid, host, started-at, harness-version,
# checkout-path. It is owned by the one process that made the directory with a plain `mkdir` and
# then created run-id with the shell's no-overwrite redirection (`set -C`). `mkdir` alone does not
# decide it: uutils `mkdir`, the default on Ubuntu 26.04, can report success to two racing calls.
#
# EXIT CODES: 0 = success (acquired, released, or a status query in either state); 2 = usage or
# environment error (bad/missing arguments, not inside a git repository, a malformed owner pid, an
# owner that is a Codex app-server daemon); 3 = conflict (the lock is held by someone else, a
# release's run-id doesn't match the current holder, or a stale-lock reclaim is already in
# progress or was interrupted — the reclaim marker below); 1 = a `journal` write failed (the
# `journal` subcommand only — acquire/release/status never exit 1 on a journal failure).
#
# RECLAIM RULE — applied only when `acquire` finds the lock already held:
#   - the stored record is unreadable (pid or host file missing/empty, or pid is not
#     digits-only)  -> REFUSE (never reclaim an unreadable record; remedy: release --force)
#   - stored host != `uname -n`                                    -> REFUSE (different host)
#   - stored host == `uname -n` and the stored pid is still alive  -> REFUSE (live holder)
#   - stored host == `uname -n` and the stored pid is NOT alive    -> RECLAIM, but only while
#     holding the reclaim marker (below): prints one audit line quoting the stale record, then
#     acquires normally
#
# RECLAIM MARKER (#482): two contenders can both judge one holder stale, so a reclaim is
# serialized behind a marker, the sibling directory <git-common-dir>/trail-blazer/reclaim (never
# inside lock/, so remove_lock's rmdir is never blocked by it). It is owned the way the lock is: a
# plain `mkdir`, then an exclusive create of its `pid`. Only the process that made both may delete
# the stale record. Under the marker
# the holder's run-id and pid are re-read and compared with what the stale check saw; a changed
# record, or a pid that is alive again, releases the marker and REFUSES (exit 3), deleting
# nothing. An `acquire` that finds the marker already present REFUSES at once (exit 3, naming the
# marker and `release --force`) — it never waits on the marker and never clears it by itself, so
# a marker is only ever removed by the process that took it, or by `release --force`. The marker
# is removed after the critical section on every non-crash path. `status` reports a present
# marker as `reclaim=held` / `reclaim-pid=<pid>` after the other lines; `release --force` clears
# it and prints `reclaim=cleared` / `reclaim-pid=<pid>`.
#
# RECORDED-PID RULE (RESOLVED, measured live 2026-09-08; extended #408): the recorded pid's
# precedence is `--owner-pid <pid>` (highest) > `TBF_OWNER_PID` > `${CLAUDE_PID:-$PPID}` (lowest,
# the original rule). Under Claude Code, every Bash tool call runs in a FRESH shell whose pid is
# already dead by the time the next tool call starts (measured: one call saw $PPID=19328 /
# $$=19330; from the very next call, both were dead, while the ancestor `claude` session process
# was still alive and exported as CLAUDE_PID). Recording the invoking shell's bare $PPID would
# therefore make the very next `acquire` see a dead pid and reclaim its own lock — an inert
# guard. CLAUDE_PID is the Claude Code SESSION process, which outlives individual tool calls, so
# it is used when present; $PPID (the invoking shell's own parent) is the fallback for a human
# running this script by hand from an interactive shell. A non-empty CLAUDE_PID that is not
# digits-only is ignored (falls back to $PPID) and prints one `note=` line naming the ignored
# value. `--owner-pid`/`TBF_OWNER_PID` have no such fallback: a present-but-not-digits-only value
# is a usage error (exit 2), never silently ignored, because a caller that names an owner
# explicitly (the Codex contract below) gets an explicit failure rather than a silently wrong one.
# The run id is `run-<YYYYMMDDTHHMMSSZ>-<recorded pid>`, using that same pid.
# CLAUDE_CODE_SESSION_ID is deliberately NOT written to the lock — it is recorded in each run
# journal record's `session` field instead (RUN JOURNAL below).
#
# RUN JOURNAL (#251): an append-only JSONL audit trail of identifiers (and, in a wave record,
# repository file paths) at <git-common-dir>/trail-blazer/journal/<run-id>.jsonl, one file per
# run, one line per event. `acquire` (fresh or stale-reclaim) creates the run's file with an `acquire` record (a reclaim
# adds `reclaimed_run_id`) and prunes the directory to the newest JOURNAL_KEEP run files; `release`
# and `release --force` append `release`/`release-force`; `journal <run-id> key=value ...` appends
# one `stage` record for the orchestrating skills, only to a file `acquire` already created. Every
# value is held to an explicit character set and length cap: none admits a space, a quote or a
# backslash, so a record can carry no sentence and no JSON syntax of the caller's own. A wave
# record's path is taken from a plan, so those limits are all that holds it. The run id must have
# the run-id shape before it becomes a file name. A symlink or non-regular file/directory at the journal path is refused. A journal failure
# inside acquire/release never changes their exit status, stdout, or lock files (one stderr
# `warning: journal` line); only the `journal` subcommand itself exits 1. `session` is
# CLAUDE_CODE_SESSION_ID only when it matches [A-Za-z0-9-]{1,64}, else "". Two `stage` records
# have no `issue` key. A run-level stop (#533) is `stage=run outcome=stopped reason=<r>`, where
# <r> is one of RUN_STOP_REASONS and no other key is accepted. A wave record (#755) is
# `stage=wave outcome=cut wave=<k> issues=<n>[,<n>...]`, at most WAVE_MAX_ISSUES issues, with any
# number of `waited=` (issues of this wave) and `left=` (issues not in it, at most
# WAVE_MAX_LEFT), each issue at most once per key. Each entry is <n>:<reason>[:<path>]: <reason>
# is one of WAVE_REASONS; `overlap` and `behind-open-pr` require a path and the others refuse one.
# A path is 1-200 characters of [A-Za-z0-9._/@+-] with no leading `/` or `-`, no `..` and no `//`.
#
# CODEX CALLER CONTRACT (#408): Codex sets neither CLAUDE_PID nor TBF_OWNER_PID, and under
# `codex exec`/`codex --no-daemon` the session's own native `codex` process is every shell call's
# $PPID for the whole session (ADR 0002 P6) — so bare $PPID already works there. A harness session
# started under the DEFAULT Codex TUI instead runs inside a shared, long-lived `app-server`
# daemon, whose pid would never die and so would never let a later acquire reclaim; run Codex
# sessions with `codex --no-daemon`, and pass the session's own pid explicitly with
# `harness-lock.sh acquire --owner-pid "$PPID"` for a caller that can't rely on this script's
# fallback order. `acquire` also refuses outright (exit 2, before creating anything) when the
# resolved owner's own command line names `app-server` — see the DAEMON REFUSAL paragraph below.
#
# DAEMON REFUSAL (#408): before creating any lock file, `acquire` reads the resolved owner pid's
# own command line (`ps -o command= -p <pid>`, read-only, capture-then-test — never piped into
# `grep -q`). A command line containing `app-server` names a Codex managed app-server daemon
# (ADR 0002 amendment 2026-09-26(2), Q2): such an owner outlives every session it serves, so a
# lock recorded against it could never be reclaimed by a dead-pid check. `acquire` refuses (exit 2,
# stderr names `codex --no-daemon`) rather than record it. When `ps` can't answer (its output is
# empty — e.g. Git-Bash's `ps` has no `-o`), this check fails OPEN (proceeds) rather than refuse on
# a guess; see HONEST LIMITS below.
#
# HONEST LIMITS: advisory, not a kernel mutex — exclusive creation holds on a local filesystem
# only, not a synced/shared network volume, where the host-equality assumption also breaks down.
# A run-id or marker pid that cannot be created or written (a full disk) makes `acquire` refuse and
# can leave the directory behind, with `release --force` as the remedy.
# Same-host only: a lock held on a different machine is never inspected for liveness, only
# refused. Pid reuse (a dead pid recycled by an unrelated process before this script re-checks
# it) fails CLOSED — such a lock refuses, never silently reclaims; the remedy is always
# `release --force`. A run interrupted (Ctrl-C, crash) inside a still-live Claude Code session
# leaves its lock held until that session exits or a human runs `release --force` — the recorded
# pid (the session) outlives the interrupted run. The daemon refusal above fails OPEN, not closed,
# when `ps` can't answer: a daemon owner that slips through only ever produces a
# never-reclaimed lock, with the same `release --force` remedy as any other unreclaimable lock.
# A reclaim marker left behind by an `acquire` killed mid-reclaim (SIGKILL, power loss, Ctrl-C)
# blocks every later stale reclaim — a fresh acquire of a free lock is unaffected — until
# `release --force`; there is deliberately no trap and no auto-clearing. `release --force` run
# while a reclaim is live is a human override and can let a second reclaimer in. A fresh
# `acquire` of a free lock does not consult the marker: one that lands between a reclaimer's
# remove_lock and its own create of run-id wins the lock, and the reclaimer then refuses ("lost the
# race").
# The run journal is advisory and local-only, not tamper-evident (anything with write access to
# .git can edit it, and the model holds the grant to append false stage records); a missing
# record does not prove nothing happened. Append atomicity assumes a local filesystem, like the
# lock, and a check-then-append window (a symlink swapped in between) remains. The skills' calls
# to `journal` are prompt-enforced, like their acquire/release placement.
#
# Writes only under <git-common-dir>/trail-blazer/ (the lock directory, the reclaim marker, and
# the run journal): never touches the tracked working tree, makes no network call. #233 landed bin/harness-version.sh; this file's own direct `jq .version` read
# below is deliberately retained rather than shelling out to that script — one extra process per
# acquire for a single field isn't worth it, and this file's six-file lock-record layout is
# unaffected either way.
set -uo pipefail
export LC_ALL=C
script_dir="$(cd "$(dirname "$0")" && pwd)"

# The subcommand vocabulary — kept as one grep-extractable line (dev/selfcheck.sh's 4.36
# extracts this exact KEY="value" shape, the same idiom as hooks/git-c-guard.sh's
# GIT_C_SUBCOMMANDS= and bin/reconcile-ledger.sh's STAGES=).
LOCK_SUBCOMMANDS="acquire release status journal"

# Newest run-journal files kept by acquire's prune (one line so fixtures can grep it).
JOURNAL_KEEP=500

# Closed vocabulary of run-level stop reasons for `journal ... stage=run` (one line; --help echoes it).
RUN_STOP_REASONS="red-baseline dirty-tree stop-switch stop-unknown nothing-to-do preflight permission-denied post-merge-ci"

# Closed vocabulary of reasons for a `left=`/`waited=` entry of `journal ... stage=wave`.
WAVE_REASONS="overlap behind-open-pr doubt no-affected-areas wave-full not-ready fix-forward"
# The most issues one wave holds: rule (b) of skills/issue-cycle/references/full-auto.md.
WAVE_MAX_ISSUES=4
# The most `left=` entries one wave record takes.
WAVE_MAX_LEFT=100

usage() {
  cat <<'EOF'
usage: harness-lock.sh acquire [--owner-pid <pid>]
       harness-lock.sh release <run-id> | release --force
       harness-lock.sh status
       harness-lock.sh journal <run-id> stage=<s> issue=<n> outcome=<o> [retries=<k>] [deploy=<d>]
                               [harness=<v>] [pr=<n>] [branch=<b>] [reason=<r>]
       harness-lock.sh journal <run-id> stage=run outcome=stopped reason=<r>
       harness-lock.sh journal <run-id> stage=wave outcome=cut wave=<k> issues=<n>[,<n>...]
                               [waited=<n>:<reason>[:<path>]]... [left=<n>:<reason>[:<path>]]...
       harness-lock.sh --help

Single-flight lock for one harness checkout: the directory <git-common-dir>/trail-blazer/lock
(every worktree of one checkout shares it), owned by the one process that made it with `mkdir` and
then created its run-id with the shell's no-overwrite redirection (`set -C`), because `mkdir` alone
can report success to two racing calls. The lock directory holds six plain files: run-id, pid,
host, started-at, harness-version, checkout-path.

  acquire          Create the lock. Prints `run-id=<id>` as the LAST stdout line on success
                    (exit 0). If already held: refuses (exit 3, prints the holder record) unless
                    the holder is on this same host and its pid is no longer alive, in which case
                    it reclaims (exit 0, one audit line first, then a new run-id) while holding
                    the `reclaim/` marker, and refuses (exit 3) if the record changed under it or
                    the marker is already present (a reclaim in progress, or one interrupted —
                    remedy: `release --force`). Refuses (exit 2, before creating anything) when
                    the resolved owner pid is a Codex app-server daemon — run Codex sessions
                    with `codex --no-daemon` instead.
  release <run-id>  Remove the lock only if its stored run-id matches (exit 0); a mismatch
                    refuses (exit 3, prints the holder record); no lock present -> `released=none`
                    (exit 0).
  release --force   Remove whatever lock is present regardless of owner, printing what was
                    removed (exit 0); no lock present -> `released=none` (exit 0). Also removes a
                    `reclaim/` marker if one exists, printing `reclaim=cleared` and
                    `reclaim-pid=<pid>` first.
  status            Always exits 0. Prints `state=free` or `state=held` plus `lock-path=<path>`,
                    and the holder record when held; then, only when a reclaim marker exists,
                    `reclaim=held` and `reclaim-pid=<pid>`.
  journal <run-id> key=value...
                    Append one `stage` record to the run's journal file
                    <git-common-dir>/trail-blazer/journal/<run-id>.jsonl and print
                    `journal=written` (exit 0). Required keys: stage, issue, outcome — except a
                    run-level stop, `stage=run`, which takes exactly `outcome=stopped` and
                    `reason=<r>`, nothing else, and a wave record, `stage=wave` (below);
                    optional: retries, deploy, harness, pr, branch, reason. An unknown/duplicate
                    key, a value outside its character set or length cap, or a malformed run id is
                    a usage error (exit 2, nothing written); a missing run file (only acquire
                    creates it), a symlink, or a failed write exits 1. acquire/release also write
                    lock events to the journal, best effort.
                    A wave record takes exactly `outcome=cut`, `wave=<k>`, `issues=<n>[,<n>...]`
                    (at most 4, none twice) and any number of `waited=` (an issue in `issues`)
                    and `left=` (an issue not in it, at most 100), each issue at most once per key.
                    Each is `<n>:<reason>[:<path>]`: `overlap` and `behind-open-pr` require a
                    path, the other reasons refuse one. A path is 1-200 characters of
                    A-Za-z0-9._/@+- with no leading `/` or `-`, no `..` and no `//`.
  -h, --help        This text (exit 0).

Recorded pid precedence: `--owner-pid <pid>` > `TBF_OWNER_PID` > `${CLAUDE_PID:-$PPID}`. Under
Claude Code, CLAUDE_PID is the long-lived session process (exported to every Bash tool call); a
Claude Code Bash tool call itself runs in a fresh shell whose own pid is already dead by the next
call, so recording bare $PPID there would make the very next acquire reclaim its own lock. $PPID
(the invoking shell's parent) is the fallback for a human running this script by hand. A
non-digits CLAUDE_PID is ignored (one `note=` line) and falls back to $PPID too; a
non-digits-only `--owner-pid`/`TBF_OWNER_PID` value is a usage error instead (exit 2), not
silently ignored. On Codex, pass the session's own pid explicitly: `harness-lock.sh acquire
--owner-pid "$PPID"`.

Exit codes: 0 = success, 2 = usage/environment error (including a malformed owner pid or a
Codex app-server daemon owner), 3 = conflict (held, release mismatch, or a reclaim marker),
1 = a `journal` write failed (journal subcommand only).
EOF
  echo
  echo "Run-stop reasons (stage=run): $RUN_STOP_REASONS"
  echo "Wave reasons (stage=wave): $WAVE_REASONS"
}

# --- small helpers -----------------------------------------------------------------------------

# pid_alive PID — liveness on THIS host: `kill -0` first (0 = alive); on failure, fall back to
# `ps -p` (covers the EPERM case, where kill -0 fails even though the process exists and is
# owned by someone else). If ps itself isn't available to decide either, fail CLOSED (treat as
# alive) rather than reclaim on a guess.
pid_alive() {
  local p="$1"
  if kill -0 "$p" 2>/dev/null; then
    return 0
  fi
  if command -v ps >/dev/null 2>&1; then
    ps -p "$p" >/dev/null 2>&1
    return $?
  fi
  return 0
}

# print_holder — the six-field record at $lockdir, one "key=value" line each, missing files
# reading as empty. Never fails even on a partial/unreadable record.
print_holder() {
  echo "run-id=$(cat "$lockdir/run-id" 2>/dev/null)"
  echo "pid=$(cat "$lockdir/pid" 2>/dev/null)"
  echo "host=$(cat "$lockdir/host" 2>/dev/null)"
  echo "started-at=$(cat "$lockdir/started-at" 2>/dev/null)"
  echo "harness-version=$(cat "$lockdir/harness-version" 2>/dev/null)"
  echo "checkout-path=$(cat "$lockdir/checkout-path" 2>/dev/null)"
}

# remove_lock — bounded deletion: rm -f only the six known filenames, then rmdir (never rm -rf,
# and never anywhere outside $lockdir). run-id is removed last: it is the file a new holder creates
# exclusively (take_lock), so while it stands nobody else can take this directory and then lose its
# other files to this rm. An rmdir failure (an unexpected extra file inside, or a new holder's
# record) is reported, not forced.
remove_lock() {
  rm -f "$lockdir/pid" "$lockdir/host" "$lockdir/started-at" \
        "$lockdir/harness-version" "$lockdir/checkout-path" "$lockdir/run-id"
  if ! rmdir "$lockdir" 2>/dev/null; then
    echo "harness-lock.sh: warning: rmdir $lockdir failed — an unexpected file may remain inside it" >&2
  fi
}

# remove_reclaim — bounded deletion of the reclaim marker (#482): rm -f the one known file, then
# rmdir (never rm -rf, and never anywhere outside $reclaimdir). An rmdir failure is reported, not
# forced.
remove_reclaim() {
  rm -f "$reclaimdir/pid"
  if ! rmdir "$reclaimdir" 2>/dev/null; then
    echo "harness-lock.sh: warning: rmdir $reclaimdir failed — an unexpected file may remain inside it" >&2
  fi
}

# create_exclusive DIR FILE TEXT — returns 0 only to the one process that made DIR/FILE, holding
# TEXT. Both steps must succeed: the plain `mkdir` (never `-p`) counts any existing directory as
# held, and `set -C` makes the redirection refuse a file that already exists, which settles the case
# where `mkdir` reports success to two racing calls (uutils, the default on Ubuntu 26.04). The
# subshell keeps `set -C` from the rest of the script. A caller that gets non-zero removes nothing.
create_exclusive() {
  mkdir "$1" 2>/dev/null || return 1
  ( set -C; printf '%s' "$3" > "$1/$2" ) 2>/dev/null
}

# write_record PID — writes the other five files of a newly (re)acquired lock (take_lock has
# already created run-id), using PID as the recorded pid.
write_record() {
  local p="$1"
  printf '%s' "$p" > "$lockdir/pid"
  printf '%s' "$(uname -n)" > "$lockdir/host"
  printf '%s' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" > "$lockdir/started-at"
  printf '%s' "$version" > "$lockdir/harness-version"
  printf '%s' "$(pwd -P)" > "$lockdir/checkout-path"
}

# take_lock OWNER — takes the free lock for OWNER's pid: returns 0 once this process has made lock/
# and its run-id (run-<UTC stamp>-<pid>) and written the rest of the record, 1 when it has not.
take_lock() {
  create_exclusive "$lockdir" run-id "run-$(date -u +%Y%m%dT%H%M%SZ)-$1" || return 1
  write_record "$1"
  return 0
}

# --- run journal (#251) --------------------------------------------------------------------------
# Explicit character lists throughout (never ranges): bash 3.2 `case` ranges follow the locale.

# journal_runid_ok ID — the run-id shape: run-<8 digits>T<6 digits>Z-<1-10 digits>.
journal_runid_ok() {
  local id="$1" suffix
  case "$id" in
    run-[0123456789][0123456789][0123456789][0123456789][0123456789][0123456789][0123456789][0123456789]T[0123456789][0123456789][0123456789][0123456789][0123456789][0123456789]Z-*) ;;
    *) return 1 ;;
  esac
  suffix="${id#run-????????T??????Z-}"
  case "$suffix" in
    ''|*[!0123456789]*) return 1 ;;
  esac
  [ "${#suffix}" -le 10 ]
}

# journal_value_ok KIND VALUE — KIND is slug | harness | num | retries | branch | path.
journal_value_ok() {
  local kind="$1" v="$2"
  case "$kind" in
    slug)
      case "$v" in ''|-*|*[!abcdefghijklmnopqrstuvwxyz0123456789-]*) return 1 ;; esac
      [ "${#v}" -le 40 ]
      ;;
    harness)
      case "$v" in ''|*[!0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz.+-]*) return 1 ;; esac
      [ "${#v}" -le 32 ]
      ;;
    num)
      case "$v" in ''|0*|*[!0123456789]*) return 1 ;; esac
      [ "${#v}" -le 10 ]
      ;;
    retries)
      case "$v" in ''|*[!0123456789]*) return 1 ;; esac
      case "$v" in 0?*) return 1 ;; esac
      [ "${#v}" -le 3 ]
      ;;
    branch)
      case "$v" in ''|-*|/*|*..*|*//*|*[!0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz._/-]*) return 1 ;; esac
      [ "${#v}" -le 100 ]
      ;;
    path)
      case "$v" in ''|-*|/*|*..*|*//*|*[!0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz._/@+-]*) return 1 ;; esac
      [ "${#v}" -le 200 ]
      ;;
    *) return 1 ;;
  esac
}

# journal_session — prints CLAUDE_CODE_SESSION_ID only when it is wholly [A-Za-z0-9-]{1,64};
# otherwise prints nothing (the empty string), never a sanitized fragment.
journal_session() {
  local s="${CLAUDE_CODE_SESSION_ID:-}"
  case "$s" in
    ''|*[!0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz-]*) return 0 ;;
  esac
  [ "${#s}" -le 64 ] && printf '%s' "$s"
  return 0
}

# journal_append FILE LINE — one append, refusing a symlink or non-regular file/directory at the
# journal path. Writes nothing to stdout; on failure one stderr `warning: journal` line, return 1.
journal_append() {
  local file="$1" line="$2"
  if [ -L "$journaldir" ] || { [ -e "$journaldir" ] && [ ! -d "$journaldir" ]; }; then
    echo "harness-lock.sh: warning: journal directory $journaldir is a symlink or not a directory — not written" >&2
    return 1
  fi
  if [ -L "$file" ] || { [ -e "$file" ] && [ ! -f "$file" ]; }; then
    echo "harness-lock.sh: warning: journal file $file is a symlink or not a regular file — not written" >&2
    return 1
  fi
  if ! mkdir -p "$journaldir" 2>/dev/null; then
    echo "harness-lock.sh: warning: journal directory $journaldir could not be created — not written" >&2
    return 1
  fi
  if ! { printf '%s\n' "$line" >> "$file"; } 2>/dev/null; then
    echo "harness-lock.sh: warning: journal append to $file failed — not written" >&2
    return 1
  fi
  return 0
}

# journal_lock_event EVENT RUNID [RECLAIMED_RUNID] — the script's own acquire/release/release-force
# record. Best effort: always returns 0, so the caller's exit status and stdout are untouched.
journal_lock_event() {
  local event="$1" rid="$2" reclaimed="${3:-}" ts rec host hv pid
  journal_runid_ok "$rid" || return 0
  ts="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
  rec='{"v":1,"ts":"'"$ts"'","run_id":"'"$rid"'","event":"'"$event"'","session":"'"$(journal_session)"'"'
  if [ "$event" = "acquire" ]; then
    host="$(uname -n 2>/dev/null | LC_ALL=C tr -cd 'A-Za-z0-9._-' | cut -c1-64)"
    [ -n "$host" ] || host="unknown"
    hv="$(printf '%s' "$version" | LC_ALL=C tr -cd 'A-Za-z0-9.+-' | cut -c1-32)"
    pid="$(cat "$lockdir/pid" 2>/dev/null || true)"
    case "$pid" in ''|*[!0123456789]*) pid="" ;; esac
    pid="$(printf '%s' "$pid" | cut -c1-10)"
    rec="$rec"',"host":"'"$host"'","pid":"'"$pid"'","harness_version":"'"$hv"'"'
    if [ -n "$reclaimed" ] && journal_runid_ok "$reclaimed"; then
      rec="$rec"',"reclaimed_run_id":"'"$reclaimed"'"'
    fi
  fi
  rec="$rec}"
  journal_append "$journaldir/$rid.jsonl" "$rec" || true
  return 0
}

# prune_journal CURRENT_ID — keep the newest JOURNAL_KEEP run-shaped files directly under the
# journal directory (lexical order = chronological). Never removes the current run's file, never
# touches a non-matching name, and deletes with one `rm -f` per file (never a recursive delete).
# Always returns 0.
prune_journal() {
  local current="$1.jsonl" f name names="" total=0 excess old
  { [ -d "$journaldir" ] && [ ! -L "$journaldir" ]; } || return 0
  for f in "$journaldir"/run-*.jsonl; do
    [ -f "$f" ] && [ ! -L "$f" ] || continue
    name="${f##*/}"
    journal_runid_ok "${name%.jsonl}" || continue
    names="$names$name
"
    total=$((total + 1))
  done
  [ "$total" -gt "$JOURNAL_KEEP" ] || return 0
  excess=$((total - JOURNAL_KEEP))
  while IFS= read -r old; do
    [ "$excess" -gt 0 ] || break
    [ -n "$old" ] || continue
    [ "$old" = "$current" ] && continue
    rm -f "$journaldir/$old"
    excess=$((excess - 1))
  done <<EOF
$(printf '%s' "$names" | LC_ALL=C sort)
EOF
  return 0
}

# resolved_pid — computes ${CLAUDE_PID:-$PPID} per the header's RECORDED-PID RULE, printing one
# `note=` line (stderr) first when a present-but-non-digits CLAUDE_PID is ignored.
resolved_pid() {
  local raw="${CLAUDE_PID:-}"
  case "$raw" in
    '') printf '%s' "$PPID" ;;
    *[!0-9]*)
      echo "note=ignored non-digits CLAUDE_PID '$raw' — using \$PPID ($PPID) instead" >&2
      printf '%s' "$PPID"
      ;;
    *) printf '%s' "$raw" ;;
  esac
}

# reclaim_stale OBS_IDENT OWNER_PID — the critical section of a stale-lock reclaim (#482). The
# caller already holds the reclaim marker (create_exclusive gave it $reclaimdir) and releases it
# afterwards, on every path. OBS_IDENT is "<run-id>:<pid>" as the stale check saw it. Returns 0
# (acquired, the new run-id printed) or 3 (refused); never calls `exit`, and runs in the main shell,
# never inside a `$(…)`. Nothing is deleted unless the holder record is still exactly the one the
# stale check judged stale.
reclaim_stale() {
  local obs_ident="$1" owner="$2" now_pid now_ident
  now_pid="$(cat "$lockdir/pid" 2>/dev/null || true)"
  now_ident="$(cat "$lockdir/run-id" 2>/dev/null || true):$now_pid"
  if [ "$now_ident" != "$obs_ident" ]; then
    echo "harness-lock.sh: lock record changed since the stale check — refusing" >&2
    print_holder >&2
    echo "remedy: harness-lock.sh release --force" >&2
    return 3
  fi
  # Guards only the pid-reuse window (the identical record, its pid alive again); no fixture can
  # construct that, so this re-check is deliberately unpinned by dev/lock-tests.sh.
  if pid_alive "$now_pid"; then
    echo "harness-lock.sh: lock held by a live process (pid $now_pid) on this host — refusing" >&2
    print_holder >&2
    echo "remedy: harness-lock.sh release --force" >&2
    return 3
  fi
  # Same host, pid not alive -> stale. Print exactly one audit line quoting the stale record,
  # then reclaim.
  echo "stale reclaim: run-id=$(cat "$lockdir/run-id" 2>/dev/null) pid=$now_pid host=$(cat "$lockdir/host" 2>/dev/null) started-at=$(cat "$lockdir/started-at" 2>/dev/null) harness-version=$(cat "$lockdir/harness-version" 2>/dev/null) checkout-path=$(cat "$lockdir/checkout-path" 2>/dev/null)"
  remove_lock
  if ! take_lock "$owner"; then
    echo "harness-lock.sh: lost the race reclaiming the lock — refusing" >&2
    return 3
  fi
  journal_lock_event acquire "$(cat "$lockdir/run-id")" "${obs_ident%:*}"
  prune_journal "$(cat "$lockdir/run-id")"
  echo "run-id=$(cat "$lockdir/run-id")"
  return 0
}

# --- subcommands ---------------------------------------------------------------------------

cmd_acquire() {
  # --- argument parsing (#408) --------------------------------------------------------------
  # `--owner-pid <pid>` only; anything else (an unknown flag, a bare `--owner-pid` with no
  # value, or a stray positional argument) is a usage error. This runs in the MAIN shell, never
  # inside a `$(…)` command substitution, so a validation failure's `exit 2` actually aborts —
  # the same reason the owner-pid resolution and the daemon check below never run inside one.
  local owner_flag="" owner_flag_set=false
  while [ "$#" -gt 0 ]; do
    case "$1" in
      --owner-pid)
        shift
        if [ "$#" -eq 0 ]; then
          usage >&2
          exit 2
        fi
        owner_flag="$1"
        owner_flag_set=true
        shift
        ;;
      *)
        usage >&2
        exit 2
        ;;
    esac
  done

  # --- owner resolution (#408) --------------------------------------------------------------
  # Precedence: --owner-pid > TBF_OWNER_PID > ${CLAUDE_PID:-$PPID} (resolved_pid's existing
  # rule, note= fallback and all). The flag and the env var each get their OWN digits-only check
  # here — unlike CLAUDE_PID, a malformed explicit owner is a usage error, not a silent fallback.
  local used_pid
  if $owner_flag_set; then
    case "$owner_flag" in
      ''|*[!0-9]*)
        echo "harness-lock.sh: --owner-pid value must be digits-only, got '$owner_flag'" >&2
        exit 2
        ;;
      *) used_pid="$owner_flag" ;;
    esac
  elif [ -n "${TBF_OWNER_PID:-}" ]; then
    case "$TBF_OWNER_PID" in
      *[!0-9]*)
        echo "harness-lock.sh: TBF_OWNER_PID value must be digits-only, got '$TBF_OWNER_PID'" >&2
        exit 2
        ;;
      *) used_pid="$TBF_OWNER_PID" ;;
    esac
  else
    used_pid="$(resolved_pid)"
  fi

  # --- daemon refusal (#408) ----------------------------------------------------------------
  # Read-only: the resolved owner's own command line, capture-then-test (never piped into
  # `grep -q` — CLAUDE.md's grep-quiet-mode class, #255). A command line naming "app-server"
  # is a Codex managed app-server daemon (ADR 0002 amendment 2026-09-26(2)) — such an owner
  # outlives every session it serves, so a lock recorded against it could never be reclaimed.
  # When `ps` can't answer (empty output — e.g. Git-Bash's `ps` has no `-o`), this fails OPEN
  # (proceeds) rather than refuse on a guess; see the header's HONEST LIMITS.
  local owner_cmd
  owner_cmd="$(ps -o command= -p "$used_pid" 2>/dev/null || true)"
  case "$owner_cmd" in
    *app-server*)
      echo "harness-lock.sh: owner pid $used_pid is a Codex app-server daemon (command: $owner_cmd) — a daemon outlives every session it serves, so its lock would never be reclaimed; run the harness with codex --no-daemon instead" >&2
      exit 2
      ;;
  esac

  if ! mkdir -p "$lockroot" 2>/dev/null; then
    echo "harness-lock.sh: cannot create $lockroot (unwritable git dir?) — out of scope, see header" >&2
    exit 2
  fi

  if take_lock "$used_pid"; then
    journal_lock_event acquire "$(cat "$lockdir/run-id")"
    prune_journal "$(cat "$lockdir/run-id")"
    echo "run-id=$(cat "$lockdir/run-id")"
    exit 0
  fi

  # Lock already held — apply the reclaim rule.
  local held_pid held_host held_runid this_host bad_record
  held_runid="$(cat "$lockdir/run-id" 2>/dev/null || true)"
  held_pid="$(cat "$lockdir/pid" 2>/dev/null || true)"
  held_host="$(cat "$lockdir/host" 2>/dev/null || true)"
  this_host="$(uname -n)"

  bad_record=false
  [ -n "$held_pid" ] || bad_record=true
  [ -n "$held_host" ] || bad_record=true
  case "$held_pid" in ''|*[!0-9]*) bad_record=true ;; esac

  if $bad_record; then
    echo "harness-lock.sh: lock held with an unreadable record — refusing to reclaim it" >&2
    print_holder >&2
    echo "remedy: harness-lock.sh release --force" >&2
    exit 3
  fi

  if [ "$held_host" != "$this_host" ]; then
    echo "harness-lock.sh: lock held by a different host ('$held_host') — refusing" >&2
    print_holder >&2
    echo "remedy: harness-lock.sh release --force" >&2
    exit 3
  fi

  if pid_alive "$held_pid"; then
    echo "harness-lock.sh: lock held by a live process (pid $held_pid) on this host — refusing" >&2
    print_holder >&2
    echo "remedy: harness-lock.sh release --force" >&2
    exit 3
  fi

  # Same host, pid not alive -> stale. Two contenders can both reach this point for one holder, so
  # the reclaim is serialized behind the marker (see the header's RECLAIM MARKER). A marker already
  # present means a reclaim is in progress or was interrupted: refuse at once — never wait on it,
  # never clear it here.
  if ! create_exclusive "$reclaimdir" pid "$$"; then
    echo "harness-lock.sh: a stale-lock reclaim is already in progress or was interrupted (marker $reclaimdir, pid $(cat "$reclaimdir/pid" 2>/dev/null)) — refusing" >&2
    print_holder >&2
    echo "remedy: harness-lock.sh release --force" >&2
    exit 3
  fi
  local rc
  reclaim_stale "$held_runid:$held_pid" "$used_pid"; rc=$?
  remove_reclaim
  exit "$rc"
}

cmd_release() {
  local arg="${1:-}"

  if [ "$arg" != "--force" ] && [ -z "$arg" ]; then
    usage >&2
    exit 2
  fi

  # --force also clears a reclaim marker (#482), whether or not the lock directory exists;
  # `release <run-id>` never touches it.
  if [ "$arg" = "--force" ] && [ -d "$reclaimdir" ]; then
    echo "reclaim=cleared"
    echo "reclaim-pid=$(cat "$reclaimdir/pid" 2>/dev/null)"
    remove_reclaim
  fi

  if [ ! -d "$lockdir" ]; then
    echo "released=none"
    exit 0
  fi

  if [ "$arg" = "--force" ]; then
    print_holder
    local forced_id
    forced_id="$(cat "$lockdir/run-id" 2>/dev/null || true)"
    remove_lock
    journal_lock_event release-force "$forced_id"
    exit 0
  fi

  local stored
  stored="$(cat "$lockdir/run-id" 2>/dev/null || true)"
  if [ "$stored" = "$arg" ]; then
    remove_lock
    journal_lock_event release "$stored"
    exit 0
  fi

  echo "harness-lock.sh: run-id mismatch — refusing to release a lock this run did not acquire" >&2
  print_holder >&2
  echo "remedy: harness-lock.sh release --force" >&2
  exit 3
}

cmd_status() {
  if [ -d "$lockdir" ]; then
    echo "state=held"
    echo "lock-path=$lockdir"
    print_holder
  else
    echo "state=free"
    echo "lock-path=$lockdir"
  fi
  # After the holder record, and never starting with pid=/host=/state= (bin/codex-scheduled-run.sh
  # parses those with `sed -n 's/^pid=//p' | head -1`).
  if [ -d "$reclaimdir" ]; then
    echo "reclaim=held"
    echo "reclaim-pid=$(cat "$reclaimdir/pid" 2>/dev/null)"
  fi
  exit 0
}

# journal_wave_die MESSAGE — one stderr reason and exit 2.
journal_wave_die() {
  echo "harness-lock.sh: journal: stage=wave: $1" >&2
  exit 2
}

# journal_wave_entry KEY VALUE — checks one `<issue>:<reason>[:<path>]` value of a `left=` or
# `waited=` argument, split on its first two colons (a colon left in the path fails the path's
# character set). A value with no colon reads as its own reason, and no number is a reason, so it
# is refused too. Sets entry_issue and entry_json, both local to the caller.
journal_wave_entry() {
  local key="$1" v="$2" rest reason path="" has_path=false
  entry_issue="${v%%:*}"
  rest="${v#*:}"
  reason="${rest%%:*}"
  case "$rest" in *:*) path="${rest#*:}"; has_path=true ;; esac
  journal_value_ok num "$entry_issue" || journal_wave_die "$key needs an issue number first"
  journal_value_ok slug "$reason" || journal_wave_die "bad reason in $key"
  case " $WAVE_REASONS " in
    *" $reason "*) ;;
    *) journal_wave_die "$key reason must be one of: $WAVE_REASONS" ;;
  esac
  entry_json='{"issue":'"$entry_issue"',"reason":"'"$reason"'"'
  case "$reason" in
    overlap|behind-open-pr)
      journal_value_ok path "$path" || journal_wave_die "$key reason $reason needs a path of 1-200 characters from A-Za-z0-9._/@+-, with no leading '/' or '-', no '..' and no '//'"
      ;;
    *)
      [ "$has_path" = false ] || journal_wave_die "$key reason $reason takes no path"
      ;;
  esac
  [ "$has_path" = false ] || entry_json="$entry_json"',"path":"'"$path"'"'
  entry_json="$entry_json}"
}

# journal_wave_parse KEY=VALUE... — the whole `stage=wave` argument list (#755). Runs in the main
# shell, never inside `$(…)`, so that a rejection's exit 2 ends the script. Sets f_stage,
# f_outcome and f_wave_json, all local to the caller. The lists are strings, not arrays: an empty
# array under `set -u` fails on bash 3.2.
journal_wave_parse() {
  local a k v n rest entry_issue entry_json
  local wave="" issues="" waited="" left="" count=0 left_count=0
  local seen_issues=" " seen_waited=" " seen_left=" "
  for a in "$@"; do
    case "$a" in
      *=*) ;;
      *) journal_wave_die "expected key=value, got '$a'" ;;
    esac
    k="${a%%=*}"
    v="${a#*=}"
    case "$k" in
      stage)
        # The value is compared too: an empty first `stage=` would pass the duplicate test.
        [ -z "$f_stage" ] && [ "$v" = "wave" ] || journal_wave_die "takes one stage key, stage=wave"
        f_stage="$v"
        ;;
      outcome)
        [ -z "$f_outcome" ] || journal_wave_die "duplicate key 'outcome'"
        [ "$v" = "cut" ] || journal_wave_die "outcome must be cut"
        f_outcome="$v"
        ;;
      wave)
        [ -z "$wave" ] || journal_wave_die "duplicate key 'wave'"
        journal_value_ok num "$v" || journal_wave_die "bad value for 'wave'"
        wave="$v"
        ;;
      issues)
        [ -z "$issues" ] || journal_wave_die "duplicate key 'issues'"
        rest="$v,"
        while [ -n "$rest" ]; do
          n="${rest%%,*}"
          rest="${rest#*,}"
          journal_value_ok num "$n" || journal_wave_die "issues takes issue numbers separated by commas"
          case "$seen_issues" in *" $n "*) journal_wave_die "issue $n is listed twice in issues" ;; esac
          seen_issues="$seen_issues$n "
          issues="$issues${issues:+,}$n"
          count=$((count + 1))
        done
        [ "$count" -le "$WAVE_MAX_ISSUES" ] || journal_wave_die "a wave holds at most $WAVE_MAX_ISSUES issues"
        ;;
      waited)
        journal_wave_entry waited "$v"
        case "$seen_waited" in *" $entry_issue "*) journal_wave_die "issue $entry_issue has two waited entries" ;; esac
        seen_waited="$seen_waited$entry_issue "
        waited="$waited${waited:+,}$entry_json"
        ;;
      left)
        journal_wave_entry left "$v"
        case "$seen_left" in *" $entry_issue "*) journal_wave_die "issue $entry_issue has two left entries" ;; esac
        seen_left="$seen_left$entry_issue "
        left="$left${left:+,}$entry_json"
        left_count=$((left_count + 1))
        [ "$left_count" -le "$WAVE_MAX_LEFT" ] || journal_wave_die "at most $WAVE_MAX_LEFT left entries"
        ;;
      *) journal_wave_die "unknown key '$k'" ;;
    esac
  done
  [ -n "$f_outcome" ] && [ -n "$wave" ] && [ -n "$issues" ] || journal_wave_die "outcome, wave and issues are required"
  # Membership is checked after the walk: an entry may precede `issues=`. Each list holds digits
  # only, so the unquoted expansions split into issue numbers and nothing else.
  for n in $seen_left; do
    case "$seen_issues" in *" $n "*) journal_wave_die "left issue $n is in this wave" ;; esac
  done
  for n in $seen_waited; do
    case "$seen_issues" in *" $n "*) ;; *) journal_wave_die "waited issue $n is not in this wave" ;; esac
  done
  f_wave_json=',"wave":'"$wave"',"issues":['"$issues"'],"waited":['"$waited"'],"left_out":['"$left"']'
}

cmd_journal() {
  if [ "$#" -lt 4 ]; then
    usage >&2
    exit 2
  fi
  local rid="$1" a k v
  shift
  if ! journal_runid_ok "$rid"; then
    echo "harness-lock.sh: journal: run id must look like run-<YYYYMMDD>T<HHMMSS>Z-<pid>, got '$rid'" >&2
    exit 2
  fi
  local f_stage="" f_issue="" f_outcome="" f_retries="" f_deploy="" f_harness="" f_pr="" f_branch="" f_reason=""
  local f_wave_json="" wave_form=false
  for a in "$@"; do
    [ "$a" != "stage=wave" ] || wave_form=true
  done
  # A `stage=wave` call has its own grammar. Once it has parsed, the arguments are cleared, so the
  # key loop below runs over none; on any other stage a wave key reaches its "unknown key" branch.
  if "$wave_form"; then
    journal_wave_parse "$@"
    set --
  fi
  for a in "$@"; do
    case "$a" in
      *=*) ;;
      *) echo "harness-lock.sh: journal: expected key=value, got '$a'" >&2; exit 2 ;;
    esac
    k="${a%%=*}"
    v="${a#*=}"
    case "$k" in
      stage)
        [ -z "$f_stage" ] || { echo "harness-lock.sh: journal: duplicate key '$k'" >&2; exit 2; }
        journal_value_ok slug "$v" || { echo "harness-lock.sh: journal: bad value for '$k'" >&2; exit 2; }
        f_stage="$v"
        ;;
      issue)
        [ -z "$f_issue" ] || { echo "harness-lock.sh: journal: duplicate key '$k'" >&2; exit 2; }
        journal_value_ok num "$v" || { echo "harness-lock.sh: journal: bad value for '$k'" >&2; exit 2; }
        f_issue="$v"
        ;;
      outcome)
        [ -z "$f_outcome" ] || { echo "harness-lock.sh: journal: duplicate key '$k'" >&2; exit 2; }
        journal_value_ok slug "$v" || { echo "harness-lock.sh: journal: bad value for '$k'" >&2; exit 2; }
        f_outcome="$v"
        ;;
      retries)
        [ -z "$f_retries" ] || { echo "harness-lock.sh: journal: duplicate key '$k'" >&2; exit 2; }
        journal_value_ok retries "$v" || { echo "harness-lock.sh: journal: bad value for '$k'" >&2; exit 2; }
        f_retries="$v"
        ;;
      deploy)
        [ -z "$f_deploy" ] || { echo "harness-lock.sh: journal: duplicate key '$k'" >&2; exit 2; }
        journal_value_ok slug "$v" || { echo "harness-lock.sh: journal: bad value for '$k'" >&2; exit 2; }
        f_deploy="$v"
        ;;
      harness)
        [ -z "$f_harness" ] || { echo "harness-lock.sh: journal: duplicate key '$k'" >&2; exit 2; }
        journal_value_ok harness "$v" || { echo "harness-lock.sh: journal: bad value for '$k'" >&2; exit 2; }
        f_harness="$v"
        ;;
      pr)
        [ -z "$f_pr" ] || { echo "harness-lock.sh: journal: duplicate key '$k'" >&2; exit 2; }
        journal_value_ok num "$v" || { echo "harness-lock.sh: journal: bad value for '$k'" >&2; exit 2; }
        f_pr="$v"
        ;;
      branch)
        [ -z "$f_branch" ] || { echo "harness-lock.sh: journal: duplicate key '$k'" >&2; exit 2; }
        journal_value_ok branch "$v" || { echo "harness-lock.sh: journal: bad value for '$k'" >&2; exit 2; }
        f_branch="$v"
        ;;
      reason)
        [ -z "$f_reason" ] || { echo "harness-lock.sh: journal: duplicate key '$k'" >&2; exit 2; }
        journal_value_ok slug "$v" || { echo "harness-lock.sh: journal: bad value for '$k'" >&2; exit 2; }
        f_reason="$v"
        ;;
      *)
        echo "harness-lock.sh: journal: unknown key '$k'" >&2
        exit 2
        ;;
    esac
  done
  if [ "$f_stage" = "run" ]; then
    if [ -n "$f_issue$f_retries$f_deploy$f_harness$f_pr$f_branch" ] || [ "$f_outcome" != "stopped" ]; then
      echo "harness-lock.sh: journal: stage=run takes only outcome=stopped and reason=<one of: $RUN_STOP_REASONS>" >&2
      exit 2
    fi
    case " $RUN_STOP_REASONS " in
      *" $f_reason "*) ;;
      *)
        echo "harness-lock.sh: journal: stage=run reason must be one of: $RUN_STOP_REASONS" >&2
        exit 2
        ;;
    esac
  elif [ "$f_stage" = "wave" ]; then
    : # journal_wave_parse has already validated the whole record
  elif [ -z "$f_stage" ] || [ -z "$f_issue" ] || [ -z "$f_outcome" ]; then
    echo "harness-lock.sh: journal: stage, issue and outcome are required (stage=run and stage=wave take no issue)" >&2
    exit 2
  fi

  local file="$journaldir/$rid.jsonl"
  if [ -L "$journaldir" ] || { [ -e "$journaldir" ] && [ ! -d "$journaldir" ]; } \
     || [ -L "$file" ] || [ ! -f "$file" ]; then
    echo "harness-lock.sh: journal: no regular journal file for $rid — mistyped run id, or acquire's record failed (or the path is a symlink)" >&2
    exit 1
  fi

  local rec
  rec='{"v":1,"ts":"'"$(date -u +%Y-%m-%dT%H:%M:%SZ)"'","run_id":"'"$rid"'","event":"stage","session":"'"$(journal_session)"'","stage":"'"$f_stage"'"'
  [ -z "$f_issue" ]   || rec="$rec"',"issue":'"$f_issue"
  rec="$rec"',"outcome":"'"$f_outcome"'"'
  [ -z "$f_retries" ] || rec="$rec"',"retries":'"$f_retries"
  [ -z "$f_deploy" ]  || rec="$rec"',"deploy":"'"$f_deploy"'"'
  [ -z "$f_harness" ] || rec="$rec"',"harness":"'"$f_harness"'"'
  [ -z "$f_pr" ]      || rec="$rec"',"pr":'"$f_pr"
  [ -z "$f_branch" ]  || rec="$rec"',"branch":"'"$f_branch"'"'
  [ -z "$f_reason" ]  || rec="$rec"',"reason":"'"$f_reason"'"'
  rec="$rec$f_wave_json}"
  if journal_append "$file" "$rec"; then
    echo "journal=written"
    exit 0
  fi
  exit 1
}

# --- dispatch ------------------------------------------------------------------------------

sub="${1:-}"
case "$sub" in
  -h|--help) usage; exit 0 ;;
esac
case " $LOCK_SUBCOMMANDS " in
  *" $sub "*) : ;;
  *) usage >&2; exit 2 ;;
esac
shift

common="$(git rev-parse --git-common-dir 2>/dev/null)"
if [ -z "$common" ]; then
  echo "harness-lock.sh: not inside a git repository (git rev-parse --git-common-dir failed)" >&2
  exit 2
fi
common_abs="$(cd "$common" 2>/dev/null && pwd -P)"
if [ -z "$common_abs" ]; then
  echo "harness-lock.sh: could not resolve the git common dir to an absolute path: $common" >&2
  exit 2
fi
lockroot="$common_abs/trail-blazer"
lockdir="$lockroot/lock"
reclaimdir="$lockroot/reclaim"
journaldir="$lockroot/journal"

version="unknown"
if command -v jq >/dev/null 2>&1; then
  v="$(jq -r '.version // "unknown"' "$script_dir/../.claude-plugin/plugin.json" 2>/dev/null || true)"
  [ -n "$v" ] && [ "$v" != "null" ] && version="$v"
fi

case "$sub" in
  acquire) cmd_acquire "$@" ;;
  release) cmd_release "$@" ;;
  status)  cmd_status "$@" ;;
  journal) cmd_journal "$@" ;;
esac
