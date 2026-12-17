# Status: TEST ONLY (revert test, 2026-12-17). Not real work: it has no row in stories.md, so Dan, the noon check and the board never hand it to anyone.
# Epic: none
# Labels: test-only
# Out of scope: anything real. This story exists only to be merged into release/2026-12-17 and then undone.
# Sensitive (DEVOPS.md list): none
# Branch: feature/revert-test off release/2026-12-17
# Definition of done: merged into the release branch, then undone by Justin's revert pull request, before the release reaches main.

Feature: TEST - Justin's revert works on the release branch
  As the owner of Agent Hub
  I want a tiny harmless change merged and then undone
  So that I know Justin's revert works before I rely on it

  Scenario: The test note is on the release branch after the merge
    Given the revert test pull request is merged into release/2026-12-17
    When I look at docs/revert-test.md on the release branch
    Then it holds the one-line test note

  Scenario: Justin's revert takes the test note away and keeps history
    Given Justin's revert pull request is merged into release/2026-12-17
    When I look at the release branch
    Then docs/revert-test.md and this story are gone
    And the history still shows both the test merge and the revert

# Test script
# 1. The test note is on the release branch after the merge: automated test "bash tests/revert-test.sh"
# 2. Justin's revert takes the test note away and keeps history: manual: after the revert merges, docs/revert-test.md is gone and git log shows both commits
