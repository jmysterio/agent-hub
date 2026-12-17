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

# Design: (Marie, 2026-12-17)
# - Interview: not asked live. The owner was away and asked for all of today's stories to be built. The story settles the main questions: a computer page opened from the laptop copy, and the main thing is the path from issue to main, then the six agents. Feel, liked looks and no-gos fall back to guides/design-taste.md (calm and dark first, light mode works too, near-black background, soft gray cards, one quiet warm accent, lots of space). Open for the owner to change at review.
# - One file, docs/agent-map.html: all CSS inside it, no scripts, no web fonts (the system font, with a monospace font only for the small role and model labels), no images, no links out. So it opens the same with the Wi-Fi off.
# - Top to bottom: a big title "Agent Hub", one quiet line "How a feature moves through the six agents", then the flow (the focal point), then the six cards. Lots of space around each part; the page width caps at about 1100 px and sits centered.
# - The flow: six steps in a row, left to right, joined by "→" arrows: "An issue", "Okufre writes the story", "Jesse builds it", "Hyma checks it", "Justin merges it into the release branch", "I sign off on main" (the owner's own words, as in the scenario and the cards' "my"). Each step is a soft gray rounded box. Only the last step ("I sign off on main") gets the warm accent (#fde68a fill, dark text), the same "me" colour as the README charts, because it's the one step that's the owner's. On a narrow window the row stacks top to bottom and the arrows turn to "↓", so nothing runs off the screen.
# - The cards: a heading "The team", then six cards in the team table's order (Okufre, Jesse, Hyma, Marie, Justin, Dan), three across on a laptop, one across on a narrow window. Each card, top to bottom: the name in big type; the role as a small monospace label; the job in one line, the first sentence of the agent's "What it does" in the AGILE-PROCESS.md section 1 table, word for word; then the model as a small monospace label, the table's Model cell word for word. Cards are soft gray on the near-black page, with no accent colour, so the owner's step in the flow stays the only warm thing on the page.
# - Light mode: the browser's light setting swaps to an off-white page with light gray cards and dark text; the accent stays the same.
# - Footer: one small line, "Cards come from the team table in AGILE-PROCESS.md, section 1. Update this page when that table changes."
# - README: under "### 4. Agent map", one line before the chart: "Open docs/agent-map.html in a browser for the one-page version (from your laptop copy; GitHub shows the file's code, not the page)."
# - Not on the visual list (visual_paths is empty), but this is the owner's visual test story, so the pull request carries needs-approval and visual-change and waits for the owner's look.
# - The branch is Jesse's now.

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
