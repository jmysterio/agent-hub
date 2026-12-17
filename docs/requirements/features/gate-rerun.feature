# From issue: #77
# Status: approved 2026-12-16
# Epic: Release gate
# Out of scope: changing the gate's concurrency setting (fix 2 in the issue, only if this one isn't enough); any other gate check
# Sensitive (DEVOPS.md list): yes, CI: the gate script's comment wording in devops/template/.github/scripts/release-gate.sh. Waits for the owner's okay.
# Branch: feature/gate-rerun off the open release branch (DEVOPS.md)
# Definition of done: see "Definition of done" in agents/solution-architect.md
# Proposed solution (fix 1 in the issue): after a new comment, like Hyma's report, the release manager re-runs the pull request's own gate run instead of starting a new run by hand, so the result lands on the PR's own check and nothing gets cancelled. Change job 7 in agents/release-manager.md and the gate's "not merged" comment line to say this.
# Okufre's call (a guess, not the owner's): re-running the PR's own run also works when that run was cancelled, because GitHub's "re-run failed jobs" covers cancelled jobs too. Jesse checks this on a test PR before changing the wording.

Feature: Re-run the gate on the pull request itself
  As the owner of Agent Hub
  I want the release gate's second look to land on the pull request's own check
  So that a pull request never shows a cancelled gate check when nothing is wrong

  Scenario: Second look after Hyma's report
    Given a feature pull request whose gate run has finished
    And Hyma's report is posted after it
    When the release manager asks the gate to look again
    Then the pull request's own Release gate check runs again
    And no Release gate check on the pull request shows as cancelled

  Scenario: Rulebook says how
    Given agents/release-manager.md job 7
    When I read how to start the gate after Hyma's report
    Then it says to re-run the pull request's own gate run, not to start a new run by hand

  Scenario: The gate's comment says how
    Given the gate stops a pull request with its "not merged" comment
    When I read that comment
    Then it says to re-run the pull request's own Release gate check after a new comment

# Test script
# 1. Second look after Hyma's report: manual: on a test PR, post a comment, re-run the PR's own gate run -> expect its check to run again and no cancelled gate check on the PR.
# 2. Rulebook says how: automated test "Rulebook says how" (a script finds the re-run wording in job 7).
# 3. The gate's comment says how: automated test "The gate's comment says how" (a script finds the new wording in release-gate.sh).
