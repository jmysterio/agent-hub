# Status: approved 2026-12-18 (the owner's voice yes: "Let's just mark them as approved so that Jesse builds them today.")
# Retired 2026-12-31 by retire-usage-alerts.feature: the alerts could never fire. This file is history.
# Epic: Fewer GitHub minutes
# Visual: no (visual_paths in .github/release-gate.json is empty)
# Labels: needs-approval, sensitive-change
# Out of scope: buying more minutes or setting a spending limit (money is the owner's call); alerts for storage or Copilot; other repos' copies of Agent Hub
# Sensitive (DEVOPS.md list): yes, CI and secrets: a new workflow reads the existing PROJECT_CHECK_TOKEN secret. Waits for the owner's okay.
# Branch: feature/fewer-github-minutes off the open release branch (the epic's branch)
# Files: .github/workflows/usage-alerts.yml, .github/scripts/usage-check.sh, .github/usage-alerts.json, .github/scripts/project-check.sh, agents/project-manager.md, tests/usage-alerts.sh (manual-setup-log.md gets the token step only once the owner says it is done)
# Merge after: none
# From: the owner's voice call, 2026-12-18: "I would love to get emails about my usage from Dan or GitHub, however that works. I would also love Dan to ... tell me when the usage for GitHub is at 50%, and then 75%, and then 90%."
# Also from (12:54 UTC, voice): "I might keep it public, but I think if maybe we can just collect um data points on the next couple of days or weeks until January on how many minutes we use in the public repo. That would help me make a decision on if I should switch it back to private or just keep it public."
# Why: we found out we were out of minutes only when checks stopped, on 2026-12-17.
# Okufre's calls (guesses, not the owner's words): the check runs in Agent Hub, which is public, so it costs no minutes; it reads GitHub's billing usage for the owner's account (the Actions minutes used this month) with the existing "Project Check" token, which needs one more read-only permission (Plan) that only the owner can add; each alert is an issue opened by the github-actions bot, so GitHub emails it; one issue per level per month, never repeated; 2,000 minutes is the free amount and lives in a config file so it's easy to change. GitHub's own emails (at 90% and 100%) are a setting only the owner can turn on. Agent Hub stays public; nothing here changes who can see it. A public repo's runs show no billed minutes, so Dan counts Agent Hub's minutes from its run times instead: each job's time, rounded up to the minute, the way GitHub bills a private repo. The usage check logs one comment a day on a single tracking issue, with that day's minutes and the running total, until the end date in the config (2026-12-31, easy to move).
# Definition of done: see "Definition of done" in agents/solution-architect.md

Feature: Warn me before the GitHub minutes run out
  As the owner of my repos
  I want an email when this month's GitHub Actions minutes reach 50%, 75% and 90%
  So that I can slow down before checks stop

  Scenario: An alert at each level
    Given this month's minutes used are past 50% of the 2,000 free minutes
    When the usage check runs
    Then it opens one issue titled "GitHub minutes: 50% used (<year>-<month>)", so GitHub emails me
    And the issue starts with "**Dan (Project Manager)**" and says how many minutes are used and how many are left

  Scenario: Never the same alert twice
    Given the 50% issue for this month exists
    When the usage check runs again
    Then it doesn't open another one
    And when usage passes 75% it opens the 75% issue

  Scenario: A new month starts fresh
    Given last month's alerts exist
    When a new month starts
    Then this month's levels can alert again

  Scenario: It runs often and costs nothing
    Given the usage workflow
    When I read it
    Then it runs every six hours and when started by hand
    And it lives in Agent Hub, which is public, so its runs are free

  Scenario: The token can't read billing
    Given the token lacks the Plan permission
    When the usage check runs
    Then it doesn't fail silently: Dan's daily report says "Usage check: the token can't read billing yet" and what to change

  Scenario: Dan reports usage every day
    Given the daily project check runs
    When it writes its report
    Then the report has a line with this month's minutes used out of 2,000

  Scenario: The levels are easy to change
    Given .github/usage-alerts.json
    When I change its free minutes or levels
    Then the check uses the new numbers

  Scenario: Dan counts Agent Hub's own minutes until January
    Given Agent Hub is public, so GitHub shows no billed minutes for it
    When the usage check runs on a new day before the end date in .github/usage-alerts.json
    Then it adds up yesterday's Agent Hub job times, each rounded up to a whole minute
    And it adds one comment to the issue "Agent Hub minutes log", with that day's minutes and the running total
    And it never logs the same day twice

  Scenario: Dan's brief has the running total
    Given the minutes log has comments
    When the daily project check writes its report
    Then the report has a line "Agent Hub minutes (if it were private): <total> so far, <day> yesterday"

  Scenario: The log stops after the end date
    Given today is past the end date
    When the usage check runs
    Then it logs nothing new

# Test script
# 8-10: automated tests of those names in tests/usage-alerts.sh (a stand-in gh returns sample runs and jobs).
# 1-3, 5-7: automated tests of those names in tests/usage-alerts.sh (a stand-in gh returns sample usage and lists issues).
# 4: automated test of that name in tests/usage-alerts.sh (reads the workflow's schedule).
# Manual: after the owner adds the Plan permission, run "Usage alerts" by hand in the Actions tab and check Dan's report line.
