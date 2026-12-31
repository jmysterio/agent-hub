# Status: approved 2026-12-28
# Epic: none
# Priority: P2
# Size: Medium
# Visual: no (Agent Hub has no screens)
# Security: yes (a script with a token that can write to the owner's other repos changes one more file there)
# Labels: needs-approval, sensitive-change
# Out of scope: copying checks into a repo (the pull request names them, a person or a build brings them over); shared checks (shared-checks.feature, parked); merging anything; changes to move.sh
# Sensitive (DEVOPS.md list): yes, CI: .github/scripts/agent-hub-update.sh. Waits for the owner's okay.
# Branch: feature/updates-carry-more off the open release branch (DEVOPS.md)
# Files: .github/scripts/agent-hub-update.sh, devops/shim/uninstall.sh, devops/shim/AGENT-HUB.md, devops/README.md, AGILE-PROCESS.md, tests/adopt-agent-hub.sh, tests/uninstall-agent-hub.sh
# Merge after: updates-into-release-branch, before-you-start
# From: the owner's Field Notes rollout file, 2026-12-24, lessons 5 and 7
# Why: an update changes only the version line. Field Notes says it follows the newest Agent Hub while it runs an old copy of the release gate, one with no check for Vera.
# Okufre's call (a guess, not the owner's): the file asked for this in move.sh. That script only runs once, on repos set up the old way, and Field Notes has already moved. The update pull request reaches every repo, every version.
# Okufre's call (a guess): it names old checks and doesn't copy them. The token would need permission to change workflows, and each app adds its own steps to ci.yml.
# Definition of done: see "Definition of done" in agents/solution-architect.md

Feature: Update pull requests carry what changed
  As the owner of several repos
  I want each update pull request to bring the new Process section and name the checks that are out of date
  So that a repo that says it's on a version really is

  Scenario: The Process section comes along
    Given a repo whose Process section is still Agent Hub's own text for its version
    When Agent Hub sends out a new version with a changed Process section
    Then the repo's update pull request changes the version line and that section
    And the rest of CLAUDE.md is the same, including a line that points to the repo's own rules

  Scenario: My own edits are left alone
    Given a repo whose Process section was edited by hand
    When its update pull request opens
    Then CLAUDE.md isn't changed
    And the description says the section was edited by hand and needs a look

  Scenario: Old checks are named
    Given a repo whose release gate or CI files differ from Agent Hub's copies
    When its update pull request opens
    Then the description lists each file that differs, and says ci.yml may differ on purpose
    And none of those files is changed

  Scenario: The gate's settings are named
    Given a repo that has the release gate
    When its update pull request lists an old gate file
    Then the description links to the gate's one-time GitHub settings in devops/README.md, RELEASE_GATE_ALERTS_TOKEN included

  Scenario: Uninstall still knows its own text
    Given a repo that follows an older version and never edited its Process section
    When I run /uninstall-agent-hub there
    Then its plan removes the section without asking me about edits I didn't make

# Test script
# 1-4. Automated tests of those names in tests/agent-hub-update.sh, where the update script's stand-in gh is now.
# 5. Uninstall still knows its own text: automated in tests/uninstall-agent-hub.sh.
# After main (a look for the owner): the next version's pull request in Field Notes -> expect it to name release-gate.sh.
