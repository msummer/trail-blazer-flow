#!/usr/bin/env bash
#
# forge-gitlab.sh
# USAGE: forge-gitlab.sh <group> <verb> [arguments...]
#
# The GitLab backend of bin/forge.sh. Run by forge.sh only: no other script, skill or agent calls
# it. It takes the verbs and arguments documented in forge.sh's header and answers each from
# GitLab's REST API, in the shape the GitHub backend's callers already read: GitHub's field names
# and value vocabularies (ADR 0003 decision 4).
#
# SPIKE (#684): only the four read verbs bin/find-planning-work.sh needs. Read only: every call
# is a GET.
#
# Unlike the GitHub backend, a verb here is several API calls plus a jq program, not one command
# that replaces this process. So the output is built in full first and printed once, at the end:
# a failed call prints nothing on stdout, and the caller's "retry, then fail closed" rule sees an
# exit status of 1, never half an answer.
#
# How GitLab maps to the contract:
#   number             the issue's iid (the number in the project, not the global id)
#   url                the issue's web_url
#   state              opened is OPEN, anything else is CLOSED
#   author.login       the author's username
#   comments           the issue's notes, oldest first, without system notes (GitLab writes
#                      those itself for label, state and assignment changes). A comment's url is
#                      the issue's web_url plus "#note_<id>", because a note has no url field.
#   authorAssociation  the author's access level on the project, read from
#                      projects/:id/members/all/<user id>, which counts access inherited from a
#                      parent group or an invited group: 50 is OWNER, 40 is MEMBER, 30 is
#                      COLLABORATOR. A lower level, a member whose state is not active, a user
#                      with no access (HTTP 404) and an author with no user id are NONE.
#   createdAt, events  GitLab's timestamps carry milliseconds (and an offset when the instance
#                      is not on UTC). They are printed as GitHub prints them, in UTC with whole
#                      seconds and a Z, because callers compare them as strings.
#   stateReason        (issue view only) for a closed issue, COMPLETED when its last "closed"
#                      state event names a merge request or a commit, else NOT_PLANNED. For an
#                      open issue, REOPENED when its last state event is "reopened", else "".
#
#   issue list          projects/:id/issues?state=opened, with labels= and not[labels]=, paged to
#                         the end, newest first, cut to --limit. With "comments" among the
#                         fields: one notes read per issue listed.
#   issue view          projects/:id/issues/<number>, plus its notes when "comments" is asked
#                         for and its resource_state_events when "stateReason" is.
#   issue authors       projects/:id/issues?state=opened, paged to the end, then one membership
#                         read per distinct author.
#   issue label-events  projects/:id/issues/<number>/resource_label_events, paged to the end.
#                         Both "add" and "remove" events of the label count.
#
# Fields --json accepts: number, title, url, state, author, labels, comments, and for issue view
# also stateReason. Any other field is a usage error, as an unknown field is for gh.
#
# Membership cache. Each access level is read once per process. A planning pass runs this script
# many times, so when HARNESS_FORGE_CACHE_DIR names an existing directory, each answer is also
# kept there as a file gitlab-role-<user id> and read back by later runs of this script. The
# directory must belong to one pass over one project and be removed after it: a role that
# outlives the pass would keep a person trusted after their access was taken away. No caller
# sets the variable yet.
#
# Project: the API path uses glab's ":id" placeholder, which glab fills in from the origin
# remote of the checkout it runs in. Sign-in is glab's own (glab auth login, or GITLAB_TOKEN
# together with GITLAB_HOST). A token never passes through this script.
#
# Exit codes:
#   2  usage error (message on stderr, no stdout)
#   1  an API call failed or returned something this script cannot read (glab's message on
#      stderr, no stdout)
#   0  the answer is on stdout
#
# Requires: glab (signed in to the repo's host), jq. Run from anywhere inside the repo.
set -uo pipefail
export LC_ALL=C

die() {
  echo "forge-gitlab.sh: $1" >&2
  exit 2
}

# fail MESSAGE: an API call failed. Exit 1, so a caller can tell it from a usage error.
fail() {
  echo "forge-gitlab.sh: $1" >&2
  exit 1
}

# need_value FLAG COUNT: a flag that takes a value must have one after it.
need_value() {
  [ "$2" -ge 2 ] || die "$1 needs a value"
}

# check_label VERB LABEL: a label goes into a query string, where a comma separates labels, so
# it must not be empty and must not hold a comma, a space, a line break or a character with a
# meaning in a URL or in a jq string.
check_label() {
  case "$2" in
    ""|*" "*|*'"'*|*"\\"*|*","*|*"&"*|*"?"*|*"#"*|*"%"*|*"+"*|*"="*|*"
"*) die "$1: unsupported label name '$2'" ;;
  esac
}

# check_number VERB WHAT VALUE: a value that goes into an API path or a jq number must be
# digits only.
check_number() {
  case "$3" in
    ""|*[!0123456789]*) die "$1: $2 must be digits, got '$3'" ;;
  esac
}

# check_fields VERB FIELDS ALLOWED: every name in the comma-separated FIELDS must be one of the
# space-separated ALLOWED names.
check_fields() {
  local verb="$1" fields="$2" allowed="$3" f rest
  [ -n "$fields" ] || die "$verb: --json FIELDS is required"
  rest="$fields,"
  while [ -n "$rest" ]; do
    f="${rest%%,*}"
    rest="${rest#*,}"
    case " $allowed " in
      *" $f "*) ;;
      *) die "$verb: unknown JSON field '$f' (this backend knows: $allowed)" ;;
    esac
  done
}

# wants FIELDS NAME: true when NAME is among the comma-separated FIELDS.
wants() {
  case ",$1," in
    *",$2,"*) return 0 ;;
  esac
  return 1
}

# api_one PATH: one GET that returns one JSON value. Prints the body, or fails the run.
api_one() {
  local out
  out="$(glab api "$1")" || fail "GET $1 failed"
  printf '%s' "$out" | jq -e -c . 2>/dev/null || fail "GET $1 did not return JSON"
}

# api_list PATH: a GET that returns a JSON array, paged to the end. `glab api --paginate` prints
# one array per page, one after the other, so the pages are joined here. Prints one array.
api_list() {
  local out
  out="$(glab api "$1" --paginate)" || fail "GET $1 failed"
  printf '%s' "$out" | jq -e -c -s 'if all(.[]; type == "array") then add // [] else error("not an array") end' 2>/dev/null \
    || fail "GET $1 did not return a JSON array"
}

# roles: a JSON object, user id (as a string) to association, filled by ensure_roles. Functions
# that fill it must run in this shell, not in a command substitution, or the cache is lost.
roles='{}'

# ensure_roles IDS: for each user id in IDS (one per line) that roles does not hold yet, read
# the access level and add it. A user with no access is a 404 whose body is exactly
# {"message":"404 Not found"}; a missing project or a refused token reads differently and fails
# the run, so an outage never turns into "nobody is trusted" without the caller's retry.
ensure_roles() {
  local id role out cache_file
  for id in $1; do
    case "$id" in
      ""|*[!0123456789]*) continue ;;
    esac
    role="$(printf '%s' "$roles" | jq -r --arg id "$id" '.[$id] // empty')" || fail "could not read the role cache"
    [ -z "$role" ] || continue
    cache_file=""
    if [ -n "${HARNESS_FORGE_CACHE_DIR-}" ] && [ -d "$HARNESS_FORGE_CACHE_DIR" ]; then
      cache_file="$HARNESS_FORGE_CACHE_DIR/gitlab-role-$id"
      if [ -f "$cache_file" ]; then
        role="$(cat "$cache_file" 2>/dev/null)" || role=""
        case "$role" in
          OWNER|MEMBER|COLLABORATOR|NONE) ;;
          *) role="" ;;
        esac
      fi
    fi
    if [ -z "$role" ]; then
      if out="$(glab api "projects/:id/members/all/$id" 2>&1)"; then
        role="$(printf '%s' "$out" | jq -r '
          if type != "object" or (.access_level | type) != "number" then error("no access level")
          elif .state != "active" then "NONE"
          elif .access_level >= 50 then "OWNER"
          elif .access_level >= 40 then "MEMBER"
          elif .access_level >= 30 then "COLLABORATOR"
          else "NONE" end' 2>/dev/null)" || fail "membership of user $id did not return an access level"
      else
        case "$out" in
          '{"message":"404 Not found"}'*) role="NONE" ;;
          *) printf '%s\n' "$out" >&2; fail "could not read the membership of user $id" ;;
        esac
      fi
      if [ -n "$cache_file" ]; then
        printf '%s\n' "$role" >"$cache_file" 2>/dev/null || true
      fi
    fi
    roles="$(printf '%s' "$roles" | jq -c --arg id "$id" --arg role "$role" '. + {($id): $role}')" || fail "could not update the role cache"
  done
}

# The jq definitions every verb shares.
#   ghtime    a GitLab timestamp as GitHub prints one: UTC, whole seconds, a Z.
#   comments  a notes array as GitHub comments, given the issue's web_url and the roles map.
#   issue     a GitLab issue as the contract's issue object, before the --json cut.
#   cut       keep only the fields named in $fields.
JQ_DEFS='
def ghtime:
  if type != "string" then .
  elif endswith("Z") then .[0:19] + "Z"
  else (.[0:19] + "Z" | fromdateiso8601) as $t
    | .[-6:] as $o
    | (($o[1:3] | tonumber) * 3600 + ($o[4:6] | tonumber) * 60) as $s
    | (if $o[0:1] == "-" then $t + $s else $t - $s end) | todate
  end;
def comments($web; $roles):
  [ .[] | select(.system != true)
    | { author: {login: (.author.username // null)},
        authorAssociation: ($roles[(.author.id // "" | tostring)] // "NONE"),
        body: (.body // ""),
        createdAt: (.created_at | ghtime),
        url: ($web + "#note_" + (.id | tostring)) } ];
def issue($notes; $roles; $reason):
  { number: .iid,
    title: .title,
    url: .web_url,
    state: (if .state == "opened" then "OPEN" else "CLOSED" end),
    stateReason: $reason,
    author: {login: (.author.username // null)},
    labels: [ (.labels // [])[] | {name: .} ],
    comments: (.web_url as $web | $notes | comments($web; $roles)) };
def cut($fields): ($fields | split(",")) as $f | with_entries(select(.key as $k | $f | index($k)));
'

# issue list. The label filters are GitLab query parameters: labels= takes the labels an issue
# must carry, not[labels]= the labels it must not, each a comma-separated list.
issue_list() {
  local state="" with="" without="" json="" limit="" jq_expr="" have_jq=0
  while [ "$#" -gt 0 ]; do
    case "$1" in
      --state) need_value "$1" "$#"; state="$2"; shift 2 ;;
      --label) need_value "$1" "$#"; check_label "issue list" "$2"; with="$with${with:+,}$2"; shift 2 ;;
      --without-label) need_value "$1" "$#"; check_label "issue list" "$2"; without="$without${without:+,}$2"; shift 2 ;;
      --json) need_value "$1" "$#"; json="$2"; shift 2 ;;
      --limit) need_value "$1" "$#"; limit="$2"; shift 2 ;;
      --jq) need_value "$1" "$#"; jq_expr="$2"; have_jq=1; shift 2 ;;
      *) die "issue list: unknown argument '$1'" ;;
    esac
  done
  [ "$state" = "open" ] || die "issue list: --state open is required (the only state this spike implements)"
  check_fields "issue list" "$json" "number title url state author labels comments"
  [ -n "$limit" ] || die "issue list: --limit N is required"
  check_number "issue list" "--limit" "$limit"

  local path issues numbers n notes notes_stream="" doc
  path="projects/:id/issues?state=opened&scope=all&order_by=created_at&sort=desc&per_page=100"
  [ -z "$with" ] || path="$path&labels=$with"
  [ -z "$without" ] || path="$path&not[labels]=$without"
  issues="$(api_list "$path")" || exit 1
  issues="$(printf '%s' "$issues" | jq -c --argjson limit "$limit" '.[0:$limit]')" || fail "could not cut the issue list"

  if wants "$json" comments; then
    numbers="$(printf '%s' "$issues" | jq -r '.[].iid')" || fail "could not read the issue numbers"
    for n in $numbers; do
      notes="$(api_list "projects/:id/issues/$n/notes?order_by=created_at&sort=asc&per_page=100")" || exit 1
      notes_stream="$notes_stream$(printf '%s' "$notes" | jq -c --argjson n "$n" '{iid: $n, notes: .}')
" || fail "could not read the notes of issue $n"
    done
    ensure_roles "$(printf '%s' "$notes_stream" | jq -r '.notes[] | select(.system != true) | .author.id // empty' | sort -u)"
  fi

  doc="$(printf '%s\n%s\n%s' "$issues" "$roles" "$notes_stream" | jq -n -c --arg fields "$json" "$JQ_DEFS"'
    input as $issues | input as $roles
    | ([inputs] | map({key: (.iid | tostring), value: .notes}) | from_entries) as $notes
    | [ $issues[] | issue($notes[(.iid | tostring)] // []; $roles; null) | cut($fields) ]
  ')" || fail "could not build the issue list"
  if [ "$have_jq" -eq 1 ]; then
    # gh applies --jq to the JSON it would have printed and prints strings raw.
    doc="$(printf '%s' "$doc" | jq -r "$jq_expr")" || fail "issue list: the --jq program failed"
    [ -n "$doc" ] || return 0
  fi
  printf '%s\n' "$doc"
}

# issue view. One issue; its notes and its state events are read only when a field needs them.
issue_view() {
  [ "$#" -ge 1 ] || die "issue view: an issue number is required"
  local number="$1" json=""
  shift
  while [ "$#" -gt 0 ]; do
    case "$1" in
      --json) need_value "$1" "$#"; json="$2"; shift 2 ;;
      *) die "issue view: unknown argument '$1'" ;;
    esac
  done
  check_number "issue view" "issue number" "$number"
  check_fields "issue view" "$json" "number title url state stateReason author labels comments"

  local issue notes="[]" events="[]" doc
  issue="$(api_one "projects/:id/issues/$number")" || exit 1
  if wants "$json" comments; then
    notes="$(api_list "projects/:id/issues/$number/notes?order_by=created_at&sort=asc&per_page=100")" || exit 1
    ensure_roles "$(printf '%s' "$notes" | jq -r '.[] | select(.system != true) | .author.id // empty' | sort -u)"
  fi
  if wants "$json" stateReason; then
    events="$(api_list "projects/:id/issues/$number/resource_state_events?per_page=100")" || exit 1
  fi
  doc="$(printf '%s\n%s\n%s\n%s' "$issue" "$roles" "$notes" "$events" | jq -n -c --arg fields "$json" "$JQ_DEFS"'
    input as $issue | input as $roles | input as $notes | input as $events
    | ($events | sort_by(.id)) as $ev
    | ( if $issue.state == "opened" then
          (if ($ev | last | .state) == "reopened" then "REOPENED" else "" end)
        else
          ([ $ev[] | select(.state == "closed") ] | last) as $c
          | (if $c != null and ($c.source_merge_request_id != null or $c.source_commit != null)
             then "COMPLETED" else "NOT_PLANNED" end)
        end ) as $reason
    | $issue | issue($notes; $roles; $reason) | cut($fields)
  ')" || fail "could not build issue $number"
  printf '%s\n' "$doc"
}

# issue authors. One line per open issue: "<number> <association> <login>". GitHub reports the
# association on the issue itself; here it is the author's access level on the project.
issue_authors() {
  local state=""
  while [ "$#" -gt 0 ]; do
    case "$1" in
      --state) need_value "$1" "$#"; state="$2"; shift 2 ;;
      *) die "issue authors: unknown argument '$1'" ;;
    esac
  done
  [ "$state" = "open" ] || die "issue authors: --state open is required (the only state this spike implements)"

  local issues lines
  issues="$(api_list "projects/:id/issues?state=opened&scope=all&order_by=created_at&sort=desc&per_page=100")" || exit 1
  ensure_roles "$(printf '%s' "$issues" | jq -r '.[] | .author.id // empty' | sort -u)"
  lines="$(printf '%s\n%s' "$issues" "$roles" | jq -n -r '
    input as $issues | input as $roles
    | $issues[]
    | "\(.iid) \($roles[(.author.id // "" | tostring)] // "NONE") \(.author.username // "unknown")"
  ')" || fail "could not build the author list"
  [ -z "$lines" ] || printf '%s\n' "$lines"
}

# issue label-events. One timestamp per event that added or removed the label, oldest first.
issue_label_events() {
  [ "$#" -ge 1 ] || die "issue label-events: an issue number is required"
  local number="$1" label="" events lines
  shift
  while [ "$#" -gt 0 ]; do
    case "$1" in
      --label) need_value "$1" "$#"; label="$2"; shift 2 ;;
      *) die "issue label-events: unknown argument '$1'" ;;
    esac
  done
  check_number "issue label-events" "issue number" "$number"
  check_label "issue label-events" "$label"
  events="$(api_list "projects/:id/issues/$number/resource_label_events?per_page=100")" || exit 1
  lines="$(printf '%s' "$events" | jq -r --arg label "$label" "$JQ_DEFS"'
    sort_by(.id) | .[] | select(.label.name == $label) | .created_at | ghtime
  ')" || fail "could not read the label events of issue $number"
  [ -z "$lines" ] || printf '%s\n' "$lines"
}

[ "$#" -ge 2 ] || die "usage: forge-gitlab.sh <group> <verb> [arguments...]"
verb="$1 $2"
shift 2
case "$verb" in
  "issue list") issue_list "$@" ;;
  "issue view") issue_view "$@" ;;
  "issue authors") issue_authors "$@" ;;
  "issue label-events") issue_label_events "$@" ;;
  *) die "unknown verb '$verb'" ;;
esac
