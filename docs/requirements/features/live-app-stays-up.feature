# Status: draft
# Epic: none
# Priority: P1
# Size: Small
# Visual: no (Agent Hub has no screens)
# Security: no (how a local app is started; touches nothing on the list in guides/security.md)
# Labels: needs-approval, sensitive-change
# Out of scope: changing any app (each app takes the example up on its own); alerts when an app is down; a home server
# Sensitive (DEVOPS.md list): yes, deploy scripts: devops/template/scripts/deploy.config.ps1 (an example in comments). Waits for the owner's okay.
# Branch: feature/live-app-stays-up off the open release branch (DEVOPS.md)
# Files: devops/template/scripts/deploy.config.ps1, devops/template/docs/recovery.md, tests/live-app-stays-up.sh (new)
# From: the owner's Field Notes rollout file, 2026-12-24, lesson 8
# Why: the live app ran in a window. The window was closed and the app went down with a 502 error.
# Checked 2026-12-24: Microsoft's docs say a task can run with no password stored (LogonType S4U), and that a task with no time limit set is stopped after three days. Without the time limit setting, the fix would take the app down every three days.
# Okufre's call (a guess, not the owner's): S4U is the first thing to try, because it needs no Windows password. Nobody has tried it on this laptop yet.
# Waiting on: step 0 of the test script, which only the owner can do on the laptop. Back to Backlog on 2026-12-28 so no agent starts it before that.
# Definition of done: see "Definition of done" in agents/solution-architect.md

Feature: Closing a window can't stop the live app
  As the owner of apps that run on my laptop
  I want the live app to run with no window and come back by itself
  So that it's still up when I reach for it on my phone

  Scenario: The example runs with no window
    Given the scheduled task example in deploy.config.ps1
    When I read it
    Then it runs whether I'm signed in or not, with no password stored
    And it says which step needs an administrator window

  Scenario: The example keeps the app up
    Given the same example
    When I read its settings
    Then it restarts the app after a failure, has no time limit, and keeps running on battery

  Scenario: Recovery covers an app that stopped
    Given docs/recovery.md
    When the app shows 502 or won't load
    Then a section of that name says, in order: check the task, start it, read the log
    And it gives the command for each

# Test script
# 0. First, before building: try the example on XR Fieldbook on the laptop. Close every window, sign out and in, unplug the power -> expect the app still loads on the phone. If it needs the Windows password, stop and come back to the owner.
# 1-3. Automated tests of those names in tests/live-app-stays-up.sh: a script reads both files for each setting and command.
