# Status: approved 2026-12-31
# Epic: lighter-agent-hub
# Priority: P1
# Size: Small
# Visual: no (Agent Hub has no screens)
# Security: yes (it removes a workflow that hands the Project Check token to a script; the rule says not sure means yes)
# Test changes: tests/usage-alerts.sh is deleted with the feature it tests. tests/project-check.sh loses only its checks of the minutes lines.
# Labels: needs-approval, sensitive-change
# Out of scope: the Project Check token itself and the daily project check; GitHub's own usage emails; the app repos' minutes
# Sensitive (DEVOPS.md list): yes, CI and a secret's use: .github/workflows/usage-alerts.yml is deleted. Waits for the owner's okay.
# Branch: feature/lighter-agent-hub off the open release branch (DEVOPS.md)
# Files: .github/workflows/usage-alerts.yml, .github/scripts/usage-check.sh, .github/usage-alerts.json, tests/usage-alerts.sh, .github/scripts/project-check.sh, tests/project-check.sh, agents/project-manager.md, manual-setup-log.md, docs/audits/2026-12-31-hyma-vera-ci-audit.md, docs/requirements/features/usage-alerts.feature
# From: the owner's handoff prompt, 2026-12-31, story 2 (docs/requirements/plans/lighter-agent-hub.md)
# Why: it runs four times a day, its token can't read billing so no alert can fire, and its minutes log ends December 31.
# Owner's accepted loss: the 50% and 75% warnings, which never worked. GitHub's own emails are on.
# Claude's calls (guesses, not the owner's): usage-alerts.feature stays as history, with one line saying it was retired; the audit's "How to count again" says the script is gone; the token's "Plan: Read-only" permission is no longer needed, and only the owner can take it off.
# Definition of done: see "Definition of done" in agents/solution-architect.md

Feature: Retire the usage alerts
  As the owner of Agent Hub
  I want the usage alerts gone
  So that nothing runs four times a day for alerts that can't fire

  Scenario: No usage alert runs start
    Given this change is on main
    When the scheduled time comes
    Then no Usage alerts run starts

  Scenario: The daily project check still passes
    Given the usage files are gone
    When the daily project check runs
    Then it passes, with the same token as before
    And its report has no GitHub minutes lines

  Scenario: The morning brief stops asking for minutes
    Given Dan's rulebook
    When I read his morning brief's items
    Then none of them asks for GitHub minutes

  Scenario: The minutes log is closed
    Given issue #164 "Agent Hub minutes log"
    When the change is on main
    Then the issue is closed with a last comment giving the final total and the last day it counts

# Test script
# 1-3. Automated tests of those names in tests/project-check.sh. Manual after the release: the Actions tab -> expect no new Usage alerts runs.
# 4. The minutes log is closed: manual, after the release merges: open issue #164 -> expect it closed with the total.
