# Status: draft
# Epic: Agent Hub in every repo (story 4 of 5)
# Visual: no (Agent Hub has no screens)
# Definition of done: see "Definition of done" in agents/solution-architect.md
# Depends on: agent-hub PR 97 (adopt-agent-hub) merged, and Agent Hub's first version tag (made when a release with PR 97 merges into main)
# From: my call with Claude on 2026-12-16 ("I want it to be seamless and easy, ideally just running a skill" ... "it needs to be as automatic as possible")
# Out of scope: merging anything; repos not on the update list; updating my PC (that is update-my-pc.feature)
# Sensitive (DEVOPS.md list): yes. Changes .github/scripts/agent-hub-update.sh.
# Branch: feature/update-agent-hub-command off the open release branch (DEVOPS.md)
# Assumptions (Okufre's calls): a new command, /update-agent-hub, that I run on my laptop with my own GitHub sign-in, using the update list in Agent Hub.
#   The plain summary comes from the "In plain English" part of the Agent Hub release pull requests between the two versions (Justin writes it). No AI call.
#   The automatic update pull requests from PR 97 keep running; this command is for seeing where things stand and catching up.
# Why: I think this is for updating every repo after an Agent Hub change without visiting each one.

Feature: Update every repo with one command
  As the product owner with several repos
  I want one command that shows and catches up every repo's Agent Hub version
  So that updates take me one run and one merge per repo

  Scenario: See where every repo stands
    Given three repos are on the update list
    When I run /update-agent-hub
    Then it lists each repo with its Agent Hub version and whether it's on the newest one

  Scenario: Catch up a repo that's behind
    Given a repo is behind and has no open update pull request
    When I run /update-agent-hub
    Then it opens one update pull request in that repo

  Scenario: No second update pull request
    Given a repo already has an open update pull request
    When I run /update-agent-hub
    Then it opens no new one and names the open one

  Scenario: Each update says what changed
    Given an update pull request is opened, by the command or automatically
    When I open it
    Then its description says in plain words what changed in Agent Hub between the two versions

  Scenario: It never merges
    Given the command opened update pull requests
    When it finishes
    Then every one is still open and waiting for me

# Test script
# 1-3, 5. Automated: tests named after each scenario, with GitHub calls faked.
# 4. Manual: tag Agent Hub on a test release -> expect the update pull request in Fitness Tracker to carry the plain-English summary.
