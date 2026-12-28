# Status: draft
# Epic: none
# Priority: P1
# Size: Small
# Visual: no (Agent Hub has no screens)
# Security: no (instructions for a check on the owner's own phone; touches nothing on the list in guides/security.md)
# Out of scope: changing how an app starts its phone check; making update-my-pc.ps1 copy skills (devops/README.md step 7 links them)
# Sensitive (DEVOPS.md list): none
# Branch: feature/phone-check-skill off the open release branch (DEVOPS.md)
# Files: devops/claude-global/skills/phone-check/SKILL.md (new), guides/phone-apps.md, tools.md, tests/phone-check-skill.sh (new)
# From: the owner's Field Notes rollout file, 2026-12-24, lesson 4
# Why: the skill tells Claude to stop whatever runs on port 3000. For XR Fieldbook that is now the live app.
# Not checked: the skill is only on the owner's laptop, so its text was not read for this story. The build starts with a copy of ~/.claude/skills/phone-check, taken on the laptop.
# Okufre's call (a guess, not the owner's): when an app's CLAUDE.md names no phone check command, the skill asks. It doesn't guess a port.
# Owner's call, 2026-12-28: "this skill may need updated. We dont need it on apps that are not for the phone."
# Waiting on: a copy of the skill's text from the owner's laptop. Claude's folder tools refuse to open ~/.claude, so the owner has to copy it out. Until then this stays in Backlog.
# Definition of done: see "Definition of done" in agents/solution-architect.md

Feature: The phone check never touches the live app
  As the owner of apps I check on my phone
  I want the phone check skill kept in Agent Hub and using each app's own command
  So that checking a change can't take my live app down

  Scenario: The skill lives in Agent Hub
    Given the phone-check skill in devops/claude-global/skills/
    When I read it
    Then it names no app and no port
    And tools.md says it's kept in Agent Hub

  Scenario: Each app says how it's checked
    Given an app whose CLAUDE.md names its phone check command
    When the skill runs there
    Then its steps use that command
    And with no command named, it asks me instead of picking one

  Scenario: Apps that aren't for the phone skip it
    Given an app whose CLAUDE.md doesn't say it runs on my iPhone
    When a session there makes a visual change, or asks for the skill
    Then no phone check runs, and it says why in one line

  Scenario: It never stops a server it didn't start
    Given something already runs on the port the phone check needs
    When the skill gets to that step
    Then its rule is to leave that server running and tell me
    And it stops only a server it started itself

# Test script
# 1-4. Automated tests of those names in tests/phone-check-skill.sh: a script reads the skill and tools.md for each rule, and fails on a port number or an app's name in the skill.
# After main (a look for the owner): link the skill on the laptop, start the live XR Fieldbook, run a phone check -> expect the live app still loads.
