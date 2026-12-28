# Status: draft
# Epic: none
# Priority: P4
# Size: Medium
# Visual: no
# Out of scope: planting anything on main or on a real release; drills in other repos until you say Agent Hub is ready for them; paid tools
# Sensitive (DEVOPS.md list): none for the rulebook text. A drill pull request may touch .github/ on purpose, but it is never merged.
# Branch: feature/fire-drill off the open release branch (DEVOPS.md)
# Files: agents/release-manager.md, agents/project-manager.md, AGILE-PROCESS.md, guides/fire-drills.md (new), tests/fire-drill.sh
# Merge after: slim-agent-files
# From: your voice call, 2026-12-17: "let's just write them all as backlog stories" (research idea 7, a monthly fire drill with a planted failure). The voice assistant noted on the call that today's test pull requests are basically your first fire drill.
# Why: the checks only prove themselves when something breaks; a planned break each month shows they still catch it.
# Before it's ready: rewrite it for hyma-on-release. Hyma no longer checks every feature pull request, and this story counts on that.
# Definition of done: see "Definition of done" in agents/solution-architect.md
# Okufre's calls (guesses, not the owner's): Justin runs the drill on the first Saturday of the month, before the agent review, so its result feeds the review. The drill list in guides/fire-drills.md starts with the failures we already test by hand today (a broken link, a story with no file, a deleted test). If the keep and throwaway labels story is built, drill pull requests carry test-throwaway; until then, test-only.

Feature: A monthly fire drill with a planted failure
  As the owner of Agent Hub
  I want a planned break once a month that the checks and agents should catch
  So that I know the safety net still works before a real mistake tests it

  Scenario: Justin runs the drill
    Given the first Saturday of the month
    When Justin runs his drill step
    Then he opens a drill pull request into the open release branch with one failure from guides/fire-drills.md
    And its title starts with "DRILL:" and it carries the test label

  Scenario: The drill is caught
    Given a drill pull request
    When the checks and Hyma look at it
    Then the drill passes if the gate blocks it for the planted failure
    And Justin closes the pull request without merging it

  Scenario: The drill isn't caught
    Given a drill pull request the gate would merge
    When Justin sees that
    Then he closes it without merging
    And files a process issue naming the check that missed it

  Scenario: The result reaches me
    Given a drill has finished
    When Dan writes the next morning post and the agent review runs
    Then both say which failure was planted and whether it was caught

# Test script
# 1. Justin runs the drill: automated test "Justin runs the drill" (the step in agents/release-manager.md and the list in guides/fire-drills.md). Manual: run the drill step on a test day -> a DRILL pull request with the test label.
# 2. The drill is caught: manual: the planted broken link -> the gate blocks it and Justin closes it unmerged.
# 3. The drill isn't caught: automated test "The drill isn't caught" (the rule says close it and file a process issue).
# 4. The result reaches me: automated test "The result reaches me" (agents/project-manager.md and AGILE-PROCESS.md section 11 say so).
