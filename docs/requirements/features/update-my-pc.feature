# Status: approved 2026-12-15
# Epic: Agile build process
# Visual: no (Agent Hub has no screens)
# Security: yes (since "The guard blocks when it crashes": it decides what happens when the push guard fails)
# Labels: needs-approval, sensitive-change
# Out of scope: per-repo adoption (that is adopt-agent-hub.feature); Mac or Linux; running it on a schedule
# Sensitive (DEVOPS.md list): no for this story file. The script itself copies devops/claude-global/hooks/git-guard.sh to the PC but doesn't change it. If building it needs a change under devops/claude-global/hooks/, that change is sensitive and waits for me.
# Branch: feature/update-my-pc off the open release branch (DEVOPS.md); "The guard blocks when it crashes": feature/guard-crash-blocks; "The guard's test names every rule it checks": feature/guard-test-names-checks
# Added 2026-12-31, "The guard blocks when it crashes": I chose it. Without it, Claude Code runs the command anyway when the guard crashes. The catch: a broken guard stops every Bash and PowerShell command until I fix it or take the hook out of settings.json (devops/README.md says how). Needs Claude Code 2.1.295 or later. This part is sensitive (a file under devops/claude-global/hooks/).
# Definition of done: see "Definition of done" in agents/solution-architect.md
# Assumptions: one PowerShell script in Agent Hub (for example devops/claude-global/update-my-pc.ps1) that I run on my Windows PC after an Agent Hub release.
#   It's a script, not a slash command, because a command can't install itself. It replaces steps 2 to 4 of "Install (one time)" in devops/README.md.
#   It only touches my own ~/.claude folder (commands, hooks, settings.json, CLAUDE.md). It never deletes a file.
# From: my call with Claude on 2026-12-15 ("Shouldn't those types of things be copied over with the adopt Agent Hub skill?" ... "Yes, write up a story.")
# Why: today I copy the global commands, the hook and the CLAUDE.md sections by hand after each Agent Hub change, one step at a time, and it's easy to miss one.

Feature: Update my PC from Agent Hub
  As the product owner
  I want one script that copies Agent Hub's global files onto my PC
  So that my Claude Code setup matches the latest Agent Hub without copying files by hand

  Scenario: First run on a PC with nothing installed
    Given my ~/.claude folder has none of Agent Hub's commands or hooks
    When I run the update script from the agent-hub folder
    Then it copies every command in devops/claude-global/commands and the git-guard hook into ~/.claude
    And it tells me what it copied

  Scenario: Name clash with a command I made myself
    Given ~/.claude/commands has a file with the same name as an Agent Hub command, and its text is different
    When I run the update script
    Then it names the clash and asks me before replacing that file
    And it saves the old file next to it with ".bak" and the date before it replaces anything

  Scenario: Nothing changed since the last run
    Given my PC already has the latest Agent Hub files
    When I run the update script
    Then it changes nothing and says everything is up to date

  Scenario: Global CLAUDE.md sections stay in step
    Given my global CLAUDE.md has older copies of the "DevOps baseline" and "Tools" sections from devops/claude-global/claude-md-addition.md
    When I run the update script
    Then it shows me the before and after of just those two sections and asks before saving
    And it never duplicates a section or touches the rest of the file

  Scenario: Hook settings merged, not overwritten
    Given my ~/.claude/settings.json has settings and hooks of my own
    When I run the update script
    Then it adds the git-guard hook from devops/claude-global/hooks/settings-snippet.json only if it's missing
    And every setting I already had is still there

  Scenario: The guard blocks when it crashes
    Given my ~/.claude/settings.json has no git-guard hook, or has one from before this setting existed
    When I run the update script
    Then the hook is set to stop the command if the guard itself crashes or can't start
    And it keeps the old settings.json, changes nothing else in it, and says what it did
    But if I chose a value for that setting myself, it's left alone

  Scenario: Hook checked at the end
    Given the update script copied the hook
    When it finishes
    Then it runs the git-guard test and prints the result
    And it reminds me to restart Claude Code

  Scenario: The guard's test names every rule it checks
    Given the git-guard test runs, here or on my PC
    When it finishes
    Then it has printed one line for each rule, saying if it passed or failed
    And a rule that failed is never named as passed
    And a guard that crashes counts as failed, not as letting the command through

# Test script
# 1. On a test Windows user account with an empty ~/.claude, run the script -> expect every command and the hook copied, and a list of what was copied.
# 2. Put a different start-feature.md in ~/.claude/commands, run it -> expect the clash named, a question, and a .bak copy if I say yes.
# 3. Run it again straight away -> expect "everything is up to date" and no file times changed.
# 4. Edit one line of the Tools section in the global CLAUDE.md, run it -> expect a before/after of that section only, a question, and no duplicate section.
# 5. Add a made-up setting to settings.json, run it -> expect the setting kept and the hook present once.
# 6. Run it on a settings.json that already has the git-guard hook -> expect "onFailure": "block" added to that hook, and nothing else changed.
# 7. Expect one PASS line for each of the guard's rules, then "All git-guard tests passed." and the restart reminder.
