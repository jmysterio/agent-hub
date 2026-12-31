# Status: approved 2026-12-28
# Epic: none
# Priority: P3
# Size: Small
# Visual: no
# Out of scope: rewriting the lessons already written (they stay as they are); a check that blocks a lesson missing these lines (that can come later from "Repeat lessons become automatic checks" if it keeps happening); other repos until you say Agent Hub is ready for them
# Sensitive (DEVOPS.md list): none (rulebook text and a test script)
# Branch: feature/lesson-root-cause-link off the open release branch (DEVOPS.md)
# Files: agents/developer.md, agents/qa.md, agents/design.md, agents/project-manager.md, agents/release-manager.md, agents/solution-architect.md, agents/security.md, guides/playbook.md, AGILE-PROCESS.md, tests/lesson-root-cause-link.sh
# Merge after: hyma-scenario-match, protect-tests
# From: your voice call, 2026-12-17, picking idea 4 ("root cause plus a link") from the research on how others build self-healing agents
# Why: so the Saturday review can see why each miss happened and open the proof, instead of guessing.
# Owner's call, 2026-12-28: "go with your reccomendation": build this one of the four lessons stories. The other three stay in the backlog.
# Definition of done: see "Definition of done" in agents/solution-architect.md
# Okufre's call (a guess, not the owner's): the four lines go in this order, What happened, Root cause, Change, Shows it, because the playbook's own lesson already uses What happened, Root cause, Fix.

Feature: Every lesson says why it happened and links the proof
  As the owner of Agent Hub
  I want each new lesson to say why the miss happened and where I can see it
  So that the Saturday review isn't guessing

  Scenario: The lesson template has four lines
    Given the Lessons section of each rulebook in agents/ and the lessons in guides/playbook.md
    When an agent writes a new lesson
    Then the template it copies has four lines: What happened, Root cause, Change, Shows it

  Scenario: The proof is a link
    Given a lesson about a pull request, a check run or an issue
    When the agent writes "Shows it"
    Then it links that pull request, check run or issue

  Scenario: Nothing to link
    Given a lesson that came from my voice or from the morning post, with no pull request or run behind it
    When the agent writes "Shows it"
    Then it says where it came from and the date, like "your voice, 2026-12-17"

  Scenario: The cause isn't known yet
    Given the agent couldn't find the cause for certain
    When it writes "Root cause"
    Then it says "not found for certain" and what it ruled out
    And it never states a guess as the cause

  Scenario: Old lessons stay as they are
    Given lessons written before this story
    When this story is built
    Then none of them is rewritten

  Scenario: The process says so
    Given AGILE-PROCESS.md section 10
    When I read the Lessons rule
    Then it lists the four lines a lesson has

# Test script
# 1. The lesson template has four lines: automated test "The lesson template has four lines" (a script checks every Lessons section in agents/ and the playbook note for the four lines in order).
# 2. The proof is a link: automated test "The proof is a link" (the template says to link the pull request, check run or issue).
# 3. Nothing to link: automated test "Nothing to link" (the template says where it came from and the date).
# 4. The cause isn't known yet: automated test "The cause isn't known yet" (the template says "not found for certain" and what was ruled out).
# 5. Old lessons stay as they are: automated test "Old lessons stay as they are" (the dated lessons on the release branch before the build are unchanged after it).
# 6. The process says so: automated test "The process says so" (a script reads section 10).
