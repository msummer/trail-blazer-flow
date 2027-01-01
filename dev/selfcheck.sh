#!/usr/bin/env bash
#
# selfcheck.sh — mechanical verification gate for the trail-blazer-flow harness itself
# (this repo, not a repo that consumes the plugin).
#
# Usage: dev/selfcheck.sh [root]
#   root defaults to the directory above this script, so `bash dev/selfcheck.sh` from
#   anywhere works, and a `root` argument lets you point it at a perturbed temp copy for
#   negative testing without touching this checkout.
#
# The gate prints what it checks, grouped by concern — run it. The assertion total is the
# summary footer's pass + fail; no count is hand-maintained here.
#
# Read-only: writes no files, mutates nothing (no chmod, no auto-fix), apart from the run's line in
# the local suite log (dev/local/run-log.sh), and makes no network calls. Prints one PASS/FAIL line
# per assertion and a `== summary: N pass, M fail ==` footer; exits 0 iff nothing failed.
set -uo pipefail

root="${1:-$(cd "$(dirname "$0")/.." && pwd)}"
# The local suite log (#826): sourced from this script's own folder, not from root, and before the cd.
. "$(dirname "$0")/local/run-log.sh"
runlog_start "$@"
cd "$root" 2>/dev/null || { echo "  FAIL  cannot cd to root: $root"; exit 1; }

if ! command -v jq >/dev/null 2>&1; then
  echo "  FAIL  jq not installed — required for the JSON-manifest and skill-frontmatter checks"
  exit 1
fi

pass=0; fail=0
ok()  { echo "  PASS  $1"; pass=$((pass+1)); }
bad() { echo "  FAIL  $1"; fail=$((fail+1)); runlog_fail "${1%% *}"; }

# frontmatter_text FILE — prints lines 1..(second '^---$' line), inclusive.
frontmatter_text() {
  awk '
    $0 == "---" {
      c++
      print
      if (c == 2) exit
      next
    }
    { print }
  ' "$1"
}

# fence_lines FILE — prints the 1-indexed line numbers of the two '^```$' lines (one per
# line of output; empty output for a missing marker).
fence_lines() {
  grep -n '^```$' "$1" | cut -d: -f1
}

# _lines STR — prints STR followed by a newline, or nothing for an empty STR — so an empty set
# feeds `comm`/`sort` as zero lines rather than one blank line.
_lines() { [ -n "$1" ] && printf '%s\n' "$1" || true; }

# _sh_names DIR — the base name of each *.sh in DIR, one per line; nothing for an empty or missing
# folder.
_sh_names() {
  local f
  for f in "$1"/*.sh; do
    [ -e "$f" ] && printf '%s\n' "${f##*/}"
  done
  return 0
}

echo "== trail-blazer-flow selfcheck: $root =="

# ============================================================================
echo
echo "-- Group 1: shell syntax, portability, and error handling --"

# 1.1 — bash -n on every bin/*.sh, every dev/*.sh, and every hooks/*.sh.
bad_files=""
for s in "$root"/bin/*.sh "$root"/dev/*.sh "$root"/hooks/*.sh; do
  [ -f "$s" ] || continue
  err="$(bash -n "$s" 2>&1 >/dev/null)" || bad_files="$bad_files $s: $err;"
done
if [ -z "$bad_files" ]; then
  ok "1.1 bash -n passes on all bin/*.sh, dev/*.sh, and hooks/*.sh"
else
  bad "1.1 bash -n failed —$bad_files"
fi

# 1.2 — every bin/*.sh, dev/*.sh, and hooks/*.sh line 1 is exactly '#!/usr/bin/env bash' and has
# a 'set -' line.
bad_files=""
for s in "$root"/bin/*.sh "$root"/dev/*.sh "$root"/hooks/*.sh; do
  [ -f "$s" ] || continue
  first="$(head -n1 "$s")"
  if [ "$first" != "#!/usr/bin/env bash" ]; then
    bad_files="$bad_files $s(shebang: '$first')"
    continue
  fi
  grep -q '^set -' "$s" || bad_files="$bad_files $s(no 'set -' line)"
done
if [ -z "$bad_files" ]; then
  ok "1.2 every bin/*.sh, dev/*.sh, and hooks/*.sh starts with '#!/usr/bin/env bash' and has a 'set -' line"
else
  bad "1.2 shebang/set- check failed —$bad_files"
fi

# 1.4 — no GNU-only shell constructs in bin/*.sh or hooks/*.sh: grep -P/--perl-regexp, sed
# -i/--in-place without a suffix (sed -i.bak stays legal), readlink -f/--canonicalize,
# mapfile/readarray, declare/typeset/local -A. Full-line comments are stripped before matching;
# the pattern then matches anywhere else in the line, including inside quotes/heredocs — a
# comment is the only safe place to name these constructs in bin/*.sh or hooks/*.sh. dev/*.sh
# follows the same rule by convention (CLAUDE.md), not mechanically — dev/ is exempt so this gate
# never has to self-scan its own vocabulary of forbidden words.
genopt='([[:space:]]+--?[A-Za-z][A-Za-z-]*)*'
forbidden_pat="(grep${genopt}[[:space:]]+(-[A-Za-z]*P|--perl-regexp)([[:space:]]|\$)|sed${genopt}[[:space:]]+(-[A-Za-z]*i|--in-place)([[:space:]]|\$)|readlink${genopt}[[:space:]]+(-[A-Za-z]*f|--canonicalize)([[:space:]]|\$)|(declare|typeset|local)${genopt}[[:space:]]+(-[A-Za-z]*A)([[:space:]]|\$)|mapfile([[:space:]]|\$)|readarray([[:space:]]|\$))"
bad_list=""
for s in "$root"/bin/*.sh "$root"/hooks/*.sh; do
  [ -f "$s" ] || continue
  hits="$(grep -vnE '^[[:space:]]*#' "$s" | grep -E "$forbidden_pat")"
  [ -z "$hits" ] || bad_list="$bad_list $s: $(printf '%s' "$hits" | tr '\n' ' ');"
done
if [ -z "$bad_list" ]; then
  ok "1.4 no GNU-only constructs (grep -P, sed -i without suffix, readlink -f, mapfile/readarray, declare -A) in bin/*.sh or hooks/*.sh"
else
  bad "1.4 GNU-only construct(s) found —$bad_list"
fi

# 1.6 — no 'eval' in hooks/*.sh: the guard hook must never eval anything derived from an
# untrusted Bash command string. Same comment-stripping idiom as 1.4/1.5. Exempts exactly one line
# shape, ^PREFIX_WORDS="[^"$`]*"$ — hooks/agent-boundary.sh's, hooks/push-guard.sh's, and
# hooks/claude-dir-guard.sh's PREFIX_WORDS vocabulary constant, which also contains
# the word "eval" as data: this line is never executed, only read as data — passed to awk via
# `-v prefix_words=…` or matched in a `case " $PREFIX_WORDS " in` pattern — and the
# agent-boundary/push-guard copies are pinned byte-identical by assertion 4.40(c) below. The
# exempt shape is deliberately narrow: leaving `$` and a backtick out of the character class means
# a command substitution (`PREFIX_WORDS="$(eval x)"`) is not exempt, and the trailing `$` anchor
# means a same-line tail after the closing quote (`PREFIX_WORDS="a"; eval "$x"`) is not exempt
# either — both still fail this assertion. Every other non-comment line in hooks/*.sh is still
# scanned exactly as before.
bad_list=""
for s in "$root"/hooks/*.sh; do
  [ -f "$s" ] || continue
  hits="$(grep -vnE '^[[:space:]]*#' "$s" | grep -vE '^[0-9]+:PREFIX_WORDS="[^"$`]*"$' | grep -E '(^|[^A-Za-z0-9_])eval([^A-Za-z0-9_]|$)')"
  [ -z "$hits" ] || bad_list="$bad_list $s: $(printf '%s' "$hits" | tr '\n' ' ');"
done
if [ -z "$bad_list" ]; then
  ok "1.6 no 'eval' in hooks/*.sh (except the PREFIX_WORDS vocabulary line)"
else
  bad "1.6 'eval' found in hooks/*.sh —$bad_list"
fi

# 1.7 — no writer piped into grep's quiet/count/exact-line mode (any flag cluster containing a
# 'q', or --quiet) anywhere in bin/*.sh, dev/*.sh, or hooks/*.sh (#255): every script in these
# three directories runs `set -uo pipefail` (1.2), under which grep's quiet mode — it exits as
# soon as it finds its first match — can send its upstream writer SIGPIPE, and pipefail then
# reports the pipeline as FAILED even though the grep genuinely matched, inverting whatever
# ||/&&/if/elif/! verdict was built on that exit status (proven live: dev/selfcheck-tests.sh's own
# run_case, CI run 34268473009 — a broken-pipe diagnostic from the writer, immediately before a
# spurious FAIL). The fix swept by this PR is a here-string for a variable-fed site, or a
# capture-then-test for a command-fed one — neither has a writer process, so neither can be
# SIGPIPE'd. Full-line comments are stripped first (1.4's idiom), so documenting the banned shape
# in a comment, on its own line, is exempt. Unlike 1.4, this DOES scan dev/*.sh (that is where the
# proven flake lives), so this assertion self-scans: the pattern below and both message strings
# below were written to contain no live pipe-character-then-grep-then-q-flag sequence on any
# non-comment line of this very file — confirmed by running this assertion against a clean tree.
# Known limitation: this pattern catches only the piped-into-grep's-quiet-mode shape — it does not
# catch a different early-exit reader (`awk ... exit`, `| head -N`) that could exhibit the
# identical SIGPIPE-under-pipefail failure mode; #255's own PR body inventories this repo's
# `| head -N` sites and found them all inert (assignment-only, status never read).
forbidden_pipeq_pat='\|[[:space:]]*grep([[:space:]]+-[A-Za-z]+)*[[:space:]]+(-[A-Za-z]*q[A-Za-z]*|--quiet)([[:space:]]|$)'
bad_list=""
for s in "$root"/bin/*.sh "$root"/dev/*.sh "$root"/hooks/*.sh; do
  [ -f "$s" ] || continue
  hits="$(grep -vnE '^[[:space:]]*#' "$s" | grep -E "$forbidden_pipeq_pat")"
  [ -z "$hits" ] || bad_list="$bad_list $s: $(printf '%s' "$hits" | tr '\n' ' ');"
done
if [ -z "$bad_list" ]; then
  ok "1.7 no writer piped into grep's quiet mode (a -q/-c/-x flag cluster containing 'q', or --quiet) in bin/*.sh, dev/*.sh, or hooks/*.sh (#255)"
else
  bad "1.7 pipeline(s) writing into grep's quiet mode found —$bad_list"
fi

# 1.5 — no unguarded 'git branch -d/-D/--delete' in bin/*.sh: a bare delete aborts the whole
# script the moment git refuses (e.g. a stale worktree still holds the branch) under
# 'set -euo pipefail' — see cleanup-after-merge.sh's history. A delete is safe only when its
# line is an if/elif/while/until condition (so a failing command substitution doesn't trip
# set -e) or carries a '||' fallback. Known limitation: a delete invocation split across
# continuation lines is out of reach here — keep it on one line. Scans bin/*.sh only, not
# dev/*.sh, for the same reason as 1.4 — dev/selfcheck-tests.sh's own perturbation functions
# must be free to contain the unguarded form (that's the point of the 1.5 test case) without
# self-flagging.
del_pat='git[[:space:]]+branch[[:space:]]+(-[A-Za-z]*[dD][A-Za-z]*|--delete)([[:space:]]|$)'
guard_pat='(^[0-9]+:[[:space:]]*((el)?if|while|until)[[:space:]]|\|\|)'
bad_list=""
for s in "$root"/bin/*.sh; do
  [ -f "$s" ] || continue
  hits="$(grep -vnE '^[[:space:]]*#' "$s" | grep -E "$del_pat" | grep -vE "$guard_pat")"
  [ -z "$hits" ] || bad_list="$bad_list $s: $(printf '%s' "$hits" | tr '\n' ' ');"
done
if [ -z "$bad_list" ]; then
  ok "1.5 no unguarded 'git branch -d/-D/--delete' in bin/*.sh"
else
  bad "1.5 unguarded 'git branch' delete found —$bad_list"
fi

# 1.8 (#362) — every label description bin/setup-labels.sh passes to `gh label create/edit` is at
# most 100 characters: GitHub's API rejects a longer one with HTTP 422 ("description is too long
# (maximum is 100 characters)"), and under that script's `set -euo pipefail` the failed
# `gh label create` — the last command in create_or_update — aborts the whole run at that label,
# so later labels are never created and the consumer doctor then FAILs on the missing label
# (measured live on this repo, 2026-09-23: #346's 109-character triaged-held description; the
# other ten labels were 40–90 characters). A numeric threshold over a machine-parsed artifact —
# the third quoted field of every `create_or_update "…" "…" "…"` line, extracted with the same sed
# idiom 4.6/4.48/4.49/4.50 use for the first field; an empty extraction FAILs loudly (structure
# changed) rather than passing vacuously. awk's length() counts bytes on some awks and characters
# on others; every description here is ASCII, so the two agree. Proves only the length bound —
# nothing about a description's wording, and nothing about a description passed by any other
# route than these lines.
label_desc_lines_18="$(sed -nE 's/^create_or_update "([^"]+)" +"[^"]*" +"(.*)"$/\1\t\2/p' "$root/bin/setup-labels.sh")"
if [ -z "$label_desc_lines_18" ]; then
  bad "1.8 bin/setup-labels.sh's create_or_update \"…\" \"…\" \"…\" lines didn't match (structure changed) — extraction failed"
else
  too_long_18="$(printf '%s\n' "$label_desc_lines_18" | awk -F'\t' 'length($2) > 100 { printf " %s(%d)", $1, length($2) }')"
  if [ -z "$too_long_18" ]; then
    ok "1.8 every label description in bin/setup-labels.sh is at most 100 characters (GitHub's API limit)"
  else
    bad "1.8 label description(s) in bin/setup-labels.sh exceed GitHub's 100-character limit — gh label create/edit returns HTTP 422 and setup-labels.sh aborts there:$too_long_18"
  fi
fi

# 1.9 — no unguarded write at command position in bin/*.sh (#355): a bare 'gh issue
# comment|edit|close', or (#692) a bare 'forge.sh issue comment|close|label-add|label-remove' (the
# forge layer's own spelling of the same writes, reached as "$FORGE" or by path). A bare write
# aborts the whole script the moment the forge CLI fails (rate limit, auth, or network) under
# 'set -euo pipefail' — see cleanup-after-merge.sh's own #355 history. Anchored on the line's
# FIRST command word — unlike 1.5's del_pat, which matches anywhere on the line: bin/harness-
# stop.sh's `printf '  gh issue edit <n> --add-label %s\n' ...` line and its jq expression
# containing `"\nclear=gh issue edit "` both name the literal string "gh issue edit" at
# NON-command position (a printf format argument and a jq string literal) and must NOT be
# flagged — a looser "line contains" pattern would falsely flag both. Full-line comments are
# stripped first (1.4/1.5's idiom); a write is safe when it's wrapped by a guard
# (cleanup-after-merge.sh's own try_write helper puts 'if'/'&&' at the start of the line instead
# of the write's own first word) or carries a '||' fallback on the same line. The pattern's own '!?' also flags a
# '! gh issue ...' line, even though 'set -e' ignores a '!'-negated command's exit status —
# deliberate, conservative over-flagging rather than a blind spot. Known limitations, both from
# the same first-word anchor: a second write '&&'-chained later on the SAME physical line as a
# first, already-guarded write, and a bare write on a continuation line whose first word is '&&'
# — keep one write per line, and keep every write behind its own guard on its own line. Every
# live write in bin/cleanup-after-merge.sh instead has a dev/cleanup-tests.sh write-failure
# fixture that expects its WARN, so a write that loses its try_write guard in either shape fails
# that fixture; the 371-* records in dev/mutants/cleanup-tests.json prove it for both shapes on
# the close arm and for the reopened arm's and the no-plan-present follow-up branch's writes. A
# NEW write site needs its own fixture (CLAUDE.md's Verification section).
write_pat='^[0-9]+:[[:space:]]*!?[[:space:]]*(gh[[:space:]]+issue[[:space:]]+(comment|edit|close)|"?[^[:space:]"]*(\$FORGE|forge\.sh)"?[[:space:]]+issue[[:space:]]+(comment|close|label-add|label-remove))([[:space:]]|$)'
bad_list=""
for s in "$root"/bin/*.sh; do
  [ -f "$s" ] || continue
  hits="$(grep -vnE '^[[:space:]]*#' "$s" | grep -E "$write_pat" | grep -vE '\|\|')"
  [ -z "$hits" ] || bad_list="$bad_list $s: $(printf '%s' "$hits" | tr '\n' ' ');"
done
if [ -z "$bad_list" ]; then
  ok "1.9 no unguarded 'gh issue comment|edit|close' or 'forge.sh issue comment|close|label-add|label-remove' at command position in bin/*.sh (#355)"
else
  bad "1.9 unguarded 'gh issue comment|edit|close' or 'forge.sh issue comment|close|label-add|label-remove' found —$bad_list"
fi

# 1.10 (#669) — a bin/*.sh or hooks/*.sh script holding a bracket range ([a-z], [!0-9]) or a POSIX
# class ([[:space:]]) must put a line that is exactly `export LC_ALL=C` ahead of the first such
# line. Under macOS /bin/bash 3.2 in a collating locale (en_US.UTF-8) a bracket range follows the
# locale's collation order, so [a-z] admits "A" or an accented letter and a class covers Unicode
# characters; ubuntu's bash 5 (globasciiranges on) and its C.UTF-8 codepoint collation hide that on
# every pull request, and the one job that shows it runs only nightly. The two artifacts compared
# are both read mechanically from the same script: its export line and its range/class lines
# (script to script, the same lint family as 1.4 and 1.7). A script that must not run under C
# (bin/codex-scheduled-run.sh launches `codex exec` with its inherited environment) spells its
# ranges as explicit character lists instead and so has no hit. Hits are non-comment lines (1.4's
# idiom) matching a bracket whose body, up to the first quote or closing bracket, holds an x-y
# range, or a [:class:]; every grep runs under LC_ALL=C. Known limits: only the export's FIRST
# line number is compared, so an indented export inside a function is not detected as the guard,
# and a function defined above the export but called later is not seen; the range heuristic
# over-flags `${a[i-1]}` and an unquoted `[ x-y ]` test, and the remedy for an over-flag is the
# export itself.
range_pat='\[[!^]?[^]"]*[A-Za-z0-9]-[A-Za-z0-9]|\[:(alnum|alpha|blank|cntrl|digit|graph|lower|print|punct|space|upper|xdigit):\]'
bad_list=""
for s in "$root"/bin/*.sh "$root"/hooks/*.sh; do
  [ -f "$s" ] || continue
  hits="$(LC_ALL=C grep -vnE '^[[:space:]]*#' "$s" | LC_ALL=C grep -E ":.*($range_pat)")"
  [ -n "$hits" ] || continue
  first_hit="${hits%%:*}"
  exp="$(LC_ALL=C grep -nx 'export LC_ALL=C' "$s")"
  exp="${exp%%:*}"
  if [ -z "$exp" ]; then
    bad_list="$bad_list $s: first range/class at line $first_hit, no 'export LC_ALL=C' line;"
  elif [ "$first_hit" -lt "$exp" ]; then
    bad_list="$bad_list $s: first range/class at line $first_hit comes before 'export LC_ALL=C' at line $exp;"
  fi
done
if [ -z "$bad_list" ]; then
  ok "1.10 every bin/*.sh or hooks/*.sh with a bracket range or POSIX class exports LC_ALL=C before its first one (#669)"
else
  bad "1.10 bracket range/class before (or without) a top-level 'export LC_ALL=C' —$bad_list"
fi

# 1.11 (#695, ADR 0003 decision 1) — no gh or glab command in any regular file under bin/, hooks/,
# agents/ or skills/, except the forge backends (bin/forge-*.sh). One awk pass reads each file by
# its extension and reports file:line for every hit.
# Command word W: gh or glab, optionally path-prefixed, followed by whitespace or the end of the
# line.
# Shell code (any file that is not .md or .json): each line is first reduced to its code — a quoted
# string becomes one placeholder, a $( ) or backtick substitution inside double quotes stays code, a
# backslash takes the next character out of play (not inside single quotes), and an unquoted # at
# the line start or after whitespace ends the line. A hit is W at the line start, after ; | & { ! )
# or a backtick, or after a ( that follows no word character; or W after whitespace and followed by
# a listed subcommand, an option, a variable or a quoted argument.
# JSON (.json): only the first "command" value on a line, its \" unescaped, read as shell code.
# Markdown (.md): a line inside a three-backtick fence (indented or not) is shell code. Outside a
# fence only two shapes are hits: a backtick directly followed by W; and a backtick, then text with
# no backtick, then &&, ||, ;, | or $(, then W. The second shape does not pair backticks, so it also
# reaches the text after a closed span.
# Exemptions: the (file, span text) pairs in the table below, each allowed once and only outside a
# fence. A missing one is not a failure.
# Not caught: a call through a variable or a quoted command word; a command held in a string
# (bash -c, eval); a call after a keyword or wrapper word whose next word is an unlisted bare
# subcommand, or is on the next line; gh directly followed by punctuation (gh; or gh)); in a code
# span, a non-leading gh with none of those separators before it, or a gh that starts the span's
# second line; Markdown with no backtick formatting (prose, indented code, ~~~ fences); text whose
# quoting spans lines, because quote state is per line; a symlink; and anything outside the four
# directories.
gh_hits="$(LC_ALL=C find bin hooks agents skills -type f ! -path 'bin/forge-*.sh' -exec awk '
  BEGIN {
    word = "([^ \t`]*/)?(gh|glab)"
    end = "([ \t]|$)"
    subs = "alias api auth browse ci config gist issue label milestone mr org pr project release repo ruleset run search secret status variable workflow"
    gsub(/ /, "|", subs)
    at_start = "(^|[;|&{!)`]|(^|[^A-Za-z0-9_])[(])[ \t]*" word end
    elsewhere = "[ \t]" word "[ \t]+((" subs ")([^A-Za-z0-9_-]|$)|-|[$]|\")"
    span = "^" word end
    chained = "`[^`]*(&&|[|]|;|[$][(])[ \t]*" word end
    exempt["agents/planner.md:gh --version"] = 1
    exempt["agents/implementer.md:gh --version"] = 1
    exempt["agents/verifier.md:gh --version"] = 1
    exempt["skills/issue-cycle/SKILL.md:gh pr merge <n> --squash --match-head-commit <head OID>"] = 1
    exempt["skills/project-kickoff/references/dependencies.md:gh issue edit <n> --add-blocked-by <m>"] = 1
  }
  function code_of(line,    out, i, n, c, top, sp, st, depth) {
    n = length(line)
    for (i = 1; i <= n; i++) {
      c = substr(line, i, 1)
      top = sp ? st[sp] : "c"
      if (top == "s") { if (c == "\047") sp--; continue }
      if (c == "\\") { i++; if (top != "d") out = out "_"; continue }
      if (top == "d") {
        if (c == "\"") sp--
        else if (c == "`") { st[++sp] = "b"; out = out "`" }
        else if (c == "$" && substr(line, i + 1, 1) == "(") { st[++sp] = "p"; depth[sp] = 0; out = out "$("; i++ }
        continue
      }
      if (c == "#" && (i == 1 || substr(line, i - 1, 1) ~ /[ \t]/)) break
      if (c == "\"" || c == "\047") { st[++sp] = (c == "\"") ? "d" : "s"; out = out "\""; continue }
      if (top == "b" && c == "`") { sp--; out = out "\""; continue }
      if (top == "p" && c == "(") depth[sp]++
      if (top == "p" && c == ")") {
        if (depth[sp] == 0) { sp--; out = out "\""; continue }
        depth[sp]--
      }
      out = out c
    }
    return out
  }
  function shell_hit(line,    code) {
    if (line ~ /^[ \t]*#/) return 0
    code = code_of(line)
    return code ~ at_start || code ~ elsewhere
  }
  function span_hit(line,    rest, i, j, key, hit) {
    hit = line ~ chained
    rest = line
    while ((i = index(rest, "`")) > 0) {
      rest = substr(rest, i + 1)
      if (rest ~ span) {
        j = index(rest, "`")
        key = FILENAME ":" (j ? substr(rest, 1, j - 1) : rest)
        if ((key in exempt) && !(key in used)) used[key] = 1
        else hit = 1
      }
    }
    return hit
  }
  FNR == 1 {
    fence = 0
    mode = FILENAME ~ /[.]md$/ ? "md" : (FILENAME ~ /[.]json$/ ? "json" : "shell")
  }
  mode == "md" && /^[ \t]*```/ { fence = !fence; next }
  !/(^|[^A-Za-z0-9_])(gh|glab)([^A-Za-z0-9_]|$)/ { next }
  mode == "json" {
    if (match($0, /"command"[ \t]*:[ \t]*"/)) {
      value = substr($0, RSTART + RLENGTH)
      if (match(value, /^([^"\\]|\\.)*/)) value = substr(value, 1, RLENGTH)
      gsub(/\\"/, "\"", value)
      if (shell_hit(value)) print FILENAME ":" FNR
    }
    next
  }
  (mode == "md" && !fence) ? span_hit($0) : shell_hit($0) { print FILENAME ":" FNR }
' {} +)"
gh_rc=$?
if [ "$gh_rc" -ne 0 ]; then
  bad "1.11 the gh/glab scan did not run to completion (find or awk exited $gh_rc)"
elif [ -z "$gh_hits" ]; then
  ok "1.11 no gh or glab command in bin/, hooks/, agents/ or skills/ outside bin/forge-*.sh and the exempt spans (#695)"
else
  bad "1.11 gh or glab command outside bin/forge-*.sh — add a forge.sh verb instead: $(printf '%s' "$gh_hits" | tr '\n' ' ')"
fi

# ============================================================================
echo
echo "-- Group 2: JSON manifests --"

plugin_json="$root/.claude-plugin/plugin.json"
marketplace_json="$root/.claude-plugin/marketplace.json"
settings_json="$root/templates/repo-settings.json"
hooks_json="$root/hooks/hooks.json"

# 2.1 — all four JSON files parse.
bad_files=""
for f in "$plugin_json" "$marketplace_json" "$settings_json" "$hooks_json"; do
  jq -e . "$f" >/dev/null 2>&1 || bad_files="$bad_files $f"
done
if [ -z "$bad_files" ]; then
  ok "2.1 plugin.json, marketplace.json, templates/repo-settings.json, and hooks/hooks.json all parse as JSON"
else
  bad "2.1 invalid/unreadable JSON:$bad_files"
fi

# 2.2 — plugin.json .version matches semver X.Y.Z.
version="$(jq -r '.version // empty' "$plugin_json" 2>/dev/null)"
if grep -qE '^[0-9]+\.[0-9]+\.[0-9]+$' <<<"$version"; then
  ok "2.2 plugin.json .version ('$version') matches ^[0-9]+\\.[0-9]+\\.[0-9]+\$"
else
  bad "2.2 plugin.json .version ('$version') does not match ^[0-9]+\\.[0-9]+\\.[0-9]+\$"
fi

# 2.3 — marketplace.json .plugins[0].name equals plugin.json .name.
mname="$(jq -r '.plugins[0].name // empty' "$marketplace_json" 2>/dev/null)"
pname="$(jq -r '.name // empty' "$plugin_json" 2>/dev/null)"
if [ -n "$pname" ] && [ "$mname" = "$pname" ]; then
  ok "2.3 marketplace.json .plugins[0].name ('$mname') matches plugin.json .name"
else
  bad "2.3 marketplace.json .plugins[0].name ('$mname') != plugin.json .name ('$pname')"
fi

# 2.4 — bijection: bin/*.sh basenames, minus the forge backends (bin/forge-*.sh, which the layer's
# dispatcher bin/forge.sh runs from its own directory and which are never granted), <-> the script
# names in templates/repo-settings.json allow entries of either form: a blanket
# 'Bash(<name>.sh:*)' or a per-verb 'Bash(<name>.sh <verb words>:*)'. Report both directions
# separately, plus a third clause: a script that has per-verb entries must not also have a blanket
# entry, which would grant every verb including any later write verb.
allow_entries_24="$(jq -r '.permissions.allow[]? // empty' "$settings_json" 2>/dev/null \
  | grep -oE '^Bash\([A-Za-z0-9._-]+\.sh(:| [a-z][a-z -]*:)')"
allow_list="$(printf '%s\n' "$allow_entries_24" \
  | sed -E 's/^Bash\(([A-Za-z0-9._-]+\.sh).*/\1/' \
  | sort -u)"
allow_blanket_24="$(printf '%s\n' "$allow_entries_24" \
  | grep -E ':$' | grep -vE '^Bash\([A-Za-z0-9._-]+\.sh [a-z]' \
  | sed -E 's/^Bash\(([A-Za-z0-9._-]+\.sh).*/\1/' \
  | sort -u || true)"
allow_verbs_24="$(printf '%s\n' "$allow_entries_24" \
  | grep -E '^Bash\([A-Za-z0-9._-]+\.sh [a-z]' \
  | sed -E 's/^Bash\(([A-Za-z0-9._-]+\.sh).*/\1/' \
  | sort -u || true)"
bin_list="$(_sh_names "$root/bin" | sed '/^forge-.*\.sh$/d' | sort -u)"
scripts_without_grant="$(comm -13 <(_lines "$allow_list") <(_lines "$bin_list"))"
grants_without_script="$(comm -23 <(_lines "$allow_list") <(_lines "$bin_list"))"
blanket_with_verbs_24="$(comm -12 <(_lines "$allow_blanket_24") <(_lines "$allow_verbs_24"))"
if [ -z "$scripts_without_grant" ] && [ -z "$grants_without_script" ] && [ -z "$blanket_with_verbs_24" ]; then
  ok "2.4 bin/*.sh (minus bin/forge-*.sh backends) <-> templates/repo-settings.json allow-list bijection holds, and no script has both per-verb and blanket entries"
else
  msg="2.4 bijection broken:"
  [ -n "$scripts_without_grant" ] && msg="$msg bin/ script(s) with no allow entry: $(printf '%s' "$scripts_without_grant" | tr '\n' ' ');"
  [ -n "$grants_without_script" ] && msg="$msg allow entry(ies) with no bin/ script: $(printf '%s' "$grants_without_script" | tr '\n' ' ');"
  [ -n "$blanket_with_verbs_24" ] && msg="$msg script(s) with both a blanket and per-verb entries: $(printf '%s' "$blanket_with_verbs_24" | tr '\n' ' ');"
  bad "$msg"
fi

# 2.5 — permission mirror, allow side, re-pointed at the guard hook (#150 deleted the nine
# `Bash(git -C * <sub> *)` allow entries; hooks/git-c-guard.sh covers those forms instead). Three
# clauses, folded into one assertion so the count stays unchanged:
#   (a) the hook's subcommand list extracts with an anchored sed -nE, same idiom as 4.13's
#       STAGES= extraction — an empty extraction FAILs loudly ("structure changed"), never a
#       vacuous pass;
#   (b) every extracted subcommand has a bare `Bash(git <sub>` allow entry in the template — the
#       mechanical pin that no bare-form rule was removed while the hook still lists it
#       (sequential mode depends on the bare forms existing independently; `reset` legitimately
#       matches `Bash(git reset --soft:*)`);
#   (c) the template's allow array contains NO entry beginning `Bash(git -C ` — the
#       wildcard-warning regression pin (deleting the nine allows is the whole point of #150; if
#       one comes back, clause (a)/(b) alone would stay vacuously green because the hook's own
#       list is the only source they compare against).
allow_raw="$(jq -r '.permissions.allow[]? // empty' "$settings_json" 2>/dev/null)"
hook_subs="$(sed -nE 's/^GIT_C_SUBCOMMANDS="([^"]*)"$/\1/p' "$root/hooks/git-c-guard.sh" | tr ' ' '\n' | grep -v '^$' | sort -u)"
c_allow_present="$(printf '%s\n' "$allow_raw" | grep -c '^Bash(git -C ')"
if [ -z "$hook_subs" ]; then
  bad "2.5 permission mirror (allow): hooks/git-c-guard.sh's GIT_C_SUBCOMMANDS= line didn't match (structure changed) — extraction failed"
else
  missing_bare=""
  for sub in $hook_subs; do
    grep -qF -- "Bash(git $sub" <<<"$allow_raw" || missing_bare="$missing_bare $sub"
  done
  if [ -n "$missing_bare" ] || [ "$c_allow_present" -ne 0 ]; then
    msg="2.5 permission mirror (allow) broken:"
    [ -n "$missing_bare" ] && msg="$msg hook subcommand(s) with no bare-form counterpart:$missing_bare;"
    [ "$c_allow_present" -ne 0 ] && msg="$msg $c_allow_present legacy 'Bash(git -C ...)' allow entry(ies) present — these trip Claude Code's startup wildcard warning and are superseded by the guard hook;"
    bad "$msg"
  else
    ok "2.5 permission mirror (allow): every hook subcommand has a bare-form counterpart, and no legacy -C allow entry remains"
  fi
fi

# 2.6 — permission mirror, deny side: every bare git deny has a `-C` mirror, and vice versa.
# An unmirrored deny is a real bypass (deny rules are prefix-matched the same way as allows, so
# `git -C <worktree> push --force` would slip past a guard that stops the bare form). The bare
# extraction pattern excludes `-C` entries automatically — they don't end in `:*)` — and the `*`
# must be escaped (`:\*)`), or a BRE reads `:*` as "zero or more colons".
deny_raw="$(jq -r '.permissions.deny[]? // empty' "$settings_json" 2>/dev/null)"
bare_deny_phrases="$(printf '%s\n' "$deny_raw" | sed -n 's/^Bash(git \(.*\):\*)$/\1/p' | sort -u)"
c_deny_phrases="$(printf '%s\n' "$deny_raw" | sed -n 's/^Bash(git -C \* \(.*\)\*)$/\1/p' | sort -u)"
bare_without_mirror="$(comm -23 <(_lines "$bare_deny_phrases") <(_lines "$c_deny_phrases"))"
mirror_without_bare="$(comm -13 <(_lines "$bare_deny_phrases") <(_lines "$c_deny_phrases"))"
if [ -z "$bare_without_mirror" ] && [ -z "$mirror_without_bare" ]; then
  ok "2.6 permission mirror (deny): every bare git deny has a -C mirror and vice versa"
else
  msg="2.6 permission mirror (deny) broken:"
  [ -n "$bare_without_mirror" ] && msg="$msg bare git deny(ies) with no -C mirror: $(printf '%s' "$bare_without_mirror" | tr '\n' ' ');"
  [ -n "$mirror_without_bare" ] && msg="$msg -C deny mirror(s) with no bare counterpart: $(printf '%s' "$mirror_without_bare" | tr '\n' ' ');"
  bad "$msg"
fi

# 2.7 (reworked #235; matcher table added #327) — hooks/hooks.json structure ↔ filesystem, both
# directions. Parses (2.1 already checked); .hooks.PreToolUse is a non-empty array. Four clauses,
# folded into one assertion so the count stays unchanged:
#   (a) each type=="command" handler's own .matcher (read from the .hooks.PreToolUse[] element
#       that contains it) equals what a basename-keyed expected-matcher table says that script
#       should carry — git-c-guard.sh/agent-boundary.sh/push-guard.sh -> "Bash",
#       claude-dir-guard.sh (#327; widened to "Bash|Edit|Write|apply_patch" #407) and
#       planner-guard.sh (#407) -> "Bash|Edit|Write|apply_patch" (the exact matcher claude-dir-
#       guard.sh's own live-probe record measured for Edit/Write, M5, since widened by the #407
#       apply_patch/Bash-shim amendment; planner-guard.sh's own matcher is the same string by
#       construction, so it needs the same tool coverage its own policy classifies) — with an
#       unregistered basename FAILing loudly ("add its expected matcher to this table") rather than
#       silently passing or defaulting to "Bash";
#   (b) every type=="command" handler's .command, with ${CLAUDE_PLUGIN_ROOT} textually replaced by
#       $root and the surrounding 'bash "' / '"' stripped, names a file that exists;
#   (c) each handler's "if" (jq's `.["if"]`, since `if` is a jq keyword; an absent/empty value
#       normalises to the sentinel "-none-") equals what a basename-keyed expectation table says
#       that script should carry — git-c-guard.sh -> "Bash(git -C *)" (#155); agent-boundary.sh,
#       push-guard.sh (#260), claude-dir-guard.sh (#327), and planner-guard.sh (#407) -> "-none-"
#       (the `if` field is permission-rule syntax over tool input only and cannot see agent_type, a
#       `-C`/`env`/`bash -c`-wrapped push, a `.claude`/`.codex` path segment, or an apply_patch
#       command's own patch grammar — see each hook's own header) — with an unregistered basename
#       FAILing loudly ("add its expected if to this table") rather than silently passing;
#   (d) every hooks/*.sh file on disk is named by some handler's .command (the reverse direction:
#       an orphan hook script — shipped but never registered — is exactly this issue's failure
#       mode, since an unregistered hook never fires).
# Extracts, in ONE jq pass, "matcher<TAB>command<TAB>if" per handler (matcher paired with its own
# enclosing element, via `. as $e | ($e.matcher // "-none-") as $m | $e.hooks[]?`), read back with
# `@tsv`/`IFS=$'\t' read -r` into three same-length indexed arrays (bash 3.2 indexed arrays are
# fine — only declare -A is banned); FAILs loudly if the row extraction comes back empty or any
# row's command field is empty (an unsplittable/short row), the same guard 2.5/4.13 use for an
# empty/short extraction rather than a vacuous pass.
pretooluse_n="$(jq -r '.hooks.PreToolUse? // [] | length' "$hooks_json" 2>/dev/null)"
handler_rows="$(jq -r '.hooks.PreToolUse[]? | . as $e | ($e.matcher // "-none-") as $m | $e.hooks[]? | select(.type == "command") | [$m, (.command // ""), (.["if"] // "-none-")] | @tsv' "$hooks_json" 2>/dev/null)"
if [ -z "$pretooluse_n" ] || [ "$pretooluse_n" -eq 0 ] || [ -z "$handler_rows" ]; then
  bad "2.7 hooks/hooks.json structure: .hooks.PreToolUse extraction failed or came back empty (structure changed)"
else
  matcher_arr=()
  cmd_arr=()
  if_arr=()
  row_err=0
  while IFS=$'\t' read -r hm hc hi; do
    [ -n "$hc" ] || row_err=1
    matcher_arr+=("$hm")
    cmd_arr+=("$hc")
    [ -n "$hi" ] || hi="-none-"
    if_arr+=("$hi")
  done <<EOF
$handler_rows
EOF
  if [ "$row_err" -eq 1 ] || [ "${#cmd_arr[@]}" -eq 0 ] || [ "${#cmd_arr[@]}" -ne "${#if_arr[@]}" ] || [ "${#cmd_arr[@]}" -ne "${#matcher_arr[@]}" ]; then
    bad "2.7 hooks/hooks.json structure: handler_matchers (${#matcher_arr[@]}), handler_cmds (${#cmd_arr[@]}), and handler_ifs (${#if_arr[@]}) came back empty or different lengths (structure changed) — extraction failed"
  else
    missing_script=""
    bad_if=""
    bad_matcher=""
    registered_basenames=""
    idx=0
    while [ "$idx" -lt "${#cmd_arr[@]}" ]; do
      hm="${matcher_arr[$idx]}"
      hc="${cmd_arr[$idx]}"
      hi="${if_arr[$idx]}"
      resolved="${hc//\$\{CLAUDE_PLUGIN_ROOT\}/$root}"
      path="$(printf '%s' "$resolved" | sed -E 's/^bash "//; s/"$//')"
      base="$(basename "$path" 2>/dev/null)"
      registered_basenames="$registered_basenames $base"
      if [ -f "$path" ]; then
        expect_if=""
        case "$base" in
          git-c-guard.sh) expect_if='Bash(git -C *)' ;;
          agent-boundary.sh) expect_if='-none-' ;;
          push-guard.sh) expect_if='-none-' ;;
          claude-dir-guard.sh) expect_if='-none-' ;;
          planner-guard.sh) expect_if='-none-' ;;
          *) bad_if="$bad_if $base has no expected-if table entry (add its expected if to this table);" ;;
        esac
        if [ -n "$expect_if" ] && [ "$hi" != "$expect_if" ]; then
          bad_if="$bad_if $base's if is '$hi', expected '$expect_if';"
        fi
        expect_matcher=""
        case "$base" in
          git-c-guard.sh) expect_matcher='Bash' ;;
          agent-boundary.sh) expect_matcher='Bash' ;;
          push-guard.sh) expect_matcher='Bash' ;;
          claude-dir-guard.sh) expect_matcher='Bash|Edit|Write|apply_patch' ;;
          planner-guard.sh) expect_matcher='Bash|Edit|Write|apply_patch' ;;
          *) bad_matcher="$bad_matcher $base has no expected-matcher table entry (add its expected matcher to this table);" ;;
        esac
        if [ -n "$expect_matcher" ] && [ "$hm" != "$expect_matcher" ]; then
          bad_matcher="$bad_matcher $base's matcher is '$hm', expected '$expect_matcher';"
        fi
      else
        missing_script="$missing_script $path"
      fi
      idx=$((idx + 1))
    done
    orphan_scripts=""
    for f in "$root"/hooks/*.sh; do
      [ -f "$f" ] || continue
      fb="$(basename "$f")"
      case " $registered_basenames " in
        *" $fb "*) ;;
        *) orphan_scripts="$orphan_scripts $fb" ;;
      esac
    done
    if [ -z "$missing_script" ] && [ -z "$bad_if" ] && [ -z "$bad_matcher" ] && [ -z "$orphan_scripts" ]; then
      ok "2.7 hooks/hooks.json structure: every command handler carries its expected matcher and \"if\", resolves to an existing file, and every hooks/*.sh file is registered"
    else
      msg="2.7 hooks/hooks.json structure broken:"
      [ -n "$missing_script" ] && msg="$msg command handler(s) resolve to a nonexistent file:$missing_script;"
      [ -n "$bad_matcher" ] && msg="$msg$bad_matcher"
      [ -n "$bad_if" ] && msg="$msg$bad_if"
      [ -n "$orphan_scripts" ] && msg="$msg hooks/*.sh file(s) not registered by any handler:$orphan_scripts;"
      bad "$msg"
    fi
  fi
fi

# ============================================================================
echo
echo "-- Group 3: agent instruction-file invariants --"

# 3.1 — frontmatter has name/description/tools/model; name equals the filename without .md.
bad_list=""
for f in "$root"/agents/*.md; do
  base="$(basename "$f" .md)"
  fm="$(frontmatter_text "$f")"
  for k in 'name:' 'description:' 'tools:' 'model:'; do
    grep -q "^$k" <<<"$fm" || bad_list="$bad_list $f(missing '$k')"
  done
  name_field="$(printf '%s\n' "$fm" | sed -n 's/^name: *//p' | head -1 | tr -d '[:space:]')"
  [ "$name_field" = "$base" ] || bad_list="$bad_list $f(name='$name_field' != '$base')"
done
if [ -z "$bad_list" ]; then
  ok "3.1 every agents/*.md frontmatter has name/description/tools/model, name == filename"
else
  bad "3.1 frontmatter problems:$bad_list"
fi

# 3.4 — exactly one harness-status line, inside the fence, matching the canonical grammar with
# stage == the frontmatter name. bin/reconcile-ledger.sh's status-line-to-record sed ladder (see
# its own header) is the consumer of this grammar — a drift here breaks that rewrite.
bad_list=""
for f in "$root"/agents/*.md; do
  base="$(basename "$f" .md)"
  hs_count="$(grep -c '<!-- harness-status:' "$f")"
  if [ "$hs_count" -ne 1 ]; then
    bad_list="$bad_list $f(status-line count=$hs_count)"
    continue
  fi
  hs_lineno="$(grep -n '<!-- harness-status:' "$f" | cut -d: -f1)"
  hs_text="$(grep '<!-- harness-status:' "$f")"

  fences="$(fence_lines "$f")"
  t1="$(printf '%s\n' "$fences" | sed -n '1p')"
  t2="$(printf '%s\n' "$fences" | sed -n '2p')"
  if [ -z "$t1" ] || [ -z "$t2" ] || [ "$hs_lineno" -le "$t1" ] || [ "$hs_lineno" -ge "$t2" ]; then
    bad_list="$bad_list $f(status line not inside the fenced block)"
    continue
  fi

  if ! grep -qE "^<!-- harness-status: stage=${base} issue=<n> outcome=<[A-Za-z|-]+> retries=<k> harness=<version> -->\$" <<<"$hs_text"; then
    bad_list="$bad_list $f(status line doesn't match the canonical grammar for stage=$base)"
  fi
done
if [ -z "$bad_list" ]; then
  ok "3.4 harness-status line: exactly one, inside the fence, grammar+stage correct"
else
  bad "3.4 harness-status problems:$bad_list"
fi

# 3.7 — required template headings (referenced by exact name elsewhere, or required by a
# documented contract) exist inside the fenced block.
pairs=(
  "planner.md|## Acceptance criteria"       # referenced by agents/verifier.md
  "planner.md|## Verified facts"            # referenced by agents/verifier.md and skills/issue-implementer/SKILL.md
  "planner.md|## Follow-ups to file"        # referenced by docs/reference/workflow.md and skills/test-ratchet/SKILL.md
  "planner.md|### Claims this change falsifies" # referenced by docs/reference/workflow.md
  "planner.md|## Reserve touch list"        # referenced by skills/issue-planner/SKILL.md
  "implementer.md|## Resume brief"          # referenced by skills/issue-implementer/SKILL.md
  "implementer.md|## Evidence"              # the pre-report evidence contract; also referenced by skills/issue-implementer/SKILL.md; deleting the block must fail the gate
  "verifier.md|## Notes for the PR reviewer" # referenced by skills/issue-implementer/SKILL.md
  "verifier.md|## Mutation probe"           # referenced by skills/issue-implementer/SKILL.md
  "verifier.md|## Reserve touch check"      # referenced by skills/issue-implementer/SKILL.md
)
bad_list=""
for p in "${pairs[@]}"; do
  hfile="${p%%|*}"
  heading="${p#*|}"
  f="$root/agents/$hfile"
  fences="$(fence_lines "$f")"
  t1="$(printf '%s\n' "$fences" | sed -n '1p')"
  t2="$(printf '%s\n' "$fences" | sed -n '2p')"
  if [ -z "$t1" ] || [ -z "$t2" ]; then
    bad_list="$bad_list [$hfile:$heading (no fenced block)]"
    continue
  fi
  # search only inside the fenced block — the heading name may also be mentioned in prose
  # (e.g. backtick-quoted) outside it, which must not count as satisfying this assertion.
  found="$(sed -n "$((t1+1)),$((t2-1))p" "$f" | grep -cF -- "$heading")"
  [ "$found" -ge 1 ] || bad_list="$bad_list [$hfile:$heading]"
done
if [ -z "$bad_list" ]; then
  ok "3.7 required template headings present inside the fenced block"
else
  bad "3.7 missing or out-of-fence heading(s):$bad_list"
fi

# ============================================================================
echo
echo "-- Group 4: cross-file markers and skills --"

# 4.1 — the literal planner-plan marker appears in every file that selects a plan comment by it
# (fixed-string): the two discovery scripts and the planner skill. #176 gave
# bin/find-implementation-work.sh its own plan-selection jq program built on this same marker.
marker='<!-- planner-plan -->'
missing=""
grep -qF -- "$marker" "$root/bin/find-planning-work.sh" || missing="$missing bin/find-planning-work.sh"
grep -qF -- "$marker" "$root/bin/find-implementation-work.sh" || missing="$missing bin/find-implementation-work.sh"
grep -qF -- "$marker" "$root/skills/issue-planner/SKILL.md" || missing="$missing skills/issue-planner/SKILL.md"
if [ -z "$missing" ]; then
  ok "4.1 '$marker' present in bin/find-planning-work.sh, bin/find-implementation-work.sh, and skills/issue-planner/SKILL.md"
else
  bad "4.1 '$marker' missing from:$missing"
fi

# skill_description FILE — prints FILE's frontmatter 'description:' value with all whitespace
# removed: the inline text after 'description:' on its own line if present, otherwise (a bare
# block-scalar indicator '>'/'>-'/'>+'/'|'/'|-'/'|+' with nothing else on the line) the
# indented continuation lines that follow, up to the first non-indented line. Scoped to
# frontmatter_text so a 'description:'-looking line in the prose body can't satisfy this.
skill_description() {
  frontmatter_text "$1" | awk '
    /^description:/ && !found {
      found = 1
      val = $0
      sub(/^description:[[:space:]]*/, "", val)
      if (val ~ /^[|>][+-]?[[:space:]]*$/) { collecting = 1 } else { text = text val }
      next
    }
    collecting && /^[[:space:]]/ { text = text " " $0; next }
    collecting { collecting = 0 }
    END { gsub(/[[:space:]]+/, "", text); print text }
  '
}

# 4.2 — every skills/*/SKILL.md has frontmatter name == its containing directory, and a
# non-empty description (a bare 'description: >' with its folded body deleted must fail: the
# check extracts the actual collected value rather than just checking the next line is non-blank,
# which is also true of the next frontmatter key entirely).
bad_list=""
for f in "$root"/skills/*/SKILL.md; do
  dir="$(dirname "$f")"
  base="$(basename "$dir")"
  fm="$(frontmatter_text "$f")"
  name_field="$(printf '%s\n' "$fm" | sed -n 's/^name: *//p' | head -1 | tr -d '[:space:]')"
  [ "$name_field" = "$base" ] || bad_list="$bad_list $f(name='$name_field' != '$base')"
  desc="$(skill_description "$f")"
  [ -n "$desc" ] || bad_list="$bad_list $f(empty description)"
done
if [ -z "$bad_list" ]; then
  ok "4.2 every skills/*/SKILL.md has frontmatter name == its directory, non-empty description"
else
  bad "4.2 skill frontmatter problems:$bad_list"
fi

# 4.5 — the literal ratchet-issue marker appears in both files (fixed-string). Mirrors 4.1.
marker='<!-- ratchet-issue -->'
missing=""
grep -qF -- "$marker" "$root/skills/test-ratchet/SKILL.md" || missing="$missing skills/test-ratchet/SKILL.md"
grep -qF -- "$marker" "$root/skills/issue-planner/SKILL.md" || missing="$missing skills/issue-planner/SKILL.md"
if [ -z "$missing" ]; then
  ok "4.5 '$marker' present in skills/test-ratchet/SKILL.md and skills/issue-planner/SKILL.md"
else
  bad "4.5 '$marker' missing from:$missing"
fi

# 4.6 — bijection: labels bin/setup-labels.sh creates <-> labels bin/check-harness.sh's doctor
# requires. Report both directions separately, like 2.4. Depends on 'for l in ...; do' being
# the doctor's only such loop (see bin/check-harness.sh).
setup_labels_list="$(sed -nE 's/^create_or_update "([^"]+)".*/\1/p' "$root/bin/setup-labels.sh" | sort -u)"
doctor_labels_list="$(sed -nE 's/^[[:space:]]*for l in (.*); do$/\1/p' "$root/bin/check-harness.sh" | tr ' ' '\n' | grep -v '^$' | sort -u)"
labels_without_doctor="$(comm -23 <(_lines "$setup_labels_list") <(_lines "$doctor_labels_list"))"
doctor_without_setup="$(comm -13 <(_lines "$setup_labels_list") <(_lines "$doctor_labels_list"))"
if [ -z "$labels_without_doctor" ] && [ -z "$doctor_without_setup" ]; then
  ok "4.6 setup-labels.sh <-> check-harness.sh doctor label bijection holds"
else
  msg="4.6 label bijection broken:"
  [ -n "$labels_without_doctor" ] && msg="$msg label(s) created with no doctor check: $(printf '%s' "$labels_without_doctor" | tr '\n' ' ');"
  [ -n "$doctor_without_setup" ] && msg="$msg doctor-required label(s) with no creator: $(printf '%s' "$doctor_without_setup" | tr '\n' ' ');"
  bad "$msg"
fi

# 4.7 — every skills/ directory's basename appears (fixed-string) in README.md.
bad_list=""
for d in "$root"/skills/*/; do
  base="$(basename "$d")"
  grep -qF -- "$base" "$root/README.md" || bad_list="$bad_list $base"
done
if [ -z "$bad_list" ]; then
  ok "4.7 every skills/ directory's basename appears in README.md"
else
  bad "4.7 skill(s) not documented in README.md:$bad_list"
fi

# 4.8 — policy section titles: each must appear (exact, fixed-string) in README.md and in
# skills/harness-setup/SKILL.md — the strings bin/check-harness.sh:39's has_policy_section
# greps for. Titles contain spaces, so iterate over a heredoc.
bad_list=""
while IFS= read -r title; do
  [ -n "$title" ] || continue
  grep -qF -- "$title" "$root/README.md" || bad_list="$bad_list [$title: missing from README.md]"
  grep -qF -- "$title" "$root/skills/harness-setup/SKILL.md" || bad_list="$bad_list [$title: missing from skills/harness-setup/SKILL.md]"
done <<EOF
Plan auto-approval policy
Merge autonomy policy
Test-suite ratchet policy
Autonomy reserve
Autonomy decision record
Autonomy mode
EOF
if [ -z "$bad_list" ]; then
  ok "4.8 policy section titles cross-referenced in README.md and skills/harness-setup/SKILL.md"
else
  bad "4.8 policy-title cross-reference problem(s):$bad_list"
fi

# 4.9 — bijection: dev/*.sh basenames <-> '- run: bash dev/<name>.sh' steps in
# .github/workflows/selfcheck.yml, PLUS a per-job-GROUP exactly-once check: every dev/*.sh
# script's run-step count must be exactly one within every coverage group, so a script wired into
# only one of several jobs in the same group — satisfying the set-based bijection while quietly
# losing coverage elsewhere (see #58) — still fails, and a script MOVED from one group's job into
# another group's job also fails (a total-count check alone would miss that). split_jobs is the
# one declared exception: a job that carries only PART of another job's group (a driver-only job,
# #471, #526, a part job of the selfcheck check, #728, or of the macOS suite run, #753) is folded
# into that job's group instead of forming its own — a legitimate exception needs an explicit entry
# here, not a silent gap. In the selfcheck group, every job that runs one of these steps must also
# be named in the selfcheck job's one-line `needs: [...]`, or its script would not be part of the
# check a pull request waits for. The selfcheck-driver job may run mutant-driver.sh only, because
# the selfcheck job accepts that job's skip on a push (#825), so any other script there would go
# unchecked on pushes. A parsed-job-count cross-check against the `runs-on:` line count keeps the
# job-key parser itself from passing vacuously (a re-indented `jobs:` block that yields zero parsed
# jobs must still fail, not silently produce zero empty groups). Report all failure modes
# separately, like 2.4 (closes #63).
wf="$root/.github/workflows/selfcheck.yml"
if [ ! -f "$wf" ]; then
  bad "4.9 .github/workflows/selfcheck.yml not found"
else
  wf_steps="$(sed -nE 's|^[[:space:]]*-[[:space:]]*run:[[:space:]]*bash[[:space:]]+dev/([A-Za-z0-9._-]+\.sh)[[:space:]]*$|\1|p' "$wf" | sort -u)"
  dev_list="$(_sh_names "$root/dev" | sort -u)"
  scripts_without_step="$(comm -13 <(_lines "$wf_steps") <(_lines "$dev_list"))"
  steps_without_script="$(comm -23 <(_lines "$wf_steps") <(_lines "$dev_list"))"
  job_count="$(grep -cE '^[[:space:]]+runs-on:' "$wf")"
  # split_jobs — space-separated "<job>=<partner>" pairs. <job>'s steps are folded into
  # <partner>'s coverage group instead of forming a group of their own. selfcheck-macos-driver
  # (#471), selfcheck-macos-gate-tests and selfcheck-macos-planning (#753) carry the steps split out
  # of selfcheck-macos; selfcheck-driver (#526) and the five part jobs (#728, #789, #813) carry the
  # steps of the selfcheck group, whose selfcheck job runs none itself. Each group must still cover
  # every dev/*.sh script exactly once.
  split_jobs="selfcheck-macos-driver=selfcheck-macos selfcheck-macos-gate-tests=selfcheck-macos selfcheck-macos-planning=selfcheck-macos selfcheck-driver=selfcheck selfcheck-suites=selfcheck selfcheck-suites-2=selfcheck selfcheck-gate-tests=selfcheck selfcheck-planning=selfcheck selfcheck-repeat=selfcheck"
  wf9_pairs="$(awk -v decl="$split_jobs" '
    BEGIN {
      npairs = split(decl, pairlist, " ")
      for (i = 1; i <= npairs; i++) {
        eq = index(pairlist[i], "=")
        if (eq > 0) {
          job = substr(pairlist[i], 1, eq - 1)
          partner = substr(pairlist[i], eq + 1)
          grp[job] = partner
        }
      }
      injobs = 0
      curgroup = ""
      curjob = ""
    }
    /^jobs:[[:space:]]*$/ { injobs = 1; next }
    /^[^[:space:]#]/ { injobs = 0 }
    injobs && /^  [A-Za-z0-9_-]+:[[:space:]]*(#.*)?$/ {
      name = $0
      sub(/^  /, "", name)
      sub(/:.*/, "", name)
      g = (name in grp) ? grp[name] : name
      curgroup = g
      curjob = name
      print "J " g
      next
    }
    injobs && curjob == "selfcheck" && /^    needs:[[:space:]]*\[[^]]*\][[:space:]]*(#.*)?$/ {
      list = $0
      sub(/^[^[]*\[/, "", list)
      sub(/\].*$/, "", list)
      gsub(/[[:space:]]/, "", list)
      nneeds = split(list, needlist, ",")
      for (i = 1; i <= nneeds; i++) print "N " needlist[i]
    }
    injobs && curgroup != "" && /^[[:space:]]*-[[:space:]]*run:[[:space:]]*bash[[:space:]]+dev\/[A-Za-z0-9._-]+\.sh[[:space:]]*$/ {
      script = $0
      sub(/^[[:space:]]*-[[:space:]]*run:[[:space:]]*bash[[:space:]]+dev\//, "", script)
      sub(/[[:space:]]*$/, "", script)
      print "R " curgroup " " script
      if (curgroup == "selfcheck") print "S " curjob " " script
    }
  ' "$wf")"
  parsed_jobs="$(grep -c '^J ' <<<"$wf9_pairs")"
  jobs_mismatch=""
  [ "$parsed_jobs" -eq "$job_count" ] || jobs_mismatch="$parsed_jobs job key(s) under jobs: vs $job_count runs-on line(s)"
  groups="$(sed -nE 's/^J //p' <<<"$wf9_pairs" | sort -u)"
  uneven=""
  for g in $groups; do
    for s in $dev_list; do
      n="$(grep -cxF "R $g $s" <<<"$wf9_pairs")"
      [ "$n" -eq 1 ] || uneven="$uneven $s@$g($n)"
    done
  done
  gate_needs="$(sed -nE 's/^N //p' <<<"$wf9_pairs")"
  ungated=""
  while read -r tag job s; do
    [ "$tag" = "S" ] || continue
    [ "$job" = "selfcheck-driver" ] && [ "$s" != "mutant-driver.sh" ] && { ungated="$ungated $s@$job"; continue; }
    grep -qxF -- "$job" <<<"$gate_needs" || ungated="$ungated $s@$job"
  done <<<"$wf9_pairs"
  if [ -z "$scripts_without_step" ] && [ -z "$steps_without_script" ] && [ -z "$uneven" ] && [ -z "$jobs_mismatch" ] && [ -z "$ungated" ]; then
    ok "4.9 dev/*.sh <-> .github/workflows/selfcheck.yml run-step bijection holds, per job group, each selfcheck-group step is in a job the selfcheck job needs, and the selfcheck-driver job has no dev/*.sh step but mutant-driver.sh's"
  else
    msg="4.9 bijection broken:"
    [ -n "$scripts_without_step" ] && msg="$msg dev/ script(s) with no CI run step: $(printf '%s' "$scripts_without_step" | tr '\n' ' ');"
    [ -n "$steps_without_script" ] && msg="$msg CI run step(s) naming a nonexistent dev/ script: $(printf '%s' "$steps_without_script" | tr '\n' ' ');"
    [ -n "$uneven" ] && msg="$msg dev/ script(s) not run exactly once per job group (script@group(run-steps)):$uneven;"
    [ -n "$jobs_mismatch" ] && msg="$msg job parse mismatch: $jobs_mismatch;"
    [ -n "$ungated" ] && msg="$msg dev/ script step(s) in a job the selfcheck job does not need, or a script other than mutant-driver.sh in selfcheck-driver (script@job):$ungated;"
    bad "$msg"
  fi
fi

# 4.11 — bin/check-harness.sh reads every settings file only through jq: no raw-text
# grep/sed/awk of any $settings* path variable anywhere in the file (every settings-file path
# variable in bin/check-harness.sh is named settings*, e.g. $settings, $settings_local,
# $settings_user — see #66). A raw-text read makes a rule merely *mentioned* in an unrelated
# string count as present, and can't tell the allow array from the deny array — a deny-side
# `-C` mirror pasted into the allow array would still read as "present" to a whole-file grep,
# the dangerous direction. Comments are excluded by LINE, not by character, so an indented
# comment that merely quotes "$settings" doesn't false-positive.
raw_reads="$(grep -nE '(grep|sed|awk).*"\$settings[a-z_]*"' "$root/bin/check-harness.sh" | grep -vE '^[0-9]+:[[:space:]]*#')"
if [ -z "$raw_reads" ]; then
  ok "4.11 bin/check-harness.sh reads every settings file only through jq (no raw-text grep/sed/awk of any \$settings* path variable)"
else
  bad "4.11 raw-text grep/sed/awk of a \$settings* path variable found in bin/check-harness.sh — line(s): $(printf '%s' "$raw_reads" | tr '\n' ' ')"
fi

# 4.13 — ledger stage vocabulary, three clauses:
#   (a) cross-file: bin/reconcile-ledger.sh's `STAGES=` list must agree, both directions, with
#       skills/issue-implementer/SKILL.md's status-line grammar (`stage=<...>`) — 'seed' is the
#       one documented ledger-only exception (issue-cycle step 0 writes it from the discovery
#       bucket; no agent status line ever carries stage=seed). Anchored single-line extraction
#       on both sides; an empty extraction FAILs loudly rather than vacuously passing.
#   (b) folded former-3.5: every '|'-separated outcome alternative in each agents/*.md status
#       line appears as a fixed string in skills/issue-implementer/SKILL.md (the canonical
#       Status-line vocabulary).
#   (c) deploy vocabulary: bin/reconcile-ledger.sh's `DEPLOY_OUTCOMES=` list must agree, both
#       directions, with the optional `deploy=<...>` alternatives on SKILL.md's same status-line
#       grammar line. Anchored single-line extraction on both sides; an empty extraction FAILs
#       loudly rather than vacuously passing. Folded into the shared bad_list below so the
#       assertion count is unchanged by this clause.
rl="$root/bin/reconcile-ledger.sh"
sk="$root/skills/issue-implementer/SKILL.md"
bad_list=""
hs_count="$(grep -c 'harness-status: stage=<' "$sk")"
script_stages="$(sed -nE 's/^STAGES="([^"]*)"$/\1/p' "$rl" | tr ' ' '\n' | sort -u)"
if [ "$hs_count" -ne 1 ] || [ -z "$script_stages" ]; then
  bad_list=" extraction failed — SKILL.md's status-line grammar count is $hs_count (expected 1) or bin/reconcile-ledger.sh's STAGES= line didn't match (structure changed)"
else
  skill_stages="$(sed -nE 's/.*harness-status: stage=<([^>]*)>.*/\1/p' "$sk" | tr '|' '\n' | sort -u)"
  agent_stages="$(comm -23 <(_lines "$script_stages") <(_lines "seed"))"
  script_not_skill="$(comm -23 <(_lines "$agent_stages") <(_lines "$skill_stages"))"
  skill_not_script="$(comm -13 <(_lines "$agent_stages") <(_lines "$skill_stages"))"
  [ -n "$script_not_skill" ] && bad_list="$bad_list stage(s) the script accepts with no status-line alternative: $(printf '%s' "$script_not_skill" | tr '\n' ' ');"
  [ -n "$skill_not_script" ] && bad_list="$bad_list status-line stage(s) the script would reject: $(printf '%s' "$skill_not_script" | tr '\n' ' ');"
  grep -qxF -- "seed" <<<"$script_stages" || bad_list="$bad_list documented ledger-only stage 'seed' no longer accepted by the script;"
fi
for f in "$root"/agents/*.md; do
  hs_text="$(grep '<!-- harness-status:' "$f" | head -1)"
  alt_list="$(printf '%s' "$hs_text" | sed -nE 's/.*outcome=<([^>]*)>.*/\1/p' | tr '|' '\n')"
  for alt in $alt_list; do
    [ -z "$alt" ] && continue
    grep -qF -- "$alt" "$sk" || bad_list="$bad_list $f:$alt (outcome alternative missing from SKILL.md);"
  done
done
script_deploy="$(sed -nE 's/^DEPLOY_OUTCOMES="([^"]*)"$/\1/p' "$rl" | tr ' ' '\n' | sort -u)"
skill_deploy="$(sed -nE 's/.*deploy=<([^>]*)>.*/\1/p' "$sk" | tr '|' '\n' | sort -u)"
if [ -z "$script_deploy" ] || [ -z "$skill_deploy" ]; then
  bad_list="$bad_list deploy-vocabulary extraction failed — bin/reconcile-ledger.sh's DEPLOY_OUTCOMES= line or SKILL.md's deploy=<...> alternative didn't match (structure changed);"
else
  script_not_skill_deploy="$(comm -23 <(_lines "$script_deploy") <(_lines "$skill_deploy"))"
  skill_not_script_deploy="$(comm -13 <(_lines "$script_deploy") <(_lines "$skill_deploy"))"
  [ -n "$script_not_skill_deploy" ] && bad_list="$bad_list deploy outcome(s) the script accepts with no status-line alternative: $(printf '%s' "$script_not_skill_deploy" | tr '\n' ' ');"
  [ -n "$skill_not_script_deploy" ] && bad_list="$bad_list status-line deploy outcome(s) the script would reject: $(printf '%s' "$skill_not_script_deploy" | tr '\n' ' ');"
fi
if [ -z "$bad_list" ]; then
  ok "4.13 ledger stage vocabulary agrees with SKILL.md; every agent outcome alternative appears in SKILL.md"
else
  bad "4.13 ledger/status-line vocabulary drift:$bad_list"
fi

# 4.14 — per-skill size budget: wc -l on every skills/*/SKILL.md against a fixed table — the
# anti-regrowth control replacing the old restated-keyword checks (former 3.6, 4.10): a line
# budget is cheaper to keep honest and catches regrowth regardless of which words come back.
# Raising a budget here is a legitimate, reviewable one-line edit when growth is justified — this
# assertion only says "look at this diff" (recipe: per-file cap = the next multiple of 5 strictly
# above the actual, so every file keeps 1-5 lines of headroom. Caps ratchet down as files shrink).
# references/worktree-mode.md is deliberately unbudgeted (the glob is skills/*/SKILL.md only) —
# read on demand, not on every run.
budget_table="issue-implementer 1025
issue-cycle 550
issue-planner 715
project-kickoff 225
test-ratchet 205
harness-setup 215
tracker 70"
bad_list=""
while IFS=' ' read -r skill cap; do
  [ -n "$skill" ] || continue
  f="$root/skills/$skill/SKILL.md"
  [ -f "$f" ] || { bad_list="$bad_list skills/$skill/SKILL.md missing;"; continue; }
  n="$(wc -l < "$f" | tr -d '[:space:]')"
  [ "$n" -le "$cap" ] || bad_list="$bad_list skills/$skill/SKILL.md: $n lines > budget $cap;"
done <<EOF
$budget_table
EOF
if [ -z "$bad_list" ]; then
  ok "4.14 every skills/*/SKILL.md is within its size budget"
else
  bad "4.14 size budget exceeded:$bad_list"
fi

# 4.15 — no inline command substitution in the instruction surface. Probe #55 found that no
# allow rule can approve a Bash command containing command substitution — dollar-paren or
# backtick, which behave identically — even when every constituent command is individually
# granted; such a command instead falls through to the session's permission mode, so one written
# into a skill/agent instruction degrades silently (silent auto-approval under 'auto') instead of
# failing loudly. Scoped to skills/*/SKILL.md, skills/*/references/*.md, and agents/*.md.
# README.md, bin/*.sh, and dev/*.sh are deliberately OUT of scope: README documents the literal
# syntax on purpose (that's the one place it should appear), and the bin/dev scripts are code,
# not instructions handed to a subagent. Backtick substitution isn't checkable here — Markdown
# inline-code spans use backticks legitimately — so the two-character dollar-paren token is used
# as the proxy for both forms; accepted cost: none of the scanned files can spell that token even
# in prose (e.g. to describe the syntax) without tripping this assertion.
bad_list=""
for f in "$root"/skills/*/SKILL.md "$root"/skills/*/references/*.md "$root"/agents/*.md; do
  [ -f "$f" ] || continue
  lines="$(grep -Fn '$(' "$f" | cut -d: -f1)"
  for ln in $lines; do
    bad_list="$bad_list $f:$ln"
  done
done
if [ -z "$bad_list" ]; then
  ok "4.15 no inline command substitution (dollar-paren/backtick proxy) in skills/*/SKILL.md, skills/*/references/*.md, or agents/*.md"
else
  bad "4.15 dollar-paren substitution found — run the inner command separately and paste its literal result instead:$bad_list"
fi

# 4.16 — the literal harness-follow-up marker prefix appears in all three files (fixed-string).
# Mirrors 4.1/4.5. Pins only the prefix — the PR number varies per issue, so the full marker
# is never a fixed string. (#333) bin/harness-status.sh reads the same prefix (its own
# followups_to_triage filter), so a rename there that the other two writers/readers don't share
# would silently stop that bucket from ever matching a real follow-up issue.
marker='<!-- harness-follow-up: PR #'
missing=""
grep -qF -- "$marker" "$root/skills/issue-implementer/SKILL.md" || missing="$missing skills/issue-implementer/SKILL.md"
grep -qF -- "$marker" "$root/bin/cleanup-after-merge.sh" || missing="$missing bin/cleanup-after-merge.sh"
grep -qF -- "$marker" "$root/bin/harness-status.sh" || missing="$missing bin/harness-status.sh"
if [ -z "$missing" ]; then
  ok "4.16 '$marker' present in skills/issue-implementer/SKILL.md, bin/cleanup-after-merge.sh, and bin/harness-status.sh"
else
  bad "4.16 '$marker' missing from:$missing"
fi

# 4.17 — the literal harness-multi-pr marker appears in the script, the README, and the
# implementer skill (fixed-string). Mirrors 4.1/4.5/4.16 — since #231 the marker is honoured
# only in a maintainer (OWNER/MEMBER/COLLABORATOR) comment, not the issue body; the multi-pr
# label is the primary way a human plans a multi-PR issue split up front, so
# cleanup-after-merge.sh's label hygiene never closes it after the first slice merges.
marker='<!-- harness-multi-pr -->'
missing=""
grep -qF -- "$marker" "$root/bin/cleanup-after-merge.sh" || missing="$missing bin/cleanup-after-merge.sh"
grep -qF -- "$marker" "$root/README.md" || missing="$missing README.md"
grep -qF -- "$marker" "$root/skills/issue-implementer/SKILL.md" || missing="$missing skills/issue-implementer/SKILL.md"
if [ -z "$missing" ]; then
  ok "4.17 '$marker' present in bin/cleanup-after-merge.sh, README.md, and skills/issue-implementer/SKILL.md"
else
  bad "4.17 '$marker' missing from:$missing"
fi

# 4.18 — the literal verifier closing-status-line prefix appears in the agent template that
# emits it, the skill that writes it into a PR body, and the script that greps for it before
# merging (bin/merge-floor.sh since #550). Mirrors 4.1/4.5/4.16/4.17 — this is not pinning
# duplicated prose (CLAUDE.md's rule): the needle is a marker literal that must appear in the
# file that writes it, the file that greps it, and the agent template that emits it, the same
# relationship 4.1 pins between the '<!-- planner-plan -->' marker and its consumer.
marker='<!-- harness-status: stage=verifier issue='
missing=""
for f in agents/verifier.md skills/issue-implementer/SKILL.md bin/merge-floor.sh; do
  grep -qF -- "$marker" "$root/$f" || missing="$missing $f"
done
if [ -z "$missing" ]; then
  ok "4.18 '$marker' present in agents/verifier.md, skills/issue-implementer/SKILL.md, and bin/merge-floor.sh"
else
  bad "4.18 '$marker' missing from:$missing"
fi

# 4.19 — the literal verifier-verdict marker and the verifier-verdict-branch key prefix both
# appear in the skill that writes them (as an issue comment, after every verifier pass) and the
# script that checks for them before an autonomous merge (bin/merge-floor.sh since #550). Mirrors 4.1/4.5/4.16/4.17/4.18 — a floor
# that greps for a marker nobody writes is the exact failure this pins. Like 4.16, the key marker
# is pinned only by its prefix (without the trailing space) — the branch name varies per PR, so
# the full key line is never a fixed string; the fine-grained spacing of the writer's key-line
# template is left to assertion 5.7. #176 gave bin/find-implementation-work.sh its own
# verdict-marker exclusion (a verifier-verdict comment is never binding human context, so it's
# excluded from trusted_post_plan), so the verdict marker is pinned there too; #182 gave
# bin/find-planning-work.sh the symmetric planner-side exclusion (a verdict archive never
# re-triggers a revision), so the verdict marker is pinned there too.
missing=""
for marker in '<!-- verifier-verdict -->' '<!-- verifier-verdict-branch:'; do
  for f in skills/issue-implementer/SKILL.md bin/merge-floor.sh; do
    grep -qF -- "$marker" "$root/$f" || missing="$missing $f($marker)"
  done
done
grep -qF -- '<!-- verifier-verdict -->' "$root/bin/find-implementation-work.sh" || missing="$missing bin/find-implementation-work.sh(<!-- verifier-verdict -->)"
grep -qF -- '<!-- verifier-verdict -->' "$root/bin/find-planning-work.sh" || missing="$missing bin/find-planning-work.sh(<!-- verifier-verdict -->)"
if [ -z "$missing" ]; then
  ok "4.19 '<!-- verifier-verdict -->' and '<!-- verifier-verdict-branch:' present in skills/issue-implementer/SKILL.md, bin/merge-floor.sh, bin/find-implementation-work.sh, and bin/find-planning-work.sh"
else
  bad "4.19 markers missing from:$missing"
fi

# 4.20 — bijection: 'forge.sh change <verb>' invocations named in skills/*/SKILL.md and
# skills/*/references/*.md <-> 'Bash(forge.sh change <verb>:*)' allow entries in
# templates/repo-settings.json, with 'merge' as the single documented exception (merge is only
# ever reached through the deny-lifted merge pass — see the merge pass's activation contract —
# never a plain allow grant). Both extractions take a hyphenated verb (e.g. 'update-branch')
# whole, on either side, rather than stopping at the hyphen. Report both directions separately,
# like 2.4, plus a clause that BOTH merge denies, Bash(gh pr merge:*) and
# Bash(forge.sh change merge:*), are still present in permissions.deny (mirrors 4.13's 'seed'
# clause), so the exception can't be used to quietly hide a granted merge. Reads one line at a
# time, so a verb wrapped onto the next line is not seen; 'change' verbs only (#695 widens it).
skill_ch_verbs="$(grep -ohE 'forge\.sh change [a-z][a-z-]*' "$root"/skills/*/SKILL.md "$root"/skills/*/references/*.md 2>/dev/null \
  | sed -E 's/^forge\.sh change //' \
  | sort -u)"
allow_ch_verbs="$(jq -r '.permissions.allow[]? // empty' "$settings_json" 2>/dev/null \
  | grep -oE '^Bash\(forge\.sh change [a-z][a-z-]*:' \
  | sed -E 's/^Bash\(forge\.sh change //; s/:$//' \
  | sort -u)"
skill_ch_verbs_noexc="$(comm -23 <(_lines "$skill_ch_verbs") <(_lines "merge"))"
verbs_without_grant="$(comm -23 <(_lines "$skill_ch_verbs_noexc") <(_lines "$allow_ch_verbs"))"
grants_without_verb="$(comm -13 <(_lines "$skill_ch_verbs_noexc") <(_lines "$allow_ch_verbs"))"
# Capture-then-test (#255), not `jq` piped into `grep`'s quiet mode: that early-exit reader exits
# on its first match, which can send jq SIGPIPE and, under this file's `set -uo pipefail`, turn a
# genuine match into a reported pipeline failure. Capturing first removes the pipe entirely.
deny_merge_raw="$(jq -r '.permissions.deny[]? // empty' "$settings_json" 2>/dev/null)"
missing_merge_deny=""
for d_420 in 'Bash(gh pr merge:*)' 'Bash(forge.sh change merge:*)'; do
  grep -qxF -- "$d_420" <<<"$deny_merge_raw" || missing_merge_deny="$missing_merge_deny $d_420"
done
if [ -z "$verbs_without_grant" ] && [ -z "$grants_without_verb" ] && [ -z "$missing_merge_deny" ]; then
  ok "4.20 'forge.sh change <verb>' <-> templates/repo-settings.json allow-list bijection holds ('merge' excepted, both merge denies present)"
else
  msg="4.20 bijection broken:"
  [ -n "$verbs_without_grant" ] && msg="$msg forge.sh change verb(s) named in skills/ with no allow entry: $(printf '%s' "$verbs_without_grant" | tr '\n' ' ');"
  [ -n "$grants_without_verb" ] && msg="$msg allow entry(ies) for a forge.sh change verb no skill names: $(printf '%s' "$grants_without_verb" | tr '\n' ' ');"
  [ -z "$missing_merge_deny" ] || msg="$msg missing from permissions.deny:$missing_merge_deny — the 'merge' exception must stay denied;"
  bad "$msg"
fi

# 4.21 — fixed-string presence of 'Autonomy reserve' in the three files that make up the
# run-time enforcement chain: the planner that populates the Reserve touch list, the orchestrator
# that hands bin/reserve-paths.sh's match of the diff to the verifier, and the verifier that
# compares that match with the plan's list. 4.8 already pins the *declaration* side (README +
# harness-setup); this pins the *enforcement* side — a drift in any one of the three silently
# disables the run-time check.
marker='Autonomy reserve'
missing=""
for f in agents/planner.md agents/verifier.md skills/issue-implementer/SKILL.md; do
  grep -qF -- "$marker" "$root/$f" || missing="$missing $f"
done
if [ -z "$missing" ]; then
  ok "4.21 '$marker' present in agents/planner.md, agents/verifier.md, and skills/issue-implementer/SKILL.md"
else
  bad "4.21 '$marker' missing from:$missing"
fi

# 4.22 — fixed-string presence of 'Post-merge verification' in README.md and
# skills/issue-cycle/SKILL.md. The README tells the user to title the sub-heading exactly this;
# the merge pass matches it exactly for both guard (e) and the pre-first-merge recheck, so a
# drift makes both silently inert.
marker='Post-merge verification'
missing=""
grep -qF -- "$marker" "$root/README.md" || missing="$missing README.md"
grep -qF -- "$marker" "$root/skills/issue-cycle/SKILL.md" || missing="$missing skills/issue-cycle/SKILL.md"
if [ -z "$missing" ]; then
  ok "4.22 '$marker' present in README.md and skills/issue-cycle/SKILL.md"
else
  bad "4.22 '$marker' missing from:$missing"
fi

# 4.23 — fixed-string presence of '-wt-' in hooks/git-c-guard.sh,
# skills/issue-implementer/references/worktree-mode.md, and skills/issue-implementer/SKILL.md.
# Mirrors 4.1/4.5/4.16/4.17 — the guard hook's path ERE and worktree-mode's directory-naming
# convention must agree on this literal, or a rename of the worktree directory convention
# silently stops the hook from ever matching (a permission prompt on every -C command, not a
# loud failure).
marker='-wt-'
missing=""
grep -qF -- "$marker" "$root/hooks/git-c-guard.sh" || missing="$missing hooks/git-c-guard.sh"
grep -qF -- "$marker" "$root/skills/issue-implementer/references/worktree-mode.md" || missing="$missing skills/issue-implementer/references/worktree-mode.md"
grep -qF -- "$marker" "$root/skills/issue-implementer/SKILL.md" || missing="$missing skills/issue-implementer/SKILL.md"
if [ -z "$missing" ]; then
  ok "4.23 '$marker' present in hooks/git-c-guard.sh, worktree-mode.md, and skills/issue-implementer/SKILL.md"
else
  bad "4.23 '$marker' missing from:$missing"
fi

# 4.24 — every `uses:` line in .github/workflows/*.yml|*.yaml is pinned to a full 40-hex commit
# SHA, never a mutable tag or branch ref: this workflow's own green check is the mechanical merge
# condition the harness's merge pass trusts, so a repointable tag (e.g. actions/checkout@v4) would
# let the action's owner substitute what CI executes with no diff visible here — the gate's own
# verdict is the blast radius. The extraction is comment-stripped by LINE first (same idiom as
# 4.11/1.4), so a commented-out unpinned `uses:` line can't false-positive. A zero-`uses:`
# extraction across every workflow file FAILs loudly ("structure changed") rather than passing
# vacuously, same guard as 2.5/2.7/4.13. Only the SHA is enforced here — the trailing `# vX.Y.Z`
# tag comment is left as a review-level convention, not machine-checked. A future local (`./…`) or
# `docker://` action ref cannot be SHA-pinned this way; that needs an explicit exclusion added to
# this assertion, not a silent gap — the same policy assertion 4.9's comment states. Scope stays
# workflows-only, unlike the consumer doctor's CI-pinning WARN (bin/check-harness.sh, #186), which
# scans every action.yml/action.yaml anywhere in the repo: this repo has no .github/actions/
# directory and no action.yml/action.yaml anywhere (verified at #186's implementation), so there is
# nothing for this assertion to miss today. If a local composite action is ever added here, this
# assertion must be widened in the same PR to mirror that repo-wide enumeration (the same `find`,
# pruning `.git`, `node_modules`, and .github/workflows), with a matching dev/selfcheck-tests.sh
# perturbation case — not left as a silent gap between this repo's own gate and the doctor it ships.
uses_total=0
bad_uses=""
for wf24 in "$root"/.github/workflows/*.yml "$root"/.github/workflows/*.yaml; do
  [ -f "$wf24" ] || continue
  uses_lines="$(grep -vE '^[[:space:]]*#' "$wf24" | grep -E '^[[:space:]]*-?[[:space:]]*uses:')"
  [ -n "$uses_lines" ] || continue
  while IFS= read -r ul; do
    [ -n "$ul" ] || continue
    uses_total=$((uses_total+1))
    ref="$(printf '%s\n' "$ul" | sed -E 's/^[[:space:]]*-?[[:space:]]*uses:[[:space:]]*//; s/[[:space:]].*$//')"
    case "$ref" in
      *@*) sha="${ref##*@}" ;;
      *)   sha="" ;;
    esac
    case "$sha" in
      ''|*[!0-9a-f]*) bad_uses="$bad_uses $wf24:$ref;" ;;
      *) [ "${#sha}" -eq 40 ] || bad_uses="$bad_uses $wf24:$ref;" ;;
    esac
  done <<EOF
$uses_lines
EOF
done
if [ "$uses_total" -eq 0 ]; then
  bad "4.24 no \`uses:\` line found in .github/workflows/*.yml or *.yaml (structure changed) — extraction failed"
elif [ -n "$bad_uses" ]; then
  bad "4.24 uses: ref(s) not pinned to a full 40-hex commit SHA:$bad_uses"
else
  ok "4.24 every \`uses:\` line in .github/workflows/*.yml|*.yaml is pinned to a full 40-hex commit SHA"
fi

# 4.25 — .github/dependabot.yml exists and declares a weekly github-actions update, so the
# 4.24 SHA pin has a mechanism to age forward instead of only being enforced at the pin's
# current value forever: a SHA pin never moves on its own, and deleting or misconfiguring this
# file leaves the gate green while the pin ages out — exactly the gap #167 exists to close.
# The extraction is comment-stripped by LINE first (same idiom as 4.11/1.4/4.24), so a
# commented-out declaration can't false-positive. The two clauses (package-ecosystem and
# interval) are checked independently, file-wide, because the file declares a single `updates`
# entry — a second entry for another ecosystem would need block-scoped parsing added here
# explicitly, not left as a silent gap, the same policy 4.9's and 4.24's comments state.
dbot="$root/.github/dependabot.yml"
if [ ! -f "$dbot" ]; then
  bad "4.25 .github/dependabot.yml not found — nothing bumps the actions/checkout SHA pin (assertion 4.24) forward"
else
  dbot_body="$(grep -vE '^[[:space:]]*#' "$dbot")"
  miss_25=""
  grep -qE '^[[:space:]]*-?[[:space:]]*package-ecosystem:[[:space:]]*"?github-actions"?[[:space:]]*$' <<<"$dbot_body" \
    || miss_25="$miss_25 no uncommented package-ecosystem: \"github-actions\" line;"
  grep -qE '^[[:space:]]*interval:' <<<"$dbot_body" \
    || miss_25="$miss_25 no uncommented interval: line;"
  if [ -n "$miss_25" ]; then
    bad "4.25 .github/dependabot.yml missing:$miss_25"
  else
    ok "4.25 .github/dependabot.yml declares an uncommented github-actions package-ecosystem update with a weekly interval"
  fi
fi

# 4.26 — all three scripts' TRUSTED_ASSOCIATIONS declarations agree: the two discovery scripts
# (#176 extended bin/find-implementation-work.sh with the same trust gate
# bin/find-planning-work.sh already has, rather than forking it) plus, since #231,
# bin/cleanup-after-merge.sh's comment-marker trust gate — this pins that none of the three
# drifted apart. Anchored single-line extraction on all three sides, same idiom as 2.5(a)/4.13 —
# an empty extraction on ANY side FAILs loudly ("structure changed") rather than passing
# vacuously; a non-empty extraction is normalised (space-separated -> one association per line,
# sorted, de-duplicated) and compared both directions with comm, twice: planning<->implementation
# (as before) and cleanup<->planning (the second pair).
planning_trusted="$(sed -nE 's/^TRUSTED_ASSOCIATIONS="([^"]*)"$/\1/p' "$root/bin/find-planning-work.sh" | tr ' ' '\n' | grep -v '^$' | sort -u)"
impl_trusted="$(sed -nE 's/^TRUSTED_ASSOCIATIONS="([^"]*)"$/\1/p' "$root/bin/find-implementation-work.sh" | tr ' ' '\n' | grep -v '^$' | sort -u)"
cleanup_trusted="$(sed -nE 's/^TRUSTED_ASSOCIATIONS="([^"]*)"$/\1/p' "$root/bin/cleanup-after-merge.sh" | tr ' ' '\n' | grep -v '^$' | sort -u)"
floor_trusted="$(sed -nE 's/^TRUSTED_ASSOCIATIONS="([^"]*)"$/\1/p' "$root/bin/merge-floor.sh" | tr ' ' '\n' | grep -v '^$' | sort -u)"
if [ -z "$planning_trusted" ] || [ -z "$impl_trusted" ] || [ -z "$cleanup_trusted" ] || [ -z "$floor_trusted" ]; then
  bad "4.26 TRUSTED_ASSOCIATIONS extraction failed — bin/find-planning-work.sh's, bin/find-implementation-work.sh's, bin/cleanup-after-merge.sh's, or bin/merge-floor.sh's TRUSTED_ASSOCIATIONS= line didn't match (structure changed)"
else
  planning_not_impl="$(comm -23 <(_lines "$planning_trusted") <(_lines "$impl_trusted"))"
  impl_not_planning="$(comm -13 <(_lines "$planning_trusted") <(_lines "$impl_trusted"))"
  cleanup_not_planning="$(comm -23 <(_lines "$cleanup_trusted") <(_lines "$planning_trusted"))"
  planning_not_cleanup="$(comm -13 <(_lines "$cleanup_trusted") <(_lines "$planning_trusted"))"
  floor_not_planning="$(comm -23 <(_lines "$floor_trusted") <(_lines "$planning_trusted"))"
  planning_not_floor="$(comm -13 <(_lines "$floor_trusted") <(_lines "$planning_trusted"))"
  if [ -z "$planning_not_impl" ] && [ -z "$impl_not_planning" ] && [ -z "$cleanup_not_planning" ] && [ -z "$planning_not_cleanup" ] && [ -z "$floor_not_planning" ] && [ -z "$planning_not_floor" ]; then
    ok "4.26 bin/find-planning-work.sh, bin/find-implementation-work.sh, bin/cleanup-after-merge.sh, and bin/merge-floor.sh agree on TRUSTED_ASSOCIATIONS"
  else
    msg="4.26 TRUSTED_ASSOCIATIONS drift:"
    [ -n "$planning_not_impl" ] && msg="$msg association(s) in find-planning-work.sh but not find-implementation-work.sh: $(printf '%s' "$planning_not_impl" | tr '\n' ' ');"
    [ -n "$impl_not_planning" ] && msg="$msg association(s) in find-implementation-work.sh but not find-planning-work.sh: $(printf '%s' "$impl_not_planning" | tr '\n' ' ');"
    [ -n "$cleanup_not_planning" ] && msg="$msg association(s) in cleanup-after-merge.sh but not find-planning-work.sh: $(printf '%s' "$cleanup_not_planning" | tr '\n' ' ');"
    [ -n "$planning_not_cleanup" ] && msg="$msg association(s) in find-planning-work.sh but not cleanup-after-merge.sh: $(printf '%s' "$planning_not_cleanup" | tr '\n' ' ');"
    [ -n "$floor_not_planning" ] && msg="$msg association(s) in merge-floor.sh but not find-planning-work.sh: $(printf '%s' "$floor_not_planning" | tr '\n' ' ');"
    [ -n "$planning_not_floor" ] && msg="$msg association(s) in find-planning-work.sh but not merge-floor.sh: $(printf '%s' "$planning_not_floor" | tr '\n' ' ');"
    bad "$msg"
  fi
fi

# 4.27 — the literal harness-audit marker (a marker literal, not prose — CLAUDE.md's
# machine-parsed-artifacts rule) appears in every writer that must open a harness-authored
# record with it and every consumer that must exclude such a record from its binding comment
# set (#182): the two SKILL.md files that instruct posting it, the script that prefixes it onto
# cleanup-after-merge.sh's audit comments, and both discovery scripts that filter it out of
# their binding sets (find-implementation-work.sh's trusted_post_plan, find-planning-work.sh's
# has_feedback). Mirrors 4.16/4.17/4.19 — a floor that greps for a marker nobody writes, or that
# nobody filters, is the exact failure this pins.
marker='<!-- harness-audit -->'
missing=""
for f in skills/issue-planner/SKILL.md skills/issue-implementer/SKILL.md bin/cleanup-after-merge.sh bin/find-planning-work.sh bin/find-implementation-work.sh; do
  grep -qF -- "$marker" "$root/$f" || missing="$missing $f"
done
if [ -z "$missing" ]; then
  ok "4.27 '$marker' present in skills/issue-planner/SKILL.md, skills/issue-implementer/SKILL.md, bin/cleanup-after-merge.sh, bin/find-planning-work.sh, and bin/find-implementation-work.sh"
else
  bad "4.27 '$marker' missing from:$missing"
fi

# 4.29 — the two discovery scripts' has_*marker field NAMES agree (#194 workstream A: both
# scripts annotate their untrusted bucket with a has_harness_marker boolean, alongside the
# existing has_plan_marker, so a forged harness-record marker from a non-maintainer is called out
# symmetrically on both sides — the same #176 "reuse, never fork" decision 4.26 already pins for
# TRUSTED_ASSOCIATIONS). Anchored single-line extraction, same idiom as 4.26: an empty extraction
# on either side FAILs loudly ("structure changed") rather than passing vacuously. This pins the
# flag NAMES only, not the predicate behind them — a reviewer still has to read both predicates.
planning_flags="$(sed -nE 's/^[[:space:]]*(has_[a-z_]*marker):.*/\1/p' "$root/bin/find-planning-work.sh" | sort -u)"
impl_flags="$(sed -nE 's/^[[:space:]]*(has_[a-z_]*marker):.*/\1/p' "$root/bin/find-implementation-work.sh" | sort -u)"
if [ -z "$planning_flags" ] || [ -z "$impl_flags" ]; then
  bad "4.29 has_*marker extraction failed — bin/find-planning-work.sh's or bin/find-implementation-work.sh's untrusted-bucket field declarations didn't match (structure changed)"
else
  planning_not_impl="$(comm -23 <(_lines "$planning_flags") <(_lines "$impl_flags"))"
  impl_not_planning="$(comm -13 <(_lines "$planning_flags") <(_lines "$impl_flags"))"
  if [ -z "$planning_not_impl" ] && [ -z "$impl_not_planning" ]; then
    ok "4.29 bin/find-planning-work.sh and bin/find-implementation-work.sh agree on has_*marker field names"
  else
    msg="4.29 has_*marker field drift:"
    [ -n "$planning_not_impl" ] && msg="$msg field(s) in find-planning-work.sh but not find-implementation-work.sh: $(printf '%s' "$planning_not_impl" | tr '\n' ' ');"
    [ -n "$impl_not_planning" ] && msg="$msg field(s) in find-implementation-work.sh but not find-planning-work.sh: $(printf '%s' "$impl_not_planning" | tr '\n' ' ');"
    bad "$msg"
  fi
fi

# 4.30 — fixed-string presence of the two field NAMES the merge floor's post-approval-comment
# check reads — trusted_post_plan and covered_by_approval — in the script that writes them and
# both readers (#206): bin/find-implementation-work.sh (writer), skills/issue-implementer/SKILL.md
# (the pre-push revalidation reader #198 added), and bin/merge-floor.sh (the merge floor's
# reader). Mirrors 4.19 — a floor that reads a field nobody writes is the exact failure this
# pins. Proves only that the identifier NAMES agree between writer and both readers, not that the
# floor's check actually runs.
missing=""
for id in trusted_post_plan covered_by_approval; do
  for f in bin/find-implementation-work.sh skills/issue-implementer/SKILL.md bin/merge-floor.sh; do
    grep -qF -- "$id" "$root/$f" || missing="$missing $f($id)"
  done
done
if [ -z "$missing" ]; then
  ok "4.30 'trusted_post_plan' and 'covered_by_approval' present in bin/find-implementation-work.sh, skills/issue-implementer/SKILL.md, and bin/merge-floor.sh"
else
  bad "4.30 identifiers missing from:$missing"
fi

# 4.31 — every fixture comment url literal in dev/planning-tests.sh (fixture JSON "url" values
# and the expect_jq literals that echo them) carries GitHub's real `#issuecomment-` fragment
# (a substring check only — the id's digit-ness is deliberately NOT verified here;
# impl-plan-comment-id-non-digits ships `#issuecomment-12x3` on purpose to pin
# bin/find-implementation-work.sh's own digits-only guard), except the one documented,
# deliberately-unparseable exception (impl-plan-comment-id-unparseable's `#c1` fragment) that
# pins the outer `#issuecomment-` presence gate in bin/find-implementation-work.sh (#220).
# Without this, a future fixture could reintroduce the old, invented `...#c<n>` shape and pass
# the whole planning-tests suite while behaving differently against a real GitHub comment url on
# a live run — the #196 failure class. This checks ONLY the full-url literal values in
# dev/planning-tests.sh, nothing else: not the id-allocation scheme documented in that file's own
# header comment, and not a bare `#c<n>` mention in prose (no full url).
urls="$(grep -oE 'https://example\.invalid/[0-9]+#[^"[:space:]]+' "$root/dev/planning-tests.sh" | sort -u)"
if [ -z "$urls" ]; then
  bad "4.31 dev/planning-tests.sh fixture comment url extraction failed (structure changed)"
else
  invented="$(printf '%s\n' "$urls" | grep -v '#issuecomment-' || true)"
  allowed="https://example.invalid/1#c1"
  unexpected="$(comm -23 <(_lines "$invented") <(_lines "$allowed"))"
  missing_exception="$(comm -13 <(_lines "$invented") <(_lines "$allowed"))"
  if [ -z "$unexpected" ] && [ -z "$missing_exception" ]; then
    ok "4.31 dev/planning-tests.sh fixture comment urls all carry a #issuecomment- fragment, except the one documented #c1 exception"
  else
    msg="4.31 dev/planning-tests.sh fixture comment url shape drift:"
    [ -n "$unexpected" ] && msg="$msg unexpected invented-shape url(s): $(printf '%s' "$unexpected" | tr '\n' ' ');"
    [ -n "$missing_exception" ] && msg="$msg documented #c1 exception missing: $(printf '%s' "$missing_exception" | tr '\n' ' ');"
    bad "$msg"
  fi
fi

# 4.32 — fixed-string presence of the field name approved_at_history (#213) in the script that
# writes it and the merge floor's plan-binding check, the one reader that walks it:
# bin/find-implementation-work.sh (writer) and bin/merge-floor.sh (the floor's reader). Modelled
# on 4.30 — a floor that walks a field nobody writes is the exact failure this pins. Proves only
# that the writer and the floor agree on the field NAME, not that the newest-first walk, the
# dedup, or the release-on-match behaviour actually runs.
missing=""
for f in bin/find-implementation-work.sh bin/merge-floor.sh; do
  grep -qF -- "approved_at_history" "$root/$f" || missing="$missing $f"
done
if [ -z "$missing" ]; then
  ok "4.32 'approved_at_history' present in bin/find-implementation-work.sh and bin/merge-floor.sh"
else
  bad "4.32 'approved_at_history' missing from:$missing"
fi

# 4.33 (numbered ahead of 4.32 because assertion ids are allocated at plan time and never
# renumbered — 4.32 was reserved for #213's plan before #213 was implemented, and now lands
# immediately above once #213 itself is implemented) — fixed-string presence of the reason name
# approval-label-absent (#229) in
# the script that writes it and the one instruction surface that names it individually:
# bin/find-implementation-work.sh (writer) and skills/issue-implementer/SKILL.md (the pre-push
# revalidation reader, steps 2a/2e). Modelled on 4.30 — proves only that the reason NAME agrees
# between writer and reader, not that either behaves correctly. bin/merge-floor.sh is
# deliberately excluded: the merge floor's plan-binding check prints
# `plan binding: <approval.reason>` verbatim and never names an individual reason string, so
# there is nothing for this fixed-string check to pin there.
missing=""
for f in bin/find-implementation-work.sh skills/issue-implementer/SKILL.md; do
  grep -qF -- "approval-label-absent" "$root/$f" || missing="$missing $f"
done
if [ -z "$missing" ]; then
  ok "4.33 'approval-label-absent' present in bin/find-implementation-work.sh and skills/issue-implementer/SKILL.md"
else
  bad "4.33 'approval-label-absent' missing from:$missing"
fi

# 4.34 — fixed-string presence of the two reason names decision-edited-after-approval and
# decision-edit-unreadable (#230) in the script that writes them and the one instruction surface
# that names them individually: bin/find-implementation-work.sh (writer) and
# skills/issue-implementer/SKILL.md (the pre-push revalidation reader, steps 2a/2e). Modelled on
# 4.33 — proves only that the reason NAMES agree between writer and reader, not that either
# behaves correctly. bin/merge-floor.sh is deliberately excluded, for the identical
# reason 4.33 documents: the merge floor's plan-binding check prints
# `plan binding: <approval.reason>` verbatim and never names an individual reason string, so
# there is nothing for this fixed-string check to pin there.
missing=""
for f in bin/find-implementation-work.sh skills/issue-implementer/SKILL.md; do
  for name in "decision-edited-after-approval" "decision-edit-unreadable"; do
    grep -qF -- "$name" "$root/$f" || missing="$missing $f:$name"
  done
done
if [ -z "$missing" ]; then
  ok "4.34 'decision-edited-after-approval' and 'decision-edit-unreadable' present in bin/find-implementation-work.sh and skills/issue-implementer/SKILL.md"
else
  bad "4.34 decision-edit reason name(s) missing from:$missing"
fi

# 4.35 (#231) — bin/cleanup-after-merge.sh's MULTI_PR_LABEL value is one of the labels
# bin/setup-labels.sh actually creates: an anchored single-line extraction of MULTI_PR_LABEL="…"
# from the former, compared with the same create_or_update "…" extraction 4.6 already uses on
# the latter. Either extraction coming back empty FAILs loudly ("structure changed") rather than
# passing vacuously — an empty MULTI_PR_LABEL would otherwise make the membership grep below
# match every line. Proves only that the LITERAL VALUE cleanup reads names a label setup-labels.sh
# creates, not that either script's logic around that label is correct.
cleanup_multi_pr_label="$(sed -nE 's/^MULTI_PR_LABEL="([^"]*)"$/\1/p' "$root/bin/cleanup-after-merge.sh")"
setup_labels_created="$(sed -nE 's/^create_or_update "([^"]+)".*/\1/p' "$root/bin/setup-labels.sh")"
if [ -z "$cleanup_multi_pr_label" ] || [ -z "$setup_labels_created" ]; then
  bad "4.35 MULTI_PR_LABEL/create_or_update extraction failed — bin/cleanup-after-merge.sh's MULTI_PR_LABEL= line or bin/setup-labels.sh's create_or_update lines didn't match (structure changed)"
elif grep -qx -- "$cleanup_multi_pr_label" <<<"$setup_labels_created"; then
  ok "4.35 bin/cleanup-after-merge.sh's MULTI_PR_LABEL ('$cleanup_multi_pr_label') is created by bin/setup-labels.sh"
else
  bad "4.35 bin/cleanup-after-merge.sh's MULTI_PR_LABEL ('$cleanup_multi_pr_label') is not among the labels bin/setup-labels.sh creates"
fi

# 4.36 (#232) — lock subcommand vocabulary <-> skill invocations. Extracts bin/harness-lock.sh's
# LOCK_SUBCOMMANDS="..." line with an anchored sed -nE (the 2.5/4.13/4.35 idiom: an empty
# extraction FAILs loudly, "structure changed", never a vacuous pass), then extracts every
# `harness-lock\.sh [a-z][a-z-]*` token that appears in the three orchestrating SKILL.md files.
# Fails if (a) any extracted skill token is not in the script's own subcommand list — this
# constrains prose: a skill must never write the script name followed by an ordinary lowercase
# word that isn't one of its real subcommands — or (b) any of the three skills is missing either
# 'acquire' or 'release' (a skill that only ever queries status, never actually taking or
# releasing the lock, would defeat the single-flight guard). Proves only that the three skills'
# prose names subcommands the script actually implements, not that acquire/release are called at
# the right point in each skill's procedure.
lock_subs="$(sed -nE 's/^LOCK_SUBCOMMANDS="([^"]*)"$/\1/p' "$root/bin/harness-lock.sh")"
if [ -z "$lock_subs" ]; then
  bad "4.36 bin/harness-lock.sh's LOCK_SUBCOMMANDS= line didn't match (structure changed) — extraction failed"
else
  bad_list=""
  for f in skills/issue-cycle/SKILL.md skills/issue-planner/SKILL.md skills/issue-implementer/SKILL.md; do
    [ -f "$root/$f" ] || { bad_list="$bad_list $f missing;"; continue; }
    skill_toks="$(grep -oE 'harness-lock\.sh [a-z][a-z-]*' "$root/$f" | awk '{print $2}' | sort -u)"
    for t in $skill_toks; do
      case " $lock_subs " in
        *" $t "*) ;;
        *) bad_list="$bad_list $f names unknown subcommand '$t';" ;;
      esac
    done
    for req in acquire release; do
      grep -qx "$req" <<<"$skill_toks" || bad_list="$bad_list $f missing '$req';"
    done
  done
  if [ -z "$bad_list" ]; then
    ok "4.36 bin/harness-lock.sh's LOCK_SUBCOMMANDS ('$lock_subs') agrees with the three orchestrating skills' invocations (each names acquire and release)"
  else
    bad "4.36 lock subcommand/skill disagreement:$bad_list"
  fi
fi

# 4.37 (#233) — fixed-string presence of the two literals bin/harness-version.sh defines,
# HARNESS_VERSION_STEM (the `<!-- harness-version:` marker prefix) and HARNESS_STATUS_FIELD (the
# `harness=<version>` status-line field), extracted from the script itself with the same anchored
# sed -nE idiom as 2.5/4.13/4.35/4.36 — either extraction coming back empty FAILs loudly
# ("structure changed") rather than passing vacuously. The stem must appear in the two writer
# surfaces that post a `<!-- harness-version: ... -->` line (skills/issue-planner/SKILL.md,
# skills/issue-implementer/SKILL.md); the status field must appear in the one reader that parses
# it (bin/reconcile-ledger.sh) and every surface that writes or documents a harness-status line
# carrying it (skills/issue-implementer/SKILL.md, skills/issue-cycle/SKILL.md, and the three
# agents/*.md templates). Both clauses fold into one missing list. Proves only that the two
# literals are spelled identically across writer and reader files, not that either the marker or
# the field behaves correctly at runtime — the same honest limit 4.33/4.34's comments state.
hv="$root/bin/harness-version.sh"
hv_stem="$(sed -nE 's/^HARNESS_VERSION_STEM="([^"]*)"$/\1/p' "$hv")"
hv_field="$(sed -nE 's/^HARNESS_STATUS_FIELD="([^"]*)"$/\1/p' "$hv")"
if [ -z "$hv_stem" ] || [ -z "$hv_field" ]; then
  bad "4.37 bin/harness-version.sh's HARNESS_VERSION_STEM= or HARNESS_STATUS_FIELD= line didn't match (structure changed) — extraction failed"
else
  missing=""
  for f in skills/issue-planner/SKILL.md skills/issue-implementer/SKILL.md; do
    grep -qF -- "$hv_stem" "$root/$f" || missing="$missing $f(stem);"
  done
  for f in bin/reconcile-ledger.sh skills/issue-implementer/SKILL.md skills/issue-cycle/SKILL.md agents/planner.md agents/implementer.md agents/verifier.md; do
    grep -qF -- "$hv_field" "$root/$f" || missing="$missing $f(field);"
  done
  if [ -z "$missing" ]; then
    ok "4.37 bin/harness-version.sh's HARNESS_VERSION_STEM ('$hv_stem') and HARNESS_STATUS_FIELD ('$hv_field') both agree with the writer/reader surfaces"
  else
    bad "4.37 harness-version literal(s) missing from:$missing"
  fi
fi

# 4.38 (#234, review F4) — fixed-string presence of the two literals bin/check-harness.sh
# defines, PROTECTION_STRICT_WARN_STEM and PROTECTION_CHECKS_WARN_STEM (the doctor's two
# branch-protection WARN stems), extracted from the script itself with the same anchored
# sed -nE idiom as 2.5/4.13/4.35/4.36/4.37 — either extraction coming back empty FAILs loudly
# ("structure changed") rather than passing vacuously. Each stem must appear verbatim in
# dev/doctor-tests.sh, which hand-types both to assert on the doctor's WARN lines. This proves
# only that the two literals are spelled identically between the script and its negative-test
# harness, not that either WARN's behavior is correct at runtime — the same honest limit
# 4.33/4.34/4.37's comments state. No assertion pins the merge floor's `PR is behind …` reason
# prose against the README — that stem is English prose duplicated across an instruction file
# and a doc, and CLAUDE.md's machine-parsed-artifacts rule resolves duplicated spec text by
# deleting a copy, never by pinning both; this assertion instead pins the CLAUDE.md-compliant
# script-to-script pair.
ch="$root/bin/check-harness.sh"
ch_strict_stem="$(sed -nE 's/^PROTECTION_STRICT_WARN_STEM="([^"]*)"$/\1/p' "$ch")"
ch_checks_stem="$(sed -nE 's/^PROTECTION_CHECKS_WARN_STEM="([^"]*)"$/\1/p' "$ch")"
if [ -z "$ch_strict_stem" ] || [ -z "$ch_checks_stem" ]; then
  bad "4.38 bin/check-harness.sh's PROTECTION_STRICT_WARN_STEM= or PROTECTION_CHECKS_WARN_STEM= line didn't match (structure changed) — extraction failed"
else
  missing=""
  grep -qF -- "$ch_strict_stem" "$root/dev/doctor-tests.sh" || missing="$missing dev/doctor-tests.sh(strict);"
  grep -qF -- "$ch_checks_stem" "$root/dev/doctor-tests.sh" || missing="$missing dev/doctor-tests.sh(checks);"
  if [ -z "$missing" ]; then
    ok "4.38 bin/check-harness.sh's PROTECTION_STRICT_WARN_STEM ('$ch_strict_stem') and PROTECTION_CHECKS_WARN_STEM ('$ch_checks_stem') both agree with dev/doctor-tests.sh"
  else
    bad "4.38 branch-protection WARN stem literal(s) missing from:$missing"
  fi
fi

# 4.39 (#235; extended to hooks/planner-guard.sh's AGENT_TYPES_PLANNER #407) —
# hooks/agent-boundary.sh's agent_type vocabulary, PLUS hooks/planner-guard.sh's own
# AGENT_TYPES_PLANNER, <-> agents/*.md and plugin.json's name. Extracts AGENT_TYPES_IMPLEMENTER=
# and AGENT_TYPES_VERIFIER= from hooks/agent-boundary.sh, and AGENT_TYPES_PLANNER= from
# hooks/planner-guard.sh, with the same anchored sed -nE idiom as 2.5/4.13/4.35/4.36/4.37/4.38 —
# any of the three extractions coming back empty FAILs loudly ("structure changed") rather than
# passing vacuously. Each space-delimited value in any of the three lists must be either a bare X,
# requiring agents/X.md to exist with frontmatter name: X (same frontmatter_text + sed idiom as
# 3.1), or <plugin.json .name>:X, requiring the same agents/X.md / name: X condition on the part
# after the colon; and each list must carry at least one bare-form AND at least one
# namespaced-form entry ("both spellings"): the namespaced form is the spelling measured live on
# 2026-09-08 (Claude Code 2.1.263, #259) for agent-boundary.sh's own two lists — planner-guard.sh's
# own AGENT_TYPES_PLANNER carries no independent live measurement of its own (#407's plan does not
# claim one; the namespaced spelling is retained by the same insurance rationale, not a
# measurement) — and the bare form is retained as insurance against a future de-namespacing (see
# each hook's own header). This proves only that each hook's vocabulary agrees with the agent files
# and the plugin's own name — not that any spelling is the one Claude Code or Codex actually sends
# at runtime, the same honest limit 4.33/4.34/4.37/4.38's comments state. Closes a drift class
# 4.39 could not otherwise catch: a renamed agents/planner.md (or a planner-guard.sh vocabulary
# edit) would leave every plg-* fixture green (they hand-type "planner"/"trail-blazer-flow:planner"
# directly), silently stopping the guard from matching without any gate assertion noticing.
ab="$root/hooks/agent-boundary.sh"
plg439="$root/hooks/planner-guard.sh"
ab_impl="$(sed -nE 's/^AGENT_TYPES_IMPLEMENTER="([^"]*)"$/\1/p' "$ab")"
ab_verif="$(sed -nE 's/^AGENT_TYPES_VERIFIER="([^"]*)"$/\1/p' "$ab")"
plg_planner="$(sed -nE 's/^AGENT_TYPES_PLANNER="([^"]*)"$/\1/p' "$plg439")"
if [ -z "$ab_impl" ] || [ -z "$ab_verif" ] || [ -z "$plg_planner" ]; then
  bad "4.39 hooks/agent-boundary.sh's AGENT_TYPES_IMPLEMENTER=/AGENT_TYPES_VERIFIER= or hooks/planner-guard.sh's AGENT_TYPES_PLANNER= line didn't match (structure changed) — extraction failed"
else
  ab_plugin_name="$(jq -r '.name // empty' "$plugin_json" 2>/dev/null)"
  bad_list=""
  for pair in "AGENT_TYPES_IMPLEMENTER $ab_impl" "AGENT_TYPES_VERIFIER $ab_verif" "AGENT_TYPES_PLANNER $plg_planner"; do
    listname="${pair%% *}"
    values="${pair#* }"
    bare_n=0
    ns_n=0
    for v in $values; do
      case "$v" in
        *:*)
          vp="${v%%:*}"
          vagent="${v#*:}"
          ns_n=$((ns_n + 1))
          [ "$vp" = "$ab_plugin_name" ] || bad_list="$bad_list $listname value '$v' has namespace '$vp', expected plugin.json .name '$ab_plugin_name';"
          ;;
        *)
          vagent="$v"
          bare_n=$((bare_n + 1))
          ;;
      esac
      af="$root/agents/$vagent.md"
      if [ -f "$af" ]; then
        fm_name="$(frontmatter_text "$af" | sed -n 's/^name: *//p' | head -1 | tr -d '[:space:]')"
        [ "$fm_name" = "$vagent" ] || bad_list="$bad_list $listname value '$v' names agents/$vagent.md but its frontmatter name is '$fm_name';"
      else
        bad_list="$bad_list $listname value '$v' names agents/$vagent.md, which doesn't exist;"
      fi
    done
    [ "$bare_n" -ge 1 ] || bad_list="$bad_list $listname has no bare-form spelling;"
    [ "$ns_n" -ge 1 ] || bad_list="$bad_list $listname has no namespaced-form spelling;"
  done
  if [ -z "$bad_list" ]; then
    ok "4.39 hooks/agent-boundary.sh's AGENT_TYPES_IMPLEMENTER ('$ab_impl') and AGENT_TYPES_VERIFIER ('$ab_verif'), and hooks/planner-guard.sh's AGENT_TYPES_PLANNER ('$plg_planner'), all agree with agents/*.md and plugin.json's name, each carrying both spellings"
  else
    bad "4.39 agent_type vocabulary disagreement:$bad_list"
  fi
fi

# 4.40 (#260) — hooks/push-guard.sh's default-branch-fallback vocabulary <-> the settings
# template's own default-branch deny entries, and <-> hooks/agent-boundary.sh's tokenizer
# vocabulary. Three clauses, folded into one assertion so the count stays unchanged:
#   (a) PUSH_DEFAULT_BRANCH_FALLBACK="..." extracts non-empty from hooks/push-guard.sh with the
#       same anchored sed -nE idiom as 2.5/4.13/4.35-4.39 — an empty extraction FAILs loudly
#       ("structure changed"), never a vacuous pass;
#   (b) every branch name extracted from templates/repo-settings.json's deny array via the
#       anchored pattern ^Bash\(git push origin (.*):\*\)$ is a member of that fallback list — the
#       belt-and-braces settings entries (CLAUDE.md: not modified by #260, "stay as
#       belt-and-braces") name a branch the hook's own unconditional fallback must also cover, so
#       the two controls agree on what "the default branch" means even when push-guard.sh's own
#       repo-resolution step finds nothing readable; an empty extraction here FAILs loudly too
#       (JSON↔script agreement, the 2.5/2.6 idiom);
#   (c) hooks/push-guard.sh's PREFIX_WORDS="..." value is byte-identical to
#       hooks/agent-boundary.sh's own PREFIX_WORDS="..." value (script↔script, the 4.26 idiom) —
#       the two hooks inline near-twin tokenizers (see either hook's header) and must agree on
#       which interpreter-indirection and shell-keyword words to skip; either extraction coming
#       back empty FAILs loudly too.
# Proves only that these three vocabularies are spelled identically across the named files, not
# that push-guard.sh's runtime behavior is correct — the same honest limit 4.33/4.34/4.37/4.38/
# 4.39's comments state.
pg="$root/hooks/push-guard.sh"
pg_fallback="$(sed -nE 's/^PUSH_DEFAULT_BRANCH_FALLBACK="([^"]*)"$/\1/p' "$pg")"
if [ -z "$pg_fallback" ]; then
  bad "4.40 hooks/push-guard.sh's PUSH_DEFAULT_BRANCH_FALLBACK= line didn't match (structure changed) — extraction failed"
else
  template_push_branches="$(printf '%s\n' "$deny_raw" | sed -nE 's/^Bash\(git push origin (.*):\*\)$/\1/p' | sort -u)"
  if [ -z "$template_push_branches" ]; then
    bad "4.40 templates/repo-settings.json: no 'Bash(git push origin <branch>:*)' deny entry extracted (structure changed) — extraction failed"
  else
    missing=""
    for b in $template_push_branches; do
      case " $pg_fallback " in
        *" $b "*) ;;
        *) missing="$missing $b" ;;
      esac
    done
    pg_prefix="$(sed -nE 's/^PREFIX_WORDS="([^"]*)"$/\1/p' "$pg")"
    ab_prefix="$(sed -nE 's/^PREFIX_WORDS="([^"]*)"$/\1/p' "$root/hooks/agent-boundary.sh")"
    if [ -z "$pg_prefix" ] || [ -z "$ab_prefix" ]; then
      bad "4.40 hooks/push-guard.sh's or hooks/agent-boundary.sh's PREFIX_WORDS= line didn't match (structure changed) — extraction failed"
    elif [ -n "$missing" ] || [ "$pg_prefix" != "$ab_prefix" ]; then
      msg="4.40 push-guard vocabulary disagreement:"
      [ -n "$missing" ] && msg="$msg templates/repo-settings.json deny branch(es) not in PUSH_DEFAULT_BRANCH_FALLBACK ('$pg_fallback'):$missing;"
      [ "$pg_prefix" != "$ab_prefix" ] && msg="$msg PREFIX_WORDS differs between hooks/push-guard.sh ('$pg_prefix') and hooks/agent-boundary.sh ('$ab_prefix');"
      bad "$msg"
    else
      ok "4.40 hooks/push-guard.sh's PUSH_DEFAULT_BRANCH_FALLBACK ('$pg_fallback') covers every templates/repo-settings.json default-branch deny entry, and its PREFIX_WORDS agrees with hooks/agent-boundary.sh's"
    fi
  fi
fi

# 4.41 (#281, superseding #275) — bin/find-planning-work.sh's and bin/find-implementation-work.sh's
# `... as $planC` plan-candidate-set lines are byte-identical (script<->script, the 4.26 idiom):
# both scripts restrict plan candidates to the trusted comments that OPEN WITH the plan marker
# itself (<!-- planner-plan -->, startswith, anchored to the first line of the comment) — a
# positive anchor that subsumes #275's harness-record exclusion and is #281's design intent to keep
# as one jq expression shared, never forked, between the two scripts — anchored single-line
# sed -nE extraction (the 4.26/4.29/4.40 idiom); an empty extraction on EITHER side FAILs loudly
# ("structure changed") rather than passing vacuously. Proves only that the two scripts spell this
# one expression identically, not that either script's runtime behavior is correct — the same
# honest limit 4.33/4.34/4.39/4.40's comments state.
planc_planning="$(sed -nE 's/^ *(\| .*as \$planC)$/\1/p' "$root/bin/find-planning-work.sh")"
planc_impl="$(sed -nE 's/^ *(\| .*as \$planC)$/\1/p' "$root/bin/find-implementation-work.sh")"
if [ -z "$planc_planning" ] || [ -z "$planc_impl" ]; then
  bad "4.41 bin/find-planning-work.sh's or bin/find-implementation-work.sh's '... as \$planC' line didn't match (structure changed) — extraction failed"
elif [ "$planc_planning" != "$planc_impl" ]; then
  bad "4.41 \$planC plan-candidate-set expression disagrees: bin/find-planning-work.sh has '$planc_planning', bin/find-implementation-work.sh has '$planc_impl'"
else
  ok "4.41 bin/find-planning-work.sh and bin/find-implementation-work.sh share the identical \$planC plan-candidate-set expression"
fi

# 4.42 (#269) — hooks/git-c-guard.sh's and hooks/push-guard.sh's PATH_ERE='...' declaration lines
# are byte-identical (script<->script, the 4.26/4.40(c)/4.41 idiom): #269 shares this one
# predicate between the two hooks — hooks/git-c-guard.sh already enforced it for its own
# `git -C <worktree> <subcommand>` allow forms, and hooks/push-guard.sh now reuses it verbatim to
# decide whether a push segment's own `-C <path>` value is trustworthy enough to resolve against
# (see that hook's own header). Anchored single-line sed -nE extraction (a double-quoted sed
# program, since the value itself is single-quoted); an empty extraction on EITHER side FAILs
# loudly ("structure changed") rather than passing vacuously, the same as every other extraction
# assertion in this group. Proves only that the two scripts spell this one predicate identically,
# not that either hook's runtime behavior is correct — the same honest limit 4.33/4.34/4.39/
# 4.40/4.41's comments state.
pathere_guard="$(sed -nE "s/^PATH_ERE='(.*)'\$/\1/p" "$root/hooks/git-c-guard.sh")"
pathere_push="$(sed -nE "s/^PATH_ERE='(.*)'\$/\1/p" "$root/hooks/push-guard.sh")"
if [ -z "$pathere_guard" ] || [ -z "$pathere_push" ]; then
  bad "4.42 hooks/git-c-guard.sh's or hooks/push-guard.sh's PATH_ERE='...' line didn't match (structure changed) — extraction failed"
elif [ "$pathere_guard" != "$pathere_push" ]; then
  bad "4.42 PATH_ERE predicate disagrees: hooks/git-c-guard.sh has '$pathere_guard', hooks/push-guard.sh has '$pathere_push'"
else
  ok "4.42 hooks/git-c-guard.sh and hooks/push-guard.sh share the identical PATH_ERE predicate"
fi

# 4.44 (#308) — no line in the harness's own instruction/script surface applies the
# `no-auto-approve` label. ADR 0001 decision 4 makes that label a human-only veto: the harness
# may document it, describe it, or tell a human how to apply it in prose, but no `gh issue
# create`/`gh issue edit` line here may ever set it. Two clauses:
# (a) an ERE, scanned line-by-line over skills/*/SKILL.md, skills/*/references/*.md,
#     agents/*.md, and bin/*.sh, matching a `--label`/`--add-label` argument (bare word or
#     `key=value` form, an optional single/double quote around the value) whose value begins
#     with `no-auto-approve` — the ERE has no end anchor, so it would also match a longer label
#     sharing that prefix (e.g. a hypothetical `no-auto-approve-v2`) — must find NO match
#     anywhere in that surface. README.md is deliberately out of scope: it documents the
#     one-time migration command and the human-applied label, both of which legitimately spell
#     this string as an argument. dev/*.sh is out of scope by construction — this assertion's
#     own source line and dev/selfcheck-tests.sh's perturbation text are never scanned. Proves
#     only the absence of this one argument shape, on the lines it matches, in this one file
#     set — it does not prove a human never applies the label themselves, and it does not prove
#     anything about README.md.
# (b) a fixed-string check that `--label no-plan` still appears in
#     skills/issue-implementer/SKILL.md — so a future edit cannot silently drop the *File the
#     plan's follow-ups* hold. Proves only that the filing instruction still names the label
#     literal; it proves nothing about the body marker, the explanatory prose around it, or
#     whether the instruction is ever followed.
noauto_ere='((^|[[:space:]])--(add-)?label[[:space:]=]+|issue label-add[[:space:]]+[^[:space:]]+[[:space:]]+)["'"'"']?no-auto-approve'
bad_list=""
for f in "$root"/skills/*/SKILL.md "$root"/skills/*/references/*.md "$root"/agents/*.md "$root"/bin/*.sh; do
  [ -f "$f" ] || continue
  lines="$(grep -nE -- "$noauto_ere" "$f" | cut -d: -f1)"
  for ln in $lines; do
    bad_list="$bad_list $f:$ln"
  done
done
if [ -n "$bad_list" ]; then
  bad "4.44 a --label/--add-label argument sets no-auto-approve — a human-only veto (ADR 0001 decision 4) the harness must never apply itself:$bad_list"
elif ! grep -qF -- '--label no-plan' "$root/skills/issue-implementer/SKILL.md"; then
  bad "4.44 skills/issue-implementer/SKILL.md no longer files follow-ups with --label no-plan"
else
  ok "4.44 no --label/--add-label argument sets no-auto-approve in skills/*/SKILL.md, skills/*/references/*.md, agents/*.md, or bin/*.sh, and skills/issue-implementer/SKILL.md still files follow-ups with --label no-plan"
fi

# 4.45 (#327) — hooks/agent-boundary.sh's and hooks/claude-dir-guard.sh's AGENT_TYPES_IMPLEMENTER=
# and AGENT_TYPES_VERIFIER= declaration lines are byte-identical (script<->script, the 4.42
# idiom): claude-dir-guard.sh reuses agent-boundary.sh's exact role vocabulary rather than forking
# it. Anchored single-line sed -nE extraction on BOTH files (the 4.26/4.39-4.42 idiom) — this
# assertion extracts hooks/agent-boundary.sh's two lines itself, into its OWN variables, rather
# than reusing 4.39's $ab_impl/$ab_verif (#327 round-1 kickback K2: the two blocks' extractions
# are independent, so a change to one assertion's variables cannot silently affect the other's
# verdict); an empty extraction on EITHER side, for EITHER key, FAILs loudly ("structure changed")
# rather than passing vacuously. Proves only that the two scripts spell this vocabulary
# identically, not that either hook's runtime behavior is correct — the same honest limit
# 4.33/4.34/4.39-4.42's comments state.
ab445_impl="$(sed -nE 's/^AGENT_TYPES_IMPLEMENTER="([^"]*)"$/\1/p' "$ab")"
ab445_verif="$(sed -nE 's/^AGENT_TYPES_VERIFIER="([^"]*)"$/\1/p' "$ab")"
cdg="$root/hooks/claude-dir-guard.sh"
cdg_impl="$(sed -nE 's/^AGENT_TYPES_IMPLEMENTER="([^"]*)"$/\1/p' "$cdg")"
cdg_verif="$(sed -nE 's/^AGENT_TYPES_VERIFIER="([^"]*)"$/\1/p' "$cdg")"
if [ -z "$ab445_impl" ] || [ -z "$ab445_verif" ] || [ -z "$cdg_impl" ] || [ -z "$cdg_verif" ]; then
  bad "4.45 hooks/agent-boundary.sh's or hooks/claude-dir-guard.sh's AGENT_TYPES_IMPLEMENTER= or AGENT_TYPES_VERIFIER= line didn't match (structure changed) — extraction failed"
elif [ "$ab445_impl" != "$cdg_impl" ] || [ "$ab445_verif" != "$cdg_verif" ]; then
  bad "4.45 AGENT_TYPES_* vocabulary disagrees: hooks/agent-boundary.sh has AGENT_TYPES_IMPLEMENTER='$ab445_impl' AGENT_TYPES_VERIFIER='$ab445_verif', hooks/claude-dir-guard.sh has AGENT_TYPES_IMPLEMENTER='$cdg_impl' AGENT_TYPES_VERIFIER='$cdg_verif'"
else
  ok "4.45 hooks/agent-boundary.sh and hooks/claude-dir-guard.sh share the identical AGENT_TYPES_IMPLEMENTER ('$ab445_impl') and AGENT_TYPES_VERIFIER ('$ab445_verif') vocabulary"
fi

# 4.46 (#321) — bin/find-planning-work.sh's and bin/find-implementation-work.sh's
# HARNESS_RECORD_MARKERS="..." declaration blocks are byte-identical (script<->script, the
# 4.41/4.45 idiom): both scripts build the harness_marker_quoters member's marker SET from this
# one declaration, so a later marker added to one script but not the other is exactly the silent
# drift this assertion catches. The declaration spans two lines (a multi-line shell string, one
# marker per line) rather than 4.41/4.45's single line, so extraction is a `sed -n` RANGE from the
# opening `HARNESS_RECORD_MARKERS="` line through the line ending in a bare `"`, with embedded
# newlines flattened to `|` so a shell string comparison sees the whole block; an empty extraction
# on EITHER side FAILs loudly ("structure changed") rather than passing vacuously. Proves only
# that the two scripts spell this declaration identically, not that either script's runtime
# behaviour is correct — the same honest limit 4.33/4.34/4.39-4.42/4.45's comments state.
hrm_planning="$(sed -n '/^HARNESS_RECORD_MARKERS="/,/"$/p' "$root/bin/find-planning-work.sh" | tr '\n' '|')"
hrm_impl="$(sed -n '/^HARNESS_RECORD_MARKERS="/,/"$/p' "$root/bin/find-implementation-work.sh" | tr '\n' '|')"
if [ -z "$hrm_planning" ] || [ -z "$hrm_impl" ]; then
  bad "4.46 bin/find-planning-work.sh's or bin/find-implementation-work.sh's HARNESS_RECORD_MARKERS=\"...\" block didn't match (structure changed) — extraction failed"
elif [ "$hrm_planning" != "$hrm_impl" ]; then
  bad "4.46 HARNESS_RECORD_MARKERS declaration disagrees: bin/find-planning-work.sh has '$hrm_planning', bin/find-implementation-work.sh has '$hrm_impl'"
else
  ok "4.46 bin/find-planning-work.sh and bin/find-implementation-work.sh share the identical HARNESS_RECORD_MARKERS declaration"
fi

# 4.47 (#334) — the literal harness-orphan-notice marker prefix appears in the script and the
# README (fixed-string). Mirrors 4.16/4.17 — pins only the prefix (the PR number varies per
# issue, so the full marker is never a fixed string).
marker='<!-- harness-orphan-notice: PR #'
missing=""
grep -qF -- "$marker" "$root/bin/cleanup-after-merge.sh" || missing="$missing bin/cleanup-after-merge.sh"
grep -qF -- "$marker" "$root/README.md" || missing="$missing README.md"
if [ -z "$missing" ]; then
  ok "4.47 '$marker' present in bin/cleanup-after-merge.sh and README.md"
else
  bad "4.47 '$marker' missing from:$missing"
fi

# 4.48 (#309) — ESCALATION_LABEL="needs-human" declaration/usage bijection, four clauses:
# (a) the three ESCALATION_LABEL="..." declarations (bin/find-planning-work.sh,
# bin/find-implementation-work.sh, bin/harness-status.sh) are non-empty and byte-identical —
# anchored single-line sed -nE extraction (the 4.35/4.45 idiom); an empty extraction on ANY of the
# three FAILs loudly ("structure changed") rather than passing vacuously; (b) that value is one of
# the labels bin/setup-labels.sh actually creates — the same create_or_update "…" extraction 4.6/
# 4.35 already use; (c) every discovery query line in the two DISCOVERY scripts (not
# bin/harness-status.sh — its own query functions, list_proposed, list_blocked and list_followups,
# are deliberately untouched, see that script's header) carries
# the escalation exclusion. Two kinds of line count, each within its own extracted set: a
# `--search "` line (a script that builds its own search string, none today) must
# carry the literal `-label:$ESCALATION_LABEL` token, and a forge intent line (a line that begins,
# after indentation, with `--state `, as in both discovery scripts' calls to bin/forge.sh) must
# carry the literal `--without-label "$ESCALATION_LABEL"`. Each kind is extracted into a variable
# first, then grep -cF counts the token WITHIN that extracted set only (fed via a here-string, per
# assertion 1.7), never against the whole file, so a token appearing elsewhere in the file (e.g. in
# a comment) can never mask a query line that itself lacks it; the totals are summed across both
# scripts, and each script must yield at least one query line of either kind, so a reshaped query
# can never silently leave the check; (d) the literal label value appears (fixed-string) in
# skills/issue-implementer/SKILL.md, the one instruction surface that names it individually.
# Proves only that the label vocabulary agrees end to end, not that any script's runtime behaviour
# is correct — the same honest limit 4.33/4.34/4.35/4.45/4.46's comments state.
el_planning="$(sed -nE 's/^ESCALATION_LABEL="([^"]+)"$/\1/p' "$root/bin/find-planning-work.sh")"
el_impl="$(sed -nE 's/^ESCALATION_LABEL="([^"]+)"$/\1/p' "$root/bin/find-implementation-work.sh")"
el_status="$(sed -nE 's/^ESCALATION_LABEL="([^"]+)"$/\1/p' "$root/bin/harness-status.sh")"
if [ -z "$el_planning" ] || [ -z "$el_impl" ] || [ -z "$el_status" ]; then
  bad "4.48 ESCALATION_LABEL=\"...\" line missing or unmatched (structure changed) in bin/find-planning-work.sh, bin/find-implementation-work.sh, or bin/harness-status.sh — extraction failed"
elif [ "$el_planning" != "$el_impl" ] || [ "$el_planning" != "$el_status" ]; then
  bad "4.48 ESCALATION_LABEL disagrees: bin/find-planning-work.sh='$el_planning' bin/find-implementation-work.sh='$el_impl' bin/harness-status.sh='$el_status'"
else
  setup_labels_created_448="$(sed -nE 's/^create_or_update "([^"]+)".*/\1/p' "$root/bin/setup-labels.sh")"
  search_total_448=0; search_with_label_448=0; empty_script_448=""
  for f_448 in bin/find-planning-work.sh bin/find-implementation-work.sh; do
    search_lines_448="$(grep -- '--search "' "$root/$f_448" || true)"
    n_total_448="$(grep -c -- '--search "' "$root/$f_448" || true)"
    n_with_448="$(grep -cF -- "-label:\$ESCALATION_LABEL" <<<"$search_lines_448" || true)"
    forge_lines_448="$(grep -E -- '^[[:space:]]+--state ' "$root/$f_448" || true)"
    f_total_448="$(grep -cE -- '^[[:space:]]+--state ' "$root/$f_448" || true)"
    f_with_448="$(grep -cF -- "--without-label \"\$ESCALATION_LABEL\"" <<<"$forge_lines_448" || true)"
    if [ "$((n_total_448 + f_total_448))" -eq 0 ]; then empty_script_448="$empty_script_448 $f_448"; fi
    search_total_448=$((search_total_448 + n_total_448 + f_total_448))
    search_with_label_448=$((search_with_label_448 + n_with_448 + f_with_448))
  done
  if [ -z "$setup_labels_created_448" ]; then
    bad "4.48 bin/setup-labels.sh's create_or_update lines didn't match (structure changed) — extraction failed"
  elif ! grep -qx -- "$el_planning" <<<"$setup_labels_created_448"; then
    bad "4.48 ESCALATION_LABEL ('$el_planning') is not among the labels bin/setup-labels.sh creates"
  elif [ -n "$empty_script_448" ]; then
    bad "4.48 no discovery query lines (--search \" or forge --state) found in:$empty_script_448 (structure changed) — extraction failed"
  elif [ "$search_total_448" -ne "$search_with_label_448" ]; then
    bad "4.48 $((search_total_448 - search_with_label_448)) of $search_total_448 discovery query lines lack the escalation exclusion (-label:\$ESCALATION_LABEL on a --search line, --without-label \"\$ESCALATION_LABEL\" on a forge --state line)"
  elif ! grep -qF -- "$el_planning" "$root/skills/issue-implementer/SKILL.md"; then
    bad "4.48 ESCALATION_LABEL value ('$el_planning') not found in skills/issue-implementer/SKILL.md"
  else
    ok "4.48 ESCALATION_LABEL ('$el_planning') declared identically in all three scripts, created by setup-labels.sh, excluded by every discovery query line, and named in skills/issue-implementer/SKILL.md"
  fi
fi

# 4.49 (#310) — bin/harness-stop.sh's STOP_LABEL="..." vocabulary, two clauses folded into one
# assertion so the count rises by exactly one: (a) STOP_LABEL="..." extracts non-empty from
# bin/harness-stop.sh with the anchored sed -nE idiom (the 2.5/4.13/4.35/4.36/4.48 idiom — an
# empty extraction FAILs loudly, "structure changed", rather than passing vacuously) and its value
# is a member of the labels bin/setup-labels.sh creates (the same create_or_update "…" extraction
# 4.6/4.35/4.48 already use, itself FAILing loudly if empty); (b) no --label/--add-label/
# --remove-label argument whose value is that label appears anywhere in skills/*/SKILL.md,
# skills/*/references/*.md, agents/*.md, or bin/*.sh — the 4.44 ERE idiom, widened to also match
# --remove-label, scanned line by line, listing every hit; README.md is deliberately out of scope:
# it documents this label's own human-applied set/clear commands (--add-label/--remove-label
# harness-stop), which legitimately spell this string as an argument. Proves only that the label
# literal agrees end to end and that this one argument shape is absent from that surface — nothing
# about runtime behaviour, the same honest limit 4.33/4.34/4.35/4.45/4.46/4.48's comments state.
stop_label="$(sed -nE 's/^STOP_LABEL="([^"]*)"$/\1/p' "$root/bin/harness-stop.sh")"
if [ -z "$stop_label" ]; then
  bad "4.49 bin/harness-stop.sh's STOP_LABEL=\"...\" line didn't match (structure changed) — extraction failed"
else
  setup_labels_created_449="$(sed -nE 's/^create_or_update "([^"]+)".*/\1/p' "$root/bin/setup-labels.sh")"
  if [ -z "$setup_labels_created_449" ]; then
    bad "4.49 bin/setup-labels.sh's create_or_update lines didn't match (structure changed) — extraction failed"
  elif ! grep -qx -- "$stop_label" <<<"$setup_labels_created_449"; then
    bad "4.49 STOP_LABEL ('$stop_label') is not among the labels bin/setup-labels.sh creates"
  else
    stop_ere='((^|[[:space:]])--(add-|remove-)?label[[:space:]=]+|issue label-(add|remove)[[:space:]]+[^[:space:]]+[[:space:]]+)["'"'"']?'"$stop_label"
    bad_list_449=""
    for f_449 in "$root"/skills/*/SKILL.md "$root"/skills/*/references/*.md "$root"/agents/*.md "$root"/bin/*.sh; do
      [ -f "$f_449" ] || continue
      lines_449="$(grep -nE -- "$stop_ere" "$f_449" | cut -d: -f1)"
      for ln_449 in $lines_449; do
        bad_list_449="$bad_list_449 $f_449:$ln_449"
      done
    done
    if [ -n "$bad_list_449" ]; then
      bad "4.49 a --label/--add-label/--remove-label argument names the stop label ('$stop_label') — the maintainer's veto must never be liftable by the harness itself:$bad_list_449"
    else
      ok "4.49 bin/harness-stop.sh's STOP_LABEL ('$stop_label') is created by bin/setup-labels.sh, and no --label/--add-label/--remove-label argument naming it appears in skills/*/SKILL.md, skills/*/references/*.md, agents/*.md, or bin/*.sh"
    fi
  fi
fi

# 4.50 (#346) — bin/harness-status.sh's TRIAGED_HELD_LABEL="..." vocabulary, the 4.49 shape reused,
# four clauses folded into one assertion so the count rises by exactly one: (a)
# TRIAGED_HELD_LABEL="..." extracts non-empty from bin/harness-status.sh with the anchored
# sed -nE idiom (an empty extraction FAILs loudly, "structure changed", rather than passing
# vacuously) and (b) its value is a member of the labels bin/setup-labels.sh creates (the same
# create_or_update "…" extraction 4.6/4.35/4.48/4.49 already use, itself FAILing loudly if empty);
# (c) every query line in bin/harness-status.sh that selects the held-follow-up bucket also
# excludes the label, in whichever of the two shapes it takes: a `--search "` line containing the
# literal "is:issue label:no-plan" must also contain the literal "-label:$TRIAGED_HELD_LABEL", and
# a forge intent line (begins, after indentation, with `--state `) containing the literal
# "--label no-plan" must also contain the literal --without-label "$TRIAGED_HELD_LABEL" (FAILing
# loudly when zero such lines of either shape are found — "structure changed" — and when the
# anchor and token counts differ), the counts fed via a here-string, never a pipeline into grep's quiet mode (CLAUDE.md / assertion 1.7); (d) no
# --label/--add-label/--remove-label argument whose value is that label appears anywhere in
# skills/*/SKILL.md, skills/*/references/*.md, agents/*.md, or bin/*.sh — the 4.44/4.49 ERE idiom,
# scanned line by line, listing every hit. README.md is deliberately out of scope for clause (d):
# it documents this label's own human-applied set/clear commands (--add-label/--remove-label
# triaged-held), which legitimately spell this string as an argument. Proves only that the label
# vocabulary agrees end to end and that this one argument shape is absent from that surface —
# nothing about runtime behaviour, and clause (c) does not prove *which* function's query carries
# the token beyond the "is:issue label:no-plan" pairing — the same honest limit
# 4.33/4.34/4.35/4.45/4.46/4.48/4.49's comments state.
th_label="$(sed -nE 's/^TRIAGED_HELD_LABEL="([^"]*)"$/\1/p' "$root/bin/harness-status.sh")"
if [ -z "$th_label" ]; then
  bad "4.50 bin/harness-status.sh's TRIAGED_HELD_LABEL=\"...\" line didn't match (structure changed) — extraction failed"
else
  setup_labels_created_450="$(sed -nE 's/^create_or_update "([^"]+)".*/\1/p' "$root/bin/setup-labels.sh")"
  if [ -z "$setup_labels_created_450" ]; then
    bad "4.50 bin/setup-labels.sh's create_or_update lines didn't match (structure changed) — extraction failed"
  elif ! grep -qx -- "$th_label" <<<"$setup_labels_created_450"; then
    bad "4.50 TRIAGED_HELD_LABEL ('$th_label') is not among the labels bin/setup-labels.sh creates"
  else
    search_lines_450="$(grep -- '--search "' "$root/bin/harness-status.sh" || true)"
    anchor_lines_450="$(awk -v a="is:issue label:no-plan" 'index($0, a) { n++ } END { print n+0 }' <<<"$search_lines_450")"
    with_token_450="$(awk -v a="is:issue label:no-plan" -v b="-label:\$TRIAGED_HELD_LABEL" 'index($0, a) && index($0, b) { n++ } END { print n+0 }' <<<"$search_lines_450")"
    forge_lines_450="$(grep -E -- '^[[:space:]]+--state ' "$root/bin/harness-status.sh" || true)"
    f_anchor_450="$(awk -v a="--label no-plan" 'index($0, a) { n++ } END { print n+0 }' <<<"$forge_lines_450")"
    f_token_450="$(awk -v a="--label no-plan" -v b="--without-label \"\$TRIAGED_HELD_LABEL\"" 'index($0, a) && index($0, b) { n++ } END { print n+0 }' <<<"$forge_lines_450")"
    anchor_lines_450=$((anchor_lines_450 + f_anchor_450))
    with_token_450=$((with_token_450 + f_token_450))
    if [ "$anchor_lines_450" -eq 0 ]; then
      bad "4.50 no query line in bin/harness-status.sh selects the held-follow-up bucket (a --search \" line containing 'is:issue label:no-plan', or a forge --state line containing '--label no-plan') (structure changed) — extraction failed"
    elif [ "$anchor_lines_450" -ne "$with_token_450" ]; then
      bad "4.50 $((anchor_lines_450 - with_token_450)) of $anchor_lines_450 held-follow-up query lines in bin/harness-status.sh lack the triaged-held exclusion (-label:\$TRIAGED_HELD_LABEL on a --search line, --without-label \"\$TRIAGED_HELD_LABEL\" on a forge --state line)"
    else
      th_ere='((^|[[:space:]])--(add-|remove-)?label[[:space:]=]+|issue label-(add|remove)[[:space:]]+[^[:space:]]+[[:space:]]+)["'"'"']?'"$th_label"
      bad_list_450=""
      for f_450 in "$root"/skills/*/SKILL.md "$root"/skills/*/references/*.md "$root"/agents/*.md "$root"/bin/*.sh; do
        [ -f "$f_450" ] || continue
        lines_450="$(grep -nE -- "$th_ere" "$f_450" | cut -d: -f1)"
        for ln_450 in $lines_450; do
          bad_list_450="$bad_list_450 $f_450:$ln_450"
        done
      done
      if [ -n "$bad_list_450" ]; then
        bad "4.50 a --label/--add-label/--remove-label argument names the triaged-held label ('$th_label') — a harness-applied instance would silently shrink the maintainer's own human_actions queue:$bad_list_450"
      else
        ok "4.50 bin/harness-status.sh's TRIAGED_HELD_LABEL ('$th_label') is created by bin/setup-labels.sh, excluded by its held-follow-up query line, and no --label/--add-label/--remove-label argument naming it appears in skills/*/SKILL.md, skills/*/references/*.md, agents/*.md, or bin/*.sh"
      fi
    fi
  fi
fi

# 4.51 (#353) — bin/harness-status.sh's STOP_*_PREFIX / STOP_STATE_{SET,CLEAR,UNKNOWN} constants
# <-> bin/harness-stop.sh's own literal stdout-grammar tokens, the 4.48/4.49/4.50 shape reused, two
# clauses folded into one assertion so the count rises by exactly one: (a) each of the four
# STOP_STATE_PREFIX/STOP_ROUTE_PREFIX/STOP_CLEAR_PREFIX/STOP_REASON_PREFIX="..." declarations
# extracts non-empty from bin/harness-status.sh with the anchored sed -nE idiom (an empty
# extraction FAILs loudly, "structure changed", rather than passing vacuously) and appears as a
# fixed string (grep -F) in bin/harness-stop.sh; (b) each of the three concatenations
# STOP_STATE_PREFIX+STOP_STATE_SET / +STOP_STATE_CLEAR / +STOP_STATE_UNKNOWN
# (bin/harness-status.sh's own STOP_STATE_SET/CLEAR/UNKNOWN="..." declarations, extracted the
# identical way) appears as a fixed string in bin/harness-stop.sh too. STOP_STATE_UNAVAILABLE is
# deliberately excluded from clause (b): it is this script's OWN slug for an outcome
# bin/harness-stop.sh itself never prints (see that constant's own comment in
# bin/harness-status.sh). Proves only that the token vocabulary agrees end to end, nothing about
# either script's runtime parse — the same honest limit 4.33/4.34/4.35/4.45/4.46/4.48/4.49/4.50's
# comments state.
sp_prefix_451="$(sed -nE 's/^STOP_STATE_PREFIX="([^"]*)"$/\1/p' "$root/bin/harness-status.sh")"
sr_prefix_451="$(sed -nE 's/^STOP_ROUTE_PREFIX="([^"]*)"$/\1/p' "$root/bin/harness-status.sh")"
sc_prefix_451="$(sed -nE 's/^STOP_CLEAR_PREFIX="([^"]*)"$/\1/p' "$root/bin/harness-status.sh")"
sz_prefix_451="$(sed -nE 's/^STOP_REASON_PREFIX="([^"]*)"$/\1/p' "$root/bin/harness-status.sh")"
ss_set_451="$(sed -nE 's/^STOP_STATE_SET="([^"]*)"$/\1/p' "$root/bin/harness-status.sh")"
ss_clear_451="$(sed -nE 's/^STOP_STATE_CLEAR="([^"]*)"$/\1/p' "$root/bin/harness-status.sh")"
ss_unknown_451="$(sed -nE 's/^STOP_STATE_UNKNOWN="([^"]*)"$/\1/p' "$root/bin/harness-status.sh")"
if [ -z "$sp_prefix_451" ] || [ -z "$sr_prefix_451" ] || [ -z "$sc_prefix_451" ] || [ -z "$sz_prefix_451" ] \
   || [ -z "$ss_set_451" ] || [ -z "$ss_clear_451" ] || [ -z "$ss_unknown_451" ]; then
  bad "4.51 a STOP_*_PREFIX or STOP_STATE_{SET,CLEAR,UNKNOWN} declaration didn't match (structure changed) in bin/harness-status.sh — extraction failed"
else
  missing_451=""
  for tok_451 in "$sp_prefix_451" "$sr_prefix_451" "$sc_prefix_451" "$sz_prefix_451" \
                 "${sp_prefix_451}${ss_set_451}" "${sp_prefix_451}${ss_clear_451}" "${sp_prefix_451}${ss_unknown_451}"; do
    grep -qF -- "$tok_451" "$root/bin/harness-stop.sh" || missing_451="$missing_451 '$tok_451'"
  done
  if [ -n "$missing_451" ]; then
    bad "4.51 bin/harness-stop.sh is missing one or more of bin/harness-status.sh's own stop-grammar tokens as fixed strings:$missing_451"
  else
    ok "4.51 bin/harness-status.sh's STOP_*_PREFIX constants and STOP_STATE_PREFIX+{SET,CLEAR,UNKNOWN} concatenations all appear as fixed strings in bin/harness-stop.sh"
  fi
fi

# 4.52 (#359) — mutant:<name> comment tokens in dev/*.sh <-> dev/mutants/*.json registry records,
# the 4.50/4.51 shape reused: a comment-side `# mutant:<name> — ...` paragraph cites a specific,
# mechanically re-run mutation-kill proof; a registry record with no citing comment has no stated
# mechanism, and a citing comment whose registry record is gone (renamed or deleted) still reads as
# a live proof when it is not. Extraction is comment-line-scoped (`^[[:space:]]*#`, 1.4's own
# comment-stripping idiom) so a `mutant:` token inside a non-comment string (e.g. quoted in a
# fixture) is never mistaken for a citation. Pairs are (script basename, name) on the comment side
# and (basename(.suite), .name) on the registry side, so a token in one dev/*.sh script is never
# satisfied by a same-named record targeting a different suite. Any dev/mutants/*.json file jq
# cannot parse FAILs outright, before any comparison. This proves only that the two vocabularies
# agree end to end, nothing about whether the driver run itself currently passes — the same honest
# limit 4.33/4.34/4.35/4.45/4.46/4.48/4.49/4.50/4.51's comments state.
mt_comment_pairs_452=""
for s_452 in "$root"/dev/*.sh; do
  [ -f "$s_452" ] || continue
  base_452="$(basename "$s_452")"
  hits_452="$(grep -oE '^[[:space:]]*#.*mutant:[A-Za-z0-9][A-Za-z0-9-]*' "$s_452" | grep -oE 'mutant:[A-Za-z0-9][A-Za-z0-9-]*' | sed "s/^mutant:/$base_452 /")"
  [ -n "$hits_452" ] && mt_comment_pairs_452="$mt_comment_pairs_452
$hits_452"
done
mt_comment_pairs_452="$(printf '%s\n' "$mt_comment_pairs_452" | grep -v '^$' | sort -u)"

mt_bad_files_452=""
mt_registry_pairs_452=""
for rf_452 in "$root"/dev/mutants/*.json; do
  [ -f "$rf_452" ] || continue
  if ! rf_out_452="$(jq -r '.mutants[] | (.suite | split("/") | last) + " " + .name' "$rf_452" 2>/dev/null)"; then
    mt_bad_files_452="$mt_bad_files_452 $rf_452"
  else
    mt_registry_pairs_452="$mt_registry_pairs_452
$rf_out_452"
  fi
done
mt_registry_pairs_452="$(printf '%s\n' "$mt_registry_pairs_452" | grep -v '^$' | sort -u)"

if [ -n "$mt_bad_files_452" ]; then
  bad "4.52 unparseable dev/mutants/*.json file(s) (cannot cross-check comment tokens against registry records):$mt_bad_files_452"
else
  tokens_without_record_452="$(comm -23 <(_lines "$mt_comment_pairs_452") <(_lines "$mt_registry_pairs_452"))"
  records_without_token_452="$(comm -13 <(_lines "$mt_comment_pairs_452") <(_lines "$mt_registry_pairs_452"))"
  if [ -z "$tokens_without_record_452" ] && [ -z "$records_without_token_452" ]; then
    ok "4.52 every 'mutant:<name>' comment token in dev/*.sh has a matching dev/mutants/*.json record (by script/suite basename), and every registry record has a matching comment token"
  else
    msg="4.52 mutant comment token <-> registry record mismatch:"
    [ -n "$tokens_without_record_452" ] && msg="$msg comment token(s) with no registry record: $(printf '%s' "$tokens_without_record_452" | tr '\n' ' ');"
    [ -n "$records_without_token_452" ] && msg="$msg registry record(s) with no comment token: $(printf '%s' "$records_without_token_452" | tr '\n' ' ');"
    bad "$msg"
  fi
fi

# 4.53 (#340, absorbs #341) — hooks/claude-dir-guard.sh's GUARDED_TOOLS="..." vocabulary <->
# agents/implementer.md's and agents/verifier.md's own tools: frontmatter lines, in BOTH
# directions: (a) every GUARDED_TOOLS member is on at least one role's tools: line — a tool named
# there that neither role actually has reads as a guard that isn't there; (b) every tool on either
# role's tools: line is either in GUARDED_TOOLS or in this assertion's own reviewed exemption list,
# ab453_exempt="Read Grep Glob Bash" (Bash is covered by hooks/agent-boundary.sh's own #340
# `.claude`-write policy instead; the rest are read-only) — a role gaining a file-writing tool (for
# example MultiEdit or NotebookEdit) that is neither guarded nor exempt FAILs loudly, closing the
# gap hooks/claude-dir-guard.sh's own header names (a write tool outside GUARDED_TOOLS). The
# exemption list fails CLOSED on any future tool this gate doesn't already know about, by design
# (see the #340 plan's Open questions) — a role gaining a genuinely non-writing tool this list
# hasn't seen yet (e.g. WebFetch) fails 4.53 until the list is updated, the safer direction for a
# permission-boundary gate. GUARDED_TOOLS is anchored single-line sed -nE extraction (the
# 4.26/4.39-4.42 idiom); each role's tools: line comes from frontmatter_text (3.1's own helper)
# then a single-line sed extraction, split on ',' and squeezed to one space per gap (the same
# comma-separated-list shape 3.1 already parses for other keys). An empty extraction on ANY of the
# three FAILs loudly ("structure changed") rather than passing vacuously. Proves only that the
# three declarations' vocabulary agrees, not that either hook's runtime behavior is correct — the
# same honest limit 4.33/4.34/4.39-4.42/4.45/4.46/4.48-4.52's comments state.
guarded_453="$(sed -nE 's/^GUARDED_TOOLS="([^"]*)"$/\1/p' "$root/hooks/claude-dir-guard.sh")"
impl_tools_453="$(frontmatter_text "$root/agents/implementer.md" | sed -n 's/^tools: *//p')"
verif_tools_453="$(frontmatter_text "$root/agents/verifier.md" | sed -n 's/^tools: *//p')"
if [ -z "$guarded_453" ] || [ -z "$impl_tools_453" ] || [ -z "$verif_tools_453" ]; then
  bad "4.53 hooks/claude-dir-guard.sh's GUARDED_TOOLS=\"...\" line, agents/implementer.md's tools: line, or agents/verifier.md's tools: line didn't match (structure changed) — extraction failed"
else
  impl_set_453=" $(printf '%s' "$impl_tools_453" | tr ',' ' ' | tr -s '[:space:]' ' ') "
  verif_set_453=" $(printf '%s' "$verif_tools_453" | tr ',' ' ' | tr -s '[:space:]' ' ') "
  role_union_453="$(printf '%s\n' $impl_set_453 $verif_set_453 | sort -u)"
  ab453_exempt="Read Grep Glob Bash"

  ab453_missing=""
  for g453 in $guarded_453; do
    case "$impl_set_453$verif_set_453" in
      *" $g453 "*) ;;
      *) ab453_missing="$ab453_missing $g453" ;;
    esac
  done

  ab453_unguarded=""
  for t453 in $role_union_453; do
    case " $guarded_453 " in
      *" $t453 "*) ;;
      *)
        case " $ab453_exempt " in
          *" $t453 "*) ;;
          *) ab453_unguarded="$ab453_unguarded $t453" ;;
        esac
        ;;
    esac
  done

  if [ -n "$ab453_missing" ] || [ -n "$ab453_unguarded" ]; then
    msg453="4.53 GUARDED_TOOLS vs agents/*.md tools: drift:"
    [ -n "$ab453_missing" ] && msg453="$msg453 GUARDED_TOOLS member(s) on neither role's tools: line:$ab453_missing;"
    [ -n "$ab453_unguarded" ] && msg453="$msg453 tools: member(s) neither guarded nor exempt ('$ab453_exempt'):$ab453_unguarded;"
    bad "$msg453"
  else
    ok "4.53 hooks/claude-dir-guard.sh's GUARDED_TOOLS ('$guarded_453') is covered by, and covers within the exemption list ('$ab453_exempt'), the union of agents/implementer.md's and agents/verifier.md's tools: lines"
  fi
fi

# 4.54 (#486) — nothing in the harness reads the informational `building` label. The label is
# set and cleared by the issue-implementer skill for the repo dashboard's sake only; if a
# discovery query, hook, or decision ever started filtering on it, a human adding or removing it
# would silently change what the harness does. Four clauses folded into one id:
# (a) `building` must be a member of the `create_or_update "<name>"` extraction of
#     bin/setup-labels.sh (the 4.6 sed idiom) — an empty extraction FAILs ("structure changed"),
#     and so does a rename, so the reader scans below can never go vacuous against a label that
#     is no longer created.
# (b) an ERE, scanned line-by-line over skills/*/SKILL.md, skills/*/references/*.md, agents/*.md,
#     bin/*.sh, and hooks/*.sh, with two alternatives: the search qualifier `label:building`
#     (optionally quoted) and the list filter `--label building` (bare or `=` form, optionally
#     quoted); a longer label sharing the prefix (`building-x`) is not a hit. The setter shapes
#     (`issue label-add`/`label-remove`, and `--add-label`/`--remove-label`) do not match, by
#     construction. Every hit is a violation
#     except one line: in skills/issue-implementer/SKILL.md, a line byte-equal to the step-0
#     sweep's own listing command (sanctioned_454 below) — the sweep removes leftovers and
#     decides nothing.
# (c) in bin/*.sh and hooks/*.sh only, excluding bin/setup-labels.sh (which creates the label),
#     the quoted literal `"building"`/`'building'` must not appear — the shape of a jq or shell
#     test of a label name.
# (d) the sanctioned line must appear exactly once, as a whole line, in
#     skills/issue-implementer/SKILL.md — zero means the sweep was reworded and the exemption in
#     (b) is dead, so it FAILs ("structure changed") rather than passing on a stale literal.
# Proves only that those command shapes are absent; a prose instruction ("skip issues labelled
# building") is not machine-detectable, and pinning prose is forbidden. dev/*.sh is out of scope
# by construction — this assertion's own ERE source line is never scanned.
bl_454="building"
sanctioned_454="forge.sh issue list --direct --state open --label building --limit 100 --json number --jq '.[].number'"
labels_454="$(sed -nE 's/^create_or_update "([^"]+)".*/\1/p' "$root/bin/setup-labels.sh")"
if [ -z "$labels_454" ]; then
  bad "4.54 bin/setup-labels.sh's create_or_update lines didn't match (structure changed) — extraction failed"
elif ! grep -qxF -- "$bl_454" <<<"$labels_454"; then
  bad "4.54 bin/setup-labels.sh no longer creates the '$bl_454' label — the reader scan below would be vacuous"
else
  sweep_n_454="$(grep -cxF -- "$sanctioned_454" "$root/skills/issue-implementer/SKILL.md")"
  reader_ere_454='label:["'"'"']?building([^[:alnum:]_-]|$)|(^|[[:space:]])--label[[:space:]=]+["'"'"']?building([^[:alnum:]_-]|$)'
  quoted_ere_454='["'"'"']building["'"'"']'
  bad_list_454=""
  for f in "$root"/skills/*/SKILL.md "$root"/skills/*/references/*.md "$root"/agents/*.md "$root"/bin/*.sh "$root"/hooks/*.sh; do
    [ -f "$f" ] || continue
    hits_454="$(grep -nE -- "$reader_ere_454" "$f")"
    [ -n "$hits_454" ] || continue
    while IFS= read -r hit_454; do
      [ -n "$hit_454" ] || continue
      if [ "$f" = "$root/skills/issue-implementer/SKILL.md" ] && [ "${hit_454#*:}" = "$sanctioned_454" ]; then
        continue
      fi
      bad_list_454="$bad_list_454 $f:${hit_454%%:*}"
    done <<<"$hits_454"
  done
  for f in "$root"/bin/*.sh "$root"/hooks/*.sh; do
    [ -f "$f" ] || continue
    [ "$f" = "$root/bin/setup-labels.sh" ] && continue
    qhits_454="$(grep -nE -- "$quoted_ere_454" "$f" | cut -d: -f1)"
    for ln in $qhits_454; do
      bad_list_454="$bad_list_454 $f:$ln"
    done
  done
  if [ "$sweep_n_454" != "1" ]; then
    bad "4.54 skills/issue-implementer/SKILL.md: expected the step-0 sweep listing as exactly one whole line '$sanctioned_454' (structure changed), found $sweep_n_454"
  elif [ -n "$bad_list_454" ]; then
    bad "4.54 something reads the informational '$bl_454' label (search qualifier, --label filter, or quoted literal) outside the one sanctioned sweep line:$bad_list_454"
  else
    ok "4.54 bin/setup-labels.sh creates '$bl_454' and no skill, agent, script, or hook reads it outside the one sanctioned step-0 sweep line"
  fi
fi

# ============================================================================
echo
echo "-- Group 5: script and extracted-program behavior --"

# reconcile-ledger.sh, fed fabricated inputs through process substitution: no files written,
# no gh call (the status JSON is supplied), so the gate stays read-only and offline.
rl="$root/bin/reconcile-ledger.sh"
status_fixture='{"harness_will_handle":{"unplanned":[],"in_revision":[],"ready_to_implement":[{"number":17,"title":"t","url":"u"}]},"waiting_on_human":{"plans_to_review":[],"prs_to_review":[],"blocked":[]},"counts":{}}'

# 5.1 — accounted for: the issue is still queued, but the ledger reports why (implementer died,
# a reported non-advance) -> silence, exit 0.
out="$(bash "$rl" <(printf '%s\n' '17 seed ready_to_implement 0' '17 implementer died 4') \
                  <(printf '%s' "$status_fixture") 2>&1)"; rc=$?
if [ -z "$out" ] && [ "$rc" -eq 0 ]; then
  ok "5.1 reconcile-ledger.sh: silent, exit 0 on an accounted-for ledger"
else
  bad "5.1 reconcile-ledger.sh: expected silence and exit 0, got rc=$rc output='$out'"
fi

# 5.2 — seeded and still queued with no implementer record -> exactly one stage-skipped line, exit 1.
expected='stage-skipped issue=17 bucket=ready_to_implement stage=implementer: still queued for this stage and the ledger records no outcome for it'
out="$(bash "$rl" <(printf '%s\n' '17 seed ready_to_implement 0') \
                  <(printf '%s' "$status_fixture") 2>&1)"; rc=$?
if [ "$out" = "$expected" ] && [ "$rc" -eq 1 ]; then
  ok "5.2 reconcile-ledger.sh: reports the skipped stage and exits 1"
else
  bad "5.2 reconcile-ledger.sh: expected rc=1 and the stage-skipped line, got rc=$rc output='$out'"
fi

# empty-queue fixture for 5.3/5.4: a merge-only ledger row against no queued issues, so neither
# assertion's expected output is polluted by an unrelated seed/queue discrepancy.
empty_status_fixture='{"harness_will_handle":{"unplanned":[],"in_revision":[],"ready_to_implement":[]},"waiting_on_human":{"plans_to_review":[],"prs_to_review":[],"blocked":[]},"counts":{}}'

# 5.3 — a verbatim merge status line carrying deploy=verified parses into a record (proves the
# four-pass rewrite end to end) and a valid deploy value produces no discrepancy -> silence, exit 0.
out="$(bash "$rl" <(printf '%s\n' '<!-- harness-status: stage=merge issue=17 outcome=merged retries=0 deploy=verified -->') \
                  <(printf '%s' "$empty_status_fixture") 2>&1)"; rc=$?
if [ -z "$out" ] && [ "$rc" -eq 0 ]; then
  ok "5.3 reconcile-ledger.sh: verbatim merge status line with deploy=verified parses cleanly, exit 0"
else
  bad "5.3 reconcile-ledger.sh: expected silence and exit 0, got rc=$rc output='$out'"
fi

# 5.4 — a merge row with an out-of-vocabulary deploy slug -> exactly one unknown-outcome line, exit 1.
expected="unknown-outcome issue=17 bucket=- stage=merge: deploy outcome 'bogus' is not in the deploy vocabulary (verified|pending|failed)"
out="$(bash "$rl" <(printf '%s\n' '17 merge merged 0 deploy=bogus') \
                  <(printf '%s' "$empty_status_fixture") 2>&1)"; rc=$?
if [ "$out" = "$expected" ] && [ "$rc" -eq 1 ]; then
  ok "5.4 reconcile-ledger.sh: reports the unknown deploy outcome and exits 1"
else
  bad "5.4 reconcile-ledger.sh: expected rc=1 and the unknown-outcome line, got rc=$rc output='$out'"
fi

# 5.5/5.6/5.7 — extract the archived-verdict jq program (ARCHIVE_JQ) out of bin/merge-floor.sh
# (the actual script text, not a copy of it) and execute it with jq against literal offline
# fixtures. Read-only, offline: no files written, no gh call. Each assertion fails loudly if the
# extraction is empty or malformed, rather than silently passing on nothing. The script passes
# its untrusted values to jq as --arg variables; the helpers below bind the same variable names
# to a JSON string literal in front of the extracted program, which is the same binding.
mf="$root/bin/merge-floor.sh"
q="'"
# mf_const NAME — the one-line single-quoted jq program the script assigns to NAME ('' when the
# line is missing or no longer a single-quoted one-liner).
mf_const() { sed -nE "s/^$1='(.*)'\$/\1/p" "$mf"; }
# mf_str VALUE — VALUE as a JSON string literal, a valid jq string literal too.
mf_str() { jq -n -c --arg v "$1" '$v'; }
av_n="$(grep -c -- '^ARCHIVE_JQ=' "$mf")"
av_prog="$(mf_const ARCHIVE_JQ)"
# av_for BRANCH [AUTHOR] — the extracted program with $branch bound to BRANCH, $author to AUTHOR
# (default maint, the PR author every fixture comment below is given by av_trust) and $trusted to
# the script's own TRUSTED_ASSOCIATIONS value.
av_trusted="$(sed -nE 's/^TRUSTED_ASSOCIATIONS="([^"]*)"$/\1/p' "$mf")"
av_for() { printf '%s as $branch | %s as $author | %s as $trusted | %s' "$(mf_str "$1")" "$(mf_str "${2:-maint}")" "$(mf_str "$av_trusted")" "$av_prog"; }
# av_trust — stdin's comments, each given author maint and authorAssociation OWNER.
av_trust() { jq -c '.comments |= map(. + {author: {login: "maint"}, authorAssociation: "OWNER"})'; }

extraction_ok=1
if [ "$av_n" != "1" ]; then
  bad "5.5 archived-verdict jq extraction: expected exactly one ARCHIVE_JQ= line in bin/merge-floor.sh, found $av_n"
  bad "5.6 archived-verdict --jq extraction: skipped (extraction did not find exactly one line)"
  bad "5.7 archived-verdict --jq extraction: skipped (extraction did not find exactly one line)"
  extraction_ok=0
elif [ -z "$av_prog" ]; then
  bad "5.5 archived-verdict --jq extraction: extracted program is empty"
  bad "5.6 archived-verdict --jq extraction: skipped (extracted program is empty)"
  bad "5.7 archived-verdict --jq extraction: skipped (extracted program is empty)"
  extraction_ok=0
else
  case "$av_prog" in
    '[.comments[]'*) : ;;
    *)
      bad "5.5 archived-verdict --jq extraction: extracted program does not start with [.comments[ -- got: $av_prog"
      bad "5.6 archived-verdict --jq extraction: skipped (extracted program malformed)"
      bad "5.7 archived-verdict --jq extraction: skipped (extracted program malformed)"
      extraction_ok=0
      ;;
  esac
fi

if [ "$extraction_ok" = "1" ]; then
  # 5.5 — none / one / two-out-of-createdAt-order (newest wins) on a single branch.
  fx_av_none='{"comments":[{"url":"https://example/none","createdAt":"2026-08-01T00:00:00Z","body":"no marker here at all"}]}'
  fx_av_one='{"comments":[{"url":"https://example/c2","createdAt":"2026-08-01T00:00:00Z","body":"<!-- verifier-verdict -->\n<!-- verifier-verdict-branch: claude/17-a -->\n<!-- harness-status: stage=verifier issue=17 outcome=pass retries=0 -->"}]}'
  fx_av_two='{"comments":[{"url":"https://example/c4","createdAt":"2026-08-05T00:00:00Z","body":"<!-- verifier-verdict -->\n<!-- verifier-verdict-branch: claude/17-a -->\n<!-- harness-status: stage=verifier issue=17 outcome=pass retries=1 -->"},{"url":"https://example/c3","createdAt":"2026-08-03T00:00:00Z","body":"<!-- verifier-verdict -->\n<!-- verifier-verdict-branch: claude/17-a -->\n<!-- harness-status: stage=verifier issue=17 outcome=pass retries=0 -->"}]}'

  fail_55=""
  out="$(printf '%s' "$fx_av_none" | av_trust | jq -r "$(av_for claude/17-a)" 2>&1)"
  expected="$(printf 'none\nnone')"
  [ "$out" = "$expected" ] || fail_55="$fail_55 none-fixture: got '$out';"

  out="$(printf '%s' "$fx_av_one" | av_trust | jq -r "$(av_for claude/17-a)" 2>&1)"
  expected="$(printf 'https://example/c2\n<!-- harness-status: stage=verifier issue=17 outcome=pass retries=0 -->')"
  [ "$out" = "$expected" ] || fail_55="$fail_55 one-fixture: got '$out';"

  out="$(printf '%s' "$fx_av_two" | av_trust | jq -r "$(av_for claude/17-a)" 2>&1)"
  expected="$(printf 'https://example/c4\n<!-- harness-status: stage=verifier issue=17 outcome=pass retries=1 -->')"
  [ "$out" = "$expected" ] || fail_55="$fail_55 two-fixture (newest-wins, out of array order): got '$out';"

  # Trust (v3.7.1): a verdict from an untrusted association, from no association at all, or from a
  # trusted account other than the PR author never matches; and a newer such comment does not
  # shadow the PR author's own older verdict.
  out="$(printf '%s' "$fx_av_one" | jq -c '.comments |= map(. + {author: {login: "maint"}, authorAssociation: "CONTRIBUTOR"})' | jq -r "$(av_for claude/17-a)" 2>&1)"
  [ "$out" = "$(printf 'none\nnone')" ] || fail_55="$fail_55 untrusted-association: got '$out';"
  out="$(printf '%s' "$fx_av_one" | jq -c '.comments |= map(. + {author: {login: "maint"}})' | jq -r "$(av_for claude/17-a)" 2>&1)"
  [ "$out" = "$(printf 'none\nnone')" ] || fail_55="$fail_55 no-association: got '$out';"
  out="$(printf '%s' "$fx_av_one" | av_trust | jq -r "$(av_for claude/17-a other)" 2>&1)"
  [ "$out" = "$(printf 'none\nnone')" ] || fail_55="$fail_55 other-author: got '$out';"
  out="$(printf '%s' "$fx_av_two" | av_trust | jq -c '.comments[0] |= (. + {author: {login: "outsider"}, authorAssociation: "NONE"})' | jq -r "$(av_for claude/17-a)" 2>&1)"
  expected="$(printf 'https://example/c3\n<!-- harness-status: stage=verifier issue=17 outcome=pass retries=0 -->')"
  [ "$out" = "$expected" ] || fail_55="$fail_55 newer-untrusted-does-not-shadow: got '$out';"

  if [ -z "$fail_55" ]; then
    ok "5.5 archived-verdict --jq program: none/one/two(newest-wins) and author-trust fixtures all match"
  else
    bad "5.5 archived-verdict --jq program:$fail_55"
  fi

  # 5.6 — three branches on one issue: own verdict per branch, an absent branch, and the
  # prefix-collision guard (claude/17-slice-a must never resolve to claude/17-slice-ab's comment).
  fx_av_multi='{"comments":[{"url":"https://example/pa","createdAt":"2026-08-01T00:00:00Z","body":"<!-- verifier-verdict -->\n<!-- verifier-verdict-branch: claude/17-slice-a -->\n<!-- harness-status: stage=verifier issue=17 outcome=pass retries=0 -->"},{"url":"https://example/pab","createdAt":"2026-08-02T00:00:00Z","body":"<!-- verifier-verdict -->\n<!-- verifier-verdict-branch: claude/17-slice-ab -->\n<!-- harness-status: stage=verifier issue=17 outcome=pass retries=1 -->"},{"url":"https://example/pb","createdAt":"2026-08-03T00:00:00Z","body":"<!-- verifier-verdict -->\n<!-- verifier-verdict-branch: claude/17-slice-b -->\n<!-- harness-status: stage=verifier issue=17 outcome=pass retries=2 -->"}]}'

  fail_56=""
  out="$(printf '%s' "$fx_av_multi" | av_trust | jq -r "$(av_for claude/17-slice-a)" 2>&1)"
  expected="$(printf 'https://example/pa\n<!-- harness-status: stage=verifier issue=17 outcome=pass retries=0 -->')"
  [ "$out" = "$expected" ] || fail_56="$fail_56 slice-a (prefix-collision guard): got '$out';"

  out="$(printf '%s' "$fx_av_multi" | av_trust | jq -r "$(av_for claude/17-slice-b)" 2>&1)"
  expected="$(printf 'https://example/pb\n<!-- harness-status: stage=verifier issue=17 outcome=pass retries=2 -->')"
  [ "$out" = "$expected" ] || fail_56="$fail_56 slice-b: got '$out';"

  out="$(printf '%s' "$fx_av_multi" | av_trust | jq -r "$(av_for claude/17-slice-zz)" 2>&1)"
  expected="$(printf 'none\nnone')"
  [ "$out" = "$expected" ] || fail_56="$fail_56 slice-zz (absent branch): got '$out';"

  if [ -z "$fail_56" ]; then
    ok "5.6 archived-verdict --jq program: three branches on one issue each resolve to their own verdict, absent branch -> none/none, prefix-collision guard holds"
  else
    bad "5.6 archived-verdict --jq program:$fail_56"
  fi

  # 5.7 — writer<->checker round-trip: extract the key-line template skills/issue-implementer/
  # SKILL.md mandates writers emit, build a fixture comment from it, and prove the cycle skill's
  # --jq program selects it. A drift in the writer's key-line spelling would silently stop every
  # autonomous merge, which 4.19 alone (a prefix-only presence check) would not catch.
  impl="$root/skills/issue-implementer/SKILL.md"
  key_n="$(grep -c -- '<!-- verifier-verdict-branch:' "$impl")"
  key_tpl="$(grep -o '<!-- verifier-verdict-branch: [^`]*-->' "$impl" | head -1)"
  if [ "$key_n" != "1" ] || [ -z "$key_tpl" ]; then
    bad "5.7 writer/checker round-trip: expected exactly one verifier-verdict-branch key-line template in skills/issue-implementer/SKILL.md, found $key_n (extracted: '$key_tpl')"
  else
    key_line="$(printf '%s' "$key_tpl" | sed 's|claude/<number>-<slug>|claude/17-a|')"
    fx_av_writer='{"comments":[{"url":"https://example/w1","createdAt":"2026-08-04T00:00:00Z","body":"<!-- verifier-verdict -->\n'"$key_line"'\n<!-- harness-status: stage=verifier issue=17 outcome=pass retries=0 -->"}]}'
    out="$(printf '%s' "$fx_av_writer" | av_trust | jq -r "$(av_for claude/17-a)" 2>&1)"
    expected="$(printf 'https://example/w1\n<!-- harness-status: stage=verifier issue=17 outcome=pass retries=0 -->')"
    if [ "$out" = "$expected" ]; then
      ok "5.7 writer/checker round-trip: the writer's mandated key-line template resolves through the checker's --jq program"
    else
      bad "5.7 writer/checker round-trip: expected '$expected', got '$out'"
    fi
  fi
fi

# 5.8/5.9 — execute the merge floor's two PR-body jq needles (PROVENANCE_JQ, BODY_CONTAINS_JQ) out
# of bin/merge-floor.sh (the actual script lines, not copies of them) against literal offline
# fixtures. Read-only, offline: no files written, no gh call. Each fails loudly if its own
# extraction finds a wrong number of matching lines, an empty program, or a malformed one, rather
# than silently passing on nothing. $mf, $q, mf_const and mf_str are the 5.5-5.7 block's; reused
# as-is.

# --- 5.8: verdict-provenance needle (PROVENANCE_JQ) ---
vp_n="$(grep -c -- '^PROVENANCE_JQ=' "$mf")"
vp_prog="$(mf_const PROVENANCE_JQ)"
# vp_for N — the extracted verdict-provenance program with $n bound to N and $outcome to pass.
vp_for() { printf '%s as $n | "pass" as $outcome | %s' "$(mf_str "$1")" "$vp_prog"; }
# vp_fail_for N — the same, with $outcome bound to fail (the script's outcome=fail twin).
vp_fail_for() { printf '%s as $n | "fail" as $outcome | %s' "$(mf_str "$1")" "$vp_prog"; }

vp_ok=1
if [ "$vp_n" != "1" ]; then
  bad "5.8 verdict-provenance jq extraction: expected exactly one PROVENANCE_JQ= line in bin/merge-floor.sh, found $vp_n"
  vp_ok=0
elif [ -z "$vp_prog" ]; then
  bad "5.8 verdict-provenance --jq extraction: extracted program is empty"
  vp_ok=0
else
  case "$vp_prog" in
    '(.body'*) : ;;
    *)
      bad "5.8 verdict-provenance --jq extraction: extracted program does not start with (.body -- got: $vp_prog"
      vp_ok=0
      ;;
  esac
fi

if [ "$vp_ok" = "1" ]; then
  fx_vp_present='{"body":"some prose <!-- harness-status: stage=verifier issue=17 outcome=pass retries=0 --> more prose"}'
  fx_vp_extra='{"body":"prose <!-- harness-status: stage=verifier issue=17 outcome=pass retries=2 deploy=verified --> prose"}'
  fx_vp_longer='{"body":"prose <!-- harness-status: stage=verifier issue=17 outcome=passed retries=0 --> prose"}'
  fx_vp_fail='{"body":"prose <!-- harness-status: stage=verifier issue=17 outcome=fail retries=1 --> prose"}'
  fx_vp_prose='{"body":"verifier verdict: pass"}'
  fx_vp_other_issue='{"body":"prose <!-- harness-status: stage=verifier issue=18 outcome=pass retries=0 --> prose"}'
  fx_vp_null='{"body":null}'

  fail_58=""
  out="$(printf '%s' "$fx_vp_present" | jq -r "$(vp_for 17)" 2>&1)"
  [ "$out" = "true" ] || fail_58="$fail_58 present-fixture (pass-needle): got '$out';"

  out="$(printf '%s' "$fx_vp_present" | jq -r "$(vp_fail_for 17)" 2>&1)"
  [ "$out" = "false" ] || fail_58="$fail_58 present-fixture (fail-twin): got '$out';"

  out="$(printf '%s' "$fx_vp_extra" | jq -r "$(vp_for 17)" 2>&1)"
  [ "$out" = "true" ] || fail_58="$fail_58 extra-trailing-fields fixture: got '$out';"

  out="$(printf '%s' "$fx_vp_longer" | jq -r "$(vp_for 17)" 2>&1)"
  [ "$out" = "false" ] || fail_58="$fail_58 longer-outcome-token (outcome=passed) fixture: got '$out';"

  out="$(printf '%s' "$fx_vp_fail" | jq -r "$(vp_for 17)" 2>&1)"
  [ "$out" = "false" ] || fail_58="$fail_58 outcome=fail fixture (pass-needle): got '$out';"

  out="$(printf '%s' "$fx_vp_fail" | jq -r "$(vp_fail_for 17)" 2>&1)"
  [ "$out" = "true" ] || fail_58="$fail_58 outcome=fail fixture (fail-twin): got '$out';"

  out="$(printf '%s' "$fx_vp_prose" | jq -r "$(vp_for 17)" 2>&1)"
  [ "$out" = "false" ] || fail_58="$fail_58 prose-only fixture: got '$out';"

  out="$(printf '%s' "$fx_vp_other_issue" | jq -r "$(vp_for 17)" 2>&1)"
  [ "$out" = "false" ] || fail_58="$fail_58 different-issue fixture: got '$out';"

  out="$(printf '%s' "$fx_vp_null" | jq -r "$(vp_for 17)" 2>&1)"
  [ "$out" = "false" ] || fail_58="$fail_58 null-body fixture: got '$out';"

  if [ -z "$fail_58" ]; then
    ok "5.8 verdict-provenance --jq program: present, fail-twin, extra-trailing-fields, longer-outcome-token, outcome=fail, prose-only, different-issue and null-body fixtures all match"
  else
    bad "5.8 verdict-provenance --jq program:$fail_58"
  fi
fi

# --- 5.9: archived-verdict match needle (BODY_CONTAINS_JQ, the PR-body containment needle) ---
mn_n="$(grep -c -- '^BODY_CONTAINS_JQ=' "$mf")"
mn_prog="$(mf_const BODY_CONTAINS_JQ)"
# mn_for LINE — the extracted containment program with $needle bound to a literal status line.
mn_for() { printf '%s as $needle | %s' "$(mf_str "$1")" "$mn_prog"; }

mn_ok=1
if [ "$mn_n" != "1" ]; then
  bad "5.9 archived-verdict match jq extraction: expected exactly one BODY_CONTAINS_JQ= line in bin/merge-floor.sh, found $mn_n"
  mn_ok=0
elif [ -z "$mn_prog" ]; then
  bad "5.9 archived-verdict match --jq extraction: extracted program is empty"
  mn_ok=0
else
  case "$mn_prog" in
    '(.body'*) : ;;
    *)
      bad "5.9 archived-verdict match --jq extraction: extracted program does not start with (.body -- got: $mn_prog"
      mn_ok=0
      ;;
  esac
fi

if [ "$mn_ok" = "1" ]; then
  mn_line='<!-- harness-status: stage=verifier issue=17 outcome=pass retries=0 -->'
  fx_mn_present='{"body":"some prose\n'"$mn_line"'\nmore prose"}'
  fx_mn_retries='{"body":"some prose\n<!-- harness-status: stage=verifier issue=17 outcome=pass retries=1 -->\nmore prose"}'
  fx_mn_none='{"body":"no status line here"}'
  fx_mn_null='{"body":null}'

  fail_59=""
  out="$(printf '%s' "$fx_mn_present" | jq -r "$(mn_for "$mn_line")" 2>&1)"
  [ "$out" = "true" ] || fail_59="$fail_59 line-present fixture: got '$out';"

  out="$(printf '%s' "$fx_mn_retries" | jq -r "$(mn_for "$mn_line")" 2>&1)"
  [ "$out" = "false" ] || fail_59="$fail_59 retries-differ fixture: got '$out';"

  out="$(printf '%s' "$fx_mn_none" | jq -r "$(mn_for "$mn_line")" 2>&1)"
  [ "$out" = "false" ] || fail_59="$fail_59 no-status-line fixture: got '$out';"

  out="$(printf '%s' "$fx_mn_null" | jq -r "$(mn_for "$mn_line")" 2>&1)"
  [ "$out" = "false" ] || fail_59="$fail_59 null-body fixture: got '$out';"

  if [ -z "$fail_59" ]; then
    ok "5.9 archived-verdict match --jq program: line-present, retries-differ, no-status-line and null-body fixtures all match"
  else
    bad "5.9 archived-verdict match --jq program:$fail_59"
  fi
fi

# 5.11 — extract the planner's staleness de-dup --jq program out of skills/issue-planner/
# SKILL.md (#208, the step-4 plan-approved-and-stale pre-post guard) — the actual instruction
# text, not a copy of it — and execute it with jq against literal offline fixtures, plus a
# writer/checker round-trip on the staleness key-line template. Read-only, offline: no files
# written, no gh call. This pins the mechanism (program behaviour + the writer's key-line
# template agreeing with the checker's own needle), not that the orchestrating model actually
# runs the guard before posting, and not the ascending/comma-separated spelling of <prs> (prose,
# unpinnable under CLAUDE.md's machine-parsed-artifacts rule).
# skills/issue-planner/SKILL.md's only other `--json` occurrence bearing
# `comments` is `forge.sh issue view <number> --json number,title,body,url,labels,comments`, which does
# not match `--json comments --jq `, so the selection below is a plain positive match, exactly
# like 5.12's.
plan="$root/skills/issue-planner/SKILL.md"
stale_n="$(grep -cF -- '--json comments --jq ' "$plan")"
stale_line="$(grep -F -- '--json comments --jq ' "$plan" | head -1)"
stale_prog="$(printf '%s\n' "$stale_line" | sed -e "s/^.*--jq $q//" -e "s/$q | tr -d.*\$//")"

stale_extraction_ok=1
if [ "$stale_n" != "1" ]; then
  bad "5.11 staleness de-dup --jq extraction: expected exactly one '--json comments --jq ' line in skills/issue-planner/SKILL.md, found $stale_n"
  stale_extraction_ok=0
elif [ -z "$stale_prog" ]; then
  bad "5.11 staleness de-dup --jq extraction: extracted program is empty"
  stale_extraction_ok=0
else
  case "$stale_prog" in
    '[.comments[]'*) : ;;
    *)
      bad "5.11 staleness de-dup --jq extraction: extracted program does not start with [.comments[ -- got: $stale_prog"
      stale_extraction_ok=0
      ;;
  esac
fi

if [ "$stale_extraction_ok" = "1" ]; then
  # none / audit-marker-without-key / cross-marker-escalation-key / single-with-trailing-prose /
  # newest-wins-out-of-array-order / null-body / forged-key-from-a-NONE-author /
  # newer-keyless-comment-does-not-shadow fixtures.
  fx_stale_none='{"comments":[{"authorAssociation":"OWNER","createdAt":"2026-01-01T00:00:00Z","body":"no marker here at all"}]}'
  fx_stale_audit_no_key='{"comments":[{"authorAssociation":"OWNER","createdAt":"2026-01-01T00:00:00Z","body":"<!-- harness-audit -->\nStaleness note: PRs #12 and #14 merged after this plan and changed api/routes.py"}]}'
  fx_stale_cross='{"comments":[{"authorAssociation":"OWNER","createdAt":"2026-01-01T00:00:00Z","body":"<!-- harness-escalation -->\n<!-- harness-escalation-key: issue=7 stage=plan-revision reason=stalled-dispatch comments=none -->\nescalation: issue #7"}]}'
  fx_stale_one='{"comments":[{"authorAssociation":"OWNER","createdAt":"2026-01-01T00:00:00Z","body":"<!-- harness-audit -->\n<!-- harness-staleness: issue=7 prs=12,14 -->\nStaleness note: PRs #12 and #14 merged after this plan"}]}'
  fx_stale_two='{"comments":[{"authorAssociation":"OWNER","createdAt":"2026-01-05T00:00:00Z","body":"<!-- harness-audit -->\n<!-- harness-staleness: issue=7 prs=12,14,16 -->"},{"authorAssociation":"MEMBER","createdAt":"2026-01-01T00:00:00Z","body":"<!-- harness-audit -->\n<!-- harness-staleness: issue=7 prs=12,14 -->"}]}'
  fx_stale_null_body='{"comments":[{"authorAssociation":"OWNER","createdAt":"2026-01-01T00:00:00Z","body":null}]}'
  fx_stale_forged='{"comments":[{"authorAssociation":"NONE","createdAt":"2026-01-01T00:00:00Z","body":"<!-- harness-audit -->\n<!-- harness-staleness: issue=7 prs=12,14 -->"}]}'
  fx_stale_shadow='{"comments":[{"authorAssociation":"OWNER","createdAt":"2026-01-01T00:00:00Z","body":"<!-- harness-audit -->\n<!-- harness-staleness: issue=7 prs=12,14 -->"},{"authorAssociation":"OWNER","createdAt":"2026-02-01T00:00:00Z","body":"thanks, looking into it"}]}'

  fail_511=""
  out="$(printf '%s' "$fx_stale_none" | jq -r "$stale_prog" 2>&1)"
  [ "$out" = "none" ] || fail_511="$fail_511 none-fixture: got '$out';"

  out="$(printf '%s' "$fx_stale_audit_no_key" | jq -r "$stale_prog" 2>&1)"
  [ "$out" = "none" ] || fail_511="$fail_511 audit-marker-without-key fixture: got '$out';"

  out="$(printf '%s' "$fx_stale_cross" | jq -r "$stale_prog" 2>&1)"
  [ "$out" = "none" ] || fail_511="$fail_511 cross-marker-escalation-key fixture: got '$out';"

  out="$(printf '%s' "$fx_stale_one" | jq -r "$stale_prog" 2>&1)"
  expected='<!-- harness-staleness: issue=7 prs=12,14 -->'
  [ "$out" = "$expected" ] || fail_511="$fail_511 single-with-trailing-prose fixture: got '$out';"

  out="$(printf '%s' "$fx_stale_two" | jq -r "$stale_prog" 2>&1)"
  expected='<!-- harness-staleness: issue=7 prs=12,14,16 -->'
  [ "$out" = "$expected" ] || fail_511="$fail_511 newest-wins-out-of-array-order fixture: got '$out';"

  out="$(printf '%s' "$fx_stale_null_body" | jq -r "$stale_prog" 2>&1)"
  [ "$out" = "none" ] || fail_511="$fail_511 null-body fixture: got '$out';"

  out="$(printf '%s' "$fx_stale_forged" | jq -r "$stale_prog" 2>&1)"
  [ "$out" = "none" ] || fail_511="$fail_511 forged-key-from-NONE-author fixture: got '$out';"

  out="$(printf '%s' "$fx_stale_shadow" | jq -r "$stale_prog" 2>&1)"
  expected='<!-- harness-staleness: issue=7 prs=12,14 -->'
  [ "$out" = "$expected" ] || fail_511="$fail_511 newer-keyless-comment-does-not-shadow fixture: got '$out';"

  # writer/checker round-trip: exactly one harness-staleness key-line template in the file, the
  # program's own startswith() needle is a prefix of it, and a fixture comment built from the
  # substituted template resolves through the program to exactly that line.
  stale_key_n="$(grep -c -- '<!-- harness-staleness: issue=' "$plan")"
  stale_key_tpl="$(grep -o '<!-- harness-staleness: [^`]*-->' "$plan" | head -1)"
  stale_needle="$(printf '%s' "$stale_prog" | sed -nE 's/.*startswith\("([^"]*)"\).*/\1/p')"
  if [ "$stale_key_n" != "1" ] || [ -z "$stale_key_tpl" ]; then
    fail_511="$fail_511 round-trip: expected exactly one harness-staleness key-line template in skills/issue-planner/SKILL.md, found $stale_key_n (extracted: '$stale_key_tpl');"
  elif [ -z "$stale_needle" ]; then
    fail_511="$fail_511 round-trip: could not extract a startswith() needle from the staleness program;"
  else
    case "$stale_key_tpl" in
      "$stale_needle"*) : ;;
      *) fail_511="$fail_511 round-trip: key-line template '$stale_key_tpl' does not start with the program's own needle '$stale_needle';" ;;
    esac
    stale_key_line="$(printf '%s' "$stale_key_tpl" | sed -e 's/<n>/7/' -e 's/<prs>/12,14/')"
    fx_stale_writer='{"comments":[{"authorAssociation":"OWNER","createdAt":"2026-01-01T00:00:00Z","body":"<!-- harness-audit -->\n'"$stale_key_line"'\nStaleness note"}]}'
    out="$(printf '%s' "$fx_stale_writer" | jq -r "$stale_prog" 2>&1)"
    [ "$out" = "$stale_key_line" ] || fail_511="$fail_511 round-trip: expected '$stale_key_line', got '$out';"
  fi

  if [ -z "$fail_511" ]; then
    ok "5.11 staleness de-dup --jq program (#208): none/audit-marker-without-key/cross-marker-escalation-key/single-with-trailing-prose/newest-wins/null-body/forged-NONE-key/newer-keyless-comment-does-not-shadow fixtures all match, and the writer's key-line template round-trips through the checker's own needle"
  else
    bad "5.11 staleness de-dup --jq program:$fail_511"
  fi
fi

# 5.12 — extract the implementer's unknown-verdict hold de-dup --jq program out of
# skills/issue-implementer/SKILL.md (#222, the step 2a/2e unknown-verdict pre-post guard) — the
# actual instruction text, not a copy of it — and execute it with jq against literal offline
# fixtures, plus a writer/checker round-trip on the hold key-line template. Read-only, offline: no
# files written, no gh call. This pins the mechanism (program behaviour + the writer's key-line
# template agreeing with the checker's own needle), not that the orchestrating model actually
# runs the guard before posting, and not the <reason>/<ids> spelling rules (prose, unpinnable
# under CLAUDE.md's machine-parsed-artifacts rule) — the same limits 5.11's comment states.
# skills/issue-implementer/SKILL.md currently carries no other `--json comments --jq `
# line (its other `--json` occurrences, such as `forge.sh issue view <number> --json
# number,title,body,url,comments`, do not spell `--json comments --jq `), so a plain positive
# `grep -F -- '--json comments --jq '` selects the new guard line with exactly one match; a wrong
# count, an empty extraction, or a program not starting with `[.comments[` all FAIL loudly rather
# than skip. A fresh file variable is used rather than reusing $impl (assigned only inside
# 5.5-5.7's extraction_ok block, unset here under set -u); $q (assigned at top level, above) is
# safe to reuse.
hold_file="$root/skills/issue-implementer/SKILL.md"
hold_n="$(grep -cF -- '--json comments --jq ' "$hold_file")"
hold_line="$(grep -F -- '--json comments --jq ' "$hold_file" | head -1)"
hold_prog="$(printf '%s\n' "$hold_line" | sed -e "s/^.*--jq $q//" -e "s/$q | tr -d.*\$//")"

hold_extraction_ok=1
if [ "$hold_n" != "1" ]; then
  bad "5.12 hold de-dup --jq extraction: expected exactly one '--json comments --jq ' line in skills/issue-implementer/SKILL.md, found $hold_n"
  hold_extraction_ok=0
elif [ -z "$hold_prog" ]; then
  bad "5.12 hold de-dup --jq extraction: extracted program is empty"
  hold_extraction_ok=0
else
  case "$hold_prog" in
    '[.comments[]'*) : ;;
    *)
      bad "5.12 hold de-dup --jq extraction: extracted program does not start with [.comments[ -- got: $hold_prog"
      hold_extraction_ok=0
      ;;
  esac
fi

if [ "$hold_extraction_ok" = "1" ]; then
  # none / audit-comment-without-key / cross-marker-staleness-key / single-with-trailing-prose /
  # newest-wins-out-of-array-order / null-body / forged-key-from-a-NONE-author /
  # newer-keyless-comment-does-not-shadow-hold fixtures.
  fx_hold_none='{"comments":[{"authorAssociation":"OWNER","createdAt":"2026-01-01T00:00:00Z","body":"no marker here at all"}]}'
  fx_hold_audit_no_key='{"comments":[{"authorAssociation":"OWNER","createdAt":"2026-01-01T00:00:00Z","body":"<!-- harness-audit -->\nan API call failed; no labels changed, issue stays queued"}]}'
  fx_hold_cross='{"comments":[{"authorAssociation":"OWNER","createdAt":"2026-01-01T00:00:00Z","body":"<!-- harness-audit -->\n<!-- harness-staleness: issue=7 prs=12,14 -->\nStaleness note"}]}'
  fx_hold_one='{"comments":[{"authorAssociation":"OWNER","createdAt":"2026-01-01T00:00:00Z","body":"<!-- harness-audit -->\n<!-- harness-hold: issue=7 stage=2a reason=approval-unreadable comments=none -->\nan API call failed"}]}'
  fx_hold_two='{"comments":[{"authorAssociation":"OWNER","createdAt":"2026-01-05T00:00:00Z","body":"<!-- harness-audit -->\n<!-- harness-hold: issue=7 stage=2e reason=approval-unreadable comments=none -->"},{"authorAssociation":"MEMBER","createdAt":"2026-01-01T00:00:00Z","body":"<!-- harness-audit -->\n<!-- harness-hold: issue=7 stage=2a reason=approval-unreadable comments=none -->"}]}'
  fx_hold_null_body='{"comments":[{"authorAssociation":"OWNER","createdAt":"2026-01-01T00:00:00Z","body":null}]}'
  fx_hold_forged='{"comments":[{"authorAssociation":"NONE","createdAt":"2026-01-01T00:00:00Z","body":"<!-- harness-audit -->\n<!-- harness-hold: issue=7 stage=2a reason=approval-unreadable comments=none -->"}]}'
  fx_hold_shadow='{"comments":[{"authorAssociation":"OWNER","createdAt":"2026-01-01T00:00:00Z","body":"<!-- harness-audit -->\n<!-- harness-hold: issue=7 stage=2a reason=approval-unreadable comments=none -->"},{"authorAssociation":"OWNER","createdAt":"2026-02-01T00:00:00Z","body":"thanks, looking into it"}]}'

  fail_512=""
  out="$(printf '%s' "$fx_hold_none" | jq -r "$hold_prog" 2>&1)"
  [ "$out" = "none" ] || fail_512="$fail_512 none-fixture: got '$out';"

  out="$(printf '%s' "$fx_hold_audit_no_key" | jq -r "$hold_prog" 2>&1)"
  [ "$out" = "none" ] || fail_512="$fail_512 audit-comment-without-key fixture: got '$out';"

  out="$(printf '%s' "$fx_hold_cross" | jq -r "$hold_prog" 2>&1)"
  [ "$out" = "none" ] || fail_512="$fail_512 cross-marker-staleness-key fixture: got '$out';"

  out="$(printf '%s' "$fx_hold_one" | jq -r "$hold_prog" 2>&1)"
  expected='<!-- harness-hold: issue=7 stage=2a reason=approval-unreadable comments=none -->'
  [ "$out" = "$expected" ] || fail_512="$fail_512 single-with-trailing-prose fixture: got '$out';"

  out="$(printf '%s' "$fx_hold_two" | jq -r "$hold_prog" 2>&1)"
  expected='<!-- harness-hold: issue=7 stage=2e reason=approval-unreadable comments=none -->'
  [ "$out" = "$expected" ] || fail_512="$fail_512 newest-wins-out-of-array-order fixture: got '$out';"

  out="$(printf '%s' "$fx_hold_null_body" | jq -r "$hold_prog" 2>&1)"
  [ "$out" = "none" ] || fail_512="$fail_512 null-body fixture: got '$out';"

  out="$(printf '%s' "$fx_hold_forged" | jq -r "$hold_prog" 2>&1)"
  [ "$out" = "none" ] || fail_512="$fail_512 forged-key-from-NONE-author fixture: got '$out';"

  out="$(printf '%s' "$fx_hold_shadow" | jq -r "$hold_prog" 2>&1)"
  expected='<!-- harness-hold: issue=7 stage=2a reason=approval-unreadable comments=none -->'
  [ "$out" = "$expected" ] || fail_512="$fail_512 newer-keyless-comment-does-not-shadow-hold fixture: got '$out';"

  # writer/checker round-trip: exactly one harness-hold key-line template in the file, the
  # program's own startswith() needle is a prefix of it, and a fixture comment built from the
  # substituted template resolves through the program to exactly that line.
  hold_key_n="$(grep -c -- '<!-- harness-hold: issue=' "$hold_file")"
  hold_key_tpl="$(grep -o '<!-- harness-hold: [^`]*-->' "$hold_file" | head -1)"
  hold_needle="$(printf '%s' "$hold_prog" | sed -nE 's/.*startswith\("([^"]*)"\).*/\1/p')"
  if [ "$hold_key_n" != "1" ] || [ -z "$hold_key_tpl" ]; then
    fail_512="$fail_512 round-trip: expected exactly one harness-hold key-line template in skills/issue-implementer/SKILL.md, found $hold_key_n (extracted: '$hold_key_tpl');"
  elif [ -z "$hold_needle" ]; then
    fail_512="$fail_512 round-trip: could not extract a startswith() needle from the hold program;"
  else
    case "$hold_key_tpl" in
      "$hold_needle"*) : ;;
      *) fail_512="$fail_512 round-trip: key-line template '$hold_key_tpl' does not start with the program's own needle '$hold_needle';" ;;
    esac
    hold_key_line="$(printf '%s' "$hold_key_tpl" | sed -e 's/<n>/7/' -e 's/<stage>/2a/' -e 's/<reason>/approval-unreadable/' -e 's/<ids>/none/')"
    fx_hold_writer='{"comments":[{"authorAssociation":"OWNER","createdAt":"2026-01-01T00:00:00Z","body":"<!-- harness-audit -->\n'"$hold_key_line"'\nan API call failed"}]}'
    out="$(printf '%s' "$fx_hold_writer" | jq -r "$hold_prog" 2>&1)"
    [ "$out" = "$hold_key_line" ] || fail_512="$fail_512 round-trip: expected '$hold_key_line', got '$out';"
  fi

  if [ -z "$fail_512" ]; then
    ok "5.12 hold de-dup --jq program (#222): none/audit-without-key/cross-marker-staleness-key/single-with-trailing-prose/newest-wins/null-body/forged-NONE-key/newer-keyless-comment-does-not-shadow-hold fixtures all match, and the writer's key-line template round-trips through the checker's own needle"
  else
    bad "5.12 hold de-dup --jq program:$fail_512"
  fi
fi

# 5.13 (#233) — executes bin/reconcile-ledger.sh (reusing $rl and the empty-queue
# $empty_status_fixture from 5.3/5.4 above) against literal offline status-line fixtures covering
# every accepted form of the new harness= trailing field and the one rejected form (not just that
# the two literals agree, which 4.37 already covers): a planner line with a trailing harness= and
# no deploy=; a merge line with both deploy= and harness=; both legacy forms with neither field —
# each of the four extracts to a clean record with no discrepancy, exit 0 — and a planner line
# with an unrecognised trailing token, which must still die loudly with "malformed harness-status
# line" and exit 2 rather than being silently accepted as a fifth harness-style field. This does
# NOT pin the ladder's most-specific-first ORDERING — that ordering is not load-bearing (see the
# comment above the sed ladder in bin/reconcile-ledger.sh): swapping the both-fields and
# deploy-only passes leaves all four fixtures below parsing identically and the gate green
# (measured).
fail_513=""

out="$(bash "$rl" <(printf '%s\n' '<!-- harness-status: stage=planner issue=17 outcome=plan-posted retries=0 harness=2.7.0 -->') \
                  <(printf '%s' "$empty_status_fixture") 2>&1)"; rc=$?
[ -z "$out" ] && [ "$rc" -eq 0 ] || fail_513="$fail_513 harness-only planner line: expected silence/rc=0, got rc=$rc output='$out';"

out="$(bash "$rl" <(printf '%s\n' '<!-- harness-status: stage=merge issue=17 outcome=merged retries=0 deploy=verified harness=2.7.0 -->') \
                  <(printf '%s' "$empty_status_fixture") 2>&1)"; rc=$?
[ -z "$out" ] && [ "$rc" -eq 0 ] || fail_513="$fail_513 deploy+harness merge line: expected silence/rc=0, got rc=$rc output='$out';"

out="$(bash "$rl" <(printf '%s\n' '<!-- harness-status: stage=planner issue=17 outcome=plan-posted retries=0 -->') \
                  <(printf '%s' "$empty_status_fixture") 2>&1)"; rc=$?
[ -z "$out" ] && [ "$rc" -eq 0 ] || fail_513="$fail_513 legacy planner line (no harness=): expected silence/rc=0, got rc=$rc output='$out';"

out="$(bash "$rl" <(printf '%s\n' '<!-- harness-status: stage=merge issue=17 outcome=merged retries=0 deploy=verified -->') \
                  <(printf '%s' "$empty_status_fixture") 2>&1)"; rc=$?
[ -z "$out" ] && [ "$rc" -eq 0 ] || fail_513="$fail_513 legacy merge line with deploy= only: expected silence/rc=0, got rc=$rc output='$out';"

out="$(bash "$rl" <(printf '%s\n' '<!-- harness-status: stage=planner issue=17 outcome=plan-posted retries=0 bogus=1 -->') \
                  <(printf '%s' "$empty_status_fixture") 2>&1)"; rc=$?
if [ "$rc" -ne 2 ] || ! grep -qF -- "malformed harness-status line" <<<"$out"; then
  fail_513="$fail_513 unrecognised trailing token 'bogus=1': expected rc=2 and 'malformed harness-status line' on stderr, got rc=$rc output='$out';"
fi

if [ -z "$fail_513" ]; then
  ok "5.13 reconcile-ledger.sh's four-pass sed ladder: harness-only, deploy+harness, and both legacy forms all parse cleanly; an unrecognised trailing token still dies"
else
  bad "5.13 reconcile-ledger.sh harness-field sed ladder:$fail_513"
fi

# 5.14 (#298) — executes bin/reconcile-ledger.sh (reusing $rl and $empty_status_fixture from
# above) against literal offline status-JSON fixtures pinning the new degraded/degraded_reasons
# read: a document carrying neither key still reconciles exactly as before — the regression
# ledger this control uses (a seed record for an issue the live queue no longer holds) produces no
# per-issue discrepancy of its own either, so a spurious "degraded" line would be the ONLY thing
# that could make this fail (c0); every degraded_reasons entry that does NOT start with "status."
# produces its own "degraded issue=- bucket=- stage=-" line, in document order (c1, c2); every
# "status."-prefixed entry is filtered out and never refuses on its own, whether it's the only
# entry (c3) or mixed with a refusing one (c4); a degraded:true document with no reasons at all
# backstops to one "unspecified" line rather than silence (c5); a degraded line never cuts the
# per-issue comparison short — it prints before, not instead of, a genuine stage-skipped
# discrepancy (c6); a non-array degraded_reasons dies loudly with exit 2 rather than being
# silently accepted or crashing some other way (c7); an empty-string reason still refuses as
# exactly one non-empty line, rendered with a visible placeholder rather than being silently
# dropped as a blank line (c8); a reason carrying an embedded newline renders on one
# newline-escaped line rather than splitting into two (c9); a reason that is a single NUL byte
# still refuses as one non-empty line, rendered as its own JSON escape rather than a blank line a
# raw byte would silently collapse to in a bash command substitution (c10); and a NUL-only reason
# mixed with a genuine "planning." reason still produces exactly two lines in document order,
# neither swallowing the other (c11) — c8 through c11 all pin that a refusing entry is NEVER
# silently dropped or fragmented, for every character class that can appear in one. Refusal
# sub-checks (c1, c2, c4, c5, c6, c8, c9, c10, c11) capture stdout ONLY (2>/dev/null) so a degraded
# line printed to stderr instead of stdout would be caught; c0, c3, and c7 capture the merged
# stream (c0 and c3 are silence/rc checks — a spurious warn on either stream would fail them; c7
# greps a stderr substring out of the combined text). This file itself never contains a raw NUL or
# other control byte: c10/c11's fixture and expected-output literals are built from `nulesc`, a
# bash variable holding the six-character JSON escape text for NUL (\u0000), never the byte
# itself — jq decodes that escape into a real NUL only inside its own process when parsing the
# fixture, and escline re-encodes it back to the identical escape text on output (see
# bin/reconcile-ledger.sh's own comment above escline).
fail_514=""

out="$(bash "$rl" <(printf '%s\n' '17 seed ready_to_implement 0') \
                  <(printf '%s' "$empty_status_fixture") 2>&1)"; rc=$?
[ -z "$out" ] && [ "$rc" -eq 0 ] || fail_514="$fail_514 c0 (no degraded/degraded_reasons keys, a seeded-but-not-live-queued issue reconciles clean without the marker): expected silence/rc=0, got rc=$rc output='$out';"

d_514_1='{"harness_will_handle":{"unplanned":[],"in_revision":[],"ready_to_implement":[]},"waiting_on_human":{"plans_to_review":[],"prs_to_review":[],"blocked":[]},"counts":{},"degraded":true,"degraded_reasons":["implementation.ready_query_unavailable"]}'
expected='degraded issue=- bucket=- stage=-: harness-status.sh marked its live read degraded (implementation.ready_query_unavailable) — a query failed closed, so this reconciliation cannot confirm every queued issue is accounted for'
out="$(bash "$rl" <(printf '%s\n' '17 seed ready_to_implement 0') <(printf '%s' "$d_514_1") 2>/dev/null)"; rc=$?
[ "$out" = "$expected" ] && [ "$rc" -eq 1 ] || fail_514="$fail_514 c1 (one non-status. reason): expected the exact degraded line and rc=1, got rc=$rc output='$out';"

d_514_2='{"harness_will_handle":{"unplanned":[],"in_revision":[],"ready_to_implement":[]},"waiting_on_human":{"plans_to_review":[],"prs_to_review":[],"blocked":[]},"counts":{},"degraded":true,"degraded_reasons":["planning.initial_query_unavailable","implementation.ready_query_unavailable"]}'
expected="$(printf '%s\n%s' \
  'degraded issue=- bucket=- stage=-: harness-status.sh marked its live read degraded (planning.initial_query_unavailable) — a query failed closed, so this reconciliation cannot confirm every queued issue is accounted for' \
  'degraded issue=- bucket=- stage=-: harness-status.sh marked its live read degraded (implementation.ready_query_unavailable) — a query failed closed, so this reconciliation cannot confirm every queued issue is accounted for')"
out="$(bash "$rl" <(printf '%s\n' '17 seed ready_to_implement 0') <(printf '%s' "$d_514_2") 2>/dev/null)"; rc=$?
[ "$out" = "$expected" ] && [ "$rc" -eq 1 ] || fail_514="$fail_514 c2 (two non-status. reasons, document order): expected two lines in order and rc=1, got rc=$rc output='$out';"

d_514_3='{"harness_will_handle":{"unplanned":[],"in_revision":[],"ready_to_implement":[]},"waiting_on_human":{"plans_to_review":[],"prs_to_review":[],"blocked":[]},"counts":{},"degraded":true,"degraded_reasons":["status.prs_query_unavailable"]}'
out="$(bash "$rl" <(printf '%s\n' '17 seed ready_to_implement 0') <(printf '%s' "$d_514_3") 2>&1)"; rc=$?
[ -z "$out" ] && [ "$rc" -eq 0 ] || fail_514="$fail_514 c3 (status.-only reasons never refuse alone): expected silence/rc=0, got rc=$rc output='$out';"

d_514_4='{"harness_will_handle":{"unplanned":[],"in_revision":[],"ready_to_implement":[]},"waiting_on_human":{"plans_to_review":[],"prs_to_review":[],"blocked":[]},"counts":{},"degraded":true,"degraded_reasons":["status.proposed_query_unavailable","planning.initial_query_unavailable"]}'
expected='degraded issue=- bucket=- stage=-: harness-status.sh marked its live read degraded (planning.initial_query_unavailable) — a query failed closed, so this reconciliation cannot confirm every queued issue is accounted for'
out="$(bash "$rl" <(printf '%s\n' '17 seed ready_to_implement 0') <(printf '%s' "$d_514_4") 2>/dev/null)"; rc=$?
[ "$out" = "$expected" ] && [ "$rc" -eq 1 ] || fail_514="$fail_514 c4 (mixed status.+planning., per-element filtering): expected exactly one line naming the planning reason and rc=1, got rc=$rc output='$out';"

d_514_5='{"harness_will_handle":{"unplanned":[],"in_revision":[],"ready_to_implement":[]},"waiting_on_human":{"plans_to_review":[],"prs_to_review":[],"blocked":[]},"counts":{},"degraded":true,"degraded_reasons":[]}'
expected='degraded issue=- bucket=- stage=-: harness-status.sh marked its live read degraded (unspecified) — a query failed closed, so this reconciliation cannot confirm every queued issue is accounted for'
out="$(bash "$rl" <(printf '%s\n' '17 seed ready_to_implement 0') <(printf '%s' "$d_514_5") 2>/dev/null)"; rc=$?
[ "$out" = "$expected" ] && [ "$rc" -eq 1 ] || fail_514="$fail_514 c5 (degraded true, reasons empty -> unspecified backstop): expected the unspecified line and rc=1, got rc=$rc output='$out';"

d_514_6='{"harness_will_handle":{"unplanned":[],"in_revision":[],"ready_to_implement":[{"number":17,"title":"t","url":"u"}]},"waiting_on_human":{"plans_to_review":[],"prs_to_review":[],"blocked":[]},"counts":{},"degraded":true,"degraded_reasons":["planning.initial_query_unavailable"]}'
expected="$(printf '%s\n%s' \
  'degraded issue=- bucket=- stage=-: harness-status.sh marked its live read degraded (planning.initial_query_unavailable) — a query failed closed, so this reconciliation cannot confirm every queued issue is accounted for' \
  'stage-skipped issue=17 bucket=ready_to_implement stage=implementer: still queued for this stage and the ledger records no outcome for it')"
out="$(bash "$rl" <(printf '%s\n' '17 seed ready_to_implement 0') <(printf '%s' "$d_514_6") 2>/dev/null)"; rc=$?
[ "$out" = "$expected" ] && [ "$rc" -eq 1 ] || fail_514="$fail_514 c6 (degraded line first, per-issue comparison still runs): expected the degraded line then the exact 5.2 stage-skipped line and rc=1, got rc=$rc output='$out';"

d_514_7='{"harness_will_handle":{"unplanned":[],"in_revision":[],"ready_to_implement":[]},"waiting_on_human":{"plans_to_review":[],"prs_to_review":[],"blocked":[]},"counts":{},"degraded_reasons":"planning.x"}'
out="$(bash "$rl" <(printf '%s\n' '17 seed ready_to_implement 0') <(printf '%s' "$d_514_7") 2>&1)"; rc=$?
if [ "$rc" -ne 2 ] || ! grep -qF -- "malformed degraded_reasons" <<<"$out"; then
  fail_514="$fail_514 c7 (non-array degraded_reasons dies loudly): expected rc=2 and 'malformed degraded_reasons' on stderr, got rc=$rc output='$out';"
fi

d_514_8='{"harness_will_handle":{"unplanned":[],"in_revision":[],"ready_to_implement":[]},"waiting_on_human":{"plans_to_review":[],"prs_to_review":[],"blocked":[]},"counts":{},"degraded":true,"degraded_reasons":[""]}'
expected='degraded issue=- bucket=- stage=-: harness-status.sh marked its live read degraded ((empty reason)) — a query failed closed, so this reconciliation cannot confirm every queued issue is accounted for'
out="$(bash "$rl" <(printf '%s\n' '17 seed ready_to_implement 0') <(printf '%s' "$d_514_8") 2>/dev/null)"; rc=$?
[ "$out" = "$expected" ] && [ "$rc" -eq 1 ] || fail_514="$fail_514 c8 (an empty-string reason still refuses as exactly one non-empty line, never a silently-dropped blank line): expected the placeholder line and rc=1, got rc=$rc output='$out';"

d_514_9='{"harness_will_handle":{"unplanned":[],"in_revision":[],"ready_to_implement":[]},"waiting_on_human":{"plans_to_review":[],"prs_to_review":[],"blocked":[]},"counts":{},"degraded":true,"degraded_reasons":["planning.a\nb"]}'
expected='degraded issue=- bucket=- stage=-: harness-status.sh marked its live read degraded (planning.a\nb) — a query failed closed, so this reconciliation cannot confirm every queued issue is accounted for'
out="$(bash "$rl" <(printf '%s\n' '17 seed ready_to_implement 0') <(printf '%s' "$d_514_9") 2>/dev/null)"; rc=$?
[ "$out" = "$expected" ] && [ "$rc" -eq 1 ] || fail_514="$fail_514 c9 (an embedded-newline reason renders on one newline-escaped line, never silently split into two): expected the one escaped line and rc=1, got rc=$rc output='$out';"

# nulesc holds the literal six-character JSON escape for NUL, used by c10/c11 below to build a
# NUL-only degraded_reasons entry without this file ever containing a raw NUL byte.
nulesc='\u0000'
d_514_10='{"harness_will_handle":{"unplanned":[],"in_revision":[],"ready_to_implement":[]},"waiting_on_human":{"plans_to_review":[],"prs_to_review":[],"blocked":[]},"counts":{},"degraded":true,"degraded_reasons":["'"$nulesc"'"]}'
expected="degraded issue=- bucket=- stage=-: harness-status.sh marked its live read degraded ($nulesc) — a query failed closed, so this reconciliation cannot confirm every queued issue is accounted for"
out="$(bash "$rl" <(printf '%s\n' '17 seed ready_to_implement 0') <(printf '%s' "$d_514_10") 2>/dev/null)"; rc=$?
[ "$out" = "$expected" ] && [ "$rc" -eq 1 ] || fail_514="$fail_514 c10 (a NUL-only reason still refuses as exactly one non-empty line, rendered as its JSON escape rather than a silently-dropped blank line): expected the escaped line and rc=1, got rc=$rc output='$out';"

d_514_11='{"harness_will_handle":{"unplanned":[],"in_revision":[],"ready_to_implement":[]},"waiting_on_human":{"plans_to_review":[],"prs_to_review":[],"blocked":[]},"counts":{},"degraded":true,"degraded_reasons":["planning.x","'"$nulesc"'"]}'
expected="$(printf '%s\n%s' \
  'degraded issue=- bucket=- stage=-: harness-status.sh marked its live read degraded (planning.x) — a query failed closed, so this reconciliation cannot confirm every queued issue is accounted for' \
  "degraded issue=- bucket=- stage=-: harness-status.sh marked its live read degraded ($nulesc) — a query failed closed, so this reconciliation cannot confirm every queued issue is accounted for")"
out="$(bash "$rl" <(printf '%s\n' '17 seed ready_to_implement 0') <(printf '%s' "$d_514_11") 2>/dev/null)"; rc=$?
[ "$out" = "$expected" ] && [ "$rc" -eq 1 ] || fail_514="$fail_514 c11 (a mixed planning. and NUL-only reason list: exactly two lines in document order, the NUL entry rendered as its escape rather than dropped or merged): expected two lines and rc=1, got rc=$rc output='$out';"

if [ -z "$fail_514" ]; then
  ok "5.14 reconcile-ledger.sh reads degraded/degraded_reasons: a keyless document is unaffected, every non-status. reason refuses in document order, every status.-prefixed reason is filtered out and never refuses alone, an empty-reasons degraded:true document backstops to 'unspecified', a degraded line never cuts the per-issue comparison short, a non-array degraded_reasons dies with exit 2, and an empty-string, embedded-newline, or NUL-only reason (alone or mixed with a genuine reason) still refuses as exactly one non-empty escaped line per entry"
else
  bad "5.14 reconcile-ledger.sh degraded/degraded_reasons read:$fail_514"
fi

# 5.15 — extract the lesson-append carve-out's files-check jq program (LESSONS_FILES_JQ, #307)
# out of bin/merge-floor.sh — the actual script text, not a copy of it — and execute it with jq
# against literal offline fixtures. Read-only, offline: no files written, no gh call. Fails
# loudly if its own extraction finds a wrong number of matching lines, an empty program, or a
# malformed one, rather than silently passing on nothing. $mf and mf_const are the 5.5-5.7
# block's; reused as-is.
lac_n="$(grep -c -- '^LESSONS_FILES_JQ=' "$mf")"
lac_prog="$(mf_const LESSONS_FILES_JQ)"

lac_ok=1
if [ "$lac_n" != "1" ]; then
  bad "5.15 lesson-append carve-out files-check jq extraction: expected exactly one LESSONS_FILES_JQ= line in bin/merge-floor.sh, found $lac_n"
  lac_ok=0
elif [ -z "$lac_prog" ]; then
  bad "5.15 lesson-append carve-out files-check --jq extraction: extracted program is empty"
  lac_ok=0
else
  case "$lac_prog" in
    '[.files[]'*) : ;;
    *)
      bad "5.15 lesson-append carve-out files-check --jq extraction: extracted program does not start with [.files[] -- got: $lac_prog"
      lac_ok=0
      ;;
  esac
fi

if [ "$lac_ok" = "1" ]; then
  fx0='{"changedFiles":2,"files":[{"path":".claude/LESSONS.md","changeType":"MODIFIED","additions":9,"deletions":0},{"path":"bin/x.sh","changeType":"MODIFIED","additions":3,"deletions":1}]}'
  fx1='{"changedFiles":1,"files":[{"path":".claude/LESSONS.md","changeType":"ADDED","additions":8,"deletions":0}]}'
  fx2='{"changedFiles":3,"files":[{"path":".claude/LESSONS.md","changeType":"MODIFIED","additions":9,"deletions":0},{"path":"bin/x.sh","changeType":"MODIFIED","additions":3,"deletions":1}]}'
  fx3='{"changedFiles":3,"files":[{"path":".claude/LESSONS.md","changeType":"MODIFIED","additions":9,"deletions":0},{"path":"bin/x.sh","changeType":"MODIFIED","additions":3,"deletions":1},{"path":"docs/y.md","changeType":"RENAMED","additions":0,"deletions":0}]}'
  fx4='{"changedFiles":3,"files":[{"path":".claude/LESSONS.md","changeType":"MODIFIED","additions":9,"deletions":0},{"path":"bin/x.sh","changeType":"MODIFIED","additions":3,"deletions":1},{"path":".claude/settings.json","changeType":"MODIFIED","additions":1,"deletions":0}]}'
  fx5='{"changedFiles":3,"files":[{"path":".claude/LESSONS.md","changeType":"MODIFIED","additions":9,"deletions":0},{"path":"bin/x.sh","changeType":"MODIFIED","additions":3,"deletions":1},{"path":".Claude/settings.json","changeType":"ADDED","additions":2,"deletions":0}]}'
  fx6='{"changedFiles":1,"files":[{"path":".claude/lessons.md","changeType":"MODIFIED","additions":9,"deletions":0}]}'
  fx7='{"changedFiles":1,"files":[{"path":"bin/x.sh","changeType":"MODIFIED","additions":3,"deletions":1}]}'
  fx8='{"changedFiles":2,"files":[{"path":".claude/LESSONS.md","changeType":"MODIFIED","additions":9,"deletions":1},{"path":"bin/x.sh","changeType":"MODIFIED","additions":3,"deletions":1}]}'
  fx9='{"changedFiles":2,"files":[{"path":".claude/LESSONS.md","changeType":"CHANGED","additions":9,"deletions":0},{"path":"bin/x.sh","changeType":"MODIFIED","additions":3,"deletions":1}]}'
  fx10='{"changedFiles":2,"files":[{"path":".claude/LESSONS.md","changeType":"MODIFIED","additions":0,"deletions":0},{"path":"bin/x.sh","changeType":"MODIFIED","additions":3,"deletions":1}]}'
  fx11='{"changedFiles":2,"files":[{"path":".claude/LESSONS.md","changeType":"MODIFIED","additions":40,"deletions":0},{"path":"bin/x.sh","changeType":"MODIFIED","additions":3,"deletions":1}]}'
  fx12='{"changedFiles":2,"files":[{"path":".claude/LESSONS.md","changeType":"MODIFIED","additions":41,"deletions":0},{"path":"bin/x.sh","changeType":"MODIFIED","additions":3,"deletions":1}]}'
  # F13-F16 each make two ADJACENT precedence clauses true at once, so the verdict token pins
  # which clause wins first -- swapping either clause's order in the program flips the output
  # (measured; #307 kickback finding 2).
  fx13='{"changedFiles":4,"files":[{"path":".claude/LESSONS.md","changeType":"MODIFIED","additions":9,"deletions":0},{"path":"bin/x.sh","changeType":"MODIFIED","additions":3,"deletions":1},{"path":"docs/y.md","changeType":"RENAMED","additions":0,"deletions":0}]}'
  fx14='{"changedFiles":4,"files":[{"path":".claude/LESSONS.md","changeType":"MODIFIED","additions":9,"deletions":0},{"path":"bin/x.sh","changeType":"MODIFIED","additions":3,"deletions":1},{"path":"docs/y.md","changeType":"RENAMED","additions":0,"deletions":0},{"path":".claude/settings.json","changeType":"MODIFIED","additions":1,"deletions":0}]}'
  fx15='{"changedFiles":3,"files":[{"path":".claude/LESSONS.md","changeType":"MODIFIED","additions":9,"deletions":1},{"path":"bin/x.sh","changeType":"MODIFIED","additions":3,"deletions":1},{"path":".claude/settings.json","changeType":"MODIFIED","additions":1,"deletions":0}]}'
  fx16='{"changedFiles":2,"files":[{"path":".claude/LESSONS.md","changeType":"MODIFIED","additions":41,"deletions":1},{"path":"bin/x.sh","changeType":"MODIFIED","additions":3,"deletions":1}]}'

  fail_515=""
  out="$(printf '%s' "$fx0" | jq -r "$lac_prog" 2>&1)"
  [ "$out" = "lessons-append" ] || fail_515="$fail_515 F0 (baseline: a single LESSONS.md edit alongside an unrelated modified file): got '$out';"

  out="$(printf '%s' "$fx1" | jq -r "$lac_prog" 2>&1)"
  [ "$out" = "lessons-append" ] || fail_515="$fail_515 F1 (changeType ADDED, pins the allowed-type list's other member): got '$out';"

  out="$(printf '%s' "$fx2" | jq -r "$lac_prog" 2>&1)"
  [ "$out" = "incomplete" ] || fail_515="$fail_515 F2 (files list truncated: changedFiles 3 != files|length 2): got '$out';"

  out="$(printf '%s' "$fx3" | jq -r "$lac_prog" 2>&1)"
  [ "$out" = "renamed" ] || fail_515="$fail_515 F3 (a RENAMED file present elsewhere in the list): got '$out';"

  out="$(printf '%s' "$fx4" | jq -r "$lac_prog" 2>&1)"
  [ "$out" = "not-lessons-only" ] || fail_515="$fail_515 F4 (a second .claude/ path present): got '$out';"

  out="$(printf '%s' "$fx5" | jq -r "$lac_prog" 2>&1)"
  [ "$out" = "not-lessons-only" ] || fail_515="$fail_515 F5 (a case-varied .Claude/ path, pins ascii_downcase): got '$out';"

  out="$(printf '%s' "$fx6" | jq -r "$lac_prog" 2>&1)"
  [ "$out" = "not-lessons-only" ] || fail_515="$fail_515 F6 (lowercase lessons.md, not the exact path .claude/LESSONS.md): got '$out';"

  out="$(printf '%s' "$fx7" | jq -r "$lac_prog" 2>&1)"
  [ "$out" = "not-lessons-only" ] || fail_515="$fail_515 F7 (zero .claude/ paths in the file list): got '$out';"

  out="$(printf '%s' "$fx8" | jq -r "$lac_prog" 2>&1)"
  [ "$out" = "not-add-only" ] || fail_515="$fail_515 F8 (LESSONS.md itself has a deletion): got '$out';"

  out="$(printf '%s' "$fx9" | jq -r "$lac_prog" 2>&1)"
  [ "$out" = "not-add-only" ] || fail_515="$fail_515 F9 (changeType CHANGED, not ADDED or MODIFIED): got '$out';"

  out="$(printf '%s' "$fx10" | jq -r "$lac_prog" 2>&1)"
  [ "$out" = "not-add-only" ] || fail_515="$fail_515 F10 (zero additions on LESSONS.md): got '$out';"

  out="$(printf '%s' "$fx11" | jq -r "$lac_prog" 2>&1)"
  [ "$out" = "lessons-append" ] || fail_515="$fail_515 F11 (additions==40, the upper boundary, still allowed): got '$out';"

  out="$(printf '%s' "$fx12" | jq -r "$lac_prog" 2>&1)"
  [ "$out" = "too-large" ] || fail_515="$fail_515 F12 (additions==41, one over the boundary): got '$out';"

  out="$(printf '%s' "$fx13" | jq -r "$lac_prog" 2>&1)"
  [ "$out" = "incomplete" ] || fail_515="$fail_515 F13 (incomplete list AND a RENAMED file both true -- pins incomplete before renamed): got '$out';"

  out="$(printf '%s' "$fx14" | jq -r "$lac_prog" 2>&1)"
  [ "$out" = "renamed" ] || fail_515="$fail_515 F14 (a RENAMED file AND a second .claude/ path both true -- pins renamed before not-lessons-only): got '$out';"

  out="$(printf '%s' "$fx15" | jq -r "$lac_prog" 2>&1)"
  [ "$out" = "not-lessons-only" ] || fail_515="$fail_515 F15 (a second .claude/ path AND LESSONS.md's own deletion both true -- pins not-lessons-only before not-add-only): got '$out';"

  out="$(printf '%s' "$fx16" | jq -r "$lac_prog" 2>&1)"
  [ "$out" = "not-add-only" ] || fail_515="$fail_515 F16 (LESSONS.md's own deletion AND additions==41 both true -- pins not-add-only before too-large): got '$out';"

  if [ -z "$fail_515" ]; then
    ok "5.15 lesson-append carve-out files-check --jq program (#307): baseline/ADDED-type/incomplete-list/renamed-file/second-.claude-path/case-varied-path/wrong-filename/no-.claude-path/has-deletions/wrong-changeType/zero-additions/40-additions-boundary/41-additions-boundary fixtures all match, and F13-F16 each pin one adjacent pair's precedence order (incomplete-before-renamed/renamed-before-not-lessons-only/not-lessons-only-before-not-add-only/not-add-only-before-too-large)"
  else
    bad "5.15 lesson-append carve-out files-check --jq program:$fail_515"
  fi
fi

# 5.16 (#336) — reconcile-ledger.sh's ledger/status-JSON reads no longer pre-test access() on a
# path that can be a process-substitution /dev/fd/N (removed because that pre-test raced on macOS
# under concurrency, sheet A4-A6): this pins that the read is still ATTEMPTED and still DIES with
# the same message and exit code when it fails, so the removed pre-test's error path can't
# silently regress. Both sub-checks are offline (reusing $rl and $empty_status_fixture from
# 5.3/5.4 above) and write nothing.
fail_516=""

out="$(bash "$rl" "$root/.selfcheck-no-such-ledger" <(printf '%s' "$empty_status_fixture") 2>&1)"; rc=$?
if [ "$rc" -ne 2 ] || ! grep -qF -- "cannot read ledger file: " <<<"$out"; then
  fail_516="$fail_516 unreadable ledger path: expected rc=2 and 'cannot read ledger file: ' in the output, got rc=$rc output='$out';"
fi

out="$(bash "$rl" <(printf '%s\n' '17 seed ready_to_implement 0') "$root/.selfcheck-no-such-status" 2>&1)"; rc=$?
if [ "$rc" -ne 2 ] || ! grep -qF -- "cannot read status JSON file: " <<<"$out"; then
  fail_516="$fail_516 unreadable status-JSON path: expected rc=2 and 'cannot read status JSON file: ' in the output, got rc=$rc output='$out';"
fi

if [ -z "$fail_516" ]; then
  ok "5.16 reconcile-ledger.sh: an unreadable ledger path and an unreadable status-JSON path each die with rc=2 and the expected message (#336)"
else
  bad "5.16 reconcile-ledger.sh unreadable-path guard:$fail_516"
fi

# ============================================================================
echo
echo "== summary: $pass pass, $fail fail =="
runlog_end
if [ "$fail" -gt 0 ]; then
  exit 1
fi
exit 0
