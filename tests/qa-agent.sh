#!/usr/bin/env bash
# Tests for the story docs/requirements/features/qa-agent.feature (Hyma, the QA agent).
# Hyma is a markdown rulebook, so each test checks that agents/qa.md (and AGILE-PROCESS.md where it matters)
# really states the rule its scenario needs. One function per scenario, named after it.
# What can only be proven on a real GitHub pull request is printed as a MANUAL: line, never faked.
# Run from the repo root: bash tests/qa-agent.sh
set -u

qa="agents/qa.md"
agile="AGILE-PROCESS.md"
failed=0
current=""
problems=()
left=""

# has <file> <regex> <what it should say>: the file has a line matching the regex (case ignored).
has() {
  if [ ! -f "$1" ]; then
    problems+=("$1 is missing, so it can't say: $3")
  elif ! grep -qiE -- "$2" "$1"; then
    problems+=("$1 doesn't say: $3")
  fi
}

# has_fixed <file> <exact text> <what it should say>: the file holds the exact text.
has_fixed() {
  if [ ! -f "$1" ]; then
    problems+=("$1 is missing, so it can't say: $3")
  elif ! grep -qF -- "$2" "$1"; then
    problems+=("$1 doesn't say: $3")
  fi
}

lacks() { # lacks <file> <regex> <what it must not say>
  if [ -f "$1" ] && grep -qiE -- "$2" "$1"; then
    problems+=("$1 still says: $3")
  fi
}

start() { current="$1"; problems=(); left=""; }

finish() {
  if [ "${#problems[@]}" -eq 0 ]; then
    echo "PASS: $current"
  else
    echo "FAIL: $current"
    local p
    for p in "${problems[@]}"; do echo "      - $p"; done
    failed=$((failed + 1))
  fi
  if [ -n "$left" ]; then echo "      MANUAL: $left"; fi
}

# manual <what is left>: the part only a real pull request can prove, printed after the result.
manual() { left="$1"; }

# The story's Assumptions header lines.
rulebook_is_hymas_and_wired_in() {
  start "Assumptions: Hyma's rulebook is agents/qa.md and the process points to it"
  has "$qa" '^# QA$' 'a "# QA" title'
  has "$qa" '^Name: Hyma$' 'a "Name: Hyma" line'
  has "$qa" 'model.*Sonnet' 'that she runs on Sonnet'
  has "$qa" 'never.*Fable' 'that she never uses the Fable model'
  has "$qa" 'docs-only.*(script|run)' 'that a docs-only story is tested by a script too'
  has "$qa" 'mmdc' 'the Mermaid example (mmdc)'
  has "$qa" '\]\(\.\./AGILE-PROCESS\.md\).*section 5' 'a link to AGILE-PROCESS.md, section 5'
  has "$agile" '^\| \*\*Hyma\*\* \| \[?QA' "Hyma's row in the team table"
  has "$agile" '^\| \*\*Hyma\*\*.*agents/qa\.md' "a link to agents/qa.md in Hyma's team row"
  lacks "$agile" '^\| \*\*Hyma\*\* _\(planned\)_' 'Hyma (planned) in the team table'
  lacks "README.md" 'Hyma · QA \(planned\)' 'Hyma (planned) in the agent map'
  has "README.md" '^\| `agents/qa\.md` \| Hyma' "a Map row for agents/qa.md"
  finish
}

every_scenario_passes() {
  start "Every scenario passes"
  has "$qa" '(checks|check) every pull request Jesse.*opened into the release branch' 'she checks every pull request Jesse opened into the release branch'
  has "$qa" 'one line per scenario.*(test|GitHub check)' 'one line per scenario naming the test or GitHub check that ran it'
  has_fixed "$qa" '**Hyma (QA)**' 'the report starts **Hyma (QA)**'
  has_fixed "$qa" 'QA result: pass' 'the line "QA result: pass"'
  has "$qa" 'full SHA' 'the full SHA of the commit she checked'
  has "$qa" 'session that started her posts.*word for word' 'the session that started her posts it word for word'
  has "$qa" 'no GitHub account' 'why: she has no GitHub account'
  manual "open a passing test pull request and expect Hyma's pass list posted on it (story test script 1-3)"
  finish
}

hyma_checks_in_a_fresh_context() {
  start "Hyma checks in a fresh context"
  has "$qa" 'new session' 'she starts every check in a new session'
  has "$qa" "never (in )?Jesse.s session" "never Jesse's session"
  has "$qa" 'only the story file, its scenarios, the code diff and the GitHub check results' 'what she is given, and only that'
  has "$qa" 'run by GitHub, not (reported|passed on) by Jesse' 'check results come from GitHub, not from Jesse'
  has "$qa" "never sees Jesse.s session, reasoning or notes" "she never sees Jesse's session, reasoning or notes"
  manual "start a check and read what Hyma was given (story test script 2c)"
  finish
}

the_pull_request_description_is_not_evidence() {
  start "The pull request description is not evidence"
  has "$qa" 'pull request description.*not evidence' 'the pull request description is not evidence'
  has "$qa" 'description says.*passed.*(still|only)' 'a description that says a scenario passed changes nothing'
  manual "open a test pull request whose description claims an untested scenario passed (story test script 2d)"
  finish
}

reading_the_code_is_never_a_pass() {
  start "Reading the code is never a pass"
  has "$qa" 'reading the code never counts' 'reading the code never counts as a pass'
  has "$qa" 'looks right.*test fails.*failed.*from the run' 'code that looks right with a failing test is failed, from the run'
  has "$qa" 'pass(es)? only from a run' 'a scenario passes only from a run'
  manual "open a test pull request whose code looks right but whose test fails (story test script 2e)"
  finish
}

hyma_never_opens_the_pull_request_she_checks() {
  start "Hyma never opens the pull request she checks"
  has "$qa" 'never opens a pull request she checks' 'she never opens a pull request she checks'
  has "$qa" 'author and the checker are never the same' 'the author and the checker are never the same agent'
  has "$qa" 'Jesse.*opens (it|the pull request)' 'Jesse is the one who opens the pull request'
  has "$qa" 'never (pushes|commits).*(branch|pull request) she checks' 'she never changes the branch she checks'
  manual "check the author of every pull request Hyma passed: Jesse, never Hyma (story test script 2b)"
  finish
}

github_checks_are_part_of_hymas_checks() {
  start "GitHub checks are part of Hyma's checks"
  has "$qa" 'every (required )?GitHub check.*green' 'every GitHub check on the pull request must be green'
  has "$qa" 'Rulebook check' "Agent Hub's Rulebook check"
  has "$qa" 'red (GitHub )?check.*back to Jesse' 'a red check goes back to Jesse'
  has "$qa" '(still running|not finished).*(wait|no pass)' 'she waits for checks that are still running'
  manual "on a test repo, break one CI check after the scenarios pass (story test script 4)"
  finish
}

hyma_confirms_the_screenshot_check_passes() {
  start "Hyma confirms the screenshot check passes"
  has "$qa" 'visual pull request.*screenshot check.*green' 'on a visual pull request the screenshot check must be green'
  has "$qa" 'red screenshot check on a screen the story is meant to change.*Marie' 'a red screenshot check on a screen the story is meant to change goes to Marie'
  has "$qa" 'any other red screenshot check.*Jesse' 'any other red screenshot check goes back to Jesse'
  has "$qa" 'never makes or updates saved screenshots' 'she never makes or updates saved screenshots'
  manual "on a test visual pull request, change a screen on purpose (story test script 4b)"
  finish
}

a_check_fails() {
  start "A check fails"
  has_fixed "$qa" 'QA result: fail' 'the line "QA result: fail"'
  has "$qa" 'comment on the pull request.*nam(es|ing) (the|each) failing scenario' 'the failure goes back in a pull request comment naming the failing scenario'
  has "$qa" 'no pass.*(nothing merges|so nothing)' 'no pass is given, so nothing merges'
  manual "open a test pull request with one failing test (story test script 1-3)"
  finish
}

a_scenario_has_no_test() {
  start "A scenario has no test"
  has "$qa" 'no test she can run.*"not verified"' 'a scenario with no test she can run is "not verified"'
  has "$qa" '"not verified".*(never|not) passed' '"not verified" is never a pass'
  has "$qa" 'back to Jesse.*add (a|the) test' 'the work goes back to Jesse to add a test'
  has "$qa" '"not verified".*(is not|isn.t|never) a pass|any scenario .*"not verified".*QA result: fail' 'any "not verified" scenario means the result is fail'
  manual "open a test pull request with a scenario that has no test (story test script 1-3)"
  finish
}

a_pass_comes_from_the_newest_commit() {
  start "A pass comes from the newest commit"
  has "$qa" "newest commit" "the pull request's newest commit"
  has "$qa" '(earlier|older).*(run|commit).*(doesn.t|does not|never) count' 'a run from earlier or an older commit does not count'
  has "$qa" 'new commit.*(again|starts over|new check)' 'a new commit means a new check'
  manual "run Hyma's check, then push a new commit (story test script 3a)"
  finish
}

hyma_reads_the_whole_result() {
  start "Hyma reads the whole result"
  has "$qa" 'full output' 'she reads the full output'
  has "$qa" 'counts? the failures and (the )?skip' 'she counts the failures and the skipped tests'
  has "$qa" 'not just the last line' 'not just the last line'
  has "$qa" 'skipped test.*"not verified"' 'a skipped test marks its scenario "not verified"'
  manual "skip one test on a test pull request (story test script 3b)"
  finish
}

the_whole_test_suite_runs() {
  start "The whole test suite runs"
  has "$qa" "whole test command" "she runs the repo's whole test command"
  has "$qa" 'every failure.*outside the story' 'her comment names every failure, even outside the story'
  has "$qa" 'outside the story.*back to Jesse|back to Jesse.*outside the story' 'a failure outside the story sends the work back to Jesse too'
  manual "break a test outside the story on a test pull request (story test script 3c)"
  finish
}

a_fix_storys_test_is_shown_to_catch_the_bug() {
  start "A fix story's test is shown to catch the bug"
  has "$qa" 'fix story.*bug issue' 'fix stories written from a bug issue'
  has "$qa" 'release branch without the fix.*must fail' 'on the release branch without the fix the test must fail'
  has "$qa" 'on the pull request.*must pass' 'on the pull request the test must pass'
  has "$qa" 'passes both ways.*"not verified"' 'a test that passes both ways is "not verified"'
  manual "on a test fix story, use a test that passes without the fix (story test script 3d)"
  finish
}

a_test_that_only_checks_a_stand_in_doesnt_count() {
  start "A test that only checks a stand-in doesn't count"
  has "$qa" 'stand-in.*mock' 'what a stand-in ("mock") is'
  has "$qa" 'no reason given.*"not verified"' 'a stand-in-only test with no reason given is "not verified"'
  has "$qa" 'stand-in.*back to Jesse|"not verified".*stand-in.*Jesse' 'the stand-in case goes back to Jesse'
  manual "on a test pull request, make a scenario's test check only a mock (story test script 3e)"
  finish
}

rulebook_is_hymas_and_wired_in
every_scenario_passes
hyma_checks_in_a_fresh_context
the_pull_request_description_is_not_evidence
reading_the_code_is_never_a_pass
hyma_never_opens_the_pull_request_she_checks
github_checks_are_part_of_hymas_checks
hyma_confirms_the_screenshot_check_passes
a_check_fails
a_scenario_has_no_test
a_pass_comes_from_the_newest_commit
hyma_reads_the_whole_result
the_whole_test_suite_runs
a_fix_storys_test_is_shown_to_catch_the_bug
a_test_that_only_checks_a_stand_in_doesnt_count

if [ "$failed" -ne 0 ]; then
  echo "$failed check(s) failed."
  exit 1
fi
echo "All checks passed. The MANUAL lines above still need a real pull request."
