# Status: approved 2026-12-15
# Epic: Agile build process
# Visual: no (Agent Hub has no screens)
# Out of scope: Hallmark and UI UX Pro Max (only when I name them, per tools.md); my phone check, which stays mine
# Sensitive (DEVOPS.md list): none (a new markdown rulebook and a header line in the story format)
# Branch: feature/design-agent off the open release branch (DEVOPS.md)
# Definition of done: see "Definition of done" in agents/solution-architect.md
# Assumptions: Marie's rulebook is agents/design.md and uses Impeccable, my one design tool in tools.md. A story is visual when building it
#   would change a file on the repo's visual list (visual_paths in .github/release-gate.json), the same list the release gate uses.
#   Saved screenshots (my yes, Dec 15): Marie owns the saved (baseline) screenshots the screenshot check compares against. She makes them
#   when a new screen gets a screenshot test and updates them when a story is meant to change a screen. Hyma (QA) confirms the screenshot
#   check passes. Jesse (developer) never makes or updates them, so he can't overwrite a real break and hide it. A pull request with new or
#   updated saved screenshots is a visual change and still waits for my approval.

Feature: Design agent
  As the product owner
  I want Marie (design) to shape and review every visual story with Impeccable
  So that screens follow each project's design file without me catching it on my phone

  Scenario: Okufre tags each story
    Given a new story from Okufre (solution architect)
    When I read its header
    Then it has a "# Visual: yes" or "# Visual: no" line
    And a "# Visual: yes" story also has "# Labels: needs-approval, visual-change"

  Scenario: Visual story goes to Marie
    Given a story tagged "# Visual: yes"
    When Jesse (developer) finishes building it
    Then Marie reviews the screens with Impeccable against the project's DESIGN.md before Hyma (QA) checks it
    And her findings go back to Jesse (developer) to fix

  Scenario: Non-visual story skips Marie
    Given a story tagged "# Visual: no"
    When Jesse (developer) finishes building it
    Then it goes straight to Hyma (QA)

  Scenario: Marie updates the saved screenshots when a screen is meant to change
    Given a story tagged "# Visual: yes" that changes a screen with a screenshot test
    When the screenshot check fails because that screen changed on purpose
    Then Marie reviews the new screen with Impeccable and, if it passes, updates its saved screenshot on the same branch
    And the pull request keeps its needs-approval and visual-change labels, so it still waits for my approval

  Scenario: Marie makes the first saved screenshot for a new screen
    Given a story that adds a screenshot test for a new screen
    When Jesse (developer) finishes building it
    Then Marie makes that screen's saved screenshot after her Impeccable review
    And Hyma (QA) confirms the screenshot check passes before she gives her pass

  Scenario: Only Marie changes saved screenshots
    Given any pull request that adds or changes a saved screenshot
    When I look at who made that change
    Then it was Marie, never Jesse (developer) or Hyma (QA)

# Test script
# 1. Manual: have Okufre write a test story -> expect a "# Visual:" line.
# 2. Manual: build a small visual story in a test branch of an app repo -> expect an Impeccable review from Marie before QA.
# 3. Manual: build a non-visual story -> expect no design step.
# 4. Manual: in a test branch, change one style on purpose -> expect Marie to update that saved screenshot, the check to go green, and the PR to wait for me.
# 5. Manual: add a screenshot test for a new screen -> expect Marie to make its first saved screenshot and Hyma to confirm the check passes.
# 6. Manual: read who changed saved screenshots on recent PRs -> expect Marie only.
