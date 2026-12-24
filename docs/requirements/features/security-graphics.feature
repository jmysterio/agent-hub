# Status: approved 2026-12-23
# Epic: Security agent
# Visual: no (visual_paths in .github/release-gate.json is empty)
# Security: no (Agent Hub's own rules and scripts; no app, no sign-in, nobody's data)
# Out of scope: the branch map and the lessons chart, which don't name reviewers; a new graphic; app repos
# Sensitive (DEVOPS.md list): none (words and diagrams)
# Branch: feature/security-agent off the open release branch (DEVOPS.md)
# Files: README.md
# Merge after: none
# From: my ask, 2026-12-23: "Once we decide on the security policies we should update any relevant documentation and graphics."
# Why: the README is how I see the process at a glance, and it would be wrong the day Vera starts.
# Definition of done: see "Definition of done" in agents/solution-architect.md

Feature: Vera in the README and its graphics
  As the owner of Agent Hub
  I want the README's graphics and file list to show the security agent
  So that the picture matches how the work really moves

  Scenario: The graphics show where Vera sits
    Given the agile workflow, the story lifecycle and the agent map in the README
    When I follow a security story through them
    Then it goes from the build to Vera, then to Hyma
    And a fail goes from Vera back to Jesse
    And the lifecycle shows the launch check stopping for me when a risk needs my yes

  Scenario: The README lists the new files
    Given the Map table in the README
    When I look for security
    Then agents/security.md, guides/security.md and scripts/launch-check.py each have a line

  Scenario: Every changed graphic still draws
    Given the README's Mermaid graphics
    When each one is drawn with mmdc
    Then every one draws without an error

# Test script
# 1. The graphics show where Vera sits: tests/security-graphics.sh
# 2. The README lists the new files: tests/security-graphics.sh
# 3. Every changed graphic still draws: tests/security-graphics.sh (NOT VERIFIED where mmdc isn't installed)
