# Status: approved 2026-12-28
# Epic: none
# Priority: P1
# Size: Small
# Visual: no (Agent Hub has no screens)
# Security: yes (it takes a secret and write rights away from a workflow)
# Labels: needs-approval, sensitive-change
# Out of scope: Hyma's check, which keeps its own Claude step and secret; how Claude solves a conflict when I ask; other repos
# Sensitive (DEVOPS.md list): yes, CI: .github/workflows/merge-conflict.yml. Waits for the owner's okay.
# Branch: feature/remove-conflict-robot off the open release branch (DEVOPS.md)
# Files: .github/workflows/merge-conflict.yml, .github/scripts/merge-conflict-check.sh, .github/scripts/test-merge-conflict-check.sh, tests/justin-to-actions.sh, agents/release-manager.md, agents/project-manager.md, AGILE-PROCESS.md, manual-setup-log.md
# Merge after: none
# From: the conflict check of all stories, 2026-12-28. Replaces conflict-fixer-starts and conflict-fixer-honest-report, which repaired the robot (both are in git history).
# Owner's call, 2026-12-28: "remove it, I can just ask you to help solve merge conflicts when they come in." On 2026-12-27 they had also said they don't want conflict agents using up Claude usage.
# Why: no fix by the robot was found. It stopped on 2026-12-18, 2026-12-24 and 2026-12-27, and once it reported a fix someone else had made.
# Definition of done: see "Definition of done" in agents/solution-architect.md

Feature: A merge conflict tags me and starts no Claude run
  As the owner of Agent Hub
  I want a plain comment when a pull request has a conflict
  So that I can ask Claude to solve it, and nothing spends usage by itself

  Scenario: A conflict tags me once
    Given an open pull request that gets a merge conflict
    When the merge conflict check runs
    Then one comment tags me, names the branch it conflicts with, and says to ask Claude to solve it
    And the same conflict gets no second comment

  Scenario: No Claude run starts
    Given the merge conflict workflow
    When I read it
    Then it has no Claude step, no Claude secret and no right to write code

  Scenario: A solved conflict that comes back tags me again
    Given a conflict I was tagged for that has been solved
    When the same pull request gets a new conflict
    Then I get a new comment

  Scenario: The rulebooks say the same
    Given agents/release-manager.md, agents/project-manager.md and AGILE-PROCESS.md
    When I read what happens on a merge conflict
    Then they say I'm tagged and ask Claude, with no automatic fix and no two-try limit

# Test script
# 1 and 3. Automated tests of those names in .github/scripts/test-merge-conflict-check.sh, with its stand-in gh.
# 2. No Claude run starts: automated test of that name in the same file: it reads the workflow.
# 4. The rulebooks say the same: automated test of that name in the same file: it reads the three files.
