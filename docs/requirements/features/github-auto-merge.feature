# Status: draft
# Replaced (my call, Dec 15, issue #62): I won't pay for GitHub's auto-merge, so Justin merges checked feature PRs instead
#   (merge-checks.feature, agents/release-manager.md job 7). Its row waits for me to move it to Backlog.
# Epic: Release gate
# Visual: no (Agent Hub has no screens)
# Out of scope: anything into main (always mine); changing Okufre's duties; the gate's individual checks (merge-checks.feature)
# Sensitive (DEVOPS.md list): yes. The release gate script and workflow (CI), DEVOPS.md, devops/template/DEVOPS.md and /start-feature.
# Branch: feature/github-auto-merge off the open release branch (DEVOPS.md)
# Definition of done: see "Definition of done" in agents/solution-architect.md
# Assumptions (my yes, Dec 15, to try): GitHub's auto-merge merges feature PRs into the release branch, not Justin and not the gate script.
#   Justin keeps the release PR into main and rollback summaries, and may get other jobs later.
#   Jesse switches on auto-merge with the merge-commit method when /start-feature opens the PR.
#   The release gate becomes a required check that passes or fails; its own merge step goes away. It runs again when a label changes.
#   needs-approval holds the gate red. Only I take that label off (or Claude, on my word); the gate checks who took it off.
#   GitHub settings only I can change (listed in devops/README.md when this is built): "Allow auto-merge" on; merge commits on and squash
#   and rebase off; a branch rule on release/* that requires the CI checks and the Release gate check. On a private repo these need a paid
#   GitHub plan, or the repo made public. Without required checks, auto-merge would merge right away, so the gate refuses to switch it on
#   until it sees the rule.
#   After a merge, the release PR notes update from a push to the release branch, since the gate no longer does the merge.

Feature: GitHub auto-merges checked feature PRs into the release branch
  As the product owner
  I want GitHub to merge a feature PR by itself once every required check is green
  So that no agent holds merge rights, and visual and sensitive changes still wait for me

  Scenario: Auto-merge is on for every feature PR
    Given Jesse (developer) opens a feature PR into the open release branch
    When the PR opens
    Then auto-merge is on for it with the merge-commit method

  Scenario: Every required check green, GitHub merges
    Given a feature PR with auto-merge on, Hyma's pass, green CI and a green release gate check
    When the last required check turns green
    Then GitHub merges it into the release branch with a merge commit, and nobody merges it by hand

  Scenario: A red check holds it
    Given a feature PR with auto-merge on and one required check red
    When the checks finish
    Then nothing merges

  Scenario: needs-approval holds it until I approve
    Given a feature PR labeled "needs-approval" with every other check green
    When the release gate runs
    Then the gate check is red and auto-merge waits
    And when I take the label off, the gate runs again, turns green and auto-merge merges it

  Scenario: An agent can't approve for me
    Given the "needs-approval" label was taken off by an agent, not on my word
    When the release gate runs
    Then the gate check stays red and says who took the label off

  Scenario: No required-check rule, no auto-merge
    Given a repo whose release branches have no rule requiring checks
    When a feature PR opens
    Then auto-merge is not switched on, and the gate's comment says which GitHub setting is missing

  Scenario: Justin's jobs
    Given this change is merged
    When I read agents/release-manager.md and AGILE-PROCESS.md
    Then Justin opens the release PR into main and writes rollback summaries, and merges no feature PRs

# Test script
# 1. Auto-merge is on for every feature PR: manual on a test repo: run /start-feature -> expect auto-merge on, merge commit.
# 2-3. Manual on a test repo: one PR with all checks green, one with a red check -> expect only the first merged, with a merge commit.
# 4-5. Automated tests of those names in test-release-gate.sh (label on -> red; label off by me -> green; off by an agent -> red).
# 6. Automated test of that name in test-release-gate.sh (no rule -> no auto-merge, comment names the setting).
# 7. Manual: read the two files.
