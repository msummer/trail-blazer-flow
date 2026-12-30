#!/usr/bin/env bash
#
# integration-base.sh — the only reader of the CLAUDE.md section "Integration branches" (#761,
# ADR 0005, docs/reference/claude-md-contract.md item 16). The section maps a milestone title to an
# integration branch. A fail-closed script with a fixed stdout grammar: a section that is there but
# cannot be read for certain is never reported as absent.
#
# USAGE:
#   integration-base.sh list                        the declaration at the default branch's tip
#   integration-base.sh for-issues <n>... [--at <default-branch> <sha>]
#                                                   each issue's base branch
#   integration-base.sh ready <branch>              whether <branch> is on origin and holds the section
#   integration-base.sh --check <file>              parse a plain file; no git and no forge call
#   integration-base.sh -h|--help
#   <n>       an issue number: digits, no leading zero, at most 9 digits.
#   <branch>  an integration branch name, by the grammar below.
#   --at      read the section at <sha> (40 or 64 hex digits) and name <default-branch> as the
#             default branch, with no repository read and no fetch.
#
# THE SECTION: a heading whose text is exactly "Integration branches", at any depth, starting in
# column 0, and its first column-0 backtick fence. Blank lines and lines starting with "#" are
# ignored; every other line, with surrounding blanks removed, is
#     milestone: <title> = <branch>
# <title>   1-100 characters: words of [A-Za-z0-9._-] separated by single spaces.
# <branch>  integration/ and one segment [A-Za-z0-9][A-Za-z0-9._-]*, at most 100 characters in all,
#           with no ".." and no trailing "." or ".lock".
# Each title and each branch appears once, and the section holds at least one entry.
#
# STDOUT (line 1 is always the verdict):
#   list        integration=none|declared|malformed|unreadable
#   for-issues  integration=none|declared|malformed|unreadable
#   ready       integration=ready|not-ready|unreadable
#   With none or declared, list and for-issues then print default-branch=, tip=, and file=<path>
#   when the tree at that tip has a contract file (CLAUDE.md, or the file a CLAUDE.md symlink names);
#   with declared also fence-end=<line number of the closing fence>. list then prints one
#   "map: <branch> <title>" line per entry, in the file's order. for-issues prints one
#   "issue: <n> <branch>" line per <n>, in the order given: the branch mapped to the issue's
#   milestone title (byte for byte), or the default branch when the issue has no milestone or an
#   undeclared one. With no section it makes no forge call for the issues.
#   With malformed, unreadable or not-ready, one reason= line follows and nothing else:
#     malformed   no-fence unknown-key no-entries bad-title bad-branch duplicate-title
#                 duplicate-branch repeated-section ambiguous-markup
#     unreadable  default-branch fetch tip claude-md symlink parse issue branch
#     not-ready   missing (origin has no such branch), undeclared-on-branch (the file at that
#                 branch's tip does not read as declared)
#   --check prints "absent", "declared <n>" followed by the map lines, or "malformed <token>".
#
# EXIT CODES: 0 = none, declared or ready (--check: any of its three answers); 1 = malformed,
# unreadable or not-ready; 2 = usage or environment error (a bad argument, a missing tool, not
# inside a git repository, no usable forge backend where one is needed, a --check file that cannot
# be read or parsed) with a stderr reason and EMPTY stdout. Any other status is a crash, and a crash
# is no answer.
#
# WHERE THE SECTION IS READ: list and for-issues read CLAUDE.md by the sha of
# refs/remotes/origin/<default>, after fetching that exact ref, so neither the working tree, a local
# branch nor a tag named origin/<default> supplies it. ready does the same with <branch>'s own ref.
# A CLAUDE.md that is a symlink in that tree is followed one hop, by the rule of
# bin/governance-paths.sh: tree_entry and read_claude_md_at_base below are copies of its two
# functions, kept in step by hand (no bin/ script sources another). This copy of the second also
# records the path it read and turns every NUL byte into a control character, which the classifier
# then treats as doubt.
#
# THE MARKDOWN READER is bin/full-auto-order.sh's two-pass classifier (its comment states the line
# classes), ported by hand, with three differences: it keeps line numbers, it counts every visible
# heading (two are repeated-section), and it fails closed wherever a heading-shaped line may be
# hidden: a doubtful line with a heading-shaped line at or after it, a doubtful line met inside a
# comment or fence that already holds one, a doubtful line inside the section before its block
# closes, or a comment or fence that is never closed around a heading-shaped line is
# ambiguous-markup. A heading-shaped line wholly inside a closed comment or a closed fence, with no
# doubtful line in it, is not the section. Every awk is fed from a here-string (#255, #787) and its
# answer is checked: one that fails or stops early is reason=parse, never none.
#
# RETRY RULE: the default branch read, each fetch, the ls-remote and each issue read are attempted at
# most twice with one sleep 30 between. A determinate answer (a branch that is not on origin) is not
# retried.
#
# READ-ONLY TOWARDS THE FORGE AND THE WORKING TREE: forge.sh repo info and issue view, and git
# fetch, ls-remote, rev-parse and cat-file. The one change to the repository is the remote-tracking
# update a fetch makes. forge.sh is run from this script's own directory only, never by PATH lookup.
set -uo pipefail
export LC_ALL=C

RETRY_SLEEP=30
NL=$'\n'
TAB=$'\t'
HEADING_ERE='^#+[[:space:]]+Integration branches[[:space:]]*$'
TITLE_RE='^[A-Za-z0-9._-]+( [A-Za-z0-9._-]+)*$'
BRANCH_RE='^integration/[A-Za-z0-9][A-Za-z0-9._-]*$'
NUM_RE='^[1-9][0-9]{0,8}$'

case "$0" in
  */*) self_dir="${0%/*}" ;;
  *) self_dir="." ;;
esac
[ -n "$self_dir" ] || self_dir="/"
script_dir="$(cd "$self_dir" 2>/dev/null && pwd)"
[ -n "$script_dir" ] || { echo "integration-base.sh: could not resolve its own directory" >&2; exit 2; }
# FORGE — every forge read goes through bin/forge.sh (ADR 0003), resolved from THIS script's own
# directory only, never from PATH.
FORGE="$script_dir/forge.sh"
usage_line="usage: integration-base.sh list | for-issues <n>... [--at <default-branch> <sha>] | ready <branch> | --check <file>"

env_error() {
  echo "integration-base.sh: $1" >&2
  exit 2
}
die_usage() {
  echo "integration-base.sh: $1" >&2
  echo "$usage_line" >&2
  exit 2
}

# trim VALUE — leading and trailing blanks removed.
trim() {
  local v="$1"
  v="${v#"${v%%[![:space:]]*}"}"
  v="${v%"${v##*[![:space:]]}"}"
  printf '%s' "$v"
}

valid_integration_branch() {
  [ "${#1}" -le 100 ] || return 1
  [[ "$1" =~ $BRANCH_RE ]] || return 1
  case "$1" in
    *..*|*.|*.lock) return 1 ;;
  esac
  return 0
}

valid_title() {
  [ "${#1}" -le 100 ] || return 1
  [[ "$1" =~ $TITLE_RE ]] || return 1
  return 0
}

# valid_ref_name NAME — a branch name safe to splice into a ref.
valid_ref_name() {
  case "$1" in
    ''|-*|*..*|*[!A-Za-z0-9._/-]*|/*|*/) return 1 ;;
  esac
  return 0
}

is_sha() {
  case "$1" in
    ''|*[!0-9a-f]*) return 1 ;;
  esac
  case "${#1}" in
    40|64) return 0 ;;
  esac
  return 1
}

# ---- the reader ------------------------------------------------------------------------------

# parse_body TEXT — the lines of the section's block. Sets ib_state=declared, ib_map and ib_count, or
# ib_state=malformed and ib_token.
parse_body() {
  local line v rest title branch titles="$NL" branches="$NL"
  while IFS= read -r line; do
    v="$(trim "$line")"
    case "$v" in
      ''|'#'*) continue ;;
      milestone:*) ;;
      *) ib_state=malformed; ib_token=unknown-key; return 0 ;;
    esac
    rest="${v#milestone:}"
    title="$(trim "${rest%%=*}")"
    branch=""
    case "$rest" in
      *=*) branch="$(trim "${rest#*=}")" ;;
    esac
    valid_title "$title" || { ib_state=malformed; ib_token=bad-title; return 0; }
    valid_integration_branch "$branch" || { ib_state=malformed; ib_token=bad-branch; return 0; }
    case "$titles" in
      *"$NL$title$NL"*) ib_state=malformed; ib_token=duplicate-title; return 0 ;;
    esac
    case "$branches" in
      *"$NL$branch$NL"*) ib_state=malformed; ib_token=duplicate-branch; return 0 ;;
    esac
    titles="$titles$title$NL"
    branches="$branches$branch$NL"
    ib_map="$ib_map$branch $title$NL"
    ib_count=$((ib_count + 1))
  done <<<"$1"
  if [ "$ib_count" -eq 0 ]; then ib_state=malformed; ib_token=no-entries; return 0; fi
  ib_state=declared
  return 0
}

# parse_content TEXT — TEXT is a contract file with every NUL turned into a control character. Sets
# ib_state (none|declared|malformed), ib_token (malformed), ib_fence_end, ib_map ("<branch> <title>"
# lines) and ib_count. Returns 1 when an awk failed or did not answer in full.
parse_content() {
  local hit classified section head
  ib_state="" ib_token="" ib_fence_end="" ib_map="" ib_count=0
  hit="$(awk -v h="$HEADING_ERE" '{ sub(/\r$/, "") } $0 ~ h { f = 1 } END { print f + 0 }' <<<"$1" 2>/dev/null)" || return 1
  case "$hit" in
    0) ib_state=none; return 0 ;;
    1) ;;
    *) return 1 ;;
  esac
  classified="$(awk -v h="$HEADING_ERE" '
  function fence_run(v, ch,   k, n) {
    k = 0
    while (k < 3 && substr(v, k + 1, 1) == " ") k++
    n = 0
    while (substr(v, k + n + 1, 1) == ch) n++
    return n
  }
  function trailing_blank(v, ch,   k, n) {
    k = 0
    while (k < 3 && substr(v, k + 1, 1) == " ") k++
    n = 0
    while (substr(v, k + n + 1, 1) == ch) n++
    return (substr(v, k + n + 1) ~ /^[[:space:]]*$/)
  }
  function lead_spaces(v,   k) {
    k = 0
    while (substr(v, k + 1, 1) == " ") k++
    return k
  }
  function indent_width(v,   i, c, w) {
    w = 0
    for (i = 1; i <= length(v); i++) {
      c = substr(v, i, 1)
      if (c == " ") w++
      else if (c == "\t") w += 4
      else break
    }
    return w
  }
  function run_at(v, k, ch,   n) {
    n = 0
    while (substr(v, k + n + 1, 1) == ch) n++
    return n
  }
  function visit(   i, k, n, ch, rest, pos, cc) {
    cc = $0
    gsub(/\t/, " ", cc)
    if (cc ~ /[[:cntrl:]]/) return 1
    if (incomment) {
      i = index($0, "-->")
      if (i == 0) return 0
      incomment = 0
      return (substr($0, i + 3) !~ /^[[:space:]]*$/)
    }
    if (infence) {
      if ($0 !~ /^[[:space:]]*$/ && indent_width($0) < findent) return 1
      if (fence_run($0, fch) >= flen && trailing_blank($0, fch)) {
        if (col0) print "C" NR ":"
        infence = 0
      } else if (col0) {
        print "I" NR ":" $0
      }
      return 0
    }
    k = lead_spaces($0)
    if (k <= 3 && substr($0, k + 1, 4) == "<!--") {
      rest = substr($0, k + 5)
      if (substr(rest, 1, 1) == ">" || substr(rest, 1, 2) == "->") return 1
      i = index(rest, "-->")
      if (i == 0) {
        if (k > 0) return 1
        incomment = 1
        opened = NR
        return 0
      }
      return (substr(rest, i + 3) !~ /^[[:space:]]*$/)
    }
    if (k <= 3) {
      ch = substr($0, k + 1, 1)
      if (ch == "`" || ch == "~") {
        n = run_at($0, k, ch)
        if (n >= 3 && (ch == "~" || index(substr($0, k + n + 1), "`") == 0)) {
          infence = 1; fch = ch; flen = n; findent = k; opened = NR
          col0 = (ch == "`" && k == 0)
          if (col0) print "O" NR ":"
          return 0
        }
      }
    }
    if (index($0, "```") > 0 || index($0, "~~~") > 0) return 1
    pos = 0
    while ((i = index(substr($0, pos + 1), "<!--")) > 0) pos += i
    if (pos > 0 && index(substr($0, pos + 4), "-->") == 0) return 1
    if ($0 ~ /^[ \t]*<\/?[A-Za-z][A-Za-z0-9-]*([ \t>\/]|$)/) return 1
    if ($0 ~ /^[ \t]*<\?/) return 1
    if ($0 ~ /^[ \t]*<!/ && $0 !~ /^[ \t]*<!--/) return 1
    print "T" NR ":" $0
    return 0
  }
  {
    sub(/\r$/, "")
    if (dl) {
      if ($0 ~ h) hh = 1
      next
    }
    if (visit()) {
      dl = NR
      if ($0 ~ h) hh = 1
      next
    }
    if (!incomment && !infence) hidden = 0
    else if ($0 ~ h) hidden = 1
  }
  END {
    if (dl) print "Z" dl ":" ((hh || hidden) + 0)
    else if (hidden) print "Z" opened ":1"
    print "E"
  }' <<<"$1" 2>/dev/null)" || return 1
  section="$(awk -v h="$HEADING_ERE" '
  {
    k = substr($0, 1, 1)
    if ($0 == "E") { whole = 1; next }
    p = index($0, ":")
    nr = substr($0, 2, p - 2)
    t = substr($0, p + 1)
    if (k == "Z") { dl = nr; hh = t + 0; next }
    if (k == "T" && t ~ h) {
      heads++
      if (heads == 1) { insec = 1; match(t, /^#+/); d = RLENGTH; next }
    }
    if (!insec || closed) next
    if (k == "T" && t ~ /^#+[[:space:]]/) { match(t, /^#+/); if (RLENGTH <= d) { closed = 1; next } }
    if (done) next
    if (k == "O") { f = 1; next }
    if (f && k == "I") { body[++nb] = t; next }
    if (f && k == "C") { done = 1; fend = nr }
  }
  END {
    if (!whole) exit
    if (dl && (hh || (insec && !done && !closed))) { print "MAL ambiguous-markup"; exit }
    if (heads == 0) { print "NONE"; exit }
    if (heads > 1) { print "MAL repeated-section"; exit }
    if (!done) { print "MAL no-fence"; exit }
    print "OK " fend
    for (i = 1; i <= nb; i++) print body[i]
  }' <<<"$classified" 2>/dev/null)" || return 1
  head="${section%%"$NL"*}"
  case "$head" in
    NONE) ib_state=none; return 0 ;;
    "MAL "*) ib_state=malformed; ib_token="${head#MAL }"; return 0 ;;
    "OK "*) ib_fence_end="${head#OK }" ;;
    *) return 1 ;;
  esac
  case "$section" in
    *"$NL"*) parse_body "${section#*"$NL"}" ;;
    *) parse_body "" ;;
  esac
}

# ---- output ----------------------------------------------------------------------------------

# fail_with VERDICT REASON — the whole output of a malformed, unreadable or not-ready answer.
fail_with() {
  printf 'integration=%s\nreason=%s\n' "$1" "$2"
  exit 1
}
unreadable() { fail_with unreadable "$1"; }

# error_out MESSAGE CODE — what the two copied tree functions call on a contract file they cannot
# follow or read.
error_out() {
  echo "integration-base.sh: $1" >&2
  case "$1" in
    *"is a symlink"*) unreadable symlink ;;
  esac
  unreadable claude-md
}

# ---- the tree read (copies of bin/governance-paths.sh's functions) ----------------------------

# tree_entry TREEISH NAME — lists the tree TREEISH (`git cat-file -p`) and sets te_found (yes|no)
# and, for the entry named exactly NAME, te_mode, te_type and te_sha. Returns 1 when the listing
# itself fails. A name git quotes in the listing is matched in its quoted form, so it equals a NAME
# only when NAME is that quoted text.
tree_entry() {
  local listing rest line meta name tail
  te_found="no"
  te_mode=""
  te_type=""
  te_sha=""
  listing="$(git cat-file -p "$1" 2>/dev/null)" || return 1
  rest="$listing"
  while [ -n "$rest" ]; do
    case "$rest" in
      *"$NL"*) line="${rest%%"$NL"*}"; rest="${rest#*"$NL"}" ;;
      *) line="$rest"; rest="" ;;
    esac
    case "$line" in
      *"$TAB"*) : ;;
      *) continue ;;
    esac
    meta="${line%%"$TAB"*}"
    name="${line#*"$TAB"}"
    [ "$name" = "$2" ] || continue
    te_mode="${meta%% *}"
    tail="${meta#* }"
    te_type="${tail%% *}"
    te_sha="${tail#* }"
    te_found="yes"
    return 0
  done
  return 0
}

# read_claude_md_at_base — sets claude_content to the text of the CLAUDE.md the tree of $base names
# (the caller's local, seen here through dynamic scope) and claude_path to the path read, or leaves
# claude_found=no when that tree has no entry named exactly CLAUDE.md.
read_claude_md_at_base() {
  local src_sha target shown reason dir file treeish ty
  claude_found="no"
  claude_content=""
  claude_path=""
  tree_entry "${base}^{tree}" "CLAUDE.md" || \
    error_out "could not list the tree of $base" 1
  [ "$te_found" = "yes" ] || return 0
  case "$te_mode" in
    100644|100755)
      src_sha="$te_sha"
      claude_path="CLAUDE.md"
      ;;
    120000)
      target="$(git cat-file blob "$te_sha" 2>/dev/null)" || \
        error_out "CLAUDE.md at $base is a symlink whose text could not be read" 1
      shown="$(printf '%s' "$target" | tr -c '[:print:]' '?')"
      reason=""
      case "$target" in
        "") reason="is empty" ;;
        /*) reason="is an absolute path" ;;
        *[[:cntrl:]]*) reason="holds a control character" ;;
      esac
      if [ -z "$reason" ]; then
        while :; do
          case "$target" in
            ./*) target="${target#./}" ;;
            *) break ;;
          esac
        done
        case "/$target/" in
          *//*|*/./*|*/../*) reason="is not a plain relative path (it has an empty, . or .. segment)" ;;
        esac
      fi
      [ -z "$reason" ] || \
        error_out "CLAUDE.md at $base is a symlink to '$shown' that $reason" 1
      case "$target" in
        */*) dir="${target%/*}"; file="${target##*/}"; treeish="$base:$dir" ;;
        *) dir=""; file="$target"; treeish="${base}^{tree}" ;;
      esac
      if [ -n "$dir" ]; then
        ty="$(git cat-file -t "$treeish" 2>/dev/null)" || ty=""
        [ "$ty" = "tree" ] || \
          error_out "CLAUDE.md at $base is a symlink to '$shown' whose directory is missing from that tree" 1
      fi
      tree_entry "$treeish" "$file" || \
        error_out "CLAUDE.md at $base is a symlink to '$shown' whose directory could not be listed" 1
      [ "$te_found" = "yes" ] || \
        error_out "CLAUDE.md at $base is a symlink to '$shown' that points at a missing file" 1
      case "$te_mode" in
        100644|100755) src_sha="$te_sha" ;;
        120000) error_out "CLAUDE.md at $base is a symlink to '$shown' that points at another symlink" 1 ;;
        *) error_out "CLAUDE.md at $base is a symlink to '$shown' that does not point at a file" 1 ;;
      esac
      claude_path="$target"
      ;;
    *)
      error_out "CLAUDE.md at $base is neither a file nor a symlink (mode $te_mode)" 1
      ;;
  esac
  claude_content="$(git cat-file blob "$src_sha" 2>/dev/null | tr '\000' '\001')" || \
    error_out "could not read CLAUDE.md at $base" 1
  claude_found="yes"
  return 0
}

# read_section_at SHA — reads and parses the contract file of that commit. A tree with no contract
# file has no section.
read_section_at() {
  local base="$1"
  read_claude_md_at_base
  if [ "$claude_found" != "yes" ]; then
    ib_state=none ib_token="" ib_fence_end="" ib_map="" ib_count=0
    return 0
  fi
  parse_content "$claude_content" || unreadable parse
}

# ---- forge and git reads ----------------------------------------------------------------------

# retry_read ATTEMPT_FN — one retry after RETRY_SLEEP seconds.
retry_read() {
  "$1" && return 0
  sleep "$RETRY_SLEEP" || true
  "$1"
}

attempt_default() {
  local out name
  out="$("$FORGE" repo info --json defaultBranchRef 2>/dev/null)" || return 1
  name="$(printf '%s' "$out" | jq -r 'if (.defaultBranchRef.name | type) == "string" then .defaultBranchRef.name else "" end' 2>/dev/null | tr -d '\r')"
  valid_ref_name "$name" || return 1
  default_branch="$name"
  return 0
}

attempt_fetch() {
  git fetch origin "+refs/heads/$fetch_branch:refs/remotes/origin/$fetch_branch" >/dev/null 2>&1
}

# fetch_tip BRANCH — fetches that exact ref and sets tip to the sha of its remote-tracking ref,
# resolved by its full name.
fetch_tip() {
  fetch_branch="$1"
  retry_read attempt_fetch || unreadable fetch
  tip="$(git rev-parse --verify --quiet "refs/remotes/origin/$1^{commit}" 2>/dev/null | tr -d '\r')"
  is_sha "$tip" || unreadable tip
}

attempt_ls_remote() {
  local rc
  git ls-remote --exit-code --heads origin "refs/heads/$branch_arg" >/dev/null 2>&1
  rc=$?
  case "$rc" in
    0) ls_found=yes ;;
    2) ls_found=no ;;
    *) return 1 ;;
  esac
  return 0
}

# attempt_issue — the issue's mapped branch, or empty, into issue_branch. The title never leaves jq.
attempt_issue() {
  local out answer
  out="$("$FORGE" issue view "$issue_n" --json milestone 2>/dev/null)" || return 1
  answer="$(printf '%s' "$out" | jq -r -s --arg map "$ib_map" '
    if length == 1 and (.[0] | type) == "object" and (.[0] | has("milestone"))
       and (.[0].milestone == null or ((.[0].milestone | type) == "object" and (.[0].milestone.title | type) == "string"))
    then .[0].milestone as $m
      | "B:" + (if $m == null then ""
                else [ $map | split("\n")[] | select(length > 0) | index(" ") as $i
                       | select(.[$i + 1:] == $m.title) | .[0:$i] ] | .[0] // "" end)
    else error("shape") end' 2>/dev/null | tr -d '\r')" || return 1
  case "$answer" in
    B:*) issue_branch="${answer#B:}" ;;
    *) return 1 ;;
  esac
  return 0
}

# print_head — the lines list and for-issues share for a none or declared answer.
print_head() {
  printf 'integration=%s\ndefault-branch=%s\ntip=%s\n' "$ib_state" "$default_branch" "$tip"
  if [ -n "$claude_path" ]; then printf 'file=%s\n' "$claude_path"; fi
  if [ "$ib_state" = declared ]; then printf 'fence-end=%s\n' "$ib_fence_end"; fi
}

# ---- usage ------------------------------------------------------------------------------------

[ "$#" -gt 0 ] || die_usage "missing mode"
mode="$1"
shift
nums=""
at_branch=""
at_sha=""
branch_arg=""
check_file=""
case "$mode" in
  -h|--help)
    echo "$usage_line"
    echo "Reads the 'Integration branches' section of CLAUDE.md."
    echo "Exit 0 = none, declared or ready; 1 = malformed, unreadable or not-ready; 2 = usage/environment error."
    echo "See this script's header for the section's form and the output."
    exit 0
    ;;
  list)
    [ "$#" -eq 0 ] || die_usage "list takes no argument"
    ;;
  for-issues)
    while [ "$#" -gt 0 ]; do
      if [ "$1" = "--at" ]; then
        [ "$#" -eq 3 ] || die_usage "--at takes <default-branch> <sha> and comes last"
        at_branch="$2"
        at_sha="$3"
        valid_ref_name "$at_branch" || die_usage "--at: not an acceptable branch name"
        is_sha "$at_sha" || die_usage "--at: the sha must be 40 or 64 hex digits"
        break
      fi
      [[ "$1" =~ $NUM_RE ]] || die_usage "an issue number must be digits only, no leading zero, at most 9 digits"
      nums="$nums $1"
      shift
    done
    [ -n "$nums" ] || die_usage "for-issues needs at least one issue number"
    ;;
  ready)
    [ "$#" -eq 1 ] || die_usage "ready takes exactly <branch>"
    branch_arg="$1"
    valid_integration_branch "$branch_arg" || die_usage "the branch must be integration/<name>"
    ;;
  --check)
    [ "$#" -eq 1 ] || die_usage "--check takes exactly <file>"
    check_file="$1"
    ;;
  *) die_usage "unknown mode" ;;
esac

# ---- --check ----------------------------------------------------------------------------------

if [ "$mode" = "--check" ]; then
  [ -f "$check_file" ] && [ -r "$check_file" ] || env_error "cannot read the file"
  content="$(tr '\000' '\001' < "$check_file" 2>/dev/null)" || env_error "cannot read the file"
  parse_content "$content" || env_error "could not parse the file"
  case "$ib_state" in
    none) echo "absent" ;;
    malformed) echo "malformed $ib_token" ;;
    declared)
      echo "declared $ib_count"
      while IFS= read -r entry; do
        [ -z "$entry" ] || printf 'map: %s\n' "$entry"
      done <<<"$ib_map"
      ;;
  esac
  exit 0
fi

# ---- the modes that read the repository -------------------------------------------------------

command -v git >/dev/null 2>&1 || env_error "git not found on PATH"
if [ "$mode" != "ready" ]; then
  command -v jq >/dev/null 2>&1 || env_error "jq not found on PATH"
fi
toplevel="$(git rev-parse --show-toplevel 2>/dev/null)"
[ -n "$toplevel" ] || env_error "not inside a git repository"
cd "$toplevel" 2>/dev/null || env_error "could not cd to the repo toplevel: $toplevel"

default_branch="" tip="" fetch_branch="" claude_found="" claude_content="" claude_path=""

if [ "$mode" = "ready" ]; then
  ls_found=""
  retry_read attempt_ls_remote || unreadable branch
  [ "$ls_found" = "yes" ] || fail_with not-ready missing
  fetch_tip "$branch_arg"
  read_section_at "$tip"
  [ "$ib_state" = "declared" ] || fail_with not-ready undeclared-on-branch
  echo "integration=ready"
  exit 0
fi

if [ -n "$at_sha" ]; then
  default_branch="$at_branch"
  tip="$at_sha"
else
  "$FORGE" backend >/dev/null 2>&1 || env_error "no usable forge backend (see docs/reference/forge.md)"
  retry_read attempt_default || unreadable default-branch
  fetch_tip "$default_branch"
fi
read_section_at "$tip"
[ "$ib_state" != "malformed" ] || fail_with malformed "$ib_token"

if [ "$mode" = "list" ]; then
  print_head
  while IFS= read -r entry; do
    [ -z "$entry" ] || printf 'map: %s\n' "$entry"
  done <<<"$ib_map"
  exit 0
fi

# for-issues: every issue is read before anything is printed, so an unreadable one leaves no issue
# line behind.
issue_lines=""
issue_n="" issue_branch=""
for issue_n in $nums; do
  issue_branch=""
  if [ "$ib_state" = "declared" ]; then
    retry_read attempt_issue || unreadable issue
  fi
  issue_lines="${issue_lines}issue: $issue_n ${issue_branch:-$default_branch}$NL"
done
print_head
printf '%s' "$issue_lines"
exit 0
