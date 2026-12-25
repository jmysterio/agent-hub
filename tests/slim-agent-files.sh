#!/usr/bin/env bash
# Tests for the story docs/requirements/features/slim-agent-files.feature
# (Dan's history is out of his rulebook, and one guide says what to do when an agent's files get too big).
# Each test reads the rule where the agents read it. Exit 3: nothing failed, but not everything could be checked.
# Run from the repo root: bash tests/slim-agent-files.sh
set -u
dan=agents/project-manager.md
history=guides/project-manager/changelog.md
guide=guides/agent-files.md
before=ebfa3b105557aa18463eda532cd85d99c2679da5 # the last commit with the changelog still in Dan's rulebook
failed=0
result() {
  case "$2" in
    0) echo "PASS: $1" ;;
    2) echo "NOT VERIFIED: $1"; [ "$failed" = 1 ] || failed=3 ;;
    *) echo "FAIL: $1"; failed=1 ;;
  esac
}
# section <file> <heading start>: that "## " section's text.
section() { awk -v h="## $2" '/^## /{on=(index($0,h)==1); next} on' "$1"; }
# says <where> <text> <words>...: every word group is in the text.
says() {
  local where="$1" text="$2" bad=0 want; shift 2
  for want in "$@"; do
    grep -qF -- "$want" <<<"$text" || { echo "    $where doesn't say: $want"; bad=1; }
  done
  return "$bad"
}

dans_history_is_out_of_his_rulebook() {
  local bad=0 now old line count=0
  now="$(section "$dan" Changelog)"
  says "$dan, Changelog" "$now" "$history" || bad=1
  if grep -qE '^- ' <<<"$now"; then echo "    $dan still has changelog entries"; bad=1; fi
  if ! old="$(git show "$before:$dan" 2>/dev/null)"; then
    echo "    NOT VERIFIED: commit $before isn't in this checkout, so the old entries can't be compared"
    [ "$bad" = 1 ] && return 1
    return 2
  fi
  while IFS= read -r line; do
    count=$((count + 1))
    grep -qxF -- "$line" "$history" || { echo "    $history is missing: ${line:0:90}"; bad=1; }
  done < <(awk '/^## /{on=($0=="## Changelog"); next} on && /^- /' <<<"$old")
  if [ "$count" = 0 ]; then echo "    found no old entries to compare"; bad=1; fi
  echo "    compared $count old entries"
  return "$bad"
}

the_noon_check_gives_jesse_three_fixes() {
  local bad=0
  says "$dan, Noon story check" "$(section "$dan" "Noon story check")" "the three-fix retry cap" || bad=1
  if grep -qi 'two-retry' "$dan"; then echo "    $dan still says two-retry"; bad=1; fi
  return "$bad"
}

a_new_agent_follows_one_guide() {
  local bad=0
  says "README.md, Conventions" "$(section README.md Conventions)" "A new agent" "$guide" || bad=1
  says "AGILE-PROCESS.md, The team" "$(section AGILE-PROCESS.md "1. The team")" "A new agent's files" "$guide" || bad=1
  says "$guide, Every agent" "$(section "$guide" "Every agent")" \
    "what it reads, what it does, what it leaves behind, and the one check that ends it" || bad=1
  says "$guide, What we don't take from ICM" "$(section "$guide" "What we don't take from ICM")" \
    "One agent for everything" "Status in folders" "Its file names" || bad=1
  return "$bad"
}

a_rulebook_gets_too_big() {
  local bad=0 big lesson steps
  big="$(section "$guide" "When it's too big")"
  says "$guide, When it's too big" "$big" "in order" "stop as soon as it's small enough" \
    "only when its jobs need different parts" "a draft for my yes" || bad=1
  # The steps, in the order the story gives them.
  steps="$(grep -oE '^[0-9]\. \*\*(Move the history out|Cut copies|Split by job)' <<<"$big" | tr -d '*' | paste -sd'|' -)"
  if [ "$steps" != "1. Move the history out|2. Cut copies|3. Split by job" ]; then
    echo "    $guide doesn't give the three steps in order: history, copies, split"; bad=1
  fi
  lesson="$(awk '/^### /{on=($0 ~ /Dan: his rulebook got so big/); next} on' guides/playbook.md)"
  says "guides/playbook.md, the lesson from Dan's rulebook" "$lesson" "$guide" || bad=1
  return "$bad"
}

dan_looks_at_size_at_the_agent_review() {
  local line
  line="$(section "$dan" "Agent review" | grep -F -- '- **Size:**')"
  says "$dan, Agent review, Size" "$line" "suggest the next step" "$guide" "as a draft for my yes"
}

dans_history_is_out_of_his_rulebook; result "Dan's history is out of his rulebook" $?
the_noon_check_gives_jesse_three_fixes; result "The noon check gives Jesse three fixes" $?
a_new_agent_follows_one_guide; result "A new agent follows one guide" $?
a_rulebook_gets_too_big; result "A rulebook gets too big" $?
dan_looks_at_size_at_the_agent_review; result "Dan looks at size at the agent review" $?
exit "$failed"
