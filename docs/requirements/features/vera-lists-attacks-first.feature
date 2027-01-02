# Status: draft
# Epic: none
# Priority: P3
# Size: Small
# Visual: no (Agent Hub has no screens)
# Security: yes (it changes how Vera reviews a security story)
# Labels: needs-approval, sensitive-change
# Out of scope: changing the retry cap; changing what counts as a hole; Hyma's checks
# Sensitive (DEVOPS.md list): yes, Vera's rulebook and the security rules. Waits for the owner's okay.
# Branch: feature/vera-lists-attacks-first off the open release branch (DEVOPS.md)
# Files: agents/security.md, guides/security.md, tests/vera-lists-attacks-first.sh
# Merge after: lesson-root-cause-link
# From: the Saturday agent review, 2027-01-02 (suggestion 1, the owner's pick)
# Why: Vera found a new hole after each fix, so a few pull requests went round many times. #195 had 8 fail reports and closed unmerged, #194 had 7.
# Definition of done: see "Definition of done" in agents/solution-architect.md

Feature: Vera lists every attack up front
  As the owner of Agent Hub
  I want Vera to say on her first report everything she will try
  So that Jesse can fix it all in one go, instead of chasing a new finding after every fix

  Scenario: Her first report lists every attack
    Given a security story is ready for Vera
    When she posts her first report on its pull request
    Then the report has an "Attacks I'll run" list
    And every attack she tries on that story is on the list

  Scenario: A later report only adds an attack with a reason
    Given Vera posted her first report with its list
    When she adds an attack in a later report
    Then the new attack is marked new
    And it says why the fix opened it, or that she missed it the first time

  Scenario: A miss on the list becomes a lesson
    Given Vera added an attack she could have listed the first time
    When the story merges or stops at the retry cap
    Then her rulebook gets a dated lesson about it

# Test script
# 1. Her first report lists every attack: automated test "Her first report lists every attack" (the rulebook and its report template name the list)
# 2. A later report only adds an attack with a reason: automated test "A later report only adds an attack with a reason"
# 3. A miss on the list becomes a lesson: manual: on the next security story, read Vera's reports -> expect a lesson for each attack marked "missed the first time"
