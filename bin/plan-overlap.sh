#!/usr/bin/env bash
#
# plan-overlap.sh — do pending or approved plans name the same files? (#756) It compares the
# "Affected areas" sections of two or more issues' plan comments, pair by pair, for the planner's
# auto-approval floor (#784), for worktree-parallel mode and for full auto. Read-only,
# fail-closed: what it cannot read with certainty counts as overlapping everything. The
# orchestrator may still treat a pair this script calls disjoint as overlapping.
#
# USAGE: plan-overlap.sh [--count-changelog] <issue> <issue> [<issue>...]
#   <issue>            two or more distinct issue numbers, [1-9][0-9]*.
#   --count-changelog  exempt no file: the declared changelog counts like any other. The planner
#                      without a full-auto grant and standalone worktree-parallel mode pass it.
#                      Without it, the declared file is left out (see COMPARISON): full auto's
#                      approval check and its waves.
#
# EXIT CODES: 0 = the comparison ran (either verdict); 1 = it could not run (no usable forge
# backend, jq or awk missing, awk failing, a pair's entries not listed) with a reason on stderr and
# no stdout; 2 = a bad argument, with the usage on stderr, no stdout and nothing called.
#
# STDOUT, printed once at the end, in this order:
#   changelog=declared|absent|malformed|error|counted
#   file=<path>                  only with changelog=declared
#   unreadable: <n> <reason>     one per plan that could not be read, in argument order
#   for each unordered pair <a> <b>, in argument order:
#     exempt: <a> <b> <file>     a match on the declared file was left out
#     shared: <a> <b> <entry-in-a> <entry-in-b>   one per counted match, both spellings as written
#     pair <a> <b> disjoint      or: pair <a> <b> overlap path=<p>
#   verdict=disjoint|overlap     overlap when any pair overlaps
# <p> is one shared path, or "-": 1 to 200 characters from A-Za-z0-9._/@+-, no leading "/" or "-",
# no "..", no "//". It comes from the first counted match that has such a form (the entry with more
# segments first; on a tie, <a>'s), and is "-" when either plan is unreadable. Entries are words
# from the set below, so a line never holds a blank inside one.
#
# THE PLAN. find-implementation-work.sh --issue <n> names the trusted plan comment
# (plan_selection[0].plan.url); the trust rule is that script's, not repeated here, and its approval
# verdict is ignored. The body is the comment of forge.sh issue view <n> --json comments with
# exactly that url, and must open with "<!-- planner-plan -->".
#
# REASONS. lookup-failed (the discovery script failed, printed no JSON or left the issue out),
# no-plan, fetch-failed (forge.sh issue view failed or answered without a comment list),
# plan-missing (no url, no comment with it, or no marker at its start), and, after CRLF is read as LF:
#   control-character     any control character but tab and newline, anywhere in the body
#   no-section            no line that is exactly "## Affected areas" (trailing blanks allowed)
#   repeated-section      more than one such line, fenced or not
#   uncertain-markup      an odd number of fence-like lines before that heading, or a "<!--" with
#                         no "-->" on its own line before the section ends
#   unexpected-heading    the next "# " or "## " line is neither "## Reserve touch list" nor
#                         "## Data / schema impact"
#   unterminated-section  the body ends inside the section
#   fence, table          a fence-like line (optional indent, three backticks or tildes), or a line
#                         starting with "|", inside the section
#   item-without-path     a column-0 list item, with its continuation and nested lines, holds no
#                         path by shape (an item that is only "None" is skipped)
#   no-paths              the section holds no path by shape
#
# WHICH WORDS COUNT. Every path-shaped word of the section, notes and "### Claims" entries included.
# "<...>" and "{...}" groups without a blank are read as "*". A word is a run of letters, digits and
# . _ - / @ + $ *, plus a route segment right after a "/" ([slug], [...slug], (auth)); everything
# else separates words, so a ":120" suffix needs no rule. Trailing dots and leading dashes are
# dropped. From a word touching no backtick, emphasis is dropped too: a leading "*" run unless "."
# or "/" follows it, a trailing "*" run only where a file name is left, and a trailing "_" run
# (with any leading one) on the same condition; a file name here ends in a letter-led extension or
# is well known. A word is a path when it holds a "/" and a letter, ends
# in a letter-led extension, is a dotfile, or is a well-known extensionless name; "and/or", "n/a",
# "e.g" and "i.e" are not. In a column-0 list item the one-word code spans before the first dash
# separator, ": " or "(" are compared too, whatever their shape.
#
# COMPARISON. Case is ignored; "//", "." segments and outer slashes are dropped; an entry with "*"
# is cut to the directory before it. Two entries match when the "/"-separated segments of one are a
# contiguous run inside the other, in either direction. An entry with no directory left, or with a
# ".." segment, matches everything. On changelog=declared (changelog-merge.sh --declared) a match
# is left out only when both entries are spelled exactly as the declared file.
#
# RETRY RULE. A failed lookup or fetch is tried once more: after the first pass, one sleep 30 for the
# whole run, then only the failed issues again.
#
# SIBLINGS (find-implementation-work.sh, forge.sh, changelog-merge.sh) are resolved from this
# script's own directory only, never by PATH lookup. It writes nothing to the forge or the tree.
#
# HONEST LIMITS. An unusual extensionless file named only in the note of a list item is missed, as
# is a shortened path that starts midway through a directory entry, and any file a change touches
# that its plan never names. A name holding a blank or a non-ASCII character is read as the pieces
# around it; a path written whole inside "<...>" is lost; an italic "_" opening on a path and
# closing on a later word stays on the path. Each plan costs several forge calls, so a large run can
# outlast a default Bash timeout: a killed run prints nothing, which the caller reads as overlap.
set -uo pipefail
export LC_ALL=C

RETRY_SLEEP=30
usage_line="usage: plan-overlap.sh [--count-changelog] <issue> <issue> [<issue>...]"

die_usage() {
  echo "plan-overlap.sh: $1" >&2
  echo "$usage_line" >&2
  exit 2
}
die() {
  echo "plan-overlap.sh: $1" >&2
  exit 1
}

count_changelog=false
ids=()
n=0
seen=" "
while [ "$#" -gt 0 ]; do
  case "$1" in
    --count-changelog) count_changelog=true ;;
    ''|0*|*[!0-9]*) die_usage "not an issue number or a known flag: '$1'" ;;
    *)
      case "$seen" in *" $1 "*) die_usage "issue $1 is named twice" ;; esac
      seen="$seen$1 "
      ids[$n]="$1"
      n=$((n + 1))
      ;;
  esac
  shift
done
[ "$n" -ge 2 ] || die_usage "at least two issue numbers are needed"

command -v jq >/dev/null 2>&1 || die "jq not found on PATH"
command -v awk >/dev/null 2>&1 || die "awk not found on PATH"

script_dir="$(cd "$(dirname "$0")" && pwd)"
[ -n "$script_dir" ] || die "could not resolve its own directory"
DISCOVERY="$script_dir/find-implementation-work.sh"
# FORGE — every read from the code forge goes through bin/forge.sh (ADR 0003), from this script's
# own directory only. The check runs before any query, so an unusable backend is not mistaken for
# an outage, slept on, and reported as unreadable plans.
FORGE="$script_dir/forge.sh"
CHANGELOG="$script_dir/changelog-merge.sh"
"$FORGE" backend >/dev/null || die "no usable forge backend — see the forge.sh message above; nothing was queried"

# ---- the plan reader -----------------------------------------------------------------------------

# PARSE_AWK reads "body" on line 1 and the plan body after it, and prints either "u <reason>" or one
# "e <entry>" line per entry followed by "ok".
PARSE_AWK='
function fail(r) { print "u " r; exit 0 }
function blank(s) { return s ~ /^[ \t]*$/ }
function fencey(s) { return s ~ /^[ \t]*(```|~~~)/ }
function open_comment(s,   p, t) {
  t = s
  while ((p = index(t, "<!--")) > 0) {
    t = substr(t, p + 4)
    if (index(t, "-->") == 0) return 1
  }
  return 0
}
function route(t) {
  if (match(t, /^[[][[]?([.][.][.])?[A-Za-z0-9_*-]+[]][]]?/)) return substr(t, 1, RLENGTH)
  if (match(t, /^[(]([A-Za-z0-9_*-]+|[.][.]?[.]?)[)]/)) return substr(t, 1, RLENGTH)
  return ""
}
function ext(w) { return w ~ /[.][A-Za-z][A-Za-z0-9_+*-]*$/ }
function known(w,   p, k) {
  k = split(w, p, "/")
  return k > 0 && index(KNOWN, " " p[k] " ") > 0
}
function filename(w) { return ext(w) || known(w) }
function is_path(w,   l) {
  l = tolower(w)
  if (l == "and/or" || l == "n/a" || l == "e.g" || l == "i.e") return 0
  if (index(w, "/") && w ~ /[A-Za-z]/) return 1
  if (ext(w)) return 1
  if (w ~ /^[.][A-Za-z0-9_-]+$/ && w ~ /[A-Za-z]/) return 1
  return known(w)
}
function add(w) { if (!(w in have)) { have[w] = 1; E[++ne] = w } }
function trim_word(w) {
  sub(/[.]+$/, "", w)
  sub(/^-+/, "", w)
  return w
}
# take W TICK SPAN: one word. SPAN: a code span in the head of a list item, added whatever its shape.
function take(w, tick, span,   r) {
  w = trim_word(w)
  if (span) { if (w != "") add(w); return 0 }
  if (!tick) {
    if (match(w, /^[*]+/)) { r = substr(w, RLENGTH + 1); if (r !~ /^[.\/]/) w = r }
    if (match(w, /[*]+$/)) { r = substr(w, 1, RSTART - 1); if (filename(r)) w = r }
    if (match(w, /_+$/)) { r = substr(w, 1, RSTART - 1); sub(/^_+/, "", r); if (filename(r)) w = r }
    w = trim_word(w)
  }
  if (!is_path(w)) return 0
  add(w)
  shaped++
  return 1
}
# words S SPAN: every word of S; returns how many were paths by shape.
function words(s, span,   k, i, c, w, start, got, seg, tick) {
  got = 0; w = ""; k = length(s); start = 0
  for (i = 1; i <= k; i++) {
    c = substr(s, i, 1)
    if (index(WORD, c)) { if (w == "") start = i; w = w c; continue }
    if ((c == "[" || c == "(") && w ~ /\/$/) {
      seg = route(substr(s, i))
      if (seg != "") { w = w seg; i += length(seg) - 1; continue }
    }
    if (w == "") continue
    tick = (c == "`") || (start > 1 && substr(s, start - 1, 1) == "`")
    got += take(w, tick, span)
    w = ""
  }
  if (w != "") got += take(w, (start > 1 && substr(s, start - 1, 1) == "`"), span)
  return got
}
function head_spans(s,   k, i, j, c, t, inner) {
  k = length(s)
  for (i = 1; i <= k; i++) {
    c = substr(s, i, 1)
    if (c == "`") {
      j = index(substr(s, i + 1), "`")
      if (j == 0) return
      inner = substr(s, i + 1, j - 1)
      if (inner !~ /[ \t]/) words(inner, 1)
      i += j
      continue
    }
    if (c == "(") return
    t = substr(s, i, 4)
    if (index(t, ": ") == 1 || index(t, " - ") == 1 || index(t, " -- ") == 1) return
    if (index(t, "\342\200\224") == 1 || index(t, "\342\200\223") == 1) return
  }
}
function close_item() {
  if (item && !has && !none) bad = 1
  item = 0
}
BEGIN {
  WORD = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789._/@+$*-"
  KNOWN = " Makefile makefile GNUmakefile Dockerfile Containerfile Gemfile Rakefile Procfile Vagrantfile Jenkinsfile Brewfile Justfile justfile LICENSE LICENCE NOTICE CODEOWNERS COPYING "
}
{ L[NR] = $0 }
END {
  heads = 0
  for (i = 2; i <= NR; i++) if (L[i] ~ /^## Affected areas[ \t]*$/) { heads++; h = i }
  if (heads == 0) fail("no-section")
  if (heads > 1) fail("repeated-section")
  fences = 0
  for (i = 2; i < h; i++) {
    if (fencey(L[i])) fences++
    if (open_comment(L[i])) fail("uncertain-markup")
  }
  if (fences % 2) fail("uncertain-markup")
  last = 0
  for (i = h + 1; i <= NR; i++) {
    s = L[i]
    if (s ~ /^##?([ \t]|$)/) {
      if (s ~ /^## (Reserve touch list|Data \/ schema impact)[ \t]*$/) { last = i; break }
      fail("unexpected-heading")
    }
    if (fencey(s)) fail("fence")
    if (s ~ /^[ \t]*[|]/) fail("table")
    if (open_comment(s)) fail("uncertain-markup")
  }
  if (!last) fail("unterminated-section")

  item = 0
  for (i = h + 1; i < last; i++) {
    s = L[i]
    gsub(/<[^<> \t]*>/, "*", s)
    gsub(/[{][^{} \t]*[}]/, "*", s)
    if (match(s, /^([-*+]|[0-9]+[.)])([ \t]+|$)/)) {
      rest = substr(s, RLENGTH + 1)
      close_item()
      item = 1; has = 0; gap = 0
      none = (rest ~ /^([*][*])?[Nn]one[.]?([*][*])?[ \t]*$/)
      head_spans(rest)
    } else if (item) {
      if (blank(s)) gap = 1
      else if (s !~ /^[ \t]/ && (gap || s ~ /^#/)) close_item()
      else none = 0
    }
    if (words(s, 0) && item) has = 1
  }
  close_item()
  if (bad) fail("item-without-path")
  if (!shaped) fail("no-paths")
  for (i = 1; i <= ne; i++) print "e " E[i]
  print "ok"
}
'

# COMPARE_AWK reads "a <entry>" and "b <entry>" lines; PO_A and PO_B are the two issue numbers and
# PO_DECL the declared changelog file, or empty. It prints the lines of that pair, ending with its "pair" line.
COMPARE_AWK='
function norm(raw, x,   k, p, i, m, form) {
  k = split(raw, p, "/")
  m = 0; form = ""
  for (i = 1; i <= k; i++) if (p[i] == "..") ANY[x] = 1
  for (i = 1; i <= k; i++) {
    if (p[i] == "" || p[i] == ".") continue
    if (index(p[i], "*")) break
    form = (m ? form "/" : "") p[i]
    m++
  }
  FORM[x] = form; KEY[x] = tolower(form); NSEG[x] = m
  if (m == 0) ANY[x] = 1
}
function printable(p) {
  return length(p) >= 1 && length(p) <= 200 && p ~ /^[A-Za-z0-9._@+\/-]+$/ && p !~ /^[\/-]/ && !index(p, "..") && !index(p, "//")
}
function match_up(x, y) {
  return ANY[x] || ANY[y] || index("/" KEY[x] "/", "/" KEY[y] "/") || index("/" KEY[y] "/", "/" KEY[x] "/")
}
/^a / { A[++na] = substr($0, 3) }
/^b / { B[++nb] = substr($0, 3) }
END {
  ia = ENVIRON["PO_A"]; ib = ENVIRON["PO_B"]; decl = ENVIRON["PO_DECL"]
  for (i = 1; i <= na; i++) norm(A[i], "a" i)
  for (j = 1; j <= nb; j++) norm(B[j], "b" j)
  path = "-"; ns = 0; exempt = 0
  for (i = 1; i <= na; i++) for (j = 1; j <= nb; j++) {
    x = "a" i; y = "b" j
    if (!match_up(x, y)) continue
    if (decl != "" && (A[i] "") == (decl "") && (B[j] "") == (decl "")) { exempt = 1; continue }
    S[++ns] = A[i] " " B[j]
    if (path != "-") continue
    one = x; two = y
    if (NSEG[y] > NSEG[x]) { one = y; two = x }
    if (printable(FORM[one])) path = FORM[one]
    else if (printable(FORM[two])) path = FORM[two]
  }
  if (exempt) print "exempt: " ia " " ib " " decl
  for (i = 1; i <= ns; i++) print "shared: " ia " " ib " " S[i]
  if (ns) print "pair " ia " " ib " overlap path=" path
  else print "pair " ia " " ib " disjoint"
}
'

# ---- each plan -----------------------------------------------------------------------------------

# state[i]: found (a url to fetch), read, lookup-failed, no-plan, fetch-failed, plan-missing, or the
# reader's own reason. url[i] and entries[i] are set with found and read.
state=()
url=()
entries=()

lookup_plan() {
  local i="$1" out res
  state[$i]="lookup-failed"
  out="$("$DISCOVERY" --issue "${ids[$i]}")" || return 0
  res="$(printf '%s' "$out" | jq -r '
    if (.plan_selection | type) != "array" or (.plan_selection | length) == 0 then "bad"
    else .plan_selection[0].plan as $p
      | if $p == null then "none"
        elif ($p.url | type) == "string" and ($p.url | length) > 0 then "url " + $p.url
        else "nourl" end
    end' 2>/dev/null | tr -d '\r')"
  case "$res" in
    none) state[$i]="no-plan" ;;
    nourl) state[$i]="plan-missing" ;;
    "url "*) url[$i]="${res#url }"; state[$i]="found" ;;
  esac
  return 0
}

fetch_plan() {
  local i="$1" out res parsed
  state[$i]="fetch-failed"
  out="$("$FORGE" issue view "${ids[$i]}" --json comments)" || return 0
  res="$(printf '%s' "$out" | jq -r --arg url "${url[$i]}" '
    if (.comments | type) != "array" then "bad"
    else [.comments[] | select(.url == $url)] as $m
      | if ($m | length) == 0 then "missing"
        else ($m[0].body // "")
          | if startswith("<!-- planner-plan -->") | not then "missing"
            else gsub("\r\n"; "\n")
              | if any(explode[]; (. < 32 and . != 9 and . != 10) or (. >= 127 and . <= 159)) then "control"
                else "body\n" + . end
            end
        end
    end' 2>/dev/null | tr -d '\r')"
  case "$res" in
    missing) state[$i]="plan-missing" ;;
    control) state[$i]="control-character" ;;
    body*)
      # A here-string, not a pipe: a reader that exits early would fail the writer and change the
      # reported reason (#255, #787).
      parsed="$(awk "$PARSE_AWK" <<<"$res")" || die "awk failed while reading the plan of issue ${ids[$i]}"
      case "$parsed" in
        "u "*) state[$i]="${parsed#u }" ;;
        *$'\n'ok) state[$i]="read"; entries[$i]="${parsed%$'\n'ok}" ;;
        *) die "the plan of issue ${ids[$i]} was not read to the end" ;;
      esac
      ;;
  esac
  return 0
}

i=0
while [ "$i" -lt "$n" ]; do
  url[$i]=""
  entries[$i]=""
  lookup_plan "$i"
  if [ "${state[$i]}" = "found" ]; then fetch_plan "$i"; fi
  i=$((i + 1))
done

failed=false
i=0
while [ "$i" -lt "$n" ]; do
  case "${state[$i]}" in lookup-failed|fetch-failed) failed=true ;; esac
  i=$((i + 1))
done
if $failed; then
  sleep "$RETRY_SLEEP" || true
  i=0
  while [ "$i" -lt "$n" ]; do
    case "${state[$i]}" in
      lookup-failed)
        lookup_plan "$i"
        if [ "${state[$i]}" = "found" ]; then
          fetch_plan "$i"
          # This fetch had no try in the first pass, so it gets its second one here.
          if [ "${state[$i]}" = "fetch-failed" ]; then fetch_plan "$i"; fi
        fi
        ;;
      fetch-failed) fetch_plan "$i" ;;
    esac
    i=$((i + 1))
  done
fi

# ---- the declared changelog ----------------------------------------------------------------------

changelog="counted"
declared=""
if ! $count_changelog; then
  decl_out="$("$CHANGELOG" --declared)"
  decl_rc=$?
  decl_first=""
  decl_file=""
  while IFS= read -r line; do
    line="${line%$'\r'}"
    [ -n "$decl_first" ] || decl_first="$line"
    case "$line" in file=*) decl_file="${line#file=}" ;; esac
  done <<<"$decl_out"
  changelog="error"
  case "$decl_rc:$decl_first" in
    0:changelog=absent) changelog="absent" ;;
    1:changelog=malformed) changelog="malformed" ;;
    0:changelog=declared)
      if [ -n "$decl_file" ]; then changelog="declared"; declared="$decl_file"; fi
      ;;
  esac
fi

# ---- the pairs -----------------------------------------------------------------------------------

NL=$'\n'
report="changelog=$changelog$NL"
if [ -n "$declared" ]; then report="${report}file=$declared$NL"; fi
i=0
while [ "$i" -lt "$n" ]; do
  if [ "${state[$i]}" != "read" ]; then report="${report}unreadable: ${ids[$i]} ${state[$i]}$NL"; fi
  i=$((i + 1))
done

verdict="disjoint"
i=0
while [ "$i" -lt "$n" ]; do
  j=$((i + 1))
  while [ "$j" -lt "$n" ]; do
    a="${ids[$i]}"
    b="${ids[$j]}"
    if [ "${state[$i]}" != "read" ] || [ "${state[$j]}" != "read" ]; then
      lines="pair $a $b overlap path=-"
    else
      # Listed first and fed as a here-string, for the same reason as the plan reader's.
      pair_in="$(
        while IFS= read -r line; do printf 'a %s\n' "${line#e }"; done <<<"${entries[$i]}" &&
        while IFS= read -r line; do printf 'b %s\n' "${line#e }"; done <<<"${entries[$j]}"
      )" || die "could not list the entries of issues $a and $b"
      lines="$(PO_A="$a" PO_B="$b" PO_DECL="$declared" awk "$COMPARE_AWK" <<<"$pair_in")" || die "awk failed while comparing issues $a and $b"
    fi
    case "${lines##*$NL}" in
      "pair $a $b disjoint") ;;
      "pair $a $b overlap path="*) verdict="overlap" ;;
      *) die "the comparison of issues $a and $b gave no result" ;;
    esac
    report="$report$lines$NL"
    j=$((j + 1))
  done
  i=$((i + 1))
done

printf '%sverdict=%s\n' "$report" "$verdict"
exit 0
