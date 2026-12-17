#!/usr/bin/env bash
# Tests for the story docs/requirements/features/agent-hub-first.feature
# (Agent Hub first in my priorities, until it's a stable build).
# Each test reads the numbered list in priorities.md. The morning post can only be proved by a real run: it prints MANUAL.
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
  local date
  date="$(grep -m1 -oE '^Updated: [0-9]{4}-[0-9]{2}-[0-9]{2}' "$file" | cut -d' ' -f2)"
  # The story was approved on 2026-12-16, so the change can't be dated before it.
  if [ -z "$date" ] || [[ "$date" < "2026-12-16" ]]; then
    echo "    the Updated line is missing or older than the story: ${date:-none}"
    return 1
  fi
  echo "    MANUAL: the Updated line says $date -> expect the day the change was made."
}

the_morning_brief_leads_with_agent_hub() {
  echo "    MANUAL: read the next morning post after this reaches main -> expect Agent Hub first in the one-line-per-project part."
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
