# Status: draft
# Epic: Voice trainer v1
# Out of scope: suggesting a weight or rep count unless I ask (a later story if I want it), charts and progress reports
# Sensitive (DEVOPS.md list): reads my workout Google Sheet through the Google Sheets connector (connector access to personal data)
# Branch: feature/next-exercise-reminder off the open release branch (fitness-tracker DEVOPS.md)
# Definition of done: see "Definition of done" in agents/solution-architect.md. Until fitness-tracker adopts the app baseline (its DEVOPS.md), there is no CI or /deploy, so the CI and deploy lines are skipped.

Feature: Next exercise with last time's numbers
  As the person lifting at the gym
  I want the trainer to tell me the next exercise and what I did on it last time
  So that I know where I stand without the trainer choosing my weights

  Scenario: Reminder before an exercise I've done before
    Given the last time I did "Bench press", the Log tab shows 3 sets of 8 reps at 200 pounds
    When the trainer gives me "Bench press"
    Then it says "Last time you did bench press: 200 pounds for 3 sets of 8"
    And it doesn't suggest a weight or rep count

  Scenario: Sets were different last time
    Given the last time I did "Bench press", the Log tab shows 200 pounds for 8, 200 pounds for 8 and 190 pounds for 6
    When the trainer gives me "Bench press"
    Then it reads out each set: "200 for 8, 200 for 8, 190 for 6"

  Scenario: Move on when I'm done with an exercise
    Given today's plan has "Bench press" then "Dumbbell curls"
    When I say "Done with bench press"
    Then the trainer says the next exercise is "Dumbbell curls"
    And it gives the last-time line for "Dumbbell curls"

  Scenario: First time doing an exercise
    Given the Log tab has no rows for "Dumbbell curls"
    When the trainer gives me "Dumbbell curls"
    Then it says there's no log yet for dumbbell curls

  Scenario: Last exercise of the day
    Given "Dumbbell curls" is the last exercise in today's workout
    When I say "Done with dumbbell curls"
    Then the trainer says that's today's workout finished

# Test script
# 1. Reminder before an exercise I've done before: automated test of that name (sample Log data).
#    Phone check: in Claude Duet, start an exercise I've logged before -> expect the spoken last-time line and no suggested weight.
# 2. Sets were different last time: automated test of that name.
#    Manual: in a test sheet, log three bench press sets with different numbers, then start bench press -> expect each set read out.
# 3. Move on when I'm done with an exercise: automated test of that name.
#    Phone check: say "Done with bench press" -> expect "Dumbbell curls" and its last-time line.
# 4. First time doing an exercise: automated test of that name.
#    Manual: start an exercise with no rows in the test sheet -> expect "no log yet".
# 5. Last exercise of the day: automated test of that name.
#    Phone check: say "Done with" the last exercise -> expect the trainer to say today's workout is finished.
