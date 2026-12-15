# Status: approved 2026-12-14
# Epic: Release gate (auto-merge feature PRs into the release branch)
# Out of scope: changing what CI checks in each repo; repos with no CI (story 3)
# Sensitive (DEVOPS.md list): yes. CI workflows: devops/template/.github/workflows/ci.yml and security.yml, fieldnotes-ai/.github/workflows/security.yml
# Branch: feature/ci-on-feature-prs off the open release branch
# Definition of done: see "Definition of done" in agents/solution-architect.md
# Assumptions: GitHub's free plan can't mark checks as required on a private repo, so each repo lists its required checks in .github/release-gate.json.
#   Fieldnotes AI: CI and Secret scan (blocking). Agent Hub: Scripts, hooks and JSON and Secret scan (blocking). The dependency audit stays advisory.

Feature: CI runs on feature PRs before the merge
  As the person who owns every release
  I want CI and the secret scan to run on PRs into release branches, and the gate to require them
  So that nothing reaches the release branch without passing the same checks as a release

  Scenario: Secret scan runs on a PR into a release branch
    Given a repo using the template's security.yml
    When a PR into release/<date> opens
    Then the PR shows the "Secret scan (blocking)" check

  Scenario: Every required check green on the latest commit
    Given every check listed in .github/release-gate.json passed on the PR's latest commit
    When the gate runs
    Then the CI check passes in the gate's report

  Scenario: A required check failed
    Given one required check failed on the PR's latest commit
    When the gate runs
    Then the PR is not merged
    And the gate's comment names that check and says to fix it and push

  Scenario: Checks still running
    Given a required check is still running when the gate looks
    When the gate runs
    Then the gate waits and looks again instead of merging or failing
    And if the check is still running 20 minutes later, the gate's comment says it stopped waiting and names the check

# Test script
# 1. Secret scan runs on a PR into a release branch: manual: open the Fieldnotes AI test PR -> expect the check on it.
# 2-4. Automated tests of those names in test-release-gate.sh, with recorded check-run answers.
#    Manual: Fieldnotes AI test PR with a failing test -> expect no merge and the comment.
