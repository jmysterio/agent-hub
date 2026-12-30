# Status: approved 2026-12-28
# Epic: none
# Priority: P1
# Size: Medium
# Visual: no (Agent Hub has no screens)
# Security: no (it moves when Hyma's check runs; Vera's security review still runs on every security story's feature pull request)
# Labels: needs-approval, sensitive-change
# Out of scope: Vera's security review and Marie's design review (they stay on each feature pull request), the tests themselves, which model Hyma runs on
# Sensitive (DEVOPS.md list): yes, CI: the QA workflows, the release gate and its settings. Waits for the owner's okay.
# Branch: feature/hyma-on-release off the open release branch (DEVOPS.md)
# Files: .github/workflows/qa-check.yml, .github/workflows/qa-status.yml, .github/workflows/qa-result.yml, .github/scripts/qa-check.sh, devops/template/.github/scripts/release-gate.sh, .github/release-gate.json, agents/qa.md, agents/release-manager.md, AGILE-PROCESS.md, tests/hyma-on-release.sh
# From: the owner on a call, 2026-12-27 (voice): "Hyma, the QA, is taking a long time on each feature branch. I'm wondering if we shouldn't move her to just only run on the release branch." Then, to a quick check on each feature and Hyma's full pass once on the release: "Let's do it. Yep."
# Why: Hyma's full check on every feature pull request is slow and uses Claude usage each time; one full pass on the release covers the same work once.
# Owner's call, 2026-12-27: write it to the backlog. Then, 2026-12-28: "yes build it. We can update release branches easy enough and the pro of cutting usage is key." It's built first, before the other open stories.
# Owner's call, 2026-12-28: Hyma's local check of each story, where Jesse builds it (hyma-local-checks.feature), stays as it is ("yes to all your 5 questions"). This story only moves her check on the pull request.
# Added 2026-12-28 from the conflict check of all stories: the last two scenarios before the draft one. Hyma failed #217 and #218 only because they hold stories and nothing built.
# Definition of done: see "Definition of done" in agents/solution-architect.md

Feature: Hyma checks the release once, feature pull requests get a quick check
  As the owner of Agent Hub
  I want a quick check on each feature pull request and Hyma's full check once, on the release
  So that features merge faster and Hyma's slow check runs once per release instead of once per feature

  Scenario: A feature pull request gets the quick check only
    Given a feature pull request into the release branch is marked ready
    When its checks run
    Then CI and the existing tests run, and the secret scan and rulebook check too
    And Hyma's full check doesn't start, so no Claude usage is spent on it

  Scenario: The release gate merges a feature without Hyma
    Given a feature pull request whose quick checks pass and that needs nothing else from me
    When the release gate looks at it
    Then it merges it without waiting for a report from Hyma
    And Vera's and Marie's reviews still have to pass where its story needs them

  Scenario: Hyma checks the whole release once
    Given the release pull request into main is marked ready
    When its checks run
    Then Hyma runs her full check once, on the release branch's newest commit, against every story in the release
    And her report on the release pull request lists each story with pass or fail

  Scenario: A failed release check stops the release, not the features
    Given Hyma's check on the release pull request fails a story
    When I look at the release pull request
    Then it shows a red Hyma check and the stories that failed, with what failed
    And the fix goes in as a new feature pull request into the same release branch, and Hyma checks the release again after it merges

  Scenario: A release with only stories or docs isn't a fail
    Given a release that builds no story
    When Hyma's check looks at it
    Then it passes with "nothing was built", and no Claude run is used
    And the same goes for a pull request that only changes stories or docs

  Scenario: A fix the gate merges is checked too
    Given a release pull request that's already ready, and a fix the release gate merges into its branch
    When that merge lands
    Then Hyma's check starts for the release's newest commit
    And I don't have to start it by hand

  Scenario: A push to the release branch checks again only when it's ready
    Given the release pull request is still a draft
    When another feature merges into the release branch
    Then Hyma doesn't run, so she runs once when I mark it ready

# Test script
# 1. A feature pull request gets the quick check only: automated test "A feature pull request gets the quick check only" (stand-in gh, as test-qa-status.sh does) -> expect CI checks and no Hyma run on a feature pull request
# 2. The release gate merges a feature without Hyma: automated test "The release gate merges a feature without Hyma" -> expect a merge with no QA report, and Vera's and Marie's checks still required where tagged
# 3. Hyma checks the whole release once: automated test "Hyma checks the whole release once" -> expect one Hyma run on a ready release pull request, with one line per story in her report
# 4. A failed release check stops the release, not the features: manual: plant a failing scenario in a test release -> expect a red Hyma check on the release pull request listing that story
# 5. A push to the release branch checks again only when it's ready: automated test "A push to the release branch checks again only when it's ready" -> expect no Hyma run while the release pull request is a draft
# 6. A release with only stories or docs isn't a fail: automated test "A release with only stories or docs isn't a fail" -> expect a green Hyma check and no Claude run
# 7. A fix the gate merges is checked too: automated test "A fix the gate merges is checked too" -> expect the gate to start the check by name, because a merge made with GitHub's built-in token starts nothing by itself
