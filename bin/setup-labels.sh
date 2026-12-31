#!/usr/bin/env bash
#
# setup-labels.sh
# One-time (idempotent) creation of all plan/implementation lifecycle labels this workflow uses.
# Safe to re-run: existing labels are updated, not duplicated.
#
# Labels:
#   plan-proposed   -> a plan has been posted; awaiting your review
#   plan-approved   -> you approved the plan; ready for the implementer
#   pr-open         -> a PR has been opened for the issue; awaiting your review/merge
#   impl-blocked    -> implementation hit a blocker; needs your input (remove to retry)
#   no-plan         -> opt-out: the planner ignores this issue entirely (tracking/discussion);
#                      the issue-implementer skill also applies it to every follow-up issue it
#                      files, holding each one out of planning until a human triages it and
#                      removes the label; and cleanup-after-merge.sh --fix applies it (when not
#                      already present) to a plan follow-up orphaned when its source PR was closed
#                      without merging, keyed on a trusted orphan-notice marker in the issue's own
#                      comments rather than on this label
#   no-auto-approve -> human-only veto: this issue's plans are never auto-approved, even if
#                      CLAUDE.md defines an auto-approval policy; approval must be manual. The
#                      harness never applies this label to any issue it files — only a human does.
#   test-ratchet    -> provenance: filed by the test-ratchet skill under the repo's CLAUDE.md
#                      "Test-suite ratchet policy". The planner's hard floor refuses to
#                      auto-approve any issue carrying this label, so it always waits for a
#                      human's manual approval; close it as "not planned" to veto that gap for
#                      good.
#   multi-pr        -> human-applied: the primary signal cleanup-after-merge.sh reads to leave
#                      a multi-PR issue open when one of its slices merges (the issue-body
#                      marker is no longer honoured; a maintainer comment marker still is).
#   red-main        -> a push run on the default branch failed (#788): issue-cycle files it where the
#                      "Post-merge CI" section says `on-red: issue`, and a human may add it. Both
#                      discovery scripts list such issues first (find-planning-work.sh only those
#                      whose author is trusted), and outside a full-auto run issue-planner plans them
#                      and judges their auto-approval before it dispatches any other issue. While
#                      such an issue by a trusted author is open, merge-floor.sh holds every other PR
#                      into the default branch, with or without `on-red: issue` (see
#                      skills/issue-cycle/references/red-main.md).
#   needs-human     -> a durable escalation (#309): a skill asked a question and moved on rather
#                      than blocking. The label is the dedupe — all three discovery queries
#                      exclude it, so the issue stays out of planning and implementation until a
#                      human answers and removes it. See skills/issue-implementer/SKILL.md's
#                      "Durable escalation" subsection.
#   harness-stop    -> human-only, repo-wide stop signal (#310): any open issue carrying it stops
#                      an issue-cycle run — one already in progress included — at its next checked
#                      stage boundary, and a standalone issue-planner or issue-implementer run at
#                      its own per-issue dispatch loop (bin/harness-stop.sh reads it — see that
#                      script's own header). The harness only ever reads this label; it never
#                      applies or removes it, and gate assertion 4.49 forbids naming it in a
#                      --label/--add-label/--remove-label argument anywhere in skills/*/SKILL.md,
#                      skills/*/references/*.md, agents/*.md, or bin/*.sh (dev/stop-tests.sh's own
#                      fixture legitimately carries that literal as an expected test-output
#                      string, outside that scanned surface).
#   triaged-held    -> human-applied: this held follow-up has been triaged and is deliberately
#                      parked (the harness never applies it). bin/harness-status.sh's
#                      list_followups() query excludes it, so a parked follow-up drops out of the
#                      followups_to_triage bucket (and out of counts.human_actions) — see that
#                      script's own header. Gate assertion 4.50 forbids naming it in a
#                      --label/--add-label/--remove-label argument anywhere in skills/*/SKILL.md,
#                      skills/*/references/*.md, agents/*.md, or bin/*.sh; README.md documents the
#                      human's own set/clear commands.
#   building        -> informational only (#486): set by the issue-implementer skill just before
#                      an issue's first implementer dispatch, cleared when its PR opens and at
#                      every other exit, swept at step 0; no harness script, hook, skill or agent
#                      ever reads it (gate assertion 4.54); a human adding/removing it has no effect.
#
# Every description above is at most 100 characters: GitHub's API rejects a longer one with
# HTTP 422 ("description is too long (maximum is 100 characters)"), and under this script's
# `set -euo pipefail` that failed `gh label create` aborts the whole run at that label, so the
# later labels are never created and "Labels are set up." never prints (#362 — measured live on
# this repo 2026-09-23 with a 109-character description). Gate assertion 1.8 pins the bound.
#
# Requesting plan changes does NOT use a label — just comment on the issue and the planner
# revises on its next run. Approval and the implementation states ARE labels (unambiguous signals;
# `building` aside: informational only).
#
# Requires: the host's CLI, signed in (gh for GitHub, glab for GitLab), reached through bin/forge.sh.
# Run once per repo.
set -euo pipefail

# Every forge call goes through bin/forge.sh, found beside this script and never on PATH. The label
# verb `label ensure` updates a label whose name is among the existing ones and creates it
# otherwise. When the existing names cannot be read, the GitHub backend counts the name as not among
# them and the GitLab backend fails the verb; a GitLab label inherited from a parent group is left as
# it is. A failed write is the verb's exit status, which `set -e` turns into an abort at that label,
# so a 422 on a too-long description still stops the run there (#362).
FORGE="$(cd "$(dirname "$0")" && pwd)/forge.sh"

create_or_update() {
  local name="$1" color="$2" desc="$3"
  "$FORGE" label ensure "$name" --color "$color" --description "$desc"
}

create_or_update "plan-proposed"   "0E8A16" "Planner posted a plan; awaiting human review (comment to request changes)"
create_or_update "plan-approved"   "1D76DB" "Plan approved; ready for the implementer"
create_or_update "pr-open"         "5319E7" "PR opened for this issue; awaiting human review/merge"
create_or_update "building"        "FEF2C0" "Informational: the implementer is building this issue now. Never read by the harness."
create_or_update "impl-blocked"    "B60205" "Implementation hit a blocker; needs human input (remove to retry)"
create_or_update "no-plan"         "EEEEEE" "Excluded from the planning workflow; the planner ignores this issue"
create_or_update "no-auto-approve" "FBCA04" "Human-only veto: never auto-approve this issue's plans (the harness never applies it)"
create_or_update "test-ratchet"    "006B75" "Filed by the test-suite ratchet; harness-authored coverage work"
create_or_update "multi-pr"        "C5DEF5" "Multi-PR issue: cleanup leaves it open when a slice's PR merges"
create_or_update "red-main"        "E11D21" "A push run on the default branch failed: planned first; the merge floor holds other PRs while open"
create_or_update "needs-human"     "D93F0B" "Harness asked a question and moved on; answer, then remove this label to release the issue"
create_or_update "harness-stop"    "000000" "Human-only stop switch: stops a run in progress, not just the next one (harness-stop.sh)"
create_or_update "triaged-held"    "C2E0C6" "Human-applied: triaged and deliberately parked; the harness never applies it"

echo "Labels are set up."
echo "Note: the old 'plan-changes-requested' label is no longer used. Delete it if you like:"
echo "  gh label delete plan-changes-requested --yes"
