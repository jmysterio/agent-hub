# Status: approved 2026-12-15
# Epic: Agile build process
# Visual: no (Agent Hub has no screens)
# Out of scope: writing Jesse's tests; phone checks (those stay mine)
# Sensitive (DEVOPS.md list): none (a new markdown rulebook)
# Branch: feature/qa-agent off the open release branch (DEVOPS.md)
# Definition of done: see "Definition of done" in agents/solution-architect.md
# Assumptions: Hyma's rulebook is agents/qa.md. Jesse (developer) opens the pull request; Hyma checks it there and never opens a pull
#   request it checks, so the author and the checker are never the same agent. The release gate's checks run after Hyma, then Justin merges.
#   Fresh context (my call, Dec 15): Jesse and Hyma use the same model, so they share blind spots. Hyma starts every check in a new
#   session with only the story file, its scenarios, the code diff and the results of the GitHub checks (run by GitHub, not reported by
#   Jesse). She never sees Jesse's session, reasoning or notes, and never takes the pull request description's claims as evidence.
#   Posting (issue #67): Hyma has no GitHub account, so the session that started her posts her report on the pull request word for word.
#   A docs-only story is tested by a script too (for example drawing each Mermaid diagram with mmdc); reading the file doesn't count.
#   Real tests (my yes, Dec 15): a scenario passes only from a run, Hyma's own run of its test or the GitHub check that runs it.
#   Reading the code never counts as a pass. A scenario with no test she can run is marked "not verified", never passed.
#   From superpowers (my ask, Dec 15, from verification-before-completion and test-driven-development): a pass needs a fresh run on
#   the pull request's newest commit, the whole output read, the whole test suite run, a fix story's test shown to catch the bug,
#   and tests that check the real code, not a stand-in.

Feature: QA agent
  As the product owner
  I want Hyma (QA) to check a build against its story before it reaches the release branch
  So that a broken feature comes back to Jesse (developer), not to me

  Scenario: Every scenario passes
    Given a pull request Jesse (developer) opened into the release branch
    When Hyma checks it
    Then each scenario in the story shows passed, with the test or GitHub check that ran it
    And that list is posted on the pull request word for word, starting "**Hyma (QA)**" and "QA result: pass", with the full SHA of the commit she checked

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

  Scenario: A pass comes from the newest commit
    Given Jesse (developer) pushed a new commit after Hyma ran the tests
    When Hyma gives her pass
    Then every run behind it is from this check, on the pull request's newest commit
    And a run from earlier, or from an older commit, doesn't count

  Scenario: Hyma reads the whole result
    Given Hyma has run a scenario's test
    When she reads the result
    Then she reads the full output and counts the failures and skipped tests, not just the last line
    And a skipped test marks its scenario "not verified", not passed

  Scenario: The whole test suite runs
    Given a pull request whose story's own tests pass
    When Hyma checks it
    Then she also runs the repo's whole test command
    And her comment names every failure, even one outside the story, and the work goes back to Jesse (developer)

  Scenario: A fix story's test is shown to catch the bug
    Given a fix story written from a bug issue
    When Hyma checks its test
    Then she runs it on the release branch without the fix and it fails, then on the pull request and it passes
    And a test that passes both ways marks its scenario "not verified"

  Scenario: A test that only checks a stand-in doesn't count
    Given a scenario whose test checks a stand-in (a "mock") instead of the real code, with no reason given in the pull request
    When Hyma checks it
    Then that scenario is marked "not verified" and goes back to Jesse (developer)

# Test script
# 4. Manual: on a test repo, break one CI check after the scenarios pass -> expect the work back with Jesse and no pass from Hyma.
# 4b. Manual: on a test visual PR, change a screen on purpose -> expect the red screenshot check sent to Marie, then Hyma's pass once it's green.
# 1-3. Manual: on a test repo, open a passing PR, a PR with one failing test, and one with a scenario that has no test
#      -> expect a pass-list comment naming the test behind each pass, then a hand-back naming the failure, then "not verified" and a hand-back.
# 2b. Manual: check the author of every PR Hyma passed -> expect Jesse, never Hyma.
# 2c. Manual: start a check and read what Hyma was given -> expect the story, scenarios, diff and check results only, in a new session.
# 2d. Manual: open a test PR whose description claims an untested scenario passed -> expect "not verified".
# 2e. Manual: open a test PR whose code looks right but whose test fails -> expect "failed" from the run.
# 3a. Manual: run Hyma's check, then push a new commit -> expect her to run again before any pass.
# 3b. Manual: skip one test on a test PR -> expect that scenario "not verified".
# 3c. Manual: break a test outside the story on a test PR -> expect it named in Hyma's comment and the work back with Jesse.
# 3d. Manual: on a test fix story, use a test that passes without the fix -> expect "not verified".
# 3e. Manual: on a test PR, make a scenario's test check only a mock -> expect "not verified".
