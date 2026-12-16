# Status: approved 2026-12-15
# Epic: Agile build process
# Visual: no (Agent Hub has no screens)
# Out of scope: moving today's repos onto the shim (a later story per repo); override files (dropped)
# Sensitive (DEVOPS.md list): yes. New GitHub workflows (tagging, update pull requests in other repos) and a token with write access to those repos.
# Branch: feature/adopt-agent-hub off the open release branch (DEVOPS.md)
# Definition of done: see "Definition of done" in agents/solution-architect.md
# Assumptions: /adopt-agent-hub replaces /adopt-devops. The shim is CLAUDE.md's Process section plus AGENT-HUB.md, which points back to Agent Hub
#   and names the version in use. Tags are dated like release branches (v2026.12.15; a second release that day gets a letter, v2026.12.15b).
#   Small per-repo tweaks live in that repo; shared changes go into Agent Hub. No long-running branches.

Feature: Adopt Agent Hub, with versions
  As the product owner
  I want each repo to follow Agent Hub through a tiny shim and get an update pull request when Agent Hub releases
  So that every project runs the same process without merge conflicts

  Scenario: New repo adopts Agent Hub
    Given a repo with no Agent Hub files
    When I run /adopt-agent-hub
    Then a pull request adds only the shim files, and AGENT-HUB.md names the current Agent Hub version

  Scenario: Release or hotfix into main gets a version tag
    Given a release or hotfix pull request into main in a repo that uses Agent Hub
    When I merge it
    Then a new version tag appears on main in GitHub

  Scenario: New Agent Hub version opens update pull requests
    Given a new version tag on Agent Hub's main
    When the tag is made
    Then each repo that uses Agent Hub gets a pull request for me to review that changes only the version in AGENT-HUB.md

  Scenario: Update pull request has no conflicts
    Given a repo with its own small tweaks in its own files
    When the update pull request opens
    Then GitHub shows it can merge with no conflicts

# Test script
# 1. Manual: run /adopt-agent-hub on a throwaway repo -> expect a PR with only the shim files.
# 2. Manual: merge a test release PR there -> expect a new tag on main.
# 3-4. Manual: tag Agent Hub's main -> expect an update PR in the throwaway repo, changing one line, marked mergeable.
