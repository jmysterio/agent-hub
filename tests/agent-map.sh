#!/usr/bin/env bash
# Tests for the story docs/requirements/features/agent-map.feature
# (One-page visual map of Agent Hub).
# A small standard-library Python reader pulls the cards and the flow out of
# docs/agent-map.html, and the team table out of AGILE-PROCESS.md section 1.
# Run from the repo root: bash tests/agent-map.sh
set -u

page="docs/agent-map.html"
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

team=(Okufre Jesse Hyma Marie Justin Dan)
path=("An issue" "Okufre writes the story" "Jesse builds it" "Hyma checks it" \
  "Justin merges it into the release branch" "You sign off on main")

# Reads the page and prints tab-separated lines:
#   card <agent> <name> <role> <job> <model>
#   step <text>
#   arrow
cat > "$tmp/read_page.py" <<'PY'
import sys
from html.parser import HTMLParser

FIELDS = ("name", "role", "job", "model")

class Page(HTMLParser):
    def __init__(self):
        super().__init__()
        self.stack = []      # (tag, classes) for each open element
        self.card = None     # the card being read
        self.field = None    # which card field the text goes into
        self.in_flow = False
        self.step = None
        self.out = []

    def handle_starttag(self, tag, attrs):
        a = dict(attrs)
        classes = (a.get("class") or "").split()
        self.stack.append((tag, classes))
        if "card" in classes:
            self.card = {"agent": a.get("data-agent", ""), **{f: "" for f in FIELDS}}
            self.card_depth = len(self.stack)
        elif self.card is not None:
            for f in FIELDS:
                if f in classes:
                    self.field, self.field_depth = f, len(self.stack)
        if "flow" in classes:
            self.in_flow, self.flow_depth = True, len(self.stack)
        elif self.in_flow and "step" in classes:
            self.step, self.step_depth = "", len(self.stack)
        elif self.in_flow and "arrow" in classes:
            self.out.append(("arrow",))

    def handle_endtag(self, tag):
        depth = len(self.stack)
        if self.field and depth == self.field_depth:
            self.field = None
        if self.card is not None and depth == self.card_depth:
            c = self.card
            self.out.append(("card", c["agent"], *(" ".join(c[f].split()) for f in FIELDS)))
            self.card = None
        if self.step is not None and depth == self.step_depth:
            self.out.append(("step", " ".join(self.step.split())))
            self.step = None
        if self.in_flow and depth == self.flow_depth:
            self.in_flow = False
        if self.stack:
            self.stack.pop()

    def handle_data(self, data):
        if self.card is not None and self.field:
            self.card[self.field] += data
        if self.step is not None:
            self.step += data

p = Page()
p.feed(open(sys.argv[1], encoding="utf-8").read())
for row in p.out:
    print("\t".join(row))
PY

# Reads AGILE-PROCESS.md section 1 and prints: <agent>\t<job>\t<model>
# where job is the first sentence of "What it does", with Markdown taken out.
cat > "$tmp/read_table.py" <<'PY'
import re, sys

def plain(cell):
    cell = re.sub(r"\[([^\]]*)\]\([^)]*\)", r"\1", cell)   # [text](link) -> text
    return " ".join(cell.replace("**", "").replace("`", "").split())

text = open(sys.argv[1], encoding="utf-8").read()
section = text.split("## 1. The team", 1)[1].split("\n## ", 1)[0]
for line in section.splitlines():
    cells = [c.strip() for c in line.strip().strip("|").split("|")]
    if len(cells) != 4 or cells[0] in ("Agent", "---") or set(cells[0]) <= set("-"):
        continue
    agent, _role, does, model = (plain(c) for c in cells)
    m = re.match(r"(.+?\.)(\s|$)", does)
    print("\t".join((agent, m.group(1) if m else does, model)))
PY

read_page() { python3 -I "$tmp/read_page.py" "$page"; }

six_agent_cards() {
  [ -f "$page" ] || { echo "    no $page"; return 1; }
  local cards bad=0 name agent shown role job model
  cards="$(read_page | grep '^card' || true)"
  [ "$(printf '%s\n' "$cards" | grep -c '^card')" -eq 6 ] || { echo "    expected 6 cards, found $(printf '%s\n' "$cards" | grep -c '^card')"; bad=1; }
  for name in "${team[@]}"; do
    IFS=$'\t' read -r _ agent shown role job model < <(printf '%s\n' "$cards" | awk -F'\t' -v n="$name" '$2 == n' | head -1)
    [ "${agent:-}" = "$name" ] || { echo "    no card for $name"; bad=1; continue; }
    [ "$shown" = "$name" ] || { echo "    $name's card shows the name \"$shown\""; bad=1; }
    [ -n "$job" ] || { echo "    $name's card has no job line"; bad=1; }
    [ -n "$model" ] || { echo "    $name's card has no model"; bad=1; }
    [ -n "$role" ] || { echo "    $name's card has no role"; bad=1; }
  done
  # One line each: no line breaks inside a card's job or model.
  grep -qiE 'class="(job|model)"[^>]*>[^<]*<br' "$page" && { echo "    a job or model line is split with <br>"; bad=1; }
  return "$bad"
}

card_details_match_the_rulebook() {
  [ -f "$page" ] || { echo "    no $page"; return 1; }
  local rows cards bad=0 name want_job want_model got_job got_model
  rows="$(python3 -I "$tmp/read_table.py" AGILE-PROCESS.md)"
  cards="$(read_page | grep '^card' || true)"
  [ "$(printf '%s\n' "$rows" | grep -c .)" -eq 6 ] || { echo "    the team table doesn't have six rows"; bad=1; }
  for name in "${team[@]}"; do
    IFS=$'\t' read -r _ want_job want_model < <(printf '%s\n' "$rows" | awk -F'\t' -v n="$name" '$1 == n' | head -1)
    IFS=$'\t' read -r _ _ _ _ got_job got_model < <(printf '%s\n' "$cards" | awk -F'\t' -v n="$name" '$2 == n' | head -1)
    [ "${got_job:-}" = "${want_job:-}" ] || { printf '    %s job differs\n      card:  %s\n      table: %s\n' "$name" "${got_job:-}" "${want_job:-}"; bad=1; }
    [ "${got_model:-}" = "${want_model:-}" ] || { printf '    %s model differs\n      card:  %s\n      table: %s\n' "$name" "${got_model:-}" "${want_model:-}"; bad=1; }
  done
  return "$bad"
}

a_features_path_from_issue_to_main() {
  [ -f "$page" ] || { echo "    no $page"; return 1; }
  local flow bad=0 i=0 line
  flow="$(read_page | grep -E '^(step|arrow)' || true)"
  # Expect: step, arrow, step, arrow, ... step (six steps, five arrows between them).
  local expected=()
  for line in "${path[@]}"; do
    [ "$i" -gt 0 ] && expected+=("arrow")
    expected+=("step	$line")
    i=$((i + 1))
  done
  [ "$flow" = "$(printf '%s\n' "${expected[@]}")" ] || {
    echo "    the flow isn't the six steps joined by arrows, in order. Found:"
    printf '%s\n' "$flow" | sed 's/^/      /'
    bad=1
  }
  return "$bad"
}

opens_with_nothing_installed() {
  [ -f "$page" ] || { echo "    no $page"; return 1; }
  local bad=0
  grep -qiE '<script|<link|<iframe|<img|<object|<embed' "$page" && { echo "    the page loads a script, stylesheet, image or frame"; bad=1; }
  grep -qiE '(src|href)="(https?:)?//' "$page" && { echo "    the page points to an address on the web"; bad=1; }
  grep -qiE '@import|url\(' "$page" && { echo "    the CSS pulls in an outside file"; bad=1; }
  grep -qiE '<style' "$page" || { echo "    no CSS inside the page"; bad=1; }
  return "$bad"
}

easy_to_find() {
  local bad=0
  grep -qE '\]\(docs/agent-map\.html\)' README.md || { echo "    README doesn't link to docs/agent-map.html"; bad=1; }
  [ -f "$page" ] || { echo "    the link points to a file that isn't there"; bad=1; }
  return "$bad"
}

for scenario in \
  six_agent_cards \
  card_details_match_the_rulebook \
  a_features_path_from_issue_to_main \
  opens_with_nothing_installed \
  easy_to_find
do
  "$scenario"
  result "$scenario" "$?"
done

exit "$failed"
