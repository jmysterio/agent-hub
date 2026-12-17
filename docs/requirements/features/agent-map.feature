# From issue: #82
# Status: approved 2026-12-16
# Epic: none
# Out of scope: live statuses (a later version), publishing the page on the web, any change to the agent files or AGILE-PROCESS.md
# Sensitive (DEVOPS.md list): none (one new HTML file and a link in the README; no data, no secrets, no CI)
# Branch: feature/agent-map off the open release branch (DEVOPS.md)
# Design first: yes
# Definition of done: see "Definition of done" in agents/solution-architect.md
# Proposed solution: one self-contained file, docs/agent-map.html (no install, no outside files), linked from README.md. Six agent cards and a left-to-right flow of arrows, built with plain HTML and CSS.
# Okufre's calls (guesses, not the owner's): only Okufre, Dan and Justin have agent files today (issue #67), so every card takes its job and model from the team table in AGILE-PROCESS.md section 1, the one place that lists all six. The repo is private, so the page is opened from the laptop copy in a browser, not from a web address.

Feature: One-page visual map of Agent Hub
  As the owner of Agent Hub
  I want one page that shows my six agents and how a feature moves through them
  So that I can see how the process works at a glance, and test the whole agent process on one small feature

  Scenario: Six agent cards
    Given the page is open in a browser
    When I look at the agents part of the page
    Then I see six cards: Dan, Okufre, Jesse, Hyma, Marie and Justin
    And each card shows the agent's name, their job in one line, and the model they run on

  Scenario: Card details match the rulebook
    Given the team table in AGILE-PROCESS.md section 1
    When I compare each card with that agent's row
    Then each card's job and model say the same as the agent's row

  Scenario: A feature's path from issue to main
    Given the page is open in a browser
    When I look at the flow part of the page
    Then arrows lead in this order: an issue, Okufre writes the story, Jesse builds it, Hyma checks it, Justin merges it into the release branch, I sign off on main

  Scenario: Opens with nothing installed
    Given a copy of the repo with no internet connection
    When I open docs/agent-map.html in a browser
    Then the whole page shows, cards and arrows included

  Scenario: Easy to find
    Given the README in the repo
    When I read it
    Then it links to docs/agent-map.html

# Test script
# 1. Six agent cards: automated test "Six agent cards" (a script counts the six named cards and the three lines on each).
#    Manual: open the page -> expect six cards with name, job and model.
# 2. Card details match the rulebook: automated test "Card details match the rulebook" (a script compares each card with the AGILE-PROCESS.md table).
# 3. A feature's path from issue to main: manual: open the page -> expect the six steps joined by arrows in that order.
# 4. Opens with nothing installed: manual: turn off Wi-Fi, open the file from the laptop -> expect the full page.
# 5. Easy to find: automated test "Easy to find" (the README contains the link).
