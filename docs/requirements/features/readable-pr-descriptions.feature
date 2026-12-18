# Status: approved 2026-12-18 (the owner's voice yes: "Let's just mark them as approved so that Jesse builds them today.")
# Epic: Fewer GitHub minutes
# Visual: no (visual_paths in .github/release-gate.json is empty)
# Labels: needs-approval, sensitive-change
# Out of scope: Justin's release pull request summary (it already has "In plain English"); the release gate's "Tests that actually ran" rule (kept)
# Sensitive (DEVOPS.md list): yes, CI: the app repos' pull request template (devops/template/.github/PULL_REQUEST_TEMPLATE.md) gets the new sections, and Agent Hub gets its own copy (.github/PULL_REQUEST_TEMPLATE.md). Waits for the owner's okay.
# Branch: feature/fewer-github-minutes off the open release branch (the epic's branch)
# Files: devops/template/.github/PULL_REQUEST_TEMPLATE.md, .github/PULL_REQUEST_TEMPLATE.md, agents/developer.md, devops/claude-global/commands/start-feature.md, tests/readable-pr-descriptions.sh
# Merge after: none
# From: the owner's voice call, 2026-12-18: "I'm fine with larger PRs, as long as the changes are explained on the PR in a way that I can easily digest them." Then, on Claude's idea of a "what changes for you" section and one line per story with a risk level: "I like those ideas."
# Why: bigger pull requests (one per epic) are only fine if I can read them fast and know where to slow down.
# Okufre's calls (guesses, not the owner's words): the risk levels mean: low = words or docs only; medium = changes how an agent works or what a script does; high = CI, secrets, money, deleting anything, or main. The highest story sets the pull request's risk.
# Definition of done: see "Definition of done" in agents/solution-architect.md

Feature: Pull request descriptions I can digest
  As the owner of Agent Hub
  I want every build pull request to start with what changes for me, then one line per story with a risk level
  So that I can review a bigger pull request quickly and know where to slow down

  Scenario: It opens with what changes for me
    Given the pull request template
    When I open it
    Then its first section is "What changes for you", in plain English, a few short bullets

  Scenario: One line per story
    Given the pull request template
    When I read its "Stories" section
    Then it asks for one line per story: the story's link, its commit, what to look at, and its risk (low, medium or high)

  Scenario: The risk levels are explained
    Given the pull request template
    When I read it
    Then it says what low, medium and high mean
    And that the highest story sets the pull request's risk

  Scenario: Jesse fills it in
    Given agents/developer.md and /start-feature step 6
    When I read how he writes the pull request description
    Then it says he follows the template, "What changes for you" first

  Scenario: The gate's sections stay
    Given the pull request template
    When I read it
    Then it still has "Tests that actually ran" and "Sensitive changes"

# Test script
# 1-5: automated tests of those names in tests/readable-pr-descriptions.sh (both templates, developer.md, start-feature.md).
