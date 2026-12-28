# Status: draft
# Epic: none
# Priority: P4
# Size: Medium
# Visual: no (Agent Hub has no screens)
# Security: yes (it's about whose merge counts as approval)
# Labels: needs-approval, sensitive-change
# Out of scope: anything a person with merge rights could do by changing the checking code itself; repo settings on GitHub (the owner sets those)
# Sensitive (DEVOPS.md list): none
# Branch: feature/training-video-approval-hardening off the open release branch (DEVOPS.md)
# Files: training/training_video/approval.py, config.py, contract.py, evidence.py, cli.py, training/tests/
# Merge after: training-video-overview
# From: Vera's fifth check of pull requests 194 and 196, 2026-12-25
# Why: every case needs push access to main, write access to my computer, or text already inside a script. A stranger can't do any of them. They're still worth closing before anyone else works on videos.
# Owner's call, 2026-12-25: fix what was found up to then, and log rarer findings as backlog stories instead of holding up the work.
# The steps to do each one aren't here, because this repo is public. They're in the project's private memory.
# Definition of done: see "Definition of done" in agents/solution-architect.md

Feature: The video approval holds against rarer tricks
  As the owner of Agent Hub
  I want only my own merges to count, even when main's history or my local settings were tampered with
  So that a video marked approved always has the words I approved

  Scenario: A swapped owner is noticed
    Given someone changed who may approve videos, in a way the check doesn't follow today
    When I render a finished video
    Then it refuses and says why

  Scenario: An older script put back is always noticed
    Given a push to main put back a script I had since corrected
    When I render a finished video
    Then it refuses, however my correction was merged

  Scenario: A line slipped into a moved script is noticed
    Given a script that was moved and rewritten while someone else changed the old file
    When I render a finished video
    Then it refuses if any line wasn't in the pull request I merged

  Scenario: Evidence links stay on the real repos
    Given a settings file on my computer that names another repo or folder for a source
    When I render a finished video
    Then the evidence is checked against and linked to the repos named on main, or the render stops

  Scenario: Script text can't control my terminal
    Given a script with hidden control characters in it
    When any training-video command prints that text
    Then the characters are spelled out, not obeyed

  Scenario: An odd script path gets a clear answer
    Given a script path that starts with ./
    When its approval is checked
    Then it works or says what's wrong, without a Python error

# Test script
# 1-6. Automated tests of those names in training/tests/, run by tests/training-video.sh. Each must fail before its fix.
