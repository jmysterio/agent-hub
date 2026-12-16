# Status: backlog
# Epic: Agent Hub in every repo (story 2 of 5)
# Visual: no (Agent Hub has no screens)
# Definition of done: see "Definition of done" in agents/solution-architect.md
# Depends on: agent-hub PR 97 (adopt-agent-hub) merged, and Agent Hub's first version tag (made when a release with PR 97 merges into main)
# From: my call with Claude on 2026-12-16 ("I want it to be seamless and easy, ideally just running a skill" ... "it needs to be as automatic as possible")
# Out of scope: repos set up the old way (story 3); shared checks (story 5); changing GitHub settings for me
# Sensitive (DEVOPS.md list): yes. Adds a repo to .github/agent-hub-repos.json and .github/scripts/project-check.sh in Agent Hub.
# Branch: feature/adopt-agent-hub-one-run off the open release branch (DEVOPS.md)
# Assumptions (Okufre's calls): builds on /adopt-agent-hub from PR 97, which today stops after the repo's own pull request and asks two questions.
#   Now one run does all of it: the repo's pull request, and one pull request in Agent Hub that adds the repo to the update list
#   and to Dan's project list (agents/project-manager.md and .github/scripts/project-check.sh). I still merge both.
#   The version-tag workflow comes with the repo's pull request instead of a second one.
# Hold (my call, 2026-12-16, voice): "no other repositories are going to be updated until I say Agent Hub is finalized and ready for release to other repositories." Fitness Tracker included.
#   Nobody builds or runs this on another repo before that word. Okufre's call: my word is recorded as a line in priorities.md ("Other repos: ready"), which only changes when I say so.
# Why: I think this is for setting up a new repo by running one command and merging what it opens.

Feature: Set up Agent Hub in one run
  As the product owner with several repos
  I want one command to set up Agent Hub in a new repo, start to finish
  So that adding a repo takes me one run and a couple of merges

  Scenario: One run sets up a new repo
    Given a repo with no Agent Hub files
    When I run /adopt-agent-hub there and say OK to its plan
    Then a pull request in that repo adds AGENT-HUB.md, the Process section in CLAUDE.md and the version-tag workflow
    And a pull request in Agent Hub adds the repo to the update list and to Dan's project list

  Scenario: I get a checklist of my steps
    Given the run opened both pull requests
    When it finishes
    Then it lists each GitHub step only I can do, with where to click: merge commits only, let Actions create pull requests, and delete branches after merge

  Scenario: An already set up repo is left alone
    Given a repo that already has AGENT-HUB.md
    When I run /adopt-agent-hub there
    Then it says the repo is already set up and changes nothing

  Scenario: Agent Hub has no version yet
    Given Agent Hub has no version tag
    When I run /adopt-agent-hub
    Then it says Agent Hub needs its first release into main and changes nothing

  Scenario: Other repos wait for my word
    Given I haven't said Agent Hub is ready for other repos
    When anyone runs /adopt-agent-hub in another repo
    Then it stops, says Agent Hub isn't released to other repos yet, and changes nothing

# Test script
# Hold. Automated: test "Other repos wait for my word" with the priorities.md line missing -> nothing changes.
# 1. Automated: tests/adopt-agent-hub.sh "One run sets up a new repo" on a throwaway repo -> both changes made, nothing else.
#    Manual: run it on a throwaway GitHub repo -> expect two pull requests, one in each repo.
# 2. Manual: read the hand-off -> expect the four steps with where to click.
# 3-4. Automated: tests/adopt-agent-hub.sh cases of those names -> nothing changes.
