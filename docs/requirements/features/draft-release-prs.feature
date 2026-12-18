# Status: approved 2026-12-18 (the owner's voice yes: "Let's just mark them as approved so that Jesse builds them today.", and this story's idea on the 7:50 AM call)
# Epic: Fewer GitHub minutes
# Visual: no (visual_paths in .github/release-gate.json is empty)
# Labels: needs-approval, sensitive-change
# Out of scope: who merges the release (always the owner); hotfix pull requests into main (they open ready, they're urgent)
# Sensitive (DEVOPS.md list): yes, CI: the release gate script opens the release pull request as a draft. Waits for the owner's okay.
# Branch: feature/fewer-github-minutes off the open release branch (the epic's branch)
# Files: devops/template/.github/scripts/release-gate.sh, devops/template/.github/scripts/test-release-gate.sh, agents/release-manager.md, AGILE-PROCESS.md, tests/draft-release-prs.sh
# Merge after: checks-only-when-they-count.feature (same epic: drafts need the checks to skip them)
# From: the owner's voice call, 2026-12-18, 7:50 AM: "maybe release branches should be opened as drafts as well until I'm done adding stuff into them so that those checks don't keep running time and time again as well."
# Why: every feature merged into the release branch used to start the release pull request's checks again.
# Okufre's calls (guesses, not the owner's words): the release pull request into main opens as a draft, whether the gate or Justin opens it; I mark it ready when I'm done adding to it, and that runs its checks once (the full ones too, see checks-only-when-they-count.feature); then I merge it, as always.
# Definition of done: see "Definition of done" in agents/solution-architect.md

Feature: Release pull requests stay drafts until I'm done adding to them
  As the owner of Agent Hub
  I want the release pull request into main to open as a draft
  So that its checks run once, when I mark it ready, not after every feature merges

  Scenario: The gate opens the release pull request as a draft
    Given the first feature merges into a release branch
    When the release gate opens the release pull request into main
    Then it opens as a draft

  Scenario: Justin opens it as a draft too
    Given Justin opens a release pull request by hand
    When I read agents/release-manager.md
    Then it says he opens it as a draft, and only I mark it ready and merge it

  Scenario: I mark it ready when I'm done adding
    Given AGILE-PROCESS.md section 7
    When I read how a release reaches main
    Then it says I mark the draft ready when I'm done adding to it, which runs its checks once, then I merge it

# Test script
# 1: automated test "The release PR opens as a draft" in devops/template/.github/scripts/test-release-gate.sh.
# 2-3: automated tests of those names in tests/draft-release-prs.sh.
