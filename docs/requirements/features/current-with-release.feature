# Status: approved 2026-12-14
# Epic: Release gate (auto-merge feature PRs into the release branch)
# Out of scope: updating the branch for the author; resolving conflicts
# Sensitive (DEVOPS.md list): yes. The release gate workflow (CI)
# Branch: feature/current-with-release off the open release branch
# Definition of done: see "Definition of done" in agents/solution-architect.md

Feature: Current with the release branch
  As the person who owns every release
  I want a feature PR merged only when it already has everything on the release branch
  So that what passed CI is exactly what lands

  Scenario: Branch is behind the release branch
    Given the release branch has commits the feature branch lacks
    When the gate runs
    Then the PR is not merged
    And the comment says how many commits it's behind and to merge the release branch in

  Scenario: Merge conflict
    Given GitHub shows the PR has a merge conflict
    When the gate runs
    Then the PR is not merged
    And the comment says to resolve the conflict

  Scenario: CI didn't run on the latest commit
    Given the latest commit on the PR has no finished required checks
    When the gate runs
    Then the PR is not merged
    And the comment says CI hasn't run on the latest commit

# Test script
# 1-3. Automated tests of those names in test-release-gate.sh, with recorded compare and PR answers.
