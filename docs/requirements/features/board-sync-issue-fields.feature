# Status: approved 2026-12-27 (the owner's "Fix it now" on a call, for a sync that already stopped)
# Epic: none
# Priority: P1
# Size: Small
# Visual: no (Agent Hub has no screens)
# Security: no (it changes which board field the sync writes; no sign-in, secrets or personal data)
# Labels: needs-approval, sensitive-change
# Out of scope: making board fields or views by code, Priority and Size (the sync never sets them)
# Sensitive (DEVOPS.md list): yes, CI: .github/scripts/board-sync.py. Waits for the owner's okay.
# Branch: feature/board-sync-issue-fields off the open release branch (DEVOPS.md)
# Files: .github/scripts/board-sync.py, .github/scripts/test-board-sync.py
# From: the owner, 2026-12-27: "Fix it now", after the sync stopped with GitHub's "Issue field values cannot be updated using the updateProjectV2ItemFieldValue mutation".
# Why: the board's Flags is a GitHub issue field, which the sync can't set, so every sync stopped at its first card and no stories reached the board.
# Definition of done: see "Definition of done" in agents/solution-architect.md

Feature: The board sync works with GitHub issue fields
  As the owner of Agent Hub
  I want the board sync to keep working when a board field is a GitHub issue field
  So that every story still reaches the board

  Scenario: The board's own Status field wins over an issue field
    Given the board has its own Status field and an issue field also named Status
    When the sync loads the board
    Then it uses the board's own Status field

  Scenario: An issue-field-only Status is named in the setup check
    Given the board's only Status is a GitHub issue field
    When the sync runs
    Then nothing changes and the summary says the board needs its own Status field

  Scenario: An issue-field Flags is left empty and the rest still syncs
    Given the board's Flags is a GitHub issue field
    When the sync runs
    Then every card gets its column and Flags stays empty
    And the summary says Flags was left empty and why

# Test script
# 1. The board's own Status field wins over an issue field: automated test "The board's own Status field wins over an issue field" in .github/scripts/test-board-sync.py
# 2. An issue-field-only Status is named in the setup check: automated test "An issue-field-only Status is named in the setup check" in .github/scripts/test-board-sync.py
# 3. An issue-field Flags is left empty and the rest still syncs: automated test "An issue-field Flags is left empty and the rest still syncs" in .github/scripts/test-board-sync.py; manual: the real sync from this branch, 2026-12-27 20:42 UTC, added 137 cards
