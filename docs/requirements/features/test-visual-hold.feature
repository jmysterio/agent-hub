# Status: TEST ONLY (failure test, 2026-12-17). Not real work: it has no row in stories.md, so Dan, the noon check and the board never hand it to anyone. Never merge it.
# Epic: none
# Visual: yes
# Labels: needs-approval, visual-change
# Out of scope: anything real. A tiny visual change, so Justin holds it for the owner instead of merging.
# Sensitive (DEVOPS.md list): none
# Branch: feature/test-visual-hold off release/2026-12-17
# Files: docs/failure-tests/visual-hold.md
# Definition of done: the release gate labels the pull request needs-approval and visual-change, and Justin does not merge it. It stays open and is never merged.

Feature: TEST - Justin holds a visual change for the owner
  As the owner of Agent Hub
  I want a tiny visual test change
  So that I can see Justin wait for me instead of merging it

  Scenario: The test note shows one colored box
    Given the visual hold test branch
    When I open docs/failure-tests/visual-hold.md on GitHub
    Then it shows one diagram box filled in a color

  Scenario: The gate labels it and Justin holds it
    Given the pull request for this story is open into release/2026-12-17
    When the release gate looks at it
    Then it carries the needs-approval and visual-change labels
    And the gate says it waits for the owner, and Justin does not merge it

# Test script
# 1. The test note shows one colored box: automated: grep -q "style box fill" docs/failure-tests/visual-hold.md
# 2. The gate labels it and Justin holds it: manual: the pull request's labels and the gate's comment
