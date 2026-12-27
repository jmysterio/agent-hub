# Status: draft
# Epic: none
# Visual: no (Agent Hub has no screens)
# Security: yes (it changes what the update job writes in other repos with AGENT_HUB_UPDATE_TOKEN: it edits an open pull request there instead of opening one)
# Labels: needs-approval, sensitive-change
# Out of scope: which branch update pull requests go into (today the repo's main), when the job runs (today on every new version tag), merging anything, deleting old update branches
# Sensitive (DEVOPS.md list): yes, CI: the update job's script, .github/scripts/agent-hub-update.sh. Waits for the owner's okay.
# Branch: feature/reuse-open-update-pr off the open release branch (DEVOPS.md)
# Files: .github/scripts/agent-hub-update.sh, tests/agent-hub-update.sh (new), devops/README.md, AGILE-PROCESS.md
# From: the owner's ask, 2026-12-26: when Agent Hub sends out a new version, update the update pull request that's already open in a connected repo instead of opening another.
# Why: each new version opens a new update pull request in every connected repo, so they stack up (on 2026-12-26 the v2026.12.25 and v2026.12.26 ones were open together in Kaizen, Field Notes and Fitness Tracker).
# How it works today (agent-hub-update.sh, read 2026-12-26): every new version tag opens a branch agent-hub/<version> and a pull request "Agent Hub <version>" into each listed repo's main. It skips a repo only when a pull request for that same version is already open.
# Owner's call, 2026-12-26: write it to the backlog. This waits in the backlog.
# Definition of done: see "Definition of done" in agents/solution-architect.md

Feature: One open update pull request per repo
  As the owner of Agent Hub
  I want a new Agent Hub version to update the update pull request that's already open in a connected repo
  So that each repo has one update pull request to review, always on the newest version

  Scenario: An open update pull request moves to the new version
    Given a connected repo has an open Agent Hub update pull request for an older version
    When Agent Hub sends out a new version
    Then no new pull request opens in that repo
    And the open one's AGENT-HUB.md names the new version
    And its title and description name the new version and say which version it moved from

  Scenario: No open update pull request opens one as today
    Given a connected repo has no open Agent Hub update pull request
    When Agent Hub sends out a new version
    Then one update pull request opens for the new version, as it does today

  Scenario: An open pull request is never moved back
    Given a connected repo's open update pull request already names the same or a newer version
    When Agent Hub sends out a version again
    Then that pull request is left as it is
    And the run summary says so

  Scenario: Other changes on the open pull request stay
    Given someone added a commit to the open update pull request
    When Agent Hub sends out a new version
    Then only the version line in AGENT-HUB.md changes
    And the other commit is still there

  Scenario: The run summary says what happened in each repo
    Given several connected repos
    When Agent Hub sends out a new version
    Then the run summary says, for each repo, whether it updated an open pull request, opened one, or left it alone, with the link

# Test script
# 1. An open update pull request moves to the new version: automated test "An open update pull request moves to the new version" (stand-in gh, as tests/ does for the hotfix merge back) -> expect no pull request created, one file update on the open branch, title and body edited
# 2. No open update pull request opens one as today: automated test "No open update pull request opens one as today" -> expect one branch and one pull request
# 3. An open pull request is never moved back: automated test "An open pull request is never moved back" -> expect no writes and a summary line
# 4. Other changes on the open pull request stay: automated test "Other changes on the open pull request stay" -> expect the update to touch only AGENT-HUB.md on top of the branch's newest commit
# 5. The run summary says what happened in each repo: automated test "The run summary says what happened in each repo" -> expect one line per repo
