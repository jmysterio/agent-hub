# Status: draft
# Epic: none
# Visual: no (Agent Hub has no screens)
# Security: yes (a script reads the live app's settings file, which holds secrets)
# Labels: needs-approval, sensitive-change
# Out of scope: checking that a value is right, only that it's there; adding settings to the live file; settings that aren't kept in a .env file; a warning inside the app itself
# Sensitive (DEVOPS.md list): yes, deploy scripts and secrets. deploy.ps1 would read the live .env. Merging this story is the owner's yes to that.
# Branch: feature/live-settings-check off the open release branch (DEVOPS.md)
# Files: devops/template/scripts/deploy.ps1, devops/template/scripts/deploy.config.ps1, devops/template/.github/PULL_REQUEST_TEMPLATE.md, devops/template/docs/recovery.md, tests/live-settings-check.ps1 (new), .github/workflows/ci.yml
# From: the owner's Field Notes rollout file, 2026-12-24, lesson 3
# Why: a deploy passed its health check while the live app had no photo folder set and its home-word guard was off.
# Okufre's call (a guess, not the owner's): the app lists the names it needs in deploy.config.ps1. An app with no list deploys as it does today.
# Okufre's call (a guess): a name with nothing after the "=" counts as missing.
# Okufre's call (a guess): a rollback skips this check. When the app is down, a missing name must not stop the way back.
# Definition of done: see "Definition of done" in agents/solution-architect.md

Feature: A deploy stops when live settings are missing
  As the owner of apps that run on my laptop
  I want a deploy to check that the live app has every setting it needs
  So that a deploy that says it worked did

  Scenario: A missing setting stops the deploy
    Given deploy.config.ps1 lists PHOTO_DIR as required and the live .env has no PHOTO_DIR, or an empty one
    When a deploy runs, or deploy.ps1 -Check
    Then it stops before the running app is touched
    And it names PHOTO_DIR and the file to add it to

  Scenario: Values are never shown
    Given a live .env that holds secrets, one of them on a badly written line
    When the check passes, fails or can't read the file
    Then no value from the file is in the output or in the deploy log

  Scenario: The first deploy says what to fill in
    Given the live folder doesn't exist yet
    When the first deploy runs with a list of required settings
    Then it makes the folder, names the settings to add there, and stops before it starts the app
    And running it again after I add them carries on

  Scenario: A rollback is never held up
    Given a required setting is missing from the live .env
    When I run deploy.ps1 -Rollback
    Then the rollback goes ahead

  Scenario: A new setting is announced
    Given a pull request that adds a setting
    When it's written from the template
    Then it has a "New settings" line with the name, whether it's required, and "add it to dev and live, then restart"
    And docs/recovery.md has a "Changed a setting" row that says the app reads its settings only when it starts, and how to restart it

# Test script
# 1-4. Automated tests of those names in tests/live-settings-check.ps1, on a throwaway live folder with made-up values. Test 2 searches all output and the log for each made-up value.
# 5. A new setting is announced: automated (the test reads both template files).
# After main (a look for the owner): on the laptop, run deploy.ps1 -Check in XR Fieldbook -> expect names only, or "Check passed".
