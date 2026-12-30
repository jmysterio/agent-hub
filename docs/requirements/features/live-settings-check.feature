# Status: approved 2026-12-28
# Epic: none
# Priority: P2
# Size: Medium
# Visual: no (Agent Hub has no screens)
# Security: yes (it's about the file that holds an app's secrets, and nothing here may open it)
# Labels: needs-approval, sensitive-change
# Out of scope: reading, checking or changing any .env file; knowing whether I typed a value right; settings kept anywhere else
# Sensitive (DEVOPS.md list): yes, deploy scripts: devops/template/scripts/deploy.ps1. Waits for the owner's okay.
# Branch: feature/live-settings-check off the open release branch (DEVOPS.md)
# Files: devops/template/scripts/deploy.ps1, devops/template/scripts/required-settings.txt (new), devops/template/.github/PULL_REQUEST_TEMPLATE.md, devops/template/docs/recovery.md, devops/claude-global/commands/deploy.md, tests/live-settings-check.ps1 (new), .github/workflows/ci.yml
# From: the owner's Field Notes rollout file, 2026-12-24, lesson 3. Rewritten the same day from the owner's answer.
# Why: a deploy passed its health check while the live app had no photo folder set and its home-word guard was off. Nobody had said the live app has its own .env.
# Owner's call, 2026-12-24: "claude nor anyone else should read that file. I think this should always be a manual step for me" and "anytime this needs done you just give me specific instructions on how to navigate and do it myself". The first draft let deploy.ps1 read the live .env. That's gone.
# Okufre's call (a guess, not the owner's): the names an app needs, never the values, are kept in scripts/required-settings.txt, one per line with a few words on what each is for. The deploy compares that list with the one in the version that's live now, so it knows what's new without opening a .env.
# Okufre's call (a guess): the steps use VS Code, because the owner couldn't see the file in the file browser window.
# Okufre's call (a guess): only the app can tell that a setting is still missing, so each new setting comes with the app saying so itself, by name.
# Definition of done: see "Definition of done" in agents/solution-architect.md

Feature: A deploy tells me which settings to add, and I add them
  As the owner of apps that run on my laptop
  I want a deploy to stop and give me exact steps when a version needs a new setting
  So that the live app has what it needs and nobody but me opens its .env

  Scenario: A new setting stops the deploy with steps
    Given a version whose list has PHOTO_DIR, and a live version whose list doesn't
    When a deploy runs, or deploy.ps1 -Check
    Then it stops before the running app is touched
    And it names PHOTO_DIR and what it's for
    And it gives numbered steps: open VS Code, File > Open File, the full path of the live .env to paste, the line to add with the value left for me, save, and tell Claude it's done

  Scenario: I say it's done and the deploy carries on
    Given I followed the steps and said so
    When Claude runs the deploy again with the option that says the settings are done
    Then it deploys, and the restart makes the app read the new setting
    And with no new names on the list, a deploy never asks

  Scenario: Nothing opens the .env
    Given a live .env with a made-up secret in it
    When a check, a stopped deploy, a full deploy and a rollback run
    Then deploy.ps1 never opens that file
    And the made-up secret is in no output and no log

  Scenario: The first deploy
    Given the live folder doesn't exist yet
    When the first deploy runs for an app with a list
    Then it makes the folder, shows the steps for every name on the list, and stops before it starts the app

  Scenario: A rollback is never held up
    Given a version that added a setting
    When I run deploy.ps1 -Rollback
    Then the rollback goes ahead without asking about settings

  Scenario: A new setting is announced in its pull request
    Given a pull request that adds a setting
    When it's written from the template
    Then a "New settings" line has the name, what it's for, whether it's required, and how the app says it's missing
    And docs/recovery.md has a "Changed a setting" section with the same steps for the dev and the live file, and the restart command, because an app reads its settings only when it starts

# Test script
# 1-5. Automated tests of those names in tests/live-settings-check.ps1, on a throwaway live folder with made-up values. Test 3 also makes the .env unreadable, so any try to open it fails the test.
# 6. A new setting is announced in its pull request: automated (the test reads both template files).
# After main (a look for the owner): the next version of XR Fieldbook that adds a setting -> expect a stop with steps you can follow without asking.
