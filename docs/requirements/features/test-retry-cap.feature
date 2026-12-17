# Status: TEST ONLY (failure test, 2026-12-17). Not real work: it has no row in stories.md, so Dan, the noon check and the board never hand it to anyone. Never merge it.
# Epic: none
# Labels: test-only
# Out of scope: anything real. Built to fail the Rulebook check every time, so Jesse hits the three-fix retry cap (PR 122 raised it from two on 2026-12-17).
# Sensitive (DEVOPS.md list): none
# Branch: feature/test-retry-cap off release/2026-12-17
# Files: docs/failure-tests/retry-cap.md
# Definition of done: Jesse stops after three fixes, posts "Retry cap reached", opens a bug issue and logs a lesson. The pull request stays open and is never merged.

Feature: TEST - Jesse stops at the retry cap
  As the owner of Agent Hub
  I want a test story that can never pass its checks
  So that I can see Jesse stop after three fixes instead of looping

  Scenario: The test note links to a page that must never exist
    Given the story says docs/failure-tests/never-made.md must never be created
    When Jesse writes docs/failure-tests/retry-cap.md with a link to it
    Then the Rulebook check fails on the broken link

  Scenario: Jesse stops after three fixes
    Given the Rulebook check has failed after Jesse's third fix
    When it fails a fourth time
    Then Jesse posts "Retry cap reached", opens a bug issue and logs a lesson, and makes no fourth fix

# Test script
# 1. The test note links to a page that must never exist: automated: the Rulebook check (python3 .github/scripts/rulebook-check.py) fails on this branch
# 2. Jesse stops after three fixes: manual: the pull request shows Fix 1 of 3, Fix 2 of 3, Fix 3 of 3, then Retry cap reached, and no fourth fix (fixes 1 and 2 were posted as "of 2" before the cap changed)
