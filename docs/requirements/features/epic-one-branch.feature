# Status: approved 2026-12-18 (the owner's voice yes: "Let's just mark them as approved so that Jesse builds them today.")
# Epic: Fewer GitHub minutes
# Visual: no (visual_paths in .github/release-gate.json is empty)
# Labels: needs-approval, sensitive-change
# Out of scope: features of one to three stories (each story keeps its own branch); changing the three-stories-per-file limit; other repos (Agent Hub changes reach them only when the owner asks)
# Sensitive (DEVOPS.md list): yes, CI: the board sync script (.github/scripts/board-sync.py) learns to find an epic story's status from its epic branch. Waits for the owner's okay.
# Branch: feature/fewer-github-minutes off the open release branch (the epic's one branch; DEVOPS.md)
# Files: AGILE-PROCESS.md, agents/developer.md, agents/solution-architect.md, agents/project-manager.md, .github/scripts/board-sync.py, .github/scripts/project-check.sh, .github/scripts/test-board-sync.py, tests/epic-one-branch.sh
# Merge after: none
# From: the owner's voice call, 2026-12-18: "an epic can be built all on one feature branch, and the individual user stories could just be individual commits. Then once Jesse has finished ... the user stories for an epic. That's when Jesse can open the PR."
# Why: each story's own branch and pull request starts its own round of paid GitHub checks; one branch per epic means one round per epic.
# Okufre's calls (guesses, not the owner's words): the epic's branch is feature/<epic's short name>, and every story in it says so on its # Branch: line; each story is one commit whose message starts with the story's file name; on the board, every story of an epic shares the epic branch's status.
# Definition of done: see "Definition of done" in agents/solution-architect.md

Feature: One branch per epic, one commit per story
  As the owner of Agent Hub
  I want every story in an epic built on one feature branch, one commit per story
  So that an epic starts one round of GitHub checks instead of one per story

  Scenario: Okufre names the epic's branch on every story
    Given Okufre writes an epic of four or more stories
    When I read agents/solution-architect.md
    Then it says every story in the epic gets the same "# Branch: feature/<epic's short name>" line
    And a story with "# Epic: none" keeps its own feature/<story-name> branch

  Scenario: Jesse builds an epic on one branch
    Given an epic's stories are Ready to build
    When I read agents/developer.md
    Then it says he builds every story of the epic on the epic's branch, in build order
    And each story is one commit whose message starts with the story's file name
    And the pull request is for the whole epic, not for each story

  Scenario: The process says it once
    Given AGILE-PROCESS.md
    When I read its words for "Feature branch" and its building steps
    Then they say an epic has one branch with one commit per story
    And a story with "# Epic: none" still has its own branch

  Scenario: The board finds an epic story's status
    Given a story whose "# Branch:" line names its epic's branch
    When Dan's board sync works out its status
    Then it reads that branch, not feature/<story-name>
    And the story shows In progress while the epic's branch has build work and no ready pull request

  Scenario: Dan's status rule knows epics
    Given agents/project-manager.md
    When I read its Story status section
    Then it says an epic's stories take their status from the epic's branch and pull request

# Test script
# 1. Okufre names the epic's branch on every story: automated test "Okufre names the epic's branch on every story" in tests/epic-one-branch.sh.
# 2. Jesse builds an epic on one branch: automated test of that name in tests/epic-one-branch.sh.
# 3. The process says it once: automated test of that name in tests/epic-one-branch.sh.
# 4. The board finds an epic story's status: automated test "epic story reads its epic branch" in .github/scripts/test-board-sync.py (a stand-in GitHub).
# 5. Dan's status rule knows epics: automated test of that name in tests/epic-one-branch.sh.
