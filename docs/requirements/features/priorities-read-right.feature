# Status: approved 2026-12-28
# Epic: none
# Priority: P1
# Size: Small
# Visual: no (Agent Hub has no screens)
# Security: no (it changes how two scripts read one text file)
# Labels: needs-approval, sensitive-change
# Out of scope: changing priorities.md; moving any repo; editing priorities from the dashboard
# Sensitive (DEVOPS.md list): yes, CI: .github/scripts/board-sync.py. Waits for the owner's okay.
# Branch: feature/priorities-read-right off the open release branch (DEVOPS.md)
# Files: .github/scripts/board-sync.py, .github/scripts/test-board-sync.py, devops/shim/move.sh, tests/move-older-repos.sh, tests/project-check.sh, devops/claude-global/commands/adopt-agent-hub.md
# Merge after: push-guard-shim
# From: found by Claude during the backlog review, 2026-12-28. The owner's yes to writing it, the same day: "yes to all your 5 questions."
# Why: priorities.md now uses headings, like "### 1. Agent Hub", and says "Other repositories: READY". The board looks for lines that start with "1. " and move.sh looks for "Other repos: ready". So the project order comes from other numbered lines or from Dan's table, and move.sh says Agent Hub isn't released.
# Okufre's call (a guess, not the owner's): the scripts learn the owner's new format and still read the old one. The owner's file isn't changed to suit a script.
# Okufre's call (a guess): only a numbered heading, or a numbered line in a file with no numbered headings, counts as a priority. A numbered step under a heading doesn't.
# Definition of done: see "Definition of done" in agents/solution-architect.md

Feature: The board and the move script read my priorities file as I write it
  As the owner of Agent Hub
  I want the scripts to understand the priorities file the way it's written today
  So that projects are in my order and my word on other repos counts

  Scenario: Numbered headings set the order
    Given priorities.md lists my priorities as headings like "### 1. Agent Hub"
    When the board works out the project order
    Then projects come in the order of those headings
    And a project no heading names comes after them, in the order of Dan's table

  Scenario: Steps under a heading don't count
    Given a heading with its own numbered steps under it, and one step names a project
    When the board works out the project order
    Then that step doesn't move the project

  Scenario: The old format still works
    Given a priorities.md with lines like "1. Agent Hub: get it stable" and no numbered headings
    When the board works out the project order
    Then the order is the same as before this story

  Scenario: My word on other repos is understood
    Given priorities.md on main says "**Other repositories: READY**"
    When move.sh checks whether other repos are released
    Then it goes on
    And the adopt-agent-hub command says the same line counts

  Scenario: Anything less than ready still stops
    Given the line is missing, says something other than ready, or sits inside a code block
    When move.sh checks
    Then it stops and changes nothing

# Test script
# 1-3. Automated tests of those names in .github/scripts/test-board-sync.py, one of them on a copy of today's priorities.md.
# 4-5. Automated tests of those names in tests/move-older-repos.sh.
