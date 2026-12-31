# Status: approved 2026-12-30 (merged by me in #237, then into main in #241)
# Epic: none
# Priority: P1
# Size: Small
# Visual: no (Agent Hub has no screens)
# Security: yes (it decides who can change main, and what goes into the release notes)
# Labels: needs-approval, sensitive-change
# Out of scope: stopping someone who sets out to get around the guard (it's a seat belt, not a lock); turning real merging on
# Sensitive (DEVOPS.md list): yes, git hooks and CI: devops/claude-global/hooks/git-guard.sh and the release gate script. Waits for the owner's okay.
# Branch: feature/guard-and-gate-gaps off the open release branch (DEVOPS.md); the last scenario: feature/guard-fast-on-windows
# Files: devops/claude-global/hooks/git-guard.sh, devops/claude-global/hooks/test-git-guard.sh, devops/template/.github/scripts/release-gate.sh, devops/template/.github/scripts/test-release-gate.sh
# Merge after: push-guard-shim
# From: gaps found on 2026-12-30 while checking other stories, and https://github.com/jmysterio/agent-hub-dashboard/issues/33
# Why: these were there before this release. The guard is the only thing that stops a push to main on the laptop, and the gate holds back good pull requests when it reads the wrong check.
# Added 2026-12-31, "A long line is checked quickly on Windows too": on my laptop the guard's test failed, because the long lines took 23 and 16 seconds. The guard still blocked them.
# After the release: the owner runs devops/claude-global/update-my-pc.ps1 on the PC, or the old guard stays there. The dashboard gets its own copy of the gate fix from the dashboard's own pull request.
# Definition of done: see "Definition of done" in agents/solution-architect.md

Feature: The push guard and the release gate miss less
  As the owner of my repos
  I want the push guard to know the less usual ways of writing a push, and the release gate to read checks and titles as they are
  So that main stays safe and a good pull request isn't held back

  Scenario: Less usual ways to push to main are blocked
    Given a repo with DEVOPS.md or AGENT-HUB.md
    When Claude runs a push to main written with a brace list, a git alias or one of git's lower-level push commands
    Then the guard blocks it
    And the same ways of pushing a feature branch still go through

  Scenario: Turning the safety hooks off is stopped
    Given any repo
    When Claude runs a git command that points it at another hooks folder
    Then the guard blocks it
    And changing the setting for good asks me first
    But setting it to .githooks, as every repo here does, goes through

  Scenario: A passed check counts when a skipped one is newer
    Given a pull request's required check passed
    And GitHub gave the skipped run from its draft days the higher number
    When the release gate checks the pull request
    Then it counts the pass
    And a check with only a skipped run still counts as not started

  Scenario: A title goes into the release notes exactly as written
    Given a merged pull request with a backslash in its title
    When the release gate adds it to the release notes
    Then its title is on one line there, letter for letter

  Scenario: A long line is checked quickly on Windows too
    Given a long line that names the same repo, branch or alias many times
    When the guard checks it
    Then it asks git each thing once, because starting a program is slow on Windows
    And it still blocks a push to main at the end of that line

# Test script
# 1-2. Automated tests of those names in devops/claude-global/hooks/test-git-guard.sh, each seen failing on today's guard first.
# 5. Automated test "A long line asks git each thing once" in the same file: it counts how often git is started. On my laptop: devops/claude-global/update-my-pc.ps1 ends with "All git-guard tests passed."
# 3-4. Automated tests of those names in devops/template/.github/scripts/test-release-gate.sh, each seen failing on today's gate first.
