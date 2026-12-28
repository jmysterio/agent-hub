# Status: backlog
# Epic: Agent Hub in every repo (story 4 of 5)
# Visual: no (Agent Hub has no screens)
# Definition of done: see "Definition of done" in agents/solution-architect.md
# Depends on: agent-hub PR 97 (adopt-agent-hub) merged, and Agent Hub's first version tag (made when a release with PR 97 merges into main)
# From: my call with Claude on 2026-12-16 ("I want it to be seamless and easy, ideally just running a skill" ... "it needs to be as automatic as possible")
# Out of scope: merging anything; any update that starts on its own; repos not on the update list; updating my PC (that is update-my-pc.feature)
# Sensitive (DEVOPS.md list): yes. Changes .github/scripts/agent-hub-update.sh, .github/workflows/agent-hub-update.yml and .github/workflows/version-tag.yml.
# Branch: feature/update-agent-hub-command off the open release branch (DEVOPS.md)
# Assumptions (Okufre's calls): a new command, /update-agent-hub, that I run on my laptop with my own GitHub sign-in, using the update list in Agent Hub.
#   The plain summary comes from the "In plain English" part of the Agent Hub release pull requests between the two versions (Justin writes it). No AI call.
#   No automatic updates (my call, 2026-12-16, voice): "I don't want Agent Hub changes pushed to each individual repo automatically unless I ask for it."
#   Where update PRs go (my call, 2026-12-16, voice: "open release branch"): into the repo's open release branch, so they reach main with a release I review.
#   With no open release branch, the update PR goes into main, as a PR I merge.
#   So this story also turns off PR 97's automatic update pull requests: agent-hub-update.yml no longer runs when a version tag appears,
#   and version-tag.yml no longer starts it. Running /update-agent-hub is how I ask. It uses my own GitHub sign-in, so no update token is needed.
# Hold (my call, 2026-12-16, voice): "no other repositories are going to be updated until I say Agent Hub is finalized and ready for release to other repositories." Fitness Tracker included.
#   Nobody builds or runs this on another repo before that word. Okufre's call: my word is recorded as a line in priorities.md ("Other repos: ready"), which only changes when I say so.
# Checked 2026-12-28: this command isn't built. What runs today is .github/scripts/agent-hub-update.sh, which sends an update pull request to each repo by itself on every new version, one per version.
#   The owner's 2026-12-27 call (updates go out by themselves) reverses the "only when asked" part of this story. Stopping the pile-up of pull requests is in two stories that aren't built either: reuse-open-update-pr and updates-into-release-branch.
#   Seeing each repo's version is already in the dashboard (its releases-agent-hub-versions story). What's left here is catching up one repo on demand. It waits for the owner to say keep or drop.
# Why: I think this is for updating every repo after an Agent Hub change without visiting each one.

Feature: Update every repo with one command
  As the product owner with several repos
  I want one command that shows and catches up every repo's Agent Hub version
  So that updates take me one run and one merge per repo

  Scenario: See where every repo stands
    Given three repos are on the update list
    When I run /update-agent-hub
    Then it lists each repo with its Agent Hub version and whether it's on the newest one

  Scenario: Nothing reaches a repo on its own
    Given Agent Hub just got a new version tag
    When I haven't run /update-agent-hub
    Then no repo gets an update pull request

  Scenario: Catch up a repo that's behind
    Given a repo is behind and has no open update pull request
    When I run /update-agent-hub
    Then it opens one update pull request in that repo, for me to review

  Scenario: Update goes into the open release branch
    Given Fitness Tracker has an open release branch
    When I run /update-agent-hub fitness-tracker
    Then its update pull request goes into that release branch, not main

  Scenario: No open release branch
    Given a repo has no open release branch
    When I run /update-agent-hub for it
    Then its update pull request goes into main, for me to merge

  Scenario: Update just one repo
    Given Fitness Tracker and Fieldnotes are both behind
    When I run /update-agent-hub fitness-tracker
    Then only Fitness Tracker gets an update pull request

  Scenario: No second update pull request
    Given a repo already has an open update pull request
    When I run /update-agent-hub
    Then it opens no new one and names the open one

  Scenario: Each update says what changed
    Given the command opened an update pull request
    When I open it
    Then its description says in plain words what changed in Agent Hub between the two versions

  Scenario: It never merges
    Given the command opened update pull requests
    When it finishes
    Then every one is still open and waiting for me

  Scenario: Other repos wait for my word
    Given I haven't said Agent Hub is ready for other repos
    When anyone runs /update-agent-hub
    Then it stops, says Agent Hub isn't released to other repos yet, and changes nothing

# Test script
# Hold. Automated: test "Other repos wait for my word" with the priorities.md line missing -> nothing changes.
# 1-4, 6-9. Automated: tests named after each scenario, with GitHub calls faked.
# 2. Also manual: merge a test release into Agent Hub's main -> expect a new tag and no update pull request anywhere.
# 5. Manual: run /update-agent-hub fitness-tracker after a test release -> expect the update pull request in Fitness Tracker to carry the plain-English summary.
