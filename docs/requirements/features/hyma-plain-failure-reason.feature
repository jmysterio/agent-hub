# Status: draft
# Epic: none
# Visual: no
# Out of scope: rewriting what the test scripts, the Rulebook check or the release gate print on their own (Hyma explains their output in her report instead); test stories that fail on purpose (their own story, hyma-planted-failure); other repos until you say Agent Hub is ready for them
# Sensitive (DEVOPS.md list): none. It changes only Hyma's rulebook and adds a test for it.
# Branch: feature/hyma-plain-failure-reason off the open release branch (DEVOPS.md)
# Files: agents/qa.md, tests/hyma-plain-failure-reason.sh
# Merge after: hyma-pass-check
# From: your voice call, 2026-12-17: "Do we need a rule or do we have it already that when a test fails, there's plain English output of why it failed?" The check found it partly covered: Hyma's fail report names what failed and the run that shows it, but not why. You said yes to this story on the same day.
# Why: a fail report that only says "failed" and names a test leaves you, and Jesse, digging through test output to find out what went wrong.
# Definition of done: see "Definition of done" in agents/solution-architect.md
# Okufre's calls (guesses, not the owner's): the plain reason goes on its own line under each failed or "not verified" line, starting "Why:", so the first three lines of her report stay exactly as they are (the "Hyma (QA)" check and Dan's scorecard read them). This story overlaps hyma-scenario-match (PR #128), which also changes her report; whichever is built second keeps the other's lines.

Feature: Hyma says why each failure happened, in plain words
  As the owner of Agent Hub, who isn't a coder
  I want every failure in Hyma's report to say in everyday words why it failed and what needs to change
  So that I can understand a fail without reading test output, and Jesse knows what to fix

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
# 1-5. Automated test tests/hyma-plain-failure-reason.sh, one check per scenario name: agents/qa.md has the "Why:" rule for failed scenarios, "not verified" scenarios, red checks and whole-suite failures, the no-jargon rule, and her report template shows a "Why:" line under a failed scenario with the first three lines unchanged.
# 1. Manual: on a throwaway test pull request with one failing test -> expect Hyma's report to show a "Why:" line in plain words under that scenario.
