#!/usr/bin/env bash
#
# forge-github.sh — the GitHub backend of the forge layer (ADR 0003, docs/reference/forge.md).
# Only bin/forge.sh runs this script, from its own directory, after it has validated the verb and
# its arguments; it is never granted a permission entry of its own and never invoked by name from
# a skill. Each verb is mapped to one `gh` command, replaced in place with `exec` so the command's
# stdout, stderr and exit status are the caller's own.
#
#   issue list --state open [--label X]... [--without-label X]... --json F [--limit N] [--jq J]
#       gh issue list --search "<q>" --json F [--limit N] [--jq J]
#       <q> is "is:open is:issue" followed by " label:X" / " -label:X" per flag, in the order the
#       flags were given, as ONE argument.
#   issue view N --json F        gh issue view N --json F
#   issue authors                gh api issues?state=open&per_page=100 --paginate --jq <filter>
#   issue label-events N LABEL   gh api issues/N/events?per_page=100 --paginate --jq <filter>
#
# No error output is suppressed here: a caller that wants a quiet failure redirects it itself.
set -euo pipefail
export LC_ALL=C

if [ "$#" -lt 2 ] || [ "$1" != "issue" ]; then
  echo "forge-github.sh: unsupported command '${1:-}' (run through forge.sh)" >&2
  exit 2
fi

verb="$2"
case "$verb" in
  list)
    shift 2
    q=""
    json=""
    limit=""
    jqf=""
    while [ "$#" -gt 0 ]; do
      case "$1" in
        --state)
          if [ "$2" != "open" ]; then
            echo "forge-github.sh: issue list: --state $2 is not supported" >&2
            exit 2
          fi
          q="is:open is:issue$q"
          ;;
        --label) q="$q label:$2" ;;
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
    set -- issue list --search "$q" --json "$json"
    if [ -n "$limit" ]; then set -- "$@" --limit "$limit"; fi
    if [ -n "$jqf" ]; then set -- "$@" --jq "$jqf"; fi
    exec gh "$@"
    ;;
  view)
    shift 2
    exec gh issue view "$@"
    ;;
  authors)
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
  label-events)
    # One line per labeled or unlabeled event naming LABEL, each its created_at timestamp (the
    # REST events endpoint's UTC whole-second form, YYYY-MM-DDTHH:MM:SSZ). LABEL has passed
    # forge.sh's label-name rule ([A-Za-z0-9][A-Za-z0-9._-]*), so splicing it into the filter
    # cannot break out of the jq string.
    n="$3"
    label="$4"
    filter='
        .[] | select((.event == "labeled" or .event == "unlabeled") and .label.name == "'"$label"'")
        | .created_at
      '
    exec gh api "repos/{owner}/{repo}/issues/$n/events?per_page=100" --paginate --jq "$filter"
    ;;
  *)
    echo "forge-github.sh: unsupported verb 'issue $verb' (run through forge.sh)" >&2
    exit 2
    ;;
esac
