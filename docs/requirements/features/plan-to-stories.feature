# Status: approved 2026-12-28
# Epic: none
# Priority: P2
# Size: Small
# Visual: no (Agent Hub has no screens)
# Security: no (rulebook words; approval rules stay as they are)
# Out of scope: changing what the release gate counts as approved; building from a plan whose stories aren't on main; skipping Hyma, Vera or any check
# Sensitive (DEVOPS.md list): none
# Branch: feature/plan-to-stories off the open release branch (DEVOPS.md)
# Files: devops/claude-global/commands/start-feature.md, agents/solution-architect.md, tests/plan-to-stories.sh (new)
# Merge after: hyma-in-github
# From: the owner's Field Notes rollout file, 2026-12-24, lesson 6
# Why: the owner gave a finished plan and asked for few questions. The process had no route for that, so the gate kept saying the stories weren't approved.
# Owner's call, 2026-12-24: "I dont want a script to approve stories. That should be my job." So the gate keeps its rule that a story is approved only on main, where only the owner merges. The stories go into a release branch by themselves, and that release goes into main before any code is built. It's how the five audit stories went in on 2026-12-24 (pull requests #175, then #176).
# How a story gets marked today (checked 2026-12-24): the owner's merge into main is the approval. When the build starts, Jesse changes the story's first line from draft to approved, with the date it reached main (/start-feature, step 0b). That line records the approval and never gives it. No script changes it, and the git history shows none that ever did.
# Okufre's call (a guess, not the owner's): when a release branch is already open with unfinished work, the stories wait for that release. One open release branch at a time stays the rule.
# Fits with updates-into-release-branch: a release branch that only holds an Agent Hub update isn't unfinished work. The plan's stories join that release instead of waiting.
# Definition of done: see "Definition of done" in agents/solution-architect.md

Feature: A finished plan goes straight to stories
  As the product owner
  I want to hand over a whole plan and get all its stories at once
  So that I approve one set and the build starts without an interview

  Scenario: A plan skips the interview
    Given I give Claude a written plan and ask it to build it
    When /start-feature runs
    Then its steps save the plan in the repo and turn it into stories in one go
    And they ask only what the plan leaves open, in one message

  Scenario: One approval for the whole plan
    Given the stories from a plan
    When they come to me
    Then they are in one pull request that holds only stories and the plan
    And the steps say which two merges approve them: that one, then its release into main
    And no build starts before both

  Scenario: Only my merge approves a story
    Given the stories are in the release branch and not on main
    When Claude, the gate or any script looks at them
    Then they count as waiting for me, whatever their status line says
    And the release pull request names each story my merge will approve

  Scenario: The plan is built as one epic
    Given a plan with four or more stories, all on main
    When the build starts
    Then every story names the same branch, and they're built there in the plan's order with one pull request

  Scenario: A release is already open
    Given a release branch is open with unfinished work, not only an Agent Hub update
    When I hand over a plan
    Then the steps tell me the stories wait for that release, and name it

# Test script
# 1-5. Automated tests of those names in tests/plan-to-stories.sh: a script finds each rule in both files. Test 3 also runs the real gate against a stand-in gh: a story marked approved that isn't on main is refused.
# After main (a look for the owner): hand over a small plan in a test repo -> expect one message of questions at most, then one pull request.
