# Status: approved 2026-12-28
# Epic: none
# Priority: P2
# Size: Small
# Visual: no (Agent Hub has no screens)
# Security: no (words in the Process section; touches nothing on the list in guides/security.md)
# Out of scope: new rules (every line repeats one that exists, and links to it); getting the list into repos that already follow Agent Hub (updates-carry-more.feature); the push guard's message
# Sensitive (DEVOPS.md list): none
# Branch: feature/before-you-start off the open release branch (DEVOPS.md)
# Merge after: env-files-are-mine, release-pr-on-hand-merge, phone-check-skill
# Files: devops/shim/claude-md-process.md, tests/before-you-start.sh (new), tests/adopt-agent-hub.sh
# From: the owner's Field Notes rollout file, 2026-12-24, lesson 5
# Why: the rules run to about 200 KB, so a session skipped them and read them only after the push guard blocked it twice.
# Okufre's call (a guess, not the owner's): the file's "run each git push as its own command" line and its new block message are left out. The new push guard (pull request #179) reads each command in a line on its own, so that advice would be out of date on arrival.
# Okufre's call: an app follows the Agent Hub version its AGENT-HUB.md names, not whatever is checked out on the laptop. The owner already decided this on 2026-12-16 ("I do not want my other repos auto updating"). The commands and the guard on the PC are always the newest copy, and the list says so.
# Why it waits: two of its lines repeat rules those stories write down: a draft release pull request opens after the first merge, whoever merges, and never stop a server you didn't start.
# Definition of done: see "Definition of done" in agents/solution-architect.md

Feature: A short list to read before you start
  As the owner of my repos
  I want the few rules that matter most in front of every session from its first message
  So that a session follows them before something blocks it

  Scenario: The list is in the Process section
    Given a repo that just adopted Agent Hub
    When a session opens its CLAUDE.md
    Then the Process section has a "Before you start" list of at most ten lines
    And it says: read DEVOPS.md before the first branch; one release branch at a time, and the next one the same day gets a letter; features branch off it and merge into it; a draft release pull request opens after the first merge; four or more stories are one epic on one branch; a story is approved once it's on main; only I merge into main, then /deploy; never stop a server you didn't start; only I open a .env file

  Scenario: It says which version to read
    Given an app whose AGENT-HUB.md names v2026.12.24 and a laptop folder that's on a newer version
    When a session follows the list
    Then the list gives a command that reads a file at the version the app names, without changing the laptop folder

  Scenario: The list can't drift from the rules
    Given each line on the list links to the file its rule comes from
    When one of those files or sections is gone
    Then the test for this list fails and names the line

# Test script
# 1-3. Automated tests of those names in tests/before-you-start.sh. Test 2 runs the command on a throwaway copy of Agent Hub with two tags. Test 3 takes a section out of a copy and expects a fail.
