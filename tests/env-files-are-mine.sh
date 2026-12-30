#!/usr/bin/env bash
# Tests for the story docs/requirements/features/env-files-are-mine.feature (only I open a .env file).
# The rules are words Vera follows, so each test checks that the right place really states them.
# Run from the repo root: bash tests/env-files-are-mine.sh
# By hand, once: Vera reviews two throwaway changes, one that opens a .env and one that logs a value
# from it, and fails both.
set -u
page=guides/security.md
vera=agents/security.md
failed=0
result() { if [ "$2" -eq 0 ]; then echo "PASS: $1"; else echo "FAIL: $1"; failed=1; fi; }
says() { grep -qiF -- "$3" <<<"$2" || { echo "    $1 doesn't say: $3"; return 1; }; }
rule4="$(awk '/^### 4\. Secrets/ { on = 1; next } on && /^##/ { exit } on' "$page")"
check4="$(grep '^\*\*Check:\*\*' <<<"$rule4")"
yes_list="$(awk '/^## When a story is a security story/ { on = 1; next } on && /^Not one:/ { exit } on' "$page" | grep '^- ')"
review="$(awk '/^## How she reviews/ { on = 1; next } on && /^## / { exit } on' "$vera")"

the_rule_is_written_down() {
  local bad=0
  says "rule 4" "$rule4" "only the app reads its \`.env\`, when it starts" || bad=1
  says "rule 4" "$rule4" "only I open or edit it" || bad=1
  says "rule 4" "$rule4" "Not Claude, not a script, not a deploy" || bad=1
  says "rule 4" "$rule4" "Claude gives me the steps" || bad=1
  says "rule 4" "$rule4" "never asks me to paste a value" || bad=1
  return "$bad"
}
vera_reviews_any_change_that_touches_one() {
  says "the list of what makes a security story" "$yes_list" "anything that reads, copies, moves or prints a \`.env\`"
}
vera_fails_a_change_that_reads_or_prints_one() {
  local bad=0 where text
  for where in "rule 4's check" "$vera, How she reviews"; do
    text="$check4"; [ "$where" = "rule 4's check" ] || text="$review"
    says "$where" "$text" "search the change for anything that opens a \`.env\`" || bad=1
    says "$where" "$text" "a made-up secret in a test \`.env\`" || bad=1
    says "$where" "$text" "\`Security result: fail\`" || bad=1
    says "$where" "$text" "the file and line, never the value" || bad=1
  done
  return "$bad"
}

the_rule_is_written_down; result "The rule is written down" $?
vera_reviews_any_change_that_touches_one; result "Vera reviews any change that touches one" $?
vera_fails_a_change_that_reads_or_prints_one; result "Vera fails a change that reads or prints one" $?
exit "$failed"
