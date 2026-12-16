# Status: approved 2026-12-15
# Epic: Agile build process
# Visual: no (Agent Hub has no screens)
# Out of scope: fixing the issues (each fix becomes a story or a small fix as usual); GitHub Projects boards
# Sensitive (DEVOPS.md list): none (agents use gh with the access they already have; three new labels per repo)
# Branch: feature/agent-issues off the open release branch (DEVOPS.md)
# Definition of done: see "Definition of done" in agents/solution-architect.md
# Assumptions: three labels in each repo, to check: "bug" (a defect, or a story that never got resolved), "process" (a gap in how the agents
#   work) and "design" (a design finding left for later). The issue body names the agent that opened it and links the story, PR or check.
#   The bi-weekly agent review is the every-other-Saturday review starting 2026-12-19.
#   A story written from an issue waits for my review like any story (my call, 2026-12-15): Dan reads it to me in the morning brief, I merge it, and it's Ready to build once on main.
#   Okufre adds a fourth label, "needs-decision", when an issue waits on me, and "urgent" with "bug" when a bug needs the fast lane (build-loops.feature). ("needs-approval", "visual-change" and "sensitive-change" are story and pull request labels, in merge-checks.feature.) A story written from an issue starts with "# From issue: #<n>";
#   Okufre comments the story's PR link on the issue, and the release PR that builds it says "Closes #<n>", so the issue closes when it reaches main.

Feature: Agents file labeled GitHub issues, and Okufre turns them into stories
  As the product owner
  I want gaps, bugs and loose ends found during the build week to become GitHub issues, each answered with a story
  So that nothing found by an agent gets lost and every issue ends in a fix or a decision

  Scenario: An agent opens a labeled issue
    Given Hyma (QA), Jesse (developer), Marie (design) or Justin (release manager) finds a bug, a gap or an update that won't be fixed in the current work
    When the agent records it
    Then a GitHub issue opens in that repo with one of the labels "bug", "process" or "design", naming the agent and linking where it was found

  Scenario: Unresolved story becomes a bug
    Given a story that came back to me after the two-fix cap, or a rejected PR that was never reworked
    When Justin (release manager) closes out the release
    Then a "bug" issue opens that links the story's .feature file

  Scenario: Dan keeps issues on the backlog
    Given open issues with any of the three labels
    When Dan (project manager) writes the morning post
    Then the backlog line counts open issues per project and label

  Scenario: New bugs and process issues are in the next morning brief
    Given a "bug" or "process" issue opened since the last brief
    When Dan (project manager) writes the morning post
    Then it lists the issue with its project, one line on what it is, and what Okufre did about it
    And it doesn't wait for the Saturday agent review

  Scenario: Bi-weekly agent review pulls the issues
    Given issues labeled "bug", "process" or "design" opened in the last two weeks
    When the every-other-Saturday agent review runs
    Then it looks back over each one (already reported in the daily briefs) with its repo, label and the agent that opened it, to suggest agent changes

  Scenario: Okufre turns an issue into a story
    Given a new labeled issue that needs no decision from me
    When Okufre (solution architect) reviews it in the next morning check
    Then a story with a proposed solution is written, starting "# From issue: #<n>"
    And it waits for my review like any story, and Jesse builds it once it reaches main
    And the issue gets a comment linking the story

  Scenario: An issue that needs my decision
    Given a new issue where the fix depends on a choice only I can make
    When Okufre reviews it
    Then the issue gets the "needs-decision" label and a comment with the question and the options
    And it comes to me instead of becoming a story

  Scenario: Okufre picks up new issues before the morning brief
    Given an open issue I opened that has no story and no "needs-decision" label
    When the daily project check runs in the morning
    Then Okufre writes its story first, with no code, on its own feature/issue-<n> branch
    And a pull request into the open release branch says "Story for #<n>", is labeled "needs-approval" and "user story" and waits for me to merge it
    And the issue gets its link
    And Dan reads me its story and every scenario word for word in the morning brief
    And an issue opened by anyone else is listed in the brief and not written up

  Scenario: Jesse starts once a story reaches main
    Given a story became Ready to build since the last morning check
    When the next morning check has posted the brief
    Then Jesse is handed the story to build on its own feature branch, in priorities.md order
    And if I say "build it" in the chat, he starts right away instead

  Scenario: The issue closes when its fix reaches main
    Given a story written from issue #<n> has been built
    When I merge the release PR into main
    Then issue #<n> closes, because the release PR says "Closes #<n>"

# Test script
# 1-2. Manual: in a test repo, have an agent record a gap, and leave a story stuck past the cap -> expect labeled issues naming the agent and linking the source.
# 3. Manual: run the morning check with open labeled issues -> expect the backlog counts.
# 3b. Manual: open a test "bug" and a test "process" issue, run the next morning check -> expect both listed with what Okufre did, no Saturday wait.
# 4. Manual: run the agent review -> expect the two-week list.
# 5-6. Manual: open one plain issue and one that needs a choice in a test repo -> expect a story pull request linked from the first (Jesse builds it once it's on main, see 6c), and the
#      "needs-decision" label with a question on the second.
# 6b. Manual: open a test issue the evening before -> expect a story pull request on feature/issue-<n> in the next morning brief, and none for an issue opened by another account.
# 6c. Manual: merge a test story into main, run the next morning check -> expect Jesse handed it after the brief, on its own feature branch.
# 7. Manual: merge a test release PR that says "Closes #<n>" -> expect the issue closed.
