# Status: approved 2026-12-24
# Epic: none
# Visual: no (Agent Hub has no screens)
# Security: yes (it reads repo text, which nobody should trust as instructions, and adds packages)
# Labels: needs-approval, sensitive-change
# Out of scope: making sound or pictures; changing any doc the audit finds wrong; the Atmosphere look
# Sensitive (DEVOPS.md list): yes, big new dependencies: Python and Node packages under training/, pinned in the plan. Waits for the owner's okay.
# Branch: feature/training-video-script off the open release branch (DEVOPS.md)
# Files: training/ (new), tests/training-video.sh (new), devops/claude-global/skills/training-video/SKILL.md (new), .gitignore, tools.md, README.md
# Merge after: none
# From: the owner's training video spec (docs/superpowers/specs/2026-12-25-training-video-design.md), plan approved 2026-12-24
# Why: a video that teaches something wrong is worse than no video, so the words are checked and approved before anything is made.
# Owner's call, 2026-12-24: four pull requests, one per story, so each can be reviewed on its own. That's why these four aren't one epic on one branch.
# Definition of done: see "Definition of done" in agents/solution-architect.md

Feature: A checked script for the overview video
  As the owner of Agent Hub
  I want an overview script where every claim is backed by the repos
  So that I approve true words once, before anything is rendered

  Scenario: The doctor says what's missing
    Given a computer without FFmpeg
    When I run training-video doctor
    Then it names FFmpeg and how to install it
    And it installs nothing

  Scenario: A claim without proof is refused
    Given a script with a sentence no evidence supports
    When I run training-video validate
    Then it fails and names the scene and sentence

  Scenario: Proof that went out of date is refused
    Given a claim whose source text has changed on the repo's main branch
    When I run training-video validate
    Then it says the source changed since the claim was written

  Scenario: Humanizer can't change the facts
    Given a rewrite that drops a "never", a number or a product name
    When the rewrite is compared with the technical script
    Then the change is listed as an error with its scene

  Scenario: Only my merge approves a script
    Given a script that isn't on main, or that changed after I merged it
    When the approval check runs
    Then the script counts as not approved, with the reason

  Scenario: The video looks like the app
    Given the theme and the dashboard's Classic colors
    When one color changes in the app
    Then the check names the color that no longer matches

  Scenario: The overview script is ready to read
    Given the overview script
    When I open its pull request
    Then I see the script in plain Markdown, its evidence, the doc mismatches found and the plan for each scene
    And it covers all ten subjects in the spec and is estimated at 5 to 7 minutes

# Test script
# 1-6. Automated tests of those names in training/tests/, run by tests/training-video.sh. They use small made-up repos and a stand-in gh.
# 7. The overview script is ready to read: automated for the ten subjects, the length and the Markdown matching the script. Manual: read script.md -> expect ten scenes you'd be happy to hear.
