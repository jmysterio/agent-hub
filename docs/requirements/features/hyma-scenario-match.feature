# Status: draft
# Epic: none
# Visual: no
# Out of scope: a new technical architect agent (wait and see what the lessons and the bi-weekly review show); coding best practices and tidy code (Ponytail review already covers that); changing the release gate script; other repos until you say Agent Hub is ready for them
# Sensitive (DEVOPS.md list): none. It changes only Hyma's rulebook and adds a test for it.
# Branch: feature/hyma-scenario-match off the open release branch (DEVOPS.md)
# Files: agents/qa.md, tests/hyma-scenario-match.sh
# Merge after: hyma-pass-check
# From: your voice call, 2026-12-17: "Let's add a backlog story to sharpen Haima's ability to check acceptance criteria against the actual outcome and build. From a technical standpoint."
# Why: today a scenario can pass because a test named after it passes, even when the test doesn't check what the scenario's Then says, or the code change doesn't do it.
# Definition of done: see "Definition of done" in agents/solution-architect.md
# Okufre's calls (guesses, not the owner's): a change "has no scenario behind it" when no scenario or Out of scope line explains it; the story row and changelog line that /start-feature always adds don't count. This story overlaps PR #125 (protect-tests), which also edits agents/qa.md; whichever merges second picks up the other's lines.

Feature: Hyma matches every scenario to what the pull request really does
  As the owner of Agent Hub
  I want Hyma to show, for every scenario, the code change that makes it happen and the test line that checks it
  So that a story only passes when the build really does what its acceptance criteria say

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

# Test script
# 1-4. Automated test tests/hyma-scenario-match.sh, one check per scenario name: agents/qa.md has the match-line rule, the "no match" rule, the "Then the test misses" rule and the "Not in the story" rule, and her report template shows the match line and the "Not in the story" list.
# 2-4. Manual, on a throwaway test pull request: a passing test with no code change behind it, a test that skips the Then's check, and one extra unrelated change -> expect Hyma's report to mark "no match", "not verified" and list the extra change, with "QA result: fail".
