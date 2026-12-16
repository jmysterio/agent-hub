# From issue: #64
# Status: draft
# Epic: Agile build process
# Out of scope: GitHub accounts or a GitHub App for agents (owner's decision: no); changing what the release gate trusts
# Sensitive (DEVOPS.md list): none (rulebook text only)
# Branch: feature/agent-name-line off the open release branch (DEVOPS.md)
# Definition of done: see "Definition of done" in agents/solution-architect.md
# Owner's decision (2026-12-16, voice): "each name line should be fine... I'm not going to create multiple GitHub accounts just for my agents because we could have dozens of agents."
# Proposed solution: in AGILE-PROCESS.md section 9, replace "until agents post from an account of their own" with the decision: agents keep posting from the owner's account, and the bold name line is the rule. Add a "Signed" rule to every agent file that posts on GitHub and lacks one (agents/solution-architect.md today; agents/release-manager.md already has it).
# Okufre's call (a guess, not the owner's): the release gate keeps trusting a `Ponytail review:` comment from the owner's account. The section 9 line says plainly that a name line is a label, not proof.

Feature: The agent name line is the rule
  As the owner of Agent Hub
  I want every agent's GitHub comment to start with its name, with no separate agent accounts
  So that I can tell an agent's words from mine without managing dozens of accounts

  Scenario: The process records the decision
    Given AGILE-PROCESS.md section 9
    When I read the "Every agent signs its words" rule
    Then it says agents post from my account by my choice, with no accounts of their own
    And it says the bold name line is how I tell them apart

  Scenario: Every posting agent's rulebook says how it signs
    Given the agent files in agents/
    When I read each agent file whose agent posts on GitHub
    Then each has a rule that its comments, issues and pull request descriptions start with its bold name and role

  Scenario: No promise of agent accounts is left
    Given the rulebooks in this repo
    When I search them for agents getting their own GitHub account
    Then no line says that is planned

# Test script
# 1. The process records the decision: manual: read AGILE-PROCESS.md section 9 -> expect the decision in plain words.
# 2. Every posting agent's rulebook says how it signs: automated test "Every posting agent's rulebook says how it signs" (a script checks each agent file for a bold name line rule).
# 3. No promise of agent accounts is left: automated test "No promise of agent accounts is left" (a search for "account of their own" finds nothing).
