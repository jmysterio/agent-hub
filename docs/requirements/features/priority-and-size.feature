# Status: approved 2026-12-27 (the owner asked on a call to build it in this pull request)
# Epic: none
# Priority: owner to pick
# Size: Small
# Visual: no (Agent Hub has no screens)
# Security: no (rule and story-format wording only: no sign-in, secrets, data or outside services)
# Out of scope: the board sync filling in Priority or Size (the owner fills those on the board), estimating time or cost, reordering priorities.md
# Sensitive (DEVOPS.md list): none
# Branch: feature/priority-and-size off the open release branch (DEVOPS.md)
# Files: agents/solution-architect.md, AGILE-PROCESS.md, tests/priority-and-size.sh
# From: the owner's ask on a call, 2026-12-27 (voice): "one story for Akufre would be to define our priorities and t-shirt size types, like what qualifies for each. I would say P1s are most important, P4s are least important." Priority is how much the owner cares; size is how much building it takes. Easy wins are high priority and small size. Their example: the Obsidian second brain is Extra large but maybe the second or third priority.
# Why: the board gets Priority (P1 to P4) and Size (Small to Extra large) fields, and each needs a meaning so Okufre and the owner stamp stories the same way.
# Owner's call, 2026-12-27: write it to the backlog. Then, the same day (voice): build it in the same pull request.
# Definition of done: see "Definition of done" in agents/solution-architect.md

Feature: What each priority and size means
  As the owner of Agent Hub
  I want P1 to P4 and Small to Extra large written down, with what qualifies for each
  So that Okufre can stamp both on every new story and I can spot the easy wins

  Scenario: The four priorities are written down
    Given Okufre's rulebook
    When I read its priority section
    Then it defines P1 (most important) through P4 (least important), one line each with what qualifies
    And it says the order in priorities.md decides between stories when the definitions alone don't

  Scenario: The four sizes are written down
    Given Okufre's rulebook
    When I read its size section
    Then it defines Small, Medium, Large and Extra large by how much building each takes, one line each with what qualifies
    And Extra large means the work is big enough to be an epic, as the epic rule already says

  Scenario: Priority and size are separate
    Given a story that is big but matters less, like the second brain
    When Okufre stamps it
    Then it can be Extra large and P2 or P3 at the same time
    And an easy win reads as P1 or P2 and Small

  Scenario: Every new story says both
    Given Okufre writes a new story
    When I open its .feature file
    Then its header has a "# Priority:" line and a "# Size:" line
    And either can say "owner to pick" when Okufre can't tell, so the owner fills it in on the board

  Scenario: I can overrule either one
    Given I change a story's Priority or Size on the board
    When Okufre next works on that story
    Then the board's value wins and the story's header is updated to match

# Test script
# 1. The four priorities are written down: automated test "The four priorities are written down" (rulebook text check) -> expect P1 to P4 each with a line, and the priorities.md tiebreak
# 2. The four sizes are written down: automated test "The four sizes are written down" -> expect four size lines and the epic link
# 3. Priority and size are separate: manual: read the size and priority sections side by side -> expect no rule that ties one to the other
# 4. Every new story says both: automated test "Every new story says both" -> expect the story format in agents/solution-architect.md to list "# Priority:" and "# Size:"
# 5. I can overrule either one: manual: change one story's Priority on the board, ask Okufre to work on it -> expect its header to match the board
