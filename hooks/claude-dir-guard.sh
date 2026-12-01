#!/usr/bin/env bash
#
# claude-dir-guard.sh — plugin-shipped PreToolUse hook (#327; the apply_patch route, .codex and the Bash
# apply_patch-shim route were added by #407) that mechanically denies an implementer or verifier subagent a
# write to a path under a `.claude` or `.codex` segment through Edit, Write, apply_patch, or a Bash call
# that runs Codex's apply_patch shim. It turns the orchestrator-prose LESSONS.md dispatch guard (which only
# notices a change after the dispatch returns) into a rail.
#
# Contract: read the PreToolUse hook JSON on stdin. Print nothing and exit 0 ("no opinion") unless the call
# is an Edit, Write, apply_patch or Bash call from a recognised implementer or verifier agent_type that the
# policy below denies. A deny prints exactly one reason line to stderr and exits 2; stdout is always empty.
# Denied:
#   - Edit/Write: a file_path with any path segment equal to `.claude` or `.codex`, case-insensitively, or
#     one that cannot be classified (not absolute: fail closed);
#   - apply_patch, and a Bash call carrying an inline patch: an Add/Update/Delete/Move-to header path with
#     such a segment (a relative header path is joined to the payload cwd), an unclassifiable path, or a
#     patch that cannot be parsed into a recognised header shape (an unknown `*** ` marker, an empty header
#     path, no header at all); an apply_patch call with an absent or empty command also denies;
#   - Bash, the shim route (is_apply_patch_word resolves apply_patch or applypatch, by basename, as a
#     command word of a line, or of a run of lines a trailing backslash joins, #556): a shim with no inline
#     patch this hook can see (a patch read from a file); and a `.claude` or `.codex` mention on any line of
#     the call, or any such joined run, that carries a `*** ` marker, when the shim is a command word;
#   - a call too large for the analysis budget, or over a size cap ("Analysis deadline (#457)" and
#     "Size caps (#457)" below).
# No opinion for everything else: the main session (no agent_type), any other agent, permission_mode
# "plan", a tool other than Edit, Write, apply_patch or Bash, malformed stdin, an Edit/Write call with an
# absent file_path, a Bash call with an absent command, a Bash call that neither carries an inline patch nor runs the shim as a command word (the shim
# name as a plain argument is quiet), and an ordinary absolute path outside any such segment.
#
# No `if` gate in hooks/hooks.json: the `if` field is permission-rule syntax over tool input only. It cannot
# see agent_type, express a case-insensitive nested path-segment rule, parse an apply_patch patch
# header grammar, or tell a Bash command word from an argument, so any `if` would silence this hook for
# exactly the spellings it exists to catch.
#
# NO FILESYSTEM ACCESS, strictly less than hooks/push-guard.sh, which reads .git paths: the hook reads only
# the stdin JSON, and the payload cwd is trusted only as a string to join, never opened. It executes nothing
# (no git, no gh, nothing derived from the untrusted input), never evals, never writes a file, and runs no
# awk, sed, grep or tr (the booby-trap fixtures in dev/hook-tests.sh trap them): text is split with shell
# builtins only. bash + jq only, no GNU-only flag; exercised under Apple bash 3.2 by the macOS CI job.
#
# Shared with the sibling hooks:
#   - AGENT_TYPES_IMPLEMENTER and AGENT_TYPES_VERIFIER are byte-identical to hooks/agent-boundary.sh, pinned by
#     gate assertion 4.45; that hook's header holds the #259 live-probe record for the vocabulary.
#   - GUARDED_TOOLS stays "Edit Write", pinned by gate assertion 4.53 (every member must appear on an
#     implementer or verifier `tools:` line, and no role names apply_patch). apply_patch and Bash live in their
#     own PATCH_TOOLS and BASH_TOOLS so GUARDED_TOOLS does not widen; Bash is on 4.53's exemption list because
#     hooks/agent-boundary.sh covers its .claude-write policy. A write tool outside GUARDED_TOOLS,
#     PATCH_TOOLS and BASH_TOOLS (MultiEdit, NotebookEdit) is not guarded: no role's tools: line names one
#     today, and the gate fails if one gains it without a matching update.
#   - By convention, unpinned: PREFIX_WORDS (agent-boundary.sh and push-guard.sh are pinned to each other by
#     4.40(c); this copy is not). The walk is a pure-bash port of the agent-boundary.sh and push-guard.sh
#     technique, not a byte copy.
#
# Live probe, #327 (measured 2026-09-17 against Claude Code 2.1.274, macOS, a temporary logging PreToolUse
# hook with matcher Edit|Write, this repo loaded via --plugin-dir; one version, one platform, one install):
#   M1  a main-session Edit/Write payload carries no agent_type and no agent_id key (fast path 1).
#   M2/M3  an implementer Write or Edit payload carries agent_type trail-blazer-flow:implementer.
#   M4  file_path was an absolute path under the session cwd in all six captured payloads, even when the call
#       asked for a relative one. Whether Claude Code or the model absolutised it is not established, which is
#       why a non-absolute path denies (fail closed) instead of passing.
#   M5  a hook with matcher Edit|Write that exits 2 with one stderr line blocked the subagent's Write
#       outright; exiting 0 let the main session's Write through. This is the matcher string measured.
#   M7  a verifier Edit payload carries agent_type trail-blazer-flow:verifier, an agent_id and an absolute
#       file_path; the verifier has no Write tool, so no verifier Write payload exists to measure.
# Not measured: MultiEdit or NotebookEdit payloads, symlink and hard-link resolution, whether cwd is always
# the repo root.
# Codex apply_patch probe (#407, ADR 0002 amendment, P4): the tool call is named apply_patch, carries no
# file_path, and holds the whole patch in tool_input.command in Codex's grammar (`*** Begin Patch`, `*** Add
# File:`, `*** Update File:`, `*** Delete File:`, `*** Move to:`, `*** End of File`, `*** End Patch`), plus a
# top-level cwd. Only Add File and Update File were verified directly; an unrecognised `*** ` marker denies
# instead of guessing. Codex shim probe (#407, S0/#412): Codex puts an apply_patch (and applypatch) shim on
# the shell PATH, and a shell-issued `apply_patch <<'EOF'` heredoc wrote .claude/settings.local.json inside
# the sandbox. Whether Codex reports that shape as Bash or as an apply_patch tool call was not observed;
# this hook covers the Bash shape either way.
#
# Analysis deadline (#457). This hook's own analysis (everything after the role and plan-mode exits) is
# bounded by a whole-second wall-clock budget, CDG_ANALYSIS_BUDGET_SECS (5s), sampled from $SECONDS as an
# elapsed difference from cdg_t0 (captured right after `set -uo pipefail`): check_deadline denies with one
# fixed "too large to analyse" reason (deny_too_large, fail closed, naming only the resolved role and tool)
# the first time $SECONDS reaches cdg_deadline, and never resets $SECONDS. Without it a long run of prefix
# words ahead of the shim kept the walk busy for about as long as Claude Code's own 10s hook timeout, and a
# timed-out PreToolUse hook gives no deny, so the shim ran unguarded. The sampling rule binds every future
# addition: call check_deadline as the FIRST statement of EVERY loop whose trip count grows with the input
# (grep this file for check_deadline for the current list), and every $(...) call to a helper that samples
# (ltrim, trim) must propagate a deny with `[ "$?" -eq 0 ] || exit 2`, since a deny raised inside a command
# substitution only exits that subshell. Every sample site is reachable only after the role and plan-mode
# exits, so the deadline deny reaches the implementer and verifier only (unlike hooks/push-guard.sh, which
# has no role scoping). Two test-only knobs are read from the ENVIRONMENT only and can only deny sooner:
# TBF_CLAUDE_DIR_GUARD_BUDGET_SECS lowers the budget (exactly one or two ASCII digits, strictly less than the
# production budget), and TBF_CLAUDE_DIR_GUARD_SAMPLE_CAP denies once that many samples have been taken (1-4
# digits, no leading zero; anything else means off), which pins one sample site independent of host speed.
#
# Size caps (#457). Under Apple bash 3.2 a `${text//pat/repl}` substitution is superlinear in the text's
# length and match count and cannot be sampled from inside bash; a whole-text word-split is linear but
# likewise unsampled. So:
#   - every such substitution runs on ONE line at a time, a physical line or (#556) a run of lines a trailing
#     backslash joins (a newline is itself a segment break, so the segments are identical), inside a loop that
#     samples the deadline first;
#   - cdg_prepare_text runs first on BOTH text routes and denies fail closed, BEFORE any split or
#     substitution, when the whole text is longer than CDG_TEXT_MAX_BYTES bytes; it then strips CRs line by
#     line in a sampled loop, and denies a physical line longer than CDG_LINE_MAX_BYTES bytes, and on the Bash
#     route a joined run of lines (#556) longer than that too. On the
#     apply_patch route the line cap applies only to a line that contains a CR (the strip is the only
#     superlinear step a long CR-free content line meets there) or a `*** ` marker (a header line the parser
#     acts on); every other line is bounded by the whole-text cap and the sampled loops. The Bash route caps
#     every line and every joined run of a call that reaches it, and a call that carries a backslash-newline
#     reaches it (a call the fast paths exit is never capped);
#   - a single path (an Edit/Write file_path, or a patch header path joined to cwd) and the stdin cwd field
#     are each denied, before any substitution, when longer than CDG_LINE_MAX_BYTES bytes. Every cap counts
#     BYTES, not characters: the length check runs under a scoped LC_ALL=C, because ${#x} counts characters
#     under a multibyte locale and a text of 4-byte characters would otherwise pass at four times its size.
# Worst-case wall clock for the whole hook, for review: at most max(cdg_budget, T_prefix(L)) + U_max.
# T_prefix is the prefix the deadline cannot sample around: cat, the fast-path globs, up to five jq calls,
# the length checks, cdg_prepare_text's CR-presence glob and whole-text word-split, and the like whole-text
# splits in is_apply_patch_word, has_exact_begin_patch_line and parse_patch_headers (all linear, bounded by
# CDG_TEXT_MAX_BYTES; the one in is_apply_patch_word runs over the text and its joined runs, at most twice that).
# U_max is the largest single step the deadline cannot interrupt: one line's substitutions and marker globs
# (bounded by CDG_LINE_MAX_BYTES), one append of a joined run to cdg_join (a copy of at most CDG_TEXT_MAX_BYTES),
# one segment's `toks=($seg)` word-split,
# one `"${toks[@]}"` expansion, one walk_window iteration (plus any per-index cost bash 3.2's arrays add),
# one forked trim or ltrim call up to its first in-subshell sample, or one classify_path. Not closed:
# T_prefix is unsampled (though counted by the wall clock), and the Codex CLI's own hook timeout, if any, is
# UNVERIFIED; the budget is sized against Claude Code's documented 10s PreToolUse timeout only.
#
# This is a tripwire against an off-script subagent, not a sandbox. The spellings the hook does not see and
# the harmless calls it denies (with the remedy for each) are listed in docs/reference/safety-model.md,
# under "Known gaps" and "Known over-blocks".
set -uo pipefail
export LC_ALL=C
# #457: sampled once, at hook start; see "Analysis deadline (#457)" in this file's header.
cdg_t0=$SECONDS

# --- vocabulary --------------------------------------------------------------------------------
# Grep-extractable single-line KEY="value" declarations (the 2.5/4.36-4.42 idiom). The two AGENT_TYPES_*
# lines are byte-identical to hooks/agent-boundary.sh's, pinned by gate assertion 4.45.
AGENT_TYPES_IMPLEMENTER="implementer trail-blazer-flow:implementer"
AGENT_TYPES_VERIFIER="verifier trail-blazer-flow:verifier"
GUARDED_TOOLS="Edit Write"
PATCH_TOOLS="apply_patch"
BASH_TOOLS="Bash"
GUARDED_SEGMENT=".claude"
GUARDED_SEGMENT_CODEX=".codex"
CLAUDE_DIR_DENY_STEM="trail-blazer-flow claude-dir guard:"
# PREFIX_WORDS: byte-identical to the hooks/agent-boundary.sh and hooks/push-guard.sh copies, by convention
# (4.40(c) pins only those two against each other). Used only by walk_window() to skip a leading shell
# keyword or interpreter-indirection word, then a following dash-led option (or, after repeat, its count
# token), before resolving the command word of a segment.
PREFIX_WORDS="env command builtin exec sudo nohup time nice stdbuf xargs bash sh zsh ksh dash if then elif else do while until ! coproc eval trap noglob nocorrect repeat"
# CDG_ANALYSIS_BUDGET_SECS (#457): whole-second wall-clock budget; see "Analysis deadline (#457)". Sized well
# under Claude Code's 10s hook timeout, like hooks/push-guard.sh's.
CDG_ANALYSIS_BUDGET_SECS="5"
# CDG_LINE_MAX_BYTES (#457): longest physical line of a Bash command, of a patch (only a CR-bearing or
# `*** ` line), longest run of Bash lines a trailing backslash joins (#556), and longest single path or cwd, in
# BYTES; see "Size caps (#457)".
CDG_LINE_MAX_BYTES="2000"
# CDG_TEXT_MAX_BYTES (#457): longest whole Bash command or patch text, in bytes; see "Size caps (#457)".
CDG_TEXT_MAX_BYTES="1000000"

# #457: cdg_budget defaults to CDG_ANALYSIS_BUDGET_SECS; TBF_CLAUDE_DIR_GUARD_BUDGET_SECS is a test-only,
# environment-only knob that can only LOWER it (see "Analysis deadline (#457)").
cdg_budget="$CDG_ANALYSIS_BUDGET_SECS"
case "${TBF_CLAUDE_DIR_GUARD_BUDGET_SECS:-}" in
  [0-9]|[0-9][0-9]) [ "$TBF_CLAUDE_DIR_GUARD_BUDGET_SECS" -lt "$cdg_budget" ] && cdg_budget="$TBF_CLAUDE_DIR_GUARD_BUDGET_SECS" ;;
esac
cdg_deadline=$((cdg_t0 + cdg_budget))
# #457: TBF_CLAUDE_DIR_GUARD_SAMPLE_CAP is the second test-only, environment-only knob (see "Analysis
# deadline (#457)"); anything other than 1-4 digits with no leading zero means 0, off.
cdg_sample_cap=0
case "${TBF_CLAUDE_DIR_GUARD_SAMPLE_CAP:-}" in
  [1-9]|[1-9][0-9]|[1-9][0-9][0-9]|[1-9][0-9][0-9][0-9]) cdg_sample_cap="$TBF_CLAUDE_DIR_GUARD_SAMPLE_CAP" ;;
esac
cdg_samples=0

# deny_too_large (#457) -- prints exactly one fixed stderr line (it echoes no part of the input
# beyond the role and tool name this hook itself resolved), then exits 2.
deny_too_large() {
  printf '%s %s role'"'"'s %s call is too large to analyse before the hook'"'"'s time limit (blocked: too large to analyse), and is denied fail-closed — split it into smaller calls\n' \
    "$CLAUDE_DIR_DENY_STEM" "$role" "$tool_name" >&2
  exit 2
}

# count_sample / check_deadline (#457): check_deadline is the first statement of every loop whose trip count
# grows with the input (the sampling rule is in the header). Each is kept on one line so a mutant that
# neuters it has a single, unique `from`. check_deadline is an ALIAS, not a function, on purpose: under Apple
# bash 3.2 a function call is much more expensive while the calling frame holds a large string or array (this
# walk always does), so a function sample at every loop head would slow every benign large command; an alias
# is expanded when each function body below is parsed, so a sample costs two builtin tests and no call.
# Aliases need expand_aliases in a non-interactive shell, and this definition must precede every function
# that uses it.
shopt -s expand_aliases
# cdg_bytes VALUE (#457): sets cdg_n to VALUE's length in BYTES (LC_ALL=C scoped to this call), since ${#x}
# counts characters under a multibyte locale. Not for use inside a hot loop (a function call).
cdg_bytes() { local LC_ALL=C; cdg_n="${#1}"; }
count_sample() { cdg_samples=$((cdg_samples + 1)); [ "$cdg_samples" -lt "$cdg_sample_cap" ] || deny_too_large; }
alias check_deadline='[ "$SECONDS" -lt "$cdg_deadline" ] || deny_too_large; [ "$cdg_sample_cap" -eq 0 ] || count_sample;'

input="$(cat)"

# Fast path 1: a main-session call (no agent_type key in the JSON) can never resolve to a role, so skip jq
# (M1). There is deliberately no .claude/.codex substring fast path: it would not be semantics-preserving,
# because the unclassifiable-path deny (a non-absolute file_path, an unparseable apply_patch command) can
# deny a call that never holds either literal.
case "$input" in
  *agent_type*) : ;;
  *) exit 0 ;;
esac

# Fast path 2 (#407, #571): a pre-filter that spawns no jq. An Edit or Write call passes by its tool_name
# value, matched as the whole JSON string with its quotes: a payload that only contains either word (a
# permission_mode of acceptEdits, a cwd, a command) does not pass on that account. A tool added to
# GUARDED_TOOLS needs its quoted name added here too. Any call also passes when the raw payload names
# apply_patch or applypatch (Codex's shim also answers to the no-underscore spelling) or holds the grammar
# marker "*** Begin Patch"; those substrings can sit anywhere in the payload, so a pass only means "look
# closer". The second arm (#556) passes a payload that holds a backslash-newline, as the serializer writes it
# (a backslash escaped as two, then n, with an optional r before the n; the literal text of two backslashes and
# an n is written the same way, so it passes too): the shim name can be split across the two lines of a
# continuation (apply_, the continuation, patch), which only the analysis rejoins. Everything else gets no
# opinion. The globs read the raw JSON text as the serializer wrote it, so they assume it writes
# ASCII letters and the underscore literally rather than as a \u escape.
case "$input" in
  *'"Edit"'*|*'"Write"'*|*apply_patch*|*applypatch*|*'Begin Patch'*) : ;;
  *'\\\n'*|*'\\\r\n'*) : ;;
  *) exit 0 ;;
esac

command -v jq >/dev/null 2>&1 || exit 0

tool_name="$(printf '%s' "$input" | jq -r '.tool_name? // empty' 2>/dev/null)"
case " $GUARDED_TOOLS $PATCH_TOOLS $BASH_TOOLS " in
  *" $tool_name "*) : ;;
  *) exit 0 ;;
esac

# Role resolution: exact string match against space-delimited membership. No match, an empty or an absent
# agent_type resolves to no role, i.e. no opinion.
agent_type="$(printf '%s' "$input" | jq -r '.agent_type? // empty' 2>/dev/null)"
role=""
if [ -n "$agent_type" ]; then
  case " $AGENT_TYPES_IMPLEMENTER " in
    *" $agent_type "*) role="implementer" ;;
  esac
  if [ -z "$role" ]; then
    case " $AGENT_TYPES_VERIFIER " in
      *" $agent_type "*) role="verifier" ;;
    esac
  fi
fi
[ -n "$role" ] || exit 0

# Never opine during a planning turn -- same rationale as every sibling hook: a denial during plan
# mode could read as though the edit had actually been attempted.
pmode="$(printf '%s' "$input" | jq -r '.permission_mode? // empty' 2>/dev/null)"
[ "$pmode" != "plan" ] || exit 0

# Shared constants for both routes. A CRLF-carrying transport can deliver a path or patch text with a trailing
# or embedded \r (#270). Stripping it can only WIDEN which paths match .claude/.codex (removing a character
# can only join two fragments into a segment this hook already looks for, never separate a matching one), so
# the strip can never turn a deny into an allow. Pure parameter expansion: no new process.
cr=$'\r'
lf=$'\n'
tab=$'\t'
# sq/dq (#437): one single-quote and one double-quote character, used by walk_window() to strip quote
# characters from a token before resolving it. Pure parameter expansion, like cr/lf/tab above.
sq="'"
dq='"'

# classify_path TOOL RAW_PATH -- the classifier both routes call: pure builtins, no filesystem access.
# Order matters: the more specific ".claude"/".codex" message wins over the generic "unclassifiable" one.
# Prints the reason line and exits 2 on any deny; returns (no output, no exit) when RAW_PATH is benign.
classify_path() {
  local tool="$1" raw="$2" p p_disp
  # #457: a path longer than the per-line cap denies BEFORE the whole-string substitutions below, which are
  # superlinear under bash 3.2.
  cdg_bytes "$raw"
  [ "$cdg_n" -le "$CDG_LINE_MAX_BYTES" ] || deny_too_large

  # Separator normalisation: a backslash-spelled .claude/.codex still denies. A POSIX filename that really
  # holds a backslash is treated as separator-bearing, which can manufacture a segment that was never a
  # directory boundary.
  p="${raw//$cr/}"
  p="${p//\\//}"

  # A literal LF in the path would print as a second stderr line, breaking the exactly-one-line contract.
  # Build a PRINT-ONLY copy by pure parameter expansion (each LF becomes the two characters backslash and
  # n); the classifier keeps matching against $p itself.
  p_disp="${p//$lf/\\n}"

  # ".claude" segment: matched against "/$p/" (a leading AND a trailing slash appended), so the one pattern
  # catches a nested segment, a final segment with nothing after it, and a relative path whose very FIRST
  # segment is ".claude". The bracket classes are the case-insensitive idiom hooks/push-guard.sh uses for
  # config keys.
  case "/$p/" in
    */.[Cc][Ll][Aa][Uu][Dd][Ee]/*)
      printf '%s %s role may not %s a path under a %s segment: %s — record it in your report'"'"'s Reviewer notes instead; see agents/%s.md\n' \
        "$CLAUDE_DIR_DENY_STEM" "$role" "$tool" "$GUARDED_SEGMENT" "$p_disp" "$role" >&2
      exit 2
      ;;
  esac

  # ".codex" segment (#407) -- identical shape and rationale as the ".claude" arm above.
  case "/$p/" in
    */.[Cc][Oo][Dd][Ee][Xx]/*)
      printf '%s %s role may not %s a path under a %s segment: %s — record it in your report'"'"'s Reviewer notes instead; see agents/%s.md\n' \
        "$CLAUDE_DIR_DENY_STEM" "$role" "$tool" "$GUARDED_SEGMENT_CODEX" "$p_disp" "$role" >&2
      exit 2
      ;;
  esac

  # Absoluteness: /... or a Windows or Git Bash drive-letter form (the same [A-Za-z]:/ prefix class as
  # hooks/git-c-guard.sh's PATH_ERE). Anything else cannot be classified and is denied fail closed (see M4).
  case "$p" in
    /*) ;;
    [A-Za-z]:/*) ;;
    *)
      printf '%s %s role'"'"'s %s file_path could not be classified as absolute or normalised, and is denied fail-closed: %s\n' \
        "$CLAUDE_DIR_DENY_STEM" "$role" "$tool" "$p_disp" >&2
      exit 2
      ;;
  esac
}

# deny_patch_unparseable REASON (#407): the apply_patch route's fail-closed exit for a patch this parser
# cannot make sense of (as opposed to a parsed header whose path classify_path denies). Always exits 2.
deny_patch_unparseable() {
  printf '%s %s role'"'"'s apply_patch could not be parsed (%s), and is denied fail-closed\n' \
    "$CLAUDE_DIR_DENY_STEM" "$role" "$1" >&2
  exit 2
}

# ltrim/trim S (#407): strip leading (ltrim) or leading and trailing (trim) spaces and tabs by parameter
# expansion only. The header line loop LEFT-trims only, so a header with nothing after its "<marker>: "
# prefix still matches that marker's case pattern with an empty path and is denied as such, not as an
# unrecognised marker; the extracted path is then full-trimmed. Both sample the deadline, so a $(...) caller
# must propagate a deny. Only ASCII space and tab are stripped: a header preceded by Unicode whitespace
# (U+00A0) is not recognised as a header and is treated as a content line.
ltrim() {
  local s="$1"
  while case "$s" in " "*|"$tab"*) true ;; *) false ;; esac; do
    check_deadline
    case "$s" in
      " "*) s="${s# }" ;;
      "$tab"*) s="${s#"$tab"}" ;;
    esac
  done
  printf '%s' "$s"
}
trim() {
  local s
  s="$(ltrim "$1")"
  [ "$?" -eq 0 ] || exit 2
  while case "$s" in *" "|*"$tab") true ;; *) false ;; esac; do
    check_deadline
    case "$s" in
      *" ") s="${s% }" ;;
      *"$tab") s="${s%"$tab"}" ;;
    esac
  done
  printf '%s' "$s"
}

# parse_patch_headers TOOL PATCH_TEXT CWD (#407): shared by the apply_patch route and the Bash shim route.
# Splits PATCH_TEXT into lines with builtins only (IFS splitting under set -f, so a line starting with the
# grammar literal *** is never globbed), calls classify_path on every Add/Update/Delete/Move-to header path
# (joined to CWD when relative), and fails closed via deny_patch_unparseable on an empty header path, an
# unrecognised *** marker, or zero headers.
parse_patch_headers() {
  local ptool="$1" patch="$2" pcwd="$3" headers=0 oldifs raw_line line hdr_path p
  set -f
  oldifs="$IFS"
  IFS="$lf"
  for raw_line in $patch; do
    check_deadline
    IFS="$oldifs"
    line="$(ltrim "$raw_line")"
    [ "$?" -eq 0 ] || exit 2
    case "$line" in
      "*** Begin Patch"|"*** End Patch"|"*** End of File")
        : # structural marker, not a header; ignored
        ;;
      "*** Add File: "*|"*** Update File: "*|"*** Delete File: "*|"*** Move to: "*)
        hdr_path="$(trim "${line#*: }")"
        [ "$?" -eq 0 ] || exit 2
        [ -n "$hdr_path" ] || { set +f; deny_patch_unparseable "empty header path"; }
        headers=$((headers + 1))
        hdr_path="${hdr_path//\\//}"
        case "$hdr_path" in
          /*|[A-Za-z]:/*) p="$hdr_path" ;;
          *)
            if [ -n "$pcwd" ]; then
              p="$pcwd/$hdr_path"
            else
              p="$hdr_path"
            fi
            ;;
        esac
        classify_path "$ptool" "$p"
        ;;
      "*** "*)
        set +f
        deny_patch_unparseable "unrecognised marker: $line"
        ;;
      *)
        : # content line, ignored
        ;;
    esac
    IFS="$lf"
  done
  set +f
  IFS="$oldifs"
  [ "$headers" -gt 0 ] || deny_patch_unparseable "no file header"
}

# walk_window START STOP (#437): resolves the command word of the window toks[START..STOP) of the CALLER's
# local `toks` array, read through bash's dynamic scope: it takes no toks parameter and must only be called
# from is_apply_patch_word, which declares toks, mark_in, mark_out, assign_ere and digits_ere in its own scope
# first. It skips, in order: a redirect run with its one target or source token, a bare-digits fd right
# before a redirect, a NAME=value assignment, a PREFIX_WORDS member (repeat also skips its count token) and,
# once a prefix word was seen, a dash-led option. Quote characters are stripped from a token before it is
# matched (#437). It sets the global ww_word, the first token surviving every skip (empty if the window runs
# out first). It never prints, and exits only through check_deadline's deny.
walk_window() {
  local i n tok nxt saw_prefix
  i="$1"
  n="$2"
  ww_word=""
  saw_prefix=0
  while [ "$i" -lt "$n" ]; do
    check_deadline
    tok="${toks[$i]}"
    if [ "$tok" = "$mark_in" ] || [ "$tok" = "$mark_out" ]; then
      # A run of operators (>>, <>, <<<) is one redirect: skip every marker in the run, then the single
      # target or source token after it.
      i=$((i + 1))
      while [ "$i" -lt "$n" ] && { [ "${toks[$i]}" = "$mark_in" ] || [ "${toks[$i]}" = "$mark_out" ]; }; do
        check_deadline
        i=$((i + 1))
      done
      i=$((i + 1))
      continue
    fi
    if [[ "$tok" =~ $digits_ere ]]; then
      nxt="${toks[$((i + 1))]:-}"
      if [ "$nxt" = "$mark_in" ] || [ "$nxt" = "$mark_out" ]; then
        i=$((i + 1))
        continue
      fi
    fi
    if [[ "$tok" =~ $assign_ere ]]; then
      i=$((i + 1))
      continue
    fi
    # #437: quote characters are stripped from the token before it is matched against PREFIX_WORDS or
    # resolved; a token that strips to nothing is skipped.
    tok="${tok//$sq/}"
    tok="${tok//$dq/}"
    if [ -z "$tok" ]; then
      i=$((i + 1))
      continue
    fi
    case " $PREFIX_WORDS " in
      *" $tok "*)
        saw_prefix=1
        [ "$tok" = repeat ] && i=$((i + 1))
        i=$((i + 1))
        continue
        ;;
    esac
    if [ "$saw_prefix" -eq 1 ]; then
      case "$tok" in
        -*) i=$((i + 1)); continue ;;
      esac
    fi
    ww_word="$tok"
    break
  done
}

# is_apply_patch_word TEXT (#407, #437, #556): true iff TEXT (a whole tool_input.command, possibly multi-line,
# followed by the joined runs cdg_prepare_text built from it) has a segment whose RESOLVED command word is
# exactly apply_patch or applypatch, or a path-qualified spelling matched by basename. It tells the command
# word from the same text as an argument (rg apply_patch hooks/) or inside quotes, neither of which the walk
# treats as a leading token. Pure builtins (parameter-expansion substitution splits segments and words;
# [[ =~ ]] matches an assignment prefix or a bare-digits fd), no execve.
#
# Segment breaks (the set hooks/agent-boundary.sh uses): ; & | ( ) { } and a backtick; a newline is one too.
# Word breaks within a segment: whitespace plus < and >, each replaced by a padded sentinel word (mark_in,
# mark_out) so walk_window still sees WHERE a redirect was: a redirect never starts a segment, but it
# separates a command word from a glued target (apply_patch<x.patch). walk_window resolves each segment's
# command word; its header has the skip order.
#
# It also sets the global iapw_mention: 1 once a line of TEXT (a physical line or a joined run) carries both a
# `*** ` marker and a .claude or .codex mention.
#
# Memoised (#437): both call sites in the Bash route below pass the identical text, so the global iapw_memo
# (empty until the first call in this process) short-circuits the second call.
iapw_memo=""
# 1 once a line (physical, or a joined run) holds both a `*** ` marker and a .claude/.codex mention; not local,
# so the Bash route reads it after the call, memoised returns included.
iapw_mention=0
is_apply_patch_word() {
  local text="$1$lf$cdg_join" ln flat seg base oldifs found=1
  local mark_in=$'\x01LT\x01' mark_out=$'\x01GT\x01'
  local assign_ere='^[A-Za-z_][A-Za-z0-9_]*='
  local digits_ere='^[0-9]+$'

  if [ -n "$iapw_memo" ]; then
    return "$iapw_memo"
  fi

  # NOTE: each segment-break character is substituted by its own statement below, because a bracket-expression
  # pattern is quadratic in the line's length under bash 3.2, even for a line with a single break.
  # Every substitution below runs on ONE line at a time, never on the whole command text (bash 3.2's
  # ${x//pat/repl} is superlinear in the text's length and match count, and a newline is itself a segment
  # break, so line by line gives the identical segments). A line is a physical line of the command or one of
  # the joined runs cdg_prepare_text appended after it (#556), and each is at most CDG_LINE_MAX_BYTES bytes
  # (cdg_prepare_text, run on the command first, denies a longer one), and the loop below samples the deadline
  # before every line.
  oldifs="$IFS"
  set -f
  IFS="$lf"
  for ln in $text; do
    check_deadline
    # An fd duplication (`>&2`, `2>&1`, `<&0`, `>&-`) keeps its `&` as part of the redirect instead of
    # acting as a segment break below.
    ln="${ln//>&/>}"
    ln="${ln//<&/<}"
    # `>|` (noclobber override) is one redirect operator too; its `|` must not split the segment.
    ln="${ln//>|/>}"
    flat="${ln//;/$lf}"
    flat="${flat//&/$lf}"
    flat="${flat//|/$lf}"
    flat="${flat//\(/$lf}"
    flat="${flat//\)/$lf}"
    flat="${flat//\`/$lf}"
    flat="${flat//\{/$lf}"
    flat="${flat//\}/$lf}"
    # The Bash route's belt-and-braces check: a .claude/.codex mention on a line that carries a `*** ` marker.
    case "$ln" in
      *"*** "*)
        case "$ln" in
          *.[Cc][Ll][Aa][Uu][Dd][Ee]*|*.[Cc][Oo][Dd][Ee][Xx]*)
            iapw_mention=1
            ;;
        esac
        ;;
    esac
    flat="${flat//</ $mark_in }"
    flat="${flat//>/ $mark_out }"
    # The segment loop's body below keeps its old indentation on purpose: the mutant registry's from texts
    # match it.
    IFS="$lf"
    for seg in $flat; do
    check_deadline
    IFS="$oldifs"
    local -a toks
    toks=($seg)
    local n="${#toks[@]}"
    walk_window 0 "$n"
    base="${ww_word##*/}"
    case "$base" in
      apply_patch|applypatch) found=0 ;;
    esac
    IFS="$lf"
    done
  done
  set +f
  IFS="$oldifs"
  iapw_memo="$found"
  return "$found"
}

# has_exact_begin_patch_line TEXT (#407): true iff some line of TEXT, full-trimmed, equals EXACTLY
# "*** Begin Patch". A substring match alone would deny a benign command that merely MENTIONS the marker
# (grep -rn '*** Begin Patch' hooks/, a commit message). Pure builtins, the same IFS-splitting idiom as
# parse_patch_headers; never executes anything.
has_exact_begin_patch_line() {
  local text="$1" oldifs raw_line line found=1
  set -f
  oldifs="$IFS"
  IFS="$lf"
  for raw_line in $text; do
    check_deadline
    IFS="$oldifs"
    line="$(trim "$raw_line")"
    [ "$?" -eq 0 ] || exit 2
    [ "$line" = "*** Begin Patch" ] && found=0
    IFS="$lf"
  done
  set +f
  IFS="$oldifs"
  return "$found"
}

# cdg_prepare_text TEXT [MODE] (#457): run once on the Bash route's command (MODE "all", the default) AND on
# the apply_patch route's patch text (MODE "native"), before any substitution on either, under a scoped
# LC_ALL=C so every length is a BYTE count. It denies (deny_too_large) a text longer than CDG_TEXT_MAX_BYTES
# before any split, and a physical line longer than CDG_LINE_MAX_BYTES (in MODE "native" only a line holding
# a CR or a `*** ` marker; any other line is bounded by the whole-text cap), and sets the global cdg_text to
# TEXT with every CR stripped LINE BY LINE (a whole-text ${x//$cr/} is superlinear in the CR count under bash
# 3.2; blank lines are dropped only when a CR was present, which no later consumer distinguishes, since each
# reads its text with IFS-splitting on LF). In MODE "all" only it also sets the global cdg_join (#556) to each
# run of lines a trailing backslash continues, one LF-terminated line per run with every trailing backslash
# removed, built from the CR-stripped lines, quote-blind and heredoc-blind and without counting backslash
# parity (the IFS split drops a blank line, so a run joins across one, which only adds a line); a run longer
# than CDG_LINE_MAX_BYTES denies (deny_too_large). Only is_apply_patch_word reads cdg_join, after the command
# text; the inline-patch parsers read the lines as written. The loop samples the deadline before every line.
cdg_text=""
cdg_join=""
cdg_prepare_text() {
  local text="$1" mode="${2:-all}" ln lmax oldifs="$IFS" hascr=0 out="" jl="" jc=0
  cdg_join=""
  local LC_ALL=C
  [ "${#text}" -le "$CDG_TEXT_MAX_BYTES" ] || deny_too_large
  case "$text" in
    *"$cr"*) hascr=1 ;;
  esac
  set -f
  IFS="$lf"
  for ln in $text; do
    check_deadline
    lmax="$CDG_LINE_MAX_BYTES"
    if [ "$mode" = native ]; then
      case "$ln" in
        *"$cr"*|*"*** "*) ;;
        *) lmax="$CDG_TEXT_MAX_BYTES" ;;
      esac
    fi
    [ "${#ln}" -le "$lmax" ] || deny_too_large
    if [ "$hascr" -eq 1 ]; then
      ln="${ln//$cr/}"
      out="$out$ln$lf"
    fi
    if [ "$mode" = all ]; then
      case "$ln" in
        *\\)
          jl="$jl${ln%\\}"
          jc=1
          [ "${#jl}" -le "$CDG_LINE_MAX_BYTES" ] || deny_too_large
          ;;
        *)
          if [ "$jc" -eq 1 ]; then
            jl="$jl$ln"
            [ "${#jl}" -le "$CDG_LINE_MAX_BYTES" ] || deny_too_large
            cdg_join="$cdg_join$jl$lf"
            jl=""
            jc=0
          fi
          ;;
      esac
    fi
  done
  [ "$jc" -eq 0 ] || cdg_join="$cdg_join$jl$lf"
  set +f
  IFS="$oldifs"
  if [ "$hascr" -eq 0 ]; then
    cdg_text="$text"
  else
    cdg_text="$out"
  fi
}

if [ "$tool_name" = "apply_patch" ]; then
  # Codex's file-editing tool call: tool_input.command holds the WHOLE patch text (Codex's own patch
  # grammar), and there is no file_path at all (see the Codex apply_patch probe in the header).
  patch_cmd="$(printf '%s' "$input" | jq -r '.tool_input.command? // empty' 2>/dev/null)"
  [ -n "$patch_cmd" ] || deny_patch_unparseable "no command"

  cwd="$(printf '%s' "$input" | jq -r '.cwd? // empty' 2>/dev/null)"
  cdg_bytes "$cwd"
  [ "$cdg_n" -le "$CDG_LINE_MAX_BYTES" ] || deny_too_large
  cwd="${cwd//$cr/}"
  cwd="${cwd//\\//}"

  # Strip every CR from the patch up front (#270 idiom; see the shared cr/lf/tab note above) --
  # every line handled below is then CR-free. #457: line by line, after the per-line size cap, in a
  # sampled loop (cdg_prepare_text, MODE native), never as one whole-text substitution.
  cdg_prepare_text "$patch_cmd" native
  patch="$cdg_text"
  parse_patch_headers "apply_patch" "$patch" "$cwd"
elif [ "$tool_name" = "Bash" ]; then
  # --- Bash apply_patch-shim route (#407 amendment A1) ------------------------------------------
  # Codex also puts an apply_patch/applypatch shim on the shell PATH; a shell-issued `apply_patch <<'EOF'`
  # heredoc (or a bare `apply_patch < x.patch`) reaches THIS hook as an ordinary Bash call, with the whole
  # heredoc body (if any) inlined into tool_input.command (see the Codex shim probe in the header).
  bash_cmd="$(printf '%s' "$input" | jq -r '.tool_input.command? // empty' 2>/dev/null)"
  [ -n "$bash_cmd" ] || exit 0
  # The per-line size cap and the per-line CR strip (#457), and the joined runs of backslash-continued lines
  # (#556), BEFORE any other substitution on the command text.
  cdg_prepare_text "$bash_cmd"
  bash_cmd="$cdg_text"

  # Belt and braces: evaluated FIRST and UNCONDITIONALLY, before either branch below, whenever
  # apply_patch/applypatch is the resolved command word anywhere in the text. It denies a .claude or .codex
  # mention on any line, or any joined run, that carries a `*** ` marker. A decoy can defeat
  # has_exact_begin_patch_line (an ANSI-C-quoted line whose "\n"s are the two literal characters backslash and
  # n, never a real line break; or a genuine SECOND real line with a benign header next to a first header
  # hidden behind Unicode whitespace ltrim() never strips), but its header still sits on such a line, so this
  # catch-all does not depend on the structured parse recognising anything.
  if is_apply_patch_word "$bash_cmd"; then
    [ "$iapw_mention" -eq 0 ] || deny_patch_unparseable "apply_patch/applypatch invoked via Bash mentioning a .claude/.codex path on a line that carries a *** marker"
  fi

  if has_exact_begin_patch_line "$bash_cmd"; then
    # The command text carries an inline patch: parse it exactly like the apply_patch route, resolved against
    # the SAME top-level cwd field; this gives the precise .claude/.codex message whenever the structured patch
    # itself names one and the belt-and-braces check above did not already deny.
    cwd="$(printf '%s' "$input" | jq -r '.cwd? // empty' 2>/dev/null)"
    cdg_bytes "$cwd"
    [ "$cdg_n" -le "$CDG_LINE_MAX_BYTES" ] || deny_too_large
    cwd="${cwd//$cr/}"
    cwd="${cwd//\\//}"
    parse_patch_headers "Bash" "$bash_cmd" "$cwd"
  elif is_apply_patch_word "$bash_cmd"; then
    # The shim was invoked as the command word, but no line's trimmed text was EXACTLY "*** Begin Patch", so
    # the structured parse never ran, and the belt-and-braces check found no .claude/.codex mention on a marker
    # line either: the shim was invoked with no inline patch text this hook can see (e.g. a patch read from
    # a file this hook never opens, `apply_patch < x.patch`). The hook cannot verify what it writes, so it
    # denies fail closed.
    deny_patch_unparseable "apply_patch/applypatch invoked via Bash with no inline patch text"
  fi
  # else: apply_patch/applypatch appears only as an argument or inside quoted text (e.g. `rg apply_patch
  # hooks/`) -- no opinion; not this hook's concern.
else
  # --- Edit/Write route (unchanged behaviour) ---------------------------------------------------
  file_path="$(printf '%s' "$input" | jq -r '.tool_input.file_path? // empty' 2>/dev/null)"
  [ -n "$file_path" ] || exit 0
  classify_path "$tool_name" "$file_path"
fi

exit 0
