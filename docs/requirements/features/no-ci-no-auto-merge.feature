# Status: approved 2026-12-14
# Epic: Release gate (auto-merge feature PRs into the release branch)
# Out of scope: adding CI to Fitness Tracker, Kaizen or the portfolio site
# Sensitive (DEVOPS.md list): yes. The release gate workflow (CI) and DEVOPS.md wording
# Branch: feature/no-ci-no-auto-merge off the open release branch
# Definition of done: see "Definition of done" in agents/solution-architect.md
# Assumptions: the gate is installed in Fieldnotes AI and Agent Hub (both have real CI now). Fitness Tracker has no CI, so it gets no gate,
#   and its DEVOPS.md says feature PRs there are merged by hand. Kaizen and the portfolio have no release branches yet, so they get nothing.

Feature: No CI, no auto-merge
  As the person who owns every release
  I want a repo with no real checks to never auto-merge
  So that an empty green never counts as a pass

  Scenario: PR shows zero checks
    Given a feature PR whose latest commit has no check runs
    When the gate runs
    Then the PR is not merged
    And the gate's comment says "No CI here, merge by hand"

  Scenario: Repo has no gate settings
    Given a repo with the gate workflow but no .github/release-gate.json
    When the gate runs on a feature PR
    Then the PR is not merged
    And the comment says the required checks aren't listed

  Scenario: Fitness Tracker stays manual
    Given the stories are built
    When I read fitness-tracker DEVOPS.md
    Then it says feature PRs there are merged by hand until it has CI

# Test script
# 1-2. Automated tests of those names in test-release-gate.sh.
# 3. Manual: read the file -> expect the line.
