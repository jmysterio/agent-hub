# Status: approved 2026-12-25 (the owner's words: "Yes ver should work on her own" and "Let's have a separate feature pr to update this hole in Vera's workflow")
# Epic: none
# Visual: no (visual_paths in .github/release-gate.json is empty)
# Security: yes (it runs a pull request's code next to a job that holds my Claude secret, and the release gate trusts a report from one more account)
# Labels: needs-approval, sensitive-change
# Out of scope: the launch check in GitHub (she writes a file for that one, and it runs on Opus in a session); a yellow "waiting for Vera" check like Hyma's; private repos and repos without the workflow; changing what she attacks or her report's format; a paid API key
# Sensitive (DEVOPS.md list): yes, CI and a secret: a small workflow with no secret that tests the container, a new workflow in .github/workflows/ that uses CLAUDE_CODE_OAUTH_TOKEN, .github/workflows/qa-check.yml, and devops/template/.github/scripts/release-gate.sh. Waits for my okay.
# Branch: feature/vera-in-github off the open release branch (DEVOPS.md)
# Files: .github/workflows/security-check.yml (new), .github/scripts/attack-box.py (new), .github/scripts/test-security-check.sh (new), .github/workflows/attack-box-test.yml (new), .github/scripts/qa-check.sh, .github/workflows/qa-check.yml, devops/template/.github/scripts/release-gate.sh, devops/template/.github/scripts/test-release-gate.sh, agents/security.md, agents/qa.md, AGILE-PROCESS.md, devops/claude-global/commands/start-feature.md, manual-setup-log.md
# Merge after: none
# From: my ask, 2026-12-25, after pull request 194 waited hours for a check nobody had started, and pull request 192 merged without one.
# Why: the rules say Vera reviews every security story, but nothing starts her. A step someone has to remember gets forgotten.
# Okufre's call (a guess): story and build share one pull request, because the owner asked for one. So the gate says the story isn't on main yet, and the owner merges it by hand. The gate can't merge a workflow change anyway.
# Okufre's call (a guess): she has to run real attacks, so unlike Hyma she gets a way to run things: a throwaway container with the pull request's code and no secret. My Claude secret stays outside it.
# Definition of done: see "Definition of done" in agents/solution-architect.md

Feature: Vera starts by herself on a security story
  As the owner of Agent Hub
  I want Vera's review to start inside GitHub when a security story is ready
  So that no security story waits for, or merges without, a check nobody started

  Scenario: Vera starts when a security story is ready and its checks are done
    Given a feature pull request with a story tagged "# Security: yes"
    When it's marked ready for review and its other GitHub checks have finished
    Then the Vera workflow starts one review of its newest commit
    And a draft, or a pull request with no security story, gets none
    And a visual one waits for Marie first

  Scenario: Each new commit gets one new review
    Given a pull request Vera already reported on
    When a new commit is pushed and its checks finish
    Then she reviews the new commit once
    And she's given her last report and what changed since

  Scenario: She attacks in a box that holds no secret
    Given .github/workflows/security-check.yml
    When I read how it starts Claude
    Then it names the Sonnet model and a turn limit
    And the pull request's code runs only in a container that never gets a secret or a GitHub token
    And her session has no shell outside the container, and nothing it can use to write to GitHub
    And a separate job posts the one report she hands over
    And every file that runs outside the container is main's copy

  Scenario: Her report starts Hyma and counts at the gate
    Given her report is posted by that job
    When it's a pass on the newest commit
    Then Hyma's check starts
    And the release gate reads it like one from my account
    And a fail, or a report on an older commit, does neither
    And no session can post a report that counts as another agent's
    And a pass from GitHub's own bot counts only when GitHub's record of the run on main backs it, for this pull request, commit and base

  Scenario: When she can't run, the pull request says so
    Given there's no CLAUDE_CODE_OAUTH_TOKEN secret, or no report came back, or the story is tagged "# Security: launch"
    When the workflow runs
    Then one comment says a Claude session has to run her
    And it gives no pass, not even one she handed over before her review broke off

  Scenario: The rules say who starts her
    Given agents/security.md, AGILE-PROCESS.md and start-feature.md
    When I read who starts Vera
    Then they say the workflow does in Agent Hub
    And the build session starts her for a launch check, and in repos without the workflow

# Test script
# All six: automated in .github/scripts/test-security-check.sh (a stand-in gh; the real container in .github/workflows/attack-box-test.yml, or anywhere with Docker and BOX_TEST=1). The gate's part of 4: devops/template/.github/scripts/test-release-gate.sh.
# Manual, once this is on main (GitHub runs these workflows only from main's copy): the next pull request with a "# Security: yes" story. Mark it ready -> expect one Vera run, her report from github-actions[bot], a last job in the run named "Vera's report: pass on <commit>, #<number> into <base>" (or fail), then Hyma's run after a pass.
