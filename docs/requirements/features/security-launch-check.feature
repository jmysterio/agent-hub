# Status: approved 2026-12-23
# Epic: Security agent
# Visual: no (visual_paths in .github/release-gate.json is empty)
# Security: no (Agent Hub's own rules and scripts; no app, no sign-in, nobody's data)
# Labels: needs-approval, sensitive-change
# Out of scope: running a launch check on any app now (Fieldbook, Fitness Tracker, Kaizen and the dashboard come after this reaches main); stopping a deploy by script; a paid scanner or a hired tester
# Sensitive (DEVOPS.md list): yes, CI settings: .github/rulebook.json lists the new section in agents/security.md. The script only reads a file, or starts a new one. Waits for my okay.
# Branch: feature/security-agent off the open release branch (DEVOPS.md)
# Files: scripts/launch-check.py (new), agents/security.md, guides/security.md, agents/solution-architect.md, agents/qa.md, agents/release-manager.md, AGILE-PROCESS.md, devops/claude-global/commands/start-feature.md, .github/rulebook.json
# Merge after: none
# From: my ask, 2026-12-23: "an app has to meet them before real users get it" and "Some apps can't be fully tested until it has a real server."
# Why: story reviews only see one change at a time. Someone has to try the whole app before another person trusts it with their data.
# Okufre's call (a guess): "can't test until there's a server" doesn't hold up a story, or nothing with a server could ever be built. It does hold up a launch, unless I accept that risk in writing.
# Okufre's call (a guess): the script reads the rules and attacks from guides/security.md, so adding an attack there makes every app's old check incomplete until it's tried.
# Definition of done: see "Definition of done" in agents/solution-architect.md

Feature: The launch check
  As the owner of Agent Hub
  I want every rule and every attack tried on an app before anyone but me uses it
  So that the first stranger to test my security isn't a stranger

  Scenario: Every rule and attack has a result
    Given an app's docs/security-check.md where all eight rules and 14 attacks say pass or doesn't apply, each with proof
    When Vera runs scripts/launch-check.py on it
    Then it says "Ready to launch"

  Scenario: A fail, a blank or a missing proof isn't ready
    Given a check with one fail, one blank result, one missing row or one result with no proof
    When Vera runs the script
    Then it says "Not ready" and names each one

  Scenario: Can't test until there's a server is never a pass
    Given a check where one attack says can't test until there's a server
    When Vera runs the script
    Then it says "Not ready" and names that attack

  Scenario: Only I accept a risk, in writing
    Given a fail that's listed under "Risks I accepted" with a date and my words
    When Vera runs the script
    Then it says "Ready to launch" and lists the accepted risk
    And a row with no date or no words of mine doesn't count

  Scenario: A new attack on the page reopens old checks
    Given an app that was ready to launch
    When a 15th attack is added to guides/security.md
    Then the script says "Not ready" until that attack has a result

  Scenario: It runs before anyone but me gets in
    Given a story that first lets someone else use an app
    When Okufre writes it
    Then he tags it "# Security: launch", and Vera runs the whole launch check on Opus before her pass

# Test script
# 1 to 5: tests/security-launch-check.sh, run against sample checks in a temp folder.
# 6. It runs before anyone but me gets in: tests/security-launch-check.sh (reads the rulebooks).
#    Look for me, after main: the first real launch check on an app.
