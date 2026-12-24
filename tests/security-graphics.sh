#!/usr/bin/env bash
# Tests for the story docs/requirements/features/security-graphics.feature (Vera in the README).
# A small standard-library Python reader pulls the arrows out of the README's Mermaid graphics.
# Drawing them needs mermaid-cli: "mmdc" on the PATH, or MMDC="<command and options>".
# Run from the repo root: bash tests/security-graphics.sh
set -u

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

# Writes each README graphic to $tmp/<number>.mmd.
awk -v dir="$tmp" '
  /^### [0-9]+\. /{ n = $2 + 0 }
  /^```mermaid/{ on = 1; next } /^```/{ on = 0 }
  on { print > (dir "/" n ".mmd") }' README.md

cat > "$tmp/arrows.py" <<'PY'
"""arrows.py <graphic> <from words> <to words> [words on the arrow]: is there such an arrow?
Words match a box's text, any case. Exit 0 when found."""
import re, sys
text = open(sys.argv[1], encoding="utf-8").read()
box = r'(\w+)(?:[\[\({>]+"?.*?"?[\]\)}]+)?'
labels, arrows = {}, []
for line in text.splitlines():
    line = line.strip()
    for m in re.finditer(r'\b(\w+)[\[\({]+"(.*?)"[\]\)}]+', line):
        labels[m.group(1)] = re.sub(r"<[^>]+>", " ", m.group(2)).lower()
    bare = re.sub(r'(\w+)[\[\({]+".*?"[\]\)}]+', r"\1", line)
    m = re.fullmatch(r'([\w &]+?)\s*(?:-->|-- "(.*?)" -->|-\. "(.*?)" \.->)\s*([\w &]+)', bare)
    if m:
        for a in m.group(1).split("&"):
            for b in m.group(4).split("&"):
                arrows.append((a.strip(), b.strip(), re.sub(r"<[^>]+>", " ", m.group(2) or m.group(3) or "").lower()))
a, b, on = (sys.argv[2:] + [""])[:3]
hit = [x for x in arrows if a.lower() in labels.get(x[0], "") and b.lower() in labels.get(x[1], "") and on.lower() in x[2]]
sys.exit(0 if hit else 1)
PY

arrow() {
  python3 -I "$tmp/arrows.py" "$tmp/$1.mmd" "${@:2}" || { echo "    graphic $1 has no arrow from \"$2\" to \"$3\"${4:+ saying \"$4\"}"; return 1; }
}

the_graphics_show_where_vera_sits() {
  local bad=0
  # 1. Agile workflow
  arrow 1 "opens a pull request" "Marie" || bad=1
  arrow 1 "Marie" "Vera" || bad=1
  arrow 1 "Vera" "Hyma" || bad=1
  arrow 1 "Marie" "Hyma" "not security" || bad=1
  arrow 1 "opens a pull request" "Hyma" "neither" || bad=1
  arrow 1 "Vera" "Jesse · developer builds" "fail" || bad=1
  # 3. Story lifecycle
  arrow 3 "Marie" "Security story?" || bad=1
  arrow 3 "Visual story?" "Security story?" "no" || bad=1
  arrow 3 "Security story?" "Vera · security attacks" "yes" || bad=1
  arrow 3 "Security story?" "Hyma" "no" || bad=1
  arrow 3 "Vera · security attacks" "Hyma" "pass" || bad=1
  arrow 3 "Vera · security attacks" "Jesse · developer builds" "fail" || bad=1
  arrow 3 "Security story?" "launch check" "launch" || bad=1
  arrow 3 "launch check" "Hyma" "ready" || bad=1
  arrow 3 "launch check" "Jesse · developer builds" "not ready" || bad=1
  arrow 3 "launch check" "⏸ I accept the risk" || bad=1
  grep -qE '^ *class [A-Z,]*\bRISK\b[A-Z,]* me' "$tmp/3.mmd" || { echo "    the risk stop in graphic 3 isn't colored as one that waits for me"; bad=1; }
  # 4. Agent map
  grep -q 'Vera · security<br/><i>Sonnet, Opus for launch checks</i>' "$tmp/4.mmd" || { echo "    graphic 4 has no box for Vera with her model"; bad=1; }
  arrow 4 "Jesse" "Vera" || bad=1
  arrow 4 "Vera" "Jesse" || bad=1
  arrow 4 "Vera" "Hyma" "pass" || bad=1
  arrow 4 "Vera" "Release gate" "pass" || bad=1
  arrow 4 "Vera" "Me · product owner" "risk" || bad=1
  arrow 4 "Vera" "Okufre" "GitHub issues" || bad=1
  return "$bad"
}

the_readme_lists_the_new_files() {
  local bad=0 f
  for f in agents/security.md guides/security.md scripts/launch-check.py; do
    awk '/^## Map/{on = 1; next} /^## /{on = 0} on' README.md | grep -qE "^\| \`$f\` \| .{20,} \|$" || { echo "    the Map table has no line for $f"; bad=1; }
    [ -f "$f" ] || { echo "    $f isn't in the repo"; bad=1; }
  done
  awk '/^## How the agents connect/{on = 1; next} /^## /{on = 0} on' README.md | grep -q 'Vera' || { echo "    How the agents connect doesn't mention Vera"; bad=1; }
  return "$bad"
}

every_changed_graphic_still_draws() {
  local bad=0 n
  local -a mmdc
  read -ra mmdc <<<"${MMDC:-mmdc}"
  command -v "${mmdc[0]}" >/dev/null || { echo "    no mmdc here: npm install -g @mermaid-js/mermaid-cli, or set MMDC"; return 2; }
  for n in 1 2 3 4 5; do
    "${mmdc[@]}" -q -i "$tmp/$n.mmd" -o "$tmp/$n.svg" >"$tmp/$n.log" 2>&1 && grep -q '<svg' "$tmp/$n.svg" && ! grep -qi 'syntax error' "$tmp/$n.svg" ||
      { echo "    graphic $n doesn't draw: $(tail -1 "$tmp/$n.log")"; bad=1; }
  done
  return "$bad"
}

for scenario in the_graphics_show_where_vera_sits the_readme_lists_the_new_files every_changed_graphic_still_draws; do
  "$scenario"
  result "$scenario" "$?"
done
exit "$failed"
