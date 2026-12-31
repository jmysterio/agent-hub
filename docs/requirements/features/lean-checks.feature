# Status: approved 2026-12-31
# Epic: Fewer GitHub minutes
# Priority: P1
# Size: Medium
# Visual: no (Agent Hub has no screens)
# Security: no (it changes when tests and Hyma's check run; no key, right or access changes, and Vera's review and the secret scan stay as they are)
# Labels: needs-approval, sensitive-change
# Out of scope: the release gate waiting for other checks; a cheaper GitHub machine for the short jobs; the merge conflict check on every push; other repos' CI; moving Agent Hub back to private; measuring minutes over time (docs/audits/ holds the first numbers for that)
# Sensitive (DEVOPS.md list): yes, CI: .github/workflows/, the release gate's script and DEVOPS.md. Waits for the owner's okay.
# Branch: feature/lean-checks off the open release branch (DEVOPS.md)
# Files: .github/workflows/ci.yml, .github/workflows/qa-check.yml, .github/workflows/qa-status.yml, .github/workflows/release-gate.yml, .github/workflows/hotfix-merge-back.yml, .github/scripts/tests-to-run.sh, .github/scripts/qa-check.sh, .github/scripts/hotfix-merge-back.sh, devops/template/.github/scripts/release-gate.sh, agents/qa.md, agents/release-manager.md, AGILE-PROCESS.md, README.md, DEVOPS.md, tests/lean-checks.sh, docs/audits/2026-12-31-hyma-vera-ci-audit.md
# Test changes: tests/hyma-on-release.sh and .github/scripts/test-hotfix-merge-back.sh switch Hyma's GitHub check on first, because it's off by default now; tests/checks-only-when-they-count.sh expects no CI on a push to main; devops/template/.github/scripts/test-release-gate.sh names the files it's worth running for. None loses a check.
# From: the owner in chat, 2026-12-31: "hyma keeps taking a long time", "remove any logic that has tests run more than once on any given change", and to the lean version (a feature runs its own tests, a release runs everything once, nothing repeats after the merge, Hyma once a week): "Yes lets create the lean version of hyma today. Also keep the hyma and vera document in agent hubs repo as documentation to refer back to later and compare numbers over time."
# Why: the same tests ran up to four times per change, and Hyma's run in GitHub took 7 to 21 minutes a release. Of her 17 reports there, 13 were fails: 7 for a missing story link, 5 for setup or paperwork, and 1 for a failing test the suite flagged itself.
# Claude's calls (guesses, not the owner's): her GitHub check is switched off, not deleted, so it can come back; her local check of each story where Jesse builds it stays, because it uses no GitHub minutes; the slowest test runs on a feature only when the release gate's own files change.
# Checked against history, 2026-12-31: in all three past CI failures where a test found a real problem, the picker picks that test. The two it doesn't pick were tests cut off by the old 3-minute limit.
# Definition of done: see "Definition of done" in agents/solution-architect.md

Feature: Each test runs once, where it counts
  As the owner of Agent Hub
  I want a feature to run only the tests its changes touch, and a release to run them all once
  So that checks stop holding up my work and the free GitHub minutes last

  Scenario: A feature runs only the tests its changes touch
    Given a feature pull request into the release branch
    When CI runs
    Then it runs each test that is changed, sits beside a changed script, is named after a changed story, or reads a changed file
    And its output says how many of all the test files that is

  Scenario: When it can't tell, every test runs
    Given a feature that changes how CI picks tests, or a script no test reads
    When CI runs
    Then every test runs

  Scenario: The slowest test waits for the release
    Given a feature that changes none of the files the release gate's long test is worth running for
    When CI runs
    Then that test doesn't run, and neither do the tests that would run it again themselves

  Scenario: A release runs every test once
    Given the release pull request into main is ready
    When its checks run
    Then CI runs every test
    And nothing runs them again on main after I merge

  Scenario: Hyma doesn't check a release in GitHub unless I ask
    Given the repo variable HYMA_ON_RELEASES isn't set
    When a release pull request is ready and its checks finish
    Then her GitHub check doesn't start, and no yellow "Hyma (QA)" check holds up the release
    And I can still start it by hand, or switch it on for every release

  Scenario: Hyma's own test run doesn't repeat the slowest test
    Given her GitHub check is started by hand
    When it runs every test
    Then the release gate's long test runs one time

  Scenario: Hyma checks merged stories once a week
    Given stories reached main since her last weekly check
    When a Claude session starts her weekly check
    Then she checks those stories, and reports on the issue "Hyma's weekly check"
    And a story that fails gets a bug issue

  Scenario: The audit is kept
    Given the audit of 2026-12-31
    When I open docs/audits/ later
    Then it has the minutes and run times from before this change, and how they were counted

# Test script
# 1-6, 8. Automated tests of those names in tests/lean-checks.sh.
# 7. Hyma checks merged stories once a week: automated for the rule in agents/qa.md. Manual: start the first weekly check -> expect one comment on the issue "Hyma's weekly check" with a line per story.
