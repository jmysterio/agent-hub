# Status: approved 2026-12-24
# Epic: none
# Visual: no (Agent Hub has no screens)
# Security: yes (new packages, and voice models downloaded from the internet)
# Labels: needs-approval, sensitive-change
# Out of scope: the full video; delivering anything to the video folder; background music
# Sensitive (DEVOPS.md list): yes, big new dependencies: Kokoro and Piper with their voice models, kept outside the repo. Waits for the owner's okay.
# Branch: feature/training-video-scene off the open release branch (DEVOPS.md)
# Files: training/, training/docs/tts-benchmark.md (new)
# Merge after: training-video-script
# From: the owner's training video spec (docs/superpowers/specs/2026-12-25-training-video-design.md), plan approved 2026-12-24
# Why: one scene made end to end shows the whole chain works before ten are made.
# Owner's call, 2026-12-24: four pull requests, one per story, so each can be reviewed on its own. That's why these four aren't one epic on one branch.
# Definition of done: see "Definition of done" in agents/solution-architect.md

Feature: One finished scene, with a voice and without
  As the owner of Agent Hub
  I want one scene made from start to finish
  So that I can hear and see the style before the whole video is made

  Scenario: A stopped render picks up where it was
    Given a render stopped halfway through a step
    When I run it again
    Then it redoes that step and reuses the finished ones

  Scenario: Names are said right
    Given narration with Okufre, Hyma, CI and NEON//OPS
    When the voice reads it
    Then it is given Oh koo frey, Hi-mah, C I and Neon Ops

  Scenario: No voice still makes a video
    Given neither voice program works
    When I render the scene
    Then I get a video with on-screen text, timed for reading, and no sound track
    And its record says which voices failed and why

  Scenario: Two voices are compared on the same words
    Given Kokoro and Piper
    When the benchmark runs
    Then I get both recordings and a table of speed, pacing, size and licence

  Scenario: Slides that don't fit are caught
    Given a slide with more text than fits
    When it is rendered
    Then it fails and names the scene

  Scenario: Broken video files fail the checks
    Given videos that are cut short, silent, black or missing captions
    When the checks run
    Then each one fails with the reason

# Test script
# 1-3, 5-6. Automated tests of those names in training/tests/, run by tests/training-video.sh. Ones that need FFmpeg or a browser say NOT VERIFIED where those are missing, so Hyma runs them where they're installed.
# 4. Two voices are compared on the same words: automated for the table; manual: play both files on the PC -> expect to pick one.
