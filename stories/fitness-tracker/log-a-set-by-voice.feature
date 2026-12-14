# Status: draft
# Epic: Voice trainer v1
# Out of scope: editing or deleting a logged set by voice, cardio and stretching, bodyweight exercises with no weight
# Sensitive (DEVOPS.md list): stores new personal data (my lifts) in my Google Sheet through the Google Sheets connector (connector write access)
# Branch: feature/log-a-set-by-voice off the open release branch (fitness-tracker DEVOPS.md)
# Definition of done: see "Definition of done" in agents/solution-architect.md. Until fitness-tracker adopts the app baseline (its DEVOPS.md), there is no CI or /deploy, so the CI and deploy lines are skipped.

Feature: Log a set by voice
  As the person lifting at the gym
  I want to say what I just did and have the trainer save it
  So that my log stays current without typing between sets

  Scenario: Log a set I just did
    Given today's workout is "Chest and arms" and I'm on "Bench press"
    When I say "Bench press, 200 pounds, 8 reps"
    Then a new row on the Log tab shows today's date, "Chest and arms", "Bench press", 200 and 8
    And the trainer says "Logged bench press: 200 pounds for 8 reps"

  Scenario: Each set gets its own row
    Given I'm on "Bench press"
    When I log three sets of "Bench press", one at a time
    Then the Log tab has three new rows for "Bench press", each with today's date and "Chest and arms"

  Scenario: Something is missing
    Given I'm on "Bench press"
    When I say "Bench press, 8 reps" without a weight
    Then the trainer asks me for the weight
    And no row is added to the Log tab until I answer

# Test script
# 1. Log a set I just did: automated test of that name (test sheet).
#    Phone check: in Claude Duet, say a set -> expect the spoken confirmation and the row, with the workout name, in the sheet.
# 2. Each set gets its own row: automated test of that name. Manual: log three sets -> expect three rows.
# 3. Something is missing: automated test of that name. Manual: leave out the weight -> expect a question and no new row.
