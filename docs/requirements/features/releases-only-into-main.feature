# Status: approved 2026-12-24
# Epic: Ponytail audit fixes (story 3 of 5)
# Visual: no (Agent Hub has no screens)
# Security: no (a check on a pull request's branch name; touches nothing on the list in guides/security.md)
# Labels: needs-approval, sensitive-change
# Out of scope: GitHub branch protection; closing or retargeting the pull request by itself; other repos that already have their own CI copy (they get it when they next copy Agent Hub's)
# Sensitive (DEVOPS.md list): yes, CI: .github/workflows/ci.yml and the template's copy. Waits for the owner's okay.
# Branch: feature/ponytail-audit-fixes off the open release branch (the epic's branch)
# Files: .github/workflows/ci.yml, devops/template/.github/workflows/ci.yml, tests/releases-only-into-main.sh (new)
# From: the Ponytail audit of Agent Hub, 2026-12-24, finding 4. It happened: pull request #171 went from claude/confident-ride-if5lum straight to main with every check green, and the owner caught it, not a check.
# Why: the rule that only release and hotfix branches go into main is written down, and nothing checks it. The release gate only looks at branches that start with feature/.
# Okufre's call (a guess, not the owner's): it's the first step of a CI job that already runs and is already required, so it uses no extra minutes and nobody has to add a check.
# Okufre's call (a guess): the step asks GitHub for the base at that moment, so "Re-run failed jobs" sees a changed base. Checking again on every edit would run all of CI each time a description changes.
# Okufre's call (a guess): a draft isn't checked until it's marked ready, like every other check.
# Definition of done: see "Definition of done" in agents/solution-architect.md
# Changed 2026-12-28 (my call): the `priorities` branch may also go into main, for priorities.md only (ideas.md #8). Agent Hub's copy only.

Feature: Only releases and hotfixes go into main
  As the owner of Agent Hub
  I want a red check on any other branch aimed at main
  So that work can't skip the release branch because someone picked the wrong base

  Scenario: Any other branch into main is red
    Given a ready pull request from claude/some-work, or from feature/x, into main
    When its checks run
    Then CI is red
    And its message says only release and hotfix branches go into main, and to change the base to the open release branch

  Scenario: Releases and hotfixes pass
    Given a ready pull request from release/2026-12-24, or from hotfix/x, into main
    When its checks run
    Then this step is green

  Scenario: Fixing the base clears it
    Given a pull request that's red for this reason
    When I change its base to the open release branch and re-run the failed check
    Then this step is green, with no new commit

  Scenario: Priorities go straight to main
    Given a ready pull request from priorities into main that changes only priorities.md
    When its checks run
    Then this step is green

  Scenario: Nothing else rides along
    Given main has this rule
    And a ready pull request from priorities into main that also changes another file
    When its checks run
    Then CI is red and names the other file

# Test script
# Priorities scenarios: automated test "priorities_go_straight_to_main" in tests/releases-only-into-main.sh.
# 1-2. Automated tests of those names in tests/releases-only-into-main.sh: they run the step's own script with each branch pair, from both copies of ci.yml.
# 3. Fixing the base clears it: automated (a stand-in gh first answers main, then release/2026-12-24: the same branch goes from red to green); manual once, on a test pull request labeled test-only and closed without merging: change its base, re-run the failed check, expect green.
