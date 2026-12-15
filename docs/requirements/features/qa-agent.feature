# Status: draft
# Epic: Agile build process
# Visual: no (Agent Hub has no screens)
# Out of scope: writing Jesse's tests; phone checks (those stay mine)
# Sensitive (DEVOPS.md list): none (a new markdown rulebook)
# Branch: feature/qa-agent off the open release branch (DEVOPS.md)
# Definition of done: see "Definition of done" in agents/solution-architect.md
# Assumptions: Hyma's rulebook is agents/qa.md. Jesse (developer) opens the pull request; Hyma checks it there and never opens a pull
#   request it checks, so the author and the checker are never the same agent. The release gate's checks run after Hyma, then GitHub auto-merges.
#   Fresh context (my call, Dec 15): Jesse and Hyma use the same model, so they share blind spots. Hyma starts every check in a new
#   session with only the story file, its scenarios, the code diff and the results of the GitHub checks (run by GitHub, not reported by
#   Jesse). She never sees Jesse's session, reasoning or notes, and never takes the pull request description's claims as evidence.
#   Real tests (my yes, Dec 15): a scenario passes only from a run, Hyma's own run of its test or the GitHub check that runs it.
#   Reading the code never counts as a pass. A scenario with no test she can run is marked "not verified", never passed.

Feature: QA agent
  As the product owner
  I want Hyma (QA) to check a build against its story before it reaches the release branch
  So that a broken feature comes back to Jesse (developer), not to me

  Scenario: Every scenario passes
    Given a pull request Jesse (developer) opened into the release branch
    When Hyma checks it
    Then each scenario in the story shows passed, with the test or GitHub check that ran it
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
    Then she marks it passed only from a test she ran or a GitHub check that ran it, never from the description

  Scenario: Reading the code is never a pass
    Given a scenario whose code looks right but whose test fails when Hyma runs it
    When Hyma checks it
    Then it is marked failed, from the run, and the work goes back to Jesse (developer)

  Scenario: Hyma never opens the pull request she checks
    Given any pull request Hyma checks
    When I look at who opened it
    Then it was opened by Jesse, never by Hyma

  Scenario: GitHub checks are part of Hyma's checks
    Given a pull request Jesse opened where every scenario passed
    When the repo's automated GitHub checks finish on it
    Then Hyma marks the story passed only if every check is green
    And a red check sends the work back to Jesse (developer), as a failed scenario does

  Scenario: Hyma confirms the screenshot check passes
    Given a visual pull request with a screenshot check
    When Hyma checks it
    Then she gives her pass only if the screenshot check is green
    And a red screenshot check on a screen the story is meant to change goes to Marie (design) to update the saved screenshot
    And any other red screenshot check goes back to Jesse (developer) as a failure
    And Hyma never makes or updates saved screenshots herself

  Scenario: A check fails
    Given a pull request where one scenario's test fails
    When Hyma checks it
    Then the work goes back to Jesse (developer) with the failing scenario named, in a comment on the pull request
    And Hyma's pass is not given, so nothing merges

  Scenario: A scenario has no test
    Given a story scenario with no test Hyma can run
    When Hyma checks it
    Then she says so and marks that scenario "not verified", not passed, even if the code looks right
    And the work goes back to Jesse (developer) to add a test

# Test script
# 4. Manual: on a test repo, break one CI check after the scenarios pass -> expect the work back with Jesse and no pass from Hyma.
# 4b. Manual: on a test visual PR, change a screen on purpose -> expect the red screenshot check sent to Marie, then Hyma's pass once it's green.
# 1-3. Manual: on a test repo, open a passing PR, a PR with one failing test, and one with a scenario that has no test
#      -> expect a pass-list comment naming the test behind each pass, then a hand-back naming the failure, then "not verified" and a hand-back.
# 2b. Manual: check the author of every PR Hyma passed -> expect Jesse, never Hyma.
# 2c. Manual: start a check and read what Hyma was given -> expect the story, scenarios, diff and check results only, in a new session.
# 2d. Manual: open a test PR whose description claims an untested scenario passed -> expect "not verified".
# 2e. Manual: open a test PR whose code looks right but whose test fails -> expect "failed" from the run.
