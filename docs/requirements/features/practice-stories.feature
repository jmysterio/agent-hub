# Status: draft
# Epic: none
# Priority: P4
# Size: Medium
# Visual: no
# Out of scope: paid test services or an API key in GitHub; running the practice set on every pull request (only rulebook changes); other repos until you say Agent Hub is ready for them
# Sensitive (DEVOPS.md list): none for the practice set and rulebook text. If Jesse adds a workflow under .github/ for it, that part is CI and waits for your approval.
# Branch: feature/practice-stories off the open release branch (DEVOPS.md)
# Files: tests/practice/ (new), agents/qa.md, agents/solution-architect.md, AGILE-PROCESS.md, tests/practice-stories.sh
# Merge after: hyma-pass-check
# From: your voice call, 2026-12-17: "let's just write them all as backlog stories" (research idea 2, a practice set that reruns when a rulebook changes)
# Why: a rulebook edit can quietly break how an agent behaves; a small practice set shows it before the change merges.
# Before it's ready: rewrite it for hyma-on-release. Hyma no longer checks every feature pull request, and this story counts on that.
# Definition of done: see "Definition of done" in agents/solution-architect.md
# Okufre's calls (guesses, not the owner's): the practice set starts small, a handful of past stories with the answer we already know is right, taken from real misses in the lessons. Hyma runs it in her normal QA on a pull request that changes a rulebook in agents/ or guides/playbook.md, so it uses the same Claude usage as her other checks and needs no new account. The voice assistant noted on the call that this gets more useful as history builds up.

Feature: Practice stories rerun when a rulebook changes
  As the owner of Agent Hub
  I want a small set of practice stories with known right answers
  So that a change to an agent's rules can't quietly make it worse

  Scenario: The practice set exists
    Given the folder tests/practice/
    When I open it
    Then each practice story has the story, the answer we know is right, and the lesson or pull request it came from

  Scenario: A rulebook change gets a practice run
    Given a pull request that changes a rulebook in agents/ or guides/playbook.md
    When Hyma checks it
    Then she runs the agent with the new rules against each practice story
    And her report lists each practice story as matched or not matched, with what differed

  Scenario: A worse result stops the merge
    Given a practice story that matched before the change and doesn't after it
    When Hyma posts her report
    Then her result is fail
    And the pull request goes back to its author with the practice story named

  Scenario: Other changes skip it
    Given a pull request that changes no rulebook
    When Hyma checks it
    Then she doesn't run the practice set

  Scenario: New misses become practice stories
    Given a lesson about a real miss
    When the Saturday agent review keeps it
    Then Okufre can add that miss to the practice set as a new practice story

# Test script
# 1. The practice set exists: automated test "The practice set exists" (a script checks each file in tests/practice/ has the three parts).
# 2. A rulebook change gets a practice run: automated test "A rulebook change gets a practice run" (the step in agents/qa.md). Manual: open a small rulebook change on a test branch -> Hyma's report lists each practice story.
# 3. A worse result stops the merge: manual: change a rule so one practice story fails -> Hyma's result is fail and names it.
# 4. Other changes skip it: automated test "Other changes skip it" (the rule in agents/qa.md says only rulebook changes).
# 5. New misses become practice stories: automated test "New misses become practice stories" (AGILE-PROCESS.md section 11 says so).
