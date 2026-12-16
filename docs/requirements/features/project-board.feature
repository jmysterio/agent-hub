# Status: approved 2026-12-15
# Epic: Agile build process
# Visual: no (Agent Hub has no screens; the board is GitHub's own page)
# Out of scope: issues as story cards, moving stories into a board-only status, any board other than the one I create
# Sensitive (DEVOPS.md list): CI (a new workflow in .github/) and a new secret, PROJECT_BOARD_TOKEN
# Branch: feature/project-board off the open release branch (DEVOPS.md)
# Definition of done: see "Definition of done" in agents/solution-architect.md
# Assumptions: I create the board myself on github.com (Claude sessions can't create or edit GitHub Projects). GitHub's guide says a user-owned project needs a classic personal access token with the project scope for Actions to edit it; I make that token and save it as PROJECT_BOARD_TOKEN. Dan's rulebook (agents/project-manager.md, "Project board") says what the board shows.
# From: my call with Claude on 2026-12-15 ("imagine like a Jira board ... listening to you speak all these things to me is hard for me to keep in my head")
# Why: I want to see every story, its status and the open pull requests in one place instead of holding the spoken brief in my head.

Feature: Project board kept current by Dan
  As the product owner
  I want one GitHub Projects board with every story and open pull request in all my repos, by status
  So that I can see where everything stands at a glance

  Scenario: Every story has a card in the right column
    Given the board "Agent Hub stories" exists with the Status columns Planning, Backlog, Ready to build, In progress, Review ready and Done
    And each repo in Dan's "Projects tracked" table has a docs/requirements/stories.md
    When the board sync runs
    Then each story has exactly one card titled "<project>: <story>"
    And its Status is the one Dan's rulebook gives it
    And its card links to the story's .feature file

  Scenario: Open pull requests are on the board
    Given an open pull request in any tracked repo
    When the board sync runs
    Then the pull request is on the board in Review ready
    And its labels, including needs-approval, visual-change, sensitive-change and urgent, show on the card

  Scenario: Labels on story cards
    Given a story file with a "# Labels:" header line
    When the board sync runs
    Then the card's Flags field shows those labels

  Scenario: Cards move when a status changes
    Given a story whose status changed since the last sync (for example, its pull request merged)
    When the board sync runs
    Then its card moves to the new column
    And the board is the only place its status is kept (agents/project-manager.md, "One home")
    And merged or closed pull requests move to Done

  Scenario: Nothing is deleted
    Given a card whose story file or row is gone
    When the board sync runs
    Then the card is left in place and listed as "missing" in the sync summary, for me to remove

  Scenario: The brief reports changes, not the whole board
    Given the board sync ran this morning
    When Dan writes the morning post
    Then the stories part lists only cards that moved or are new since yesterday, plus what waits on me (Review ready)
    And it links to the board for the rest

  Scenario: Sync runs before the brief
    Given the daily project check runs at 6:05 AM Eastern
    When the morning comes
    Then the board sync has finished before it, and can also be run by hand from the Actions tab

  Scenario: Missing board or token
    Given the board or PROJECT_BOARD_TOKEN is missing or the token can't edit the board
    When the board sync runs
    Then it changes nothing and the morning post says which one is missing

# Test script
# 1. Run the sync by hand from Actions -> expect one card per story row in every stories.md, in the column Dan's rulebook gives.
# 2. Open a draft PR in any tracked repo, run the sync -> expect it in Review ready with its labels.
# 3. Add "# Labels: needs-approval, visual-change" to a test story on a branch, run the sync -> expect Flags to show both.
# 4. Merge a test story into main, run the sync -> expect its card to move from Planning to Ready to build.
# 5. Delete a test story row, run the sync -> expect the card to stay and the summary to list it as missing.
# 6. Next morning -> expect the post's stories part to list only changes and Review ready, with the board link.
# 7. Rename the secret, run the sync -> expect no changes and the post naming the missing token.
