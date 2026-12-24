# Status: approved 2026-12-23
# Epic: none
# Visual: no (visual_paths in .github/release-gate.json is empty)
# Labels: needs-approval, sensitive-change
# Out of scope: Hyma's local checks of each story's commit where Jesse builds (my call, 2026-12-18: those stay out of GitHub Actions); Marie's design review; Fitness Tracker, Fieldnotes and other private repos (no free GitHub minutes until Jan 1); changing what Hyma checks or her report's format; a paid API key
# Sensitive (DEVOPS.md list): yes, CI and a secret: a new workflow in .github/workflows/ that uses CLAUDE_CODE_OAUTH_TOKEN, and .github/workflows/qa-result.yml. Waits for my okay.
# Branch: feature/hyma-in-github off the open release branch (DEVOPS.md)
# Files: .github/workflows/qa-check.yml (new), .github/workflows/qa-result.yml, .github/scripts/test-qa-status.sh, agents/qa.md, devops/claude-global/commands/start-feature.md, AGILE-PROCESS.md
# Merge after: justin-to-actions
# From: my ask in the Claude Duet usage review, 2026-12-23, after Okufre suggested Hyma stay an agent but run on Sonnet inside GitHub: "Write both stories."
# Why: so Hyma's pull request check really runs on Sonnet, with a small fresh start, instead of on Opus inside a long Claude Duet build thread.
# Okufre's call (a guess, not the owner's): the usage review found Hyma's pull request checks were started as Opus sub-agents inside build threads, so her Sonnet setting never took effect. Inside GitHub the workflow names the model itself, the same way the merge conflict check already runs Claude on Sonnet (.github/workflows/merge-conflict.yml).
# Okufre's call (a guess): it still uses my Claude plan, through the CLAUDE_CODE_OAUTH_TOKEN secret, but each check starts with only her four things, not a whole build thread, so it uses far less.
# Okufre's call (a guess): her report is posted by the Claude GitHub app, not my account, so qa-result.yml must trust a report from claude[bot] that starts "**Hyma (QA)**" as well as one from my account. Jesse checks which account the action posts from on a test pull request first.
# Definition of done: see "Definition of done" in agents/solution-architect.md

Feature: Hyma checks pull requests inside GitHub on Sonnet
  As the owner of Agent Hub
  I want Hyma's pull request check to run as a GitHub workflow on Sonnet
  So that her checks stop running on Opus inside build threads and use much less of my Claude usage

  Scenario: Hyma starts when the pull request is ready and its checks are done
    Given a feature pull request into the open release branch
    When it's marked ready for review and its other GitHub checks have finished
    Then the Hyma workflow starts one check of its newest commit
    And a draft gets no check from it

  Scenario: Each new commit gets one new check
    Given a ready pull request that Hyma already checked
    When a new commit is pushed and its checks finish
    Then the workflow checks the new commit from the start, once
    And an older run still going is cancelled

  Scenario: She runs on Sonnet with only her four things
    Given .github/workflows/qa-check.yml
    When I read how it starts Claude
    Then it names the Sonnet model and a turn limit
    And her prompt gives her only the story file, its scenarios, the diff and the GitHub check results, as agents/qa.md says
    And it can't push, commit or edit files on the branch

  Scenario: Her report counts like before
    Given the workflow posts her report on the pull request
    When the report starts with "**Hyma (QA)**" and its first three lines are in her report's format
    Then qa-result.yml turns the "Hyma (QA)" check green or red on the commit she checked
    And the release gate reads it as her report

  Scenario: No secret, no Claude
    Given the repo has no CLAUDE_CODE_OAUTH_TOKEN secret
    When the workflow runs
    Then it posts one comment saying Hyma couldn't run in GitHub and a Claude session has to check this pull request
    And it gives no pass

  Scenario: Build threads stop starting Hyma for pull requests
    Given agents/qa.md and start-feature.md
    When I read who checks a pull request in Agent Hub
    Then they say the Hyma workflow does
    And a build thread starts her only for local story checks, and for repos without the workflow

# Test script
# 1. Hyma starts when the pull request is ready and its checks are done: manual: open a test pull request as a draft (expect no Hyma run), mark it ready (expect one run once CI finishes).
# 2. Each new commit gets one new check: manual on the same test pull request: push a commit, expect one new run for the new SHA and the older run cancelled.
# 3. She runs on Sonnet with only her four things: automated (a test in .github/scripts/test-qa-status.sh reads qa-check.yml and finds "--model sonnet", "--max-turns", no git push or Edit in the allowed tools, and the four inputs in the prompt).
# 4. Her report counts like before: automated (qa-result.yml's real step with a stand-in gh, a report from claude[bot], expects the check set on the commit named); manual once on main with the test pull request.
# 5. No secret, no Claude: automated (the workflow's guard step with the secret empty, expects one comment and no Claude step).
# 6. Build threads stop starting Hyma for pull requests: automated (a test finds the workflow named in agents/qa.md and start-feature.md).
# The test pull request is labeled test-only and closed without merging afterwards.
