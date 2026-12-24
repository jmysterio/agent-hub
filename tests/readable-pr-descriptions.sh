#!/usr/bin/env bash
# Tests for the story docs/requirements/features/readable-pr-descriptions.feature
# (pull request descriptions I can digest). Reads both pull request templates and Jesse's rules.
# Run from the repo root: bash tests/readable-pr-descriptions.sh
set -u
failed=0
result() { if [ "$2" -eq 0 ]; then echo "PASS: $1"; else echo "FAIL: $1"; failed=1; fi; }
has() { grep -qF -- "$2" "$1" || { echo "    $1 doesn't say: $2"; return 1; }; }
TEMPLATES=(devops/template/.github/PULL_REQUEST_TEMPLATE.md .github/PULL_REQUEST_TEMPLATE.md)

# notes_from <description>: what release-gate.sh's own what_changed takes from it.
notes_from() (
  body="$1"
  pr_field() { printf '%s\n' "$body"; }
  eval "$(sed -n '/^what_changed() {/,/^}/p' devops/template/.github/scripts/release-gate.sh)"
  what_changed
)

it_opens_with_what_changes_for_me() {
  local bad=0 t first
  for t in "${TEMPLATES[@]}"; do
    first=$(grep -m1 '^## ' "$t")
    [ "$first" = "## What changes for you" ] || { echo "    $t starts with: $first"; bad=1; }
  done
  return "$bad"
}

one_line_per_story() {
  local bad=0 t
  for t in "${TEMPLATES[@]}"; do
    has "$t" "## Stories" || bad=1
    has "$t" "One line per story, in build order: its spec, its commit, what to look at, its risk." || bad=1
  done
  return "$bad"
}

the_risk_levels_are_explained() {
  local bad=0 t
  for t in "${TEMPLATES[@]}"; do
    has "$t" "low = words or docs only; medium = changes how an agent works or what a script does;" || bad=1
    has "$t" "high = CI, secrets, money, deleting anything, or main. The highest story sets the risk above." || bad=1
  done
  return "$bad"
}

jesse_fills_it_in() {
  has agents/developer.md "**What changes for you** first, in plain English, then one line per story with its commit, what to look at and its risk" &&
  has devops/claude-global/commands/start-feature.md "**What changes for you** first, a few plain-English bullets on what I'll notice"
}

the_gates_sections_stay() {
  local bad=0 t
  for t in "${TEMPLATES[@]}"; do
    has "$t" "## Tests that actually ran" || bad=1
    has "$t" "## Sensitive changes" || bad=1
  done
  # The release notes still find the plain-English bullets: the gate's own function, on each template with a bullet filled in.
  for t in "${TEMPLATES[@]}"; do
    [ "$(notes_from "$(sed '/^## What changes for you/a - Adds y to the home screen.' "$t")")" = "- Adds y to the home screen." ] ||
      { echo "    the gate's release notes don't find the bullets in $t"; bad=1; }
  done
  return "$bad"
}

it_opens_with_what_changes_for_me; result "It opens with what changes for me" $?
one_line_per_story; result "One line per story" $?
the_risk_levels_are_explained; result "The risk levels are explained" $?
jesse_fills_it_in; result "Jesse fills it in" $?
the_gates_sections_stay; result "The gate's sections stay" $?
exit "$failed"
