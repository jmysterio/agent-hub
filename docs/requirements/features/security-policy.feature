# Status: approved 2026-12-23
# Epic: Security agent
# Visual: no (visual_paths in .github/release-gate.json is empty)
# Security: no (Agent Hub's own rules and scripts; no app, no sign-in, nobody's data)
# Labels: needs-approval, sensitive-change
# Out of scope: the agent that checks these rules (security-agent); blocking a merge (security-gate); the launch check (security-launch-check); changing any app repo; the approval list in DEVOPS.md ("Stop and ask first"), which is about what waits for me, not about how an app is built
# Sensitive (DEVOPS.md list): yes, CI settings: .github/rulebook.json lists the sections guides/security.md must have. Waits for my okay.
# Branch: feature/security-agent off the open release branch (DEVOPS.md)
# Files: guides/security.md (new), guides/ai-features.md, guides/build-standards.md, guides/playbook.md, .github/rulebook.json
# Merge after: none
# From: my ask, 2026-12-23: "If we have any rules items in other agents that should be moved to a specific security agent then lets take all the best policies and combine them. Your security rules come down to eight, and an app has to meet them before real users get it."
# Why: my security rules sit in four guides and one app's notes, so no one place says what an app has to meet.
# My words: the eight rules (Data, Sign-in, Access, Secrets, Privacy, Payments, Uploads and AI, Recovery), and "Every app also gets tested against the 14 attacks from that reel, like faking a payment or changing an ID in the URL when applicable. Some apps can't be fully tested until it has a real server."
# Okufre's call (a guess, not the owner's): the 14 attacks are a starter list. The reel's own list isn't in any repo, so it gets merged in if I paste it.
# Definition of done: see "Definition of done" in agents/solution-architect.md

Feature: One page of security rules
  As the owner of Agent Hub
  I want my security rules and the attacks to test on one page
  So that every app is held to the same list and no rule lives in two places

  Scenario: The eight rules and the 14 attacks are on one page
    Given guides/security.md
    When I read it
    Then it lists the eight rules by number and name, each with how it's checked
    And it lists 14 attacks, each with what it tries, when it applies, what blocked looks like and the rule it tests

  Scenario: Every result is one of four words
    Given an app or a story is checked against the page
    When a rule or an attack gets a result
    Then it's pass, fail, doesn't apply, or can't test until there's a server
    And the page says the last one is never a pass

  Scenario: Other guides link to the page instead of keeping a copy
    Given the security rules that were in ai-features.md, build-standards.md and playbook.md
    When I look for them there
    Then each of those files links to guides/security.md
    And every rule that moved is on the page, and its old copy is gone

  Scenario: My own private app has one exception, and it ends
    Given an app only I use, on my private network
    When a second person gets in
    Then the page says its own owner password is no longer allowed

# Test script
# 1. The eight rules and the 14 attacks are on one page: tests/security-policy.sh
# 2. Every result is one of four words: tests/security-policy.sh
# 3. Other guides link to the page instead of keeping a copy: tests/security-policy.sh
# 4. My own private app has one exception, and it ends: tests/security-policy.sh
