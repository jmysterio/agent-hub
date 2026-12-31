# Status: approved 2026-12-28
# Epic: none
# From issue: #139, #166
# Priority: P2
# Size: Medium
# Visual: no (Agent Hub has no screens)
# Security: yes (it lets two kinds of pull request skip some of the release gate's checks)
# Labels: needs-approval, sensitive-change
# Out of scope: reverts into main (those stay mine to merge); any other kind of pull request; the gate's automatic merge (github-auto-merge.feature)
# Sensitive (DEVOPS.md list): yes, CI: the release gate. Waits for the owner's okay.
# Branch: feature/gate-exceptions off the open release branch (DEVOPS.md)
# Files: devops/template/.github/scripts/release-gate.sh, devops/template/.github/scripts/test-release-gate.sh, agents/release-manager.md, AGILE-PROCESS.md
# Merge after: hyma-on-release, release-pr-on-hand-merge
# From: issues #139 (the owner by voice, 2026-12-17: "Justin should be able to merge a revert pull request if I've already requested it.") and #166 (Justin, 2026-12-19). The owner's yes to writing it, 2026-12-28: "yes to all your 5 questions."
# Why: the gate asks both kinds for things they can't have, like an approved story, so they always stop.
# Proposed solution: the gate knows these two kinds by what they change, not only by a label.
# Okufre's call (a guess, not the owner's): a revert counts as asked for when its description has a line "Requested by the owner:" with the date and a link to the request or the owner's words.
# Okufre's call (a guess): the gate also checks that the revert only undoes a pull request merged into the same release branch, so nothing new can ride along.
# Okufre's call (a guess): a lessons pull request still needs its code review, as #166 suggests.
# Definition of done: see "Definition of done" in agents/solution-architect.md

Feature: The release gate lets requested reverts and lessons-only pull requests through
  As the owner of Agent Hub
  I want the gate to know a revert I asked for and a pull request that only adds lessons
  So that they don't wait for a story and checks they can never have

  Scenario: A revert I asked for goes through
    Given a pull request into the release branch that only undoes a pull request merged there
    And its description says I asked for it, with the date and where
    When the release gate checks it
    Then it doesn't ask for a story, a code review or Hyma's pass
    And it still needs green GitHub checks, no conflicts and to be up to date with the release branch

  Scenario: A revert nobody asked for waits
    Given a revert with no "Requested by the owner:" line
    When the release gate checks it
    Then it isn't merged, and the comment names the missing line

  Scenario: A revert with extra changes is new work
    Given a revert that also changes something the first pull request didn't
    When the release gate checks it
    Then it gets every usual check

  Scenario: A lessons-only pull request goes through
    Given a pull request labeled lessons that only changes lines under Lessons headings in agents/ or guides/playbook.md
    When the release gate checks it
    Then it doesn't ask for a story or Hyma's pass
    And it still needs its code review and green GitHub checks

  Scenario: A lessons label can't hide other changes
    Given a pull request labeled lessons that changes any other line
    When the release gate checks it
    Then it gets every usual check, and the comment names the file that isn't lessons

  Scenario: The rulebooks say the same
    Given agents/release-manager.md and AGILE-PROCESS.md
    When I read how reverts and lessons are merged
    Then they list the same checks the gate asks for

# Test script
# 1-5. Automated tests of those names in test-release-gate.sh, with fake pull requests.
# 6. The rulebooks say the same: automated test of that name: a script finds both rules in both files.
