#!/usr/bin/env bash
#
# governance-paths.sh — the merge floor's governance-path classifier (#331, folds in #330).
#
# Three modes:
#
#   governance-paths.sh <base-sha> <head-oid>
#     "Floor mode" — bin/merge-floor.sh's governance-path read. Runs its own
#     NUL-delimited, rename-free diff from the comparison point (see "Comparison point" below) to
#     <head-oid> (<base-sha> and <head-oid> are each a 40- or 64-char
#     lowercase hex object id — 64 for a SHA-256 repo), classifies every changed path, and prints
#     one line per path, in diff order:
#       governance: <path>   — the path is governance (see the rules below), original case
#       changed: <path>      — the path is not governance, original case
#     followed by exactly one final line, always the LAST line of stdout:
#       verdict=none          — no governance path changed
#       verdict=lessons-only  — the governance set is EXACTLY {.claude/LESSONS.md}, compared
#                                case-sensitively (a non-governance path alongside it is fine)
#       verdict=hold          — any other non-empty governance set
#       verdict=error         — see "Failure modes" below; exits non-zero, and NO governance:/
#                                changed: line is ever printed for this run (stdout is buffered
#                                until every path is classified — a forged path can't smuggle a
#                                fake verdict line in ahead of a later error)
#     Exit 0 for none/lessons-only/hold. Exit 2 for a bad-arguments error (before any git call —
#     see "Failure modes"); exit 1 for every other error.
#
#   governance-paths.sh --check <file>
#     The doctor's (bin/check-harness.sh) validation mode: parses FILE (a CLAUDE.md) for the
#     "Governance paths" section only, prints exactly one of:
#       absent            — no "Governance paths" section
#       declared <n>       — a well-formed section declaring <n> glob(s)
#       malformed <token>  — see the malformed tokens below
#     and exits 0. An unreadable FILE exits 2 (no line printed). FILE is read through the
#     filesystem, so a symlink is followed as the operating system follows it: this mode does not
#     apply floor mode's one-hop rule below, and it can report a section as declared for a
#     CLAUDE.md symlink that floor mode refuses.
#
#   governance-paths.sh --paths <file>   (paths, newline-separated, on stdin)
#     The tracker's display-only mode (bin/tracker-sync.sh): classifies the paths on stdin
#     against the built-in rules plus the globs declared in FILE's "Governance paths" section
#     (when it has one), through the same path loop and verdict code floor mode uses, and prints
#     the same stdout: `governance: <p>` / `changed: <p>` lines in input order, then exactly one
#     final `verdict=none|lessons-only|hold` line, exit 0. A last path with no trailing newline is
#     still classified. FILE is read as a plain file through the filesystem (no one-hop rule, no
#     base-tip read) and the result never decides a merge. It runs no git command and writes no
#     file. Fail-closed: every failure prints `verdict=error` alone on stdout (no path line) —
#     exit 2 for an unreadable or missing FILE or a wrong argument count; exit 1 for a malformed
#     section, empty stdin, a blank line between paths, or a path with a control character (CR
#     and TAB included).
#
# Governance rules (README "The CLAUDE.md contract", item 10). A changed path is governance when
# EITHER of these fires (declared globs only ever ADD holds — the result is the built-in test OR
# the declared test, never a replacement):
#   - Built-in (case-insensitive, unconditional): any path segment equal to `.claude`, `.github`,
#     `.gitlab`, `adr`, or `adrs`; or a final path segment equal to `claude.md`, `action.yml`,
#     `action.yaml`, or `.gitlab-ci.yml`.
#   - Declared (only when the base tip's CLAUDE.md carries a well-formed "Governance paths"
#     section — see below): the path matches one of the section's declared globs.
#
# The base tip's CLAUDE.md is read from the base TREE, not by path: the tree entry named exactly
# CLAUDE.md decides what is read (bin/reserve-paths.sh reads it the same way).
#   - A plain file (mode 100644 or 100755) is read as it is.
#   - A symlink (mode 120000, e.g. CLAUDE.md -> AGENTS.md) is followed exactly ONE hop, inside the
#     base tree: its text, after any leading `./` segments are dropped, must be a plain relative
#     path (no leading '/', no empty, `.` or `..` segment, no control character) naming a plain file
#     of that same tree, which is then read. A link that is absolute, escapes, is missing, names
#     another symlink, a symlinked directory or a directory is an error, never "no section".
#   - No entry named exactly CLAUDE.md (a file tracked as claude.md is not read) means no declared
#     globs; an entry that is neither a file nor a symlink is an error.
#
# Declared globs (README item 10; ADVISORY defaults accepted for #331's approved plan):
#   - read from a section titled exactly "Governance paths" (any '#' depth) in CLAUDE.md AT THE
#     BASE TIP — never the PR head, never the working tree (a PR can't loosen the rule it's held
#     against by editing CLAUDE.md itself in the same PR);
#   - only the section's FIRST fenced code block is read; blank lines and '#'-prefixed lines
#     inside it are ignored; every other line is trimmed and is one glob;
#   - matching is case-insensitive (both the glob and the path are lower-cased first);
#   - a glob with no '/' matches the path's FINAL segment at any depth (e.g. `Jenkinsfile` also
#     catches `ci/Jenkinsfile`);
#   - a glob with a '/' matches the WHOLE repo-relative path, anchored at the repo root;
#   - a trailing '/' means "everything beneath" (`docs/policies/` becomes `docs/policies/*`);
#   - '*' and '?' follow plain shell `case`-pattern (fnmatch) semantics — '*' crosses '/', so `**`
#     is no different from `*`;
#   - '[' and ']' are literal, never a character class, but only in a route-parameter group:
#     `[name]`, `[...name]`, `[[name]]` or `[[...name]]` with name = [A-Za-z_][A-Za-z0-9_]* (the
#     same rule as bin/reserve-paths.sh), so `app/api/[...slug]/` matches
#     `app/api/[...slug]/route.ts` and `pages/[id].tsx` matches exactly that file. A '[' or ']'
#     anywhere else (`[0-9]`, `[a-z]`, `[!x]`, an unbalanced one), or a backslash in an entry
#     that holds a bracket (`pages/\[id].tsx`), makes the WHOLE section malformed, token `bracket`;
#   - a line starting '!' (negation) or '/' or './' (a leading slash) makes the WHOLE section
#     malformed, fail-closed — a glob that would otherwise silently never match is exactly the
#     failure this script exists to prevent, not something to tolerate;
#   - no tree entry named exactly CLAUDE.md at the base tip ⇒ NOT an error — only the built-in
#     rules apply;
#   - CLAUDE.md present but no "Governance paths" section ⇒ same as above (no declared globs);
#   - CLAUDE.md present with a "Governance paths" section that IS malformed ⇒ floor mode errors
#     out (verdict=error, exit 1) rather than silently falling back to "built-in only" — a
#     malformed section holds every PR until a human fixes it (see the README's item 10 and the
#     doctor's WARN, which never FAILs on this).
#
# Nothing read from CLAUDE.md is ever executed, eval'd, or expanded as anything but an unquoted
# `case` pattern (plain fnmatch matching only — no command substitution, no tilde expansion, no
# re-splitting on '|' — a `case` pattern built from an unquoted parameter expansion is matched
# literally, never re-parsed as shell syntax; confirmed live under bash 3.2). A declared glob line
# is never echoed anywhere in this script's output, including in a malformed-section error.
#
# --no-renames (moved here from skills/issue-cycle/SKILL.md, #324): a renamed governance file
# would otherwise disappear from a rename-aware `git diff --name-only` (it prints only the new
# path) and skip the OLD path it moved from; --no-renames instead prints both the old path (still
# `governance:`, since it's the change the floor must catch) and the new one, unaffected by the
# repo's own `diff.renames` config. `-z` (NUL-delimited paths, read via `read -r -d ''`) sidesteps
# `core.quotePath` entirely — no path is ever quoted/escaped, so a path is read byte-for-byte.
# `cd` to the repo toplevel before the diff neutralises `diff.relative` (confirmed live under bash
# 3.2: run from a subdirectory with `diff.relative=true`, `git diff --name-only` silently drops
# every path outside that subdirectory instead of erroring — a governance path could vanish from
# the list with no error at all; cd'ing to the toplevel first makes cwd == the diff's own root, so
# `diff.relative` has nothing left to narrow).
#
# Comparison point (#680): the diff starts at the single merge base of <base-sha> and <head-oid>
# when `git merge-base --all` prints exactly one commit, and at <base-sha> itself otherwise (no
# common ancestor, a criss-cross history with several merge bases, or any merge-base failure),
# which is the wider list. When <base-sha> is an ancestor of <head-oid> the merge base is
# <base-sha>, so the output is the same as a direct comparison. For a head behind the base the
# list is the head's own changes since it branched, not an exact account of what a merge would
# land (directory-rename detection and criss-cross virtual bases can differ); the merge floor
# never passes such a head (its ancestry check holds it) and re-reads after the branch is
# updated. The CLAUDE.md is still read at <base-sha>.
#
# Failure modes (floor mode), every one `verdict=error` on stdout, a one-line reason on stderr,
# and NO governance:/changed: line ever printed for that run:
#   - not exactly two arguments, or either one isn't 40 or 64 lowercase hex characters — exit 2,
#     checked BEFORE any git call (so a value like `--output=/tmp/x` can never reach `git diff`
#     and make it write an arbitrary file — option injection via a pasted argument);
#   - not inside a git repository, or the base commit doesn't exist — exit 1;
#   - the base tree's CLAUDE.md entry can't be listed or read, is neither a file nor a symlink, or
#     is a symlink the one-hop rule above rejects — exit 1;
#   - the base tip's "Governance paths" section is malformed (see above) — exit 1, reason one of
#     `no-fence`, `unterminated-fence`, `no-globs`, `negation`, `leading-slash`, `bracket`;
#   - `git diff` itself fails (bad head object, or any other git error) — exit 1, quoting git's
#     own stderr;
#   - the diff prints zero paths, INCLUDING when the two arguments name the same commit or the head
#     has no changes of its own since the merge base (an ancestor of <base-sha>) — exit 1
#     (a PR that changed nothing is not a "safe to merge" verdict, it's a hold-and-investigate);
#   - any changed path contains a control character — exit 1 (a crafted path could otherwise
#     smuggle a fake `verdict=` line into this script's own stdout).
#
# Read-only: this script never writes to the repository, never stages, commits, or pushes
# anything, and never mutates CLAUDE.md or any other file it reads.
set -uo pipefail
export LC_ALL=C

NL=$'\n'
TAB=$'\t'

# error_out MESSAGE EXIT_CODE — the one exit path for every floor-mode/--check failure: MESSAGE to
# stderr, then the single fixed line "verdict=error" to stdout (floor mode's contract: the last
# stdout line is always exactly one verdict=<token>, and an error prints no governance:/changed:
# line at all — this is the only place that prints "verdict=error", and it is the last thing this
# script ever does). --check's own unreadable-file failure exits 2 directly, without this
# function, since --check never prints a verdict= line at all.
error_out() {
  printf '%s\n' "$1" >&2
  echo "verdict=error"
  exit "$2"
}

# parse_section — reads a CLAUDE.md's full text on stdin and sets four globals: gp_state
# (absent|declared|malformed), gp_reason (a fixed token, only when malformed), gp_globs (the
# declared globs, one per line, already lower-cased, each '[' written as the bracket expression
# `[[]` so it matches only itself; an entry that holds a bracket and a backslash is malformed, so no
# stored glob has a backslash before a '[') and gp_count (their number). Never echoes a
# declared line. Fence-aware, depth-aware slice: same idiom as bin/check-harness.sh's
# claude_md_section (its own header explains why: a fenced '#'-prefixed comment line is not a
# heading, and a deeper nested sub-heading doesn't end the slice, only a sibling-or-shallower one
# does), with the title fixed to "Governance paths" and reading stdin instead of a named file, so
# both floor mode (piped the CLAUDE.md the base tree names) and --check mode (piped a file) share
# one parser.
parse_section() {
  local content heading_hit sec fence_status body line trimmed g lower_g n globs rest
  content="$(cat)"
  gp_state="absent"
  gp_reason=""
  gp_globs=""
  gp_count=0

  heading_hit="$(awk '
    $0 ~ "^#+[[:space:]]+Governance paths[[:space:]]*$" { print "found"; exit }
  ' <<<"$content")"
  [ -n "$heading_hit" ] || return 0

  sec="$(awk '
    $0 ~ "^#+[[:space:]]+Governance paths[[:space:]]*$" { inx=1; match($0, /^#+/); d=RLENGTH; next }
    inx && /^```/ { infence = !infence }
    inx && !infence && /^#+[[:space:]]/ {
      match($0, /^#+/)
      if (RLENGTH <= d) exit
    }
    inx { print }
  ' <<<"$content")"

  # Two-pass fence check: pass 1 decides whether the FIRST fence (if any) in the slice was ever
  # closed, without being thrown off by parity from an unrelated later fence line elsewhere in the
  # slice (a naive "count the ``` lines, check even/odd" test would wrongly call a well-formed
  # first block "unterminated" if any trailing prose in the same section happened to contain a
  # stray ``` of its own).
  fence_status="$(awk '
    /^```/ {
      if (opened) { status="OK"; exit }
      opened=1; next
    }
    END {
      if (status == "") { if (opened) status="UNTERMINATED"; else status="NOFENCE" }
      print status
    }
  ' <<<"$sec")"
  case "$fence_status" in
    NOFENCE) gp_state="malformed"; gp_reason="no-fence"; return 0 ;;
    UNTERMINATED) gp_state="malformed"; gp_reason="unterminated-fence"; return 0 ;;
  esac

  # Pass 2: extract only the lines strictly between the first opening fence and its matching
  # close — content after that first block (a second fenced block, trailing prose) is never read.
  body="$(awk '
    /^```/ {
      if (opened) { exit }
      opened=1; next
    }
    opened { print }
  ' <<<"$sec")"

  globs=""
  n=0
  while IFS= read -r line; do
    trimmed="$(printf '%s' "$line" | sed -E 's/^[[:space:]]+//; s/[[:space:]]+$//')"
    [ -n "$trimmed" ] || continue
    case "$trimmed" in
      '#'*) continue ;;
      '!'*) gp_state="malformed"; gp_reason="negation"; return 0 ;;
      /*|./*) gp_state="malformed"; gp_reason="leading-slash"; return 0 ;;
    esac
    # A '[' or ']' is literal only inside a route-parameter group (`[name]`, `[...name]`,
    # `[[name]]`, `[[...name]]`, name = [A-Za-z_][A-Za-z0-9_]*; the same four forms and the same
    # sed as bin/reserve-paths.sh's norm_glob). Strip those groups; any bracket left over would be a
    # character class under case-pattern matching, which no reader of a path list expects, so the
    # whole section is malformed, fail-closed (#595). A sed that cannot run is malformed too, and so
    # is a backslash in an entry that holds a bracket: `\[id]` would leave the strip below only a
    # backslash, and the rewrite of '[' would then turn `\[` into a character class.
    case "$trimmed" in
      *'['*|*']'*)
        case "$trimmed" in
          *'\'*) gp_state="malformed"; gp_reason="bracket"; return 0 ;;
        esac
        rest="$(printf '%s\n' "$trimmed" | sed -E \
          -e 's/\[\[\.\.\.[A-Za-z_][A-Za-z0-9_]*\]\]//g' \
          -e 's/\[\[[A-Za-z_][A-Za-z0-9_]*\]\]//g' \
          -e 's/\[\.\.\.[A-Za-z_][A-Za-z0-9_]*\]//g' \
          -e 's/\[[A-Za-z_][A-Za-z0-9_]*\]//g')" || \
          { gp_state="malformed"; gp_reason="bracket"; return 0; }
        case "$rest" in
          *'['*|*']'*) gp_state="malformed"; gp_reason="bracket"; return 0 ;;
        esac
        ;;
    esac
    lower_g="$(printf '%s' "$trimmed" | tr '[:upper:]' '[:lower:]')"
    # Every surviving '[' opens a route-parameter group: rewrite it as the bracket expression `[[]`,
    # which matches a literal '[' (a ']' outside any bracket expression is already literal).
    case "$lower_g" in
      *'['*)
        lower_g="$(printf '%s' "$lower_g" | sed 's/\[/[[]/g')" || \
          { gp_state="malformed"; gp_reason="bracket"; return 0; }
        ;;
    esac
    globs="${globs}${lower_g}
"
    n=$((n + 1))
  done <<<"$body"

  if [ "$n" -eq 0 ]; then
    gp_state="malformed"
    gp_reason="no-globs"
    return 0
  fi
  gp_state="declared"
  gp_globs="$globs"
  gp_count="$n"
  return 0
}

# is_builtin LP — LP is already lower-cased. The built-in rules (README item 10): any path segment
# equal to .claude, .github, .gitlab, adr, or adrs (matched by wrapping LP in a leading and
# trailing '/' so a segment match can never be fooled by a same-prefix neighbour like
# "adr-notes" or "my.github"), or a final segment equal to claude.md, action.yml, action.yaml, or
# .gitlab-ci.yml. The GitLab paths hold on every host (ADR 0003 decision 7).
is_builtin() {
  local lp="$1"
  case "/$lp/" in
    */.claude/*|*/.github/*|*/.gitlab/*|*/adr/*|*/adrs/*) return 0 ;;
  esac
  case "${lp##*/}" in
    claude.md|action.yml|action.yaml|.gitlab-ci.yml) return 0 ;;
  esac
  return 1
}

# is_declared LP — LP is already lower-cased; reads the global gp_globs (also already lower-cased
# by parse_section). Every glob is tried unquoted as a `case` pattern only — plain fnmatch
# matching, never re-parsed as shell syntax (see this file's header). A glob with no '/' matches
# LP's final segment only, at any depth; a glob with a '/' (including one synthesized below from a
# trailing-slash glob) matches LP's whole path, anchored at the repo root.
is_declared() {
  local lp="$1" g pat
  [ -n "$gp_globs" ] || return 1
  while IFS= read -r g; do
    [ -n "$g" ] || continue
    pat="$g"
    case "$pat" in
      */) pat="${pat%/}/*" ;;
    esac
    case "$pat" in
      */*)
        case "$lp" in
          $pat) return 0 ;;
        esac
        ;;
      *)
        case "${lp##*/}" in
          $pat) return 0 ;;
        esac
        ;;
    esac
  done <<<"$gp_globs"
  return 1
}

# is_hex S — exactly 40 or 64 lowercase hex characters (40 for SHA-1, 64 for SHA-256 — ADVISORY
# default #10 in the approved plan).
is_hex() {
  case "$1" in
    *[!0-9a-f]*) return 1 ;;
  esac
  case "${#1}" in
    40|64) return 0 ;;
    *) return 1 ;;
  esac
}

# tree_entry TREEISH NAME — lists the tree TREEISH (`git cat-file -p`) and sets te_found (yes|no)
# and, for the entry named exactly NAME, te_mode, te_type and te_sha. Returns 1 when the listing
# itself fails. A name git quotes in the listing is matched in its quoted form, so it equals a NAME
# only when NAME is that quoted text. (Twin of bin/reserve-paths.sh's tree_entry: no bin/ script
# sources another, so the two copies are kept identical by hand; bin/integration-base.sh holds a third.)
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
# (run_floor's local, seen here through dynamic scope), or leaves claude_found=no when that tree has
# no entry named exactly CLAUDE.md. Follows a symlink ONE hop, inside the base tree (see this file's
# header); every other shape is an error_out. Twin of bin/reserve-paths.sh's
# read_claude_md_at_base, kept identical by hand; bin/integration-base.sh holds a third copy that
# also records the path it read and turns NUL bytes into a control character.
read_claude_md_at_base() {
  local src_sha target shown reason dir file treeish ty
  claude_found="no"
  claude_content=""
  tree_entry "${base}^{tree}" "CLAUDE.md" || \
    error_out "could not list the tree of $base" 1
  [ "$te_found" = "yes" ] || return 0
  case "$te_mode" in
    100644|100755)
      src_sha="$te_sha"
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
      ;;
    *)
      error_out "CLAUDE.md at $base is neither a file nor a symlink (mode $te_mode)" 1
      ;;
  esac
  claude_content="$(git cat-file blob "$src_sha" 2>/dev/null)" || \
    error_out "could not read CLAUDE.md at $base" 1
  claude_found="yes"
  return 0
}

# run_check FILE — the doctor's validation mode. An unreadable (missing, unreadable, or not a
# regular file) FILE exits 2 with no output at all — everything else exits 0 with exactly one
# line.
run_check() {
  local file="$1"
  [ -f "$file" ] && [ -r "$file" ] || exit 2
  parse_section < "$file"
  case "$gp_state" in
    absent) echo "absent" ;;
    declared) echo "declared $gp_count" ;;
    malformed) echo "malformed $gp_reason" ;;
  esac
  exit 0
}

# classify_list — classifies the NUL-delimited paths on its stdin, for floor mode and --paths
# alike: the callers declare paths_out, total_count and verdict local and this function assigns
# them. A control character in a path exits through error_out from inside the function, which
# runs in the caller's shell, so stdout stays buffered until every path is classified.
classify_list() {
  local gov_paths="" gov_count=0 p lp is_gov
  paths_out=""
  total_count=0
  while IFS= read -r -d '' p; do
    total_count=$((total_count + 1))
    case "$p" in
      *[[:cntrl:]]*) error_out "a changed path contains a control character" 1 ;;
    esac
    lp="$(printf '%s' "$p" | tr '[:upper:]' '[:lower:]')"
    is_gov=false
    is_builtin "$lp" && is_gov=true
    if ! $is_gov && is_declared "$lp"; then
      is_gov=true
    fi
    if $is_gov; then
      paths_out="${paths_out}governance: ${p}
"
      gov_paths="${gov_paths}${p}
"
      gov_count=$((gov_count + 1))
    else
      paths_out="${paths_out}changed: ${p}
"
    fi
  done

  if [ "$gov_count" -eq 0 ]; then
    verdict="none"
  elif [ "$gov_count" -eq 1 ] && [ "$gov_paths" = $'.claude/LESSONS.md\n' ]; then
    verdict="lessons-only"
  else
    verdict="hold"
  fi
}

# run_floor BASE HEAD — the merge floor's own read. See this file's header for the full stdout
# grammar and failure-mode list.
run_floor() {
  local base="$1" head="$2"
  is_hex "$base" && is_hex "$head" || \
    error_out "usage: governance-paths.sh <base-sha> <head-oid> (each exactly 40 or 64 lowercase hex characters)" 2

  local toplevel
  toplevel="$(git rev-parse --show-toplevel 2>&1)" || error_out "not inside a git repository: $toplevel" 1
  cd "$toplevel" 2>/dev/null || error_out "could not cd to the repo toplevel: $toplevel" 1

  git cat-file -e "${base}^{commit}" 2>/dev/null || error_out "base commit not found: $base" 1

  # gp_state/gp_reason/gp_globs/gp_count are globals parse_section sets — initialised here
  # unconditionally (not only inside the `if` below) so is_declared can read $gp_globs under
  # `set -u` even when the base tree has no CLAUDE.md entry at all (acceptance: absent ⇒ built-in
  # rules only, never an error).
  gp_state="absent"
  gp_reason=""
  gp_globs=""
  gp_count=0
  read_claude_md_at_base
  if [ "$claude_found" = "yes" ]; then
    parse_section <<<"$claude_content"
    if [ "$gp_state" = "malformed" ]; then
      error_out "malformed 'Governance paths' section at $base: $gp_reason" 1
    fi
  fi

  local tmp
  tmp="$(mktemp)" || error_out "mktemp failed" 1
  trap 'rm -f "$tmp"' EXIT

  # Comparison point (#680): the single merge base when --all prints exactly one commit (is_hex
  # rejects empty and multi-line output), else $base itself. $base is never reassigned: the
  # CLAUDE.md above was read there.
  local from="$base" mb
  mb="$(git merge-base --all "$base" "$head" 2>/dev/null)" || mb=""
  is_hex "$mb" && from="$mb"

  local diff_err diff_rc
  diff_err="$(git diff --no-renames --name-only -z "$from" "$head" 2>&1 >"$tmp")"
  diff_rc=$?
  [ "$diff_rc" -eq 0 ] || error_out "git diff failed: $diff_err" 1

  local paths_out="" total_count=0 verdict
  classify_list < "$tmp"

  [ "$total_count" -gt 0 ] || error_out "git diff printed no paths" 1

  printf '%s' "$paths_out"
  echo "verdict=$verdict"
  exit 0
}

# run_paths FILE — the tracker's display-only read (bin/tracker-sync.sh): classifies the
# newline-separated paths on stdin against the built-in rules plus the globs FILE declares, with
# floor mode's own classifier and stdout grammar. It runs no git command and writes no file, and
# it never decides a merge. See this file's header for the error table.
run_paths() {
  local file="$1"
  [ -f "$file" ] && [ -r "$file" ] || error_out "governance-paths.sh --paths: unreadable file: $file" 2
  parse_section < "$file"
  if [ "$gp_state" = "malformed" ]; then
    error_out "malformed 'Governance paths' section in $file: $gp_reason" 1
  fi

  local content
  content="$(cat)"
  case "$NL$content$NL" in
    *"$NL$NL"*) error_out "empty or blank path on stdin" 1 ;;
  esac

  local paths_out="" total_count=0 verdict
  classify_list < <(printf '%s\n' "$content" | tr '\n' '\000')
  [ "$total_count" -gt 0 ] || error_out "no paths on stdin" 1

  printf '%s' "$paths_out"
  echo "verdict=$verdict"
  exit 0
}

if [ "${1:-}" = "--check" ]; then
  [ "$#" -eq 2 ] || { echo "usage: governance-paths.sh --check <file>" >&2; exit 2; }
  run_check "$2"
fi

if [ "${1:-}" = "--paths" ]; then
  [ "$#" -eq 2 ] || error_out "usage: governance-paths.sh --paths <file>" 2
  run_paths "$2"
fi

[ "$#" -eq 2 ] || error_out "usage: governance-paths.sh <base-sha> <head-oid>" 2
run_floor "$1" "$2"
