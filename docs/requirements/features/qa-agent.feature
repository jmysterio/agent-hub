# Status: draft
# Epic: Agile build process
# Visual: no (Agent Hub has no screens)
# Out of scope: writing Jesse's tests; phone checks (those stay mine)
# Sensitive (DEVOPS.md list): none (a new markdown rulebook)
# Branch: feature/qa-agent off the open release branch (DEVOPS.md)
# Definition of done: see "Definition of done" in agents/solution-architect.md
# Assumptions: Hyma's rulebook is agents/qa.md. Hyma runs before the pull request opens; the release gate still runs after.

Feature: QA agent
  As the product owner
  I want Hyma (QA) to check a build against its story before it reaches the release branch
  So that a broken feature comes back to Jesse (developer), not to me

  Scenario: Every scenario passes
    Given a feature branch Jesse (developer) handed over
    When Hyma checks it
    Then each scenario in the story shows passed, with its test name or manual steps
    And Hyma opens the pull request into the release branch with that list

  Scenario: Jordan merges once Hyma's checks pass
    Given a pull request into the release branch where Hyma's checks and the release gate passed
    When Jordan (release manager) sees it
    Then Jordan merges it into the release branch with a merge commit, without waiting for me
    And a visual or sensitive change still waits for me, and nothing reaches main without my review

  Scenario: A check fails
    Given a feature branch where one scenario's test fails
    When Hyma checks it
    Then the branch goes back to Jesse (developer) with the failing scenario named
    And no pull request opens

  Scenario: A scenario has no test
    Given a story scenario with no test of its name and no manual steps
    When Hyma checks it
    Then that scenario is listed as untested and the branch goes back to Jesse (developer)

# Test script
# 4. Manual: on a test repo, pass a non-visual PR through Hyma and the gate -> expect Jordan's merge commit on the release branch, main untouched.
# 1-3. Manual: on a test repo, hand Hyma a passing branch, a branch with one failing test, and one with a scenario that has no test
#      -> expect a PR with the pass list, then a hand-back naming the failure, then a hand-back naming the untested scenario.
