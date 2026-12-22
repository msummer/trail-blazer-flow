#!/usr/bin/env bash
#
# full-auto-order.sh — proves, mechanically, that a full-auto ORDER (ADR 0004, #702) is the repo
# owner's own and unused before a headless run holds full-auto authority for one scope. A fail-
# closed script with a fixed stdout grammar: every unreadable, malformed, empty or unexpected value
# is a reject, never a pass.
#
# USAGE:
#   full-auto-order.sh check <n> <scope>                 read-only: runs every check
#   full-auto-order.sh consume <n> <scope> <run-id>      the same checks, then the consumption
#   full-auto-order.sh -h|--help
#   <n>        the order issue's number, digits, no leading zero, at most 9 digits.
#   <scope>    ONE argument: `milestone:<title>` (<title> is 1-100 characters, words of
#              [A-Za-z0-9._-] separated by single spaces) or a `#<n>` token list (`#3 #5`).
#   <run-id>   harness-lock's shape, run-<8 digits>T<6 digits>Z-<1-10 digits>.
#
# EXIT CODES: 0 = order=pass or order=consumed; 1 = order=reject or order=consume-failed; 2 = usage
# or environment error (a bad argument, jq/gh/git missing, not inside a git repository, no usable
# forge backend) with a stderr reason and EMPTY stdout. Any other status is a crash, and a crash
# is no grant.
#
# STDOUT (line 1 is always the verdict):
#   order=pass|reject|consumed|consume-failed
#   reason=<token>       reject and consume-failed only
#   then each line only when its value was obtained, in this fixed order: detail=, site=, number=,
#   url=, issuer=, run-login=, created-at=, age-seconds=, max-age-hours=, scope=, default-branch=,
#   section-commit=, consumed-by=
# Reject reasons: unreadable (site=default-branch|fetch|claude-md|own-login|order|clock|events|
# comments|edits), not-opted-in, section-malformed (detail=no-fence|unknown-key|no-issuer|
# bad-issuer|bad-max-age|multiple-max-age), not-an-issue, self-authored, not-listed, closed,
# consumed (detail=closed-event|consume-comment), not-held, edited, no-marker, bad-scope-line,
# scope-mismatch, expired (detail=too-old|future). consume-failed reasons: comment, close, race,
# unreadable. Values are grammar-validated and every printed value has its control characters
# replaced by "?"; of an order's body, only the scope: value reaches a printed line (scope=) or the
# comment, and only after it passes the scope grammar; no other body text does, and no body text
# reaches a shell word.
#
# CHECKS, in this order; the first failure prints order=reject and stops, and no later read runs:
#   1  default branch   forge.sh repo info --json defaultBranchRef (retried)
#   2  fetch            git fetch origin (retried)
#   3  section file     CLAUDE.md read by the sha of refs/remotes/origin/<default> (a
#                       show of <sha>:CLAUDE.md), never the working tree or a local ref;
#                       absent file or absent section is not-opted-in
#   4  section grammar  the "Full auto orders" section's first fenced block: `issuer: <login>`
#                       lines (at least one), at most one `max-age-hours: <1-168>` (default 24);
#                       blank lines and `#` lines are ignored; any other line is malformed
#   5  own login        forge.sh auth whoami (retried)
#   6  the order        forge.sh issue provenance <n> (retried; strict JSON shape, and its number
#                       must be the one asked for)
#   7  not-an-issue     the object is a pull request
#   8  self-authored    the author equals the run's own login (case-insensitive)
#   9  not-listed       the author is not an issuer line (case-insensitive)
#   10 closed           the order's state is not open
#   11 consumed         any `closed` event in the order's history (forge.sh issue label-events,
#                       retried), which the run cannot delete
#   12 consumed         any comment carrying the consumption marker (forge.sh issue view --json
#                       comments, retried)
#   13 not-held         the order lacks the no-plan label
#   14 edited           forge.sh issue body-edited (retried) printed a timestamp
#   15 no-marker        body line 1 is not exactly `<!-- harness-full-auto-order -->`
#   16 bad-scope-line   not exactly one column-0 `scope:` line, or its trimmed value breaks the
#                       scope grammar
#   17 scope-mismatch   that value is not byte-equal to <scope>
#   18 expired          age over max-age-hours (detail=too-old), or created more than 300 s in the
#                       future (detail=future)
# All pass: order=pass in check mode.
#
# CONSUME: after a full pass, and only then, three writes, each guarded, never retried:
#   a. forge.sh issue comment — a harness-audit comment carrying the consumption marker; text built
#      from validated values only. A failure is consume-failed reason=comment and nothing is closed.
#   b. forge.sh issue close — a failure is consume-failed reason=close.
#   c. the comments are read again (retried; unreadable is consume-failed reason=unreadable); the
#      earliest marker comment by createdAt must be this run's, otherwise reason=race.
#   Then order=consumed with consumed-by=<run-id>.
#
# RETRY RULE: each read marked "retried" is attempted at most twice with one sleep 30 between. An
# attempt is the call PLUS its shape validation, and a failed attempt's output is discarded. A
# determinate answer is never retried. Not retried: git rev-parse, cat-file, show, and every write.
#
# READ-ONLY IN CHECK MODE: only forge.sh reads (repo info, auth whoami, issue provenance, issue
# label-events, issue view, issue body-edited) and git fetch origin, rev-parse, cat-file and show.
# It writes no file and makes no forge write; the one change to the repository is the
# remote-tracking update git fetch origin makes, as bin/merge-floor.sh's. The siblings (forge.sh, and through it the backend) are resolved from this
# script's own directory only, never by PATH lookup.
#
# HONEST LIMITS:
#   - The check is only as strong as the separation of the issuer app's private key from the run's
#     machine. A run whose permissions reach the controller's secrets can forge an order.
#   - The run's own token can still burn an order (post a fake marker comment, or close a live
#     order): a denial of service, never a grant. Edits and reopenings are caught only through
#     the issue's event history and its lastEditedAt.
#   - That the run is headless and not a /loop iteration is the calling skill's determination, not
#     this script's.
#   - The bot login spelling and the app applying no-plan at creation are not probed live; a wrong
#     guess rejects, it never passes.
#   - Wall clock: up to eight 30-second backoffs, as bin/merge-floor.sh.
set -uo pipefail
export LC_ALL=C

RETRY_SLEEP=30
MARKER_ORDER='<!-- harness-full-auto-order -->'
MARKER_CONSUMED='<!-- harness-order-consumed: run='
LOGIN_RE='^[A-Za-z0-9][A-Za-z0-9._-]{0,99}(\[bot\])?$'
RUN_RE='^run-[0-9]{8}T[0-9]{6}Z-[0-9]{1,10}$'
NUM_RE='^[1-9][0-9]{0,8}$'
TOKENS_RE='^#[0-9]+( #[0-9]+)*$'
TITLE_RE='^[A-Za-z0-9._-]+( [A-Za-z0-9._-]+)*$'
CREATED_RE='^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z$'
# The jq programs are single-quoted (no apostrophe may appear inside them). Untrusted values reach
# jq only through --arg or --argjson, never spliced into program text.
PROVENANCE_JQ='type == "object" and (.number | type) == "number" and .number == $n and (.url | type) == "string" and (.is_pull_request | type) == "boolean" and (.state | type) == "string" and (.created_at | type) == "string" and (.author_login | type) == "string" and (.author_is_bot | type) == "boolean" and (.labels | type) == "array" and all(.labels[]; type == "string") and (.body | type) == "string"'
COMMENTS_JQ='type == "object" and (.comments | type) == "array" and all(.comments[]; type == "object" and (.body | type) == "string")'
MARKER_COUNT_JQ='[.comments[] | select(.body | contains($m))] | length'
EARLIEST_JQ='[.comments[] | select(.body | contains($m))] | sort_by(.createdAt) | .[0].body // ""'

case "$0" in
  */*) self_dir="${0%/*}" ;;
  *) self_dir="." ;;
esac
[ -n "$self_dir" ] || self_dir="/"
script_dir="$(cd "$self_dir" 2>/dev/null && pwd)"
[ -n "$script_dir" ] || { echo "full-auto-order.sh: could not resolve its own directory" >&2; exit 2; }
# FORGE — every forge read and write goes through bin/forge.sh (ADR 0003), resolved from THIS
# script's own directory only, never from PATH.
FORGE="$script_dir/forge.sh"
usage_line="usage: full-auto-order.sh check <n> <scope> | consume <n> <scope> <run-id>"

die_usage() {
  echo "full-auto-order.sh: $1" >&2
  echo "$usage_line" >&2
  exit 2
}

# c VALUE — VALUE with every control character (newline and CR included) replaced by "?".
c() { printf '%s' "$1" | tr '[:cntrl:]' '?'; }

# valid_scope VALUE — the restricted scope grammar: a milestone title of plain words, or a token
# list. No quote, dollar, backtick, backslash, newline or other shell-active character can match.
valid_scope() {
  local v="$1" title
  case "$v" in
    milestone:*)
      title="${v#milestone:}"
      [ "${#title}" -le 100 ] || return 1
      [[ "$title" =~ $TITLE_RE ]] || return 1
      return 0
      ;;
    '#'*)
      [[ "$v" =~ $TOKENS_RE ]] || return 1
      return 0
      ;;
  esac
  return 1
}

# trim VALUE — leading and trailing spaces and tabs removed.
trim() {
  local v="$1"
  v="${v#"${v%%[![:space:]]*}"}"
  v="${v%"${v##*[![:space:]]}"}"
  printf '%s' "$v"
}

lower() { printf '%s' "$1" | tr 'A-Z' 'a-z'; }

# ---- usage -----------------------------------------------------------------------------------

if [ "$#" -eq 0 ]; then die_usage "missing mode"; fi
case "$1" in
  -h|--help)
    echo "$usage_line"
    echo "Checks that a full-auto order is genuine and unused; consume also records its use."
    echo "Exit 0 = order=pass or order=consumed, 1 = reject or consume-failed, 2 = usage/environment error."
    echo "See this script's header for the checks and the output."
    exit 0
    ;;
esac
mode="$1"
run_id=""
case "$mode" in
  check)
    [ "$#" -eq 3 ] || die_usage "check takes exactly <n> <scope>"
    ;;
  consume)
    [ "$#" -eq 4 ] || die_usage "consume takes exactly <n> <scope> <run-id>"
    run_id="$4"
    [[ "$run_id" =~ $RUN_RE ]] || die_usage "the run id is not of the form run-<8 digits>T<6 digits>Z-<digits>"
    ;;
  *) die_usage "unknown mode '$(c "$mode")'" ;;
esac
n="$2"
scope_arg="$3"
[[ "$n" =~ $NUM_RE ]] || die_usage "the order number must be digits only, no leading zero, at most 9 digits"
valid_scope "$scope_arg" || die_usage "the scope must be milestone:<title> (words of [A-Za-z0-9._-]) or a #<n> token list"

for tool in jq gh git; do
  command -v "$tool" >/dev/null 2>&1 || { echo "full-auto-order.sh: $tool not found on PATH" >&2; exit 2; }
done
toplevel="$(git rev-parse --show-toplevel 2>/dev/null)"
[ -n "$toplevel" ] || { echo "full-auto-order.sh: not inside a git repository" >&2; exit 2; }
cd "$toplevel" 2>/dev/null || { echo "full-auto-order.sh: could not cd to the repo toplevel: $toplevel" >&2; exit 2; }
if ! "$FORGE" backend >/dev/null 2>&1; then
  echo "full-auto-order.sh: no usable forge backend (see docs/reference/forge.md)" >&2
  exit 2
fi

# ---- output ----------------------------------------------------------------------------------

ev_detail="" ev_site="" ev_number="" ev_url="" ev_issuer="" ev_run_login="" ev_created="" ev_age=""
ev_max_age="" ev_scope="" ev_default="" ev_commit="" ev_consumed_by=""

# emit VERDICT [REASON] — print the verdict, the reason and every evidence line obtained, then exit.
emit() {
  local v="$1" why="${2:-}"
  printf 'order=%s\n' "$v"
  if [ -n "$why" ]; then printf 'reason=%s\n' "$why"; fi
  if [ -n "$ev_detail" ]; then printf 'detail=%s\n' "$(c "$ev_detail")"; fi
  if [ -n "$ev_site" ]; then printf 'site=%s\n' "$(c "$ev_site")"; fi
  if [ -n "$ev_number" ]; then printf 'number=%s\n' "$(c "$ev_number")"; fi
  if [ -n "$ev_url" ]; then printf 'url=%s\n' "$(c "$ev_url")"; fi
  if [ -n "$ev_issuer" ]; then printf 'issuer=%s\n' "$(c "$ev_issuer")"; fi
  if [ -n "$ev_run_login" ]; then printf 'run-login=%s\n' "$(c "$ev_run_login")"; fi
  if [ -n "$ev_created" ]; then printf 'created-at=%s\n' "$(c "$ev_created")"; fi
  if [ -n "$ev_age" ]; then printf 'age-seconds=%s\n' "$(c "$ev_age")"; fi
  if [ -n "$ev_max_age" ]; then printf 'max-age-hours=%s\n' "$(c "$ev_max_age")"; fi
  if [ -n "$ev_scope" ]; then printf 'scope=%s\n' "$(c "$ev_scope")"; fi
  if [ -n "$ev_default" ]; then printf 'default-branch=%s\n' "$(c "$ev_default")"; fi
  if [ -n "$ev_commit" ]; then printf 'section-commit=%s\n' "$(c "$ev_commit")"; fi
  if [ -n "$ev_consumed_by" ]; then printf 'consumed-by=%s\n' "$(c "$ev_consumed_by")"; fi
  case "$v" in
    pass|consumed) exit 0 ;;
  esac
  exit 1
}

reject() { emit reject "$1"; }
unreadable() { ev_site="$1"; emit reject unreadable; }

# retry_read ATTEMPT_FN — the attempt (the call plus its shape validation) returns 0 on success and
# sets its result variables only then. One retry after RETRY_SLEEP seconds.
retry_read() {
  "$1" && return 0
  sleep "$RETRY_SLEEP" || true
  "$1"
}

attempt_default() {
  local out name
  out="$("$FORGE" repo info --json defaultBranchRef 2>/dev/null)" || return 1
  name="$(printf '%s' "$out" | jq -r 'if (.defaultBranchRef.name | type) == "string" then .defaultBranchRef.name else "" end' 2>/dev/null | tr -d '\r')"
  # A branch name safe to splice into a ref: no leading dash, no "..", no character outside the list.
  case "$name" in
    ''|-*|*..*|*[!A-Za-z0-9._/-]*|/*|*/) return 1 ;;
  esac
  default_branch="$name"
  return 0
}

attempt_fetch() {
  git fetch origin >/dev/null 2>&1
}

attempt_login() {
  local out
  out="$("$FORGE" auth whoami 2>/dev/null)" || return 1
  out="$(printf '%s' "$out" | tr -d '\r')"
  [[ "$out" =~ $LOGIN_RE ]] || return 1
  # jq prints a missing field as the word null; that is no login, so the own-login read fails closed
  # (an account literally named null is refused the same way).
  [ "$out" != "null" ] || return 1
  run_login="$out"
  return 0
}

attempt_order() {
  local out created
  out="$("$FORGE" issue provenance "$n" 2>/dev/null)" || return 1
  printf '%s' "$out" | jq -e --argjson n "$n" "$PROVENANCE_JQ" >/dev/null 2>&1 || return 1
  created="$(printf '%s' "$out" | jq -r '.created_at' 2>/dev/null)"
  [[ "$created" =~ $CREATED_RE ]] || return 1
  printf '%s' "$created" | jq -R -e 'fromdateiso8601 | type == "number"' >/dev/null 2>&1 || return 1
  o_login="$(printf '%s' "$out" | jq -r '.author_login' 2>/dev/null)"
  [[ "$o_login" =~ $LOGIN_RE ]] || return 1
  o_url="$(printf '%s' "$out" | jq -r '.url' 2>/dev/null)"
  case "$o_url" in
    https://?*) ;;
    *) return 1 ;;
  esac
  case "$o_url" in
    *[[:space:][:cntrl:]]*) return 1 ;;
  esac
  o_pr="$(printf '%s' "$out" | jq -r '.is_pull_request' 2>/dev/null)"
  o_state="$(printf '%s' "$out" | jq -r '.state' 2>/dev/null)"
  o_has_noplan="$(printf '%s' "$out" | jq -r 'if any(.labels[]; . == "no-plan") then "yes" else "no" end' 2>/dev/null)"
  o_body="$(printf '%s' "$out" | jq -r '.body' 2>/dev/null)"
  o_created="$created"
  return 0
}

attempt_events() {
  local out line
  out="$("$FORGE" issue label-events "$n" no-plan --added-and-closed 2>/dev/null)" || return 1
  out="$(printf '%s' "$out" | tr -d '\r')"
  o_closed_event=no
  while IFS= read -r line; do
    [ -n "$line" ] || continue
    case "$line" in
      "closed "*) o_closed_event=yes ;;
      "labeled "*) ;;
      *) return 1 ;;
    esac
  done <<<"$out"
  return 0
}

attempt_comments() {
  local out
  out="$("$FORGE" issue view "$n" --json comments 2>/dev/null)" || return 1
  printf '%s' "$out" | jq -e "$COMMENTS_JQ" >/dev/null 2>&1 || return 1
  o_marker_count="$(printf '%s' "$out" | jq -r --arg m "$MARKER_CONSUMED" "$MARKER_COUNT_JQ" 2>/dev/null)"
  [[ "$o_marker_count" =~ ^[0-9]+$ ]] || return 1
  o_comments="$out"
  return 0
}

attempt_edits() {
  local out
  out="$("$FORGE" issue body-edited "$n" 2>/dev/null)" || return 1
  o_edited="$(printf '%s' "$out" | tr -d '[:space:]')"
  return 0
}

attempt_reread() {
  local out
  out="$("$FORGE" issue view "$n" --json comments 2>/dev/null)" || return 1
  printf '%s' "$out" | jq -e "$COMMENTS_JQ"' and all(.comments[]; (.createdAt | type) == "string")' >/dev/null 2>&1 || return 1
  o_earliest="$(printf '%s' "$out" | jq -r --arg m "$MARKER_CONSUMED" "$EARLIEST_JQ" 2>/dev/null)" || return 1
  return 0
}

# ---- 1-2: default branch and fetch ----------------------------------------------------------

default_branch=""
retry_read attempt_default || unreadable default-branch
ev_default="$default_branch"
retry_read attempt_fetch || unreadable fetch

# ---- 3: the section's file, from origin and never the working tree ---------------------------

commit="$(git rev-parse --verify --quiet "refs/remotes/origin/$default_branch^{commit}" 2>/dev/null | tr -d '\r')"
case "$commit" in
  ''|*[!0-9a-f]*) unreadable claude-md ;;
esac
case "${#commit}" in
  40|64) ;;
  *) unreadable claude-md ;;
esac
ev_commit="$commit"
if ! git cat-file -e "$commit:CLAUDE.md" >/dev/null 2>&1; then
  reject not-opted-in
fi
claude_text="$(git show "$commit:CLAUDE.md" 2>/dev/null)" || unreadable claude-md

# ---- 4: the section --------------------------------------------------------------------------

# Fence-aware: a heading inside a fenced block neither starts the section nor ends it, the first
# heading with the exact title wins, and the first marker line proves the heading was found.
section="$(awk '
  {
    if (!inx) {
      if ($0 ~ /^```/) { tf = !tf; next }
      if (!tf && $0 ~ /^#+[[:space:]]+Full auto orders[[:space:]]*$/) {
        print "SECTION"; inx = 1; match($0, /^#+/); d = RLENGTH
      }
      next
    }
    if ($0 ~ /^```/) { infence = !infence }
    if (!infence && $0 ~ /^#+[[:space:]]/) { match($0, /^#+/); if (RLENGTH <= d) exit }
    print
  }' <<<"$claude_text")"
[ -n "$section" ] || reject not-opted-in
fence="$(awk '
  /^```/ { if (!f) { f = 1; print "FENCE"; next } else { exit } }
  f { print }' <<<"$section")"
case "$fence" in
  FENCE*) ;;
  *) ev_detail="no-fence"; reject section-malformed ;;
esac
issuers=""
issuer_count=0
max_age_lines=0
max_age=24
first_line=1
while IFS= read -r line; do
  if [ "$first_line" = 1 ]; then first_line=0; continue; fi
  v="$(trim "$line")"
  case "$v" in
    ''|'#'*) continue ;;
    issuer:*)
      val="$(trim "${v#issuer:}")"
      if ! [[ "$val" =~ $LOGIN_RE ]]; then ev_detail="bad-issuer"; reject section-malformed; fi
      issuers="$issuers $(lower "$val")"
      issuer_count=$((issuer_count + 1))
      ;;
    max-age-hours:*)
      val="$(trim "${v#max-age-hours:}")"
      max_age_lines=$((max_age_lines + 1))
      if [ "$max_age_lines" -gt 1 ]; then ev_detail="multiple-max-age"; reject section-malformed; fi
      if ! [[ "$val" =~ ^[0-9]{1,3}$ ]]; then ev_detail="bad-max-age"; reject section-malformed; fi
      max_age=$((10#$val))
      if [ "$max_age" -lt 1 ] || [ "$max_age" -gt 168 ]; then ev_detail="bad-max-age"; reject section-malformed; fi
      ;;
    *) ev_detail="unknown-key"; reject section-malformed ;;
  esac
done <<<"$fence"
if [ "$issuer_count" -eq 0 ]; then ev_detail="no-issuer"; reject section-malformed; fi
ev_max_age="$max_age"

# ---- 5-6: the run's own login and the order ---------------------------------------------------

run_login=""
retry_read attempt_login || unreadable own-login
ev_run_login="$run_login"

o_login="" o_url="" o_pr="" o_state="" o_has_noplan="" o_body="" o_created=""
retry_read attempt_order || unreadable order
ev_number="$n"
ev_url="$o_url"
ev_issuer="$o_login"
ev_created="$o_created"

# ---- 7-10: what the order is, who wrote it, and whether it is open ----------------------------

[ "$o_pr" = "false" ] || reject not-an-issue
author_lc="$(lower "$o_login")"
[ "$author_lc" != "$(lower "$run_login")" ] || reject self-authored
case "$issuers " in
  *" $author_lc "*) ;;
  *) reject not-listed ;;
esac
[ "$o_state" = "open" ] || reject closed

# ---- 11-14: consumed before, held by no-plan, edited -----------------------------------------

o_closed_event=""
retry_read attempt_events || unreadable events
if [ "$o_closed_event" != "no" ]; then ev_detail="closed-event"; reject consumed; fi
o_marker_count="" o_comments=""
retry_read attempt_comments || unreadable comments
if [ "$o_marker_count" != "0" ]; then ev_detail="consume-comment"; reject consumed; fi
[ "$o_has_noplan" = "yes" ] || reject not-held
o_edited="x"
retry_read attempt_edits || unreadable edits
[ -z "$o_edited" ] || reject edited

# ---- 15-17: the body's marker and scope line --------------------------------------------------

first_line="${o_body%%$'\n'*}"
first_line="${first_line%$'\r'}"
[ "$first_line" = "$MARKER_ORDER" ] || reject no-marker
scope_lines=0
scope_val=""
while IFS= read -r line; do
  line="${line%$'\r'}"
  case "$line" in
    scope:*)
      scope_lines=$((scope_lines + 1))
      scope_val="$(trim "${line#scope:}")"
      ;;
  esac
done <<<"$o_body"
[ "$scope_lines" -eq 1 ] || reject bad-scope-line
valid_scope "$scope_val" || reject bad-scope-line
ev_scope="$scope_val"
[ "$scope_val" = "$scope_arg" ] || reject scope-mismatch

# ---- 18: age ----------------------------------------------------------------------------------

now="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
age="$(jq -rn --arg now "$now" --arg c "$o_created" '($now | fromdateiso8601) - ($c | fromdateiso8601)' 2>/dev/null)"
[[ "$age" =~ ^-?[0-9]+$ ]] || unreadable clock
ev_age="$age"
if [ "$age" -gt $((max_age * 3600)) ]; then ev_detail="too-old"; reject expired; fi
if [ "$age" -lt -300 ]; then ev_detail="future"; reject expired; fi

if [ "$mode" = "check" ]; then
  emit pass
fi

# ---- consume: comment, close, re-read ---------------------------------------------------------

fail_consume() { emit consume-failed "$1"; }

today="${now%%T*}"
comment_text="$(printf '<!-- harness-audit -->\n%s%s -->\nFull-auto order consumed by run %s on %s: scope `%s`, issuer %s, created %s. Closed so no later run can act on it.' "$MARKER_CONSUMED" "$run_id" "$run_id" "$today" "$scope_val" "$o_login" "$o_created")"
if ! "$FORGE" issue comment "$n" --body "$comment_text" >/dev/null 2>&1; then
  fail_consume comment
fi
if ! "$FORGE" issue close "$n" >/dev/null 2>&1; then
  fail_consume close
fi
o_earliest=""
retry_read attempt_reread || fail_consume unreadable
case "$o_earliest" in
  *"run=$run_id -->"*) ;;
  *) fail_consume race ;;
esac
ev_consumed_by="$run_id"
emit consumed
