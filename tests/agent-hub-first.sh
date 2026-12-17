#!/usr/bin/env bash
# Tests for the story docs/requirements/features/agent-hub-first.feature
# (Agent Hub first in my priorities, until it's a stable build).
# Each test reads the numbered list in priorities.md. The date is checked against git history (needs a full clone).
# The morning post itself can only be seen after the change reaches main, so its test checks the rules that make
# Dan's post lead with item 1 of priorities.md, and the real post stays a MANUAL look for the owner.
# Run from the repo root: bash tests/agent-hub-first.sh
set -u

file="priorities.md"
failed=0

result() {
  if [ "$2" -eq 0 ]; then echo "PASS: $1"; else echo "FAIL: $1"; failed=1; fi
}

# Print item <n> of the numbered list (the line starting "<n>. ").
item() { grep -m1 -E "^$1\. " "$file"; }

agent_hub_is_first() {
  local bad=0 one
  one="$(item 1)"
  if [[ "$one" != "1. **Agent Hub**"* ]]; then
    echo "    item 1 isn't Agent Hub: $one"; bad=1
  fi
  if [[ "$one" != *"until it's a stable build"* ]]; then
    echo "    item 1 has no note \"until it's a stable build\": $one"; bad=1
  fi
  return "$bad"
}

the_rest_keep_their_order() {
  local bad=0 n name
  local -a names=("XR Fieldbook" "AI DevOps Release Intelligence" "Kaizen" "Everything else")
  for n in 2 3 4 5; do
    name="${names[$((n - 2))]}"
    if [[ "$(item "$n")" != "$n. **$name"* ]]; then
      echo "    item $n isn't $name: $(item "$n")"; bad=1
    fi
  done
  if item 6 >/dev/null; then
    echo "    the list has a sixth item: $(item 6)"; bad=1
  fi
  return "$bad"
}

the_date_shows_the_change() {
  local date made
  date="$(grep -m1 -oE '^Updated: [0-9]{4}-[0-9]{2}-[0-9]{2}' "$file" | cut -d' ' -f2)"
  if [ -z "$date" ]; then
    echo "    priorities.md has no \"Updated: YYYY-MM-DD\" line"; return 1
  fi
  # The day the change was made = the date of the newest commit that changed priorities.md.
  made="$(git log -1 --format=%cs -- "$file" 2>/dev/null)"
  if [ -z "$made" ]; then
    echo "    NOT VERIFIED: no git history for $file here (a shallow clone?)"; return 1
  fi
  if [ "$date" != "$made" ]; then
    echo "    the Updated line says $date, but $file was last changed on $made"; return 1
  fi
}

the_morning_brief_leads_with_agent_hub() {
  # Dan's post lists one line per project in priorities.md order, and Agent Hub is in his project table,
  # so with Agent Hub as item 1 it is the first project line.
  local bad=0 pm="agents/project-manager.md"
  grep -qE '^[0-9]+[a-z]?\. \*\*One line per project,\*\* in priority order' "$pm" \
    || { echo "    $pm doesn't say the post has one line per project in priority order"; bad=1; }
  grep -qF 'Order comes from `priorities.md`.' "$pm" \
    || { echo "    $pm doesn't say the order comes from priorities.md"; bad=1; }
  grep -qE '^\| Agent Hub \| `jmysterio/agent-hub`' "$pm" \
    || { echo "    Agent Hub isn't in Dan's project table, so the post wouldn't list it"; bad=1; }
  [[ "$(item 1)" == "1. **Agent Hub**"* ]] || { echo "    item 1 of priorities.md isn't Agent Hub"; bad=1; }
  [ "$bad" -eq 0 ] && echo "    MANUAL (owner, after main): the next morning post names Agent Hub first in the one-line-per-project part."
  return "$bad"
}

for scenario in \
  agent_hub_is_first \
  the_rest_keep_their_order \
  the_date_shows_the_change \
  the_morning_brief_leads_with_agent_hub
do
  "$scenario"
  result "$scenario" "$?"
done

exit "$failed"
