# Status: approved 2026-12-16 (my ask by voice: "keep the five questions for Okufre and Marie, as fairly generic for now")
# Epic: Agile build process
# Visual: no (Agent Hub has no screens)
# Out of scope: copying or cloning the Vibe coding cheat sheet; questions tailored to one kind of app
# Sensitive (DEVOPS.md list): devops/template/DEVOPS.md (one line), so the pull request waits for me
# Branch: feature/marie-vibe-coding-helper off the open release branch (DEVOPS.md)
# Definition of done: see "Definition of done" in agents/solution-architect.md
# Tests: tests/interview.sh

Feature: Okufre and Marie interview me first, and Marie uses the Vibe coding cheat sheet
  As the product owner
  I want five questions from Okufre, then five from Marie when it has a screen, before any draft
  So that I get help with the vision and the design words I don't know yet

  Scenario: Okufre interviews first, every time
    Given I ask for a new feature, story or app
    When Okufre starts the story, by himself or through /start-feature
    Then he asks his five questions, skipping any my request already answers, before he drafts
    And after the draft he asks three questions at most

  Scenario: Marie interviews next when it has a screen
    Given the request has a screen
    When Okufre's interview is done
    Then Marie asks her five look questions, skipping any my request already answers

  Scenario: Marie finds the words with the cheat sheet
    Given my answer needs a design word I don't know
    When Marie opens the matching section of https://ajtraveldiary.github.io/vibecodinghelper/
    Then she names the term, writes it in the story, and never copies or clones the site
