# Status: approved 2026-12-23
# Epic: Security agent
# Visual: no (visual_paths in .github/release-gate.json is empty)
# Security: no (Agent Hub's own rules and scripts; no app, no sign-in, nobody's data)
# Labels: needs-approval, sensitive-change
# Out of scope: a colored "Vera (Security)" check like Hyma's; running her inside GitHub Actions; hotfix pull requests into main, which the gate never looks at and I merge myself; turning the gate's dry_run off
# Sensitive (DEVOPS.md list): yes, CI: devops/template/.github/scripts/release-gate.sh decides what may merge. Waits for my okay.
# Branch: feature/security-agent off the open release branch (DEVOPS.md)
# Files: devops/template/.github/scripts/release-gate.sh, devops/template/.github/scripts/test-release-gate.sh, AGILE-PROCESS.md, agents/security.md, devops/template/DEVOPS.md
# Merge after: none
# From: the design I said yes to, 2026-12-23: a fail blocks the merge.
# Why: a rule that lives only in a rulebook gets skipped on a busy day. The gate doesn't have busy days.
# Okufre's call (a guess): a "# Security:" line that says anything but "no" counts as yes, so a typo asks for a review instead of skipping one.
# Okufre's call (a guess): a story with no "# Security:" line at all isn't held up, because every story written before this one has none. The launch check covers the whole app whatever its stories' tags say.
# Definition of done: see "Definition of done" in agents/solution-architect.md

Feature: No merge without Vera's pass
  As the owner of Agent Hub
  I want the release gate to hold a security story until Vera passed its newest commit
  So that a security fail really blocks the merge

  Scenario: Vera's pass names the latest commit
    Given a pull request whose story says "# Security: yes"
    When Vera's "Security result: pass" names its newest commit
    Then the gate has nothing to say about security

  Scenario: No Vera pass on the latest commit
    Given a pull request whose story says "# Security: yes"
    When there's no report from Vera, or it names an older commit, or another account posted it
    Then the gate says "not merged" and that no report from Vera names the commit

  Scenario: Vera's newest report on the latest commit isn't a pass
    Given Vera passed a commit and then failed it
    When the gate looks
    Then it says "not merged" and that the work goes back to Jesse
    And "Security result: pass, with one open risk" doesn't count as a pass

  Scenario: A story that isn't a security story skips Vera
    Given a story that says "# Security: no", or an older story with no such line
    When the gate looks
    Then it doesn't ask for Vera's report

  Scenario: The tag can't be switched off on the branch
    Given a story that says "# Security: yes" on main
    When its copy on the feature branch says "# Security: no"
    Then the gate still asks for Vera's report

  Scenario: The gate can't read the story
    Given a linked story the gate can't read on the pull request's newest commit
    When the gate looks
    Then it says "not merged" and that it can't tell whether it's a security story

# Test script
# Every scenario: devops/template/.github/scripts/test-release-gate.sh, one test of the same name each.
