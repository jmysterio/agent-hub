# Status: approved 2026-12-15
# Epic: Agile build process
# Visual: no (Agent Hub has no screens)
# Out of scope: merging anything into main (always mine)
# Sensitive (DEVOPS.md list): yes. The release gate script and workflow (CI).
# Branch: feature/merge-checks off the open release branch (DEVOPS.md)
# Definition of done: see "Definition of done" in agents/solution-architect.md
# Assumptions: the release gate's checks are the release gate's existing checks plus two new ones: Hyma passed the story and the
#   three-stories-per-file limit (Okufre's merge order). In Agent Hub, the Rulebook check is a required CI check too (my yes, Dec 15 2026). The gate already checks a release/* base, green CI, up to date with no conflicts,
#   merge commits, an approved story, a code review comment, listed tests and Dependabot alerts; those stay as they are.
#   One change to existing gate checks: the base must be the open release branch (today's), not any release/* branch. A fix story with
#   "# From issue: #<n>" is approved only once it's on main, like any story (my call, Dec 15 2026: I review and merge Okufre's issue stories).
#   Labels: every such change gets "needs-approval" plus a type label, "visual-change" or "sensitive-change" (both if it's both).
#   Okufre adds "# Labels: needs-approval, visual-change" (or sensitive-change) to a story tagged visual or naming anything on the sensitive list;
#   The release gate adds the same GitHub labels to its PR, and to any PR whose changed files hit the visual or sensitive list even if the story didn't say so.
#   Visual list = visual_paths, sensitive list = sensitive_paths, both in .github/release-gate.json.
#   My approval is taking the needs-approval label off (myself, or Claude on my word) or my own merge of that PR; a GitHub approving review isn't possible on my own PRs.
#   Merging is Justin's (my call, Dec 15, issue #62): GitHub's auto-merge stays off because I won't pay for it. Justin (release manager)
#   merges once Hyma's pass, green CI and the gate's "would merge" all name the newest commit (agents/release-manager.md, job 7).

Feature: Merge checks before a feature reaches the release branch
  As the product owner
  I want a feature merged into the release branch only when Hyma's and the release gate's checks are all green, with Dan told
  So that the release branch only gets work that's been checked, and I hear about it in the morning

  Scenario: All checks green, Justin merges
    Given Hyma passed the story and every one of the release gate's checks is green, all on the newest commit
    When the release gate says it would merge
    Then Justin (release manager) merges that commit into the open release branch with a merge commit, without waiting for me

  Scenario: Visual or sensitive change waits for my approval
    Given a feature pull request labeled "needs-approval" where Hyma's and the release gate's other checks are all green
    When the release gate check runs
    Then nothing merges until I approve it
    And Justin doesn't merge it while the label is on
    And after I take the label off, the gate looks again and Justin merges it with a merge commit

  Scenario Outline: The labels go on the story and the pull request
    Given a story that <kind>
    When Okufre writes it and Jesse's pull request opens
    Then the story's "# Labels:" line and the pull request's GitHub labels are both "<labels>"

    Examples:
      | kind                                              | labels                                              |
      | Okufre tagged visual                              | needs-approval, visual-change                       |
      | names something on the sensitive list             | needs-approval, sensitive-change                    |
      | is visual and names something on the sensitive list | needs-approval, visual-change, sensitive-change   |

  Scenario: Labels added when the changes show it
    Given a pull request whose story has no needs-approval label but whose changes touch the visual or sensitive list
    When the release gate runs
    Then the release gate adds "needs-approval" and the matching type label to the pull request, and it waits for me

  Scenario: One of the release gate's checks fails
    Given a feature pull request where one of the release gate's checks is red
    When the release gate runs
    Then nothing merges
    And the release gate opens a labeled issue naming the failed check, and the work goes back through the loops

  Scenario: Wrong base branch
    Given a feature pull request into main or into an older release branch
    When the release gate runs
    Then the base check fails and nothing merges

  Scenario: Issue fix story waits for approval like any story
    Given a feature built from a story with "# From issue: #<n>" that isn't on main yet
    When the release gate runs
    Then the approved-story check fails and the feature waits for me, as for any story

  Scenario: Rulebook check stops a mangled agent file
    Given an Agent Hub pull request that breaks a link, names a file that's gone, or drops a section an agent needs
    When the Rulebook check runs on the pull request
    Then it fails and names each problem with its file and line
    And Justin doesn't merge it, because the Rulebook check is a required check in .github/release-gate.json

  Scenario: Dan hears about every pass, fail and merge
    Given Hyma or the release gate passed or failed a story, or Justin merged a feature, since the last brief
    When Dan (project manager) writes the morning brief
    Then the brief lists each one with its story and project
    And it lists every open story and pull request labeled "needs-approval", with its type label (visual-change, sensitive-change or both) and whether its checks are green

# Test script
# 1-4. Automated tests of those names in test-release-gate.sh (one per new or changed check).
#      Manual: on a test repo, pass a non-visual PR through Hyma -> expect Justin's merge commit on the release branch, main untouched.
# 5-7. Automated tests of those names in test-release-gate.sh (label present -> no merge; each Examples row; labels added from changed files).
#      Manual: approve a labeled test PR -> expect Justin's merge only after I take the label off.
# 8. Automated: test-rulebook-check.sh (broken link, broken heading link, missing section, new agent file, missing file, named path gone);
#    CI job "Rulebook check" runs it and the real check on every pull request.
# 9. Manual: read the next brief after a test pass, a test fail, a merge and an open labeled PR -> expect all four listed.
