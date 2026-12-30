# Status: approved 2026-12-28
# Epic: none
# Priority: P2
# Size: Large
# Visual: no (Agent Hub has no screens)
# Security: yes (it changes where the update job writes in other repos with AGENT_HUB_UPDATE_TOKEN: it can cut a release branch there and add to an open pull request)
# Labels: needs-approval, sensitive-change
# Out of scope: merging anything, opening the release pull request into that repo's main, deleting old update branches, when the job runs (it stays automatic, on every new version)
# Sensitive (DEVOPS.md list): yes, CI: .github/scripts/agent-hub-update.sh. Waits for the owner's okay.
# Branch: feature/updates-into-release-branch off the open release branch (DEVOPS.md)
# Files: .github/scripts/agent-hub-update.sh, .github/workflows/merge-conflict.yml, .github/scripts/merge-conflict-check.sh (and the merge conflict check a connected repo runs, if it has one), tests/agent-hub-update.sh (new), devops/README.md, AGILE-PROCESS.md
# Merge after: remove-conflict-robot
# Merged in, 2026-12-28: reuse-open-update-pr (one open update pull request per repo). Both rewrite agent-hub-update.sh, so building them apart pays for the work twice.
# From: the owner's ask, 2026-12-27 (voice): "I want the update to send automatically, but what I want is for it to check to see if there's already an update pull request in that target repository... If I take 3 or 4 days to update Kaizen, I just have one Agent Hub PR update to merge in." Release branch as the target, from the owner's rule of 2026-12-16, kept for now.
# Owner's call, 2026-12-27 (voice): with no open release branch and no open update pull request, the update makes a release branch in that repo and opens the pull request into it.
# Why: update pull requests should go through each repo's release review, and one pull request should carry several days of updates with their history.
# Owner's call, 2026-12-27 (voice): keep the update branch as it is (like agent-hub/v2026.12.26 on Field Notes #46) and add the next version to it. A conflict there is settled by a plain script, "Agent Hub's newest copy wins", with no Claude usage ("I don't want more merge conflict resolution agents to run and use up Claude usage"). A hand edit to an Agent Hub file in that repo is flagged for the owner, not fixed. Owner: "Yeah, that works."
# How it works today (read 2026-12-26): version-tag.yml starts agent-hub-update.yml after every new version tag. agent-hub-update.sh opens a new branch agent-hub/<version> and a pull request into the repo's main for each version.
# Replaces: the owner's 2026-12-16 rule that updates go out only when asked. The owner's call, 2026-12-27: they go out by themselves on every new version.
# Owner's call, 2026-12-27: write it to the backlog. Then, 2026-12-28, to merging the two and marking the result ready: "yes to all your 5 questions."
# Fits with plan-to-stories: a release branch that only holds an Agent Hub update doesn't count as unfinished work, so new stories may join it.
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
    And its branch keeps its first name, like agent-hub/v2026.12.26
    And its title and description name the new version and say which version it moved from

  Scenario: An open pull request is never moved back
    Given a connected repo's open update pull request already names the same or a newer version
    When Agent Hub sends out a version again
    Then that pull request is left as it is
    And the run summary says so

  Scenario: Other commits on the open pull request stay
    Given someone added a commit to the open update pull request
    When Agent Hub sends out a new version
    Then the other commit is still there

  Scenario: A conflict on the update branch is settled without Claude
    Given a connected repo's open update pull request has a merge conflict in a file only Agent Hub updates write
    When Agent Hub sends out a new version
    Then a plain script settles it with Agent Hub's newest copy, in a merge commit on the update branch
    And I get no comment about that conflict

  Scenario: A hand edit to an Agent Hub file is flagged, not fixed
    Given someone changed a file that Agent Hub updates write, inside the connected repo, by hand
    When Agent Hub sends out a new version
    Then the hand edit is left as it is
    And the update pull request and the run summary say which file was edited by hand, for the owner to decide

  Scenario: No open release branch, so one is made
    Given a connected repo has no open release branch and no open update pull request
    When Agent Hub sends out a new version
    Then a new release branch, release/<today's date>, is cut from that repo's main
    And the update pull request opens into that new release branch
    And the run summary says it made the release branch

  Scenario: The run summary names the branch for each repo
    Given several connected repos
    When Agent Hub sends out a new version
    Then the run summary says, for each repo, which pull request it opened or added to and into which branch, or why there's none, with the link

# Test script
# 1. A new version still goes out by itself: automated test "A new version still goes out by itself" -> expect version-tag.yml to still start agent-hub-update.yml
# 2. The update goes into the release branch: automated test "The update goes into the release branch" (stand-in gh, as tests/ does for the hotfix merge back) -> expect the pull request's base to be the repo's release branch
# 3. Each new version is its own commit on the open pull request: automated test "Each new version is its own commit on the open pull request" -> expect no pull request created and one new commit on the open branch on top of the old ones
# 4. A conflict on the update branch is settled without Claude: automated test "A conflict on the update branch is settled without Claude" -> expect a merge commit with Agent Hub's copy, and the merge conflict check leaving no comment on agent-hub/ branches
# 5. A hand edit to an Agent Hub file is flagged, not fixed: automated test "A hand edit to an Agent Hub file is flagged, not fixed" -> expect no change to that file and a flag in the pull request and the summary
# 6. No open release branch, so one is made: automated test "No open release branch, so one is made" -> expect one new release/<date> branch off main, the pull request into it, and a summary line
# 7. The run summary names the branch for each repo: automated test "The run summary names the branch for each repo" -> expect one line per repo
# 8. An open pull request is never moved back: automated test "An open pull request is never moved back" -> expect no writes and a summary line
# 9. Other commits on the open pull request stay: automated test "Other commits on the open pull request stay" -> expect the new commit on top of the branch's newest one
