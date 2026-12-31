#!/usr/bin/env bash
# Tests for docs/requirements/features/marie-design-rule-clashes.feature (repo design rules win, and Marie flags every clash).
# They read Marie's rulebook and the style library: that's what she follows. Run from the repo root: bash tests/design-rule-clashes.sh
set -u
lib=guides/style-library.md
marie=agents/design.md
failed=0
result() { if [ "$2" -eq 0 ]; then echo "PASS: $1"; else echo "FAIL: $1"; failed=1; fi; }
# says <text> <what it has to say>...
says() { local text="$1" want bad=0; shift; for want in "$@"; do grep -qiF -- "$want" <<<"$text" || { echo "    doesn't say: $want"; bad=1; }; done; return "$bad"; }
# section <file> <heading>: that section, to the next heading of the same level.
section() { awk -v h="## $2" '$0 == h { on = 1; next } on && /^## / { exit } on' "$1"; }

clashes="$(section "$marie" "When a repo has its own design rules")"

no_design_file() { says "$clashes" "no \`DESIGN.md\`" "(../guides/style-library.md)" "**Design rules**" "(../guides/design-taste.md)" "as that repo's rules"; }

own_file_wins() {
  says "$clashes" "\`DESIGN.md\` wins" "designing or reviewing" "\`PRODUCT.md\`" || return 1
  says "$(section "$lib" "Design rules")" "A repo's own design file wins over these rules" "never change that file"
}

flags_and_asks() {
  says "$clashes" "name the clash" "the repo's rule" "her rule" "which one should this repo keep" "one question" "change nothing about that point until I answer" || return 1
  # Both of her jobs point there, so she sees it when she designs and when she reviews.
  local jobs; jobs="$(section "$marie" Jobs)"
  [ "$(grep -c 'When a repo has its own design rules' <<<"$jobs")" -ge 2 ] || { echo "    jobs 1 and 2 don't both point to it"; return 1; }
}

answer_kept() { says "$clashes" "my answer goes into that repo's \`DESIGN.md\`" "pull request" "in my words" "don't ask about the same clash in that repo again"; }

no_design_file; result "A repo with no design file gets Marie's defaults" $?
own_file_wins; result "A repo's own design file wins" $?
flags_and_asks; result "Marie flags a clash and asks me" $?
answer_kept; result "My answer is kept so she doesn't ask twice" $?
echo "MANUAL: in a practice repo, put \"Delete buttons use the brand color\" in DESIGN.md and ask Marie to review a delete screen -> expect one question naming both rules, and no change."
exit "$failed"
