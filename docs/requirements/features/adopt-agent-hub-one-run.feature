# Status: draft
# Epic: Agent Hub in every repo (story 2 of 5)
# Priority: P2
# Size: Medium
# Visual: no (Agent Hub has no screens)
# Security: yes (it sets who can change main in a repo)
# Labels: needs-approval, sensitive-change
# Waiting on: step 0 of the test script, on a throwaway public repo that the owner says yes to. In Backlog since 2026-12-28 so no agent starts it before that.
# Definition of done: see "Definition of done" in agents/solution-architect.md
# From: my call with Claude on 2026-12-16 ("I want it to be seamless and easy, ideally just running a skill" ... "it needs to be as automatic as possible"). Taken out of the Backlog and rewritten from the owner's Kaizen install file, 2026-12-24, changes 2, 3 and 4.
# Out of scope: moving repos set up the old way (move.sh does that); shared checks (story 5); a check of what the update token can reach
# Sensitive (DEVOPS.md list): yes. Adds a repo to .github/agent-hub-repos.json and .github/scripts/project-check.sh in Agent Hub, and sets branch protection on a public repo after my yes.
# Branch: feature/adopt-agent-hub-one-run off the open release branch (DEVOPS.md)
# Files: devops/claude-global/commands/adopt-agent-hub.md, tests/adopt-agent-hub.sh
# Merge after: push-guard-shim
# Why: Kaizen's install left two sets of branch rules in one file, stopped short of the update list, and handed me a GitHub form that failed on the first try.
# Dropped from the older version of this story, because it's already built or no longer true: "An already set up repo is left alone", "Agent Hub has no version yet" and the hold on other repos.
# Okufre's call (a guess, not the owner's): Claude sets branch protection with one GitHub command after my yes, instead of walking me through the form. The form's settings stay in the command file as the fallback.
# Okufre's call (a guess): private repos skip that step. GitHub charges for it there, and a repo that goes from public to private on the free plan loses it. The push guard covers those.

Feature: Set up Agent Hub in one run
  As the product owner with several repos
  I want one command to set up Agent Hub in a repo, start to finish
  So that adding a repo takes me one yes and a couple of merges

  Scenario: Clashing rules come up before anything changes
    Given a repo whose CLAUDE.md has its own branch, merge or release rules under any heading
    When I run /adopt-agent-hub there
    Then the plan quotes each rule that clashes with Agent Hub's
    And it asks me one question: Agent Hub's way, or keep the app's way as a written exception
    And my answer goes into the same pull request

  Scenario: One run opens both pull requests
    Given a repo with no Agent Hub files
    When I say OK to the plan
    Then a pull request in that repo adds AGENT-HUB.md, the Process section and the version-tag workflow
    And a pull request in Agent Hub adds the repo to the update list and to Dan's project list, and says to merge it second

  Scenario: Main is protected on a public repo
    Given a public repo with a check that runs on every pull request
    When I say yes to protecting main
    Then Claude shows me any protection already there first
    And GitHub reports main as protected when Claude reads it back
    And on a private repo the step is skipped, with one line on why

  Scenario: My steps come once, at the end
    Given the run did everything it can by itself
    When it hands over
    Then I get one numbered list, and each step has a link, the exact values and how to tell it worked

  Scenario: Done means it was read back
    Given both pull requests are open or merged
    When I ask whether the install is finished
    Then it's called done only when the repo is on the update list on Agent Hub's main and each GitHub setting was read back
    And until then it names what's missing

# Test script
# 0. First, before building: run the branch protection command from the owner's Kaizen file on a throwaway public repo -> expect GitHub to report main as protected. If it's refused, the form's settings are the way.
# 1-5. Automated tests of those names in tests/adopt-agent-hub.sh: a script reads the command file for each rule and its order. One run opens both pull requests also runs on a throwaway repo folder.
# After main (a look for the owner): the next real app -> expect one question at most and one list at the end.
