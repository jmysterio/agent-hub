# Status: approved 2026-12-24
# Epic: none
# Visual: no (Agent Hub has no screens)
# Security: no (it renders files already approved, and sends nothing anywhere)
# Out of scope: publishing; other videos; the Atmosphere look
# Sensitive (DEVOPS.md list): none
# Branch: feature/training-video-overview off the open release branch (DEVOPS.md)
# Files: training/
# Merge after: training-video-scene
# From: the owner's training video spec (docs/superpowers/specs/2026-12-25-training-video-design.md), plan approved 2026-12-24
# Why: this is the video itself.
# Owner's call, 2026-12-24: four pull requests, one per story, so each can be reviewed on its own. That's why these four aren't one epic on one branch.
# Owner's call, 2026-12-25: a slight zoom in on the part being talked about, as long as each graphic is seen whole for plenty of its time. Dashboard pictures may be cropped.
# Definition of done: see "Definition of done" in agents/solution-architect.md

Feature: The complete Agent Hub overview video
  As the owner of Agent Hub
  I want the full overview video made from the script I approved
  So that anyone can learn how Agent Hub and its dashboard fit together

  Scenario: An unapproved script doesn't render
    Given a script I haven't merged into main
    When I run training-video render
    Then nothing is made and it says why

  Scenario: A draft always says draft
    Given an unapproved script
    When I run training-video render with --draft
    Then the file name, its record and every slide say DRAFT

  Scenario: Only what changed is made again
    Given a finished render
    When one scene's words change in a draft
    Then only that scene, the sound track and the final join are made again

  Scenario: Three visual styles
    Given scenes marked presentation, animated explainer and technical deep dive
    When they are rendered
    Then each has its own layout in the app's colors and type

  Scenario: The whole picture first
    Given a graphic with one part being talked about
    When the camera moves closer to that part
    Then the whole graphic is on screen for at least half of its time, before and after

  Scenario: Made-up data is labelled
    Given a screenshot showing the app's demo data
    When it appears in the video
    Then the words Demo data are on screen

  Scenario: The overview is ready to watch
    Given my approved script
    When the full render finishes
    Then the video is 1080p, 5 to 7 minutes with a voice, and passes every check
    And a contact sheet and a scene by scene report sit beside it

# Test script
# All run by tests/training-video.sh, from training/tests/.
# 1. An unapproved script doesn't render: test_unapproved_script_does_not_render.
# 2. A draft always says draft: test_draft_renders_and_says_so_everywhere.
# 3. Only what changed is made again: test_editing_one_scene_redoes_only_that_scene_and_the_join.
# 4. Three visual styles: test_three_visual_styles draws one scene of each -> big words, a diagram with one part lit, and numbered code, all in the app's colors and type. test_a_scene_looks_like_the_style_it_is_marked_as -> a scene that doesn't match its mark is refused.
# 5. The whole picture first: test_a_picture_is_seen_whole_for_at_least_half_its_time.
# 6. Made-up data is labelled: test_draft_and_demo_data_are_labelled.
# 7. The overview is ready to watch: test_the_finished_video makes a finished video from a small approved script -> 1080p, every check passes, and the contact sheet and the report sit beside it. The 5 to 7 minute limit: test_a_whole_video_has_a_length_to_keep_to.
#    Manual, for the owner, after the release is on main: the real overview renders only from the script merged there. Watch it -> expect every scene to be clear and right.
