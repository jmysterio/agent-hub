# Status: approved 2026-12-28
# Epic: none
# From issue: #200
# Priority: P1
# Size: Medium
# Visual: no (Agent Hub has no screens)
# Security: yes (it changes which rights and secrets a workflow run gets)
# Labels: needs-approval, sensitive-change
# Out of scope: what the workflows do for me; who has push access; other repos; writing up how a gap could be used, because this repo is public
# Sensitive (DEVOPS.md list): yes, CI and secrets: two workflows. Waits for the owner's okay.
# Branch: feature/workflow-least-rights off the open release branch (DEVOPS.md)
# Files: .github/workflows/merge-conflict.yml, .github/workflows/qa-check.yml, tests/workflow-least-rights.sh (new), devops/README.md
# Merge after: hyma-on-release, remove-conflict-robot
# From: Vera, issue #200, found while checking pull request #195. The owner's yes to writing this story, 2026-12-28: "yes to all your 5 questions."
# Why: some workflows give a pushed branch more rights than they need. It takes push access, not a stranger.
# Okufre's call (a guess, not the owner's): the size. It was set from the two files the issue names, not from Vera's private notes.
# Okufre's call (a guess): if limiting which branches can use a secret needs a GitHub setting, the owner does it by hand from numbered steps in devops/README.md, and it's read back after.
# With remove-conflict-robot built first, merge-conflict.yml has no Claude step left, so most of the work here is in qa-check.yml.
# Before building: read Vera's private notes on #200 if the session can reach them. If it can't, work from the two files and have Vera check the result against her notes. Nothing from those notes goes in a commit, a comment or a pull request.
# Definition of done: see "Definition of done" in agents/solution-architect.md

Feature: Workflows get only the rights they need
  As the owner of Agent Hub
  I want each workflow job to have only the GitHub rights and secrets its own steps use
  So that a branch someone pushes can't do more than it should

  Scenario: Each job lists its own rights
    Given the two workflows named in this story
    When I read them
    Then each one starts with no rights, and each job lists only the ones its steps use
    And a comment beside each write right says which step needs it

  Scenario: Secrets reach only the step that uses them
    Given a job that uses a secret
    When I read the workflow
    Then only the step that needs the secret gets it
    And no job that has a secret runs a script or an action file taken from a pushed feature branch

  Scenario: The jobs still work
    Given the tighter rights
    When a pull request has a conflict, and when Hyma's check starts
    Then the conflict check still comments, and Hyma's check still reports

  Scenario: Too many rights fails a check
    Given someone gives one of these jobs a right that isn't on the list
    When the tests run
    Then they fail and name the job and the right

  Scenario: Vera signs it off
    Given the build pull request
    When Vera reviews it
    Then she says whether each gap in her private notes is closed, without describing any of them

# Test script
# 1, 2 and 4. Automated tests of those names in tests/workflow-least-rights.sh: a script reads both workflows and compares each job's rights and secrets with a short list. Test 4 runs it on a changed copy.
# 3. The jobs still work: manual: open a throwaway pull request with a conflict -> expect the conflict comment. Mark the release pull request ready -> expect Hyma's report.
# 5. Vera signs it off: manual: her review on the build pull request.
