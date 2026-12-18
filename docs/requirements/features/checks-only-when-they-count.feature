# Status: approved 2026-12-18 (the owner's voice yes: "Let's just mark them as approved so that Jesse builds them today.")
# Epic: Fewer GitHub minutes
# Visual: no (visual_paths in .github/release-gate.json is empty)
# Labels: needs-approval, sensitive-change
# Out of scope: the merge conflict check (it runs as pull_request_target and is free in a public repo); the weekly security scan schedule; the daily project check; removing any check
# Sensitive (DEVOPS.md list): yes, CI: changes when the workflows in .github/workflows/ and devops/template/.github/workflows/ run. Waits for the owner's okay.
# Branch: feature/fewer-github-minutes off the open release branch (the epic's branch)
# Files: .github/workflows/ci.yml, .github/workflows/security.yml, .github/workflows/release-gate.yml, .github/workflows/qa-status.yml, devops/template/.github/workflows/ci.yml, devops/template/.github/workflows/security.yml, devops/template/.github/workflows/release-gate.yml, devops/template/.github/scripts/release-gate.sh, devops/template/.github/scripts/test-release-gate.sh, DEVOPS.md, devops/template/DEVOPS.md, .github/release-gate.json, devops/template/.github/release-gate.json, tests/checks-only-when-they-count.sh
# Merge after: draft-until-ready.feature (same epic: drafts need these checks to skip them)
# From: the owner's voice calls, 2026-12-18. On the slow checks (7:52 AM): "let's add it as part of the efficiency story... the checks were getting run on the same PRs multiple times when they didn't need to." On Claude's ideas to run checks only on pull requests, skip docs-only changes and cancel an older run when a newer push lands: "Let's do both." And: keep checks "safe and secure".
# Why: we ran out of the free 2,000 GitHub minutes for private repos on 2026-12-17; most minutes went to runs nobody looked at.
# Okufre's calls (guesses, not the owner's words): no check is removed, only when it runs; from the workflow files, the slow check is the template CI's build (the template runs no end-to-end tests today; an app repo adds those and its screenshot check to the same slow job) (Agent Hub's own CI is two quick script jobs, and no Agent Hub workflow has a screenshot check: an app repo's own screenshot check moves to release pull requests when Agent Hub moves into that repo); the gate's dispatch of CI and security on the release branch after each merge stops, since the release pull request runs them; the security scan is never skipped (it's the safe-and-secure part); docs-only skipping goes in the app repos' template only, because in Agent Hub the markdown is the product (the rulebook check reads it); a pull request into main still runs every check, so nothing reaches main unchecked.
# Definition of done: see "Definition of done" in agents/solution-architect.md

Feature: Checks run only when they count
  As the owner of Agent Hub and its app repos
  I want GitHub checks to run once per ready pull request, not on every push or draft
  So that the free minutes last the month without making anything less safe

  Scenario: No checks on a plain push
    Given the CI and security workflows, in Agent Hub and in the template
    When someone pushes to a release or hotfix branch
    Then no paid run starts for the push itself
    And the pull request that carries the change runs them
    And a push to main still runs them, because the app repos' deploy script only deploys a commit whose checks passed

  Scenario: Drafts skip the checks
    Given a draft pull request
    When it's opened or updated
    Then CI, security, the release gate and Hyma's status check skip it
    And when it's marked ready for review they all run
    And the gate doesn't count a check skipped while it was a draft as a pass

  Scenario: A newer push cancels the older run
    Given a check is running on a pull request
    When a newer commit is pushed to it
    Then the older run is cancelled and only the newest one finishes

  Scenario: Docs-only changes finish CI at once in the app repos
    Given the template's CI workflow
    When a pull request changes only markdown or files under docs/
    Then CI's quick job reports green without installing or testing anything
    And the release gate still finds the check it needs, so it never waits for a check that won't run
    And the security scan still runs in full
    And Agent Hub's own CI still runs on markdown, because its markdown is checked by the rulebook check

  Scenario: Slow checks run only on release pull requests
    Given the template's CI workflow
    When a feature pull request into a release branch is ready
    Then only the quick checks run: format, lint, type check and unit tests
    And the build, and any end-to-end or screenshot check an app repo adds next to it, run only on pull requests into main and on main itself
    And Agent Hub keeps its two CI jobs on every pull request, because they're the quick checks the gate needs

  Scenario: Main is still fully checked
    Given a pull request into main
    When it's ready for review
    Then every check runs on it, docs-only or not

# Test script
# 1-4, 7: automated tests of those names in tests/checks-only-when-they-count.sh (they read the workflow files' triggers, job conditions and concurrency lines).
# 5-6: automated tests of those names in tests/checks-only-when-they-count.sh (the docs-only step and the full job's condition in the template's CI).
# Manual: after the release reaches main, the next feature pull request shows one round of checks, none while it was a draft.
