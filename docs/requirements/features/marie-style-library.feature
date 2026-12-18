# Status: approved 2026-12-18 (the owner's voice ask: "Add the style library for Marie as well", for Jesse to build today)
# Epic: none
# Visual: no (Agent Hub has no screens; this adds a written guide and Marie's rules)
# Out of scope: saving screenshots or any image files in the repo; copying pictures or text from TikTok or other sites; a picture gallery page; changing any app's DESIGN.md; Marie picking a style for me without asking
# Sensitive (DEVOPS.md list): none (docs and one shell test only)
# Branch: feature/marie-style-library off the open release branch (DEVOPS.md)
# Files: guides/style-library.md, agents/design.md, tests/style-library.sh
# From: my voice call, 2026-12-17 ("give examples and context to Marie so that she can help me get closer to designing the things that I see in my head and when I don't have the proper vocab for them"), seeded from my TikTok screenshots
# Why: I can picture a look but not name it, so Marie needs a shared list of named styles to show me and write into stories, plus design rules and laws she follows on every screen.
# Definition of done: see "Definition of done" in agents/solution-architect.md
# Tests: tests/style-library.sh
#
# Okufre's calls (my guesses, not the owner's words):
# - The library is one written file, guides/style-library.md: words and hex codes only, no pictures, so the repo stays small.
# - Three kinds of card: page styles, navigation styles and gradients. A gradient card is its name and its colors; page and navigation style cards have every field.
# - The design rules are a separate must-follow section, not cards: each rule has a name, the "don't" and the "do". A rule can be broken only when the project's DESIGN.md or I say so.
# - A style that goes against my default look (guides/design-taste.md) still goes in, with a "Clashes with my default look" line, so Marie warns me before I pick it.
# - Marie offers matching cards during her interview, at "How should it feel?" and "Which apps or sites do I like the look of?".
# - A new card is a small docs change: a pull request into the open release branch, no story of its own.
#
# Seed cards, from my screenshots (transcribed 2026-12-17):
# Page styles
# - Bento grid: content in tiles of different sizes, like a lunch box. Good for dashboards.
# - Big bold typography: a huge headline carries the page, with lots of white space.
# - Light rays: a dark page with a glowing beam of light behind the hero.
# - Progressive blur: photos fade into a soft blur where text sits on top.
# - 3D soft realism: a clean grid layout with one soft 3D object as the hero.
# - Detailed illustrations: a big, rich product render as the hero, on a dark page.
# - Neo brutalism: loud flat colors, thick black outlines, cartoon stickers.
# Gradients
# - Grape Cotton Candy: Royal Plum #76335C, Soft Periwinkle #A592EE, Bubblegum Tint #FE86AA
# - Neon Petal: Neon Pink #EC2B7A, Pink Carnation #FE7BBF, Chartreuse #CEFF32
# - Obsidian Chrome: Onyx #0A0A0A, Blue Slate #536878, Alabaster Grey #E5E4E2
# - Retro Future: Onyx #0A0A0A, Magenta #FF00FF, Yellow #FFFF00
# - Electric Tundra: Prussian Blue #050A30, Blue #0000FF, Cyan #00FFFF
# - Classic Crimson: Carbon Black #1C1C1C, Classic Crimson #DB123C, Tan #D2B48C
# Navigation styles
# - Floating pill nav: a rounded bottom bar with a big center "+" button. Playful, mobile-feel.
# - Modern sidebar nav: a left menu in three looks (light, icon-only, dark), with an upgrade card at the bottom. Dashboard-ready.
# - Expandable nav: an icon-only rail that opens into a full menu. Compact.
# - Animated dropdown menu: simple, nested (multi-level) and mega dropdowns. The mega menu is a big panel with grouped columns (like Build, Learn, Resources, Use cases) and a featured card.
# - Bento navigation menu: the menu laid out as tiles, each with an icon, a title and a one-line subtitle.
# - Dark luxury nav: black with gold accents and a pill-shaped active item. Premium feel.
# - Minimal horizontal navbar: a clean top bar with logo, links and one dark "Get Started" button. Variations: pill highlight, underline, icons with labels. Shows the hover state too.
# Design rules Marie follows (each from a "don't vs do" example; my words: "design rules and laws that Marie should follow")
# - 60-30-10 color rule: 60% main color, 30% second color, 10% accent for the key action.
# - Short navigation labels: "Home, Search, Save, Profile", not long phrases.
# - Not too minimal: give the context people need, like "Episode 1" instead of "#1", and "Downloading 76%".
# - Input masks: show the format inside the field, like MM/DD/YYYY or a phone pattern.
# - Clear, actionable button text: "Submit / Cancel", not "Yes / No".
# - Law of proximity: things close together feel related, so group with spacing: tight inside a group, bigger gaps between groups and before the main button.
# - Type to search long lists, like countries, as well as scroll.
# - Long forms split into steps with a progress bar.
# - Color psychology: destructive actions like Delete use red, not the brand color.
# - Miller's law: people hold only a few things at once, so break content into small groups.
# - Hick's law: more choices make decisions slower, so cut options you don't need.
# - Fitts's law: main buttons are big and easy to reach, like full width where the thumb or eye ends up, not small in a corner.
# - Jakob's law: people expect an app to work like the ones they know, so use familiar icons and patterns.

Feature: Marie's style library
  As the product owner who can picture a look but not name it
  I want Marie to keep a written library of named styles and design rules, show me the styles that match what I describe, and follow the rules
  So that I learn the design words and my stories ask Jesse for the look I meant

  Scenario: The library holds the seed cards from my screenshots
    Given the story is built
    When I open guides/style-library.md
    Then it lists the 7 page styles, 7 navigation styles and 6 gradients from this story's seed cards
    And every page and navigation style card has a name, a plain description, when to use it, its key traits and its colors
    And every gradient card has a name and each color's name with its hex code

  Scenario: No pictures in the repo
    Given the story is built
    When the test lists the files the build added or changed
    Then none of them is an image file
    And no card links to a copy of my screenshots

  Scenario: Marie names the look I describe
    Given I describe a look in my own words, like "boxes of different sizes on a dark page"
    When Marie reads her rulebook, agents/design.md
    Then it tells her to match my words to cards in guides/style-library.md
    And to show me two or three matching cards by name, each with one plain line on what it is
    And to write the card I pick into the story by its name, so Jesse builds that style

  Scenario: Marie follows the design rules
    Given the story is built
    When I open guides/style-library.md
    Then its "Design rules" section lists the 13 rules from this story's seed list, each with its "don't" and its "do"
    And Marie's rulebook says she follows those rules in every design-first block and checks every visual review against them
    And she names any rule a screen breaks in her findings to Jesse, unless the project's DESIGN.md says otherwise

  Scenario: A style that clashes with my default look
    Given a card goes against guides/design-taste.md, like Neo brutalism's loud flat colors
    When I open that card
    Then it has a "Clashes with my default look" line saying what clashes
    And Marie's rulebook tells her to say so before I pick it, and that the project's DESIGN.md still wins

  Scenario: Nothing in the library fits
    Given I describe a look that no card matches
    When Marie reads her rulebook
    Then it tells her to say no card fits, ask me one question about the look, and offer to add a new card

  Scenario: I add a new style from a screenshot
    Given I send Claude a screenshot of a page style or gradient I like
    When Claude turns it into a card
    Then the library's "Adding a style" section says the card goes in guides/style-library.md in the same fields, in a pull request into the open release branch
    And the screenshot itself is never saved in the repo
    And a style already in the library gets its card updated, not a second card with the same name

# Test script
# 1. The library holds the seed cards from my screenshots: tests/style-library.sh checks all 20 card names are in the file,
#    each page and navigation style card has its five fields, and each gradient color has a hex code in #RRGGBB form.
# 2. No pictures in the repo: tests/style-library.sh fails if the branch adds a .png, .jpg, .jpeg, .gif, .webp or .heic file.
# 3. Marie names the look I describe: tests/style-library.sh checks agents/design.md links guides/style-library.md
#    and says "two or three" cards. Manual: on a call, describe "boxes of different sizes" -> expect Marie to offer Bento grid among two or three cards.
# 4a. Marie follows the design rules: tests/style-library.sh checks all 13 rule names are in the
#    "Design rules" section, each with a "Don't" and a "Do" line, and that agents/design.md points her jobs 1 and 2 at it.
#    Manual: ask Marie to review a screen with a "Yes / No" dialog -> expect a finding naming "Clear, actionable button text"; a screen with a tiny corner button -> expect "Fitts's law".
# 4. A style that clashes with my default look: tests/style-library.sh checks the Neo brutalism card has a "Clashes with my default look" line.
# 5. Nothing in the library fits: tests/style-library.sh checks agents/design.md has the no-match rule. Manual: describe a look no card covers -> expect one question and an offer to add a card.
# 6. I add a new style from a screenshot: tests/style-library.sh checks the "Adding a style" section exists and says no screenshots in the repo.
#    Manual: send one screenshot -> expect a card pull request with no image file in it.
