# Status: approved 2026-12-14
# Epic: Release gate (auto-merge feature PRs into the release branch)
# Out of scope: Kaizen and the portfolio site (no release branches yet); desktop screenshots
# Sensitive (DEVOPS.md list): yes. Fieldnotes AI CI workflow; new test baselines
# Branch: feature/screenshot-checks off the open release branch
# Definition of done: see "Definition of done" in agents/solution-architect.md
# Assumptions: a PR is visual when it changes Fieldnotes AI's src/app/**, src/components/**, any .css file or the design tokens; the list lives in
#   .github/release-gate.json. Screenshots run in the official Playwright Docker image matching the repo's Playwright version, so the browser and
#   fonts are pinned. Baselines are added only after you look at them. Visual PRs wait for you (to be confirmed: I'll ask before building this one).
#   Who makes and updates baselines (Dec 15): Marie (design) only; Hyma (QA) confirms the check passes; Jesse (developer) never does (design-agent.feature).

Feature: Screenshot checks on visual PRs
  As the person who checks every screen on my phone
  I want visual PRs compared against approved iPhone-size screenshots
  So that a layout change never slips in unseen

  Scenario: Visual PR runs the screenshot tests
    Given a Fieldnotes AI PR that changes a file on the visual list
    When CI runs
    Then a "Screenshots" check compares the key screens at iPhone 15 size against the approved baselines

  Scenario: A screen changed
    Given a visual PR whose screen differs from its baseline
    When the screenshot check finishes
    Then the check fails and the run keeps the before, after and difference pictures

  Scenario: Visual PR waits for my phone check
    Given a visual PR where every check passed
    When the gate runs
    Then the PR is not merged
    And the comment says it's a visual PR waiting for my phone check

  Scenario: Non-visual PR skips the screenshot wait
    Given a PR that changes no file on the visual list
    When the gate runs
    Then the visual check passes in the gate's report

# Test script
# 1-2. Manual on a Fieldnotes AI test PR that changes one style -> expect the Screenshots check to fail with the three pictures saved.
# 3-4. Automated tests of those names in test-release-gate.sh.
