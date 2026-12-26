# Status: draft
# Epic: none
# Visual: no (Agent Hub has no screens)
# Security: no (it only makes the gate's existing release pull request write happen after one more kind of merge: no sign-in, secrets or personal data)
# Labels: needs-approval, sensitive-change
# Out of scope: merging anything, marking the release pull request ready, changing which pull requests the gate merges itself
# Sensitive (DEVOPS.md list): yes, CI: the release gate workflow and its script. Waits for the owner's okay.
# Branch: feature/release-pr-after-my-merge off the open release branch (DEVOPS.md)
# Files: .github/workflows/release-gate.yml, devops/template/.github/scripts/release-gate.sh, devops/template/.github/workflows/release-gate.yml, agents/release-manager.md, tests/
# From: the owner's ask, 2026-12-26: release/2026-12-25 had four merged pull requests but no release pull request into main (opened by hand as #202). Owner's call: backlog it.
# Why: when I merge a pull request into the release branch myself, the gate stands down and no release pull request opens, so a finished release sits unseen.
# Owner's call, 2026-12-26: "Yes, backlog it." This waits in the backlog.
# Definition of done: see "Definition of done" in agents/solution-architect.md

Feature: The release pull request opens after my own merge too
  As the owner of Agent Hub
  I want the release pull request into main to open, or update, when I merge a pull request into the release branch myself
  So that every finished release shows up for my review without anyone asking for it

  Scenario: My merge opens the release pull request
    Given a release branch with no open release pull request into main
    When I merge a pull request into that release branch myself
    Then a draft release pull request into main opens
    And its notes list the pull request I merged

  Scenario: My merge is added to an open release pull request
    Given a release branch whose release pull request into main is already open
    When I merge another pull request into that release branch myself
    Then that pull request is added to the release pull request's notes
    And what was written there by hand is still there

  Scenario: Any branch name counts
    Given a pull request into the release branch whose branch doesn't start with feature/
    When I merge it myself
    Then the release pull request opens or updates the same way

  Scenario: Closing without merging changes nothing
    Given a pull request into the release branch
    When I close it without merging
    Then no release pull request opens and its notes don't change

# Test script
# 1. My merge opens the release pull request: automated test "My merge opens the release pull request" (stand-in gh, as tests/ does for the hotfix merge back) -> expect one draft pull request into main with the merged pull request in its notes
# 2. My merge is added to an open release pull request: automated test "My merge is added to an open release pull request" -> expect the new entry plus the hand-written text unchanged
# 3. Any branch name counts: automated test "Any branch name counts" -> expect the same result for a claude/ branch
# 4. Closing without merging changes nothing: automated test "Closing without merging changes nothing" -> expect no pull request opened or edited
