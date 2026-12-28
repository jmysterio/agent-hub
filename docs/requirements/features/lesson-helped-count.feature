# Status: draft
# Epic: none
# Priority: P3
# Size: Small
# Visual: no
# Out of scope: a score or chart (the lessons board story can show the count later); dropping a lesson in the middle of the week; other repos until you say Agent Hub is ready for them
# Sensitive (DEVOPS.md list): none (rulebook text and a test script)
# Branch: feature/lesson-helped-count off the open release branch (DEVOPS.md)
# Files: agents/developer.md, agents/qa.md, agents/design.md, agents/project-manager.md, agents/release-manager.md, agents/solution-architect.md, guides/playbook.md, AGILE-PROCESS.md, tests/lesson-helped-count.sh
# Merge after: hyma-pass-check
# From: your voice call, 2026-12-17: "let's just write them all as backlog stories" (research idea 3, each lesson counts how often it helped)
# Why: the 10-lesson limit should keep the lessons that earn their place, not just the newest ones.
# Parked, 2026-12-28 (the owner's call): it relies on an agent running every day or week, and nothing scheduled runs the daily one. Look again after lesson-root-cause-link.
# Definition of done: see "Definition of done" in agents/solution-architect.md
# Okufre's calls (guesses, not the owner's): a lesson "helped" when an agent changed what it did because of it, and says so on the pull request or issue. A lesson gets four weeks before it can be dropped for never helping, since the voice assistant noted on the call that a count is useless with only a week of lessons. You can change that number when it's built.

Feature: Each lesson counts how often it helped
  As the owner of Agent Hub
  I want each lesson to show how many times it changed what an agent did
  So that the Saturday review keeps the useful lessons and drops the ones that never help

  Scenario: A lesson carries a count
    Given the Lessons section of a rulebook
    When an agent writes a new lesson
    Then the lesson has a "Helped:" line that starts at 0

  Scenario: A lesson that helps gets counted
    Given an agent changes what it does because of a lesson
    When it finishes that step
    Then it adds 1 to that lesson's count
    And it names the lesson on the pull request or issue where it helped

  Scenario: The Saturday review drops lessons that never helped
    Given a lesson older than the waiting time with a count of 0
    When the Saturday agent review prunes the lessons
    Then it suggests dropping that lesson
    And the review notes say which lessons were dropped and why

  Scenario: New lessons get time to prove themselves
    Given a lesson younger than the waiting time
    When the Saturday agent review prunes the lessons
    Then it isn't dropped for a count of 0

# Test script
# 1. A lesson carries a count: automated test "A lesson carries a count" (the lesson template in each rulebook and the playbook has the "Helped:" line).
# 2. A lesson that helps gets counted: automated test "A lesson that helps gets counted" (the rule in the playbook). Manual: on a test pull request, an agent cites a lesson -> its count goes up and the pull request names it.
# 3. The Saturday review drops lessons that never helped: automated test "The Saturday review drops lessons that never helped" (AGILE-PROCESS.md section 11 and agents/project-manager.md say so).
# 4. New lessons get time to prove themselves: automated test "New lessons get time to prove themselves" (the same rule names the waiting time).
