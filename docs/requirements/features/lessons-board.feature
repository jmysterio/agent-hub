# Status: approved 2026-12-16
# Epic: none
# Out of scope: live updates straight from GitHub, a web address, paid services or a hosted dashboard, Dan's daily Lessons line (already in the daily-lessons rule change), changing or deleting any lesson
# Sensitive (DEVOPS.md list): none (one plain script outside .github/, one new page, a README section; no CI, no secrets, no data)
# Branch: feature/lessons-board off the open release branch (DEVOPS.md)
# Design first: yes
# Definition of done: see "Definition of done" in agents/solution-architect.md
# Proposed solution: a plain Python script, scripts/lessons-board.py (no Claude, nothing to install, no internet), reads the Lessons section of every rulebook in agents/ and the lessons in guides/playbook.md, and writes docs/lessons-board.md: a flow chart in Mermaid (GitHub draws it for free) and a table with one row per agent. The README shows the same flow chart and links to the board. Justin runs the script when he closes out a release (agents/release-manager.md, job 5), so the board lands with each release.
# Design: (Marie, 2026-12-17)
# - Interview: not asked live. The owner was away and asked for all of today's stories to be built; the story already settles the main questions (a GitHub page, read on phone or computer; the main thing is the flow chart, then the table). Feel, liked looks and no-gos fall back to guides/design-taste.md (calm, few elements, one quiet warm accent). Open for the owner to change at review.
# - README: a new graphic "### 5. Lessons board" after "### 4. Agent map", in the same style as the others: one short line on what it shows, a Mermaid flowchart, then the link "See the lessons board: docs/lessons-board.md".
# - Chart: flowchart TD (top to bottom), so it reads on a phone without sideways scrolling. Four boxes in order, each with one emoji like the README's other charts:
#     ⚠️ Something goes wrong<br/>(a check fails, a retry, a rejected pull request, a process miss)
#     ✍️ The agent writes a lesson<br/>(dated, in its rulebook or the playbook)
#     ☀️ Dan reads it in the morning post<br/>(and flags repeats)
#     🗓️ Saturday review<br/>trims the lessons, lasting ones become rules
#   Plain arrows between them, and one dotted arrow from the review back to the first box labeled "fewer repeats". Only the review box gets the README's warm "me" style (fill #fde68a), since that's where the owner decides; every other box stays plain so GitHub's light or dark theme colors it.
# - docs/lessons-board.md: a title, one line saying it's built by scripts/lessons-board.py and when (date of the newest lesson, not today's date, so a rerun changes nothing), the same chart, then the table.
# - Table, in team order (Dan, Okufre, Jesse, Hyma, Marie, Justin): Agent | Role | Lessons | Repeats | Newest lesson. Dates in YYYY-MM-DD. A row with no lessons shows 0 and "none yet".
# - Repeats stand out with one quiet mark, not color (a GitHub table can't be colored and the taste guide keeps the accent quiet): the agent's name and the Repeats count in bold, with "⟲" after the count. Rows with no repeats stay plain.
# - Under the table, one line: lessons in the playbook that don't start with an agent's name, counted as "Not signed: N", so nothing is silently dropped.
# - The branch is Jesse's now.
# Okufre's calls (guesses, not the owner's): a lesson that repeats an earlier one ends its title with "(repeat)", which is what the board counts, because a script can't judge sameness on its own and Dan already flags repeats in the morning post. Jesse, Hyma and Marie are counted from playbook lessons whose title starts with their name, until they have rulebooks. Asked on a call (2026-12-16) to be its own thing, separate from the one-page agent map.

Feature: Lessons board: see how the agents learn from their misses
  As the owner of Agent Hub
  I want one picture of how a miss becomes a lesson, and a count of each agent's lessons and repeats
  So that I can see at a glance how my agents are tracking their mistakes and whether the same ones keep coming back

  Scenario: The learning loop in a picture
    Given the README in the repo
    When I open it on GitHub
    Then I see a flow chart with these steps in order: something goes wrong (a check fails, a retry, a rejected pull request, a process miss), the agent writes a lesson, Dan reads it in the morning post, the Saturday review trims the lessons and turns lasting ones into rules
    And a link under it opens docs/lessons-board.md

  Scenario: Lessons per agent
    Given the rulebooks in agents/ and the lessons in guides/playbook.md
    When I open docs/lessons-board.md
    Then I see one row each for Dan, Okufre, Jesse, Hyma, Marie and Justin
    And each row shows how many lessons that agent has and the date of the newest one

  Scenario: Repeats stand out
    Given a lesson whose title ends with "(repeat)"
    When the board is built
    Then that agent's row counts it under Repeats
    And the row is marked so it stands out from rows with no repeats

  Scenario: Builds with nothing extra
    Given a copy of the repo with no internet connection
    When I run python3 scripts/lessons-board.py
    Then docs/lessons-board.md is written with the flow chart and the table
    And running it again with no new lessons leaves the file unchanged

  Scenario: Kept current with each release
    Given Justin is closing out a release (job 5)
    When he marks its stories Done
    Then he also runs the script, and the updated board goes in on the release branch with the release

# Test script
# 1. The learning loop in a picture: automated test "The learning loop in a picture" (the README holds the Mermaid flow with the four steps in order and the link). Manual: open the README on GitHub -> expect the drawn chart and a working link.
# 2. Lessons per agent: automated test "Lessons per agent" (a sample rulebook and playbook with known lessons -> expect six rows with the right counts and newest dates).
# 3. Repeats stand out: automated test "Repeats stand out" (a sample lesson titled with "(repeat)" -> expect the Repeats count and the mark on that row).
# 4. Builds with nothing extra: automated test "Builds with nothing extra" (run the script twice -> expect the same file both times, with no network calls). Manual: Wi-Fi off, run the script -> expect the board written.
# 5. Kept current with each release: manual: read job 5 in agents/release-manager.md -> expect the step to run the script and commit the board on the release branch.
