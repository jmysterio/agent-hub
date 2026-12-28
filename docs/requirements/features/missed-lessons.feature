# Status: draft
# Epic: none
# Priority: P3
# Size: Small
# Visual: no
# Out of scope: Dan writing lessons himself (he stays read-only); reading direct messages or anything outside the repo's pull requests and issues; other repos until you say Agent Hub is ready for them
# Sensitive (DEVOPS.md list): none (rulebook text and a test script)
# Branch: feature/missed-lessons off the open release branch (DEVOPS.md)
# Files: agents/project-manager.md, guides/playbook.md, AGILE-PROCESS.md, tests/missed-lessons.sh
# Merge after: slim-agent-files
# From: your voice call, 2026-12-17: "let's just write them all as backlog stories" (research idea 5, Dan finds the lessons nobody logged). The voice assistant suggested this one go next, since you catch things in reviews that the agents never write down.
# Why: the lessons rule only works if every miss gets logged; your rejections and review comments are the misses most likely to be skipped.
# Parked, 2026-12-28 (the owner's call): it relies on an agent running every day or week, and nothing scheduled runs the daily one. Look again after lesson-root-cause-link.
# Definition of done: see "Definition of done" in agents/solution-architect.md
# Okufre's call (a guess, not the owner's): Dan reads what you wrote since his last morning post: pull requests you closed without merging, with your reason, and your review comments asking for a change. He matches each one to a lesson by date and pull request, which works best once lessons link their pull request (the root cause and proof story).

Feature: Dan finds the lessons nobody logged
  As the owner of Agent Hub
  I want Dan to notice when I rejected or corrected something and no agent wrote a lesson about it
  So that the misses I catch in reviews don't get lost

  Scenario: An unlogged miss shows up in the morning post
    Given I closed a pull request without merging it, or asked for a change in a review comment
    And no lesson names that pull request
    When Dan writes his morning post
    Then his Lessons line lists it as a lesson nobody logged, with the pull request and the agent who owns it

  Scenario: The owning agent writes the lesson
    Given Dan listed a lesson nobody logged
    When that agent next runs
    Then it writes the lesson in its own rulebook, or in the playbook for Jesse, Hyma and Marie
    And the lesson names the pull request

  Scenario: A logged miss isn't listed
    Given a lesson already names that pull request
    When Dan writes his morning post
    Then he doesn't list it again

  Scenario: Dan stays read-only
    Given Dan finds a lesson nobody logged
    When he reports it
    Then he changes no rulebook himself

# Test script
# 1. An unlogged miss shows up in the morning post: automated test "An unlogged miss shows up in the morning post" (the step in agents/project-manager.md). Manual: close a test pull request with a reason and no lesson -> the next morning post lists it.
# 2. The owning agent writes the lesson: automated test "The owning agent writes the lesson" (the rule in the playbook and AGILE-PROCESS.md section 10).
# 3. A logged miss isn't listed: manual: log the lesson, then run the morning post -> not listed again.
# 4. Dan stays read-only: automated test "Dan stays read-only" (agents/project-manager.md still says he changes no files).
