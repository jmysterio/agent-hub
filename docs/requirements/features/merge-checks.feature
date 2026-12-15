# Status: draft
# Epic: Agile build process
# Visual: no (Agent Hub has no screens)
# Out of scope: merging anything into main (always mine); changing the existing visual and sensitive waits
# Sensitive (DEVOPS.md list): yes. The release gate script and workflow (CI).
# Branch: feature/merge-checks off the open release branch (DEVOPS.md)
# Definition of done: see "Definition of done" in agents/solution-architect.md
# Assumptions: Jordan's checks are the release gate's existing checks plus three new ones: Hyma passed the story, the daily cap of ten, and the
#   three-stories-per-file limit (Okufre's merge order). The gate already checks a release/* base, green CI, up to date with no conflicts,
#   merge commits, an approved story, a code review comment, listed tests and Dependabot alerts; those stay as they are.
#   Two changes to existing gate checks: the base must be the open release branch (today's), not any release/* branch; and a fix story with
#   "# From issue: #<n>" on an issue without the needs-decision label counts as approved without being on main (the handoff I agreed to).

Feature: Merge checks before a feature reaches the release branch
  As the product owner
  I want a feature merged into the release branch only when Hyma's and Jordan's checks are all green, with Dan told
  So that the release branch only gets work that's been checked, and I hear about it in the morning

  Scenario: All checks green, Jordan merges
    Given Hyma passed the story and every one of Jordan's checks is green
    When Jordan (release manager) runs his checks
    Then Jordan merges the feature into the open release branch with a merge commit, without waiting for me
    And a visual or sensitive change still waits for me

  Scenario: One of Jordan's checks fails
    Given a feature pull request where one of Jordan's checks is red
    When Jordan runs his checks
    Then nothing merges
    And Jordan opens a labeled issue naming the failed check, and the work goes back through the loops

  Scenario: Wrong base branch
    Given a feature pull request into main or into an older release branch
    When Jordan runs his checks
    Then the base check fails and nothing merges

  Scenario: Issue fix story counts as approved
    Given a feature built from a story with "# From issue: #<n>", and issue #<n> has no needs-decision label
    When Jordan runs his checks
    Then the approved-story check passes even though the story isn't on main yet

  Scenario: Dan hears about every pass, fail and merge
    Given Hyma or Jordan passed or failed a story, or Jordan merged a feature, since the last brief
    When Dan (project manager) writes the morning brief
    Then the brief lists each one with its story and project

# Test script
# 1-4. Automated tests of those names in test-release-gate.sh (one per new or changed check).
#      Manual: on a test repo, pass a non-visual PR through Hyma -> expect Jordan's merge commit on the release branch, main untouched.
# 5. Manual: read the next brief after a test pass, a test fail and a merge -> expect all three listed.
