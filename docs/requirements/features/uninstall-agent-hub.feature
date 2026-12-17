# Status: approved 2026-12-17
# Epic: Agent Hub in every repo (story 6, an add-on to the five)
# Visual: no (Agent Hub has no screens)
# Labels: needs-approval, sensitive-change
# Out of scope: repos set up the old way with /adopt-devops (they have DEVOPS.md and no AGENT-HUB.md; the command says so and stops);
#   changing GitHub settings for me; deleting version tags or rewriting git history; undoing the repo's own stories or code
# Sensitive (DEVOPS.md list): yes. A new command that deletes files in other repos, and it changes .github/agent-hub-repos.json,
#   agents/project-manager.md and .github/scripts/project-check.sh in Agent Hub.
# Branch: feature/uninstall-agent-hub off the open release branch (DEVOPS.md). In the repo being cleaned up, the removal goes on
#   feature/uninstall-agent-hub off that repo's open release branch.
# Files: devops/claude-global/commands/uninstall-agent-hub.md, devops/shim/uninstall.sh, tests/uninstall-agent-hub.sh, README.md
# From: my call with Claude on 2026-12-17 ("do we have like an uninstall Agent Hub skill that I can run in that repository that will
#   decommission, revert, whatever we want to call it, Agent Hub out of that repository?")
# Why: I want a safe way back out if bringing Agent Hub into a repo goes badly.
# Assumptions (Okufre's calls):
#   - A new command, /uninstall-agent-hub, that I run on my laptop inside the repo, like /adopt-agent-hub. update-my-pc.ps1 already
#     copies every command, so no installer change is needed.
#   - It removes only what the Agent Hub setup adds: AGENT-HUB.md, the "## Process" section in CLAUDE.md (and CLAUDE.md itself only
#     when nothing else is left in it), and .github/workflows/version-tag.yml plus .github/scripts/next-version-tag.sh when they match
#     Agent Hub's copies. A file I changed by hand is listed, not removed, and I decide.
#   - It works like the setup in reverse: one plan, my OK, then two pull requests that I merge (one in the repo, one in Agent Hub that
#     takes the repo off the update list and Dan's project list). Merge commits only, never a squash, never a push to main.
#   - With no open release branch in that repo, it cuts release/<today> from main and the feature pull request goes into it.
#   - Version tags and old commits stay. It's a new commit that removes files, not a rewrite of history, so I can always put Agent Hub back.
#   - The hold on other repos ("Other repos: ready" in priorities.md) doesn't stop this command, because it only takes Agent Hub out.
#     It's still built and tested in Agent Hub and on a throwaway repo only.
#   - Ready to build, not Backlog: I asked for it in today's build.
# Definition of done: see "Definition of done" in agents/solution-architect.md

Feature: Take Agent Hub back out of a repo
  As the product owner trying Agent Hub in a new repo
  I want one command that removes Agent Hub from that repo
  So that I can back out cleanly if it goes badly

  Scenario: Agent Hub comes out of a repo
    Given a repo set up with /adopt-agent-hub
    When I run /uninstall-agent-hub there and say OK to its plan
    Then a pull request into that repo's release branch removes AGENT-HUB.md, the Process section in CLAUDE.md and the version-tag files
    And a pull request in Agent Hub takes the repo off the update list and Dan's project list
    And nothing merges until I merge it

  Scenario: The repo's own work stays
    Given the repo has its own code, stories in docs/requirements, other CLAUDE.md sections and version tags
    When the removal pull request opens
    Then its changed files list shows only the Agent Hub files from the plan, and the tags and old commits are still there

  Scenario: A file I changed by hand
    Given I edited the Process section in CLAUDE.md after the setup
    When I run /uninstall-agent-hub
    Then the plan shows my edits and asks whether to remove that section, and nothing changes until I answer

  Scenario: A repo without Agent Hub
    Given a repo with no AGENT-HUB.md
    When I run /uninstall-agent-hub
    Then it says the repo doesn't use Agent Hub and changes nothing

  Scenario: Uncommitted work in the repo
    Given the repo has uncommitted changes
    When I run /uninstall-agent-hub
    Then it stops, asks what to do with them and discards nothing

# Test script
# 1. Automated: tests/uninstall-agent-hub.sh "Agent Hub comes out of a repo" on a throwaway repo set up by devops/shim/adopt.sh -> only the shim
#    and version-tag files are gone. Manual: run it on a throwaway GitHub repo -> two pull requests, neither merged.
# 2. Automated: tests/uninstall-agent-hub.sh "The repo's own work stays" -> other files, CLAUDE.md sections and tags unchanged.
# 3. Automated: tests/uninstall-agent-hub.sh "A file I changed by hand" -> the edited section is reported and left in place.
# 4-5. Automated: tests/uninstall-agent-hub.sh cases of those names -> nothing changes.
