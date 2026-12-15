# Status: draft
# Epic: Agile build process
# Visual: no (Agent Hub has no screens)
# Out of scope: changing /start-feature's steps beyond pointing at this agent
# Sensitive (DEVOPS.md list): none (a new markdown rulebook and a Name line in the other agent files)
# Branch: feature/developer-agent off the open release branch (DEVOPS.md)
# Definition of done: see "Definition of done" in agents/solution-architect.md
# Assumptions: Jesse is a thin rulebook, agents/developer.md, that owns /start-feature's build steps and links to DEVOPS.md instead of
#   copying it. Its row word "In progress" takes the place of today's "Building" (see build-loops.feature).

Feature: Developer agent
  As the product owner
  I want Jesse (developer) to build an approved story on its own feature branch
  So that every build starts the same way and I know who is doing it

  Scenario: Developer starts an approved story
    Given a story on main whose row is not Backlog, In progress or Done
    When Jesse starts it
    Then the story's row in docs/requirements/stories.md says "In progress"
    And the work happens on feature/<story's file name> off the open release branch

  Scenario: Developer hands finished work to QA
    Given Jesse has built every scenario in the story
    When Jesse finishes
    Then Jesse hands the branch to Hyma (QA) before any pull request opens

  Scenario: Every agent file carries its name
    Given the six agent files in agents/
    When I read each one's first lines
    Then each has a "Name:" line (Okufre, Jesse, Hyma, Marie, Jordan, Dan) and every file name still says the role

# Test script
# 1. Manual: on a test repo, start a merged story -> expect its row to say "In progress" and a feature/<name> branch off the release branch.
# 2. Manual: finish that build -> expect the hand-off to QA in the session, with no PR yet.
# 3. Manual: read the six agent files -> expect a "Name:" line in each and no renamed files.
