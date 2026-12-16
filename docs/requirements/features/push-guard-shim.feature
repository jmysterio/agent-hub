# Status: backlog
# Epic: Agent Hub in every repo (story 1 of 5)
# Visual: no (Agent Hub has no screens)
# Definition of done: see "Definition of done" in agents/solution-architect.md
# Depends on: agent-hub PR 97 (adopt-agent-hub) merged, and Agent Hub's first version tag (made when a release with PR 97 merges into main)
# From: my call with Claude on 2026-12-16 ("I want it to be seamless and easy, ideally just running a skill" ... "it needs to be as automatic as possible")
# Out of scope: changing what the guard blocks; Mac or Linux
# Sensitive (DEVOPS.md list): yes. Changes the git-guard hook (devops/claude-global/hooks/) and /start-session.
# Branch: feature/push-guard-shim off the open release branch (DEVOPS.md)
# Assumptions (Okufre's calls): today the hook and /start-session only switch on in a repo that has DEVOPS.md (PR 97 names this gap).
#   AGENT-HUB.md becomes the second file that switches them on. Repos with neither file stay untouched, so other folders on my PC aren't affected.
# Why: I think this is for keeping the "never push to main" guard working in repos that only have the small Agent Hub files.

Feature: Push guard knows Agent Hub repos
  As the product owner
  I want the push guard to protect every repo that follows Agent Hub
  So that a repo set up the new way is as safe as one set up the old way

  Scenario: Push to main is blocked in a repo with only AGENT-HUB.md
    Given a repo that has AGENT-HUB.md and no DEVOPS.md
    When Claude tries to push to main there
    Then the push is blocked with the same message a DEVOPS.md repo shows

  Scenario: Older repos stay protected
    Given a repo that has DEVOPS.md and no AGENT-HUB.md
    When Claude tries to push to main there
    Then the push is still blocked

  Scenario: Other folders are left alone
    Given a folder with neither file
    When Claude pushes to main there
    Then the guard lets it through, as it does today

  Scenario: Start session works in a repo with only AGENT-HUB.md
    Given a repo that has AGENT-HUB.md and an open release branch
    When I run /start-session there
    Then it finds that release branch

# Test script
# 1-3. Automated: new cases in devops/claude-global/hooks/test-git-guard.sh named after each scenario -> all pass.
# 4. Manual: in a throwaway repo with only AGENT-HUB.md, run /start-session -> expect it names the open release branch.
