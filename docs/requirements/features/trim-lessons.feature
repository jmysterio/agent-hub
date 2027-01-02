# Status: draft
# Epic: none
# Priority: P3
# Size: Small
# Visual: no (Agent Hub has no screens)
# Security: no (it moves text between rule files; no rule changes)
# Out of scope: changing any rule; deleting a lesson's history; the lessons of other repos
# Sensitive (DEVOPS.md list): none (rulebook text only)
# Branch: feature/trim-lessons off the open release branch (DEVOPS.md)
# Files: agents/developer.md, agents/qa.md, agents/design.md, agents/project-manager.md, agents/release-manager.md, agents/solution-architect.md, agents/security.md, guides/agent-files.md, guides/project-manager/changelog.md, guides/solution-architect/changelog.md, guides/release-manager/changelog.md, guides/qa/changelog.md, guides/developer/changelog.md, scripts/lessons-board.py, docs/lessons-board.md, tests/trim-lessons.sh
# Merge after: lighter-reading, lesson-root-cause-link
# From: the Saturday agent review, 2027-01-02 (suggestion 4, the owner's pick)
# Why: every run reads each agent's whole rulebook. Seven rulebooks carry an empty lesson template in the middle of their list, and several old lessons are already written as rules or checks, so they're read twice.
# Definition of done: see "Definition of done" in agents/solution-architect.md

Feature: Trim the lessons every run reads
  As the owner of Agent Hub
  I want each rulebook's lessons to hold only what still teaches something
  So that every agent run reads less and uses less

  Scenario: The empty template lives in one place
    Given the empty "Short title" lesson template sits in seven rulebooks
    When the lessons are trimmed
    Then no rulebook has the empty template
    And guides/agent-files.md holds it once, and each rulebook's Lessons heading points there

  Scenario: A lesson that became a rule moves out
    Given a lesson whose change is already written as a rule or a check
    When the lessons are trimmed
    Then it moves to that agent's changelog under "Retired lessons", word for word
    And the rulebook keeps only lessons that aren't yet a rule

  Scenario: Repeats are still found
    Given a retired lesson in a changelog
    When an agent makes the same kind of miss again
    Then the lessons board and Dan's repeat flag still see the earlier one

# Test script
# 1. The empty template lives in one place: automated test "The empty template lives in one place"
# 2. A lesson that became a rule moves out: automated test "A lesson that became a rule moves out" (no lesson text lost: every removed lesson is found in a changelog)
# 3. Repeats are still found: automated test "Repeats are still found" (lessons-board.py reads the changelogs too)
