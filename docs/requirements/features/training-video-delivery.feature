# Status: draft
# Epic: none
# Priority: P4
# Size: Medium
# Visual: no (Agent Hub has no screens)
# Security: yes (it writes into the owner's folders and must never overwrite or publish by itself)
# Labels: needs-approval, sensitive-change
# Out of scope: YouTube, GitHub Releases, README links to videos (later phases)
# Sensitive (DEVOPS.md list): yes, CI: a new workflow, .github/workflows/training-video.yml, started by hand only. Waits for the owner's okay.
# Branch: feature/training-video-delivery off the open release branch (DEVOPS.md)
# Files: training/, .github/workflows/training-video.yml (new), devops/claude-global/skills/training-video/SKILL.md
# Merge after: training-video-overview
# From: the owner's training video spec (docs/superpowers/specs/2026-12-25-training-video-design.md), plan approved 2026-12-24
# Why: finished videos need one safe home, and the skill has to work for the next video and the next repo.
# Owner's call, 2026-12-24: four pull requests, one per story, so each can be reviewed on its own. That's why these four aren't one epic on one branch.
# Owner's call, 2026-12-25: not now. The first video is only for the owner, who uploads to YouTube by hand. This waits in the backlog.
# Definition of done: see "Definition of done" in agents/solution-architect.md

Feature: Delivery to my video folder
  As the owner of Agent Hub
  I want finished videos filed in my video folder and the skill ready for other repos
  So that I can make the next video without knowing how it works inside

  Scenario: A finished video lands in my folder
    Given an approved video that passed every check
    When I run training-video deliver
    Then the video, captions, record and review report are in the folder for its version

  Scenario: Drafts and failures stay out
    Given a draft, or a video that failed a check
    When I run training-video deliver
    Then it refuses and the folder is unchanged

  Scenario: A finished video is never overwritten by accident
    Given that version is already in my folder
    When I run training-video deliver
    Then it refuses unless I name the file to replace
    And a replaced version moves to the archive folder

  Scenario: Publishing always refuses for now
    Given any video
    When I run training-video publish
    Then nothing leaves my PC and it says publishing isn't built

  Scenario: Status says what to do next
    Given a half-finished video
    When I run training-video status
    Then it shows each step, draft or approved, and the next command

  Scenario: Another repo can use it
    Given a different repo with its own video script
    When I run a draft render for that repo
    Then the video has that repo's words and none of Agent Hub's

  Scenario: It works from scratch on my PC
    Given an empty workspace
    When I follow training/README.md
    Then the overview video ends up in my video folder

# Test script
# 1-6. Automated tests of those names in training/tests/, run by tests/training-video.sh.
# 7. It works from scratch on my PC: manual, results written to training/docs/acceptance.md against the 14 points in the spec.
