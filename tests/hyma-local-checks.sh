#!/usr/bin/env bash
# Tests for the story docs/requirements/features/hyma-local-checks.feature
# (Hyma checks each story's commit where it's built). Each test reads the rule where the agents read it.
# Run from the repo root: bash tests/hyma-local-checks.sh
set -u
failed=0
result() { if [ "$2" -eq 0 ]; then echo "PASS: $1"; else echo "FAIL: $1"; failed=1; fi; }
has() { grep -qF -- "$2" "$1" || { echo "    $1 doesn't say: $2"; return 1; }; }

hyma_checks_each_commit_before_the_next_story() {
  local bad=0
  has agents/qa.md "Hyma checks each story's commit where Jesse's session runs (a cloud session or my PC), never in GitHub Actions, before Jesse starts the next story" || bad=1
  has agents/qa.md "a new session, given only the story file, its scenarios and that commit's diff, running the scenarios' tests herself" || bad=1
  has agents/developer.md "he doesn't start the next story until she passes it" || bad=1
  return "$bad"
}

a_local_fail_goes_back_to_jesse() {
  local bad=0
  has agents/qa.md "A local \`fail\` goes back to Jesse, who fixes it on the same branch before the next story; it counts toward the retry cap like any fix" || bad=1
  has agents/developer.md "A fix for her local \`fail\` goes on the same branch before the next story and counts toward the retry cap" || bad=1
  return "$bad"
}

her_local_reports_are_on_the_pull_request() {
  has agents/qa.md "is pasted into the pull request's description when it's marked ready, one per story" &&
  has AGILE-PROCESS.md "Her local reports go into the pull request's description when it's marked ready"
}

her_pull_request_check_still_counts() {
  local bad=0
  has agents/qa.md "**A local pass never stands in for her pull request check:**" || bad=1
  has AGILE-PROCESS.md "a local pass never replaces her pull request check: Justin still merges only on her \`QA result: pass\` on the pull request's newest commit" || bad=1
  return "$bad"
}

hyma_checks_each_commit_before_the_next_story; result "Hyma checks each commit before the next story" $?
a_local_fail_goes_back_to_jesse; result "A local fail goes back to Jesse" $?
her_local_reports_are_on_the_pull_request; result "Her local reports are on the pull request" $?
her_pull_request_check_still_counts; result "Her pull request check still counts" $?
exit "$failed"
