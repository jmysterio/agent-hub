# Status: draft
# Epic: none
# Visual: no (Agent Hub has no screens)
# Security: yes (it changes when the update job writes in other repos with AGENT_HUB_UPDATE_TOKEN, and into which branch)
# Labels: needs-approval, sensitive-change
# Out of scope: reusing an open update pull request (that's reuse-open-update-pr.feature), cutting release branches in other repos, merging anything, version tags themselves (they still come with each release)
# Sensitive (DEVOPS.md list): yes, CI: .github/workflows/agent-hub-update.yml, .github/workflows/version-tag.yml and .github/scripts/agent-hub-update.sh. Waits for the owner's okay.
# Branch: feature/updates-on-my-command off the open release branch (DEVOPS.md)
# Files: .github/workflows/agent-hub-update.yml, .github/workflows/version-tag.yml, .github/scripts/agent-hub-update.sh, tests/agent-hub-update.sh, devops/README.md, AGILE-PROCESS.md
# Fits with: reuse-open-update-pr.feature (build that one first; both change agent-hub-update.sh; together they mean one update pull request per repo, into its release branch, opened when I ask)
# From: the owner's rule, 2026-12-16 (voice): "I don't want Agent Hub changes pushed to each individual repo automatically unless I ask for it." Update pull requests come on the owner's command, into the repo's open release branch. Owner's yes to this story, 2026-12-27: "Yes, add that story".
# Why: today the update job doesn't follow that rule (found 2026-12-26 while writing reuse-open-update-pr.feature).
# How it works today (read 2026-12-26): version-tag.yml starts agent-hub-update.yml after every new version tag, and a tag pushed by hand starts it too. agent-hub-update.sh opens each pull request into the repo's default branch (main).
# Owner's call, 2026-12-27: write it to the backlog. This waits in the backlog.
# Definition of done: see "Definition of done" in agents/solution-architect.md

Feature: Agent Hub updates only when I ask, into the release branch
  As the owner of Agent Hub
  I want update pull requests to connected repos to open only when I ask, into each repo's open release branch
  So that nothing reaches my other repos by itself, and updates go through the same release review as everything else

  Scenario: A new version sends nothing by itself
    Given Agent Hub tags a new version
    When the release reaches main
    Then no update pull request opens in any connected repo
    And the version tag still exists

  Scenario: I ask, and the update goes into the release branch
    Given a connected repo has an open release branch
    When I ask for the Agent Hub update, from the Actions tab or through Claude
    Then its update pull request goes into that repo's open release branch, not its main

  Scenario: No open release branch, no pull request
    Given a connected repo has no open release branch
    When I ask for the Agent Hub update
    Then no pull request opens in that repo
    And the run summary says it has no open release branch, so a release branch has to be cut there first

  Scenario: The run summary names the branch for each repo
    Given several connected repos
    When I ask for the Agent Hub update
    Then the run summary says, for each repo, which release branch its pull request went into, or why there's none, with the link

# Test script
# 1. A new version sends nothing by itself: automated test "A new version sends nothing by itself" -> expect version-tag.yml and agent-hub-update.yml to have no automatic start for the update (manual start only)
# 2. I ask, and the update goes into the release branch: automated test "I ask, and the update goes into the release branch" (stand-in gh, as tests/ does for the hotfix merge back) -> expect the pull request's base to be the repo's release branch
# 3. No open release branch, no pull request: automated test "No open release branch, no pull request" -> expect no writes and a summary line
# 4. The run summary names the branch for each repo: automated test "The run summary names the branch for each repo" -> expect one line per repo
