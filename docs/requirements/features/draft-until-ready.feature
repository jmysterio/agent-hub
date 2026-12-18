# Status: approved 2026-12-18 (the owner's voice yes: "Let's just mark them as approved so that Jesse builds them today.")
# Epic: Fewer GitHub minutes
# Visual: no (visual_paths in .github/release-gate.json is empty)
# Labels: needs-approval, sensitive-change
# Out of scope: Okufre's story-only pull requests (they open as now); release pull requests into main (draft-release-prs.feature)
# Sensitive (DEVOPS.md list): yes, CI: the board sync script and the daily check count a draft pull request as In progress. Waits for the owner's okay.
# Branch: feature/fewer-github-minutes off the open release branch (the epic's branch)
# Files: AGILE-PROCESS.md, agents/developer.md, agents/release-manager.md, agents/project-manager.md, devops/claude-global/commands/start-feature.md, .github/scripts/board-sync.py, .github/scripts/project-check.sh, .github/scripts/test-board-sync.py, tests/draft-until-ready.sh
# Merge after: none
# From: the owner's voice calls, 2026-12-18. First: "a feature only gets a PR opened when we're done adding commits". Then, changed at 7:50 AM: "let's have him open the draft, and then that way I can review it as it's happening. And then when he's done making his commits, that's when we can open and run the checks. Maybe I don't want to have to be another gate for Jesse to build or for any checks to run."
# Why: checks should run once, when the work is finished, without the owner having to say go.
# Okufre's calls (guesses, not the owner's words): Jesse opens the pull request as a draft after his first commit (free: checks skip drafts, see checks-only-when-they-count.feature), so the owner can watch it grow. He marks it ready for review himself once every story on the branch is built and Hyma passed each one; that's the moment the paid checks start. Draft pull requests are free in private repos too (GitHub, May 2025).
# Definition of done: see "Definition of done" in agents/solution-architect.md

Feature: Draft until the work is finished
  As the owner of Agent Hub
  I want Jesse's pull request to stay a draft until every story on it is built and checked
  So that I can watch it grow for free and the paid checks run once, without me saying go

  Scenario: Jesse opens a draft after his first commit
    Given Jesse has pushed his first commit for a story or an epic
    When I read agents/developer.md and /start-feature step 6
    Then they say he opens its pull request as a draft, with the stories linked
    And he keeps pushing each story's commit to it

  Scenario: Jesse marks it ready when the work is finished
    Given every story on the branch is built and Hyma passed each one where it was built
    When Jesse finishes
    Then he marks the pull request ready for review himself, with no question to me
    And that starts the checks, Hyma's pull request check and the release gate

  Scenario: Nothing merges while it's a draft
    Given a draft pull request
    When I read agents/release-manager.md
    Then it says Justin never merges a draft

  Scenario: A draft counts as In progress
    Given a story whose pull request is a draft
    When Dan's board sync and daily check work out its status
    Then it shows In progress, not Review ready
    And it shows Review ready once the pull request is marked ready

# Test script
# 1-3: automated tests of those names in tests/draft-until-ready.sh (developer.md, start-feature.md, AGILE-PROCESS.md, release-manager.md).
# 4: automated test "Draft PR counts as In progress" in .github/scripts/test-board-sync.py, and "The daily check counts a draft as In progress" in tests/draft-until-ready.sh.
# Manual: the next epic Jesse builds shows a draft pull request on GitHub while he works, and one round of checks once it's marked ready.
