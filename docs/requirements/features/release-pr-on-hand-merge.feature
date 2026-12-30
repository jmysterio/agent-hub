# Status: approved 2026-12-28
# Epic: none
# Priority: P1
# Size: Medium
# Visual: no (Agent Hub has no screens)
# Security: yes (a workflow that can write to the repo runs on one more event)
# Labels: needs-approval, sensitive-change
# Out of scope: merging anything; starting checks after a merge made by hand; repos with their own older copy of the gate (updates-carry-more.feature names those)
# Sensitive (DEVOPS.md list): yes, CI: the release gate's workflow and script, here and in devops/template/. Waits for the owner's okay.
# Branch: feature/release-pr-on-hand-merge off the open release branch (DEVOPS.md)
# Files: .github/workflows/release-gate.yml, devops/template/.github/workflows/release-gate.yml, devops/template/.github/scripts/release-gate.sh, devops/template/.github/scripts/test-release-gate.sh, agents/release-manager.md
# Merge after: justin-to-actions, hyma-in-github, hyma-on-release
# From: the owner's Field Notes rollout file, 2026-12-24, lesson 2
# Why: only a merge the gate makes opens the release pull request. It was missed on 2026-12-16, again in Field Notes on 2026-12-24, and again here the same day: #180 was merged by hand into release/2026-12-24b and no release pull request opened.
# Checked 2026-12-24: pull request #177 makes the gate run when a pull request closes, but then it only closes the "Ready to merge" issue. Its rulebook text says a feature the owner merges isn't added to the notes. This story replaces that line.
# Okufre's call (a guess, not the owner's): it covers any branch merged into the open release branch, not only feature/..., because #180 came from a claude/... branch.
# Okufre's call (a guess): it starts no checks. A draft release pull request needs none, and when the release pull request is already ready, the owner's own merge starts them. So a hand merge costs one short gate run and nothing else.
# Merged in, 2026-12-28 (the owner's yes): release-pr-after-my-merge.feature, the same story written again on 2026-12-26 after release/2026-12-25 had four merged pull requests and no release pull request (opened by hand as #202). Its one extra rule, that hand-written notes stay, is in the second scenario.
# Definition of done: see "Definition of done" in agents/solution-architect.md

Feature: The release pull request keeps up when I merge by hand
  As the owner of my repos
  I want the release pull request to open and update whoever does the merge
  So that I never have to ask where it is

  Scenario: The first merge by hand opens the release pull request
    Given an open release branch with no release pull request
    When I merge a pull request into it on GitHub
    Then a draft release pull request into main opens
    And its notes list the pull request I merged

  Scenario: A later merge by hand is added to the notes
    Given an open release pull request
    When I merge another pull request into its release branch by hand
    Then the notes list that one too
    And what was written there by hand is still there

  Scenario: Nothing is listed twice
    Given a pull request the notes already list, whether the gate or I merged it
    When the gate runs for it again
    Then the notes list it once
    And there is still one release pull request

  Scenario: Closing without merging changes nothing
    Given a pull request into the release branch
    When I close it without merging
    Then no release pull request opens and no notes change

  Scenario: A merge by hand starts no extra checks
    Given I merged a pull request into the release branch by hand
    When the gate updates the release pull request
    Then it starts no other workflow

# Test script
# 1-5. Automated tests of those names in devops/template/.github/scripts/test-release-gate.sh: the real script against a stand-in gh. Test 1 runs once for a feature/ branch and once for a claude/ branch.
# After main (a look for the owner, not a scenario): merge the next pull request by hand -> expect a draft release pull request within a few minutes.
