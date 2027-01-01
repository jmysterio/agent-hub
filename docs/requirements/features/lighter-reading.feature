# Status: backlog
# Epic: lighter-agent-hub
# Priority: P1
# Size: Medium
# Visual: no (Agent Hub has no screens)
# Security: no (rulebook words only; no key, right or access changes)
# Test changes: a test that only looks for wording this story moves to a changelog or turns into a link reads the rule's new home instead; none is deleted or loosened.
# Out of scope: the review requirement itself (the gate still needs a review that names the newest commit); splitting agent files into job cards
# Sensitive (DEVOPS.md list): none
# Branch: feature/lighter-agent-hub off the open release branch (DEVOPS.md)
# Files: agents/solution-architect.md, agents/release-manager.md, agents/qa.md, agents/developer.md, agents/project-manager.md, AGILE-PROCESS.md, guides/solution-architect/changelog.md, guides/release-manager/changelog.md, guides/qa/changelog.md, guides/developer/changelog.md, devops/claude-global/commands/start-feature.md, docs/audits/
# From: the owner's handoff prompt, 2026-12-31, story 5 (docs/requirements/plans/lighter-agent-hub.md)
# Why: sessions read history and copied rules they don't need, and repeat whole code reviews.
# Before numbers, counted 2026-12-31 the audit's way (Hyma's jobs left out, since her check is off now). Nothing has run since #273 reached main at 18:42 UTC, so these are the last ones that used its CI and gate from the release branch:
#   feature, pull request #277 (a one-line change): 7 jobs, 12 rounded minutes, 457 seconds running (the release gate alone 6 minutes)
#   release, pull request #276: 7 jobs, 10 rounded minutes, 293 seconds running
# Claude's call (a guess, not the owner's): "after" is the first feature and release that run once this epic is on main.
# Definition of done: see "Definition of done" in agents/solution-architect.md

Feature: Cut what Claude has to read and repeat
  As the owner of Agent Hub
  I want the rulebooks to hold rules, and a second review to read only what changed
  So that each session uses less of my Claude plan

  Scenario: The changelogs move word for word
    Given the changelogs of the solution architect, release manager, QA and developer
    When they move to guides/<role>/changelog.md
    Then every entry is there, unchanged
    And each rulebook keeps a Changelog heading that links to it, and the rulebook check passes

  Scenario: A copied rule becomes a link
    Given a rule written in two places, starting with Dan's rulebook and AGILE-PROCESS.md
    When one copy becomes a link
    Then the pull request lists the rule removed and where it still lives
    And a rule with no other home stays

  Scenario: A repeat review covers only what changed
    Given a pull request that already has a code review comment
    When new commits are pushed and it's reviewed again
    Then the review covers what changed since the last reviewed commit
    And its comment names both commits

  Scenario: The before and after are written down
    Given one feature and one release have run after this epic reached main
    When I open docs/audits/
    Then a dated note compares them with the numbers above, counted the same way
    And it says what didn't get lighter and what couldn't be checked

# Test script
# 1. Automated test of that name: compare the old changelog lines with the new files.
# 2. Manual: the pull request's list of removed rules -> open each home and expect the rule there.
# 3. Automated for the line in the rulebooks. The review itself can't be tested automatically.
# 4. Manual, after the next release: the note in docs/audits/.
