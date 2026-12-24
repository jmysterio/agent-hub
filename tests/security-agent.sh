#!/usr/bin/env bash
# Tests for the story docs/requirements/features/security-agent.feature (Vera, the security agent).
# Agent Hub has no app, so each test checks that the right rulebook really states the rule, and runs
# the two checks that read agent files. Run from the repo root: bash tests/security-agent.sh
set -u

vera="agents/security.md"
page="guides/security.md"
okufre="agents/solution-architect.md"
process="AGILE-PROCESS.md"
failed=0

result() {
  if [ "$2" -eq 0 ]; then echo "PASS: $1"; else echo "FAIL: $1"; failed=1; fi
}

# One "## <title>" section of a file, up to the next "## " heading (headings in code blocks don't count).
section() {
  awk -v want="## $2" '
    /^```/ { fence = !fence }
    !fence && /^## / { on = (index($0, want) == 1); next }
    on' "$1" 2>/dev/null
}

# one_line "<what>" <text> <phrase>...: one single line of the text holds every phrase (any case).
one_line() {
  local what="$1" lines="$2" p; shift 2
  for p in "$@"; do lines="$(grep -iF -- "$p" <<<"$lines")"; done
  [ -n "$lines" ] || { echo "    missing: $what"; return 1; }
}

vera_has_a_rulebook_and_a_set_model() {
  local bad=0 out
  [ -f "$vera" ] || { echo "    no $vera"; return 1; }
  grep -qx 'Name: Vera' "$vera" || { echo "    $vera has no 'Name: Vera' line"; bad=1; }
  out="$(python3 .github/scripts/rulebook-check.py 2>&1)" || { echo "    the Rulebook check fails:"; tail -5 <<<"$out"; bad=1; }
  out="$(python3 .github/scripts/model-check.py 2>&1)" || { echo "    the Model check fails:"; tail -5 <<<"$out"; bad=1; }
  grep -q '7 agent files' <<<"$out" || { echo "    the Model check didn't see seven agent files: $out"; bad=1; }
  [ "$(sed -n 2p "$vera")" = "model: sonnet" ] || { echo "    her model isn't sonnet"; bad=1; }
  one_line "model_note: Opus only for a launch check" "$(sed -n 1,5p "$vera")" "model_note:" "opus only for a launch check" || bad=1
  jq -e --arg v "$vera" '.agents[$v] == {"name": "Vera", "model": "sonnet", "also": ["opus"]}' .github/models.json >/dev/null ||
    { echo "    .github/models.json doesn't set Vera to sonnet, opus also allowed"; bad=1; }
  return "$bad"
}

okufre_tags_every_story_security_or_not() {
  local bad=0 list f
  one_line "the story format's '# Security: <yes, launch or no' line" "$(section "$okufre" "The story format")" "# Security: <yes, launch or no" "guides/security.md" || bad=1
  one_line "the worked example's '# Security:' line" "$(section "$okufre" "Worked example")" "# Security: " || bad=1
  one_line "Okufre's DevOps check for the tag" "$(section "$okufre" "The DevOps check")" "- [ ]" "# Security:" || bad=1
  one_line "Okufre's rule that every story is tagged security or not" "$(section "$okufre" "Rules")" "every story is tagged security or not" "guides/security.md" || bad=1
  one_line "the '# Security:' line in $process section 4" "$(section "$process" "4. ")" '`# Security: yes/no`' "guides/security.md" || bad=1
  one_line "/start-feature step 3 asks for the tag" "$(section devops/claude-global/commands/start-feature.md "3. ")" "# Security:" "guides/security.md" || bad=1
  # The list of what makes it a yes lives on the page, and nowhere else.
  list="$(section "$page" "When a story is a security story")"
  for f in "sign-in" "payment" "upload" "AI" "secret" "backup" "stored, sent"; do
    one_line "a 'yes' for $f on $page" "$list" "- " "$f" || bad=1
  done
  one_line "what isn't a security story on $page" "$list" "Not one" "signed-out test" || bad=1
  if grep -l '^## When a story is a security story' agents/*.md "$process" guides/*.md | grep -vqx "$page"; then
    echo "    the list is copied into another file"; bad=1
  fi
  return "$bad"
}

vera_reviews_after_jesse_builds_and_before_hyma_checks() {
  local bad=0 flow order
  # The flow block in section 3: Jesse builds, Marie, Vera, Hyma, the gate, in that order.
  flow="$(section "$process" "3. ")"
  order="$(grep -oE 'Jesse builds|Marie reviews|Vera reviews|Hyma checks|release gate checks' <<<"$flow" | awk '!seen[$0]++' | tr '\n' '>')"
  [ "$order" = "Jesse builds>Marie reviews>Vera reviews>Hyma checks>release gate checks>" ] || { echo "    the flow in section 3 runs: $order"; bad=1; }
  one_line "section 5: Vera reviews before Hyma, and 'no' skips her" "$(section "$process" "5. ")" "Vera reviews" "before Hyma" "# Security: yes" "# Security: no" || bad=1
  one_line "section 6: a security fail is loop 1" "$(section "$process" "6. ")" "Loop 1" "Vera" || bad=1
  one_line "Vera: starts when the pull request is ready, after Marie, before Hyma" "$(section "$vera" "When she reviews")" "marked ready for review" "after Marie" "before Hyma" || bad=1
  one_line "Vera: a story tagged no skips her" "$(section "$vera" "When she reviews")" '`# Security: no`' "skips her" || bad=1
  one_line "Vera: a new commit needs a new report" "$(section "$vera" "When she reviews")" "new commit" "new report" || bad=1
  one_line "Hyma waits for Vera's pass on the newest commit" "$(section agents/qa.md "When she checks")" "# Security: yes" "Security result: pass" "newest commit" || bad=1
  one_line "Jesse takes her fails like any failed check" "$(section agents/developer.md "When a check fails")" "Loop 1" "Vera (security)" "Security result: fail" || bad=1
  one_line "Justin merges a security story only on her pass" "$(section agents/release-manager.md "Jobs")" "Merge checked feature pull requests" "Security result: pass" || bad=1
  one_line "Dan reports her passes and fails" "$(section agents/project-manager.md "What the post contains")" "Checks and merges" "Vera report" || bad=1
  return "$bad"
}

her_report_says_what_she_tried() {
  local bad=0 text block
  text="$(section "$vera" "Her report")"
  block="$(awk '/^```/{ if (on) exit; on = 1; next } on' <<<"$text")"
  [ "$(sed -n 1p <<<"$block")" = '**Vera (Security)**' ] || { echo "    line 1 of the report isn't her name line"; bad=1; }
  [ "$(sed -n 2p <<<"$block")" = 'Security result: pass' ] || { echo "    line 2 isn't 'Security result: pass'"; bad=1; }
  grep -qx 'Commit checked: <full SHA.*>' <<<"$(sed -n 3p <<<"$block")" || { echo "    line 3 isn't the full SHA"; bad=1; }
  grep -q '^- Rule ' <<<"$block" || { echo "    the report has no line per rule"; bad=1; }
  grep -q '^- Attack ' <<<"$block" || { echo "    the report has no line per attack"; bad=1; }
  one_line "a fail is written 'Security result: fail'" "$text" "Security result: fail" "back to Jesse" || bad=1
  one_line "an attack passes only from a run" "$(section "$vera" "How she reviews")" "attack" "only from a run" || bad=1
  one_line "her comments start with her name line" "$(section "$vera" "Rules")" '`**Vera (Security)**`' "start" || bad=1
  return "$bad"
}

she_attacks_only_test_copies_and_never_fixes_what_she_finds() {
  local bad=0 rules
  rules="$(section "$vera" "Rules")"
  one_line "she never edits code" "$rules" "never edits code" "Jesse" || bad=1
  one_line "only test copies with made-up data" "$rules" "only a test copy" "made-up data" || bad=1
  one_line "never a live app, real data, or a service that isn't mine" "$rules" "never" "live app" "real" "isn't mine" || bad=1
  one_line "a leaked secret's value is never written down" "$rules" "secret" "never" "value" || bad=1
  one_line "only the owner accepts a risk" "$rules" "only I accept a risk" "in writing" || bad=1
  one_line "she never merges" "$rules" "never merges" || bad=1
  return "$bad"
}

the_team_shows_seven_agents() {
  local bad=0 names
  names="$(section "$process" "1. The team" | grep -oE '^\| \*\*\[?[A-Z][a-z]+' | tr -d '|*[ ' | sort | tr '\n' ' ')"
  [ "$names" = "Dan Hyma Jesse Justin Marie Okufre Vera " ] || { echo "    the team table lists: $names"; bad=1; }
  grep -q 'seven AI agents' "$process" || { echo "    $process doesn't say seven AI agents"; bad=1; }
  names="$(grep -oE 'data-agent="[A-Za-z]+"' docs/agent-map.html | cut -d'"' -f2 | sort | tr '\n' ' ')"
  [ "$names" = "Dan Hyma Jesse Justin Marie Okufre Vera " ] || { echo "    the one-page map shows: $names"; bad=1; }
  grep -q 'the seven agents' docs/agent-map.html || { echo "    the one-page map doesn't say seven agents"; bad=1; }
  grep -q '^| Vera | Security |' docs/lessons-board.md || { echo "    the lessons board has no row for Vera"; bad=1; }
  return "$bad"
}

for scenario in \
  vera_has_a_rulebook_and_a_set_model \
  okufre_tags_every_story_security_or_not \
  vera_reviews_after_jesse_builds_and_before_hyma_checks \
  her_report_says_what_she_tried \
  she_attacks_only_test_copies_and_never_fixes_what_she_finds \
  the_team_shows_seven_agents
do
  "$scenario"
  result "$scenario" "$?"
done
exit "$failed"
