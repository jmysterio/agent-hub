# Status: draft
# Epic: none
# Priority: P4
# Size: Large
# Visual: no (Agent Hub has no screens)
# Security: no (it renders files already approved, and sends nothing anywhere)
# Out of scope: publishing or uploading; a new voice; changes to the video tools; videos about the dashboard, repositories or pull requests
# Sensitive (DEVOPS.md list): none
# Branch: feature/agent-videos off the open release branch (DEVOPS.md)
# Files: training/videos/
# Merge after: training-video-overview
# From: the owner, 2026-12-25: "each agent will get a short 5 min or less video of their jobs, architecture, use cases."
# Why: the overview shows how the whole team fits together. These show what each agent does.
# Owner's call, 2026-12-25: queue only. It stays in Backlog until the owner takes the word out of its row.
# Okufre's call (a guess, not the owner's): one story for the set, because all seven follow one pattern. When it's picked up, make one agent's video first and get the owner's reaction before the other six. Jesse is a good first one: his job is the easiest to show.
# Okufre's call (a guess, not the owner's): Vera and Hyma go last, after the decision on their roles (ideas.md, #9), or their videos are out of date on arrival.
# Definition of done: see "Definition of done" in agents/solution-architect.md

Feature: A short video for each agent
  As the owner of Agent Hub
  I want one video of 5 minutes or less about each agent
  So that anyone can learn what that agent does without reading its rulebook

  Scenario Outline: Each agent has a video
    Given the approved script for <agent>
    When the finished video is rendered
    Then it is 5 minutes or less
    And it covers the agent's job, its architecture and at least two use cases

    Examples:
      | agent  | role               |
      | Okufre | Solution architect |
      | Jesse  | Developer          |
      | Marie  | Design             |
      | Justin | Release manager    |
      | Dan    | Project manager    |
      | Hyma   | QA                 |
      | Vera   | Security           |

  Scenario: What it says is true
    Given a script about an agent
    When training-video validate runs on it
    Then every claim has evidence from that agent's rulebook or the process docs

  Scenario: Architecture means a picture
    Given the architecture part of a video
    When it plays
    Then a diagram shows what starts the agent, what it reads, what it hands over and to whom

  Scenario: I approve each script
    Given a script I haven't merged into main
    When I ask for the finished video
    Then nothing is made and it says why

  Scenario: Vera and Hyma wait for their decision
    Given the decision on their roles in ideas.md hasn't been made
    When the next agent video is picked
    Then it isn't Vera's or Hyma's

# Test script
# 1. Each agent has a video: automated, reads each finished video's length and its script's three parts.
# 2. What it says is true: automated, training-video validate on each script.
# 3. Architecture means a picture: automated, each script has a diagram scene. Manual: watch it on a phone -> expect the text to be readable.
# 4. I approve each script: already tested by the overview's story.
# 5. Vera and Hyma wait for their decision: manual, read ideas.md #9 before picking the next one.
