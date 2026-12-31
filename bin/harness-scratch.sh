#!/usr/bin/env bash
#
# harness-scratch.sh — one marked scratch root per harness run, its removal (#742) and copies of
# the checkout into it (#816).
#
# Usage:
#   harness-scratch.sh start <run-id>
#   harness-scratch.sh end <run-id>
#   harness-scratch.sh copy <scratch root> <folder> [<top-level name>...]
#   harness-scratch.sh status
#   harness-scratch.sh --help
#
# A run's throwaway copies of the repo go under one directory,
# ${TMPDIR:-/tmp}/tbf-scratch-<run-id>.<6 letters or digits>. `start` makes it; `end`, which the
# skills call only when a run ends cleanly, removes it. A root whose run never called `end` is kept,
# and a later `start` of the same checkout removes it once it is more than SCRATCH_KEEP_DAYS old.
#
# TWO-SIDED MARKER: the root holds the file .tbf-scratch-root and
# <git-common-dir>/trail-blazer/scratch/<run-id> holds a record with identical content:
#   trail-blazer-flow scratch root v1
#   run-id=<id>
#   path=<physical absolute path of the root>
#   git-dir=<physical absolute path of the git common dir the root was made from>
# Removal candidates come from the records only, never from searching the temp folder. A copied
# checkout carries the original's records, so a record made under another git common dir path is
# refused; every worktree of one checkout has the same common dir and shares the records.
#
# CHECKS before any removal, in this order; the first failure keeps everything and names the slug:
#   bad-record  the record directory is a real directory and the record a regular file, neither a
#               symlink, and the record is exactly the four lines above for this run id
#   other-checkout
#               the record's git-dir= is this checkout's own git common dir
#   bad-name    the path is absolute and ends in tbf-scratch-<this run id>. plus 6 letters or digits
#   worktree    `git worktree list` succeeds and lists nothing at or under the path; a listed folder
#               that can be entered but gives no physical path fails too
#   nested      every other record in the record directory that is a regular file can be read, and
#               none has a `path=` line naming the path or something under it, whatever else is
#               wrong with that record
#   link        the path is a directory, not a symlink, and `pwd -P` inside it prints the path
#   owner       the directory is owned by the current user
#   marker      .tbf-scratch-root is a regular file, not a symlink, and matches the record (a marker
#               whose git-dir= names another directory is reported as other-checkout)
# GONE: a root is gone when its record passes bad-record, other-checkout and bad-name, nothing is at
# its path, and that absence is established: the nearest ancestor that exists is a directory that
# can be searched. Otherwise the record stays.
# REMOVAL runs from inside the checked directory: `find -xdev -delete` (no link is followed and no
# mount is crossed) of everything but the marker; if anything is left, the owner gets rwx on the
# remaining directories and it runs once more. Whether anything is left is decided by listing the
# root, because macOS find exits 0 even when a delete failed. Then the marker, the directory
# (`rmdir`) and the record go, in that order. Anything left over keeps the marker and the record
# (reason `undeletable`), so a later call finishes the job. No recursive delete of a path string.
#
# start:  needs this run to hold the checkout's lock (bin/harness-lock.sh). Reuses this run's root
#         if it passes the checks. Then sweeps the other records: a root directory changed within
#         SCRATCH_KEEP_DAYS days prints `kept … reason=recent`, a root that is gone has its
#         record dropped, every other one is checked and removed. The last stdout line is
#         `scratch=<path>`. Nothing the sweep meets changes the exit status or that line.
# end:    needs the lock too. Removes this run's root, whatever its age: prints
#         `removed run-id=<id> freed-kb=<n> path=<path>`, or `removed=none` when there is no root.
# status: read-only. One `root run-id=<id> size-kb=<n|unknown> path=<path>` line per record (0 for a
#         root that is gone, unknown for a root that fails a check), then
#         `roots=<n> total-kb=<n>` last, the total counting the known sizes only.
# copy:   needs the lock too. Copies the checkout the caller stands in (in a linked worktree, that
#         worktree) into <scratch root>/<folder>/repo: every top-level entry but `.git`, or only
#         the named ones. A symlink is copied as a link; nothing outside the checkout is read
#         through one. <scratch root> must equal the recorded root of the run its path names and
#         pass the checks above, and may not be at or under the checkout. <folder> is lower-case
#         letters, digits and `-`, not starting with `-`; a name is one entry of the checkout,
#         never `.`, `..`, `.git` in any letter case, or anything with a `/`. A folder that already
#         holds `repo` is refused. A copy larger than COPY_MAX_FACTOR times its source plus
#         COPY_MARGIN_KB KB is removed again, both measured with `du -sk`. Prints
#         `from=<checkout> source-kb=<n> copy-kb=<n>`, then `copy=<path>` last. Every refusal that
#         exits 1 prints one `no copy made: <reason>` line on stderr and nothing on stdout.
# A root that is kept prints `kept run-id=<id> reason=<slug> path=<path>`; path=unknown for a
# record that could not be read as one.
#
# AGE is the later of the root directory's own mtime and the mtime of the run's journal file
# <git-common-dir>/trail-blazer/journal/<run-id>.jsonl. A test that errors counts as recent.
#
# EXIT CODES: 0 = done; 1 = the root could not be created or removed, or `copy` made no copy;
# 2 = usage or environment error (usage on stderr for a usage error); 3 = the lock is not held by
# this run.
#
# HONEST LIMITS:
# - Liveness is decided by the lock. A run whose lock was cleared with `release --force` while it
#   was still going is protected only by the SCRATCH_KEEP_DAYS rule.
# - The operating system may clean the temp folder first. A root that lost its marker is then
#   reported, not removed.
# - A root that is gone (moved or renamed, say) has its record dropped and is not looked for again.
# - A checkout that was moved or renamed no longer matches its own earlier records, so those roots
#   are kept and reported. A person deletes each root AND its record file
#   <git-common-dir>/trail-blazer/scratch/<run-id>; the reports go on until the record is gone.
# - The nested check reads this checkout's records only: another checkout's root made inside one of
#   these (its TMPDIR pointing there) goes with it.
# - A partial removal restarts the age only when it deleted an entry directly under the root (that
#   changes the directory's mtime); deleting deeper entries only, or nothing, does not.
# - The owner and mount checks have no fixture.
# - A copy holds the checkout's own ignored files (a `.env` included), and any `.git` below the top
#   level.
# - A symlink with an absolute target still points there from inside a copy, so a write through it
#   reaches the original.
# - Hard-linked or sparse files can take more room in a copy than in the source, and so fail the
#   size limit.
# - The size limit is checked after the copy is written, and only on what `copy` made.
#
# Writes only the roots it makes and <git-common-dir>/trail-blazer/scratch/; makes no network call.
set -uo pipefail
export LC_ALL=C

SCRATCH_KEEP_DAYS=3
COPY_MAX_FACTOR=2
COPY_MARGIN_KB=10240
MARKER=".tbf-scratch-root"
MARKER_HEADER="trail-blazer-flow scratch root v1"

usage() {
  cat <<'EOF'
usage: harness-scratch.sh start <run-id>
       harness-scratch.sh end <run-id>
       harness-scratch.sh copy <scratch root> <folder> [<top-level name>...]
       harness-scratch.sh status
       harness-scratch.sh --help

One marked scratch root per harness run, under ${TMPDIR:-/tmp}.

  start <run-id>  Make (or reuse) the run's root and remove this checkout's expired kept roots.
                   The LAST stdout line is `scratch=<path>`.
  end <run-id>    Remove the run's root (`removed …`), or print `removed=none`.
  copy <scratch root> <folder> [<top-level name>...]
                  Copy this checkout, or only the named top-level entries, without `.git`, into
                  <scratch root>/<folder>/repo. The LAST stdout line is `copy=<path>`.
  status          Read-only: each recorded root with its size, then `roots=<n> total-kb=<n>`.

start, end and copy need the run to hold the checkout's lock (harness-lock.sh acquire).
Exit codes: 0 = done, 1 = the root could not be created or removed, or no copy was made,
2 = usage or environment error, 3 = the lock is not held by this run.
EOF
}

# runid_ok ID — the run-id shape: run-<8 digits>T<6 digits>Z-<1-10 digits> (a copy of
# harness-lock.sh's journal_runid_ok).
runid_ok() {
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

# physical_dir — the current directory's physical path, from the system's own `pwd` (found on PATH
# by `env`), never the shell built-in: on a case-insensitive disk bash's `pwd -P` keeps the letter
# case that was typed, so one folder would have two paths. Fails, printing nothing, when `pwd` fails
# or prints nothing.
physical_dir() {
  local d
  d="$(env pwd -P 2>/dev/null)" && [ -n "$d" ] && printf '%s' "$d"
}

# record_text ID PATH GITDIR
record_text() { printf '%s\nrun-id=%s\npath=%s\ngit-dir=%s\n' "$MARKER_HEADER" "$1" "$2" "$3"; }

# check_record ID — the bad-record and other-checkout checks; $reason holds the failing slug. Sets
# rec_path once the record reads as one (empty otherwise).
check_record() {
  local id="$1" f="$scratchdir/$1" p d
  rec_path=""
  reason=bad-record
  [ -d "$scratchdir" ] && [ ! -L "$scratchdir" ] || return 1
  [ -f "$f" ] && [ ! -L "$f" ] || return 1
  p="$(sed -n '3s/^path=//p' "$f" 2>/dev/null)"
  d="$(sed -n '4s/^git-dir=//p' "$f" 2>/dev/null)"
  case "$p" in ''|*[[:cntrl:]]*) return 1 ;; esac
  case "$d" in *[[:cntrl:]]*) return 1 ;; /*) ;; *) return 1 ;; esac
  record_text "$id" "$p" "$d" | cmp -s - "$f" || return 1
  rec_path="$p"
  reason=other-checkout
  [ "$d" = "$common_abs" ] || return 1
}

# name_ok ID PATH — the bad-name check.
name_ok() {
  local prefix="tbf-scratch-$1." base suffix
  case "$2" in /*) ;; *) return 1 ;; esac
  base="${2##*/}"
  case "$base" in "$prefix"??????) ;; *) return 1 ;; esac
  suffix="${base#"$prefix"}"
  case "$suffix" in *[!A-Za-z0-9]*) return 1 ;; esac
  return 0
}

# worktree_ok PATH — no registered worktree of this checkout is at or under PATH. Each listed path
# is compared as printed and, if it can be entered, as resolved; a listing that fails, or an entered
# folder that cannot be resolved, is a failed check.
worktree_ok() {
  local p="$1" list line wt real
  list="$(git worktree list --porcelain 2>/dev/null)" || return 1
  while IFS= read -r line; do
    case "$line" in "worktree "*) ;; *) continue ;; esac
    wt="${line#worktree }"
    real="$(cd "$wt" 2>/dev/null || exit 0; physical_dir)" || return 1
    case "$wt" in "$p"|"$p"/*) return 1 ;; esac
    case "$real" in "$p"|"$p"/*) return 1 ;; esac
  done <<<"$list"
  return 0
}

# nested_ok ID PATH — no other record names PATH or something under it, so removing PATH takes no
# other root with it. Every `path=` line of every other record file is compared; a record file that
# cannot be read could name anything, so it fails the check.
nested_ok() {
  local other p paths
  for other in $(record_ids); do
    [ "$other" = "$1" ] && continue
    [ -f "$scratchdir/$other" ] || continue
    paths="$(sed -n 's/^path=//p' "$scratchdir/$other" 2>/dev/null)" || return 1
    while IFS= read -r p; do
      case "$p" in "$2"|"$2"/*) return 1 ;; esac
    done <<<"$paths"
  done
  return 0
}

# path_gone PATH — nothing is at the absolute PATH, and that is established: the nearest ancestor
# that exists (a dangling link counts) is a directory that can be searched. Below a directory that
# cannot be searched everything looks missing.
path_gone() {
  local p="$1"
  [ ! -e "$p" ] || return 1
  while [ ! -e "$p" ] && [ ! -L "$p" ]; do
    p="${p%/*}"
    p="${p:-/}"
  done
  [ -d "$p" ] && [ -x "$p" ]
}

# root_gone ID — the record is this checkout's and its root is gone.
root_gone() {
  check_record "$1" && name_ok "$1" "$rec_path" && path_gone "$rec_path"
}

# enter_root ID — every check, in order. On success the shell is left INSIDE the root; on failure
# $reason holds the slug. Changes directory, so call it in a subshell only.
enter_root() {
  local id="$1" d
  check_record "$id" || return 1
  reason=bad-name;   name_ok "$id" "$rec_path" || return 1
  reason=worktree;   worktree_ok "$rec_path" || return 1
  reason=nested;     nested_ok "$id" "$rec_path" || return 1
  reason=link
  [ -d "$rec_path" ] && [ ! -L "$rec_path" ] || return 1
  cd "$rec_path" 2>/dev/null || return 1
  [ "$(physical_dir)" = "$rec_path" ] || return 1
  reason=owner;      [ -O . ] || return 1
  reason=marker
  [ -f "./$MARKER" ] && [ ! -L "./$MARKER" ] || return 1
  d="$(sed -n '4s/^git-dir=//p' "./$MARKER" 2>/dev/null)"
  [ -z "$d" ] || [ "$d" = "$common_abs" ] || reason=other-checkout
  cmp -s "$scratchdir/$id" "./$MARKER" || return 1
}

# kept_line ID SLUG — rec_path is whatever the last check_record left.
kept_line() { printf 'kept run-id=%s reason=%s path=%s\n' "$1" "$2" "${rec_path:-unknown}"; }

# something_left — the current directory holds more than the marker, or cannot be listed. An entry
# deeper down keeps its top-level directory, so one level is enough.
something_left() {
  local out
  out="$(find . -mindepth 1 -maxdepth 1 ! -name "$MARKER" 2>/dev/null)" || return 0
  [ -n "$out" ]
}

delete_contents() { find . -xdev -mindepth 1 ! -path "./$MARKER" -delete 2>/dev/null; }

# empty_here — delete what the current directory holds but the marker, with a second pass after
# granting the owner rwx on the remaining directories. Fails when something is left.
empty_here() {
  delete_contents
  something_left || return 0
  find . -xdev -type d -exec chmod u+rwx {} + 2>/dev/null
  delete_contents
  ! something_left
}

# remove_here ID PATH — the current directory is the checked root. Prints the `removed` line, or
# returns 1 with the marker and the record in place.
remove_here() {
  local id="$1" p="$2" kb
  kb="$(du -sk . 2>/dev/null)"
  kb="${kb%%[!0-9]*}"
  empty_here || return 1
  rm -f "./$MARKER" 2>/dev/null
  [ -e "./$MARKER" ] && return 1
  cd / || return 1
  if ! rmdir "$p" 2>/dev/null; then
    # Something appeared after the listing: put the marker back so a later call can finish.
    cd "$p" 2>/dev/null && [ "$(physical_dir)" = "$p" ] && [ ! -e "./$MARKER" ] && [ ! -L "./$MARKER" ] &&
      cp "$scratchdir/$id" "./$MARKER"
    return 1
  fi
  rm -f "$scratchdir/$id"
  printf 'removed run-id=%s freed-kb=%s path=%s\n' "$id" "${kb:-unknown}" "$p"
}

# remove_root ID — check, then remove; a subshell, so the caller's directory never changes.
remove_root() (
  if ! enter_root "$1"; then kept_line "$1" "$reason"; exit 1; fi
  if ! remove_here "$1" "$rec_path"; then kept_line "$1" undeletable; exit 1; fi
)

# check_root ID — the checks alone, printing the `kept` line when one fails.
check_root() (
  enter_root "$1" && exit 0
  kept_line "$1" "$reason"
  exit 1
)

# changed_recently PATH — modified within SCRATCH_KEEP_DAYS days; a test that errors counts as yes.
changed_recently() {
  local out
  out="$(find "$1" -prune -mmin "-$((SCRATCH_KEEP_DAYS * 1440))" 2>/dev/null)" || return 0
  [ -n "$out" ]
}

# root_recent ID PATH — the later of the root's mtime and the run journal's decides.
root_recent() {
  local journal="$common_abs/trail-blazer/journal/$1.jsonl"
  changed_recently "$2" && return 0
  [ -e "$journal" ] && changed_recently "$journal"
}

# sweep_one ID — another run's record: drop it, keep its root, or remove its root.
sweep_one() {
  if root_gone "$1"; then
    rm -f "$scratchdir/$1"
  elif check_record "$1" && name_ok "$1" "$rec_path" && [ -d "$rec_path" ] &&
    root_recent "$1" "$rec_path"; then
    kept_line "$1" recent
  else
    remove_root "$1"
  fi
}

# record_ids — the run-shaped names directly under the record directory, one per line.
record_ids() {
  local f id
  for f in "$scratchdir"/run-*; do
    [ -e "$f" ] || [ -L "$f" ] || continue
    id="${f##*/}"
    runid_ok "$id" && printf '%s\n' "$id"
  done
}

fail_create() {
  echo "harness-scratch.sh: could not create the scratch root: $1" >&2
  exit 1
}

require_lock() {
  local held
  held="$(cat "$common_abs/trail-blazer/lock/run-id" 2>/dev/null)"
  if [ "$held" != "$1" ]; then
    echo "harness-scratch.sh: the checkout's lock is not held by run $1 — nothing changed" >&2
    exit 3
  fi
}

cmd_start() {
  local id="$1" root phys other path=""
  require_lock "$id"
  if [ -e "$scratchdir/$id" ] || [ -L "$scratchdir/$id" ]; then
    if root_gone "$id"; then
      rm -f "$scratchdir/$id"
    else
      check_root "$id" || exit 1
      check_record "$id"
      path="$rec_path"
    fi
  fi
  if [ -z "$path" ]; then
    case "$common_abs" in
      *[[:cntrl:]]*) fail_create "the git common dir's path holds a control character" ;;
    esac
    [ ! -L "$scratchdir" ] || fail_create "$scratchdir is a symlink"
    mkdir -p "$scratchdir" 2>/dev/null || fail_create "cannot make $scratchdir"
    root="$(mktemp -d "${TMPDIR:-/tmp}/tbf-scratch-$id.XXXXXX" 2>/dev/null)" ||
      fail_create "mktemp failed under ${TMPDIR:-/tmp}"
    phys="$(cd "$root" 2>/dev/null && physical_dir)"
    case "$phys" in
      ''|*[[:cntrl:]]*) rmdir "$root" 2>/dev/null; fail_create "unusable temp folder path" ;;
    esac
    if ! { record_text "$id" "$phys" "$common_abs" > "$root/$MARKER" &&
      record_text "$id" "$phys" "$common_abs" > "$scratchdir/$id"; } 2>/dev/null; then
      rm -f "$root/$MARKER" "$scratchdir/$id"
      rmdir "$root" 2>/dev/null
      fail_create "cannot write the marker or the record"
    fi
    path="$phys"
  fi
  # Creating first means a start that timed out in the sweep can simply be run again.
  for other in $(record_ids); do
    [ "$other" = "$id" ] && continue
    sweep_one "$other"
  done
  echo "scratch=$path"
}

cmd_end() {
  local id="$1"
  require_lock "$id"
  if [ ! -e "$scratchdir/$id" ] && [ ! -L "$scratchdir/$id" ]; then
    echo "removed=none"
    exit 0
  fi
  if root_gone "$id"; then
    rm -f "$scratchdir/$id"
    echo "removed=none"
    exit 0
  fi
  remove_root "$id" || exit 1
}

# root_size ID — prints the root's size in KB, or `unknown`.
root_size() (
  local out
  root_gone "$1" && { echo 0; exit 0; }
  enter_root "$1" || { echo unknown; exit 0; }
  out="$(du -sk . 2>/dev/null)" || { echo unknown; exit 0; }
  out="${out%%[!0-9]*}"
  echo "${out:-unknown}"
)

cmd_status() {
  local id size n=0 total=0
  for id in $(record_ids); do
    size="$(root_size "$id")"
    check_record "$id"
    printf 'root run-id=%s size-kb=%s path=%s\n' "$id" "$size" "${rec_path:-unknown}"
    n=$((n + 1))
    [ "$size" = unknown ] || total=$((total + size))
  done
  echo "roots=$n total-kb=$total"
}

# copy_args_ok ROOT FOLDER [NAME...] — the shape of `copy`'s operands, checked before anything is
# read or written. Sets copy_id to the run the root's path names (its tbf-scratch-<id>.<6> part);
# whether the argument is that run's recorded root is cmd_copy's own check. On failure $reason says
# which operand is wrong.
copy_args_ok() {
  local rest name
  [ "$#" -ge 2 ] || { reason="copy needs a scratch root and a folder name"; return 1; }
  reason="not a scratch root path: '$1'"
  rest="${1##*/tbf-scratch-}"
  [ "$rest" != "$1" ] || return 1
  rest="${rest%%/*}"
  case "$rest" in *.??????) ;; *) return 1 ;; esac
  copy_id="${rest%.??????}"
  runid_ok "$copy_id" || return 1
  reason="not a folder name: '$2'"
  case "$2" in ''|-*|*[!abcdefghijklmnopqrstuvwxyz0123456789-]*) return 1 ;; esac
  shift 2
  for name in "$@"; do
    reason="not a top-level name: '$name'"
    case "$name" in ''|.|..|*/*|.[gG][iI][tT]) return 1 ;; esac
  done
  return 0
}

copy_refused() {
  echo "harness-scratch.sh: no copy made: $1" >&2
  exit 1
}

# size_kb PATH — PATH's size in KB from `du -sk`; fails when du does, or prints no number.
size_kb() {
  local got
  got="$(du -sk "$1" 2>/dev/null)" || return 1
  got="${got%%[!0-9]*}"
  [ -n "$got" ] && printf '%s' "$got"
}

# drop_copy FOLDER PATH — the current directory is the checked root. Empties FOLDER/repo from inside
# it, once that resolves to PATH, and removes it with `rmdir`.
drop_copy() {
  ( cd "./$1/repo" 2>/dev/null && [ "$(physical_dir)" = "$2" ] && empty_here ) || return 1
  rmdir "./$1/repo" 2>/dev/null
}

# cmd_copy ROOT FOLDER [NAME...] — a subshell body, because enter_root leaves the shell inside the
# root. The entries are collected as positional parameters by absolute path.
cmd_copy() (
  want="$1" folder="$2"
  shift 2
  top="$(git rev-parse --show-toplevel 2>/dev/null)"
  [ -n "$top" ] || copy_refused "no checkout here (git rev-parse --show-toplevel gave nothing)"
  top="$(cd "$top" 2>/dev/null && physical_dir)"
  [ -n "$top" ] || copy_refused "the checkout's path cannot be resolved"
  require_lock "$copy_id"
  enter_root "$copy_id" || copy_refused "the run's scratch root fails its checks (reason=$reason)"
  [ "$rec_path" = "$want" ] || copy_refused "not this run's recorded scratch root: $want"
  case "$rec_path/" in "${top%/}"/*) copy_refused "the scratch root is inside the checkout $top" ;; esac

  if [ "$#" -gt 0 ]; then
    n=$#
    while [ "$n" -gt 0 ]; do
      [ -e "$top/$1" ] || [ -L "$top/$1" ] || copy_refused "the checkout has no entry '$1'"
      set -- "$@" "$top/$1"
      shift
      n=$((n - 1))
    done
  else
    set -- "$top"/* "$top"/.[!.]* "$top"/..?*
  fi
  n=$#
  while [ "$n" -gt 0 ]; do
    e="$1"
    shift
    n=$((n - 1))
    # A pattern that matched nothing stays as typed, and names nothing.
    [ -e "$e" ] || [ -L "$e" ] || continue
    case "${e##*/}" in .[gG][iI][tT]) continue ;; esac
    set -- "$@" "$e"
  done
  [ "$#" -gt 0 ] || copy_refused "nothing to copy in $top"

  src=0
  for e in "$@"; do
    got="$(size_kb "$e")" || copy_refused "cannot read the size of $e"
    src=$((src + got))
  done

  [ ! -L "./$folder" ] || copy_refused "the folder $folder is a symlink"
  [ -d "./$folder" ] || mkdir "./$folder" 2>/dev/null || copy_refused "cannot make the folder $folder"
  mkdir "./$folder/repo" 2>/dev/null ||
    copy_refused "cannot make $folder/repo; a folder that already holds repo is taken"
  dest="$rec_path/$folder/repo"
  if [ "$(cd "./$folder/repo" 2>/dev/null && physical_dir)" != "$dest" ]; then
    rmdir "./$folder/repo" 2>/dev/null
    copy_refused "$folder/repo does not resolve to a folder in the scratch root"
  fi

  why=""
  for e in "$@"; do
    cp -RP "$e" "./$folder/repo/" 2>/dev/null || { why="cp failed on $e"; break; }
  done
  if [ -z "$why" ]; then
    limit=$((src * COPY_MAX_FACTOR + COPY_MARGIN_KB))
    if ! got="$(size_kb "./$folder/repo")"; then
      why="cannot read the size of the copy"
    elif [ "$got" -gt "$limit" ]; then
      why="the copy is $got KB, over the limit of $limit KB for $src KB of source"
    fi
  fi
  if [ -n "$why" ]; then
    drop_copy "$folder" "$dest" || why="$why; part of it is left in $dest until end removes the root"
    copy_refused "$why"
  fi
  printf 'from=%s source-kb=%s copy-kb=%s\n' "$top" "$src" "$got"
  printf 'copy=%s\n' "$dest"
)

sub="${1:-}"
case "$sub" in
  -h|--help) usage; exit 0 ;;
  start|end)
    [ "$#" -eq 2 ] || { usage >&2; exit 2; }
    if ! runid_ok "$2"; then
      echo "harness-scratch.sh: not a run id: '$2'" >&2
      usage >&2
      exit 2
    fi
    ;;
  status) [ "$#" -eq 1 ] || { usage >&2; exit 2; } ;;
  copy)
    shift
    if ! copy_args_ok "$@"; then
      echo "harness-scratch.sh: $reason" >&2
      usage >&2
      exit 2
    fi
    ;;
  *) usage >&2; exit 2 ;;
esac

common="$(git rev-parse --git-common-dir 2>/dev/null)"
if [ -z "$common" ]; then
  echo "harness-scratch.sh: not inside a git repository (git rev-parse --git-common-dir failed)" >&2
  exit 2
fi
common_abs="$(cd "$common" 2>/dev/null && physical_dir)"
if [ -z "$common_abs" ]; then
  echo "harness-scratch.sh: could not resolve the git common dir to an absolute path: $common" >&2
  exit 2
fi
scratchdir="$common_abs/trail-blazer/scratch"
rec_path=""
reason=""

case "$sub" in
  start)  cmd_start "$2" ;;
  end)    cmd_end "$2" ;;
  status) cmd_status ;;
  copy)   cmd_copy "$@" ;;
esac
