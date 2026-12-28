# From issue: #69
# Status: approved 2026-12-16
# Epic: none
# Out of scope: deciding when Agent Hub counts as a stable build (the owner says when to move it down); any other change to the order; the GitHub Actions daily check's own repo order (bug #121)
# Sensitive (DEVOPS.md list): none (one line in priorities.md, the owner's own file, which the owner approves by merging)
# Branch: feature/agent-hub-first off the open release branch (DEVOPS.md)
# Definition of done: see "Definition of done" in agents/solution-architect.md
# Owner's decision (2026-12-16, voice): Agent Hub "should sit at the top of the list for now until we get it to be a stable build."
# Proposed solution: add Agent Hub as item 1 in priorities.md, with the note "until it's a stable build", move the other items down one place without changing their order, and update the "Updated:" date.
# Changed 2026-12-24 (docs/requirements/features/every-test-runs.feature): the owner's priorities.md of 2026-12-19 dropped the note "until it's a stable build", so the story no longer asks for it.
# Okufre's rewrite (owner, 2026-12-17, voice: "Let's have Okufre rewrite today"): the morning-post scenario now checks Dan's rules on this branch, because Hyma can't see a morning post until the change is on main. It failed her check twice as written.
# Okufre's call (a guess, not the owner's): nothing moves Agent Hub down on its own. It stays first until the owner says it's stable.

# Retired 2026-12-28 (my call): a one-time change, done 2026-12-17. Its test (tests/agent-hub-first.sh) was removed,
# because it failed any later change to the list. The scenarios below are history, not rules (ideas.md #8).

Feature: Agent Hub first in my priorities
  As the owner of Agent Hub
  I want Agent Hub at the top of priorities.md until it's a stable build
  So that Dan reports it first and Jesse builds its stories before other projects

  Scenario: Agent Hub is first
    Given priorities.md on the release branch
    When I read the list
    Then item 1 is Agent Hub

  Scenario: The rest keep their order
    Given the order before this change was XR Fieldbook, AI DevOps Release Intelligence, Kaizen, everything else
    When I read the list after this change
    Then those four follow Agent Hub in the same order, as items 2 to 5

  Scenario: The date shows the change
    Given priorities.md has an "Updated:" line
    When this change is made
    Then the "Updated:" line shows the day it was made

  Scenario: Dan's rules put Agent Hub first in the morning brief
    Given priorities.md and Dan's rulebook (agents/project-manager.md) on this branch
    When I read how Dan orders the one-line-per-project part of the morning post
    Then it follows the priorities.md order
    And Agent Hub is in Dan's project table, so it comes first

# Test script
# 1. Agent Hub is first: automated test "Agent Hub is first" (a script reads item 1 of priorities.md).
# 2. The rest keep their order: automated test "The rest keep their order".
# 3. The date shows the change: manual: read the "Updated:" line -> expect the day of the change.
# 4. Dan's rules put Agent Hub first in the morning brief: automated test "Dan's rules put Agent Hub first" (reads priorities.md and agents/project-manager.md on the branch).
#    Not part of this check: the real morning post after main is a look for the owner, and the GitHub Actions version's fixed repo order is bug #121.
