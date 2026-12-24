# Status: approved 2026-12-23
# Epic: Security agent
# Visual: no (docs/agent-map.html gets a seventh card, but visual_paths in .github/release-gate.json is empty)
# Security: no (Agent Hub's own rules and scripts; no app, no sign-in, nobody's data)
# Labels: needs-approval, sensitive-change
# Out of scope: the release gate check (security-gate); the launch check (security-launch-check); README diagrams (security-graphics); running her inside GitHub Actions; a paid tool or API key
# Sensitive (DEVOPS.md list): yes, CI settings: .github/models.json and .github/rulebook.json list the new agent file. Waits for my okay.
# Branch: feature/security-agent off the open release branch (DEVOPS.md)
# Files: agents/security.md (new), guides/security.md, AGILE-PROCESS.md, agents/solution-architect.md, agents/developer.md, agents/qa.md, agents/release-manager.md, agents/project-manager.md, devops/claude-global/commands/start-feature.md, docs/agent-map.html, scripts/lessons-board.py, docs/lessons-board.md, .github/models.json, .github/rulebook.json, tools.md, tests/agent-map.sh, tests/agent-name-line.sh, tests/developer-agent.sh, tests/lessons-board.sh
# Merge after: none
# From: my ask, 2026-12-23: "Lets create a new security layer specific agent" and "lets just create this agent as a new feature in agent hub first."
# Why: Hyma checks that a story does what it says. Nobody checks what it lets a stranger do.
# Okufre's call (a guess): her name is Vera. The file is named after the role, so the name can change.
# Okufre's call (a guess): she reviews once per pull request, not once per story commit, so a security story costs one extra session, and other stories cost none.
# Okufre's call (a guess): a normal new page behind the app's existing sign-in check isn't a security story, or nearly every Fieldbook story would be one.
# Definition of done: see "Definition of done" in agents/solution-architect.md

Feature: Vera, the security agent
  As the owner of Agent Hub
  I want one agent that attacks a security story before Hyma checks it
  So that a hole goes back to Jesse instead of reaching someone's data

  Scenario: Vera has a rulebook and a set model
    Given agents/security.md
    When the Rulebook check and the Model check run
    Then both pass with seven agents
    And her file says Sonnet, with Opus only for a launch check

  Scenario: Okufre tags every story security or not
    Given Okufre writes a story
    When I read its header
    Then it has a "# Security:" line saying yes or no
    And the list of what makes it a yes is on guides/security.md only

  Scenario: Vera reviews after Jesse builds and before Hyma checks
    Given a pull request with a story tagged "# Security: yes"
    When it's marked ready for review
    Then Vera reviews it first, and Hyma starts only after Vera's pass on its newest commit
    And a story tagged "# Security: no" skips Vera

  Scenario: Her report says what she tried
    Given Vera finished a review
    When her report is on the pull request
    Then it starts "**Vera (Security)**", then "Security result: pass" or "Security result: fail", then the full SHA she checked
    And it has one line per rule and attack that applies, with the run that proves it

  Scenario: She attacks only test copies and never fixes what she finds
    Given Vera finds a hole
    When she reports it
    Then it goes back to Jesse and she edits no code
    And she never attacks a live app, real people's data, or a service that isn't mine

  Scenario: The team shows seven agents
    Given the team table, the one-page map and the lessons board
    When I open them
    Then each one lists Vera with the other six

# Test script
# 1. Vera has a rulebook and a set model: tests/security-agent.sh (runs both checks)
# 2. Okufre tags every story security or not: tests/security-agent.sh
# 3. Vera reviews after Jesse builds and before Hyma checks: tests/security-agent.sh
# 4. Her report says what she tried: tests/security-agent.sh
# 5. She attacks only test copies and never fixes what she finds: tests/security-agent.sh
# 6. The team shows seven agents: tests/security-agent.sh, tests/agent-map.sh, tests/agent-name-line.sh, tests/lessons-board.sh
