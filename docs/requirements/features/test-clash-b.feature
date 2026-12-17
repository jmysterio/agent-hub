# Status: TEST ONLY (failure test, 2026-12-17). Not real work: it has no row in stories.md, so Dan, the noon check and the board never hand it to anyone.
# Epic: none
# Labels: test-only
# Out of scope: anything real. One of two test stories (a and b) that write the same line of the same file, so they clash.
# Sensitive (DEVOPS.md list): none
# Branch: feature/test-clash-b off release/2026-12-17
# Files: docs/failure-tests/clash.md
# Definition of done: once the other clash story merges, this one's pull request shows a merge conflict and is flagged, never merged with broken content.

Feature: TEST - clash test, side b
  As the owner of Agent Hub
  I want two test stories that change the same line
  So that I can see a clash caught and flagged instead of merged as a mess

  Scenario: The clash note says oranges
    Given the clash test branch for side b
    When I read docs/failure-tests/clash.md
    Then its answer line says oranges

  Scenario: The clash is flagged after the other side merges
    Given the other clash story merged into release/2026-12-17
    When the merge conflict check and the release gate look at this pull request
    Then it is flagged as a merge conflict and Justin does not merge it

# Test script
# 1. The clash note says oranges: automated: grep -q "Answer: oranges" docs/failure-tests/clash.md
# 2. The clash is flagged after the other side merges: manual: the merge conflict check's comment and the gate's comment
