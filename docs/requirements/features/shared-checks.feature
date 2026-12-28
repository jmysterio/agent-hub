# Status: backlog
# Epic: Agent Hub in every repo (story 5 of 5)
# Priority: P3
# Size: Large
# Visual: no (Agent Hub has no screens)
# Definition of done: see "Definition of done" in agents/solution-architect.md
# Depends on: agent-hub PR 97 (adopt-agent-hub) merged, and Agent Hub's first version tag (made when a release with PR 97 merges into main)
# From: my call with Claude on 2026-12-16 ("I want it to be seamless and easy, ideally just running a skill" ... "it needs to be as automatic as possible")
# Out of scope: deploys (they run on my laptop); repos with no app code yet, like Fitness Tracker today
# Sensitive (DEVOPS.md list): yes. CI, the security scan and the release gate (.github/ and devops/template/.github/).
# Branch: feature/shared-checks off the open release branch (DEVOPS.md)
# Assumptions (Okufre's calls): the CI, security and release gate workflows move into Agent Hub as shared (reusable) workflows. Each repo keeps one
#   short file per check that calls Agent Hub's at the repo's Agent Hub version, plus its own settings (its lint, test and build commands).
#   Agent Hub stays private, so it needs one setting I turn on once: Agent Hub -> Settings -> Actions -> General -> Access,
#   "Accessible from repositories owned by jmysterio". Unverified guess: GitHub allows this for a personal account. Check it first, before building.
#   Pinned to the version (my call, 2026-12-16, voice: "I do not want my other repos auto updating"), so a fix reaches a repo only when I ask for its update pull request and merge it.
#   Free Actions minutes: private repos get 2,000 a month; public ones (Kaizen, my website) have no limit.
# Hold (my call, 2026-12-16, voice): "no other repositories are going to be updated until I say Agent Hub is finalized and ready for release to other repositories." Fitness Tracker included.
#   Nobody builds or runs this on another repo before that word. Okufre's call: my word is recorded as a line in priorities.md ("Other repos: ready"), which only changes when I say so.
# Why: I think this is for fixing a check once in Agent Hub instead of in every repo.

Feature: Shared checks from Agent Hub
  As the product owner with several repos
  I want each repo's checks to come from Agent Hub
  So that a fix to a check reaches every repo without copying files

  Scenario: A fix reaches every repo
    Given Kaizen and Fieldnotes call Agent Hub's shared CI
    When Agent Hub releases a CI fix and I run /update-agent-hub and merge the update pull requests
    Then their next CI run uses the fix
    And the update pull requests changed only version lines

  Scenario: Private repos use them with no token
    Given Agent Hub is private and its sharing setting is on
    When Fieldnotes' CI runs
    Then it runs Agent Hub's shared check, and Fieldnotes holds no Agent Hub token

  Scenario: Each repo keeps its own commands
    Given Kaizen's tests run with a different command than Fieldnotes'
    When each repo's CI runs
    Then each runs its own commands through the same shared check

  Scenario: Sharing setting is off
    Given Agent Hub's sharing setting is off
    When a repo's CI runs
    Then the run fails with a message naming the setting to turn on

# Test script
# 0. First, before building: turn on the sharing setting and call a tiny shared workflow from Fieldnotes -> expect it to run. If GitHub refuses, stop and come back to me.
# 1-4. Manual on GitHub: run each repo's CI after each change -> expect the result in each Then.
