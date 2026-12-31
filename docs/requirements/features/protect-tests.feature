# Status: approved 2026-12-28
# Epic: none
# Priority: P2
# Size: Medium
# Visual: no
# Labels: needs-approval, sensitive-change
# Out of scope: catching every weakened test (a changed number inside a test can still slip by; that's what Hyma's closer look is for); deeper test tools that cost money or need installs; other repos until you say Agent Hub is ready for them
# Sensitive (DEVOPS.md list): CI. It changes the release gate (devops/template/.github/scripts/release-gate.sh), so its build pull request waits for your approval.
# Branch: feature/protect-tests off the open release branch (DEVOPS.md)
# Files: devops/template/.github/scripts/release-gate.sh, devops/template/.github/scripts/test-release-gate.sh, agents/qa.md, agents/solution-architect.md, AGILE-PROCESS.md
# Merge after: github-auto-merge, hyma-scenario-match
# From: your voice call, 2026-12-17, approving idea 6 in this form: block a deleted or skipped test, flag any other test change for Hyma, and let it through when the story says so up front
# Why: when a check keeps failing, the lazy fix is to loosen the test until it passes; this stops that.
# Owner's call, 2026-12-28: "yes to all your 5 questions." It moves from the backlog to ready.
# With hyma-on-release built, Hyma no longer runs on a feature pull request. She reads the gate's list of changed tests in her local check of the story and in her check of the release.
# Jesse's calls: a revert you asked for (gate-exceptions.feature) may take the feature's tests out with it. A test marked "only" counts as a skip: it skips all the others.
# Owner's call, 2026-12-31, after Vera failed the build four times: "Block every moved or renamed test". A moved or renamed test counts as deleted, so it waits for its "# Test changes:" line. The gate doesn't guess whether a test still runs in its new place.
# Definition of done: see "Definition of done" in agents/solution-architect.md
# Okufre's calls (guesses, not the owner's): a test is a file under tests/ or a file whose name has "test" or "spec" in it. A skip is a skip mark the project's test tools use, like ".skip", "xit", "test.todo" or "@pytest.mark.skip"; Jesse lists the marks he looks for in the gate's settings so you can see them. A story allows test changes on a new header line, "# Test changes:", naming each test and why.

Feature: Tests can't be quietly loosened
  As the owner of Agent Hub
  I want a deleted or skipped test to block the merge, and any other change to a test to get a closer look
  So that a fix can't pass by weakening the test that caught the problem

  Scenario: A deleted test blocks the merge
    Given a feature pull request deletes a test that is on the release branch
    When the release gate checks it
    Then the gate fails
    And its comment names the deleted test
    And a moved or renamed test blocks the merge the same way
    And Justin doesn't merge it

  Scenario: A skipped test blocks the merge
    Given a feature pull request adds a skip mark to a test
    When the release gate checks it
    Then the gate fails
    And its comment names the skipped test

  Scenario: Other test changes go to Hyma
    Given a feature pull request changes an existing test without deleting or skipping it
    When the release gate checks it
    Then that change doesn't stop the gate
    And its comment lists each changed test for Hyma to look at closer
    And Hyma's report says for each one whether it still checks what the story's scenario says

  Scenario: The story allows a test change
    Given the story's "# Test changes:" line names a test and why
    When the pull request deletes, skips or changes that test
    Then the gate lets it through
    And its comment quotes the story's line
    And a test the line doesn't name still blocks the merge

  Scenario: New tests are fine
    Given a feature pull request only adds tests
    When the release gate checks it
    Then nothing about the tests is flagged

# Test script
# 1. A deleted test blocks the merge: automated test "A deleted test blocks the merge" in test-release-gate.sh (a fake pull request that deletes a test -> the gate fails and names it).
# 2. A skipped test blocks the merge: automated test "A skipped test blocks the merge" (a fake pull request that adds a skip mark -> the gate fails and names it).
# 3. Other test changes go to Hyma: automated test "Other test changes go to Hyma" (a fake pull request that edits a test -> the gate passes and lists it). Manual: on a test pull request, check Hyma's report -> one line per changed test.
# 4. The story allows a test change: automated test "The story allows a test change" (a story naming the test lets it through; an unnamed one still fails).
# 5. New tests are fine: automated test "New tests are fine" (a fake pull request that only adds a test -> nothing flagged).
