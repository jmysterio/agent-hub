#!/usr/bin/env bash
# Tests for the story docs/requirements/features/agent-name-line.feature
# (every agent's GitHub words start with its bold name line, with no separate agent accounts).
# Agent Hub has no app, so each test reads the rulebooks: AGILE-PROCESS.md and agents/*.md.
# Run from the repo root: bash tests/agent-name-line.sh
set -u

process="AGILE-PROCESS.md"
rule_title="**Every agent signs its words.**"
failed=0

result() {
  if [ "$2" -eq 0 ]; then echo "PASS: $1"; else echo "FAIL: $1"; failed=1; fi
}

# The "Every agent signs its words" rule in section 9: its one bullet line.
sign_rule() { grep -F -- "- $rule_title" "$process"; }

# Section 1's team table as "Name|Role" lines, link markup and bold taken out.
team() {
  awk '/^## 1\. /{on=1; next} /^## /{on=0} on && /^\| \*\*/' "$process" |
    awk -F'|' '{ n=$2; r=$3
      gsub(/\*\*/, "", n); gsub(/\[|\]\([^)]*\)/, "", n); gsub(/^ +| +$/, "", n)
      gsub(/\[|\]\([^)]*\)/, "", r); gsub(/^ +| +$/, "", r)
      print n "|" r }'
}

# "Release manager" -> "Release Manager"; "QA" stays "QA".
title_case() {
  awk '{ for (i = 1; i <= NF; i++) $i = toupper(substr($i, 1, 1)) substr($i, 2); print }' <<<"$1"
}

signature() { echo "**$1 ($(title_case "$2"))**"; }

# Agent file for each name, from its "Name:" line.
agent_file() { grep -l -x "Name: $1" agents/*.md | head -1; }

the_process_records_the_decision() {
  local bad=0 rule
  rule="$(sign_rule)"
  if [ -z "$rule" ]; then echo "    no '$rule_title' bullet in $process"; return 1; fi
  local want
  for want in "from my account" "my choice" "no agent gets a GitHub account" "the bold name line" "how I tell" "a label, not proof" '`**Hyma (QA)**`' "in parentheses"; do
    if [[ "$rule" != *"$want"* ]]; then echo "    the rule doesn't say: $want"; bad=1; fi
  done
  echo "    MANUAL: read $process section 9, '$rule_title' -> expect the decision and the format in plain words."
  return "$bad"
}

the_six_signatures() {
  local bad=0 rule line name role sig count=0
  rule="$(sign_rule)"
  while IFS='|' read -r name role; do
    count=$((count + 1))
    sig="$(signature "$name" "$role")"
    if [[ "$rule" != *"\`$sig\`"* ]]; then echo "    the rule doesn't list $sig (from the section 1 row: $name, $role)"; bad=1; fi
  done < <(team)
  # The story says six; security-agent.feature added Vera.
  if [ "$count" -ne 7 ]; then echo "    the section 1 table has $count agents, not 7"; bad=1; fi
  for line in '**Dan (Project Manager)**' '**Okufre (Solution Architect)**' '**Jesse (Developer)**' \
    '**Hyma (QA)**' '**Marie (Design)**' '**Vera (Security)**' '**Justin (Release Manager)**'; do
    if [[ "$rule" != *"$line"* ]]; then echo "    the rule doesn't list $line"; bad=1; fi
  done
  return "$bad"
}

every_posting_agent_rulebook_says_how_it_signs() {
  local bad=0 name role sig file old
  while IFS='|' read -r name role; do
    sig="$(signature "$name" "$role")"
    file="$(agent_file "$name")"
    if [ -z "$file" ]; then echo "    no agent file with 'Name: $name'"; bad=1; continue; fi
    # A rule line: starts with ... its own signature.
    if ! grep -F -- "$sig" "$file" | grep -qi "start"; then
      echo "    $file has no rule that its words start with $sig"; bad=1
    fi
  done < <(team)
  # No old signature left: a bold "**Name (role)**" whose role isn't the title-case one.
  old="$(grep -n -o -E '\*\*(Dan|Okufre|Jesse|Hyma|Marie|Vera|Justin) \([^)]*\)\*\*' agents/*.md "$process" devops/claude-global/commands/*.md |
    grep -v -F -e '(Project Manager)**' -e '(Solution Architect)**' -e '(Developer)**' \
      -e '(QA)**' -e '(Design)**' -e '(Security)**' -e '(Release Manager)**')"
  if [ -n "$old" ]; then echo "    old signatures left:"; sed 's/^/      /' <<<"$old"; bad=1; fi
  return "$bad"
}

no_promise_of_agent_accounts_is_left() {
  local hits
  # The rulebooks: every markdown file except the stories, which quote the old line as history.
  hits="$(git ls-files -z '*.md' | grep -z -v '^docs/requirements/features/' |
    xargs -0 grep -n -i -E 'accounts? of their own|until agents post from' || true)"
  if [ -n "$hits" ]; then echo "    still promised:"; sed 's/^/      /' <<<"$hits"; return 1; fi
}

for scenario in \
  the_process_records_the_decision \
  the_six_signatures \
  every_posting_agent_rulebook_says_how_it_signs \
  no_promise_of_agent_accounts_is_left
do
  "$scenario"
  result "$scenario" "$?"
done

exit "$failed"
