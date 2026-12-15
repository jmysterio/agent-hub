# Status: draft
# Epic: Agile build process
# Visual: no (Agent Hub has no screens)
# Out of scope: changing who merges into main (always me)
# Sensitive (DEVOPS.md list): yes. DEVOPS.md and the app template's DEVOPS.md (hotfix merge-back), and agents/project-manager.md's status rule.
# Branch: feature/build-loops off the open release branch (DEVOPS.md)
# Definition of done: see "Definition of done" in agents/solution-architect.md
# Assumptions on status, fitted to agents/project-manager.md: Planning, Backlog and Ready to build stay. The row word "In progress" replaces
#   "Building" (Jesse sets it). "In review" replaces "Review ready" and becomes a row word Jordan (release manager) sets when the
#   pull request opens. "Done" stays: set when the release reaches main.

Feature: Build loops, retry cap and hotfixes
  As the product owner
  I want failed checks and rejected work to loop back to the right agent, with a limit
  So that work fixes itself where it can and reaches me only when it needs me

  Scenario: Loop 1, a failed check goes back to Jesse (developer)
    Given a build that fails a check from Hyma (QA) or the release gate
    When the check fails
    Then Jesse (developer) gets the failure and fixes it on the same feature branch

  Scenario: Retry cap
    Given Jesse (developer) has made two fixes and the check still fails
    When it fails a third time
    Then the work stops and comes to me with what failed each time

  Scenario: Loop 2, I reject a pull request on GitHub
    Given a pull request waiting for my review
    When I comment with my reason and close it
    Then Okufre (solution architect) gets my reason and updates the story

  Scenario: I reject by voice
    Given a pull request waiting for my review
    When I tell Claude I reject it and why
    Then my reason is posted as a comment on the pull request and Okufre (solution architect) updates the story

  Scenario: Rejection with no reason
    Given I reject a pull request without saying why
    When Claude gets the rejection
    Then Claude asks me why before the story goes back

  Scenario: Story status follows the work
    Given a story that is Ready to build
    When Jesse (developer) starts it, the pull request opens, and the release reaches main
    Then its row says "In progress", then "In review", then "Done"

  Scenario: Hotfix
    Given a bug on main
    When it is fixed
    Then the fix goes on hotfix/<name> off main with a pull request into main that I review
    And after I merge it, main is merged into the open release branch

# Test script
# 1-2. Manual: on a test branch, make a check fail three times -> expect two fixes, then a message to me listing each failure.
# 3-5. Manual: close a test PR with a comment; reject one by voice; reject one with no reason
#      -> expect Okufre to get the reason, a PR comment with my words, and a question asking why.
# 6. Manual: walk a test story through start, PR and release -> expect the three row words in order.
# 7. Manual: run /hotfix on a test repo -> expect hotfix/<name> off main, a PR into main, and main merged into the release branch after.
