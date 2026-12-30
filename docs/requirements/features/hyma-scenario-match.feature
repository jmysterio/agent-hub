# Status: approved 2026-12-28
# Epic: none
# Priority: P2
# Size: Small
# Visual: no
# Out of scope: a new technical architect agent (wait and see what the lessons and the bi-weekly review show); coding best practices and tidy code (Ponytail review already covers that); changing the release gate script; other repos until you say Agent Hub is ready for them
# Sensitive (DEVOPS.md list): none. It changes only Hyma's rulebook and adds a test for it.
# Branch: feature/hyma-scenario-match off the open release branch (DEVOPS.md)
# Files: agents/qa.md, tests/hyma-scenario-match.sh
# Merge after: hyma-on-release
# From: your voice call, 2026-12-17: "Let's add a backlog story to sharpen Haima's ability to check acceptance criteria against the actual outcome and build. From a technical standpoint."
# Why: today a scenario can pass because a test named after it passes, even when the test doesn't check what the scenario's Then says, or the code change doesn't do it.
# Owner's call, 2026-12-28: "yes to all your 5 questions." It moves from the backlog to ready, with hyma-plain-failure-reason merged into it: both change the same report in agents/qa.md.
# From, the merged part: the owner's voice call, 2026-12-17: "Do we need a rule or do we have it already that when a test fails, there's plain English output of why it failed?"
# Okufre's call (a guess, not the owner's): the reason goes on its own "Why:" line under each failed or "not verified" line, so the first three lines of her report stay as they are.
# With hyma-on-release built, these rules cover both her checks: the local one on each story, which stays, and the one on the release.
# Definition of done: see "Definition of done" in agents/solution-architect.md
# Okufre's calls (guesses, not the owner's): a change "has no scenario behind it" when no scenario or Out of scope line explains it; the story row and changelog line that /start-feature always adds don't count. This story overlaps PR #125 (protect-tests), which also edits agents/qa.md; whichever merges second picks up the other's lines.

Feature: Hyma matches every scenario to what the build really does, and says why a failure happened
  As the owner of Agent Hub
  I want Hyma to show, for every scenario, the code change that makes it happen and the test line that checks it
  And to say in everyday words why anything failed
  So that a story only passes when the build does what it says, and I can read a fail without digging through test output

  Scenario: Every scenario gets a match line
    Given a feature pull request Jesse opened from a story
    When Hyma checks it
    Then her report has one line per scenario naming the changed file and lines that make its Then happen
    And the test line that checks that Then

  Scenario: No matching code change fails
    Given a scenario whose test passes
    But no change in the pull request makes its Then happen
    When Hyma checks it
    Then that scenario is marked "no match"
    And her result is "QA result: fail", sent back to Jesse

  Scenario: A test that doesn't check the Then fails
    Given a scenario whose test passes
    But the test never checks what the scenario's Then says
    When Hyma checks it
    Then that scenario is marked "not verified"
    And her report says which part of the Then the test misses

  Scenario: A change no scenario asks for fails
    Given the pull request changes something no scenario or Out of scope line explains
    When Hyma checks it
    Then her report lists it under "Not in the story"
    And her result is "QA result: fail"

  Scenario: A failed scenario says why
    Given a pull request where a scenario's test fails
    When Hyma posts her report
    Then under that scenario's line is a "Why:" line in plain words saying what broke
    And it says what Jesse needs to change

  Scenario: A "not verified" scenario says why
    Given a scenario with no test she can run, or a skipped test
    When Hyma posts her report
    Then its "Why:" line says in plain words what's missing, like "there's no test for this yet"

  Scenario: A red check or a failure outside the story says why
    Given a red GitHub check, or a failure in the whole test suite outside the story
    When Hyma posts her report
    Then that failure also gets a "Why:" line in plain words

  Scenario: No jargon in the reason
    Given any "Why:" line in her report
    When I read it
    Then it uses everyday words, with no error codes or stack traces
    And a file or test name only appears beside the plain reason, never in place of it

  Scenario: The report's first three lines stay the same
    Given a fail report with "Why:" lines
    When the "Hyma (QA)" check reads it
    Then its first three lines are still the name line, the "QA result:" line and the commit line

# Test script
# 1-4. Automated test tests/hyma-scenario-match.sh, one check per scenario name: agents/qa.md has the match-line rule, the "no match" rule, the "Then the test misses" rule and the "Not in the story" rule, and her report template shows the match line and the "Not in the story" list.
# 5-9. Automated test tests/hyma-scenario-match.sh, one check per scenario name: agents/qa.md has the "Why:" rule for failed scenarios, "not verified" scenarios, red checks and whole-suite failures, the no-jargon rule, and her report template shows a "Why:" line with the first three lines unchanged.
# 2-4. Manual, on a throwaway test pull request: a passing test with no code change behind it, a test that skips the Then's check, and one extra unrelated change -> expect Hyma's report to mark "no match", "not verified" and list the extra change, with "QA result: fail".
