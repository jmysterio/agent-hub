# Status: approved 2026-12-28
# Epic: none
# Priority: P1
# Size: Small
# Visual: no (Agent Hub has no screens)
# Security: no (instructions for a check on the owner's own phone; touches nothing on the list in guides/security.md)
# Out of scope: adding the phone check line to each app's CLAUDE.md (each app's own repo); making update-my-pc.ps1 copy skills (devops/README.md step 7 links them)
# Sensitive (DEVOPS.md list): none
# Branch: feature/phone-check-skill off the open release branch (DEVOPS.md)
# Files: devops/claude-global/skills/phone-check/SKILL.md (new), guides/phone-apps.md, tools.md, tests/phone-check-skill.sh (new)
# From: the owner's Field Notes rollout file, 2026-12-24, lesson 4
# Why: the skill has XR Fieldbook's phone check on port 3000, the same port as its live app, and tells Claude to clear that port and rebuild. One mix-up about who started the server and the live app goes down.
# Read 2026-12-28 (the owner pasted the skill): it names three apps with their folders, start commands and addresses, plus limits that belong to one app each. It already asks before stopping a server it didn't start, but its XR Fieldbook exception is easy to read as "clear port 3000".
# Keep from the skill, in general words:
# - Say which branch the folder is on. Don't switch branches with uncommitted changes: ask.
# - Look up what holds the port first: Get-NetTCPConnection -State Listen, then Get-CimInstance Win32_Process for that process. Reuse a live-reloading server from the same folder. A production server shows an old build, so say so.
# - Find the laptop's address every time: Get-NetIPConfiguration, the Wi-Fi or Ethernet row, not a VPN. On a Public network, stop and say so. Never change that setting or a firewall rule.
# - Load the page at that address, not localhost, before showing the QR code. White box behind the code, address as text too, never a token or password in it.
# - Three to six things to check from the actual change, each one action and what to expect, plus the owner's recurring notes: nothing runs off the side, saving confirms, add buttons at the top, long lists collapse, related records link both ways, no clutter.
# - The owner types passwords on the phone. Use throwaway records. Stop the server at the end only if the skill started it.
# Move out of the skill: the app table and the limits that name one app. They belong in each app's own CLAUDE.md, with a phone check port that isn't the live app's. That's work in the app repos (see Out of scope). Until an app has its line, the skill asks.
# Okufre's call (a guess, not the owner's): when an app's CLAUDE.md names no phone check command, the skill asks. It doesn't guess a port.
# Owner's call, 2026-12-28: "this skill may need updated. We dont need it on apps that are not for the phone."
# Ready: the skill's text was the only thing missing. The owner supplied it on 2026-12-28.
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
    Then its rule is to leave that server running and tell me, whichever app it is
    And it stops only a server it started itself

  Scenario: The useful parts are still there
    Given the skill in Agent Hub
    When I read it
    Then it still covers every line under "Keep from the skill" in this story

# Test script
# 1-5. Automated tests of those names in tests/phone-check-skill.sh: a script reads the skill and tools.md for each rule, and fails on a port number or an app's name in the skill.
# After main (a look for the owner): link the skill on the laptop, start the live XR Fieldbook, run a phone check -> expect the live app still loads.
