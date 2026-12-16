# Status: approved 2026-12-15
# Epic: Agile build process
# Visual: no (Agent Hub has no screens)
# Out of scope: changing the two-fix cap (stays); sprints (none: the every-other-Saturday review is the only fixed meeting)
# Sensitive (DEVOPS.md list): yes. A paid service setting (which model each agent uses), and rollback pull requests into main.
# Branch: feature/process-guardrails off the open release branch (DEVOPS.md)
# Definition of done: see "Definition of done" in agents/solution-architect.md
# Assumptions:
#   - Order comes from priorities.md in Agent Hub, the source of truth: projects in its order, then any stories it names, in its order,
#     then the rest of a project's stories in row order of its stories.md. My own word overrides it until I change the file.
#   - Dan never sets or changes the order. He reads priorities.md and reports and publishes the order; he may suggest a change, as a suggestion.
#   - Each story file carries "# From:" and "# Why:" lines, which are the full write-up; the brief reads one line per story so it stays
#     inside my 10-minute limit.
#   - Okufre lists the files a story will touch in a "# Files:" line, which is how the three-per-file limit is counted.
#   - No daily cap on stories started (my call, 2026-12-15): Jesse builds until the Claude usage limit stops him. Urgent stories go first (build-loops.feature).
#   - Models are set by family name in each agent file's front matter, with no version number.

Feature: Process guardrails
  As the product owner
  I want limits on priority, overlap, rollbacks, model cost and daily volume
  So that the agents work in the right order, stay cheap and never surprise me

  Scenario: priorities.md sets the order and Dan reports it
    Given stories that are Ready to build
    When Dan (project manager) writes the morning brief
    Then he lists them in the order priorities.md gives, each with one line on where it came from and why it's needed
    And Jesse builds in that order, so work doesn't wait for my reply
    And Dan never changes the order; any change he'd make is shown as a suggestion

  Scenario: My word overrides priorities.md
    Given I tell Claude to build a story ahead of the order in priorities.md
    When the next story starts
    Then that story goes first
    And Dan reports the override in the next brief until priorities.md is updated to match

  Scenario: Three stories may share a file
    Given two open stories whose "# Files:" lines name the same file
    When Okufre (solution architect) writes a third story that names it
    Then the story is written as usual

  Scenario: A fourth story on the same file gets a merge order
    Given three open stories whose "# Files:" lines name the same file
    When Okufre writes a fourth that names it
    Then each of the four stories gets a "# Merge after:" line, so they merge one after another in a set order

  Scenario: Justin suggests a rollback
    Given a release on main that broke something
    When Justin (release manager) suggests a rollback
    Then a revert pull request into main opens for me to merge
    And its description says what happened, what broke, why the rollback is needed and what the rollback will do

  Scenario: Each agent uses its set model
    Given the six agent files in agents/
    When I read each one's front matter
    Then Okufre uses Opus; Jesse uses Sonnet, or Opus only on a story Okufre marked "# Hard: yes"; Hyma and Marie use Sonnet;
      Justin uses Haiku, or Sonnet only to write a rollback summary; and Dan uses Sonnet or higher

  Scenario: Fable is never used
    Given any agent file or session in the build process
    When a model is chosen
    Then it is never Fable

  Scenario: Jesse builds until the usage limit stops him
    Given several Ready to build stories
    When Jesse (developer) builds them in order and the Claude usage limit stops him partway through a story
    Then that story's branch is pushed, the story stays In progress, and his last commit says where he stopped
    And the next run finishes that story before starting another

  Scenario: Status has one home
    Given the "Agent Hub stories" board and Dan's board sync exist
    When a story's status changes
    Then it changes on the board only, and the brief, README and rulebooks read it from there
    And stories.md lists the story and its file with no Status column

  Scenario: Waiting on me is never a yes
    Given a pull request labeled "needs-approval" that has waited on me for a day
    When Dan writes the morning brief
    Then it's listed again under waiting on me, with how many days
    And after three days with no word from me, its story goes back to Backlog and nothing merges

  Scenario: Small metrics in the brief
    Given stories finished, retries and failed checks in the last 7 days
    When Dan writes the morning brief
    Then one line gives stories finished, retries, failed checks and the average time from Ready to build to Done

  Scenario: Metrics are reviewed on Saturdays
    Given the every-other-Saturday agent review runs
    When it looks back over the last two weeks
    Then it shows stories finished, retries, failed checks and the average time from Ready to build to Done, next to the two weeks before
    And any agent change it suggests from them is a draft for my yes

  Scenario: Lessons are pruned
    Given an agent rulebook with more than 10 lessons, or duplicate or stale ones
    When the every-other-Saturday agent review runs
    Then it suggests merging duplicates, dropping stale ones and moving settled ones into the rules, leaving at most 10

# Test script
# 1. Manual: read the next morning brief -> expect stories in priorities.md order, a source and a reason per story, and work starting in that order with no reply from me.
# 1b. Manual: tell Claude to move a story up -> expect it built next and the override in the next brief.
# 2-3. Manual: draft test stories naming one file three and then four times -> expect no change, then "# Merge after:" lines on all four.
# 4. Manual: on a test repo, ask Justin for a rollback -> expect a revert PR with the four-part summary, not merged.
# 5-6. Automated test "Each agent uses its set model": a CI check reads each agent file's model and fails on a wrong model or on "fable".
# 7. Manual: stop a test build session partway through a story -> expect the branch pushed, the story In progress with a note of where it stopped, and the next run resuming it first.
# 8. Manual: with the board built, change a test story's status -> expect it on the board only.
# 9. Manual: leave a test needs-approval PR for one day, then three -> expect it flagged, then back in Backlog and unmerged.
# 10. Manual: read a brief after a test week -> expect the metrics line.
# 10b. Manual: run a test agent review -> expect the two-week metrics next to the two weeks before.
# 11. Manual: give a test rulebook 12 lessons, run the review -> expect a pruning suggestion down to 10.
