# Status: approved 2026-12-14
# Epic: Release gate (auto-merge feature PRs into the release branch)
# Out of scope: changing repo settings for you
# Sensitive (DEVOPS.md list): yes. The release gate workflow (CI); DEVOPS.md wording. No git-guard change: the merge runs in GitHub Actions, not Claude Code.
# Branch: feature/merge-commits-only off the open release branch
# Definition of done: see "Definition of done" in agents/solution-architect.md

Feature: Merge commits only
  As the person who wants specs to trace to code
  I want every gate merge to be a merge commit
  So that each feature's history stays whole

  Scenario: Gate merges with a merge commit
    Given a feature PR that passed every gate check
    When the gate merges it
    Then the release branch's new commit has two parents and its message starts "Merge pull request"

  Scenario: Steps to turn off squash and rebase
    Given the stories are built
    When I read devops/README.md
    Then it lists the GitHub settings steps to turn off squash and rebase merging in each repo

# Test script
# 1. Manual on the passing Fieldnotes AI test PR -> expect a two-parent commit on the release branch.
#    Automated test "Gate merges with a merge commit" checks the API call uses merge_method=merge.
# 2. Manual: read the file -> expect the steps.
