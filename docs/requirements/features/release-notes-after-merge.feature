# Status: approved 2026-12-14
# Epic: Release gate (auto-merge feature PRs into the release branch)
# Out of scope: merging the release PR into main
# Sensitive (DEVOPS.md list): yes. The release gate workflow (CI)
# Branch: feature/release-notes-after-merge off the open release branch
# Definition of done: see "Definition of done" in agents/solution-architect.md
# Assumptions: the built-in GITHUB_TOKEN merges, and a merge made with it doesn't start other workflows, so the gate starts CI and Security on the
#   release branch with a workflow dispatch, which does run. No new secret.

Feature: Release notes after the merge
  As the person who reviews each release
  I want the release PR into main updated every time the gate merges a feature
  So that the release PR always says what's in it

  Scenario: First feature merged opens the release PR
    Given no release PR into main is open for this release branch
    When the gate merges a feature PR
    Then a release PR from the release branch into main is open
    And its notes list the feature, a link to its PR, a link to its .feature file and the "What changed" bullets from the feature PR

  Scenario: Later feature merged updates the release PR
    Given the release PR into main is already open
    When the gate merges another feature PR
    Then the release PR's notes add that feature the same way and keep the earlier ones

  Scenario: Release branch CI runs on the merge
    Given the gate merged a feature PR
    When I open the release branch's latest commit on GitHub
    Then CI and Security ran on that commit

# Test script
# 1-2. Automated tests of those names in test-release-gate.sh, with recorded PR answers. Manual: the passing Fieldnotes AI test PR -> expect the release PR.
# 3. Manual: check the release branch's latest commit -> expect both checks.
