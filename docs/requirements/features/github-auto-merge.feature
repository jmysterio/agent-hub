# Status: draft
# Epic: Release gate
# Priority: P2
# Size: Medium
# Visual: no (Agent Hub has no screens)
# Security: yes (it's about what may merge without the owner)
# Labels: needs-approval, sensitive-change
# Out of scope: GitHub's own paid auto-merge (the owner won't pay for it, 2026-12-15, issue #62); anything into main (always the owner's); merging what waits on the owner's approval
# Sensitive (DEVOPS.md list): yes, CI: the release gate's script and workflow.
# Branch: feature/github-auto-merge off the open release branch (DEVOPS.md)
# Files: devops/template/.github/scripts/release-gate.sh, devops/template/.github/scripts/test-release-gate.sh, .github/workflows/release-gate.yml, agents/release-manager.md
# Merge after: hyma-on-release, release-pr-on-hand-merge
# From: the owner, 2026-12-28: "Github auto merge I think is in...but feature pr's almost never have all green so I think we would need to test and refactor that functionality."
# Why: the gate can merge by itself, but almost never gets to, so the owner still merges by hand.
# Rewritten 2026-12-28. The first version, about GitHub's paid auto-merge, is in this file's git history.
# What exists (checked 2026-12-28): the release gate merges a feature pull request in Agent Hub when every check passes (justin-to-actions, #177 and #185, live since 2026-12-24).
#   Of the five build pull requests merged there since, the gate merged one (#188). The owner merged #192, #194, #196 and #209 by hand; all four carried needs-approval.
#   In the dashboard the gate is on dry run (.github/release-gate.json), so it merges nothing. The owner merged all six of its 2026-12-27 builds.
# What stopped it, from the gate's comments on #177, #178, #192, #207 and #209:
#   it looked before the code review, Vera's or Hyma's report was posted; the story wasn't on main yet; the change was sensitive, so it waited for the owner; another story had to merge first.
# Needs refinement before it's ready. Questions for the owner:
#   1. Once Hyma moves to the release (hyma-on-release), look again: does the gate still come up red, and for which reason?
#   2. Which sensitive changes, if any, may merge without the owner? Today every .github/ change waits.
#   3. When does the dashboard's gate come off dry run?
# Definition of done: see "Definition of done" in agents/solution-architect.md

Feature: The gate's automatic merge works on real pull requests
  As the owner of Agent Hub
  I want a feature pull request that's really finished to merge by itself
  So that I only step in for the ones that need my decision

  # First ideas, not final: they get settled once the questions above are answered.

  Scenario: A report that arrives late doesn't leave it red
    Given a feature pull request where only a review or a report was missing when the gate looked
    When that review or report is posted
    Then the gate looks again by itself and merges it if everything passes

  Scenario: Waiting isn't shown as failing
    Given a feature pull request that only waits for something, like my approval or another story
    When the gate looks at it
    Then I can tell at a glance that it's waiting and for what, not that something broke
