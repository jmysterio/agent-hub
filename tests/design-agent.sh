#!/usr/bin/env bash
# Tests for the story docs/requirements/features/design-agent.feature (Marie, the design agent).
# Agent Hub has no app, so each test checks that the right rulebook really states the rule.
# Run from the repo root: bash tests/design-agent.sh
set -u

marie="agents/design.md"
okufre="agents/solution-architect.md"
process="AGILE-PROCESS.md"
failed=0

# Print one section of a markdown file: from its "## <title>" heading to the next "## " heading.
section() {
  awk -v want="$2" '
    /^## / { inside = (index($0, want) == 1) ; if (inside) next }
    inside { print }
  ' "$1"
}

# Succeed when one line of the input holds every word given (case doesn't matter).
# Each argument is one word or phrase, so a phrase can hold spaces or "|".
line_has() {
  local IFS=$'\x1f'
  awk -v words="$*" '
    BEGIN { n = split(tolower(words), w, "\x1f") }
    { l = tolower($0); ok = 1
      for (i = 1; i <= n; i++) if (index(l, w[i]) == 0) { ok = 0; break }
      if (ok) { found = 1 } }
    END { exit found ? 0 : 1 }
  '
}

has() { local file="$1"; shift; line_has "$@" < "$file"; }

marie_not_planned() { ! grep -qF '| **Marie** _(planned)_' "$process"; }

check() {
  # check "<what>" <command...>: prints why when it fails.
  local what="$1"; shift
  if ! "$@"; then
    echo "    missing: $what"
    return 1
  fi
}

result() {
  if [ "$2" -eq 0 ]; then echo "PASS: $1"; else echo "FAIL: $1"; failed=1; fi
}

okufre_tags_each_story() {
  local bad=0
  check "story format has a '# Visual:' line" \
    line_has "# Visual: <yes or no" < <(section "$okufre" "## The story format") || bad=1
  check "story format gives a visual story '# Labels: needs-approval, visual-change'" \
    line_has "# Labels: needs-approval, visual-change" < <(section "$okufre" "## The story format") || bad=1
  check "the '# Visual:' line says yes means a file on the visual list" \
    line_has "# Visual:" "visual list" < <(section "$okufre" "## The story format") || bad=1
  check "worked example header shows a '# Visual:' line" \
    line_has "# Visual: " < <(section "$okufre" "## Worked example") || bad=1
  check "an Okufre rule says every story is tagged visual or not" \
    line_has "every story" "# Visual: yes" "# Visual: no" < <(section "$okufre" "## Rules") || bad=1
  check "that rule puts the labels on a visual story" \
    line_has "every story" "# Labels: needs-approval, visual-change" < <(section "$okufre" "## Rules") || bad=1
  return "$bad"
}

visual_story_goes_to_marie() {
  local bad=0
  [ -f "$marie" ] || { echo "    missing: $marie"; return 1; }
  # The title comes first, after the front matter (the --- block with the model) if there is one.
  local at
  at="$(awk 'NR == 1 && $0 == "---" { fm = 1; next } fm && $0 == "---" { fm = 0; next } !fm && /^# / { print NR; exit }' "$marie")"
  check "file starts with '# Design' (after the front matter)" test "$(sed -n "${at:-1}p" "$marie")" = "# Design" || bad=1
  check "'Name: Marie' right under the title" \
    test "$(sed -n "$((${at:-1} + 1))p" "$marie")" = "Name: Marie" || bad=1
  check "model is Sonnet, never Fable" has "$marie" "Sonnet" "never" "Fable" || bad=1
  check "every comment starts with '**Marie (design)**'" has "$marie" "comment" "**Marie (design)**" || bad=1
  check "visual means a file on visual_paths in the release gate's list" \
    has "$marie" "visual_paths" ".github/release-gate.json" || bad=1
  check "reviews with Impeccable against DESIGN.md before Hyma (QA)" \
    has "$marie" "Impeccable" "DESIGN.md" "before Hyma" || bad=1
  check "findings go back to Jesse as fixes" has "$marie" "findings" "Jesse" "fix" || bad=1
  check "she never edits Jesse's files" has "$marie" "never edits" "Jesse" || bad=1
  check "Hallmark and UI UX Pro Max only when the owner names them" \
    has "$marie" "Hallmark" "UI UX Pro Max" "only when I name" || bad=1
  check "design-first: a '# Design:' block on the story's branch, never code, branch handed to Jesse" \
    has "$marie" "# Design:" "branch" || bad=1
  check "design-first commit says the branch is Jesse's now" has "$marie" "commit" "Jesse's now" || bad=1
  check "Marie and Jesse take turns (AGILE-PROCESS.md section 5, item 2)" \
    has "$marie" "take turns" "section 5, item 2" || bad=1
  check "the phone check stays the owner's" has "$marie" "phone check" "mine" || bad=1
  for s in "## Rules" "## Works with" "## Lessons" "## Changelog"; do
    check "section '$s'" grep -q "^$s" "$marie" || bad=1
  done
  check "first Changelog line is dated 2026-12-16 and cites the story" \
    line_has "2026-12-16" "design-agent.feature" < <(section "$marie" "## Changelog") || bad=1
  check "AGILE-PROCESS.md team table links Marie's rulebook" \
    has "$process" "**[Marie](agents/design.md)**" "| Design |" || bad=1
  check "AGILE-PROCESS.md no longer calls Marie planned" \
    marie_not_planned || bad=1
  return "$bad"
}

non_visual_story_skips_marie() {
  local bad=0
  [ -f "$marie" ] || { echo "    missing: $marie"; return 1; }
  check "a '# Visual: no' story skips Marie and goes straight to Hyma (QA)" \
    has "$marie" "# Visual: no" "straight to Hyma" || bad=1
  return "$bad"
}

marie_updates_the_saved_screenshots_when_a_screen_is_meant_to_change() {
  local bad=0
  [ -f "$marie" ] || { echo "    missing: $marie"; return 1; }
  check "updates the saved screenshot of a screen meant to change, on the same branch" \
    has "$marie" "meant to change" "saved screenshot" "same branch" || bad=1
  check "only after the new screen passes her Impeccable review" \
    has "$marie" "meant to change" "Impeccable" || bad=1
  check "the pull request keeps needs-approval and visual-change and waits for the owner" \
    has "$marie" "saved screenshots" "needs-approval" "visual-change" "wait" || bad=1
  echo "    MANUAL: on a test branch of an app repo, change one style on purpose -> Marie updates that saved screenshot, the check goes green, the PR waits for the owner."
  return "$bad"
}

marie_makes_the_first_saved_screenshot_for_a_new_screen() {
  local bad=0
  [ -f "$marie" ] || { echo "    missing: $marie"; return 1; }
  check "makes a new screen's first saved screenshot after her Impeccable review" \
    has "$marie" "new screen" "first saved screenshot" "Impeccable" || bad=1
  check "Hyma (QA) confirms the screenshot check passes" \
    has "$marie" "Hyma" "screenshot check passes" || bad=1
  echo "    MANUAL: add a screenshot test for a new screen in an app repo -> Marie makes its first saved screenshot and Hyma confirms the check passes."
  return "$bad"
}

only_marie_changes_saved_screenshots() {
  local bad=0
  [ -f "$marie" ] || { echo "    missing: $marie"; return 1; }
  check "only Marie changes saved screenshots, never Jesse or Hyma" \
    has "$marie" "only Marie" "saved screenshots" "never Jesse" "Hyma" || bad=1
  echo "    MANUAL: read who changed saved screenshots on recent app pull requests -> Marie only."
  return "$bad"
}

for scenario in \
  okufre_tags_each_story \
  visual_story_goes_to_marie \
  non_visual_story_skips_marie \
  marie_updates_the_saved_screenshots_when_a_screen_is_meant_to_change \
  marie_makes_the_first_saved_screenshot_for_a_new_screen \
  only_marie_changes_saved_screenshots
do
  "$scenario"
  result "$scenario" "$?"
done

exit "$failed"
