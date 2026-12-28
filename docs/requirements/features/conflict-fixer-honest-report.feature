# Status: draft
# Epic: none
# Priority: P2
# Size: Small
# Visual: no (Agent Hub has no screens)
# Security: no (it changes what the check says after a try; what the AI call is given and can do stays the same)
# Labels: needs-approval, sensitive-change
# Out of scope: making the fixer start after a push (that's conflict-fixer-starts.feature), how Claude resolves a conflict, changing the two-try limit
# Sensitive (DEVOPS.md list): yes, CI: .github/workflows/merge-conflict.yml. Waits for the owner's okay.
# Branch: feature/conflict-fixer-honest-report off the open release branch (DEVOPS.md)
# Files: .github/workflows/merge-conflict.yml, .github/scripts/merge-conflict-check.sh, .github/scripts/test-merge-conflict-check.sh
# Merge after: conflict-fixer-starts
# Fits with: conflict-fixer-starts.feature, which already covers the fixer failing when a push starts it. That one makes the fixer start; this one makes its report true. Build that one first, so this one reports on a fixer that starts.
# From: found by Claude on 2026-12-27 on pull request #205. Actions run 52125620487: the Claude step stopped with "Unsupported event type: push", the conflict was fixed separately in commit 5fc32ac, and the check still commented "Claude fixed the merge conflict".
# Why: the comment looks only at whether the conflict is gone, never at whether Claude's step worked. A false "fixed" also starts the two-try count over.
# Owner's call, 2026-12-27: "Yes" to putting it in the Backlog. Then, 2026-12-28, to moving it to ready: "yes to all your 5 questions."
# Okufre's call (a guess, not the owner's): the workflow hands the script the result of the Claude step, and "fixed" needs both that step's success and a conflict that's gone.
# Definition of done: see "Definition of done" in agents/solution-architect.md

Feature: The merge conflict fixer only says "fixed" when it fixed it
  As the owner of Agent Hub
  I want the comment after a fix try to say what really happened
  So that I can trust it and find out when the fixer is broken

  Scenario: Claude fixed it
    Given Claude's step succeeded and the conflict is gone
    When the check comments on the pull request
    Then the comment says Claude fixed the merge conflict

  Scenario: The conflict is gone but Claude's step failed
    Given Claude's step failed and someone else fixed the conflict in the meantime
    When the check comments on the pull request
    Then the comment says the conflict is gone, but Claude's fix failed, with the link to the run
    And it doesn't say Claude fixed it

  Scenario: Claude's step failed and the conflict is still there
    Given Claude's step failed and the pull request still has the conflict
    When the check comments on the pull request
    Then the comment tags me and says Claude couldn't fix it, with the link to the run

  Scenario: A failed try still counts
    Given Claude's step failed and the conflict is gone
    When the same pull request gets a new conflict
    Then the failed try still counts toward the two-try limit

# Test script
# 1-4. Automated tests of those names in .github/scripts/test-merge-conflict-check.sh, with its stand-in gh; test 2 also reads the workflow to check that it hands over the Claude step's result.
