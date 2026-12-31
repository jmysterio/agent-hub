# Status: approved 2026-12-24
# Epic: Ponytail audit fixes (story 5 of 5)
# Visual: no (Agent Hub has no screens)
# Security: no (tests only; touches nothing on the list in guides/security.md)
# Labels: needs-approval, sensitive-change
# Out of scope: blocking a deleted or skipped test (protect-tests, in the Backlog); tests that check a rulebook's wording, which is right for a rulebook; other repos' CI
# Sensitive (DEVOPS.md list): yes, CI: .github/workflows/ci.yml. Waits for the owner's okay.
# Branch: feature/ponytail-audit-fixes off the open release branch (the epic's branch)
# Files: .github/workflows/ci.yml, tests/draft-until-ready.sh, tests/epic-one-branch.sh, tests/readable-pr-descriptions.sh, tests/merge-checks.sh, tests/merge-ready-alert.sh, tests/draft-release-prs.sh, tests/agent-hub-first.sh, tests/gate-rerun.sh, tests/every-test-runs.sh (new), docs/requirements/features/agent-hub-first.feature
# From: the Ponytail audit of Agent Hub, 2026-12-24, findings 11, 12 and 13
# Why: GitHub runs 2 of the 26 scripts in tests/. One has been failing on main since 2026-12-19 and nobody knew. Another passes while the thing it tests is broken, because it only looks for the line of code.
# Okufre's call (a guess, not the owner's): the scripts run side by side inside the CI job that's already required. All 26 took 35 seconds that way on a 4-core machine, so it adds about a minute.
# Okufre's call, please check: the owner's priorities.md of 2026-12-19 dropped the note "until it's a stable build", which the approved story agent-hub-first asks for. This changes that story and its test to follow the newer list: Agent Hub is item 1, with no note needed.
# Added 2026-12-31, "A test that hangs is stopped and named": the limit was 3 minutes, in no scenario. #258 made it 5, because the release gate's own tests take up to 190 seconds on GitHub and were cut off. Hyma asked for it to be in a story.
# Definition of done: see "Definition of done" in agents/solution-architect.md

Feature: Every test runs on every ready pull request
  As the owner of Agent Hub
  I want GitHub to run every test in the repo, and each test to check what the code does
  So that a green check means the thing works

  Scenario: A new test is picked up by itself
    Given a new script in tests/ that nobody added to a list
    When CI runs on a ready pull request
    Then its output shows that script ran

  Scenario: One failing test turns CI red
    Given one script in tests/ fails
    When CI runs
    Then the check "Scripts, hooks and JSON" is red
    And its output names the script and shows what failed

  Scenario: A test that can't run there says so
    Given a script that needs something CI doesn't have, like a pull request number
    When CI runs
    Then the output lists it as not verified, with the reason
    And it's never counted as passed

  Scenario: A test that hangs is stopped and named
    Given a script in tests/ that is still running after 5 minutes
    When CI runs
    Then that script is stopped, and the check "Scripts, hooks and JSON" is red
    And its output names the script and says it was still running after 5 minutes
    And the other scripts still get their result

  Scenario: Tests of a script run the script
    Given the daily check's script still has its line about drafts, but calls a draft "Review ready"
    When tests/draft-until-ready.sh runs
    Then it fails

  Scenario: The gate's long tests run once
    Given CI runs every test
    When I read the job's output
    Then the release gate's tests ran one time, and the three scripts that used to run them again passed on that one result

# Test script
# 1-4, 6. Automated tests of those names in tests/every-test-runs.sh: they run CI's own test step on a small made-up folder of scripts (one new, one failing, one that can't run, one that hangs; the hanging one gets 2 seconds, not 5 minutes).
# 5. Tests of a script run the script: automated the same way, on a copy of the daily check's script with the draft rule broken.
# 7. Agent Hub first follows the owner's newer list: tests/agent-hub-first.sh passes on priorities.md as it is, and still fails when Agent Hub isn't item 1.
#    Retired 2026-12-28 (my call): that test was removed, so this check no longer applies (ideas.md #8).
