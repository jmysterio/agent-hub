# Status: draft
# Epic: none
# Priority: P4
# Size: Small
# Visual: no
# Out of scope: the keep or throwaway labels and Justin undoing test changes (story test-keep-throwaway); the monthly fire drill (story fire-drill); changing the test pull requests already open (112 to 114); other repos until you say Agent Hub is ready for them
# Sensitive (DEVOPS.md list): none. It changes only Hyma's and Okufre's rulebooks and adds a test for it.
# Branch: feature/hyma-planted-failure off the open release branch (DEVOPS.md)
# Files: agents/qa.md, agents/solution-architect.md, tests/hyma-planted-failure.sh
# Merge after: test-keep-throwaway
# From: your voice call, 2026-12-17: "for test only stories, is there a rule for Hyma to print out to say that this was meant to break the test?" The check found no such rule: only the test pull requests' own descriptions say they fail on purpose. You said yes to this story on the same day.
# Why: on a test story Hyma's report just says "fail", which reads the same as a real problem, so you can't tell at a glance whether the test did its job.
# Definition of done: see "Definition of done" in agents/solution-architect.md
# Okufre's calls (guesses, not the owner's): it builds on the "# Test kind:" line from test-keep-throwaway, so it merges after that story. Okufre adds one more header line to every test story, "# Planted failure:", saying in plain words what should fail. The result line stays "QA result: fail" on a planted failure, so a test story still never merges by accident, and the first three lines of her report stay exactly as they are. If the planted failure doesn't happen, that is news too: the test didn't prove anything, so she says so and files a process issue.

Feature: Hyma says when a failure was planted on purpose
  As the owner of Agent Hub
  I want Hyma's report on a test story to say the failure was meant to happen, and whether it showed up as planned
  So that I can tell a planted failure from a real problem without digging

  Scenario: A test story says what should fail
    Given Okufre writes a test story
    When I read its header
    Then a "# Planted failure:" line says in plain words what is meant to fail

  Scenario: The planted failure happens as planned
    Given a test story whose planted failure shows up when Hyma checks it
    When she posts her report
    Then right after the commit line it says "Test story: this failure was planted on purpose"
    And it names the planted failure and says it was caught as planned
    And the result is still "QA result: fail", so it never merges

  Scenario: A different failure shows up
    Given a test story where something other than the planted failure fails
    When Hyma posts her report
    Then that other failure is marked as a real failure, not a planted one
    And it goes back to Jesse like any other fail

  Scenario: The planted failure doesn't happen
    Given a test story whose planted failure never shows up
    When Hyma posts her report
    Then it says "Planted failure not seen: this test didn't prove anything"
    And she files a process issue naming the test story

  Scenario: Ordinary stories don't get the line
    Given a story with no "# Test kind:" line
    When Hyma posts her report
    Then it has no "Test story:" line

# Test script
# 1. Automated test tests/hyma-planted-failure.sh, "A test story says what should fail": agents/solution-architect.md's story format has the "# Planted failure:" line for test stories.
# 2-5. Automated test tests/hyma-planted-failure.sh, one check per scenario name: agents/qa.md has the "Test story: this failure was planted on purpose" line in the right place, the caught-as-planned rule with the result still fail, the real-failure rule, the "Planted failure not seen" rule with its process issue, and no "Test story:" line on ordinary stories.
# 2. Manual: on a throwaway test pull request with one planted broken link -> expect Hyma's report to say the failure was planted and caught as planned.
