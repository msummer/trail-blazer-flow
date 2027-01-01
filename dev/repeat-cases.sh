#!/usr/bin/env bash
#
# repeat-cases.sh — runs the test cases a change adds or edits many times in parallel, so that a
# case which fails only under load is caught before it merges (#789).
#
# Usage: bash dev/repeat-cases.sh [--since <ref>] [--list]
#        bash dev/repeat-cases.sh --case <suite> <name>
#        bash dev/repeat-cases.sh -h|--help
#   --since <ref>  the base to compare with: the comparison runs from `git merge-base <ref> HEAD`
#                  to the working tree. With no base (no --since, and REPEAT_CASES_SINCE empty or
#                  unset) no case runs.
#   --list         print the selected cases as "<suite> <name>" lines and run nothing.
#   --case <suite> <name>
#                  repeat that one case, to reproduce a failure. <suite> is a repo-relative path,
#                  such as dev/lock-tests.sh.
#   Environment: REPEAT_CASES_SINCE (--since wins), REPEAT_CASES_RUNS (runs of each case, default
#   40), REPEAT_CASES_JOBS (runs at once, default 12), REPEAT_CASES_BUDGET (seconds after which no
#   new run starts; default 60 + 30 x <selected cases>, at most 300).
#
# Selection, per changed dev/*-tests.sh: a case is selected when its row in the cases=() table is
# added or edited, or when a line inside its function is added, edited or deleted. A function named
# by several rows selects all of them. Changed lines that are in no row and no case function (a
# helper, a comment between cases) select nothing; their number is printed in a note. A function's
# end is found by asking `bash -n`, so a "}" inside a heredoc or a quoted program does not end it.
# A suite file git does not track yet counts as all added.
#
# The harness-* self-tests of dev/selfcheck-tests.sh and dev/doctor-tests.sh are not table rows, so
# they are never found from a diff; --case repeats one by name.
#
# Running: the runs are queued round-robin (run 1 of every case, then run 2), so a budget cut is
# spread over the cases. Each run is `bash <suite> "=<name>"` with HARNESS_FORGE=github and
# TBF_RUN_LOG=off (no line in the local suite log, dev/local/run-log.sh), stdin from /dev/null and
# no REPEAT_CASES_* or *_TESTS_SHARD variable. A run passes only when the suite
# exits 0 and prints its "  PASS  <name> — " line; a run that leaves no result failed. A case that
# no run started for is reported SKIP and fails nothing.
#
# Exit: 0 no run failed, or nothing to do; 1 a run failed; 2 a usage error, a base that cannot be
# used, or a changed suite that cannot be parsed (then nothing runs).
#
# Writes only under its own `mktemp -d` root, removed by an EXIT trap. Needs git, xargs and bash.
set -uo pipefail

self_dir="$(cd "$(dirname "$0")" && pwd)"
root="$(cd "$self_dir/.." && pwd)"
self="$self_dir/$(basename "$0")"

# run_one WORK CASE RUN — one run of one case. The result file is written last, so a run that dies
# part way leaves none.
run_one() {
  local work="$1" i="$2" run="$3" suite name out rc var
  if [ "$(date +%s)" -ge "$(cat "$work/deadline")" ]; then
    printf 'skipped' > "$work/res.$i.$run"
    return 0
  fi
  { IFS= read -r suite; IFS= read -r name; } < "$work/case.$i"
  for var in $(compgen -e); do
    case "$var" in REPEAT_CASES_*|*_TESTS_SHARD) unset "$var" ;; esac
  done
  out="$work/out.$i.$run"
  HARNESS_FORGE=github TBF_RUN_LOG=off "$BASH" "$root/$suite" "=$name" </dev/null >"$out" 2>&1
  rc=$?
  if [ "$rc" -eq 0 ] && awk -v want="  PASS  $name — " 'index($0, want) == 1 { found = 1 } END { exit !found }' "$out"; then
    rm -f "$out"
    printf 'pass' > "$work/res.$i.$run"
  else
    printf 'fail' > "$work/res.$i.$run"
  fi
}

# Internal worker mode, started by xargs below. The run is in a subshell so that the worker exits 0
# whatever happens to it: xargs stops launching when a child of its own dies by a signal.
if [ "${1:-}" = "--worker" ]; then
  ( run_one "$2" "$3" "$4" )
  exit 0
fi

usage() {
  cat <<'EOF'
usage: bash dev/repeat-cases.sh [--since <ref>] [--list]
       bash dev/repeat-cases.sh --case <suite> <name>

  --since <ref>          repeat the cases added or edited since this base
  --list                 print the selected cases and run nothing
  --case <suite> <name>  repeat one case; <suite> is a path such as dev/lock-tests.sh

Environment: REPEAT_CASES_SINCE, REPEAT_CASES_RUNS (40), REPEAT_CASES_JOBS (12),
REPEAT_CASES_BUDGET (seconds; 60 + 30 per case, at most 300).
EOF
}

usage_die() {
  echo "repeat-cases: $1" >&2
  usage >&2
  exit 2
}

cannot() {
  echo "repeat-cases: cannot select cases: $1" >&2
  exit 2
}

since="${REPEAT_CASES_SINCE:-}"
since_flag=0
list=0
case_suite=""
case_name=""
while [ "$#" -gt 0 ]; do
  case "$1" in
    -h|--help) usage; exit 0 ;;
    --since)
      [ "$#" -ge 2 ] && [ -n "$2" ] || usage_die "--since needs a ref"
      since="$2"; since_flag=1
      shift 2
      ;;
    --list) list=1; shift ;;
    --case)
      [ "$#" -ge 3 ] && [ -n "$2" ] && [ -n "$3" ] || usage_die "--case needs a suite and a case name"
      case_suite="$2"; case_name="$3"
      shift 3
      ;;
    *) usage_die "unknown argument: $1" ;;
  esac
done

runs="${REPEAT_CASES_RUNS:-40}"
jobs="${REPEAT_CASES_JOBS:-12}"
budget="${REPEAT_CASES_BUDGET:-}"
case "$runs" in *[!0-9]*|0*) usage_die "REPEAT_CASES_RUNS must be a positive integer, got '$runs'" ;; esac
case "$jobs" in *[!0-9]*|0*) usage_die "REPEAT_CASES_JOBS must be a positive integer, got '$jobs'" ;; esac
case "$budget" in
  ''|0) ;;
  *[!0-9]*|0*) usage_die "REPEAT_CASES_BUDGET must be a number of seconds, got '$budget'" ;;
esac

if [ -n "$case_suite" ]; then
  [ "$since_flag" -eq 0 ] && [ "$list" -eq 0 ] || usage_die "--case takes neither --since nor --list"
  case "$case_suite" in
    dev/*/*) usage_die "--case: not a suite: '$case_suite'" ;;
    dev/*-tests.sh) ;;
    *) usage_die "--case: not a suite: '$case_suite'" ;;
  esac
  [ -f "$root/$case_suite" ] || usage_die "--case: no such suite: '$case_suite'"
elif [ -z "$since" ]; then
  [ "$list" -eq 1 ] || echo "repeat-cases: no base given, nothing to repeat"
  exit 0
fi

work="$(mktemp -d)" || exit 2
cleanup() {
  if [ -n "$work" ] && [ -d "$work" ]; then
    rm -rf "$work"
  fi
}
trap cleanup EXIT
: > "$work/selected"
: > "$work/notes"

# parse_suite FILE — from the suite's table and its column-0 function definitions, prints one
# "R<TAB>line<TAB>name<TAB>function" per row ("-" for a row with no function) and then one
# "F<TAB>line<TAB>function" per definition of a function some row names, in file order; or a single
# "E<TAB>reason" line when the file cannot be read this way.
parse_suite() {
  awk '
    $0 == "cases=(" { tables++; if (tables == 1) intable = 1; next }
    intable && $0 == ")" { intable = 0; closed = 1; next }
    intable {
      if ($0 ~ /^[ \t]*(#.*)?$/) next
      if ($0 !~ /^[ \t]*"[^"|]+\|/) { if (!bad) bad = NR; next }
      row = $0
      sub(/^[ \t]*"/, "", row)
      split(row, field, "|")
      sub(/"$/, "", field[2])
      sub(/"$/, "", field[3])
      nrows++
      line[nrows] = NR; name[nrows] = field[1]; second[nrows] = field[2]; third[nrows] = field[3]
      split("", field)
      next
    }
    /^[A-Za-z_][A-Za-z0-9_-]*\(\)[ \t]*\{/ {
      ndefs++
      dline[ndefs] = NR
      dname[ndefs] = substr($0, 1, index($0, "(") - 1)
      defined[dname[ndefs]] = 1
    }
    END {
      if (tables != 1) { print "E\t" (tables ? "more than one" : "no") " cases=( table"; exit }
      if (!closed) { print "E\tthe cases=( table never ends"; exit }
      if (bad) { print "E\tline " bad " of the case table is not a row"; exit }
      for (k = 1; k <= nrows; k++) {
        if (second[k] in defined) fn = second[k]
        else if (third[k] in defined) fn = third[k]
        else if (second[k] == "none" || third[k] == "none") fn = "-"
        else { print "E\trow " name[k] " (line " line[k] ") names no function defined in the file"; exit }
        print "R\t" line[k] "\t" name[k] "\t" fn
        used[fn] = 1
      }
      for (i = 1; i <= ndefs; i++) if (dname[i] in used) print "F\t" dline[i] "\t" dname[i]
    }
  ' "$1"
}

# func_end FILE START — the line that ends the function defined on line START: the first of START
# and the later lines in $work/braces at which the text from START parses. $work/braces holds FILE's
# lines that start with "}" or end with one (a body closed after a multi-line string).
func_end() {
  local file="$1" start="$2" n
  for n in "$start" $(awk -v s="$start" '$1 > s' "$work/braces"); do
    sed -n "${start},${n}p;${n}q" "$file" > "$work/fn.sh"
    if "$BASH" -n "$work/fn.sh" 2>/dev/null; then
      printf '%s\n' "$n"
      return 0
    fi
  done
  return 1
}

# select_suite SUITE MERGE_BASE — appends the changed cases of SUITE to $work/selected.
select_suite() {
  local suite="$1" base="$2" file="$root/$1" start end
  if git -C "$root" ls-files --error-unmatch -- "$suite" >/dev/null 2>&1; then
    git -C "$root" diff --no-color --no-ext-diff --no-textconv --no-renames --unified=0 \
      --inter-hunk-context=0 "$base" -- "$suite" > "$work/diff" || cannot "git diff failed for $suite"
    # One "c d b" line per hunk: d new lines from line c, b old lines.
    awk '/^@@ / {
      split($2, old, ","); split($3, new, ",")
      print substr(new[1], 2), (new[2] == "" ? 1 : new[2]), (old[2] == "" ? 1 : old[2])
      split("", old); split("", new)
    }' "$work/diff" > "$work/hunks"
  else
    awk 'END { if (NR) print 1, NR, 0 }' "$file" > "$work/hunks"
  fi
  [ -s "$work/hunks" ] || return 0

  parse_suite "$file" > "$work/parsed" || cannot "$suite: could not be read"
  if grep -q '^E' "$work/parsed"; then
    cannot "$suite: $(sed -n 's/^E.//p' "$work/parsed")"
  fi

  # "W line": a changed row. "C defline line b": a changed line, or (b > 0) a pure deletion after
  # it, whose nearest preceding case function starts at defline. "U n": lines before every one.
  awk -v parsed="$work/parsed" '
    function nearest(l,   i) {
      for (i = ndefs; i >= 1; i--) if (at[i] <= l) return at[i]
      return 0
    }
    FILENAME == parsed {
      split($0, f, "\t")
      if (f[1] == "R") isrow[f[2]] = 1
      if (f[1] == "F") at[++ndefs] = f[2] + 0
      next
    }
    {
      c = $1 + 0; d = $2 + 0; b = $3 + 0
      if (d == 0) {
        def = nearest(c)
        if (def) print "C", def, c, b
        else print "U", b
      } else {
        for (l = c; l < c + d; l++) {
          if (l in isrow) { print "W", l; continue }
          def = nearest(l)
          if (def) print "C", def, l, 0
          else print "U", 1
        }
      }
    }
  ' "$work/parsed" "$work/hunks" > "$work/mapped"

  awk '/^}/ || /}[ \t]*(#.*)?$/ { print NR }' "$file" > "$work/braces"
  : > "$work/ends"
  for start in $(awk '$1 == "C" { print $2 }' "$work/mapped" | sort -un); do
    end="$(func_end "$file" "$start")" || cannot "$suite: the function on line $start has no end that parses"
    echo "$start $end" >> "$work/ends"
  done

  awk -v parsed="$work/parsed" -v ends="$work/ends" -v suite="$suite" -v notes="$work/notes" '
    FILENAME == ends { last[$1] = $2 + 0; next }
    FILENAME == parsed {
      split($0, f, "\t")
      if (f[1] == "R") { nrows++; line[nrows] = f[2]; name[nrows] = f[3]; fn[nrows] = f[4] }
      if (f[1] == "F") fnat[f[2]] = f[3]
      next
    }
    $1 == "W" { changedrow[$2] = 1 }
    $1 == "U" { outside += $2 }
    $1 == "C" {
      def = $2; l = $3 + 0; b = $4 + 0
      if (b == 0) {
        if (l <= last[def]) hit[fnat[def]] = 1
        else outside++
      } else {
        if (l < last[def]) hit[fnat[def]] = 1
        else outside += b
      }
    }
    END {
      for (k = 1; k <= nrows; k++)
        if ((line[k] in changedrow) || (fn[k] in hit)) print suite "\t" name[k]
      if (outside) print "note: " suite ": " outside " changed line(s) outside every case row and case function, not repeated" >> notes
    }
  ' "$work/ends" "$work/parsed" "$work/mapped" >> "$work/selected"
}

if [ -n "$case_suite" ]; then
  printf '%s\t%s\n' "$case_suite" "$case_name" > "$work/selected"
else
  case "$since" in
    -*) cannot "a base must not start with '-': '$since'" ;;
  esac
  since_commit="$(git -C "$root" rev-parse --verify --quiet "$since^{commit}")" \
    || cannot "'$since' is not a commit here"
  merge_base="$(git -C "$root" merge-base "$since_commit" HEAD)" \
    || cannot "no merge base of '$since' and HEAD"
  for path in "$root"/dev/*-tests.sh; do
    [ -f "$path" ] || continue
    select_suite "dev/${path##*/}" "$merge_base"
  done
fi

ncases=0
while IFS=$'\t' read -r suite name; do
  ncases=$((ncases+1))
  printf '%s\n%s\n' "$suite" "$name" > "$work/case.$ncases"
done < "$work/selected"

if [ "$list" -eq 1 ]; then
  cat "$work/notes" >&2
  tr '\t' ' ' < "$work/selected"
  exit 0
fi
cat "$work/notes"
if [ "$ncases" -eq 0 ]; then
  echo "repeat-cases: no test case changed since $since, nothing to repeat"
  exit 0
fi

if [ -z "$budget" ]; then
  budget=$((60 + 30 * ncases))
  [ "$budget" -le 300 ] || budget=300
fi

echo "== repeat-cases: $ncases case(s), $runs runs each, $jobs at a time, no new run after $budget s =="
while IFS=$'\t' read -r suite name; do
  echo "  case $suite $name"
done < "$work/selected"

: > "$work/queue"
run=1
while [ "$run" -le "$runs" ]; do
  i=1
  while [ "$i" -le "$ncases" ]; do
    echo "$i $run" >> "$work/queue"
    i=$((i+1))
  done
  run=$((run+1))
done

echo $(( $(date +%s) + budget )) > "$work/deadline"
xargs -n 2 -P "$jobs" "$BASH" "$self" --worker "$work" < "$work/queue"

pass=0; fail=0; norun=0
i=1
while [ "$i" -le "$ncases" ]; do
  { IFS= read -r suite; IFS= read -r name; } < "$work/case.$i"
  finished=0; failed=0; first=0
  run=1
  while [ "$run" -le "$runs" ]; do
    result="$(cat "$work/res.$i.$run" 2>/dev/null)"
    case "$result" in
      skipped) ;;
      pass) finished=$((finished+1)) ;;
      *)
        finished=$((finished+1))
        failed=$((failed+1))
        [ "$first" -ne 0 ] || first="$run"
        ;;
    esac
    run=$((run+1))
  done
  short=""
  [ "$finished" -eq "$runs" ] || short=" (time budget: $finished of $runs runs started)"
  if [ "$failed" -gt 0 ]; then
    fail=$((fail+1))
    echo "  FAIL  $name — $suite: $failed of $finished runs failed$short"
    if [ ! -e "$work/res.$i.$first" ]; then
      echo "    run $first left no result"
    else
      echo "    output of run $first, the first that failed:"
    fi
    [ -f "$work/out.$i.$first" ] && sed -n '1,40p' "$work/out.$i.$first" | sed 's/^/    | /'
    echo "    reproduce: bash dev/repeat-cases.sh --case $suite $name"
  elif [ "$finished" -eq 0 ]; then
    norun=$((norun+1))
    echo "  SKIP  $name — $suite: 0 of $runs runs started before the time budget"
  else
    pass=$((pass+1))
    echo "  PASS  $name — $suite: $finished of $finished runs passed$short"
  fi
  i=$((i+1))
done

echo
[ "$norun" -eq 0 ] || echo "== repeat-cases: $norun case(s) got no run =="
echo "== summary: $pass pass, $fail fail =="
[ "$fail" -eq 0 ] || exit 1
exit 0
