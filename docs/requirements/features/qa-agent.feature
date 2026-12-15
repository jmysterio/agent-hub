# Status: draft
# Epic: Agile build process
# Visual: no (Agent Hub has no screens)
# Out of scope: writing Jesse's tests; phone checks (those stay mine)
# Sensitive (DEVOPS.md list): none (a new markdown rulebook)
# Branch: feature/qa-agent off the open release branch (DEVOPS.md)
# Definition of done: see "Definition of done" in agents/solution-architect.md
# Assumptions: Hyma's rulebook is agents/qa.md. Jesse (developer) opens the pull request; Hyma checks it there and never opens a pull
#   request it checks, so the author and the checker are never the same agent. The release gate and Jordan's checks run after Hyma.
#   Fresh context (my call, Dec 15): Jesse and Hyma use the same model, so they share blind spots. Hyma starts every check in a new
#   session with only the story file, its scenarios, the code diff and the results of the GitHub checks (run by GitHub, not reported by
#   Jesse). She never sees Jesse's session, reasoning or notes, and never takes the pull request description's claims as evidence.

Feature: QA agent
  As the product owner
  I want Hyma (QA) to check a build against its story before it reaches the release branch
  So that a broken feature comes back to Jesse (developer), not to me

  Scenario: Every scenario passes
    Given a pull request Jesse (developer) opened into the release branch
    When Hyma checks it
    Then each scenario in the story shows passed, with its test name or manual steps
    And Hyma posts that list as a comment on the pull request

  Scenario: Hyma checks in a fresh context
    Given a pull request Jesse (developer) opened
    When Hyma starts her check
    Then she starts in a new session, not Jesse's
    And she is given only the story file, its scenarios, the code diff and the GitHub check results
    And she never sees Jesse's session, reasoning or notes

  Scenario: The pull request description is not evidence
    Given a pull request whose description says a scenario passed
    When Hyma checks that scenario
    Then she marks it passed only from its test result or her own run of its manual steps, never from the description

  Scenario: Hyma never opens the pull request she checks
    Given any pull request Hyma checks
    When I look at who opened it
    Then it was opened by Jesse, never by Hyma

  Scenario: GitHub checks are part of Hyma's checks
    Given a pull request Jesse opened where every scenario passed
    When the repo's automated GitHub checks finish on it
    Then Hyma marks the story passed only if every check is green
    And a red check sends the work back to Jesse (developer), as a failed scenario does

  Scenario: A check fails
    Given a pull request where one scenario's test fails
    When Hyma checks it
    Then the work goes back to Jesse (developer) with the failing scenario named, in a comment on the pull request
    And Hyma's pass is not given, so nothing merges

  Scenario: A scenario has no test
    Given a story scenario with no test of its name and no manual steps
    When Hyma checks it
    Then that scenario is listed as untested and the work goes back to Jesse (developer)

# Test script
# 4. Manual: on a test repo, break one CI check after the scenarios pass -> expect the work back with Jesse and no pass from Hyma.
# 1-3. Manual: on a test repo, open a passing PR, a PR with one failing test, and one with a scenario that has no test
#      -> expect a pass-list comment, then a hand-back naming the failure, then a hand-back naming the untested scenario.
# 2b. Manual: check the author of every PR Hyma passed -> expect Jesse, never Hyma.
# 2c. Manual: start a check and read what Hyma was given -> expect the story, scenarios, diff and check results only, in a new session.
# 2d. Manual: open a test PR whose description claims an untested scenario passed -> expect Hyma to list it as untested.
