# Status: approved 2026-12-18 (the owner's voice yes: "Let's just mark them as approved so that Jesse builds them today.", and this story's idea on the 7:50 AM call)
# Epic: Fewer GitHub minutes
# Visual: no (visual_paths in .github/release-gate.json is empty)
# Labels: needs-approval, sensitive-change
# Out of scope: merging anything for the owner; alerts by text or chat (GitHub's emails only, like the usage alerts)
# Sensitive (DEVOPS.md list): yes, CI: the release gate script opens and closes the alert issues. Waits for the owner's okay.
# Branch: feature/fewer-github-minutes off the open release branch (the epic's branch)
# Files: devops/template/.github/scripts/release-gate.sh, devops/template/.github/scripts/test-release-gate.sh, agents/release-manager.md, agents/project-manager.md, AGILE-PROCESS.md, tests/merge-ready-alert.sh
# Merge after: draft-until-ready.feature (same epic)
# From: the owner's voice call, 2026-12-18, 7:50 AM: "maybe we add in an alert for me when a pull request has already run its checks once, so it gets merged into the release branch and we avoid running extra runs."
# Why: a pull request that passed everything but sits unmerged picks up new pushes and runs its checks again.
# Okufre's calls (guesses, not the owner's words): the alert uses the same route as the usage alerts: an issue opened by the github-actions bot, which GitHub emails to me. The release gate opens it when everything passed on the newest commit and the only thing left is a merge (Justin's, while the gate only reports) or my approval (needs-approval). One alert per pull request, never two; it closes itself when the pull request merges through the gate, and Justin closes it when he merges. Dan lists open ones in the brief.
# Definition of done: see "Definition of done" in agents/solution-architect.md

Feature: Tell me when a pull request is ready to merge
  As the owner of Agent Hub
  I want an email when a pull request has passed every check once and only needs merging
  So that it merges before new pushes run the checks again

  Scenario: An alert when only my approval is left
    Given a pull request into the release branch passed every gate check on its newest commit
    And it's labeled needs-approval
    When the release gate checks it
    Then it opens one issue titled "Ready to merge: <title> (#<number>)", so GitHub emails me
    And the issue says it waits for my approval, and how to give it

  Scenario: An alert when only Justin's merge is left
    Given a pull request passed every gate check and the gate only reports (dry_run)
    When the release gate checks it
    Then it opens the same kind of issue, saying Justin can merge it now

  Scenario: Never two alerts for one pull request
    Given that pull request's alert is already open
    When the gate checks it again
    Then it doesn't open another one

  Scenario: No alert while anything else is wrong
    Given a pull request with a red check or a missing review
    When the gate checks it
    Then it opens no ready-to-merge alert

  Scenario: The alert closes when it merges
    Given an open alert for a pull request
    When the gate merges it, or Justin does
    Then the alert is closed

# Test script
# 1-5: automated tests of those names in devops/template/.github/scripts/test-release-gate.sh (stand-in GitHub), and tests/merge-ready-alert.sh for Justin's and Dan's rules.
