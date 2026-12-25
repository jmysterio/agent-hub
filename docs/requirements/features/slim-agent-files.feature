# Status: approved 2026-12-24
# Epic: none
# Visual: no (Agent Hub has no screens)
# Security: no (words, layout and one test; nothing on the list in guides/security.md)
# Out of scope: splitting Dan's rulebook by job (drafted and measured 2026-12-25: it saves the morning check little more); changing any other agent's rulebook; a check that fails when a file is too big; renaming files to ICM's names
# Sensitive (DEVOPS.md list): none
# Branch: feature/slim-agent-files off the open release branch (DEVOPS.md)
# Files: agents/project-manager.md, guides/project-manager/changelog.md (new), guides/agent-files.md (new), guides/playbook.md, README.md, AGILE-PROCESS.md, docs/lessons-board.md, tests/build-loops.sh, tests/slim-agent-files.sh (new)
# Merge after: none
# From: the owner in the project chat, 2026-12-24: "Move Dan's changelog and fix the retry cap." and "Lets also add this as a lesson so that future agents introduced will be structured the same if they get too big and just generally follow the recomendations from ICM."
# Why: about a fifth of Dan's rulebook is history that every job reads, and nothing says what to do when an agent's file gets too big.
# Okufre's calls (guesses, not the owner's words): the size guide is about 8,000 tokens for what one job reads from the agent's own files. That number is ICM's and hasn't been tested against others, so it's a reason to look, never a failed check. The guide leaves out two ICM ideas that clash with Agent Hub: one agent doing everything, and status kept in folders. Dan looks at size at the agent review and only suggests.
# Built early: pull request 188 already holds most of this. It was opened without a story, and the owner chose "Write a story first". It stays a draft until this story is on main; tests/slim-agent-files.sh is still to write.
# Definition of done: see "Definition of done" in agents/solution-architect.md

Feature: Agent files stay small
  As the owner of Agent Hub
  I want each agent to read only what its job needs, and a guide for when a rulebook gets too big
  So that Dan stops reading his own history and new agents start out well laid out

  Scenario: Dan's history is out of his rulebook
    Given Dan's rulebook had its whole changelog in it
    When I read agents/project-manager.md
    Then its Changelog section only points to guides/project-manager/changelog.md
    And that file has every entry the rulebook had, word for word

  Scenario: The noon check gives Jesse three fixes
    Given the retry cap is three fixes
    When I read the Noon story check in agents/project-manager.md
    Then it says the three-fix retry cap, and "two-retry" is nowhere in Dan's rulebook

  Scenario: A new agent follows one guide
    Given someone is adding an agent
    When they read README.md or the team section of AGILE-PROCESS.md
    Then it sends them to guides/agent-files.md
    And the guide says every job names what it reads, what it does, what it leaves behind and the one check that ends it
    And it says which ICM ideas Agent Hub doesn't take

  Scenario: A rulebook gets too big
    Given a job that reads more than the guide's size from its agent's own files
    When I read guides/agent-files.md
    Then it gives the steps in order: move the history out, cut copies, then split by job only when its jobs need different parts
    And it says to stop as soon as the files are small enough
    And it says a split is a draft for my yes
    And guides/playbook.md has the lesson from Dan's rulebook, which points to the guide

  Scenario: Dan looks at size at the agent review
    Given the every-other-Saturday agent review
    When I read Agent review in agents/project-manager.md
    Then it says Dan suggests the guide's next step for any agent over that size, as a draft for my yes

# Test script
# 1-5. Automated tests of those names in tests/slim-agent-files.sh. Scenario 1 compares the entries with the rulebook as it was at commit ebfa3b1, or says "not verified" when that commit isn't in the checkout.
# Manual, after main: the next morning post looks the same as before.
