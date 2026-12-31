# Status: approved 2026-12-31
# Epic: none
# Priority: P3
# Size: Small
# Visual: no (Agent Hub has no screens)
# Security: yes (a workflow that can write to the repo now deletes branches)
# Labels: needs-approval, sensitive-change
# Out of scope: deleting the old branches the owner hasn't decided on; branches of pull requests closed without merging; turning GitHub's setting on for him (that needs a token that could also delete the whole repo)
# Sensitive (DEVOPS.md list): yes, CI: the release gate's script and the daily check's script. Waits for the owner's okay.
# Branch: claude/project-thread-2lx7jh off the open release branch (DEVOPS.md)
# Files: devops/template/.github/scripts/release-gate.sh, devops/template/.github/scripts/test-release-gate.sh, .github/scripts/project-check.sh, tests/project-check.sh, devops/claude-global/commands/adopt-agent-hub.md, tests/adopt-agent-hub.sh, devops/README.md, agents/release-manager.md
# From: the owner, 2026-12-31: "This should be in our standard github actions to delete branches automatically whenever they are merged. Justin should make sure it happens." And: "fine we will do another release for it. but yeah if its just a rule i need to turn on let me know."
# Why: 229 merged branches had piled up on his PC, and he had to ask for the cleanup.
# Checked 2026-12-31: GitHub's own "Automatically delete head branches" setting works when the owner merges (release/2026-12-30c went 2 seconds after #241 merged). People report that it skips merges made by an app's token (https://github.com/orgs/community/discussions/63409), and the gate merges with one. Not tried here yet. So the setting covers his merges and the gate deletes after its own.
# Okufre's call (a guess, not the owner's): the daily check looks at whether merged branches are really gone, not at the setting. Its token only reads, and GitHub may not show the setting to it. It looks back 7 days.
# Definition of done: see "Definition of done" in agents/solution-architect.md

Feature: Merged branches get deleted, and Justin makes sure of it
  As the owner of my repos
  I want a branch deleted once its pull request has merged
  So that old branches never pile up again

  Scenario: The gate deletes the branch it merged
    Given a feature pull request that passed every gate check
    When the gate merges it
    Then the gate deletes its branch
    And a branch GitHub already deleted is not an error

  Scenario: A branch that's still needed stays
    Given a pull request the gate merged
    When its branch has a newer commit, or another open pull request uses it, or the gate can't tell
    Then the branch stays and the gate's comment says why

  Scenario: The morning brief names merged branches that are still there
    Given a pull request that merged in the last 7 days and its branch still exists with nothing new on it
    When the daily check writes the brief
    Then the brief names the branch, links its repo's setting and says to delete it
    And protected branches and branches with newer commits aren't named
    And a repo it couldn't read is said to be unread, not clean

  Scenario: A new repo gets the setting when it joins Agent Hub
    Given a repo being set up with /adopt-agent-hub
    When the setting is off
    Then my list of steps says how to turn it on, with a link
    And any branch that stays open for good gets protected first
    And setup isn't finished until the setting is read back as on

  Scenario: Justin's rulebook says it's his job
    Given agents/release-manager.md
    When it's read for merged branches
    Then a job says who deletes them and how he checks
    And he still never deletes a branch that hasn't merged

# Test script
# 1-2. Automated tests of those names in devops/template/.github/scripts/test-release-gate.sh: the real script against a stand-in gh.
# 3. Automated test in tests/project-check.sh: the real daily check on made-up repos.
# 4-5. Automated tests in tests/adopt-agent-hub.sh, which read the command and the rulebook and run the command's own read.
# After main (a look for the owner, not a scenario): the next feature the gate merges -> its branch is gone from the branches page.
