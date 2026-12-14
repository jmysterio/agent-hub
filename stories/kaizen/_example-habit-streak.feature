# Status: example (not a real story; files starting with _ are skipped)
# Epic: none
# Out of scope: reminders, charts
# Sensitive (DEVOPS.md list): none (reads existing check-ins, stores nothing new)
# Branch: feature/habit-streak off the open release branch (project DEVOPS.md)
# Definition of done: see "Definition of done" in agents/solution-architect.md

Feature: Habit streak
  As the person tracking my habits
  I want to see my current streak on each habit
  So that I can tell at a glance whether I'm keeping it up

  Scenario: Streak after checking in on consecutive days
    Given I checked in "Stretch" yesterday and the day before
    When I check in "Stretch" today
    Then the "Stretch" card shows "3 days"

  Scenario: Streak resets after a missed day
    Given I last checked in "Stretch" two days ago
    When I open the habits page
    Then the "Stretch" card shows "0 days"

  Scenario: New habit with no check-ins
    Given I just added the habit "Read"
    When I open the habits page
    Then the "Read" card shows "No streak yet"

# Test script
# 1. Streak after checking in on consecutive days: automated test of that name.
#    Manual: check in on the phone -> expect "3 days" on the card.
# 2. Streak resets after a missed day: automated test of that name (fixed test dates).
# 3. New habit with no check-ins: automated test of that name.
#    Manual: add a habit on the phone -> expect "No streak yet".
