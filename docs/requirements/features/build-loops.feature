# Status: draft
# Epic: Agile build process
# Visual: no (Agent Hub has no screens)
# Out of scope: changing who merges into main (always me)
# Sensitive (DEVOPS.md list): yes. DEVOPS.md and the app template's DEVOPS.md (hotfix merge-back), and agents/project-manager.md's status rule.
# Branch: feature/build-loops off the open release branch (DEVOPS.md)
# Definition of done: see "Definition of done" in agents/solution-architect.md
# Assumptions on status (my yes, Dec 15), as in agents/project-manager.md: six statuses, Planning, Backlog, Ready to build, In progress,
#   Review ready and Done. The row word "In progress" replaces "Building" (Jesse sets it). Review ready comes from the open pull request.
#   "Done" is set when the release reaches main. There is no "In review".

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
    Then it shows In progress, then Review ready, then Done

  Scenario: An urgent bug goes on the board
    Given a bug that needs fixing now
    When Okufre (solution architect) or I write its story
    Then the story and its issue carry the labels "bug" and "urgent", and it shows on the board like any story

  Scenario: The fast lane
    Given an urgent story and other Ready to build stories
    When Jesse (developer) picks the next story
    Then he picks the urgent one first, whatever priorities.md says, and it doesn't count toward the daily cap of ten
    And Jesse opens the pull request, Hyma (QA) checks it in a fresh context with real test runs, and Jordan's checks must be green

  Scenario: Urgent bug that isn't live yet
    Given an urgent bug that is only on the open release branch
    When it is fixed
    Then the fix goes on feature/<name> off the release branch, and Jordan (release manager) merges it when every check passes

  Scenario: Hotfix for a live bug
    Given an urgent bug on main
    When it is fixed
    Then the fix goes on hotfix/<name> off main with a pull request into main that I review and merge
    And Jordan never merges it and nobody pushes to main
    And after I merge it, main is merged into the open release branch

  Scenario: Dan reports urgent work first
    Given an open story, issue or pull request labeled "urgent"
    When Dan (project manager) writes the morning brief
    Then it lists each urgent item first, with its project and where it stands

# Test script
# 1-2. Manual: on a test branch, make a check fail three times -> expect two fixes, then a message to me listing each failure.
# 3-5. Manual: close a test PR with a comment; reject one by voice; reject one with no reason
#      -> expect Okufre to get the reason, a PR comment with my words, and a question asking why.
# 6. Manual: walk a test story through start, PR and release -> expect the three row words in order.
# 7. Manual: label a test story "bug" and "urgent" -> expect it on the board, picked before the priorities.md order, and not counted in the cap.
# 8. Manual: fix an urgent bug that's only on the release branch -> expect feature/<name> off it, merged by Jordan on green.
# 9. Manual: run /hotfix on a test repo -> expect hotfix/<name> off main, a PR into main that only I merge, and main merged into the release branch after.
# 10. Manual: run the morning brief with an open urgent story -> expect it listed first.
