#!/usr/bin/env bash
#
# forge-github.sh — the GitHub backend of the forge layer (ADR 0003, docs/reference/forge.md).
# Only bin/forge.sh runs this script, from its own directory, after it has validated the verb and
# its arguments; it is never granted a permission entry of its own and never invoked by name from
# a skill. Each verb is mapped to one `gh` command, replaced in place with `exec` so the command's
# stdout, stderr and exit status are the caller's own (`label ensure` first reads the label list,
# then execs its one write; `change checks` with --json or --text captures the output instead).
# `--host` never reaches this script: forge.sh consumes it.
#
#   issue list --state open [--label X]... [--without-label X]... --json F [--limit N] [--jq J]
#       gh issue list --search "<q>" --json F [--limit N] [--jq J]
#       <q> is "is:open is:issue" followed by " label:X" / " -label:X" per flag, in the order the
#       flags were given, as ONE argument.
#   issue list --direct [--milestone T] --state S [--label X]... --json F [--limit N] [--jq J]
#       gh issue list [--milestone T] [--label X]... --state S --json F [--limit N] [--jq J]
#       (S is open, closed or all; the title T is ONE argument)
#   issue view N --json F [--jq J]
#                                gh issue view N --json F [--jq J]
#   issue create --title T (--body B | --body-file P) [--label L]... [--milestone M]
#                                gh issue create with those arguments, in that order   (the CLI's own
#                                stdout, the new issue's url, is the caller's)
#   issue comment N --body B     gh issue comment N --body B
#   issue comment N --body-file P
#                                gh issue comment N --body-file P
#   issue block N M[,M]...       gh issue edit N --add-blocked-by M[,M]...
#   issue label-add N L          gh issue edit N --add-label L
#   issue label-remove N L       gh issue edit N --remove-label L
#   issue close N                gh issue close N
#   issue provenance N           gh api repos/{owner}/{repo}/issues/N --jq <filter>: ONE object
#                                {number, url, is_pull_request, state, created_at, author_login,
#                                author_is_bot, labels, body}, the author spelled as REST spells it
#                                (an app's is expected to be `<slug>[bot]`; not yet probed live)
#   issue body-edited N          gh api graphql, reading the issue's number and lastEditedAt: ONE
#                                object {number, last_edited_at}, last_edited_at null for a body
#                                never edited
#   issue edits N                gh api graphql, reading the issue's author, its body edits and its
#                                title renames: ONE object {number, edits: [{author: {login},
#                                authorAssociation, createdAt, what}]}, oldest first, what title or
#                                description, the role as the arm below derives it
#   issue authors                gh api issues?state=open&per_page=100 --paginate --jq <filter>
#   issue label-events N LABEL   gh api issues/N/events?per_page=100 --paginate --jq <filter>
#   issue label-events N LABEL --added-and-closed
#       the same endpoint, filtered to the lines "<event> <created_at> <actor>" for LABEL being
#       added (event `labeled`) and for the issue being closed (event `closed`)
#   issue comment-updated ID     gh api issues/comments/ID --jq '.updated_at // empty'
#   auth check                   gh auth status (exit 127 when gh is not installed)
#   auth whoami                  gh api user --jq '.login'
#   repo info --json F [--jq J]  gh repo view --json F [--jq J]
#   repo protection S B          gh api repos/S/branches/B/protection
#   repo protection S B --rules  gh api repos/S/rules/branches/B?per_page=100
#   repo create NAME V           gh repo create NAME V --source . --remote origin   (V is --private,
#                                --public or --internal)
#   repo list                    gh repo list
#   label list [--limit N] --json F [--jq J]
#                                gh label list [--limit N] --json F [--jq J]
#   label ensure NAME --color C --description D
#                                gh label list --limit 200 --json name --jq '.[].name', then
#                                gh label edit NAME --color C --description D when NAME is among the
#                                names read (a failed list read counts as not among them), else
#                                gh label create NAME --color C --description D
#   milestone list S             gh api repos/S/milestones?state=open&per_page=100
#   snapshot branch S B          gh api repos/S/branches/B
#   snapshot checks S SHA        gh api repos/S/commits/SHA/check-runs?per_page=100
#   snapshot tree S SHA          gh api repos/S/git/trees/SHA?recursive=1
#   snapshot blob S SHA          gh api repos/S/git/blobs/SHA
#   snapshot issues --state S [--milestone N | --closed-since D] --limit N --json F
#                                gh issue list --state S [--milestone N]
#                                [--search "is:issue closed:>=D" as ONE argument] --limit N --json F
#   snapshot changes --state S --limit N --json F
#                                gh pr list --state S --limit N --json F
#   change list --state open --json F [--limit N]
#                                gh pr list --state open --json F [--limit N]
#   change list --state all --json F [--limit N]
#                                gh pr list --state all [--limit N] --json F
#   change list --state merged --json F [--limit N]
#                                gh pr list --state merged --json F [--limit N]
#   change view N --json F [--jq J]
#                                gh pr view N --json F [--jq J]
#   change view --branch B --json F [--jq J]
#                                gh pr view B --json F [--jq J]
#   change checks N --json F     gh pr checks N --json F, its stdout and stderr read together; when gh
#                                exits 1 with output starting "no checks reported on the", this prints
#                                exactly `none` and exits 0 (the contract value for a change with no
#                                checks); any other non-zero status is gh's own, its output on stderr
#   change checks N --text       gh pr checks N, handled exactly as the --json form
#   change checks --branch B --watch [--commit SHA]
#                                gh pr checks B --watch, exec'd: output and status untouched.
#                                --commit is accepted and not used
#   change create --title T --body-file P [--head B] [--base C]
#                                gh pr create with those arguments
#   change edit [--branch B] --body-file P
#                                gh pr edit [B] --body-file P
#   change update-branch N       gh pr update-branch N
#   change merge N METHOD --match-head-commit SHA
#                                gh pr merge with those arguments
#   ci runs --workflow W --commit SHA --event push --limit N --json F [--jq J]
#   ci runs --workflow W --branch B --event schedule --limit N --json F [--jq J]
#                                gh run list with those arguments
#   ci run-log ID                gh run view ID --log-failed
#   ci rerun ID                  gh run rerun ID --failed
#
# No error output is suppressed here: a caller that wants a quiet failure redirects it itself.
set -euo pipefail
export LC_ALL=C

# The text gh prints, on exit 1, for a change whose head commit has no checks at all (measured on
# gh 2.102.0). `change checks` recognises it only as the START of the output. If gh rewords it, a
# caller that opts a no-CI repo in holds every change: fail closed, and loud.
NO_CHECKS_STEM='no checks reported on the'

if [ "$#" -lt 2 ]; then
  echo "forge-github.sh: unsupported command '${1:-}' (run through forge.sh)" >&2
  exit 2
fi

group="$1"
verb="$2"
case "$group:$verb" in
  issue:list)
    shift 2
    q=""
    json=""
    limit=""
    jqf=""
    direct=0
    state=""
    dl=""
    ms=""
    while [ "$#" -gt 0 ]; do
      if [ "$1" = "--direct" ]; then
        direct=1
        shift 1
        continue
      fi
      # The label names (validated by forge.sh, so no space or glob character) for the direct form.
      if [ "$1" = "--label" ]; then dl="$dl $2"; fi
      case "$1" in
        --state)
          state="$2"
          q="is:open is:issue$q"
          ;;
        --label) q="$q label:$2" ;;
        --milestone) ms="$2" ;;
        --without-label) q="$q -label:$2" ;;
        --json) json="$2" ;;
        --limit) limit="$2" ;;
        --jq) jqf="$2" ;;
        *)
          echo "forge-github.sh: issue list: unknown argument '$1'" >&2
          exit 2
          ;;
      esac
      shift 2
    done
    if [ "$direct" -eq 1 ]; then
      set -- issue list
      # The title is ONE argument, spaces and all.
      if [ -n "$ms" ]; then set -- "$@" --milestone "$ms"; fi
      for l in $dl; do set -- "$@" --label "$l"; done
      set -- "$@" --state "$state" --json "$json"
    else
      if [ "$state" != "open" ]; then
        echo "forge-github.sh: issue list: --state $state is not supported" >&2
        exit 2
      fi
      set -- issue list --search "$q" --json "$json"
    fi
    if [ -n "$limit" ]; then set -- "$@" --limit "$limit"; fi
    if [ -n "$jqf" ]; then set -- "$@" --jq "$jqf"; fi
    exec gh "$@"
    ;;
  issue:view)
    shift 2
    exec gh issue view "$@"
    ;;
  issue:create)
    # The CLI's own stdout (the new issue's url) is the caller's: no post-processing here, so the
    # command stays the process forge.sh started and a caller that bounds it with a kill reaches it.
    shift 2
    exec gh issue create "$@"
    ;;
  issue:comment)
    if [ "$4" = "--body-file" ]; then
      exec gh issue comment "$3" --body-file "$5"
    fi
    exec gh issue comment "$3" --body "$5"
    ;;
  issue:block)
    exec gh issue edit "$3" --add-blocked-by "$4"
    ;;
  issue:label-add)
    exec gh issue edit "$3" --add-label "$4"
    ;;
  issue:label-remove)
    exec gh issue edit "$3" --remove-label "$4"
    ;;
  issue:close)
    exec gh issue close "$3"
    ;;
  issue:authors)
    # #202/#196: gh has never exposed an issue-level authorAssociation `--json` field, so author
    # provenance comes from GitHub's REST issues endpoint, one line per open issue: "<number>
    # <author_association> <login>". The leading `.[] | ` in the filter is load-bearing: `gh api
    # --paginate --jq` applies the filter to each page as ONE array document, not once per
    # element — drop it and jq errors on the array, gh exits 1, and the caller fail-closes for the
    # wrong reason instead of building its map. Pull requests are dropped (the endpoint lists them
    # too), and a missing association or login becomes MISSING / unknown. The page is 100 issues.
    filter='
    .[] | select(.pull_request == null)
    | "\(.number) \(.author_association // "MISSING") \(.user.login // "unknown")"
  '
    exec gh api "repos/{owner}/{repo}/issues?state=open&per_page=100" --paginate --jq "$filter"
    ;;
  issue:label-events)
    # One line per labeled or unlabeled event naming LABEL, each its created_at timestamp (the
    # REST events endpoint's UTC whole-second form, YYYY-MM-DDTHH:MM:SSZ). LABEL has passed
    # forge.sh's label-name rule ([A-Za-z0-9][A-Za-z0-9._-]*), so splicing it into the filter
    # cannot break out of the jq string. With a fifth argument, --added-and-closed, the lines are
    # instead "<event> <created_at> <actor>": event `labeled` for an addition of LABEL (never a
    # removal) or `closed`, actor `unknown` when the event carries none. The leading `.[] | `
    # is load-bearing for the same reason as in `authors` above (#196).
    n="$3"
    label="$4"
    if [ "$#" -eq 5 ]; then
      filter='
        .[] | select((.event == "labeled" and .label.name == "'"$label"'") or .event == "closed")
        | "\(.event) \(.created_at) \(.actor.login // "unknown")"
      '
      exec gh api "repos/{owner}/{repo}/issues/$n/events?per_page=100" --paginate --jq "$filter"
    fi
    filter='
        .[] | select((.event == "labeled" or .event == "unlabeled") and .label.name == "'"$label"'")
        | .created_at
      '
    exec gh api "repos/{owner}/{repo}/issues/$n/events?per_page=100" --paginate --jq "$filter"
    ;;
  issue:comment-updated)
    # The comment's last-edit time, or nothing when the field is absent: the empty output is what
    # lets a caller tell "never edited / unreadable" from a timestamp.
    exec gh api "repos/{owner}/{repo}/issues/comments/$3" --jq '.updated_at // empty'
    ;;
  issue:provenance)
    # One object per issue, from the REST endpoint (one document, so no leading `.[] | `). The
    # author is spelled as REST spells it: an app is expected to be `<slug>[bot]` with type Bot (not yet probed live). Labels are names
    # only; a missing body or author becomes "". The number reaches the path only after forge.sh
    # has checked it is digits.
    filter='{number, url: .html_url, is_pull_request: (.pull_request != null), state, created_at, author_login: (.user.login // ""), author_is_bot: (.user.type == "Bot"), labels: [.labels[]?.name], body: (.body // "")}'
    exec gh api "repos/{owner}/{repo}/issues/$3" --jq "$filter"
    ;;
  issue:body-edited)
    # lastEditedAt is a GraphQL-only field: `gh issue view --json` has none. The owner and repo come
    # from gh's own placeholder expansion in -F values. The answer is ONE positive document,
    # {number, last_edited_at}, so a caller can tell a never-edited issue (last_edited_at null) from
    # an empty or unrelated reply: a missing issue or a pull request makes gh exit non-zero, and an
    # answer carrying no issue has a null number.
    exec gh api graphql -F owner='{owner}' -F name='{repo}' -F number="$3" -f query='query($owner:String!,$name:String!,$number:Int!){repository(owner:$owner,name:$name){issue(number:$number){number lastEditedAt}}}' --jq '.data.repository.issue | {number, last_edited_at: .lastEditedAt}'
    ;;
  issue:edits)
    # Who changed the title or the description, and when (#750), from one GraphQL document.
    #   - GitHub reports no role for an editor. The issue's author keeps the issue's own
    #     authorAssociation; an editor GitHub does not name is MISSING; any other named editor is
    #     WRITE_ACCESS, because GitHub lets only write access edit another person's issue. Logins are
    #     compared inside this one answer only.
    #   - userContentEdits is newest first, so first:100 is the newest 100. The lastEditedAt and
    #     editor pair is added too, so the newest edit is present if the list leaves it out.
    #   - An entry no later than the issue's own createdAt is the creation record, and is dropped. A
    #     time that is not a string is kept, for the caller to reject.
    #   - No `?` and no default on either `nodes`: an answer without them makes gh exit non-zero.
    filter='.data.repository.issue as $i
      | def entry($at; $who; $what):
          {author: {login: ($who // "unknown")},
           authorAssociation: (if $who == null then "MISSING"
                               elif $who == $i.author.login then $i.authorAssociation
                               else "WRITE_ACCESS" end),
           createdAt: $at, what: $what};
      {number: $i.number,
       edits: ([ $i.userContentEdits.nodes[] | entry(.editedAt; .editor.login; "description") ]
               + (if $i.lastEditedAt == null then []
                  else [ entry($i.lastEditedAt; $i.editor.login; "description") ] end)
               + [ $i.timelineItems.nodes[] | entry(.createdAt; .actor.login; "title") ]
               | map(select((.createdAt | type) != "string" or .createdAt > $i.createdAt))
               | unique | sort_by(.createdAt))}'
    exec gh api graphql -F owner='{owner}' -F name='{repo}' -F number="$3" -f query='query($owner:String!,$name:String!,$number:Int!){repository(owner:$owner,name:$name){issue(number:$number){number createdAt author{login} authorAssociation lastEditedAt editor{login} userContentEdits(first:100){nodes{editedAt editor{login}}} timelineItems(last:100,itemTypes:[RENAMED_TITLE_EVENT]){nodes{... on RenamedTitleEvent{createdAt actor{login}}}}}}}' --jq "$filter"
    ;;
  auth:whoami)
    exec gh api user --jq '.login'
    ;;
  auth:check)
    command -v gh >/dev/null 2>&1 || { echo "forge-github.sh: gh (GitHub CLI) is not installed" >&2; exit 127; }
    exec gh auth status
    ;;
  repo:info)
    shift 2
    json=""
    jqf=""
    while [ "$#" -gt 0 ]; do
      case "$1" in
        --json) json="$2" ;;
        --jq) jqf="$2" ;;
      esac
      shift 2
    done
    set -- repo view --json "$json"
    if [ -n "$jqf" ]; then set -- "$@" --jq "$jqf"; fi
    exec gh "$@"
    ;;
  repo:create)
    exec gh repo create "$3" "$4" --source . --remote origin
    ;;
  repo:list)
    exec gh repo list
    ;;
  repo:protection)
    if [ "$#" -eq 5 ]; then
      exec gh api "repos/$3/rules/branches/$4?per_page=100"
    fi
    exec gh api "repos/$3/branches/$4/protection"
    ;;
  label:list)
    shift 2
    limit=""
    json=""
    jqf=""
    while [ "$#" -gt 0 ]; do
      case "$1" in
        --limit) limit="$2" ;;
        --json) json="$2" ;;
        --jq) jqf="$2" ;;
      esac
      shift 2
    done
    set -- label list
    if [ -n "$limit" ]; then set -- "$@" --limit "$limit"; fi
    set -- "$@" --json "$json"
    if [ -n "$jqf" ]; then set -- "$@" --jq "$jqf"; fi
    exec gh "$@"
    ;;
  label:ensure)
    # Update the label when its name is among the existing names, else create it. The list read is
    # captured first and tested by a here-string (not piped into `grep -q`, which could send the
    # reader's upstream a SIGPIPE). A failed or unreadable list read counts as "not among them",
    # so the label is created; both writes are exec'd, so their status and streams are the caller's.
    if existing="$(gh label list --limit 200 --json name --jq '.[].name' | tr -d '\r')" && grep -qx -- "$3" <<<"$existing"; then
      exec gh label edit "$3" --color "$5" --description "$7"
    fi
    exec gh label create "$3" --color "$5" --description "$7"
    ;;
  milestone:list)
    exec gh api "repos/$3/milestones?state=open&per_page=100"
    ;;
  snapshot:branch)
    exec gh api "repos/$3/branches/$4"
    ;;
  snapshot:checks)
    exec gh api "repos/$3/commits/$4/check-runs?per_page=100"
    ;;
  snapshot:tree)
    exec gh api "repos/$3/git/trees/$4?recursive=1"
    ;;
  snapshot:blob)
    exec gh api "repos/$3/git/blobs/$4"
    ;;
  snapshot:issues)
    shift 2
    state="$2"
    shift 2
    milestone=""
    since=""
    case "$1" in
      --milestone) milestone="$2"; shift 2 ;;
      --closed-since) since="$2"; shift 2 ;;
    esac
    limit="$2"
    json="$4"
    set -- issue list --state "$state"
    if [ -n "$milestone" ]; then set -- "$@" --milestone "$milestone"; fi
    # The search is ONE argument; forge.sh has checked the date is digits and dashes only.
    if [ -n "$since" ]; then set -- "$@" --search "is:issue closed:>=$since"; fi
    exec gh "$@" --limit "$limit" --json "$json"
    ;;
  snapshot:changes)
    exec gh pr list --state "$4" --limit "$6" --json "$8"
    ;;
  change:list)
    shift 2
    state=""
    limit=""
    json=""
    while [ "$#" -gt 0 ]; do
      case "$1" in
        --state) state="$2" ;;
        --limit) limit="$2" ;;
        --json) json="$2" ;;
      esac
      shift 2
    done
    if [ "$state" = "all" ]; then
      set -- pr list --state "$state"
      if [ -n "$limit" ]; then set -- "$@" --limit "$limit"; fi
      set -- "$@" --json "$json"
    else
      set -- pr list --state "$state" --json "$json"
      if [ -n "$limit" ]; then set -- "$@" --limit "$limit"; fi
    fi
    exec gh "$@"
    ;;
  change:view)
    shift 2
    if [ "$1" = "--branch" ]; then
      branch="$2"
      shift 2
      exec gh pr view "$branch" "$@"
    fi
    exec gh pr view "$@"
    ;;
  change:checks)
    # --watch is gh's own run from start to finish: nothing is captured, so partial output is not
    # lost when a caller's time limit kills it, and no answer is rewritten as `none`.
    if [ "$3" = "--branch" ]; then
      exec gh pr checks "$4" --watch
    fi
    # The streams are read together, as the merge floor's own call always did: a gh that prints
    # text on stderr while exiting 0 yields output a caller's JSON parse rejects, not a clean list.
    rc=0
    if [ "$4" = "--text" ]; then
      out="$(gh pr checks "$3" 2>&1)" || rc=$?
    else
      out="$(gh pr checks "$3" --json "$5" 2>&1)" || rc=$?
    fi
    if [ "$rc" -eq 0 ]; then
      printf '%s\n' "$out"
      exit 0
    fi
    if [ "$rc" -eq 1 ]; then
      case "$out" in
        "$NO_CHECKS_STEM"*)
          printf 'none\n'
          exit 0
          ;;
      esac
    fi
    printf '%s\n' "$out" >&2
    exit "$rc"
    ;;
  change:create)
    shift 2
    exec gh pr create "$@"
    ;;
  change:edit)
    if [ "$3" = "--branch" ]; then
      exec gh pr edit "$4" "$5" "$6"
    fi
    exec gh pr edit "$3" "$4"
    ;;
  change:update-branch)
    exec gh pr update-branch "$3"
    ;;
  change:merge)
    # forge.sh has already required the method and the head pin, and run its settings check.
    shift 2
    exec gh pr merge "$@"
    ;;
  ci:runs)
    shift 2
    exec gh run list "$@"
    ;;
  ci:run-log)
    exec gh run view "$3" --log-failed
    ;;
  ci:rerun)
    exec gh run rerun "$3" --failed
    ;;
  *)
    echo "forge-github.sh: unsupported verb '$group $verb' (run through forge.sh)" >&2
    exit 2
    ;;
esac
