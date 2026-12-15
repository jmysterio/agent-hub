# Status: approved 2026-12-14
# Epic: Release gate (auto-merge feature PRs into the release branch)
# Out of scope: changing what Ponytail checks; judging how good a review was
# Sensitive (DEVOPS.md list): yes. The release gate workflow (CI)
# Branch: feature/proof-of-reviews off the open release branch
# Definition of done: see "Definition of done" in agents/solution-architect.md
# Assumptions: /ponytail-review runs before the PR opens and its comment goes up right after, so a long review doesn't miss the 5-minute look.
#   The comment must be written by you (the repo owner's account), so a bot or someone else can't post it. A Claude session without Ponytail
#   (like the cloud one) can't pass this check, so its PRs wait for you.

Feature: Proof of reviews
  As the person who owns every release
  I want proof on the PR that /ponytail-review ran on the final code and that tests really ran
  So that "reviewed" and "tested" are facts on the page, not claims

  Scenario: Ponytail comment names the latest commit
    Given a PR comment by the repo owner that starts "Ponytail review:" and names the PR's latest commit SHA
    When the gate runs
    Then the review check passes in the gate's report

  Scenario: No Ponytail comment, or it names an older commit
    Given the PR has no "Ponytail review:" comment, or it names a commit that isn't the latest
    When the gate runs
    Then the PR is not merged
    And the comment says to run /ponytail-review on the latest commit and post its comment

  Scenario: Tests section is blank or a placeholder
    Given the PR's "Tests that actually ran" section is empty, a bare dash or the template's hint
    When the gate runs
    Then the PR is not merged
    And the comment says to list the commands that ran and their results

  Scenario: Workflow tells Claude to post both
    Given the stories are built
    When I read /start-feature, /end-session, /hotfix, the PR template and tools.md
    Then they say to run /ponytail-review, post its "Ponytail review:" comment with what it found, fixed (with commit links), declined and the reviewed SHA
    And they say to use superpowers verification-before-completion before filling in "Tests that actually ran"

# Test script
# 1-3. Automated tests of those names in test-release-gate.sh, with recorded comment and PR body answers.
# 4. Manual: read the files -> expect the steps.
