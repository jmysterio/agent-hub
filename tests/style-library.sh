#!/usr/bin/env bash
# Tests for docs/requirements/features/marie-style-library.feature (Marie's style library).
# Run from the repo root: bash tests/style-library.sh
set -u
lib=guides/style-library.md
marie=agents/design.md
failed=0
result() { if [ "$2" -eq 0 ]; then echo "PASS: $1"; else echo "FAIL: $1"; failed=1; fi; }
has() { grep -qF -- "$2" "$1" || { echo "    $1 doesn't say: $2"; return 1; }; }
# card <name>: the lines of that card, from its ### heading to the next heading.
card() { awk -v h="### $1" '$0 == h { on = 1; next } on && /^#/ { exit } on' "$lib"; }

pages=("Bento grid" "Big bold typography" "Light rays" "Progressive blur" "3D soft realism" "Detailed illustrations" "Neo brutalism")
navs=("Floating pill nav" "Modern sidebar nav" "Expandable nav" "Animated dropdown menu" "Bento navigation menu" "Dark luxury nav" "Minimal horizontal navbar")
gradients=("Grape Cotton Candy" "Neon Petal" "Obsidian Chrome" "Retro Future" "Electric Tundra" "Classic Crimson")
rules=("60-30-10 color rule" "Short navigation labels" "Not too minimal" "Input masks" "Clear, actionable button text" \
  "Law of proximity" "Type to search long lists" "Long forms split into steps" "Color psychology" "Miller's law" \
  "Hick's law" "Fitts's law" "Jakob's law")

seed_cards() {
  local n f c bad=0 count
  for n in "${pages[@]}" "${navs[@]}"; do
    c=$(card "$n"); [ -n "$c" ] || { echo "    no card: $n"; bad=1; continue; }
    for f in "What it is" "When to use it" "Key traits" "Colors"; do
      grep -qF -- "- **$f:**" <<<"$c" || { echo "    $n has no $f"; bad=1; }
    done
  done
  for n in "${gradients[@]}"; do
    c=$(card "$n"); [ -n "$c" ] || { echo "    no card: $n"; bad=1; continue; }
    count=$(grep -cE '^- [A-Z][A-Za-z ]+ #[0-9A-F]{6}$' <<<"$c")
    [ "$count" -ge 2 ] && [ "$count" -eq "$(grep -c '^- ' <<<"$c")" ] || { echo "    $n: every color needs a name and a #RRGGBB code"; bad=1; }
  done
  count=$(grep -c '^### ' <<<"$(awk '/^## Page styles/,/^## Design rules/' "$lib")")
  [ "$count" -eq 20 ] || { echo "    expected 20 cards, found $count"; bad=1; }
  return "$bad"
}

no_pictures() {
  local base added
  base=$(git merge-base HEAD origin/main 2>/dev/null || git rev-list --max-parents=0 HEAD | tail -n 1)
  added=$( { git diff --name-only "$base" HEAD; git status --porcelain | cut -c4-; } | grep -iE '\.(png|jpe?g|gif|webp|heic)$')
  [ -z "$added" ] || { echo "    image files: $added"; return 1; }
  ! grep -qiE '\.(png|jpe?g|gif|webp|heic)\b' "$lib" || { echo "    $lib links an image"; return 1; }
}

marie_names_the_look() {
  local bad=0
  has "$marie" "(../guides/style-library.md)" || bad=1
  has "$marie" "two or three matching cards by name, each with one plain line on what it is" || bad=1
  has "$marie" "writes the card I pick into the story by its name" || bad=1
  return "$bad"
}

design_rules() {
  local n c bad=0 section
  section=$(awk '/^## Design rules/{on=1} /^## Adding a style/{on=0} on' "$lib")
  for n in "${rules[@]}"; do
    c=$(awk -v h="### $n" '$0 == h { on = 1; next } on && /^#/ { exit } on' <<<"$section")
    grep -qF -- '- **Don'"'"'t:**' <<<"$c" && grep -qF -- '- **Do:**' <<<"$c" || { echo "    rule missing or without Don't and Do: $n"; bad=1; }
  done
  has "$marie" "Her design follows the style library's **Design rules**" || bad=1
  has "$marie" "checks the screens against the style library's **Design rules** and names any rule a screen breaks" || bad=1
  has "$marie" "unless the project's \`DESIGN.md\` says otherwise" || bad=1
  return "$bad"
}

clash() {
  card "Neo brutalism" | grep -qF -- '- **Clashes with my default look:**' || { echo "    Neo brutalism has no clash line"; return 1; }
  has "$marie" "she says so before I pick it, and the project's \`DESIGN.md\` still wins"
}

no_match() { has "$marie" "If no card fits, she says so, asks me one question about the look, and offers to add a new card"; }

adding() {
  local s
  s=$(awk '/^## Adding a style/{on=1; next} on && /^## /{exit} on' "$lib")
  grep -qF "The screenshot itself is never saved in the repo" <<<"$s" && grep -qF "pull request into the open release branch" <<<"$s" \
    && grep -qF "never a second card with the same name" <<<"$s" || { echo "    Adding a style section incomplete"; return 1; }
}

seed_cards; result "The library holds the seed cards from my screenshots" $?
no_pictures; result "No pictures in the repo" $?
marie_names_the_look; result "Marie names the look I describe" $?
design_rules; result "Marie follows the design rules" $?
clash; result "A style that clashes with my default look" $?
no_match; result "Nothing in the library fits" $?
adding; result "I add a new style from a screenshot" $?
exit "$failed"
