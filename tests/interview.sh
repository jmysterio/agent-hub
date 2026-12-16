#!/usr/bin/env bash
# Tests for PR 91: Okufre and Marie interview me first, and Marie uses the Vibe coding cheat sheet.
# Agent Hub has no app, so each test checks that the right file really states the rule.
# The real behaviour (an agent asking the questions in a session) is a MANUAL line.
# Run from the repo root: bash tests/interview.sh
set -u

okufre="agents/solution-architect.md"
marie="agents/design.md"
start="devops/claude-global/commands/start-feature.md"
addition="devops/claude-global/claude-md-addition.md"
template="devops/template/DEVOPS.md"
tools="tools.md"
process="AGILE-PROCESS.md"
sheet="https://ajtraveldiary.github.io/vibecodinghelper/"
failed=0

# Print one section of a markdown file: from its "## <title>" heading to the next "## " heading.
section() {
  awk -v want="$2" '
    /^## / { inside = (index($0, want) == 1) ; if (inside) next }
    inside { print }
  ' "$1"
}

# Succeed when one line of the input holds every word given (case doesn't matter).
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

# Count the numbered questions "1." to "5." in a section.
five_questions() { [ "$(grep -cE '^[1-5]\. \*\*' )" -eq 5 ]; }

check() {
  local what="$1"; shift
  if ! "$@"; then echo "    missing: $what"; return 1; fi
}

result() {
  if [ "$2" -eq 0 ]; then echo "PASS: $1"; else echo "FAIL: $1"; failed=1; fi
}

okufre_interviews_first() {
  local bad=0
  check "Okufre has a '## The interview' section" grep -q '^## The interview' "$okufre" || bad=1
  check "it holds five numbered questions" five_questions < <(section "$okufre" "## The interview") || bad=1
  check "it says every time a new feature, story or app is asked for" \
    line_has "whenever i ask for a new feature, story or app" < <(section "$okufre" "## The interview") || bad=1
  check "step 4 says interview first, then draft" has "$okufre" "4. **Interview first, then draft, then ask.**" || bad=1
  check "step 4 keeps three questions at most after the draft" \
    has "$okufre" "4. **Interview first, then draft, then ask.**" "three at most per story" || bad=1
  check "his 'ask little' rule says interview first, three at most after the draft" \
    line_has "**Interview first, then ask little.**" "after the draft, three questions at most" < <(section "$okufre" "## Rules") || bad=1
  local q
  for q in "1. **Who is it for?**" "2. **What problem does it solve?**" "3. **What does done look like?**" \
      "4. **What's in the first version, and what can wait?**" "5. **Any limits?**"; do
    check "Okufre's interview asks '$q'" line_has "$q" < <(section "$okufre" "## The interview") || bad=1
  done
  check "the process doc says interview first, then three questions at most" \
    has "$process" "2. Interview first" "at most three questions per story" || bad=1
  return "$bad"
}

marie_interviews_next() {
  local bad=0
  check "Marie has a '## The interview' section" grep -q '^## The interview' "$marie" || bad=1
  check "it holds five numbered questions" five_questions < <(section "$marie" "## The interview") || bad=1
  check "it runs right after Okufre's, for work with a screen" \
    line_has "has a screen" "right after okufre" < <(section "$marie" "## The interview") || bad=1
  check "her design-first job runs the interview first" has "$marie" "**Design first**" "runs **The interview**" || bad=1
  local q
  for q in "1. **Phone, computer or both?**" "2. **How should it feel?**" "3. **Which apps or sites do I like the look of?**" \
      "4. **What's the one main thing on the screen?**" "5. **Must-haves and no-gos?**"; do
    check "Marie's interview asks '$q'" line_has "$q" < <(section "$marie" "## The interview") || bad=1
  done
  return "$bad"
}

marie_uses_the_cheat_sheet() {
  local bad=0 s
  s="$(section "$marie" "## The interview")"
  check "she opens the matching section of the cheat sheet" \
    line_has "matching section" "$sheet" <<< "$s" || bad=1
  for part in "Rules every component has to pass" "Rules for any website on a phone" \
      "Principles for designing any flow" "Rules for motion" "Keep every AI-built screen consistent"; do
    check "she names the cheat sheet section '$part'" line_has "$part" <<< "$s" || bad=1
  done
  check "the backend checklist is left to Jesse and Hyma" line_has "backend" "jesse and hyma" <<< "$s" || bad=1
  return "$bad"
}

skip_what_is_already_answered() {
  local bad=0
  check "Okufre skips what the request answers" \
    line_has "skips any my request already answers" < <(section "$okufre" "## The interview") || bad=1
  check "Marie skips what the request answers" \
    line_has "skips any my request already answers" < <(section "$marie" "## The interview") || bad=1
  return "$bad"
}

cheat_sheet_is_a_link_only() {
  local bad=0 other
  check "Marie says she never copies or clones it" has "$marie" "never copies or clones it" || bad=1
  check "tools.md says a link only, never cloned" has "$tools" "Vibe coding cheat sheet" "never cloned" || bad=1
  # Every link to the site is the exact address I gave.
  other="$(grep -rhoE 'https?://[^ )]*vibecodinghelper[^ )]*' --include='*.md' . | grep -vxF "$sheet" || true)"
  check "every cheat sheet link is exactly $sheet" test -z "$other" || bad=1
  # No copy of the site in the repo.
  check "no copy of the site in the repo" \
    test -z "$(git ls-files | grep -i 'vibecodinghelper' || true)" || bad=1
  return "$bad"
}

start_feature_interviews_first() {
  local bad=0
  check "/start-feature step 2 is 'Interview first, then draft, then ask'" \
    grep -q '^## 2\. Interview first, then draft, then ask' "$start" || bad=1
  local s2
  s2="$(section "$start" "## 2. Interview first")"
  check "step 2 links the cheat sheet" line_has "$sheet" <<< "$s2" || bad=1
  check "step 2 says the interview runs every time, before drafting" \
    line_has "**the interview, every time.**" "before drafting" <<< "$s2" || bad=1
  # Okufre's five, by their words in step 2.
  for q in "who it's for" "what problem it solves" "what done looks like" \
      "what's in the first version and what can wait" "any limits"; do
    check "step 2 asks Okufre's question '$q'" line_has "okufre's five" "$q" <<< "$s2" || bad=1
  done
  # Marie's five, when it has a screen.
  for q in "phone, computer or both" "how it should feel" "apps or sites i like the look of" \
      "the one main thing on the screen" "must-haves and no-gos"; do
    check "step 2 asks Marie's question '$q'" line_has "if it has a screen" "marie's five" "$q" <<< "$s2" || bad=1
  done
  check "step 2 skips what the request already answers" \
    line_has "skip any question my request already answers" <<< "$s2" || bad=1
  check "step 2 drafts only after the interview, three questions at most" \
    line_has "then write the best draft" "three at most after the draft" <<< "$s2" || bad=1
  return "$bad"
}

global_rules_say_interview_first() {
  local bad=0
  check "global CLAUDE.md addition says interview before any draft" \
    has "$addition" "starts with an interview before any draft" || bad=1
  check "template DEVOPS.md says the interview questions come first" \
    has "$template" "first asks the interview questions" || bad=1
  return "$bad"
}

tools_lists_the_cheat_sheet() {
  check "tools.md has a row for the cheat sheet with its link" \
    has "$tools" "| **Vibe coding cheat sheet**" "$sheet"
}

okufre_interviews_first;          result okufre_interviews_first $?
marie_interviews_next;            result marie_interviews_next $?
marie_uses_the_cheat_sheet;       result marie_uses_the_cheat_sheet $?
skip_what_is_already_answered;    result skip_what_is_already_answered $?
cheat_sheet_is_a_link_only;       result cheat_sheet_is_a_link_only $?
start_feature_interviews_first;   result start_feature_interviews_first $?
global_rules_say_interview_first; result global_rules_say_interview_first $?
tools_lists_the_cheat_sheet;      result tools_lists_the_cheat_sheet $?
echo "    MANUAL: ask Claude for a new app with a screen -> Okufre's five questions, then Marie's five, before any draft."

exit "$failed"
