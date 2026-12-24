# Status: approved 2026-12-24
# From issue: #121 (the brief ignores the priorities.md order), and the Ponytail audit
# Proposed solution: the daily check stops working out story statuses itself and asks the board sync's script, which already has the rules and gets drafts right.
# Epic: Ponytail audit fixes (story 4 of 5)
# Visual: no (Agent Hub has no screens)
# Security: no (reads the same repos with the same token; touches nothing on the list in guides/security.md)
# Labels: needs-approval, sensitive-change
# Out of scope: changing any status rule; making the board; Dan's own morning post in Claude, which looks statuses up itself; adding the missing token (the owner's job)
# Sensitive (DEVOPS.md list): yes, CI: the daily check's script. Waits for the owner's okay.
# Branch: feature/ponytail-audit-fixes off the open release branch (the epic's branch)
# Files: .github/scripts/project-check.sh, .github/scripts/board-sync.py, .github/scripts/test-board-sync.py, .github/scripts/agent-hub-update.sh, devops/shim/uninstall.sh, tests/uninstall-agent-hub.sh, tests/project-check.sh (new), agents/project-manager.md
# From: the Ponytail audit of Agent Hub, 2026-12-24, findings 5, 6, 9 and 10
# Why: the same status rules are written twice, in bash and in Python, and today they disagree: the emailed brief calls draft pull request #174's five stories "Review ready", and the board script says "In progress". One home for the rules fixes that and removes about 100 lines.
# Okufre's call (a guess, not the owner's): a project's place in the brief comes from the first numbered line of priorities.md that names its repo or project. Projects that line up nowhere come last, in Dan's table order.
# Okufre's call (a guess): a workflow that isn't set up stays green, because red would email the owner every few hours. The brief says it once a day instead.
# Changed while building (Jesse, 2026-12-24, please check): only the part of an item before its first colon counts. Item 1 mentions the Fitness Tracker's test in passing, which put that project second.
# Definition of done: see "Definition of done" in agents/solution-architect.md

Feature: The daily check and the board agree on every story
  As the owner of my projects
  I want the emailed brief to use the board's status rules and Dan's project list
  So that a draft, a finished story or a missing setup step is never reported wrong

  Scenario: A draft is In progress
    Given a story whose build pull request is open and still a draft
    When the daily check writes the brief
    Then the story is listed under "In progress"

  Scenario: When GitHub refuses a read, the brief says so
    Given GitHub refuses one of the reads for a repo's stories
    When the daily check writes the brief
    Then the brief says it couldn't read that repo's stories
    And it lists none of that repo's stories under any status

  Scenario: One set of rules
    Given the same stories, branches and pull requests
    When the daily check and the board sync each work out the statuses
    Then every story gets the same status from both

  Scenario: Projects come from Dan's table, in my order
    Given Dan's "Projects tracked" table and priorities.md with Agent Hub as item 1
    When the daily check writes the brief
    Then it covers every repo in that table, with Agent Hub first
    And adding a project means changing only the table

  Scenario: The brief says what isn't set up
    Given the AGENT_HUB_UPDATE_TOKEN secret is missing, so the last update run changed nothing
    When the daily check writes the brief
    Then it has one line saying updates to other repos aren't set up, and which secret to add
    And the line is gone after a run that had the secret

# Test script
# 1-5. Automated tests of those names in tests/project-check.sh: they run the real script against a stand-in gh with made-up repos. Scenario 3 runs both scripts on the same made-up repos and compares.
# 6. Manual, once on the branch: run the daily check from the Actions tab, expect it to finish faster than the 102 seconds of 2026-12-23, or say in the pull request why not.
