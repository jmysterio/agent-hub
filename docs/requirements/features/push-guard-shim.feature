# Status: approved 2026-12-28
# Epic: Agent Hub in every repo (story 1 of 5)
# Priority: P1
# Size: Small
# Visual: no (Agent Hub has no screens)
# Security: yes (it decides who can change main)
# Labels: needs-approval, sensitive-change
# Definition of done: see "Definition of done" in agents/solution-architect.md
# From: my call with Claude on 2026-12-16 ("I want it to be seamless and easy, ideally just running a skill" ... "it needs to be as automatic as possible"). Taken out of the Backlog by the owner's Kaizen install file, 2026-12-24, change 1 ("do it first").
# Out of scope: how the guard reads a command (push-guard-reads-commands.feature); Mac or Linux
# Sensitive (DEVOPS.md list): yes. Changes the git-guard hook (devops/claude-global/hooks/) and /start-session.
# Branch: feature/push-guard-shim off the open release branch (DEVOPS.md)
# Files: devops/claude-global/hooks/git-guard.sh, devops/claude-global/hooks/test-git-guard.sh, devops/claude-global/commands/start-session.md, devops/claude-global/commands/adopt-agent-hub.md
# Merge after: ponytail-audit-fixes
# Checked 2026-12-24: the guard in pull request #179 still lets "git push origin main" through in a repo that has only AGENT-HUB.md. Kaizen is one.
# Owner's call, 2026-12-24: build it right after pull request #179, not inside it.
# Assumptions (Okufre's calls): today the hook and /start-session only switch on in a repo that has DEVOPS.md.
#   AGENT-HUB.md becomes the second file that switches them on. Repos with neither file stay untouched, so other folders on my PC aren't affected.
# Why: the "never push to main" guard and /start-session don't work in a repo set up the new way.
# After the release: the owner runs devops/claude-global/update-my-pc.ps1 on the PC, or the old guard stays there.

Feature: Push guard knows Agent Hub repos
  As the product owner
  I want the push guard to protect every repo that follows Agent Hub
  So that a repo set up the new way is as safe as one set up the old way

  Scenario: Push to main is blocked in a repo with only AGENT-HUB.md
    Given a repo that has AGENT-HUB.md and no DEVOPS.md
    When Claude tries to push to main there, from inside the repo or from the folder above it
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
    And in a repo with neither file it suggests /adopt-agent-hub, not /adopt-devops

# Test script
# 1-3. Automated: new cases in devops/claude-global/hooks/test-git-guard.sh named after each scenario -> all pass.
# 4. Start session: automated (a script reads the command file for both rules). Manual: in a throwaway repo with only AGENT-HUB.md, run /start-session -> expect it names the open release branch.
