# Status: draft
# Epic: Voice trainer v1
# Out of scope: logging cardio and stretching, the weekend catch-up day, changing the plan by voice
# Sensitive (DEVOPS.md list): reads my workout Google Sheet through the Google Sheets connector (connector access to personal data)
# Branch: feature/todays-workout off the open release branch (fitness-tracker DEVOPS.md)
# Definition of done: see "Definition of done" in agents/solution-architect.md

Feature: Today's workout
  As the person following my weekly lifting plan
  I want the trainer to tell me which workout is next when I start a session
  So that a skipped or moved day shifts the rotation instead of breaking my plan

  Scenario: Next workout follows the last one I did
    Given the Plan tab lists the workouts "Chest and arms", "Back, triceps and shoulders" and "Legs" in that order
    And my last logged workout was "Chest and arms"
    When I ask the trainer "What's my workout today?"
    Then the trainer says today is "Back, triceps and shoulders"
    And it names the first exercise of that workout from the Plan tab

  Scenario: A skipped day doesn't skip a workout
    Given my last logged workout was "Back, triceps and shoulders" on Wednesday
    And I logged nothing on Friday
    When I ask the trainer "What's my workout today?" on Saturday
    Then the trainer says today is "Legs"

  Scenario: After the last workout the rotation starts over
    Given my last logged workout was "Legs"
    When I ask the trainer "What's my workout today?"
    Then the trainer says today is "Chest and arms"

  Scenario: Nothing logged yet
    Given the Log tab has no rows
    When I ask the trainer "What's my workout today?"
    Then the trainer says today is "Chest and arms", the first workout on the Plan tab

# Test script
# 1. Next workout follows the last one I did: automated test of that name (sample Plan and Log data).
#    Manual: on my phone in Claude Duet, ask "What's my workout today?" -> expect the workout after my last logged one.
# 2. A skipped day doesn't skip a workout: automated test of that name (fixed test dates).
# 3. After the last workout the rotation starts over: automated test of that name.
# 4. Nothing logged yet: automated test of that name (empty Log tab).
