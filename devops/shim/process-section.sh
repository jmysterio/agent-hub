# Reads the "## Process" section Agent Hub puts in a repo's CLAUDE.md, and knows Agent Hub's own text from
# a hand edit. Sourced by uninstall.sh and .github/scripts/agent-hub-update.sh.
# shellcheck shell=bash

# What move.sh adds under the section in a repo that has rules of its own. It's no hand edit.
own_rules_line="This repo's own rules, on top of Agent Hub's: the **What's different here** section of this repo's \`DEVOPS.md\`."

# process_span <CLAUDE.md>: the section's first and last line numbers, to the next "# " or "## " heading outside a
# code block, blank lines at its end left out. Prints nothing when there's no section, or more than one.
process_span() {
  awk '
    /^```/ { fence = !fence }
    !fence && /^##? / { inside = ($0 ~ /^## Process[[:space:]]*$/); if (inside) { count++; first = NR } }
    inside && /[^[:space:]]/ { last = NR }
    END { if (count == 1) print first, last }' "$1"
}

# process_text <file>: that section, with plain line endings. Agent Hub's own copy of it works too.
process_text() {
  local first last
  read -r first last < <(process_span "$1") || return 1
  sed -n "${first},${last}p" "$1" | tr -d '\r'
}

# known_process <Agent Hub folder> <to>: writes every text Agent Hub ever had for the section to that folder.
known_process() {
  local commit page=devops/shim/claude-md-process.md
  if [ -f "$1/$page" ]; then process_text "$1/$page" >"$2/now" || rm -f -- "$2/now"; fi
  while read -r commit; do
    git -C "$1" show "$commit:$page" >"$2/raw" 2>/dev/null || continue
    process_text "$2/raw" >"$2/$commit" || rm -f -- "$2/$commit"
  done < <(git -C "$1" log --format=%H -- "$page" 2>/dev/null)
  rm -f -- "$2/raw"
}

# is_agent_hubs <section text> <folder from known_process>: nobody edited it by hand.
is_agent_hubs() {
  local one text="${1%$'\n'"$own_rules_line"}"
  for one in "$2"/*; do
    [ -s "$one" ] || continue
    if [ "$text" = "$(cat "$one")" ]; then return 0; fi
  done
  return 1
}
