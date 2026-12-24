# Status: approved 2026-12-23
# Epic: none
# Visual: no (visual_paths in .github/release-gate.json is empty)
# Labels: needs-approval, sensitive-change
# Out of scope: rollback summaries (job 9; Justin still writes one on Sonnet when I ask for a rollback); Fitness Tracker, Fieldnotes and other private repos (no free GitHub minutes until Jan 1, and their gates stay as they are); GitHub's paid auto-merge; merging a release pull request into main (always mine); changing what the gate checks
# Sensitive (DEVOPS.md list): yes, CI: .github/release-gate.json, .github/workflows/ and devops/template/.github/scripts/release-gate.sh. Waits for my okay.
# Branch: feature/justin-to-actions off the open release branch (DEVOPS.md)
# Files: .github/release-gate.json, devops/template/.github/scripts/release-gate.sh, .github/workflows/qa-result.yml, .github/workflows/hotfix-merge-back.yml (new), devops/template/.github/scripts/test-release-gate.sh, agents/release-manager.md, AGILE-PROCESS.md
# Merge after: ponytail-audit-fixes
# From: my ask in the Claude Duet usage review, 2026-12-23: "let me know your opinions on if we should decommission Justin and turn it into GitHub actions specifically." Then: "Write both stories."
# Why: so Agent Hub's releases run on free GitHub Actions, and Claude build threads stop spending my usage waiting on checks and merging pull requests.
# Okufre's call (a guess, not the owner's): the usage review found every cloud session runs on Opus at high effort, so Justin's Haiku setting never takes effect there. Most of his jobs are already half-built in the release gate: it checks every gate rule, opens the release pull request as a draft and adds each merged feature to its notes. It only reports because dry_run is true. Turning that off and filling the last gaps with plain scripts leaves Justin one job that needs AI, the rollback summary.
# Okufre's call (a guess): the gate looks again on its own after Hyma's report, because qa-result.yml re-runs the pull request's newest Release gate run. GitHub's built-in token can start a re-run, unlike a push it makes. Jesse checks this on a test pull request first.
# Okufre's call (a guess): the release pull request's "In plain English" part is built from each merged feature pull request's "What changes for you" bullets, which Jesse already writes (start-feature.md), so no AI writes it.
# Definition of done: see "Definition of done" in agents/solution-architect.md

Feature: Justin's release jobs run as GitHub Actions
  As the owner of Agent Hub
  I want the release gate and small free workflows to do Justin's release jobs
  So that releases keep moving without a Claude session waiting on checks, and my Claude usage goes to building

  Scenario: The gate merges a checked feature pull request
    Given a feature pull request into the open release branch
    And Hyma's pass, every required check and the gate's checks all name its newest commit
    And it isn't a draft and has no needs-approval label
    When the release gate looks at it
    Then the gate merges that exact commit with a merge commit
    And its comment says it merged

  Scenario: The gate never merges what waits on me
    Given a feature pull request labeled needs-approval, or a draft, or one into main
    When the release gate looks at it
    Then it doesn't merge
    And its comment says what it's waiting for

  Scenario: The gate looks again by itself after Hyma's report
    Given the gate's newest comment on a pull request says it's waiting for Hyma
    When Hyma's report with "QA result: pass" for the newest commit is posted
    Then the pull request's newest Release gate run starts again without anyone pressing a button
    And no Claude session waits for it

  Scenario: The release notes stay current without Claude
    Given a feature pull request whose description has a "What changes for you" section
    When the gate merges it into the release branch
    Then the release pull request's "In plain English" part lists those bullets under that feature
    And it says which agents' rulebooks the pull request changed, by name, from the agents/ files it touched
    And it ends with "Nothing rolled back." unless a revert pull request was merged into the release branch

  Scenario: The lessons board lands with the release
    Given a lesson file changed in a merged feature pull request
    When the gate merges it into the release branch
    Then scripts/lessons-board.py runs and the updated docs/lessons-board.md is committed on the release branch
    And nothing is pushed to main

  Scenario: A hotfix is merged back into the release branch
    Given I merged a hotfix pull request into main
    And a release branch is open
    When the hotfix merge-back workflow runs
    Then main is merged into the open release branch with a merge commit
    And a merge conflict tags me on the release pull request instead of pushing anything

  Scenario: Justin's rulebook says what moved
    Given agents/release-manager.md
    When I read his jobs
    Then each job the workflows now do names the workflow that does it
    And the only job left for a Claude session is the rollback summary, written on Sonnet when I ask for a rollback

  Scenario: It stays free
    Given the gate's settings and the new workflow
    When I read what they use
    Then they use only GitHub's built-in token and the secrets that are already there, with no paid feature and no Claude call

# Test script
# 1. The gate merges a checked feature pull request: automated (devops/template/.github/scripts/test-release-gate.sh runs the real script against a stand-in gh that answers every check green, expects one merge call with merge_method=merge and the newest SHA); manual: one test pull request on Agent Hub with dry_run off, labeled test-only.
# 2. The gate never merges what waits on me: automated the same way, once each for needs-approval, a draft and a base of main: expects no merge call.
# 3. The gate looks again by itself after Hyma's report: manual once on main (qa-result.yml only runs from main's copy): post a pass on the test pull request, expect a new Release gate run with no button pressed.
# 4. The release notes stay current without Claude: automated (stand-in gh, a feature body with a "What changes for you" section and a changed agents/qa.md, expects the release body to hold the bullets, "Hyma" and "Nothing rolled back.").
# 5. The lessons board lands with the release: automated (stand-in git, expects lessons-board.py to run and a push to the release branch, never to main).
# 6. A hotfix is merged back into the release branch: automated (the workflow's script with a stand-in git, expects a merge commit on the release branch, and a comment instead of a push when the merge conflicts).
# 7. Justin's rulebook says what moved: automated (a test reads agents/release-manager.md and finds each workflow name and the rollback line).
# 8. It stays free: automated (a test reads the workflows and fails on any secret not already used, any anthropics/ action, or auto-merge).
# The test pull request is labeled test-only and closed without merging afterwards.
