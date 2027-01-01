# Status: backlog
# Epic: lighter-agent-hub
# Priority: P1
# Size: Small
# Visual: no (Agent Hub has no screens)
# Security: yes (it changes when the token that writes to other repos gets used; the rule says not sure means yes)
# Test changes: tests/agent-hub-update.sh and tests/adopt-agent-hub.sh stop expecting a version tag to start the update, and expect the Monday run and the manual button instead.
# Labels: needs-approval, sensitive-change
# Out of scope: how the update pull requests are made; the version tags themselves; other repos' own CI
# Sensitive (DEVOPS.md list): yes, CI: .github/workflows/version-tag.yml and agent-hub-update.yml. Waits for the owner's okay.
# Branch: feature/lighter-agent-hub off the open release branch (DEVOPS.md)
# Files: .github/workflows/version-tag.yml, .github/workflows/agent-hub-update.yml, .github/scripts/agent-hub-update.sh, tests/agent-hub-update.sh, tests/adopt-agent-hub.sh, AGILE-PROCESS.md, devops/README.md
# From: the owner's handoff prompt, 2026-12-31, story 3 (docs/requirements/plans/lighter-agent-hub.md)
# Why: 25 version tags in about two weeks, each able to open or update a pull request in every listed repo.
# Claude's calls (guesses, not the owner's): the Monday run is at 10:00 UTC (early morning Eastern); "no new tag" means the newest tag's commit is more than 8 days old, so an update I closed isn't tried again every week; version-tag.yml drops "actions: write", which only the removed step used.
# Definition of done: see "Definition of done" in agents/solution-architect.md

Feature: Send Agent Hub updates to other repos once a week
  As the owner of Agent Hub
  I want other repos to get the newest version once a week
  So that each release stops opening pull requests in five places

  Scenario: A new version tag sends nothing by itself
    Given a release merges into main
    When main is tagged
    Then no Agent Hub update run starts

  Scenario: Monday sends only the newest version
    Given several versions were tagged since last Monday
    When Monday's run starts
    Then each listed repo gets one update, to the newest version only

  Scenario: A week with no new version does nothing
    Given no version was tagged since last Monday
    When Monday's run starts
    Then it says there is nothing new and touches no repo

  Scenario: The button still sends at once
    Given an urgent security fix was just tagged
    When I press "Run workflow" on Agent Hub update
    Then the update pull requests open without waiting for Monday

# Test script
# 1-4. Automated tests of those names in tests/agent-hub-update.sh.
# Manual after the next release: the Actions tab -> expect a Version tag run and no Agent Hub update run.
