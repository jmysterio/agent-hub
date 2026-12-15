# Status: draft
# Epic: Agile build process
# Visual: no (Agent Hub has no screens)
# Out of scope: Hallmark and UI UX Pro Max (only when I name them, per tools.md); my phone check, which stays mine
# Sensitive (DEVOPS.md list): none (a new markdown rulebook and a header line in the story format)
# Branch: feature/design-agent off the open release branch (DEVOPS.md)
# Definition of done: see "Definition of done" in agents/solution-architect.md
# Assumptions: Marie's rulebook is agents/design.md and uses Impeccable, my one design tool in tools.md. A story is visual when building it
#   would change a file on the repo's visual list (visual_paths in .github/release-gate.json), the same list the release gate uses.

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

# Test script
# 1. Manual: have Okufre write a test story -> expect a "# Visual:" line.
# 2. Manual: build a small visual story in a test branch of an app repo -> expect an Impeccable review from Marie before QA.
# 3. Manual: build a non-visual story -> expect no design step.
