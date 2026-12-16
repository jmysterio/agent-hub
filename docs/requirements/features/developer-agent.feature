# Status: approved 2026-12-15
# Epic: Agile build process
# Visual: no (Agent Hub has no screens)
# Out of scope: changing /start-feature's steps beyond pointing at this agent
# Sensitive (DEVOPS.md list): none (a new markdown rulebook and a Name line in the other agent files)
# Branch: feature/developer-agent off the open release branch (DEVOPS.md)
# Definition of done: see "Definition of done" in agents/solution-architect.md
# Assumptions: Jesse is a thin rulebook, agents/developer.md, that owns /start-feature's build steps and links to DEVOPS.md instead of
#   copying it. Its row word "In progress" takes the place of the old "Building" (see agents/project-manager.md).
#   How Jesse builds (my ask, Dec 15, from superpowers): /start-feature step 5 holds his rules for test first, finding a bug's cause
#   before fixing it, and taking fixes sent back. agents/developer.md links to them instead of copying them.

Feature: Developer agent
  As the product owner
  I want Jesse (developer) to build an approved story on its own feature branch
  So that every build starts the same way and I know who is doing it

  Scenario: Developer starts an approved story
    Given a story on main whose row is not Backlog, In progress or Done
    When Jesse starts it
    Then the story's row in docs/requirements/stories.md says "In progress"
    And the work happens on feature/<story's file name> off the open release branch

  Scenario: Developer opens the pull request and QA checks it
    Given Jesse has built every scenario in the story and his own tests pass
    When Jesse finishes
    Then Jesse opens the pull request into the release branch with the .feature file linked
    And Hyma (QA) checks that pull request in a fresh session; she never opens it
    And Jesse's session, reasoning and notes are not handed to Hyma
    And every scenario has a test Hyma can run, since a scenario without one is marked "not verified"

  Scenario: Jesse never updates saved screenshots
    Given a pull request of Jesse's where the screenshot check is red
    When Jesse looks at the failure
    Then he never makes or updates a saved (baseline) screenshot
    And he fixes the screen if it broke by accident, or hands it to Marie (design) if the story is meant to change it

  Scenario: Every agent file carries its name
    Given the six agent files in agents/
    When I read each one's first lines
    Then each has a "Name:" line (Okufre, Jesse, Hyma, Marie, Justin, Dan) and every file name still says the role

# Test script
# 1. Manual: on a test repo, start a merged story -> expect its row to say "In progress" and a feature/<name> branch off the release branch.
# 2. Manual: finish that build -> expect a PR into the release branch opened by Jesse, then Hyma's check on it.
# 3. Manual: read the six agent files -> expect a "Name:" line in each and no renamed files.
# 4. Manual: on a test PR with a red screenshot check -> expect no saved screenshot changes from Jesse.
