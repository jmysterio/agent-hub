# Status: approved 2026-12-14
# Epic: Release gate (auto-merge feature PRs into the release branch)
# Out of scope: merging anything into main; fixing someone else's branch; the individual checks (stories 2 to 9)
# Sensitive (DEVOPS.md list): yes. DEVOPS.md, devops/template/DEVOPS.md and a new CI workflow (.github/workflows/release-gate.yml)
# Branch: feature/auto-merge-rule off the open release branch
# Definition of done: see "Definition of done" in agents/solution-architect.md
# Replaced in part (my yes, Dec 15), then back (my call, Dec 15, issue #62): GitHub's auto-merge stays off, so the release manager
#   merges again, now only after Hyma's pass and the gate's "would merge". See merge-checks.feature.
# Assumptions: the gate looks once, 5 minutes after the PR opens; a later push doesn't restart the wait (your answer on 2026-12-14), but the restart is one setting to switch on.
#   "Stop waiting" means 20 minutes after the gate starts looking (from the plan). Gate runs as a GitHub Actions workflow with the built-in GITHUB_TOKEN.

Feature: Release manager merges feature PRs on its own
  As the person who owns every release
  I want the release manager to merge a feature PR into the release branch by itself when every gate check passes
  So that finished features land without waiting on me, while the release into main stays my call

  Scenario: Rule text says the release manager merges on its own
    Given the rule changes are merged
    When I read agents/release-manager.md, DEVOPS.md and devops/template/DEVOPS.md
    Then each says the release manager merges a feature PR into the release branch on its own when every gate check passes
    And each still says a release PR into main is always mine to review and merge
    And agents/release-manager.md has a changelog line for the change

  Scenario: Gate looks once, 5 minutes after a feature PR opens
    Given a PR from feature/<name> into release/<date> was opened
    When 5 minutes have passed
    Then the release gate workflow runs its checks on that PR
    And a push after that doesn't start another wait

  Scenario: Only feature PRs into a release branch are ever looked at
    Given a PR whose head isn't feature/... or whose base isn't release/...
    When it opens
    Then the release gate doesn't merge it and posts nothing on it

  Scenario: One comment when a check stops the merge
    Given a feature PR where at least one gate check fails, is missing or can't be read
    When the gate finishes
    Then the PR is not merged
    And the PR has one comment that starts "Release gate:" naming the check that stopped it and what would fix it

  Scenario: Reports only until every check is built
    Given the gate checks in stories 2 to 8 are not all merged into the release branch yet
    When the gate finds nothing wrong with a feature PR
    Then it posts "Release gate: would merge" and does not merge

# Test script
# 1. Rule text says the release manager merges on its own: manual: read the three files -> expect both rules, plus the changelog line.
# 2. Gate looks once, 5 minutes after a feature PR opens: manual on a Fieldnotes AI test PR: open it, push again at minute 6 -> expect one gate run, starting about 5 minutes after opening.
# 3. Only feature PRs into a release branch are ever looked at: automated test "Only feature PRs into a release branch are ever looked at" in test-release-gate.sh.
# 4. One comment when a check stops the merge: automated test of that name; manual: the failing test PR in Fieldnotes AI -> expect one "Release gate:" comment.
# 5. Reports only until every check is built: automated test of that name.
