# Status: approved 2026-12-17
# Epic: Agile build process
# Visual: no (visual_paths in .github/release-gate.json is empty)
# Labels: needs-approval, sensitive-change
# Out of scope: changing the release gate script (it already reads Hyma's comment, and a commit status isn't a check run, so the gate's required_checks list can't see it); making "Hyma (QA)" a required check in GitHub's branch protection (a paid feature on private repos); Marie's design review as a check; changing Justin's job 7 (he still merges on Hyma's comment); edited reports (each new check posts a new report); other repos (Agent Hub isn't rolled out until the owner says it's finalized)
# Sensitive (DEVOPS.md list): yes, CI: a new workflow in .github/workflows/ and a line in .github/workflows/ci.yml. Waits for the owner's okay.
# Branch: feature/hyma-pass-check off the open release branch (DEVOPS.md)
# Files: .github/workflows/qa-status.yml (new), .github/workflows/qa-result.yml (new), .github/scripts/test-qa-status.sh (new), .github/workflows/ci.yml, agents/qa.md, AGILE-PROCESS.md
# Merge after: none
# From: the owner's voice call, 2026-12-17: PRs 126 and 135 were merged a few minutes before Hyma finished re-checking their newest commits, because nothing on the PR page showed she was still working. Owner's yes: "Yeah, definitely, because otherwise I'm gonna forget." Then: "let's just write that up for today."
# Why: so a pull request stays yellow on GitHub until Hyma has passed its newest commit, and I can't merge it too early by mistake.
# Okufre's call (a guess, not the owner's): the yellow light comes from a small free workflow on every push; the green or red light is set by the same session that posts Hyma's report, from the owner's account, right after it posts. A workflow that reads her comment would only run from main's copy (GitHub runs comment-triggered workflows from the default branch), so it wouldn't work until this release reaches main. If she's never posted, the light just stays yellow, which is the safe way to fail.
# Changed in the build (2026-12-17, after Hyma's first check): cloud sessions can't set commit statuses (GitHub's proxy refuses it), so the green or red light comes from the workflow that reads her report (.github/workflows/qa-result.yml, new). It works once this release reaches main. The Files line now lists qa-result.yml and AGILE-PROCESS.md.
# Definition of done: see "Definition of done" in agents/solution-architect.md

Feature: Hyma's pass shows as a GitHub check
  As the owner of Agent Hub
  I want Hyma's QA pass to show on the pull request as its own check, yellow until she's done
  So that I can tell at a glance whether she has finished, and never merge before she has

  Scenario: A new pull request starts yellow
    Given Jesse opens a feature pull request into the open release branch
    When GitHub runs the pull request's checks
    Then the pull request shows a "Hyma (QA)" check as pending on its newest commit
    And the check's text says it's waiting for Hyma

  Scenario: Hyma's pass turns it green
    Given a pull request whose "Hyma (QA)" check is pending
    When Hyma's report with "QA result: pass" for the newest commit is posted on it
    Then the "Hyma (QA)" check on that commit turns green

  Scenario: Hyma's fail turns it red
    Given a pull request whose "Hyma (QA)" check is pending
    When Hyma's report with "QA result: fail" for the newest commit is posted on it
    Then the "Hyma (QA)" check on that commit turns red
    And its text says the work goes back to Jesse

  Scenario: A new push turns it yellow again
    Given a pull request whose "Hyma (QA)" check is green
    When a new commit is pushed to it
    Then the "Hyma (QA)" check on the newest commit is pending
    And her earlier pass shows only on the older commit

  Scenario: A report for an older commit doesn't clear the newest one
    Given Hyma's report names a commit that isn't the pull request's newest
    When the report is posted
    Then the "Hyma (QA)" check on the newest commit stays pending

  Scenario: Hyma doesn't wait on her own check
    Given agents/qa.md
    When I read which GitHub checks must be green before her pass
    Then it says her own "Hyma (QA)" check is left out, like the release gate
    And her report section says the session that posts her report then sets the "Hyma (QA)" check on the commit she checked

  Scenario: It stays free
    Given .github/workflows/qa-status.yml
    When I read what it uses
    Then it uses only GitHub's built-in token, with no paid feature, no secret and no auto-merge

# Test script
# 1. A new pull request starts yellow: manual: open a test PR into the release branch -> expect a yellow "Hyma (QA)" check saying it's waiting for Hyma.
# 2. Hyma's pass turns it green: automated (qa-result.yml's real step with a stand-in gh, in .github/scripts/test-qa-status.sh); manual once on main: post a report with "QA result: pass" -> expect the check green on that commit.
# 3. Hyma's fail turns it red: automated the same way; manual once on main: same with "QA result: fail" -> expect the check red, text saying it goes back to Jesse.
# 4. A new push turns it yellow again: manual: push a commit to the test PR -> expect the newest commit's check yellow.
# 5. A report for an older commit doesn't clear the newest one: automated the same way; manual once on main: post a pass naming the older commit -> expect the newest still yellow.
# 6. Hyma doesn't wait on her own check: automated test "Hyma doesn't wait on her own check" in .github/scripts/test-qa-status.sh (finds both lines in agents/qa.md).
# 7. It stays free: automated test "It stays free" in .github/scripts/test-qa-status.sh (the workflow names no secret other than GITHUB_TOKEN and asks only for statuses: write).
# The test PR is labeled test-only and closed without merging afterwards.
