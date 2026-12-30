# Status: approved 2026-12-28
# Epic: none
# Priority: P3
# Size: Small
# Visual: no (Agent Hub has no screens; this changes Marie's rules and the style library guide)
# Out of scope: changing any repo's own design file; picking a winner for me; installing Agent Hub in other repos (that waits for my "Agent Hub is finalized" call)
# Sensitive (DEVOPS.md list): none (docs and one shell test only)
# Branch: feature/marie-design-rule-clashes off the open release branch (DEVOPS.md)
# Files: agents/design.md, guides/style-library.md, tests/design-rule-clashes.sh
# Merge after: marie-style-library (this story changes the style library that story adds)
# From: my voice call, 2026-12-17 ("Let's make that a backlog story"), after I asked whether Marie's design rules should beat a repo's own design rules when Agent Hub goes into a new repo
# Why: A repo with its own look (like Kaizen's) shouldn't get steamrolled by Marie's defaults, and nothing should get overwritten without me knowing.
# Owner's call, 2026-12-28: "yes to all your 5 questions." It moves from the backlog to ready.
# Definition of done: see "Definition of done" in agents/solution-architect.md
# Tests: tests/design-rule-clashes.sh
#
# Okufre's calls (my guesses, not the owner's words):
# - "A repo's own design rules" means its DESIGN.md and PRODUCT.md at the repo root, the files Marie already reads first.
# - Marie flags a clash in her findings or design-first block and asks me once, as a question with the two options; she never edits the repo's design file herself.
# - My answer for that repo is written into the repo's DESIGN.md by a normal pull request, so she doesn't ask the same question again.

Feature: Repo design rules win, and Marie flags every clash
  As the product owner with apps that may each have their own look
  I want Marie's style library and design rules to be the default, a repo's own design rules to win, and every clash to come to me
  So that no app gets pushed into a look I didn't choose, and nothing is overwritten quietly

  Scenario: A repo with no design file gets Marie's defaults
    Given a repo has no DESIGN.md
    When Marie reads her rulebook, agents/design.md
    Then it tells her to use guides/style-library.md's design rules and guides/design-taste.md as that repo's rules

  Scenario: A repo's own design file wins
    Given a repo's DESIGN.md says something Marie's design rules don't, like a light cream page
    When Marie designs or reviews a screen in that repo
    Then her rulebook tells her to follow the repo's DESIGN.md on that point
    And the "Design rules" section of guides/style-library.md says a repo's own design file wins over it

  Scenario: Marie flags a clash and asks me
    Given a repo's DESIGN.md goes against one of Marie's design rules, like using the brand color for Delete
    When Marie's design-first block or review touches that point
    Then her rulebook tells her to name the clash, the repo's rule and her rule, and ask me which one that repo should keep
    And she changes nothing about that point until I answer

  Scenario: My answer is kept so she doesn't ask twice
    Given I answered a clash for a repo
    When Marie's rulebook says what happens next
    Then it says my answer goes into that repo's DESIGN.md in a pull request, in my words
    And she doesn't ask about the same clash in that repo again

# Test script
# 1. A repo with no design file gets Marie's defaults: tests/design-rule-clashes.sh checks agents/design.md names guides/style-library.md and guides/design-taste.md as the defaults when there's no DESIGN.md.
# 2. A repo's own design file wins: tests/design-rule-clashes.sh checks agents/design.md and the "Design rules" section of guides/style-library.md both say the repo's DESIGN.md wins.
# 3. Marie flags a clash and asks me: tests/design-rule-clashes.sh checks agents/design.md has the clash rule (name it, ask me, change nothing until I answer).
#    Manual: in a practice repo, put "Delete buttons use the brand color" in DESIGN.md and ask Marie to review a delete screen -> expect one question naming both rules, and no change.
# 4. My answer is kept so she doesn't ask twice: tests/design-rule-clashes.sh checks agents/design.md says the answer goes into the repo's DESIGN.md by pull request.
