#!/usr/bin/env bash
# Tests for the story docs/requirements/features/lessons-board.feature
# (Lessons board: see how the agents learn from their misses).
# Scenarios 2 to 4 run scripts/lessons-board.py on a sample copy with known lessons.
# Run from the repo root: bash tests/lessons-board.sh
set -u

root="$(pwd)"
script="$root/scripts/lessons-board.py"
failed=0
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

result() {
  case "$2" in
    0) echo "PASS: $1" ;;
    2) echo "NOT VERIFIED: $1"; failed=1 ;;
    *) echo "FAIL: $1"; failed=1 ;;
  esac
}

# The four loop steps, in order, as the chart's box labels start.
steps=("Something goes wrong" "The agent writes a lesson" "Dan reads it in the morning post" "Saturday review")

# Print the first mermaid block under a heading (or in a whole file when no heading is given).
mermaid_after() {
  awk -v h="$2" '
    h != "" && index($0, h) == 1 { on = 1; next }
    h != "" && on && /^#{2,3} / { exit }
    (h == "" || on) && /^```mermaid/ { inb = 1; next }
    inb && /^```/ { exit }
    inb { print }' "$1"
}

# Check the four steps appear in order in the text on stdin.
steps_in_order() {
  local text="$1" pos=-1 s i before
  for s in "${steps[@]}"; do
    [[ "$text" == *"$s"* ]] || { echo "    missing step: $s"; return 1; }
    before="${text%%"$s"*}"; i="${#before}"   # where the step first appears
    if [ "$i" -le "$pos" ]; then echo "    step out of order: $s"; return 1; fi
    pos="$i"
  done
  grep -q -F "a check fails, a retry, a rejected pull request, a process miss" <<<"$text" \
    || { echo "    the first step doesn't list what can go wrong"; return 1; }
  grep -q -F "lasting ones become rules" <<<"$text" \
    || { echo "    the review step doesn't say lasting lessons become rules"; return 1; }
}

# A sample repo: six rulebooks with known lessons, a playbook, and the template placeholder.
make_sample() {
  local d="$1"
  mkdir -p "$d/agents" "$d/guides" "$d/docs" "$d/scripts"
  cp "$script" "$d/scripts/"
  rulebook() { # agent name, file name, then lesson headings
    local name="$1" f="$2"; shift 2
    { echo "# Rulebook"; echo "Name: $name"; echo; echo "## Lessons (newest first)"; echo
      for l in "$@"; do echo "### $l"; echo "- **What happened:** x"; echo; done
      echo "### YYYY-MM-DD: Short title"; echo "- **What happened:**"; echo
      echo "## Changelog"; echo "### 2026-01-01: not a lesson"; } > "$d/agents/$f"
  }
  rulebook Dan project-manager.md "2026-12-10: Brief ran long" "2026-12-14: Brief ran long again (repeat)"
  rulebook Okufre solution-architect.md
  rulebook Jesse developer.md "2026-12-16: Retry cap hit"
  rulebook Hyma qa.md
  rulebook Marie design.md
  rulebook Justin release-manager.md "2026-12-15: First run" "2026-12-16: Release PR late" "2026-12-16: Stories left In progress"
  cat > "$d/guides/playbook.md" <<'P'
# Playbook

## Lessons (newest first)

### 2026-12-17: Jesse: a test printed PASS for a manual step
- x

### 2026-12-13: Hyma: missed a skipped test (repeat)
- x

### 2026-12-12: The phone kept reloading (XR Fieldbook)
- x

## Other
### 2026-12-30: Jesse: not in the Lessons section
P
}

row() { grep -E "^\| (\*\*)?$1(\*\*)? \|" "$2"; }

the_learning_loop_in_a_picture() {
  local chart bad=0
  chart="$(mermaid_after README.md '### 5. Lessons board')"
  [ -n "$chart" ] || { echo "    README has no Mermaid chart under '### 5. Lessons board'"; return 1; }
  steps_in_order "$chart" || bad=1
  awk '/^### 5\. Lessons board/{on=1;next} on && /^#{2,3} /{exit} on' README.md \
    | grep -q -F '](docs/lessons-board.md)' || { echo "    no link to docs/lessons-board.md under the chart"; bad=1; }
  [ -f docs/lessons-board.md ] || { echo "    docs/lessons-board.md isn't in the repo"; bad=1; }
  if [ -f docs/lessons-board.md ] && [ "$chart" != "$(mermaid_after docs/lessons-board.md '')" ]; then
    echo "    the README chart and the board's chart differ"; bad=1
  fi
  [ "$bad" -eq 0 ] && echo "    MANUAL: open the README on GitHub -> expect the drawn chart and a working link."
  return "$bad"
}

lessons_per_agent() {
  local d="$tmp/per" out bad=0 a
  make_sample "$d"
  (cd "$d" && python3 scripts/lessons-board.py >/dev/null) || { echo "    the script failed"; return 1; }
  out="$d/docs/lessons-board.md"
  for a in Dan Okufre Jesse Hyma Marie Justin; do row "$a" "$out" >/dev/null || { echo "    no row for $a"; bad=1; }; done
  # Expected: lessons, newest. Jesse and Hyma include their signed playbook lessons; the unsigned one counts for no one.
  check() { # name lessons newest
    local r; r="$(row "$1" "$out")"
    [[ "$r" == *"| $2 |"* ]] || { echo "    $1 should have $2 lesson(s): $r"; bad=1; }
    [[ "$r" == *"| $3 |" ]] || { echo "    $1's newest should be $3: $r"; bad=1; }
  }
  check Dan 2 2026-12-14
  check Okufre 0 "none yet"
  check Jesse 2 2026-12-17
  check Hyma 1 2026-12-13
  check Marie 0 "none yet"
  check Justin 3 2026-12-16
  local order; order="$(grep -oE '^\| (\*\*)?(Dan|Okufre|Jesse|Hyma|Marie|Justin)' "$out" | tr -d '|* ' | tr '\n' ' ')"
  [ "$order" = "Dan Okufre Jesse Hyma Marie Justin " ] || { echo "    rows aren't in team order: $order"; bad=1; }
  grep -q -F "Not signed: 1" "$out" || { echo "    the unsigned playbook lesson isn't counted as Not signed: 1"; bad=1; }
  return "$bad"
}

repeats_stand_out() {
  local d="$tmp/rep" out bad=0 r
  make_sample "$d"
  (cd "$d" && python3 scripts/lessons-board.py >/dev/null) || { echo "    the script failed"; return 1; }
  out="$d/docs/lessons-board.md"
  r="$(row Dan "$out")"
  [[ "$r" == "| **Dan** |"*"| **1** ⟲ |"* ]] || { echo "    Dan's row doesn't show 1 repeat, marked: $r"; bad=1; }
  r="$(row Hyma "$out")"
  [[ "$r" == "| **Hyma** |"*"| **1** ⟲ |"* ]] || { echo "    Hyma's row doesn't show 1 repeat, marked: $r"; bad=1; }
  r="$(row Justin "$out")"
  [[ "$r" == "| Justin |"*"| 0 |"* && "$r" != *"⟲"* ]] || { echo "    Justin's row (no repeats) should be plain: $r"; bad=1; }
  return "$bad"
}

builds_with_nothing_extra() {
  local d="$tmp/off" bad=0 first
  make_sample "$d"
  # No network: block it for Python by pointing every proxy at a closed port and refusing sockets.
  cat > "$d/nonet.py" <<'N'
import socket, runpy, sys
def _no(*a, **k): raise OSError("network blocked by test")
socket.socket.connect = _no
socket.create_connection = _no
sys.argv = ["scripts/lessons-board.py"]
runpy.run_path("scripts/lessons-board.py", run_name="__main__")
N
  (cd "$d" && python3 -I nonet.py >/dev/null) || { echo "    the script failed with the network blocked"; return 1; }
  [ -f "$d/docs/lessons-board.md" ] || { echo "    no board written"; return 1; }
  steps_in_order "$(mermaid_after "$d/docs/lessons-board.md" '')" || bad=1
  grep -q -E '^\| Agent \| Role \| Lessons \| Repeats \| Newest lesson \|' "$d/docs/lessons-board.md" || { echo "    no table header"; bad=1; }
  first="$(sha256sum "$d/docs/lessons-board.md")"
  (cd "$d" && python3 -I nonet.py >/dev/null)
  [ "$first" = "$(sha256sum "$d/docs/lessons-board.md")" ] || { echo "    a second run changed the file"; bad=1; }
  # Only the standard library: no third-party imports.
  grep -E '^(import|from) ' "$script" | grep -vE '^(import|from) (re|sys|pathlib|argparse|os)( |$|\.)' \
    && { echo "    imports beyond the standard library above"; bad=1; }
  # The committed board is what the script writes for this repo now.
  if [ -f docs/lessons-board.md ]; then
    cp -R "$root" "$tmp/repo" && (cd "$tmp/repo" && python3 scripts/lessons-board.py >/dev/null)
    cmp -s docs/lessons-board.md "$tmp/repo/docs/lessons-board.md" || { echo "    docs/lessons-board.md is out of date: run the script"; bad=1; }
  fi
  return "$bad"
}

kept_current_with_each_release() {
  local job5 bad=0
  job5="$(grep -m1 -E '^5\. \*\*Close out the stories' agents/release-manager.md)"
  [ -n "$job5" ] || { echo "    no job 5 in agents/release-manager.md"; return 1; }
  [[ "$job5" == *"python3 scripts/lessons-board.py"* ]] || { echo "    job 5 doesn't run the script"; bad=1; }
  [[ "$job5" == *"docs/lessons-board.md"* && "$job5" == *"release branch"* ]] || { echo "    job 5 doesn't commit the board on the release branch"; bad=1; }
  return "$bad"
}

for scenario in \
  the_learning_loop_in_a_picture \
  lessons_per_agent \
  repeats_stand_out \
  builds_with_nothing_extra \
  kept_current_with_each_release
do
  "$scenario"
  result "$scenario" "$?"
done

exit "$failed"
