#!/usr/bin/env bash
# Tests for the story docs/requirements/features/draft-until-ready.feature
# (Jesse's pull request stays a draft until the work is finished, then he marks it ready himself). Each test reads the rule where the agents read it.
# The board scenario lives in .github/scripts/test-board-sync.py ("Draft PR counts as In progress").
# Run from the repo root: bash tests/draft-until-ready.sh
set -u
failed=0
result() { if [ "$2" -eq 0 ]; then echo "PASS: $1"; else echo "FAIL: $1"; failed=1; fi; }
has() { grep -qF -- "$2" "$1" || { echo "    $1 doesn't say: $2"; return 1; }; }
SF=devops/claude-global/commands/start-feature.md

jesse_opens_a_draft() {
  local bad=0
  has agents/developer.md "he opens the pull request into the release branch **as a draft** right after his first commit" || bad=1
  has "$SF" "open a **draft** PR from the story's branch" || bad=1
  return "$bad"
}

jesse_marks_it_ready() {
  local bad=0 f
  has agents/developer.md "he marks it ready for review himself, with no question to me" || bad=1
  has "$SF" "mark it ready for review yourself, with no question to me" || bad=1
  has AGILE-PROCESS.md "Jesse marks it ready himself, with no question to me" || bad=1
  # The old ask-first question is gone everywhere.
  for f in agents/developer.md AGILE-PROCESS.md "$SF"; do
    if grep -qF "Should Jesse mark the PR ready" "$f"; then echo "    $f still asks me"; bad=1; fi
  done
  return "$bad"
}

nothing_merges_while_its_a_draft() {
  local bad=0
  has agents/release-manager.md "Never while the pull request is a draft" || bad=1
  has AGILE-PROCESS.md "Justin never merges a draft." || bad=1
  return "$bad"
}

the_daily_check_counts_drafts_as_in_progress() {
  local bad=0
  has .github/scripts/project-check.sh 'if [ "$draft" = true ]; then status="In progress"; else status="Review ready"; fi' || bad=1
  has agents/project-manager.md "open and not a draft" || bad=1
  return "$bad"
}

jesse_opens_a_draft; result "Jesse opens a draft after his first commit" $?
jesse_marks_it_ready; result "Jesse marks it ready when the work is finished" $?
nothing_merges_while_its_a_draft; result "Nothing merges while it's a draft" $?
the_daily_check_counts_drafts_as_in_progress; result "The daily check counts a draft as In progress" $?
exit "$failed"
