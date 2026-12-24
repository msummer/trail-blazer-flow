#!/usr/bin/env bash
#
# forge-gitlab.sh — the GitLab backend of the forge layer (ADR 0003, docs/reference/forge.md,
# "The GitLab mapping"). Only bin/forge.sh runs this script, from its own directory, after it has
# validated the verb and its arguments; it is never granted a permission entry of its own and never
# invoked by name from a skill. `--host` never reaches it: forge.sh consumes it.
#
# Six verbs are implemented. Each is answered from GitLab's REST API with
# `glab api <path> --method GET [--paginate]` and `jq`, never with another `glab` command, so no
# default of a wrapped command matters and nothing on GitLab is ever written (the only files this
# script writes are the role cache's, below). The whole answer is built before it is printed, and a
# call that cannot be read fails the whole verb with nothing on stdout.
# `glab`'s own stderr passes through; the body of a failed call is never printed.
#
#   auth check                   GET user; requires a numeric id and prints `gitlab: signed in`,
#                                never the user document (exit 127 when glab is not installed)
#   repo info --json F [--jq J]  GET projects/:id. nameWithOwner is path_with_namespace, url is
#                                web_url, defaultBranchRef is {name: default_branch or ""}
#   issue list --state open [--label X]... [--without-label X]... --json F [--limit N] [--jq J]
#                                GET projects/:id/issues?scope=all&state=opened
#                                &order_by=created_at&sort=desc&per_page=100, then &labels=A,B,
#                                then &not[labels]=C,D, paged to the end
#   issue list --direct [--milestone T] --state S [--label X]... --json F [--limit N] [--jq J]
#                                the same, with state=opened, closed or all, and
#                                &milestone=<T, URL-encoded> last
#   issue view N --json F [--jq J]
#                                GET projects/:id/issues/N
#   issue authors                the plain open list, then one line per issue:
#                                "<iid> <association> <username>" (association MISSING for an
#                                author with no usable id; username `unknown` unless it is wholly
#                                [A-Za-z0-9._-])
#   issue label-events N LABEL   GET projects/:id/issues/N/resource_label_events: the time of each
#                                add or remove event for LABEL. An event whose label is null (a
#                                deleted label) fails the verb: "cannot tell" is not "no event".
#   issue label-events N LABEL --added-and-closed
#                                "labeled <time> <actor>" for each add of LABEL, and "closed <time>
#                                <actor>" for each closed event of projects/:id/issues/N/
#                                resource_state_events, merged by time. An event whose label is
#                                null is skipped, which only removes an approval.
#
# Every other verb exits 2 with one stderr line, before any tool check and without a call. On this
# backend a failed or unreadable call exits 1, never 2.
#
# Issue fields accepted by --json, and no other: number, title, body, url, state, stateReason,
# author, labels, comments.
#   number        the issue's iid (for `issue view`, it must be the number asked for)
#   title, body   title; description, or ""
#   url           web_url
#   state         opened is OPEN, closed is CLOSED; anything else fails the verb
#   stateReason   closed: COMPLETED when the last `closed` state event names a merge request or a
#                 commit, else NOT_PLANNED. Open: REOPENED when the last state event is
#                 `reopened`, else "". Read from resource_state_events, one call per issue.
#   author        {login: author.username, or null}
#   labels        [{name}]
#   comments      the issue's notes that are not system notes, oldest first, read from
#                 projects/:id/issues/N/notes, one call per issue. Each is {author:{login},
#                 authorAssociation, body, createdAt, url}: body byte for byte, url
#                 <web_url>#note_<id>. There is deliberately NO includesCreatedEdit key:
#                 bin/find-implementation-work.sh reads `false` there as "never edited", and with
#                 the key absent and a #note_ url it cannot conclude an approval covers a plan.
#
# After paging, `issue list` filters again here (state, every --label present, no --without-label
# present, an exact milestone title), then cuts to --limit (30 when absent; 0 is refused). A label
# or milestone spelled `none` or `any`, in any case, is refused: GitLab gives those words a meaning.
#
# authorAssociation comes from the author's access level on the project, read from
# projects/:id/members/all?per_page=100&user_ids[]=…, at most 50 ids per call, and matched on the
# user id. Levels match exactly: 50 is OWNER, 40 is MEMBER, 30 is COLLABORATOR, everything else is
# NONE. So is a user absent from the answer, one whose state is not `active`, and one whose
# membership_state is present and not `active`; an id listed twice takes the lower level.
#
# Role cache: off unless the caller sets HARNESS_FORGE_CACHE_DIR to a directory it owns
# (bin/harness-status.sh does, for one run). Without it every verb reads the roles afresh. One file
# per user, gitlab-role-<id>.json, holds {scope, id, role, read_at}: scope is the project url (the
# part of the issues' web_url before /-/), read_at is jq's `now` taken just before the member
# lookup starts, one value for every entry of that lookup, so a slow answer or a late write does
# not make a role look newer; when it cannot be taken, nothing is stored. Only roles from a
# successful, validated member answer are written, NONE for an id it did not list included, each
# through a temporary file and mv. The role is read fresh instead when:
#   - the directory is not an absolute path to a directory of this user, is a symlink, or `ls -ld`
#     does not report drwx------ for it (a trailing @ or . allowed, + not). One stderr line.
#   - the file is not a regular file, is a symlink, or does not hold one object
#   - scope or id differs, or role is not one of the four words
#   - the age is not 0 to 900 seconds (a future time is ignored)
#   - the issues of one answer do not all give the same, non-empty scope
# A cache that cannot be read or written never fails a verb.
#
# Timestamps: only YYYY-MM-DDTHH:MM:SS, an optional fraction, then Z or ±HH:MM is accepted, and it
# is printed as UTC whole seconds with a Z, the form callers compare as strings.
#
# Host: glab falls back to gitlab.com when it has no signed-in host for the directory, which would
# read a same-named project there. So every project or issue web_url must be an http(s) url on the
# expected host: the first non-empty of GITLAB_HOST, GITLAB_URI and GITLAB_URL, else the host of
# the origin remote. `issue label-events` carries no url; an empty list carries none either.
#
# --jq J runs `jq -rc` over the answer, a null result printing an empty line.
#
# Exit codes: 0 the answer is on stdout; 1 a call failed or returned something unreadable; 2 a
# usage error, an unsupported field, or a verb not implemented; 127 `auth check` without glab.
# Requires: glab (signed in to the project's host), jq, and git for the origin remote; mktemp, ls,
# mv and rm when a cache directory is set.
set -uo pipefail
export LC_ALL=C
# With this set, glab prints the HTTP requests and responses, headers included, to stderr.
unset GLAB_DEBUG_HTTP

# die MESSAGE: a usage error, an unsupported field or verb.
die() {
  echo "forge-gitlab.sh: $1" >&2
  exit 2
}

# fail MESSAGE: a call failed or was unreadable. Inside $( ) this leaves only the subshell, so
# every capture of a function that can fail is followed by `|| exit 1`.
fail() {
  echo "forge-gitlab.sh: $1" >&2
  exit 1
}

# The jq definitions the verbs share. JSON documents reach jq on stdin, never as an argument: a long
# comment thread can exceed the argument limit.
JQ_DEFS='
def posint: type == "number" and . >= 1 and . == floor;
def plain_name: type == "string" and length > 0 and (explode | all(.[]; (. >= 48 and . <= 57) or (. >= 65 and . <= 90) or (. >= 97 and . <= 122) or . == 45 or . == 46 or . == 95));
def username: (.username? // null) | if plain_name then . else "unknown" end;
def author_key: if (.author | type) == "object" and (.author.id | posint) then (.author.id | floor | tostring) else "" end;
def urlhost:
  if type != "string" then ""
  else ascii_downcase
    | (if startswith("https://") then .[8:] elif startswith("http://") then .[7:] else "" end)
    | (split("/")[0] // "") | (split("@")[-1] // "")
    | if startswith("[") then (split("]")[0] + "]") else (split(":")[0] // "") end
  end;
def ghtime:
  if type == "string" and test("\\A[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}(\\.[0-9]+)?(Z|[+-][0-9]{2}:[0-9]{2})\\z")
  then (.[0:19] + "Z" | fromdateiso8601) as $t
    | (if endswith("Z") then 0
       else .[-6:] as $o
         | (($o[1:3] | tonumber) * 3600 + ($o[4:6] | tonumber) * 60) * (if $o[0:1] == "-" then -1 else 1 end)
       end) as $off
    | ($t - $off) | todate
  else error("unreadable timestamp") end;
'

# api_one PATH: one GET that returns one JSON object. Prints it, or fails the verb.
api_one() {
  local out
  out="$(glab api "$1" --method GET </dev/null)" || fail "GET $1 failed"
  jq -c -s 'if length == 1 and (.[0] | type) == "object" then .[0] else error("not one object") end' <<<"$out" 2>/dev/null \
    || fail "GET $1 did not return one JSON object"
}

# api_list PATH: a GET returning a JSON array of objects, paged to the end. One merged array and one
# array per page are both accepted. Empty output is a failure, never an empty list.
api_list() {
  local out
  out="$(glab api "$1" --method GET --paginate </dev/null)" || fail "GET $1 failed"
  jq -c -s 'if length > 0 and all(.[]; type == "array") and all(.[][]; type == "object") then add else error("not an array of objects") end' <<<"$out" 2>/dev/null \
    || fail "GET $1 did not return a JSON array of objects"
}

# host_of URL: the host, lower-cased, without scheme, user, port or path. An scp-style
# user@host:path reads the same way.
host_of() {
  local u="$1"
  case "$u" in
    *://*) u="${u#*://}" ;;
  esac
  u="${u%%/*}"
  u="${u##*@}"
  case "$u" in
    "["*) u="${u%%]*}]" ;;
    *) u="${u%%:*}" ;;
  esac
  printf '%s' "$u" | tr 'A-Z' 'a-z'
}

# need_host: sets expected_host, or fails the verb. Call it in the current shell.
expected_host=""
need_host() {
  local url="${GITLAB_HOST:-${GITLAB_URI:-${GITLAB_URL:-}}}"
  if [ -z "$url" ]; then
    url="$(git remote get-url origin 2>/dev/null)" || url=""
  fi
  expected_host="$(host_of "$url")"
  [ -n "$expected_host" ] || fail "cannot tell which GitLab host this repository is on — set GITLAB_HOST to the project's host"
}

wrong_host() {
  fail "an answer's web_url is not on the expected GitLab host — set GITLAB_HOST to the project's host"
}

# check_issues ARRAY: every raw issue has the shape the mapping reads, and is on the expected host.
check_issues() {
  jq -e "$JQ_DEFS"'
    all(.[]; (.iid | posint) and (.title | type) == "string"
             and ((.description | type) == "string" or .description == null)
             and (.state == "opened" or .state == "closed")
             and (.labels | type) == "array" and all(.labels[]; type == "string"))' <<<"$1" >/dev/null 2>&1 \
    || fail "GitLab returned an issue this backend cannot read"
  jq -e --arg host "$expected_host" "$JQ_DEFS"'all(.[]; (.web_url | urlhost) == $host)' <<<"$1" >/dev/null 2>&1 || wrong_host
}

# read_roles IDS: IDS is one user id per line (digits). Prints {"<id>": "<role>"} for every
# member the server returned; an id it did not return is absent, and the reader takes NONE.
read_roles() {
  local id chunk="" n=0 page members=""
  for id in $1; do
    chunk="$chunk&user_ids[]=$id"
    n=$((n + 1))
    if [ "$n" -eq 50 ]; then
      page="$(api_list "projects/:id/members/all?per_page=100$chunk")" || exit 1
      members="$members$page
"
      chunk=""
      n=0
    fi
  done
  if [ "$n" -gt 0 ]; then
    page="$(api_list "projects/:id/members/all?per_page=100$chunk")" || exit 1
    members="$members$page
"
  fi
  jq -c -s '
    def rank:
      if .state != "active" then 0
      elif has("membership_state") and .membership_state != "active" then 0
      elif .access_level == 50 then 50
      elif .access_level == 40 then 40
      elif .access_level == 30 then 30
      else 0 end;
    (add // [])
    | if all(.[]; (.id | type) == "number" and (.access_level | type) == "number") then . else error("member") end
    | map({key: (.id | tostring), rank: rank})
    | group_by(.key)
    | map({key: .[0].key,
           value: (map(.rank) | min
                   | if . == 50 then "OWNER" elif . == 40 then "MEMBER" elif . == 30 then "COLLABORATOR" else "NONE" end)})
    | from_entries' <<<"$members" 2>/dev/null || fail "the member list is not readable"
}

ROLE_CACHE_TTL=900

# usable_cache_dir: prints HARNESS_FORGE_CACHE_DIR when its entries can be trusted, else fails.
usable_cache_dir() {
  local dir="$HARNESS_FORGE_CACHE_DIR" mode
  # With a trailing / or /. the symlink test and ls would look at the link's target.
  while :; do
    case "$dir" in
      ?*/) dir="${dir%/}" ;;
      ?*/.) dir="${dir%/.}" ;;
      *) break ;;
    esac
  done
  case "$dir" in
    /*) ;;
    *) return 1 ;;
  esac
  [ ! -L "$dir" ] && [ -O "$dir" ] || return 1
  mode="$(ls -ld "$dir" 2>/dev/null)" || return 1
  # The leading d is what makes this a directory.
  case "${mode%% *}" in
    drwx------|drwx------@|drwx------.) printf '%s' "$dir" ;;
    *) return 1 ;;
  esac
}

# scope_of ISSUES: the project url that every issue's web_url starts with (the part before /-/),
# or nothing when they do not all give the same one.
scope_of() {
  jq -r '[.[].web_url | if contains("/-/") then split("/-/")[0] else "" end] | unique
    | if length == 1 then .[0] else "" end' <<<"$1" 2>/dev/null | tr -d '\r'
}

# cached_role FILE SCOPE ID: prints the role of a usable entry, or nothing.
cached_role() {
  [ ! -L "$1" ] && [ -f "$1" ] || return 0
  jq -r -s --arg scope "$2" --arg id "$3" --argjson ttl "$ROLE_CACHE_TTL" '
    (if length == 1 then .[0] else empty end)
    | select(.scope == $scope and .id == ($id | tonumber))
    | select(.role == "OWNER" or .role == "MEMBER" or .role == "COLLABORATOR" or .role == "NONE")
    | (now - .read_at) as $age
    | select($age >= 0 and $age <= $ttl)
    | .role' "$1" 2>/dev/null | tr -d '\r'
}

# store_role DIR SCOPE ID ROLE READ_AT: writes one entry through a temporary file and mv. Best
# effort.
store_role() {
  local target="$1/gitlab-role-$3.json" tmp
  # mv would move the file into a directory, or through a link to one, instead of replacing it.
  [ ! -d "$target" ] || return 0
  tmp="$(mktemp "$1/.role.XXXXXX" 2>/dev/null)" || return 0
  { jq -n -c --arg scope "$2" --arg id "$3" --arg role "$4" --argjson at "$5" \
      '{scope: $scope, id: ($id | tonumber), role: $role, read_at: $at}' >"$tmp" 2>/dev/null \
    && mv -f "$tmp" "$target" 2>/dev/null; } || rm -f "$tmp"
}

# lookup_roles IDS ISSUES: IDS as for read_roles, ISSUES the raw issues the answer is built from.
# Prints {"<id>": "<role>"}, taking what it can from the role cache and reading the rest.
lookup_roles() {
  local id role dir="" scope="" hits="" ask="" fresh at=""
  if [ -n "$1" ] && [ -n "${HARNESS_FORGE_CACHE_DIR:-}" ]; then
    if dir="$(usable_cache_dir)"; then
      scope="$(scope_of "$2")" || scope=""
      [ -n "$scope" ] || dir=""
    else
      dir=""
      echo "forge-gitlab.sh: HARNESS_FORGE_CACHE_DIR is not a private directory of this user, so no role is cached" >&2
    fi
  fi
  for id in $1; do
    role=""
    if [ -n "$dir" ]; then
      role="$(cached_role "$dir/gitlab-role-$id.json" "$scope" "$id")" || role=""
    fi
    if [ -n "$role" ]; then
      hits="$hits{\"$id\":\"$role\"}
"
    else
      ask="$ask$id
"
    fi
  done
  # Before the calls: the entries written below age from here.
  if [ -n "$dir" ]; then at="$(jq -n now 2>/dev/null | tr -d '\r')" || at=""; fi
  fresh="$(read_roles "$ask")" || exit 1
  if [ -n "$dir" ] && [ -n "$at" ]; then
    for id in $ask; do
      role="$(jq -r --arg id "$id" '.[$id] // "NONE"' <<<"$fresh" | tr -d '\r')" \
        && store_role "$dir" "$scope" "$id" "$role" "$at"
    done
  fi
  jq -c -s 'add // {}' <<<"$hits$fresh" || fail "could not build the role list"
}

# wants FIELDS NAME: NAME is among the comma-separated FIELDS.
wants() {
  case ",$1," in
    *",$2,"*) return 0 ;;
  esac
  return 1
}

# check_fields VERB FIELDS ALLOWED: every name in FIELDS is one of the space-separated ALLOWED.
check_fields() {
  local f rest="$2,"
  while [ -n "$rest" ]; do
    f="${rest%%,*}"
    rest="${rest#*,}"
    case " $3 " in
      *" $f "*) ;;
      *) die "$1: unknown JSON field '$f' (the GitLab backend knows: $3)" ;;
    esac
  done
}

ISSUE_FIELDS="number title body url state stateReason author labels comments"

# render_issues ARRAY FIELDS: the raw issues as the contract's issue objects, cut to FIELDS. Notes
# and state events are read only when a field needs them, and only for the issues in ARRAY.
render_issues() {
  local raw="$1" fields="$2" numbers n answer line stream="" ids roles="{}"
  if wants "$fields" comments || wants "$fields" stateReason; then
    numbers="$(jq -r '.[].iid | floor' <<<"$raw" | tr -d '\r')" || fail "could not read the issue numbers"
    for n in $numbers; do
      if wants "$fields" comments; then
        answer="$(api_list "projects/:id/issues/$n/notes?order_by=created_at&sort=asc&per_page=100")" || exit 1
        line="$(jq -c --argjson n "$n" '
          if all(.[]; (.id | type) == "number" and (.body | type) == "string"
                      and (.created_at | type) == "string" and (.system | type) == "boolean")
          then {iid: $n, notes: [.[] | select(.system == false)]}
          else error("note") end' <<<"$answer" 2>/dev/null)" || fail "the notes of issue $n are not readable"
        stream="$stream$line
"
      fi
      if wants "$fields" stateReason; then
        answer="$(api_list "projects/:id/issues/$n/resource_state_events?per_page=100")" || exit 1
        line="$(jq -c --argjson n "$n" '
          if all(.[]; (.id | type) == "number" and (.state | type) == "string" and (.created_at | type) == "string")
          then {iid: $n, events: .}
          else error("event") end' <<<"$answer" 2>/dev/null)" || fail "the state events of issue $n are not readable"
        stream="$stream$line
"
      fi
    done
  fi
  if wants "$fields" comments; then
    ids="$(jq -r -n "$JQ_DEFS"'[inputs | .notes? // [] | .[] | author_key | select(. != "")] | unique | .[]' <<<"$stream" | tr -d '\r')" \
      || fail "could not read the comment authors"
    roles="$(lookup_roles "$ids" "$raw")" || exit 1
  fi
  jq -n -c --arg fields "$fields" "$JQ_DEFS"'
    def reason($state; $events):
      ($events | sort_by([(.created_at | ghtime), .id])) as $ev
      | if $state == "opened" then (if ($ev | last | .state) == "reopened" then "REOPENED" else "" end)
        else ([ $ev[] | select(.state == "closed") ] | last) as $c
          | (if $c != null and ($c.source_merge_request_id != null or $c.source_commit != null)
             then "COMPLETED" else "NOT_PLANNED" end)
        end;
    def comments($web; $roles):
      [ .[] | {t: (.created_at | ghtime), id: .id, n: .} ]
      | sort_by([.t, .id])
      | map({author: {login: (.n.author.username? // null)},
             authorAssociation: ($roles[(.n | author_key)] // "NONE"),
             body: .n.body,
             createdAt: .t,
             url: ($web + "#note_" + (.id | tostring))});
    input as $issues | input as $roles
    | [inputs] as $extra
    | ($extra | map(select(has("notes")) | {key: (.iid | tostring), value: .notes}) | from_entries) as $notes
    | ($extra | map(select(has("events")) | {key: (.iid | tostring), value: .events}) | from_entries) as $events
    | ($fields | split(",")) as $f
    | [ $issues[]
        | (.iid | floor | tostring) as $k
        | { number: (.iid | floor),
            title: .title,
            body: (.description // ""),
            url: .web_url,
            state: (if .state == "opened" then "OPEN" else "CLOSED" end),
            stateReason: reason(.state; $events[$k] // []),
            author: {login: (.author.username? // null)},
            labels: [ .labels[] | {name: .} ],
            comments: (.web_url as $web | $notes[$k] // [] | comments($web; $roles)) }
        | with_entries(select(.key as $x | $f | index($x))) ]' <<<"$raw
$roles
$stream" 2>/dev/null || fail "could not build the answer (an unreadable timestamp, for one)"
}

# emit DOC JQ_GIVEN FILTER: prints the answer, or what FILTER makes of it. The newline before the
# closing parenthesis keeps a filter ending in a comment from swallowing it.
emit() {
  local out
  if [ "$2" -eq 0 ]; then
    printf '%s\n' "$1"
    return 0
  fi
  out="$(jq -rc "($3
) | if . == null then \"\" else . end" <<<"$1" && printf x)" || fail "the --jq filter failed"
  printf '%s' "${out%x}"
}

# not_reserved FLAG VALUE: GitLab reads the label or milestone `none` and `any` as "no value" and
# "any value".
not_reserved() {
  case "$2" in
    [Nn][Oo][Nn][Ee]|[Aa][Nn][Yy]) die "issue list: $1 '$2' is a reserved word on GitLab" ;;
  esac
}

issue_list() {
  local direct=0 state="" json="" limit=30 jqf="" have_jq=0 milestone="" have_milestone=0 with="" without=""
  local path encoded all issues rendered
  while [ "$#" -gt 0 ]; do
    if [ "$1" = "--direct" ]; then
      direct=1
      shift
      continue
    fi
    [ "$#" -ge 2 ] || die "issue list: $1 needs a value"
    case "$1" in
      --state) state="$2" ;;
      --label) not_reserved "$1" "$2"; with="$with${with:+,}$2" ;;
      --without-label) not_reserved "$1" "$2"; without="$without${without:+,}$2" ;;
      --milestone) not_reserved "$1" "$2"; milestone="$2"; have_milestone=1 ;;
      --json) json="$2" ;;
      --limit) limit="$2" ;;
      --jq) jqf="$2"; have_jq=1 ;;
      *) die "issue list: unknown argument '$1'" ;;
    esac
    shift 2
  done
  case "$state" in
    open) state="opened" ;;
    closed|all) [ "$direct" -eq 1 ] || die "issue list: --state $state is not supported" ;;
    *) die "issue list: --state $state is not supported" ;;
  esac
  case "$limit" in
    ""|*[!0-9]*) die "issue list: --limit must be a number" ;;
  esac
  while [ "${limit#0}" != "$limit" ]; do limit="${limit#0}"; done
  [ -n "$limit" ] || die "issue list: --limit 0 is not supported"
  check_fields "issue list" "$json" "$ISSUE_FIELDS"
  need_host

  path="projects/:id/issues?scope=all&state=$state&order_by=created_at&sort=desc&per_page=100"
  [ -z "$with" ] || path="$path&labels=$with"
  [ -z "$without" ] || path="$path&not[labels]=$without"
  if [ "$have_milestone" -eq 1 ]; then
    encoded="$(jq -rn --arg t "$milestone" '$t | @uri' | tr -d '\r')" || fail "could not encode the milestone title"
    path="$path&milestone=$encoded"
  fi
  all="$(api_list "$path")" || exit 1
  check_issues "$all"
  # The same filters again, so a server that ignores or reinterprets one cannot widen the answer.
  issues="$(jq -c --arg state "$state" --arg with "$with" --arg without "$without" \
    --arg milestone "$milestone" --argjson have_milestone "$have_milestone" --arg limit "$limit" '
    [ .[]
      | select($state == "all" or .state == $state)
      | .labels as $l
      | select(all($with | split(",")[]; . as $w | $l | index($w) != null))
      | select(all($without | split(",")[]; . as $w | $l | index($w) == null))
      | select($have_milestone == 0 or (.milestone.title? == $milestone)) ]
    | .[0:($limit | tonumber)]' <<<"$all" 2>/dev/null)" || fail "could not filter the issue list"
  rendered="$(render_issues "$issues" "$json")" || exit 1
  emit "$rendered" "$have_jq" "$jqf"
}

issue_view() {
  [ "$#" -ge 1 ] || die "issue view: an issue number is required"
  local number="$1" json="" jqf="" have_jq=0 issue rendered doc
  shift
  while [ "$#" -gt 0 ]; do
    [ "$#" -ge 2 ] || die "issue view: $1 needs a value"
    case "$1" in
      --json) json="$2" ;;
      --jq) jqf="$2"; have_jq=1 ;;
      *) die "issue view: unknown argument '$1'" ;;
    esac
    shift 2
  done
  case "$number" in
    ""|*[!0-9]*) die "issue view: '$number' is not an issue number" ;;
  esac
  while [ "${number#0}" != "$number" ]; do number="${number#0}"; done
  [ -n "$number" ] || number=0
  check_fields "issue view" "$json" "$ISSUE_FIELDS"
  need_host

  issue="$(api_one "projects/:id/issues/$number")" || exit 1
  check_issues "[$issue]"
  jq -e --arg n "$number" '.iid == ($n | tonumber)' <<<"$issue" >/dev/null 2>&1 \
    || fail "GitLab answered for a different issue than number $number"
  rendered="$(render_issues "[$issue]" "$json")" || exit 1
  doc="$(jq -c '.[0]' <<<"$rendered")" || fail "could not build issue $number"
  emit "$doc" "$have_jq" "$jqf"
}

issue_authors() {
  [ "$#" -eq 0 ] || die "issue authors takes no arguments"
  local all open ids roles lines
  need_host
  all="$(api_list "projects/:id/issues?scope=all&state=opened&order_by=created_at&sort=desc&per_page=100")" || exit 1
  check_issues "$all"
  open="$(jq -c '[.[] | select(.state == "opened")]' <<<"$all")" || fail "could not filter the issue list"
  ids="$(jq -r "$JQ_DEFS"'[.[] | author_key | select(. != "")] | unique | .[]' <<<"$open" | tr -d '\r')" \
    || fail "could not read the issue authors"
  roles="$(lookup_roles "$ids" "$open")" || exit 1
  lines="$(jq -r -n "$JQ_DEFS"'
    input as $issues | input as $roles
    | $issues[]
    | author_key as $k
    | "\(.iid | floor) \(if $k == "" then "MISSING" else ($roles[$k] // "NONE") end) \(.author | username)"' <<<"$open
$roles" | tr -d '\r')" || fail "could not build the author list"
  [ -z "$lines" ] || printf '%s\n' "$lines"
}

issue_label_events() {
  [ "$#" -ge 2 ] || die "issue label-events: a number and a label are required"
  local number="$1" label="$2" both=0 events states lines
  if [ "$#" -eq 3 ] && [ "$3" = "--added-and-closed" ]; then
    both=1
  elif [ "$#" -ne 2 ]; then
    die "issue label-events: unknown argument '$3'"
  fi
  case "$number" in
    ""|*[!0-9]*) die "issue label-events: '$number' is not an issue number" ;;
  esac

  events="$(api_list "projects/:id/issues/$number/resource_label_events?per_page=100")" || exit 1
  jq -e 'all(.[]; (.id | type) == "number" and (.created_at | type) == "string" and (.action == "add" or .action == "remove"))' \
    <<<"$events" >/dev/null 2>&1 || fail "the label events of issue $number are not readable"
  if [ "$both" -eq 0 ]; then
    lines="$(jq -r --arg label "$label" "$JQ_DEFS"'
      if any(.[]; (.label | type) != "object" or (.label.name | type) != "string") then error("unnamed label") else . end
      | [ .[] | select(.label.name == $label) | {t: (.created_at | ghtime), id} ]
      | sort_by([.t, .id]) | .[].t' <<<"$events" 2>/dev/null | tr -d '\r')" \
      || fail "an event of issue $number names no label or has an unreadable time, so its label history cannot be told"
  else
    states="$(api_list "projects/:id/issues/$number/resource_state_events?per_page=100")" || exit 1
    jq -e 'all(.[]; (.id | type) == "number" and (.state | type) == "string" and (.created_at | type) == "string")' \
      <<<"$states" >/dev/null 2>&1 || fail "the state events of issue $number are not readable"
    lines="$(jq -r -n --arg label "$label" "$JQ_DEFS"'
      input as $labels | input as $states
      | [ ($labels[] | select(.action == "add" and (.label | type) == "object" and .label.name == $label)
           | {e: "labeled", t: (.created_at | ghtime), id, who: (.user | username)}),
          ($states[] | select(.state == "closed")
           | {e: "closed", t: (.created_at | ghtime), id, who: (.user | username)}) ]
      | sort_by([.t, .id]) | .[] | "\(.e) \(.t) \(.who)"' <<<"$events
$states" 2>/dev/null | tr -d '\r')" || fail "an event of issue $number has an unreadable time"
  fi
  [ -z "$lines" ] || printf '%s\n' "$lines"
}

repo_info() {
  local json="" jqf="" have_jq=0 project doc
  while [ "$#" -gt 0 ]; do
    [ "$#" -ge 2 ] || die "repo info: $1 needs a value"
    case "$1" in
      --json) json="$2" ;;
      --jq) jqf="$2"; have_jq=1 ;;
      *) die "repo info: unknown argument '$1'" ;;
    esac
    shift 2
  done
  check_fields "repo info" "$json" "nameWithOwner url defaultBranchRef"
  need_host

  project="$(api_one "projects/:id")" || exit 1
  jq -e '(.path_with_namespace | type) == "string" and ((.default_branch | type) == "string" or .default_branch == null)' \
    <<<"$project" >/dev/null 2>&1 || fail "GitLab returned a project this backend cannot read"
  jq -e --arg host "$expected_host" "$JQ_DEFS"'(.web_url | urlhost) == $host' <<<"$project" >/dev/null 2>&1 || wrong_host
  doc="$(jq -c --arg fields "$json" '
    ($fields | split(",")) as $f
    | {nameWithOwner: .path_with_namespace, url: .web_url, defaultBranchRef: {name: (.default_branch // "")}}
    | with_entries(select(.key as $x | $f | index($x)))' <<<"$project")" || fail "could not build the answer"
  emit "$doc" "$have_jq" "$jqf"
}

auth_check() {
  [ "$#" -eq 0 ] || die "auth check takes no arguments"
  local user
  user="$(api_one "user")" || exit 1
  jq -e '(.id | type) == "number"' <<<"$user" >/dev/null 2>&1 || fail "the signed-in user has no numeric id"
  echo "gitlab: signed in"
}

group="${1:-}"
verb="${2:-}"
case "$group $verb" in
  "auth check"|"repo info"|"issue list"|"issue view"|"issue authors"|"issue label-events") ;;
  *) die "'$group $verb' is not implemented for GitLab yet (#684)" ;;
esac
shift 2
if [ "$group $verb" = "auth check" ] && ! command -v glab >/dev/null 2>&1; then
  echo "forge-gitlab.sh: glab (GitLab CLI) is not installed" >&2
  exit 127
fi
command -v jq >/dev/null 2>&1 || fail "jq is not installed"
command -v glab >/dev/null 2>&1 || fail "glab (GitLab CLI) is not installed"

case "$group $verb" in
  "auth check") auth_check "$@" ;;
  "repo info") repo_info "$@" ;;
  "issue list") issue_list "$@" ;;
  "issue view") issue_view "$@" ;;
  "issue authors") issue_authors "$@" ;;
  "issue label-events") issue_label_events "$@" ;;
esac
