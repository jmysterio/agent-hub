# Status: approved 2026-12-14
# Epic: Release gate (auto-merge feature PRs into the release branch)
# Out of scope: fixing security alerts
# Sensitive (DEVOPS.md list): yes. The release gate workflow (CI)
# Branch: feature/sensitive-changes-wait off the open release branch
# Definition of done: see "Definition of done" in agents/solution-architect.md
# Assumptions: sensitive paths per repo are listed in .github/release-gate.json from DEVOPS.md's stop-and-ask list. Secret scanning alerts aren't
#   available on a free private repo, so the gitleaks check (story 2) covers secrets. Until you answer, any open critical or high Dependabot alert
#   blocks, not only new ones; Fieldnotes AI has 5 open from 2026-12-13, 1 critical.

Feature: Sensitive changes always wait for me
  As the person who approves risky changes
  I want PRs that touch the stop-and-ask list, have an unapproved spec, or meet an open security alert to wait for me
  So that the gate never merges something DEVOPS.md says I must OK

  Scenario: PR touches a sensitive file
    Given a PR that changes a file on the repo's sensitive list (schema, migrations, auth, secrets or .env, CI workflows, git hooks, scripts/deploy*, DEVOPS.md)
    When the gate runs
    Then the PR is not merged
    And the comment names the file and says it waits for me

  Scenario: Spec is a draft or missing
    Given the PR links no .feature file, or the linked one starts "# Status: draft"
    When the gate runs
    Then the PR is not merged
    And the comment says the spec needs a link or my approval

  Scenario: Open security alert
    Given the repo has an open critical or high Dependabot alert
    When the gate runs
    Then the PR is not merged
    And the comment says how many alerts are open

  Scenario: Alerts can't be read
    Given the gate's token can't read Dependabot alerts
    When the gate runs
    Then the PR is not merged
    And the comment says it couldn't read the alerts

# Test script
# 1-4. Automated tests of those names in test-release-gate.sh.
#    Manual: Fieldnotes AI test PR -> expect the alert check to stop it while the 5 alerts are open.
