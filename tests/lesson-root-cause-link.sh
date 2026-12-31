#!/usr/bin/env bash
# Tests for docs/requirements/features/lesson-root-cause-link.feature (every lesson says why it happened and links the proof).
# They read the template an agent copies, in each rulebook and the playbook. Run from the repo root: bash tests/lesson-root-cause-link.sh
set -u
files=(agents/*.md guides/playbook.md)
failed=0
result() { if [ "$2" -eq 0 ]; then echo "PASS: $1"; else echo "FAIL: $1"; failed=1; fi; }
# template <file>: the lines under the empty lesson in its Lessons section.
template() { awk '/^## /{ in_lessons = /^## Lessons/; on = 0 } in_lessons && /^### /{ on = /^### YYYY-MM-DD: /; next } on && NF' "$1"; }
# each_has <line, like "Shows it"> <text>...: that line of every template says it.
each_has() {
  local name="$1" f line want bad=0; shift
  for f in "${files[@]}"; do
    line="$(grep -F -- "- **$name:**" <<<"$(template "$f")")"
    for want in "$@"; do grep -qF -- "$want" <<<"$line" || { echo "    $f: \"$name\" doesn't say: $want"; bad=1; }; done
  done
  return "$bad"
}

four_lines() {
  local f names bad=0
  [ "${#files[@]}" -ge 8 ] || { echo "    only ${#files[@]} files"; return 1; }
  for f in "${files[@]}"; do
    names="$(template "$f" | sed -n 's/^- \*\*\([^*]*\):\*\*.*/\1/p' | paste -sd, -)"
    [ "$names" = "What happened,Root cause,Change,Shows it" ] || { echo "    $f: the template has [$names]"; bad=1; }
  done
  return "$bad"
}

old_lessons_stay() {
  # What was there before this story, against the commit that added this test (or the files here, before that commit).
  local before=00a8c41b7b91c898a5a34e07070bf7a658b75530 after f bad=0 checked=0
  git cat-file -e "$before^{commit}" 2>/dev/null || { echo "    commit $before isn't here: fetch the whole history"; return 1; }
  after="$(git log --diff-filter=A --format=%H -- tests/lesson-root-cause-link.sh | tail -n 1)"
  # dated: every dated lesson, whole.
  dated() { awk '/^#+ /{ on = /^### 20[0-9][0-9]-/ } on && NF'; }
  for f in "${files[@]}"; do
    if ! cmp -s <(git show "$before:$f" | dated) <(if [ -n "$after" ]; then git show "$after:$f"; else cat "$f"; fi | dated); then echo "    $f: an old lesson changed"; bad=1; fi
    checked=$((checked + $(git show "$before:$f" | dated | grep -c '^### ')))
  done
  [ "$checked" -ge 20 ] || { echo "    found only $checked old lessons"; bad=1; }
  return "$bad"
}

process_says_so() {
  local rule want
  rule="$(awk '/^## /{ on = /^## 10\. / } on && /^- \*\*Lessons\*\*/' AGILE-PROCESS.md)"
  for want in "four lines" "**What happened**, **Root cause**, **Change** and **Shows it**"; do
    grep -qF -- "$want" <<<"$rule" || { echo "    section 10 doesn't say: $want"; return 1; }
  done
}

four_lines; result "The lesson template has four lines" $?
each_has "Shows it" "link the pull request, check run or issue"; result "The proof is a link" $?
each_has "Shows it" "where it came from and the date" '"your voice, 2026-12-17"'; result "Nothing to link" $?
each_has "Root cause" '"not found for certain"' "what was ruled out" "never a guess"; result "The cause isn't known yet" $?
old_lessons_stay; result "Old lessons stay as they are" $?
process_says_so; result "The process says so" $?
exit "$failed"
