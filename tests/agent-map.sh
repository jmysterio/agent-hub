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
    2) echo "NOT VERIFIED: $1"; [ "$failed" = 1 ] || failed=3 ;; # 3: nothing failed, but not everything could run
    *) echo "FAIL: $1"; failed=1 ;;
  esac
}

# The story says six; security-agent.feature added Vera, so the count comes from this list.
team=(Okufre Jesse Hyma Marie Vera Justin Dan)
path=("An issue" "Okufre writes the story" "Jesse builds it" "Hyma checks it" \
  "Justin merges it into the release branch" "I sign off on main")

# Print field k (1-based, tab-separated) of the first line whose field 2 is name n.
# awk keeps empty fields in place, which `read` with IFS=tab doesn't.
field() { awk -F'\t' -v n="$1" -v k="$2" '$2 == n { print $k; exit }'; }
# The same, keyed on field 1 (the team table's lines).
tfield() { awk -F'\t' -v n="$1" -v k="$2" '$1 == n { print $k; exit }'; }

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

    VOID = {"area", "base", "br", "col", "embed", "hr", "img", "input", "link", "meta", "source", "track", "wbr"}

    def handle_starttag(self, tag, attrs):
        if tag in self.VOID:
            return  # no end tag, so it never goes on the stack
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
  [ "$(printf '%s\n' "$cards" | grep -c '^card')" -eq "${#team[@]}" ] || { echo "    expected ${#team[@]} cards, found $(printf '%s\n' "$cards" | grep -c '^card')"; bad=1; }
  for name in "${team[@]}"; do
    agent="$(printf '%s\n' "$cards" | field "$name" 2)"
    shown="$(printf '%s\n' "$cards" | field "$name" 3)"
    role="$(printf '%s\n' "$cards" | field "$name" 4)"
    job="$(printf '%s\n' "$cards" | field "$name" 5)"
    model="$(printf '%s\n' "$cards" | field "$name" 6)"
    [ "${agent:-}" = "$name" ] || { echo "    no card for $name"; bad=1; continue; }
    [ "$shown" = "$name" ] || { echo "    $name's card shows the name \"$shown\""; bad=1; }
    [ -n "$job" ] || { echo "    $name's card has no job line"; bad=1; }
    [ -n "$model" ] || { echo "    $name's card has no model"; bad=1; }
    [ -n "$role" ] || { echo "    $name's card has no role"; bad=1; }
  done
  # One line each: no line break anywhere inside a card's job or model.
  python3 -I - "$page" <<'PY' || bad=1
import re, sys
html = open(sys.argv[1], encoding="utf-8").read()
for m in re.finditer(r'<p class="(job|model)">(.*?)</p>', html, re.S):
    if re.search(r"<br", m.group(2), re.I):
        print("    a " + m.group(1) + " line is split with <br>")
        sys.exit(1)
PY
  return "$bad"
}

card_details_match_the_rulebook() {
  [ -f "$page" ] || { echo "    no $page"; return 1; }
  local rows cards bad=0 name want_job want_model got_job got_model
  rows="$(python3 -I "$tmp/read_table.py" AGILE-PROCESS.md)"
  cards="$(read_page | grep '^card' || true)"
  [ "$(printf '%s\n' "$rows" | grep -c .)" -eq "${#team[@]}" ] || { echo "    the team table doesn't have ${#team[@]} rows"; bad=1; }
  for name in "${team[@]}"; do
    want_job="$(printf '%s\n' "$rows" | tfield "$name" 2)"
    want_model="$(printf '%s\n' "$rows" | tfield "$name" 3)"
    got_job="$(printf '%s\n' "$cards" | field "$name" 5)"
    got_model="$(printf '%s\n' "$cards" | field "$name" 6)"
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
