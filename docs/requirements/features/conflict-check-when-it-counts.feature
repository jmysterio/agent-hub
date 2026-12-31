# Status: approved 2026-12-31
# Epic: lighter-agent-hub
# Priority: P1
# Size: Small
# Visual: no (Agent Hub has no screens)
# Security: no (it changes which pushes start the check; no key, right or access changes)
# Labels: needs-approval, sensitive-change
# Out of scope: the release gate's decisions; a gate run on a pull request that already conflicts (GitHub starts no pull_request workflow while it does); pushes to priorities and hotfix branches, which GitHub's own pull request page still flags
# Sensitive (DEVOPS.md list): yes, CI: .github/workflows/merge-conflict.yml. Waits for the owner's okay.
# Branch: feature/lighter-agent-hub off the open release branch (DEVOPS.md)
# Files: .github/workflows/merge-conflict.yml, .github/scripts/test-merge-conflict-check.sh, agents/release-manager.md, devops/claude-global/commands/start-feature.md
# From: the owner's handoff prompt, 2026-12-31, story 1 (docs/requirements/plans/lighter-agent-hub.md)
# Why: 96 of 136 conflict checks on December 30 and 31 came from pushes to feature or Claude branches.
# Found while reading, 2026-12-31: the plan says the release gate still covers a conflicting feature. GitHub's docs say pull_request workflows don't run while a pull request has a conflict, so a pull request that already conflicts when it's marked ready, or after a fix push, gets no gate comment at all. Nothing can merge (GitHub refuses it), but nobody is told. The check also skips drafts today, so a push to a draft loses nothing.
# Claude's call (a guess, not the owner's): close that gap with one rule, not a job. Claude checks for a conflict before marking a pull request ready and after each push to a ready one. It costs no GitHub minutes, and it only works if Claude follows it.
# Definition of done: see "Definition of done" in agents/solution-architect.md

Feature: Check for merge conflicts only when it matters
  As the owner of Agent Hub
  I want the conflict check to run when a release branch or main moves
  So that a push to a feature branch starts one job fewer

  Scenario: A push to a feature branch starts no conflict check
    Given a feature branch
    When a commit is pushed to it
    Then no Merge conflict check run starts

  Scenario: A push to a release branch or main still checks
    Given an open release branch
    When a commit reaches it or main
    Then a Merge conflict check run starts
    And I can still start one by hand, as the release gate and the hotfix merge-back do

  Scenario: A conflicting feature is still refused
    Given a feature pull request that conflicts with the release branch
    When the release gate looks at it
    Then it says there is a merge conflict and doesn't merge it

  Scenario: A conflict is caught before the pull request is marked ready
    Given a finished feature pull request that conflicts with the release branch
    When Claude is about to mark it ready, or has pushed a fix to it
    Then Claude solves the conflict, or tells me about it, before going on

# Test script
# 1-2. Automated test of those names in .github/scripts/test-merge-conflict-check.sh, reading the workflow's trigger.
# 3. A conflicting feature is still refused: the gate's existing conflict case. Manual: make a test pull request with a conflict, start Release gate by hand with its number -> expect "Merge conflict with" in its comment.
# 4. A conflict is caught before the pull request is marked ready: automated for the line in start-feature.md. The behavior can't be tested automatically.
