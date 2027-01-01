#!/usr/bin/env bash
#
# run-log.sh — the local suite log (#826): one line for each run of a suite or of the mutant driver
# in this repo, and a summary of those lines.
#
# Sourced by dev/selfcheck.sh, every dev/*-tests.sh and dev/mutant-driver.sh:
#   runlog_start "$@"   before any argument is shifted
#   runlog_fail NAME    for each failing case (dev/selfcheck.sh: the assertion id)
#   runlog_end          right after the final "== summary:" footer; reads the caller's pass and fail
# Sourcing prints nothing. None of the three prints anything, ends the caller or returns non-zero.
# Run directly, `bash dev/local/run-log.sh [-h|--help]` prints the summary of the log.
#
# The folder is not dev/ itself because every dev/*.sh has to be a CI step (gate assertion 4.9).
#
# Fields, tab-separated, one line per run:
#   1 start time, UTC, such as 2027-01-01T00:00:00Z
#   2 whole seconds
#   3 command, dev/<script>
#   4 pass or fail: fail when the fail count is above 0 or a failing name was recorded
#   5 pass count
#   6 fail count
#   7 checkout path: the folder two levels above this file
#   8 arguments, joined by spaces, control characters as spaces; "-" when none
#   9 failing names, separated by spaces, whitespace inside a name as "_"; "-" when none
#
# Location: TBF_RUN_LOG=<path> names the file (a relative path is taken from the folder the run
# starts in), whether or not CI is set; TBF_RUN_LOG=off turns recording off. With it unset or empty,
# nothing is written when CI is non-empty, and otherwise the file is
# <git common dir>/trail-blazer/suite-runs.tsv, where the git common dir is
#   - <checkout>/.git when that is a directory;
#   - what `git rev-parse --git-common-dir` prints there when .git is a file (a linked worktree);
#   - else the git-dir= line of <checkout>/../../.tbf-scratch-root, a regular file that is not a
#     symlink (a `harness-scratch.sh copy`).
# With none of these nothing is written. git is never asked about a folder with no .git of its own.
#
# Only the outermost run records: runlog_start exports TBF_RUN_LOG=off, so a suite that another
# suite or the driver starts writes nothing (dev/repeat-cases.sh sets the same for its runs).
#
# Limits: a run that is killed, dies before its footer, matches no case or stops on a usage error
# leaves no line, and neither do the driver's "0 pass, 0 fail" exits. Two very long lines written at
# the same moment may interleave; the summary counts a line without nine fields as unreadable. The
# file only grows, and is safe to delete.

# runlog_base — the folder two levels above this file, as a physical path; nothing when unreadable.
runlog_base() {
  (cd "$(dirname "${BASH_SOURCE[0]}")/../.." >/dev/null 2>&1 && env pwd -P)
}

# runlog_default_file BASE — the log of the checkout or scratch copy at BASE; status 1 when it has
# none.
runlog_default_file() {
  local base="$1" dir="" line marker
  [ -n "$base" ] || return 1
  marker="$base/../../.tbf-scratch-root"
  if [ -d "$base/.git" ]; then
    dir="$base/.git"
  elif [ -f "$base/.git" ]; then
    dir="$(unset GIT_DIR GIT_WORK_TREE GIT_COMMON_DIR
      cd "$base" >/dev/null 2>&1 && git rev-parse --git-common-dir 2>/dev/null)"
    case "$dir" in ''|/*) ;; *) dir="$base/$dir" ;; esac
  elif [ -f "$marker" ] && [ ! -L "$marker" ]; then
    while IFS= read -r line; do
      case "$line" in git-dir=*) dir="${line#git-dir=}" ;; esac
    done 2>/dev/null < "$marker"
  fi
  [ -n "$dir" ] && [ -d "$dir" ] || return 1
  printf '%s/trail-blazer/suite-runs.tsv\n' "$dir"
}

runlog_start() {
  local setting="${TBF_RUN_LOG:-}" base now IFS=' '
  runlog_file=""; runlog_names=""; runlog_args=""; runlog_cmd=""; runlog_checkout=""
  runlog_epoch=""; runlog_utc=""
  # Every child inherits this, so only the outermost run records.
  export TBF_RUN_LOG=off
  case "$setting" in
    off) return 0 ;;
    /*) runlog_file="$setting" ;;
    ?*) runlog_file="$PWD/$setting" ;;
    *) [ -z "${CI:-}" ] || return 0 ;;
  esac
  base="$(runlog_base)"
  [ -n "$runlog_file" ] || runlog_file="$(runlog_default_file "$base")" || return 0
  runlog_cmd="dev/${0##*/}"
  runlog_checkout="${base//[[:cntrl:]]/ }"
  [ -n "$runlog_checkout" ] || runlog_checkout="-"
  runlog_args="$*"
  runlog_args="${runlog_args//[[:cntrl:]]/ }"
  [ -n "$runlog_args" ] || runlog_args="-"
  now="$(command date -u '+%s %Y-%m-%dT%H:%M:%SZ' 2>/dev/null)"
  runlog_epoch="${now%% *}"
  runlog_utc="${now#* }"
  [ -n "$runlog_utc" ] || runlog_utc="-"
  return 0
}

runlog_fail() {
  local name="${1:-}"
  runlog_names="${runlog_names:-}${runlog_names:+ }${name//[[:space:]]/_}"
  return 0
}

# The time comes from `date`, not SECONDS: dev/hook-tests.sh declares a local SECONDS.
runlog_end() {
  [ -n "${runlog_file:-}" ] || return 0
  local end secs=0 result=pass passed="${pass:-0}" failed="${fail:-0}"
  end="$(command date -u '+%s' 2>/dev/null)"
  # Both readings must be digits: anything else in arithmetic under `set -u` would end the caller.
  case "$runlog_epoch" in ''|*[!0-9]*) end="" ;; esac
  case "$end" in ''|*[!0-9]*) ;; *) secs=$(( end - runlog_epoch )) ;; esac
  if [ "$failed" -gt 0 ] || [ -n "$runlog_names" ]; then result=fail; fi
  {
    command mkdir -p "${runlog_file%/*}" &&
      { [ ! -e "$runlog_file" ] || [ -f "$runlog_file" ]; } &&
      printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$runlog_utc" "$secs" "$runlog_cmd" \
        "$result" "$passed" "$failed" "$runlog_checkout" "$runlog_args" "${runlog_names:--}" \
        >> "$runlog_file"
  } 2>/dev/null
  return 0
}

runlog_usage() {
  cat <<'EOF'
usage: bash dev/local/run-log.sh [-h|--help]

Summarizes the local suite log: per command the runs, the failed runs, how many of those failed in
a scratch copy, the total seconds, and each failed case with its count. TBF_RUN_LOG=<path> reads
that file instead of this checkout's own log.
EOF
}

# runlog_summary [-h|--help] — reads the log, whether or not CI is set. TBF_RUN_LOG=off turns
# recording off, not reading, so here it means the checkout's own log.
runlog_summary() {
  local file="" setting="${TBF_RUN_LOG:-}" tab
  if [ "$#" -gt 0 ]; then
    case "$#:$1" in
      1:-h|1:--help) runlog_usage; return 0 ;;
      *) runlog_usage >&2; return 2 ;;
    esac
  fi
  case "$setting" in
    ''|off)
      file="$(runlog_default_file "$(runlog_base)")" || {
        echo "run-log: no suite log location for this folder; set TBF_RUN_LOG=<path>" >&2
        return 1
      }
      ;;
    /*) file="$setting" ;;
    *) file="$PWD/$setting" ;;
  esac
  if [ ! -f "$file" ]; then
    echo "no suite runs recorded in $file"
    return 0
  fi
  tab="$(printf '\t')"
  # awk prints "part, command, kind, count, name, text" rows; sort orders them and cut keeps text.
  RUNLOG_SHOWN="$file" LC_ALL=C awk -F'\t' '
    NF != 9 { bad++; next }
    {
      total++
      if (total == 1 || $1 < first) first = $1
      if (total == 1 || $1 > last) last = $1
      runs[$3]++
      secs[$3] += $2
      if ($4 == "fail") {
        failed[$3]++
        if (index($7, "/tbf-scratch-")) copies[$3]++
      }
      if ($9 != "-") {
        n = split($9, names, " ")
        for (i = 1; i <= n; i++) count[$3 "\t" names[i]]++
      }
    }
    END {
      file = ENVIRON["RUNLOG_SHOWN"]
      if (total) print "0\t\t0\t0\t\t== suite runs: " total " from " first " to " last ", " file " =="
      else print "0\t\t0\t0\t\tno suite runs recorded in " file
      for (c in runs)
        printf "1\t%s\t0\t0\t\t%s runs=%d failed=%d in-copies=%d seconds=%d\n", c, c, runs[c], failed[c], copies[c], secs[c]
      for (k in count) {
        split(k, part, "\t")
        printf "1\t%s\t1\t%d\t%s\t    %d %s\n", part[1], count[k], part[2], count[k], part[2]
      }
      if (bad) print "2\t\t0\t0\t\tunreadable lines: " bad
    }
  ' "$file" | LC_ALL=C sort -t "$tab" -k1,1n -k2,2 -k3,3n -k4,4nr -k5,5 | cut -f6-
}

if [ "${BASH_SOURCE[0]}" = "$0" ]; then
  set -uo pipefail
  runlog_summary "$@"
  exit $?
fi
