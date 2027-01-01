# Status: backlog
# Epic: lighter-agent-hub
# Priority: P1
# Size: Medium
# Visual: no (Agent Hub has no screens)
# Security: no (it moves tests between files; no case, key, right or access changes)
# Test changes: devops/template/.github/scripts/test-release-gate.sh is split into two or more files; no case is dropped or loosened. tests/draft-release-prs.sh, merge-checks.sh, merge-ready-alert.sh, plan-to-stories.sh, every-test-runs.sh and lean-checks.sh read the new files.
# Labels: needs-approval, sensitive-change
# Out of scope: any change to release-gate.sh (if the split needs one, stop and tell me); speeding up other tests
# Sensitive (DEVOPS.md list): yes, CI: .github/workflows/ci.yml and devops/template/.github/. Waits for the owner's okay.
# Branch: feature/lighter-agent-hub off the open release branch (DEVOPS.md)
# Files: devops/template/.github/scripts/test-release-gate.sh, .github/workflows/ci.yml, .github/scripts/qa-check.sh, .github/scripts/tests-to-run.sh, tests/draft-release-prs.sh, tests/merge-checks.sh, tests/merge-ready-alert.sh, tests/plan-to-stories.sh, tests/every-test-runs.sh, tests/lean-checks.sh
# From: the owner's handoff prompt, 2026-12-31, story 4 (docs/requirements/plans/lighter-agent-hub.md)
# Why: it took 194 of the 216 seconds of the latest release's test job, and a test is stopped at 300.
# Claude's call (a guess, not the owner's): how many files is decided by timing them, not fixed here.
# Definition of done: see "Definition of done" in agents/solution-architect.md

Feature: Split the slowest test
  As the owner of Agent Hub
  I want the release gate's tests to run side by side
  So that a release's checks finish sooner

  Scenario: The same cases run before and after
    Given the case names the old file printed
    When the new files run
    Then together they print the same names, each one once

  Scenario: The tests that reuse the output still see every case
    Given CI or Hyma's run saved what the new files printed
    When the tests that read it run
    Then they pass without running the gate's tests again

  Scenario: The release test job is faster
    Given the release pull request with this change
    When CI runs every test
    Then the job takes less than 216 seconds

  Scenario: The release checks stay as strict
    Given the finished pull request
    When I read its changes
    Then security.yml, release-gate.sh, the sensitive list and Vera's gate are unchanged
    And a release into main still runs every test

# Test script
# 1. Automated: compare the sorted case names before and after; the pull request shows both counts.
# 2. Automated tests in tests/every-test-runs.sh and tests/lean-checks.sh.
# 3. Manual: the release pull request's "Scripts, hooks and JSON" job -> expect under 216 seconds.
# 4. Manual: the pull request shows the diff of those files (empty).
