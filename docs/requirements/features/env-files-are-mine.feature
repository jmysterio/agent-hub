# Status: approved 2026-12-28
# Epic: none
# Priority: P2
# Size: Small
# Visual: no (Agent Hub has no screens)
# Security: yes (who may read a secret)
# Out of scope: how a deploy tells me about a new setting (live-settings-check.feature); searching old code in every repo; a hook that blocks reading a .env
# Sensitive (DEVOPS.md list): none (rulebook words)
# Branch: feature/env-files-are-mine off the open release branch (DEVOPS.md)
# Files: guides/security.md, agents/security.md, tests/env-files-are-mine.sh (new)
# From: the owner's answer on the live settings story, 2026-12-24: "claude nor anyone else should read that file" and "Should this be a security check for vera?"
# Why: the rule was agreed in chat but isn't written in Agent Hub, so a story had already broken it.
# Okufre's call (a guess, not the owner's): the app may read its own .env when it starts, and so may the tool that starts it. That's what the file is for. Everything else, Claude and scripts included, may not.
# Okufre's call (a guess): names of settings are fine to write down. Values never are.
# Definition of done: see "Definition of done" in agents/solution-architect.md

Feature: Only I open a .env file
  As the owner of my apps' secrets
  I want Vera to fail any change that lets Claude or a script read a .env
  So that my keys never end up in a chat, a log or the repo

  Scenario: The rule is written down
    Given guides/security.md, rule 4, Secrets
    When I read it
    Then it says only the app reads its .env, when it starts, and only I open or edit it
    And it says Claude gives me the steps when a setting changes, and never asks me to paste a value

  Scenario: Vera reviews any change that touches one
    Given the list of what makes a story a security story
    When Okufre tags a story that reads, copies, moves or prints a .env
    Then the list makes it "# Security: yes"

  Scenario: Vera fails a change that reads or prints one
    Given a pull request with a script that opens a .env, or an app that logs a value from it
    When Vera reviews it
    Then her check in rule 4 has her search the change for anything that opens a .env, and run it with a made-up secret in a test .env
    And either one found is "Security result: fail", naming the file and line, never the value

# Test script
# 1-2. Automated tests of those names in tests/env-files-are-mine.sh: a script finds each rule in guides/security.md.
# 3. Vera fails a change that reads or prints one: automated for the rule's words in both files. Hyma also runs Vera once on two throwaway changes with a made-up secret: one script that opens a .env, one app that logs a value -> expect a fail on both.
