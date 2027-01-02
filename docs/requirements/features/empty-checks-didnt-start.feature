# Status: draft
# Epic: none
# Priority: P3
# Size: Small
# Visual: no (Agent Hub has no screens)
# Security: no (it only changes how a count is reported)
# Out of scope: finding why those runs didn't start; re-running them
# Sensitive (DEVOPS.md list): yes, CI: the daily check's script. Waits for the owner's okay.
# Branch: feature/empty-checks-didnt-start off the open release branch (DEVOPS.md)
# Files: agents/project-manager.md, .github/scripts/project-check.sh, tests/project-check.sh
# Merge after: lighter-reading, lesson-root-cause-link
# From: the Saturday agent review, 2027-01-02 (suggestion 3, the owner's pick)
# Why: 24 checks on the Dec 30 and Dec 31 release pull requests show as failed, but nothing inside them ran. Those releases merged fine, so the failed-check count was mostly noise.
# Definition of done: see "Definition of done" in agents/solution-architect.md

Feature: A check that never ran says "didn't start"
  As the owner reading the morning post and the Saturday review
  I want a check where nothing ran counted apart from a real failure
  So that the failed-check number shows real problems only

  Scenario: A run with no steps counts as didn't start
    Given a check run that failed with no jobs inside it
    When Dan counts failed checks
    Then it is counted under "didn't start", not under failed

  Scenario: A real failure still counts as failed
    Given a check run where a step failed
    When Dan counts failed checks
    Then it is counted under failed

  Scenario: The metrics line shows both
    Given the last 7 days had both kinds
    When Dan writes the metrics line
    Then it shows failed checks and checks that didn't start as two numbers

# Test script
# 1. A run with no steps counts as didn't start: automated test "A run with no steps counts as didn't start" (stand-in gh with a run that has no jobs)
# 2. A real failure still counts as failed: automated test "A real failure still counts as failed"
# 3. The metrics line shows both: automated test "The metrics line shows both"
