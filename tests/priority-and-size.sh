#!/usr/bin/env bash
# Tests for the story docs/requirements/features/priority-and-size.feature
# (What each priority and size means). Each test reads Okufre's rulebook text.
# Run from the repo root: bash tests/priority-and-size.sh
set -u

file="agents/solution-architect.md"
failed=0

result() {
  if [ "$2" -eq 0 ]; then echo "PASS: $1"; else echo "FAIL: $1"; failed=1; fi
}

# The "## Priority and size" section only.
section() { awk '/^## Priority and size$/{on=1; next} /^## /{on=0} on' "$file"; }

the_four_priorities_are_written_down() {
  local text p
  text="$(section)"
  [ -n "$text" ] || { echo "    no ## Priority and size section"; return 1; }
  for p in P1 P2 P3 P4; do
    grep -q "^- \*\*$p:\*\* " <<<"$text" || { echo "    no line for $p"; return 1; }
  done
  grep -q "P1 is most important, P4 least" <<<"$text" || { echo "    P1 most / P4 least isn't said"; return 1; }
  grep -q "the order in \`priorities.md\` decides" <<<"$text" || { echo "    no priorities.md tiebreak"; return 1; }
}

the_four_sizes_are_written_down() {
  local text s
  text="$(section)"
  for s in "Small" "Medium" "Large" "Extra large"; do
    grep -q "^- \*\*$s:\*\* " <<<"$text" || { echo "    no line for $s"; return 1; }
  done
  grep -q "Extra large:\*\* too big for one story. It becomes an epic" <<<"$text" || { echo "    Extra large isn't tied to the epic rule"; return 1; }
}

every_new_story_says_both() {
  grep -q '^# Priority: <P1, P2, P3 or P4, or "owner to pick"' "$file" || { echo "    story format has no # Priority: line"; return 1; }
  grep -q '^# Size: <Small, Medium, Large or Extra large, or "owner to pick"' "$file" || { echo "    story format has no # Size: line"; return 1; }
  grep -q 'The `# Priority:` and `# Size:` lines are filled in' "$file" || { echo "    the DevOps check doesn't ask for them"; return 1; }
}

i_can_overrule_either_one() {
  section | grep -q "the board wins" || { echo "    the board's values don't win"; return 1; }
}

the_four_priorities_are_written_down; result "The four priorities are written down" $?
the_four_sizes_are_written_down; result "The four sizes are written down" $?
every_new_story_says_both; result "Every new story says both" $?
i_can_overrule_either_one; result "I can overrule either one" $?
echo "MANUAL: Priority and size are separate: read the section; no rule ties one to the other"

exit "$failed"
