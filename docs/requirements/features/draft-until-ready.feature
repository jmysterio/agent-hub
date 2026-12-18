# Status: approved 2026-12-18 (the owner's voice yes: "Let's just mark them as approved so that Jesse builds them today.")
# Epic: Fewer GitHub minutes
# Visual: no (visual_paths in .github/release-gate.json is empty)
# Labels: needs-approval, sensitive-change
# Out of scope: Okufre's story-only pull requests and Justin's release pull requests (they open as now); other repos
# Sensitive (DEVOPS.md list): yes, CI: the board sync script counts a draft pull request as In progress. Waits for the owner's okay.
# Branch: feature/fewer-github-minutes off the open release branch (the epic's branch)
# Files: AGILE-PROCESS.md, agents/developer.md, agents/release-manager.md, agents/project-manager.md, devops/claude-global/commands/start-feature.md, .github/scripts/board-sync.py, .github/scripts/test-board-sync.py, tests/draft-until-ready.sh
# Merge after: none
# From: the owner's voice call, 2026-12-18: "a feature only gets a PR opened when we're done adding commits ... that should be something that you ask me ... Should Justin open the or should Jesse open the PR? And I'll say yes." Then, of the draft idea: "I like those ideas. Let's do those as well."
# Why: checks should run once, when the work is finished, and I decide when that is.
# Okufre's calls (guesses, not the owner's words): the two ideas fit together as one: Jesse opens the pull request as a draft after his first commit (free: checks skip drafts, see checks-only-when-they-count.feature), so I can watch it grow, and Claude asks me before it's marked ready, which is the moment the paid checks start. Jesse, not Justin, marks it ready, because the author is always Jesse. Draft pull requests are free in private repos too (GitHub, May 2025). The owner said this makes him "a little bit more" of a bottleneck and "we can test that out", so it's a trial: Dan reports how long these waits take at the agent review.
# Definition of done: see "Definition of done" in agents/solution-architect.md

Feature: Draft until I say it's ready
  As the owner of Agent Hub
  I want Jesse's pull request to stay a draft until I say yes
  So that the paid checks run once, when the work is finished

  Scenario: Jesse opens a draft after his first commit
    Given Jesse has pushed his first commit for a story or an epic
    When I read agents/developer.md
    Then it says he opens its pull request as a draft, with the stories linked
    And he never marks it ready himself without my yes

  Scenario: Claude asks me before it's marked ready
    Given Jesse has built every story on the branch and Hyma passed each one
    When the session that ran him reports
    Then it asks me "Jesse has built <name>. Should Jesse mark the PR ready for review?"
    And only my yes marks it ready
    And an unattended run (the noon check) puts the question in its report, so Dan reads it in the brief as waiting on me

  Scenario: Nothing merges while it's a draft
    Given a draft pull request
    When I read agents/release-manager.md
    Then it says Justin never merges a draft

  Scenario: A draft counts as In progress
    Given a story whose pull request is a draft
    When Dan's board sync works out its status
    Then it shows In progress, not Review ready
    And it shows Review ready once the pull request is marked ready

  Scenario: No answer from me
    Given the question has waited a day
    When Dan writes the brief
    Then the usual waiting-on-me rule applies: flagged again after one day, Backlog after three, never marked ready for me

# Test script
# 1. Jesse opens a draft after his first commit: automated test of that name in tests/draft-until-ready.sh (developer.md and start-feature.md).
# 2. Claude asks me before it's marked ready: automated test of that name in tests/draft-until-ready.sh (the question's words in developer.md and AGILE-PROCESS.md). Manual: the first epic built this way asks me before it's marked ready.
# 3. Nothing merges while it's a draft: automated test of that name in tests/draft-until-ready.sh.
# 4. A draft counts as In progress: automated test "draft PR counts as In progress" in .github/scripts/test-board-sync.py.
# 5. No answer from me: automated test of that name in tests/draft-until-ready.sh (AGILE-PROCESS.md section 10 names the draft question).
