# Status: draft
# Epic: none
# Priority: P3
# Size: Small
# Visual: no
# Out of scope: building any particular check (each one is its own story that you approve); judging repeats by a script (Dan already spots them in the morning post); changing the 10-lesson cap; other repos until you say Agent Hub is ready for them
# Sensitive (DEVOPS.md list): none for this story (rulebook text and a test script). Each check story it leads to will usually touch .github/ or hooks, so those wait for your approval as sensitive changes.
# Branch: feature/repeat-lessons-become-checks off the open release branch (DEVOPS.md)
# Files: agents/project-manager.md, agents/solution-architect.md, AGILE-PROCESS.md, tests/repeat-lessons-become-checks.sh
# Merge after: slim-agent-files
# From: your voice call, 2026-12-17, picking idea 1 ("repeat lessons become checks") from the research on how others build self-healing agents
# Why: a lesson is only a note, so an agent can read it and still make the same mistake; a check in GitHub stops it every time.
# Parked, 2026-12-28 (the owner's call): it relies on an agent running every day or week, and nothing scheduled runs the daily one. Look again after lesson-root-cause-link.
# Definition of done: see "Definition of done" in agents/solution-architect.md
# Okufre's calls (guesses, not the owner's): "a check" means one that runs free in the GitHub checks with no Claude, like the Rulebook check, so it costs nothing. Okufre picks up the repeats Dan flagged in his next morning step, the same step where he turns issues into stories, so nothing new has to be scheduled.

Feature: Repeat lessons become automatic checks
  As the owner of Agent Hub
  I want a mistake that shows up twice in the lessons to become a check that blocks it
  So that the agents stop making it, instead of just writing it down again

  Scenario: A repeat becomes a check story
    Given Dan's morning post flagged a lesson as a repeat
    When Okufre (Solution Architect) runs his next morning step
    Then he opens a story pull request for a small automatic check that would have caught that mistake
    And the story's "# From:" line names each repeated lesson, with its agent and date
    And the pull request carries the "user story" label, so I approve it by merging like any story

  Scenario: One check story per repeat
    Given a repeat already has a check story, open or merged
    When Dan flags the same repeat again
    Then Okufre opens no second story
    And Dan's Lessons line names the check story that already covers it

  Scenario: A repeat no script can catch
    Given a repeat that needs judgment, like a wording choice, so no plain script could spot it
    When Okufre looks at it
    Then he opens no check story
    And the morning post says in one line why no check fits
    And the lesson stays for the Saturday agent review to turn into a written rule

  Scenario: The lessons retire once the check is live
    Given the check from a repeat has reached main
    When the Saturday agent review prunes the lessons
    Then the repeated lessons are taken out of the Lessons section
    And that rulebook's Changelog says which check now covers them

  Scenario: The process says so
    Given AGILE-PROCESS.md section 10
    When I read the Lessons rule
    Then it says a repeat becomes a check story by Okufre, and only a repeat no script can catch becomes a written rule instead

# Test script
# 1. A repeat becomes a check story: automated test "A repeat becomes a check story" (a script finds the step in agents/solution-architect.md: repeats from Dan's post, a check story, "# From:" naming each lesson, the "user story" label). Manual: add a "(repeat)" test lesson on a test branch, run the morning check -> expect one check story pull request.
# 2. One check story per repeat: automated test "One check story per repeat" (the rule in both rulebooks). Manual: run the morning check again -> expect no second story, and Dan's line names the first.
# 3. A repeat no script can catch: automated test "A repeat no script can catch" (the rule says one line in the post and the lesson stays).
# 4. The lessons retire once the check is live: automated test "The lessons retire once the check is live" (the Agent review rule in AGILE-PROCESS.md section 11 and agents/project-manager.md says it).
# 5. The process says so: automated test "The process says so" (a script reads section 10).
