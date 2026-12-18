# Status: approved 2026-12-16
# Epic: Agent Hub in every repo (story 3 of 5)
# Visual: no (Agent Hub has no screens)
# Definition of done: see "Definition of done" in agents/solution-architect.md
# Depends on: agent-hub PR 97 (adopt-agent-hub) merged, and Agent Hub's first version tag (made when a release with PR 97 merges into main)
# From: my call with Claude on 2026-12-16 ("I want it to be seamless and easy, ideally just running a skill" ... "it needs to be as automatic as possible")
# Out of scope: adding CI to Fitness Tracker (it has no app code yet); moving Fieldnotes and Kaizen (same command, run later, one repo at a time)
# Sensitive (DEVOPS.md list): yes. Changes Fitness Tracker's DEVOPS.md and CLAUDE.md.
# Branch: feature/move-older-repos off the open release branch (DEVOPS.md). The move itself goes on feature/adopt-agent-hub off Fitness Tracker's open release branch.
# Assumptions (Okufre's calls): today /adopt-agent-hub stops on a repo whose CLAUDE.md already has a Process section. Fitness Tracker has one,
#   plus a short DEVOPS.md and five stories with the old status words (Draft, Building). Fitness Tracker is the first test.
#   Its PR 7 (feature/no-release-gate) edits DEVOPS.md, so I merge or close it before the move.
# Draft stories (my call, 2026-12-16, voice): "Put them in backlog at first so that stories that may be stale don't get built."
# Hold (my call, 2026-12-16, voice): "no other repositories are going to be updated until I say Agent Hub is finalized and ready for release to other repositories." Fitness Tracker included.
#   Nobody builds or runs this on another repo before that word. Okufre's call: my word is recorded as a line in priorities.md ("Other repos: ready"), which only changes when I say so.
# Why: I think this is for bringing repos I set up the old way onto the new setup without doing it by hand.

Feature: Move older repos onto Agent Hub
  As the product owner
  I want /adopt-agent-hub to also move a repo that was set up the old way
  So that every repo follows Agent Hub the same way

  Scenario: Fitness Tracker moves over
    Given Fitness Tracker has DEVOPS.md and a Process section in CLAUDE.md, and no AGENT-HUB.md
    When I run /adopt-agent-hub there and say OK to its plan
    Then a pull request into its open release branch adds AGENT-HUB.md and replaces the old Process section with the Agent Hub one

  Scenario: The repo's own rules stay
    Given Fitness Tracker's DEVOPS.md has a "What's different here" section
    When the move runs
    Then those rules are still in the repo afterwards, and the rest of DEVOPS.md points to Agent Hub

  Scenario: Old story status words are updated
    Given Fitness Tracker's story list has rows that say Draft or Building
    When the move runs
    Then rows that said Building say In progress
    And rows that said Draft say Backlog

  Scenario: Nothing else changes
    Given the move ran
    When I look at the pull request's files
    Then it changes only AGENT-HUB.md, CLAUDE.md, DEVOPS.md, the story list and the version-tag workflow

  Scenario: Other repos wait for my word
    Given I haven't said Agent Hub is ready for other repos
    When anyone runs /adopt-agent-hub in Fitness Tracker
    Then it stops, says Agent Hub isn't released to other repos yet, and changes nothing

# Test script
# Hold. Automated: test "Other repos wait for my word" with the priorities.md line missing -> nothing changes.
# 1-4. Automated: tests/move-older-repos.sh, one function per scenario, on a copy shaped like Fitness Tracker.
# First real test: run it on Fitness Tracker -> expect one pull request into release/YYYY-MM-DD there with only those files.
