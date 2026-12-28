# Status: draft
# Epic: none
# Priority: P2
# Size: Medium
# Visual: no (Agent Hub has no screens)
# Security: yes (an AI call that can push to a pull request's branch)
# Labels: needs-approval, sensitive-change
# Out of scope: how Claude resolves a conflict; the two-try limit; other repos
# Sensitive (DEVOPS.md list): yes, CI: .github/workflows/merge-conflict.yml. Waits for the owner's okay.
# Branch: feature/conflict-fixer-starts off the open release branch (DEVOPS.md)
# Files: .github/workflows/merge-conflict.yml, .github/scripts/merge-conflict-check.sh, .github/scripts/test-merge-conflict-check.sh, agents/release-manager.md
# Merge after: justin-to-actions, release-pr-on-hand-merge, workflow-least-rights
# From: found by Claude on 2026-12-24 while building hyma-in-github. Not in either lessons file.
# Why: the merge conflict fixer has never fixed a conflict. Its one real try (Actions run 50359137989, 2026-12-18) stopped with "Unsupported event type: push".
# Checked 2026-12-24: Claude's GitHub action takes a run started by name (workflow_dispatch) and refuses one started by a push. Pull request #177 starts this workflow by name after the gate merges, which should work. A push or a merge by hand still fails.
# Owner's call, 2026-12-24: "we should fix it if its a simple fix and dosnt slow down other work." So it's built last, after every other open story from the two rollout files.
# Stop rule: if the fix needs more than the files listed above, or the one real try after main fails, stop. Take the Claude step out instead, let the comment tag the owner, and handle conflicts one at a time.
# Okufre's call (a guess, not the owner's): on a push, the check starts this same workflow by name when it finds a conflict, and leaves the fix to that run. GitHub's built-in token may start a run by name.
# Definition of done: see "Definition of done" in agents/solution-architect.md

Feature: The merge conflict fixer really starts
  As the owner of Agent Hub
  I want a merge conflict to reach Claude however it came about
  So that I don't find out days later that nobody was fixing it

  Scenario: A conflict after a push is handed over
    Given a push that leaves an open pull request with a merge conflict
    When the merge conflict check runs
    Then it starts one run by name, and that run is the one that calls Claude
    And the run started by the push doesn't call Claude

  Scenario: A handover isn't a loop
    Given a run that was started by name
    When it finds a conflict
    Then it goes on to the fix and starts no other run
    And one conflict counts as one try and gets one comment

  Scenario: No conflict starts nothing
    Given a push that leaves no conflicts
    When the check runs
    Then no second run starts

  Scenario: A failed handover reaches me
    Given GitHub refuses to start the run by name
    When the check finds a conflict
    Then the comment on the pull request tags me instead of saying Claude is on it

# Test script
# 1-4. Automated tests of those names in .github/scripts/test-merge-conflict-check.sh, with its stand-in gh; test 1 also reads the workflow's conditions.
# After main (a look for the owner, once): a test pull request with a planted conflict, labeled test-only -> expect Claude's merge commit on it, then close it without merging. If it fails, the stop rule above applies.
