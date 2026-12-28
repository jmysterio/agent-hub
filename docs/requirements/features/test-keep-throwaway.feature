# Status: draft
# Epic: none
# Priority: P4
# Size: Medium
# Visual: no
# Out of scope: undoing anything without a label (no blanket rule that undoes every test story, since some you'll want to keep); changing the test pull requests already open (111 to 116); other repos until you say Agent Hub is ready for them
# Sensitive (DEVOPS.md list): CI if Jesse teaches the release gate to check for the label; otherwise none (rulebook text and labels). Okufre marks it once the build plan is known.
# Branch: feature/test-keep-throwaway off the open release branch (DEVOPS.md)
# Files: agents/release-manager.md, agents/solution-architect.md, agents/developer.md, AGILE-PROCESS.md, .github/release-gate.json, tests/test-keep-throwaway.sh
# From: your voice call, 2026-12-17: "maybe we should have two different test labels, like keep test, throwaway test, or something like that", named test-keep and test-throwaway on the call, and "Let's keep it in the backlog."
# Why: a test story sometimes proves a rule and should be undone, and sometimes adds something you want to keep; one label each lets Justin tell them apart.
# Definition of done: see "Definition of done" in agents/solution-architect.md
# Okufre's calls (guesses, not the owner's): the story says which kind on a header line, "# Test kind: keep" or "# Test kind: throwaway", and its pull request carries the matching label. The old test-only label is retired: test pull requests still open keep it until they close, and Justin treats test-only as throwaway, which is what those tests were for.

Feature: Test stories say whether to keep or throw away their changes
  As the owner of Agent Hub
  I want each test story marked keep or throwaway
  So that Justin undoes the throwaway ones before the release reaches main, and the ones I want stay

  Scenario: A test story says which kind up front
    Given Okufre writes a test story
    When I read its header
    Then a "# Test kind:" line says keep or throwaway
    And the story's pull request carries the matching label, test-keep or test-throwaway

  Scenario: A test story with no kind isn't built
    Given a test story with no "# Test kind:" line
    When Jesse picks it up
    Then he doesn't build it
    And he files an issue asking Okufre which kind it is

  Scenario: Throwaway tests are undone before the release goes to main
    Given a pull request labeled test-throwaway merged into the release branch
    When Justin gets the release ready for main
    Then he undoes that pull request's changes on the release branch first, with a revert pull request
    And the release notes list it as a throwaway test that was undone

  Scenario: Keep tests ride along
    Given a pull request labeled test-keep merged into the release branch
    When Justin gets the release ready for main
    Then he leaves it in like any other feature
    And the release notes list it as a test that stays

  Scenario: The process says so
    Given AGILE-PROCESS.md
    When I read how test stories work
    Then it names the two labels and what Justin does with each

# Test script
# 1. A test story says which kind up front: automated test "A test story says which kind up front" (the story format in agents/solution-architect.md has the "# Test kind:" line and the two labels exist in the repo).
# 2. A test story with no kind isn't built: automated test "A test story with no kind isn't built" (the rule in agents/developer.md). Manual: a sample test story with no kind line -> Jesse files an issue instead of building.
# 3. Throwaway tests are undone before the release goes to main: automated test "Throwaway tests are undone" (the step in agents/release-manager.md). Manual: merge a small test-throwaway pull request on a test release branch -> expect Justin's revert pull request before the release pull request is marked ready.
# 4. Keep tests ride along: automated test "Keep tests ride along" (the same step leaves test-keep alone). Manual: a test-keep pull request -> still in the release, listed as staying.
# 5. The process says so: automated test "The process says so" (a script reads AGILE-PROCESS.md for both labels).
