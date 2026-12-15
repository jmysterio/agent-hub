# Status: approved 2026-12-15
# Epic: Agile build process
# Visual: no (Agent Hub has no screens)
# Out of scope: diagrams in the app repos
# Sensitive (DEVOPS.md list): none (README only)
# Branch: feature/process-diagram off the open release branch (DEVOPS.md)
# Definition of done: see "Definition of done" in agents/solution-architect.md
# Assumptions: a Mermaid flowchart, which GitHub draws on its own. Build it after the agent stories, so it shows what exists.

Feature: Process diagram in the README
  As the product owner
  I want one picture of how an idea becomes a release
  So that I can see every agent and loop at a glance

  Scenario: Diagram shows the whole flow
    Given the Agent Hub README on GitHub
    When I open it
    Then I see a drawn diagram from intent to main, with Okufre (solution architect), Marie (design), Jesse (developer), Hyma (QA), Justin (release manager) and Dan (project manager)

  Scenario: Diagram shows the loops and limits
    Given the diagram
    When I read it
    Then it shows a failed check going back to Jesse (developer), a rejected pull request going back to Okufre (solution architect), the two-fix cap that comes to me, and the hotfix path off main

# Test script
# 1-2. Manual: open README.md on GitHub (phone and laptop) -> expect the diagram drawn, not code, with every agent, both loops, the cap and the hotfix path.
