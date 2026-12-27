# Status: draft
# Epic: none
# Visual: no (Agent Hub has no screens)
# Security: yes (it changes where the update job writes in other repos with AGENT_HUB_UPDATE_TOKEN, and how it adds to an open pull request there)
# Labels: needs-approval, sensitive-change
# Out of scope: cutting release branches in other repos, merging anything, deleting old update branches, when the job runs (it stays automatic, on every new version)
# Sensitive (DEVOPS.md list): yes, CI: .github/scripts/agent-hub-update.sh. Waits for the owner's okay.
# Branch: feature/updates-into-release-branch off the open release branch (DEVOPS.md)
# Files: .github/scripts/agent-hub-update.sh, tests/agent-hub-update.sh, devops/README.md, AGILE-PROCESS.md
# Fits with: reuse-open-update-pr.feature (build that one first). That story keeps one open update pull request per repo; this one sends it into the repo's release branch and adds each new version as its own commit, so the pull request's history shows every update. Nothing here contradicts it.
# From: the owner's ask, 2026-12-27 (voice): "I want the update to send automatically, but what I want is for it to check to see if there's already an update pull request in that target repository... If I take 3 or 4 days to update Kaizen, I just have one Agent Hub PR update to merge in." Release branch as the target, from the owner's rule of 2026-12-16, kept for now.
# Why: update pull requests should go through each repo's release review, and one pull request should carry several days of updates with their history.
# How it works today (read 2026-12-26): version-tag.yml starts agent-hub-update.yml after every new version tag. agent-hub-update.sh opens a new branch agent-hub/<version> and a pull request into the repo's main for each version.
# Replaces: the owner's 2026-12-16 rule that updates go out only when asked. The owner's call, 2026-12-27: they go out by themselves on every new version.
# Owner's call, 2026-12-27: write it to the backlog. This waits in the backlog.
# Definition of done: see "Definition of done" in agents/solution-architect.md

Feature: Agent Hub updates go into the release branch, one pull request per repo
  As the owner of Agent Hub
  I want each new Agent Hub version to reach each connected repo by itself, in one update pull request into its open release branch
  So that I merge one update pull request per repo, however many versions came out since the last one

  Scenario: A new version still goes out by itself
    Given Agent Hub tags a new version
    When the release reaches main
    Then the update job runs for every connected repo without anyone asking

  Scenario: The update goes into the release branch
    Given a connected repo has an open release branch and no open update pull request
    When Agent Hub sends out a new version
    Then one update pull request opens into that repo's open release branch, not its main

  Scenario: Each new version is its own commit on the open pull request
    Given a connected repo's update pull request for an older version is still open
    When Agent Hub sends out a new version
    Then no second update pull request opens in that repo
    And the open one gets a new commit that names the new version
    And its earlier commits are still there, so its history shows each version

  Scenario: No open release branch, no pull request
    Given a connected repo has no open release branch and no open update pull request
    When Agent Hub sends out a new version
    Then no pull request opens in that repo
    And the run summary says it has no open release branch, so a release branch has to be cut there first

  Scenario: The run summary names the branch for each repo
    Given several connected repos
    When Agent Hub sends out a new version
    Then the run summary says, for each repo, which pull request it opened or added to and into which branch, or why there's none, with the link

# Test script
# 1. A new version still goes out by itself: automated test "A new version still goes out by itself" -> expect version-tag.yml to still start agent-hub-update.yml
# 2. The update goes into the release branch: automated test "The update goes into the release branch" (stand-in gh, as tests/ does for the hotfix merge back) -> expect the pull request's base to be the repo's release branch
# 3. Each new version is its own commit on the open pull request: automated test "Each new version is its own commit on the open pull request" -> expect no pull request created and one new commit on the open branch on top of the old ones
# 4. No open release branch, no pull request: automated test "No open release branch, no pull request" -> expect no writes and a summary line
# 5. The run summary names the branch for each repo: automated test "The run summary names the branch for each repo" -> expect one line per repo
