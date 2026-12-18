# Status: approved 2026-12-18 (the owner's voice yes: "Let's just mark them as approved so that Jesse builds them today.")
# Epic: Fewer GitHub minutes
# Visual: no (visual_paths in .github/release-gate.json is empty)
# Out of scope: changing Hyma's pull request check and report (she still checks the finished pull request once, and the release gate still reads that report); Marie's design review
# Sensitive (DEVOPS.md list): none (docs and one shell test only)
# Branch: feature/fewer-github-minutes off the open release branch (the epic's branch)
# Files: agents/qa.md, agents/developer.md, AGILE-PROCESS.md, tests/hyma-local-checks.sh
# Merge after: none
# From: the owner's voice call, 2026-12-18, on Claude's idea "Hyma checks each story on Jesse's machine, so the paid GitHub run only happens once, at the end": "I like those ideas. Let's do those as well."
# Why: catching a broken story before the next one is built is free on the build machine and costs minutes on GitHub.
# Okufre's calls (guesses, not the owner's words): "Jesse's machine" means wherever his session runs (a cloud session or the owner's PC), never GitHub Actions; Hyma's local check still starts fresh, with only the story, its scenarios and that commit's diff; her local reports are pasted into the pull request when it's marked ready, so I can see them, but they never replace her pull request check.
# Definition of done: see "Definition of done" in agents/solution-architect.md

Feature: Hyma checks each story where it's built
  As the owner of Agent Hub
  I want Hyma to check each story's commit on the build machine before Jesse starts the next story
  So that problems are caught for free and GitHub's paid checks run once per pull request

  Scenario: Hyma checks each commit before the next story
    Given Jesse has committed one story on a branch with more stories to build
    When I read agents/qa.md
    Then it says Hyma checks that commit where Jesse's session runs, in a fresh session, by running its scenarios' tests
    And Jesse doesn't start the next story until she passes it

  Scenario: A local fail goes back to Jesse
    Given Hyma's local check fails a story
    When Jesse fixes it
    Then the fix goes on the same branch before the next story
    And it counts toward the retry cap like any fix

  Scenario: Her local reports are on the pull request
    Given every story on the branch passed her local check
    When the pull request is marked ready
    Then its description lists her local result for each story's commit

  Scenario: Her pull request check still counts
    Given AGILE-PROCESS.md and agents/qa.md
    When I read what Justin merges on
    Then it is still her "QA result: pass" on the pull request's newest commit
    And a local pass never counts for that

# Test script
# 1-4: automated tests of those names in tests/hyma-local-checks.sh (they find each rule in agents/qa.md, agents/developer.md and AGILE-PROCESS.md).
