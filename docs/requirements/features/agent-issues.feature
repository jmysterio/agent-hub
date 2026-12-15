# Status: draft
# Epic: Agile build process
# Visual: no (Agent Hub has no screens)
# Out of scope: fixing the issues (each fix becomes a story or a small fix as usual); GitHub Projects boards
# Sensitive (DEVOPS.md list): none (agents use gh with the access they already have; three new labels per repo)
# Branch: feature/agent-issues off the open release branch (DEVOPS.md)
# Definition of done: see "Definition of done" in agents/solution-architect.md
# Assumptions: three labels in each repo, to check: "bug" (a defect, or a story that never got resolved), "process" (a gap in how the agents
#   work) and "design" (a design finding left for later). The issue body names the agent that opened it and links the story, PR or check.
#   The bi-weekly agent review is the every-other-Saturday review starting 2026-12-19.

Feature: Agents file labeled GitHub issues
  As the product owner
  I want gaps, bugs and loose ends found during the build week to become GitHub issues
  So that nothing found by an agent gets lost between sessions

  Scenario: An agent opens a labeled issue
    Given Hyma (QA), Jesse (developer), Marie (design) or Jordan (release manager) finds a bug, a gap or an update that won't be fixed in the current work
    When the agent records it
    Then a GitHub issue opens in that repo with one of the labels "bug", "process" or "design", naming the agent and linking where it was found

  Scenario: Unresolved story becomes a bug
    Given a story that came back to me after the two-fix cap, or a rejected PR that was never reworked
    When Jordan (release manager) closes out the release
    Then a "bug" issue opens that links the story's .feature file

  Scenario: Dan keeps issues on the backlog
    Given open issues with any of the three labels
    When Dan (project manager) writes the morning post
    Then the backlog line counts open issues per project and label

  Scenario: Bi-weekly agent review pulls the issues
    Given issues labeled "bug", "process" or "design" opened in the last two weeks
    When the every-other-Saturday agent review runs
    Then it lists each one with its repo, label and the agent that opened it

# Test script
# 1-2. Manual: in a test repo, have an agent record a gap, and leave a story stuck past the cap -> expect labeled issues naming the agent and linking the source.
# 3. Manual: run the morning check with open labeled issues -> expect the backlog counts.
# 4. Manual: run the agent review -> expect the two-week list.
