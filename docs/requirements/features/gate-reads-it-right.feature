# Status: approved 2026-12-24
# Epic: Ponytail audit fixes (story 1 of 5)
# Visual: no (Agent Hub has no screens)
# Security: no (reads pull requests; touches nothing on the list in guides/security.md)
# Labels: needs-approval, sensitive-change
# Out of scope: turning real merging on (justin-to-actions); new gate checks; Vera's part of the gate, which already reads only the first result line (security-gate)
# Sensitive (DEVOPS.md list): yes, CI: the release gate script. Waits for the owner's okay.
# Branch: feature/ponytail-audit-fixes off the open release branch (the epic's branch)
# Files: devops/template/.github/scripts/release-gate.sh, devops/template/.github/scripts/test-release-gate.sh
# Merge after: security-agent
# From: the Ponytail audit of Agent Hub, 2026-12-24, findings 1, 2, 7 and 8, each shown with the gate's own fake GitHub; the comments part is Hyma's find on #174 the same night, from reading the code
# Why: the gate can say "would merge" on a build Hyma failed, or on a sensitive change it never saw. Once justin-to-actions is built, the gate merges on its own, so this comes first.
# Okufre's call (a guess, not the owner's): build this before justin-to-actions. That story's "# Merge after:" line now names this epic.
# Okufre's call (a guess): "# Merge after: security-agent" and "ponytail-audit-fixes" name the epics' branches, because today the gate only looks for a branch called feature/<name>. Scenario 5 lets later stories name the story itself. A name with no story file still means a branch called feature/<name>.
# Definition of done: see "Definition of done" in agents/solution-architect.md

Feature: The release gate reads results, files and order right
  As the owner of Agent Hub
  I want the release gate to say "would merge" only when it has really read everything
  So that a failed build or a sensitive change can't slip into a release

  Scenario: A fail that quotes a pass is still a fail
    Given Hyma's newest report on the newest commit says "QA result: fail" on its second line
    And a later line of that report quotes "QA result: pass"
    When the release gate checks the pull request
    Then its comment says "not merged" and that Hyma's newest report isn't a pass

  Scenario: Every changed file and every comment is looked at
    Given a pull request changes more than 100 files
    And the only one on the sensitive list comes after the first 100
    When the release gate checks it
    Then its comment names that file as a sensitive change that waits for me
    And with more than 100 comments, a fail from Hyma or Vera after the first 100 still stops the merge

  Scenario: No file list, no merge
    Given GitHub refuses to give the gate the pull request's changed files
    When the release gate checks it
    Then its comment says "not merged" and that it couldn't read the changed files

  Scenario: A visual pull request that waits only on me sends the email
    Given a pull request that changes a screen passed every other gate check
    And it's labeled needs-approval and visual-change
    When the release gate checks it
    Then it opens one "Ready to merge" issue that says it waits only for my approval

  Scenario: A story can wait on a story inside an epic
    Given a story says "# Merge after: habit-streak"
    And habit-streak's "# Branch:" line names feature/habits
    When the pull request from feature/habits has merged and the gate checks the story
    Then the gate has no merge order complaint
    And before that merge, its comment says the story waits for habit-streak

# Test script
# 1-5. Automated tests of those names in devops/template/.github/scripts/test-release-gate.sh, each seen failing on today's gate first.
