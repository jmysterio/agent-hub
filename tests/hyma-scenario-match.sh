#!/usr/bin/env bash
# Tests for the story docs/requirements/features/hyma-scenario-match.feature: Hyma matches every scenario
# to what the build really does, and says in plain words why anything failed. Hyma is a markdown
# rulebook, so each test checks that agents/qa.md states the rule and that her report template shows it.
# Run from the repo root: bash tests/hyma-scenario-match.sh
# By hand, on a throwaway pull request: a passing test with no code change behind it, a test that skips
# the Then's check, and an extra unrelated change -> "no match", "not verified", "Not in the story", fail.
set -u
qa=agents/qa.md
failed=0
checks="$(awk '/^## How she checks/ { on = 1; next } on && /^## / { exit } on' "$qa")"
report="$(awk '/^## Her report/ { on = 1; next } on && /^## / { exit } on' "$qa")"
templates="$(awk '/^```/ { on = !on; next } on' <<<"$report")"
pass_report="$(awk '/^\*\*Hyma/ { n++ } n == 1' <<<"$templates")"
fail_report="$(awk '/^\*\*Hyma/ { n++ } n == 2' <<<"$templates")"
result() { if [ "$2" -eq 0 ]; then echo "PASS: $1"; else echo "FAIL: $1"; failed=1; fi; }
# rule <text> <words>...: one line of the text holds all of them.
rule() {
  local lines="$1" w; shift
  for w in "$@"; do lines="$(grep -iF -- "$w" <<<"$lines")"; done
  [ -n "$lines" ] || { echo "    no one line says: $*"; return 1; }
}

every_scenario_gets_a_match_line() {
  local bad=0
  rule "$checks" "one line per scenario" "changed file and lines" "test line" || bad=1
  rule "$report" "one line per scenario" '"no match"' "built in" "test line" || bad=1
  rule "$pass_report" "Scenario:" "passed" "built in <file:lines>" "checked by <test file:line>" || bad=1
  return "$bad"
}
no_matching_code_change_fails() { rule "$checks" 'is marked "no match" and the result is `QA result: fail`' "even when its test passes"; }
a_test_that_doesnt_check_the_then_fails() { rule "$checks" "never checks what the Then says" '"not verified"' "which part of the Then"; }
a_change_no_scenario_asks_for_fails() {
  local bad=0
  rule "$checks" 'goes under "Not in the story" in her report, and the result is `QA result: fail`' "Out of scope" || bad=1
  rule "$fail_report" "Not in the story" || bad=1
  return "$bad"
}
a_failed_scenario_says_why() {
  local bad=0
  rule "$report" "Why:" "what broke" "what Jesse needs to change" || bad=1
  # In the template the reason is right under the scenario that failed.
  grep -A1 -E '^- Scenario: .*: failed' <<<"$fail_report" | grep -q '^  Why: ' || { echo "    the fail template has no Why: line under its failed scenario"; bad=1; }
  return "$bad"
}
a_not_verified_scenario_says_why() {
  local bad=0
  rule "$report" "Why:" '"not verified"' "what's missing" "there's no test for this yet" || bad=1
  grep -A1 -E '^- Scenario: .*: not verified' <<<"$fail_report" | grep -q '^  Why: ' || { echo "    the fail template has no Why: line under its not verified scenario"; bad=1; }
  return "$bad"
}
a_red_check_or_a_failure_outside_the_story_says_why() {
  local bad=0
  rule "$report" "Why:" "red GitHub check" "whole test suite" || bad=1
  grep -A1 -E '^- Whole test suite: .*failed' <<<"$fail_report" | grep -q '^  Why: ' || { echo "    the fail template has no Why: line under a failure outside the story"; bad=1; }
  return "$bad"
}
no_jargon_in_the_reason() { rule "$report" "Why:" "everyday words" "no error codes" "stack traces" "never in place of it"; }
the_reports_first_three_lines_stay_the_same() {
  local bad=0 want
  for r in pass fail; do
    want="$(printf '**Hyma (QA)**\nQA result: %s\nCommit checked: <full SHA of the commit she checked>' "$r")"
    if [ "$r" = pass ]; then r="$pass_report"; else r="$fail_report"; fi
    [ "$(head -3 <<<"$r")" = "$want" ] || { echo "    a template's first three lines are: $(head -3 <<<"$r")"; bad=1; }
  done
  return "$bad"
}

every_scenario_gets_a_match_line; result "Every scenario gets a match line" $?
no_matching_code_change_fails; result "No matching code change fails" $?
a_test_that_doesnt_check_the_then_fails; result "A test that doesn't check the Then fails" $?
a_change_no_scenario_asks_for_fails; result "A change no scenario asks for fails" $?
a_failed_scenario_says_why; result "A failed scenario says why" $?
a_not_verified_scenario_says_why; result "A \"not verified\" scenario says why" $?
a_red_check_or_a_failure_outside_the_story_says_why; result "A red check or a failure outside the story says why" $?
no_jargon_in_the_reason; result "No jargon in the reason" $?
the_reports_first_three_lines_stay_the_same; result "The report's first three lines stay the same" $?
exit "$failed"
