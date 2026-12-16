# From issue: #80
# TEST story for the morning brief dry run. Not a real request: close it after the dry run, never merge it.
# Status: draft
# Epic: none
# Out of scope: any other file; dates on other markdown files
# Sensitive (DEVOPS.md list): none (changes only priorities.md)
# Branch: feature/test-priorities-date off the open release branch (DEVOPS.md)
# Definition of done: see "Definition of done" in agents/solution-architect.md
# Proposed solution: whoever edits priorities.md also updates one "Last updated: YYYY-MM-DD" line under its title, in Eastern time.

Feature: Last-updated date on priorities.md
  As the owner of Agent Hub
  I want to see the date priorities.md was last changed at the top of the file
  So that I can tell at a glance whether my priorities list is current

  Scenario: Date shows after a change
    Given priorities.md has a "Last updated" line under its title
    When an agent changes priorities.md
    Then the "Last updated" line shows today's date in Eastern time

  Scenario: Date stays when nothing changes
    Given priorities.md was last changed on an earlier day
    When a pull request leaves priorities.md alone
    Then the "Last updated" line still shows the earlier date

# Test script
# 1. Date shows after a change: manual: change priorities.md on a test branch -> expect today's date on the "Last updated" line.
# 2. Date stays when nothing changes: manual: open a pull request that doesn't touch priorities.md -> expect the date unchanged.
