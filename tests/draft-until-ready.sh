#!/usr/bin/env bash
# Tests for the story docs/requirements/features/draft-until-ready.feature
# (Jesse's pull request stays a draft until I say it's ready). Each test reads the rule where the agents read it.
# The board scenario lives in .github/scripts/test-board-sync.py ("Draft PR counts as In progress").
# Run from the repo root: bash tests/draft-until-ready.sh
set -u
failed=0
result() { if [ "$2" -eq 0 ]; then echo "PASS: $1"; else echo "FAIL: $1"; failed=1; fi; }
has() { grep -qF -- "$2" "$1" || { echo "    $1 doesn't say: $2"; return 1; }; }
SF=devops/claude-global/commands/start-feature.md
QUESTION='Jesse has built <name>. Should Jesse mark the PR ready for review?'

jesse_opens_a_draft() {
  local bad=0
  has agents/developer.md "he opens the pull request into the release branch **as a draft** right after his first commit" || bad=1
  has agents/developer.md "He marks it ready for review only on my yes, never on his own" || bad=1
  has "$SF" "open a **draft** PR from the story's branch" || bad=1
  has "$SF" "Mark it ready for review only on my yes, never on your own" || bad=1
  return "$bad"
}

claude_asks_me_first() {
  local bad=0 f
  for f in agents/developer.md AGILE-PROCESS.md "$SF"; do has "$f" "$QUESTION" || bad=1; done
  has agents/developer.md "an unattended run (the noon check) puts the question in its report" || bad=1
  has "$SF" "A run nobody is watching (the noon check) puts that question in its report instead" || bad=1
  return "$bad"
}

nothing_merges_while_its_a_draft() {
  local bad=0
  has agents/release-manager.md "Never while the pull request is a draft" || bad=1
  has AGILE-PROCESS.md "Justin never merges a draft." || bad=1
  return "$bad"
}

no_answer_from_me() {
  local bad=0
  has AGILE-PROCESS.md 'Anything that waits on me (a draft pull request waiting for my "mark it ready",' || bad=1
  has AGILE-PROCESS.md "nothing is ever approved for me because I didn't answer" || bad=1
  return "$bad"
}

the_daily_check_counts_drafts_as_in_progress() {
  local bad=0
  has .github/scripts/project-check.sh 'if [ "$draft" = true ]; then status="In progress"; else status="Review ready"; fi' || bad=1
  has agents/project-manager.md "open and not a draft" || bad=1
  return "$bad"
}

jesse_opens_a_draft; result "Jesse opens a draft after his first commit" $?
claude_asks_me_first; result "Claude asks me before it's marked ready" $?
nothing_merges_while_its_a_draft; result "Nothing merges while it's a draft" $?
no_answer_from_me; result "No answer from me" $?
the_daily_check_counts_drafts_as_in_progress; result "The daily check counts a draft as In progress" $?
exit "$failed"
