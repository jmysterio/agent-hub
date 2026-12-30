#!/usr/bin/env bash
# Tests for the story docs/requirements/features/plan-to-stories.feature (a finished plan goes
# straight to stories). They read the rules in /start-feature and Okufre's rulebook; scenario 3 also
# uses the gate's own tests, which run the real gate against a stand-in GitHub.
# Run from the repo root: bash tests/plan-to-stories.sh
set -u
failed=0
command=devops/claude-global/commands/start-feature.md
okufre=agents/solution-architect.md
result() { if [ "$2" -eq 0 ]; then echo "PASS: $1"; else echo "FAIL: $1"; failed=1; fi; }
# The plan's own section in each file, so words elsewhere can't stand in for a missing rule.
section() {
  case "$1" in
    "$command") awk '/^## 0c\./ { on = 1; print; next } on && /^## / { exit } on' "$1" ;;
    *) awk '/^## A finished plan/ { on = 1; print; next } on && /^## / { exit } on' "$1" ;;
  esac
}
both_say() {
  local f bad=0
  for f in "$command" "$okufre"; do
    grep -qF -- "$1" <<<"$(section "$f")" || { echo "    $f doesn't say in its plan section: $1"; bad=1; }
  done
  return "$bad"
}

a_plan_skips_the_interview() {
  local bad=0
  both_say "Skip the interview" || bad=1
  both_say "docs/requirements/plans/<short-name>.md" || bad=1
  both_say "in one go" || bad=1
  both_say "only what the plan leaves open, all in one message" || bad=1
  # The place that says the interview is for every time has to know about plans.
  grep -qF "**The interview, every time** (a finished plan skips it: step 0c)." "$command" || { echo "    $command: step 2 still interviews me about a plan"; bad=1; }
  return "$bad"
}
one_approval_for_the_whole_plan() {
  local bad=0
  both_say "one pull request that holds only the stories and the plan" || bad=1
  both_say "Two merges approve them, both mine: that pull request into the release branch, then the release into \`main\`" || bad=1
  both_say "No build starts before both" || bad=1
  return "$bad"
}
only_my_merge_approves_a_story() {
  local bad=0 out
  both_say "Until they're on \`main\` they wait for me, whatever their status line says" || bad=1
  both_say "The release pull request names each story my merge will approve" || bad=1
  # This CI run's result of the gate's tests when there is one, else run them now. That test has a
  # story whose own line says "# Status: approved" and which isn't on main.
  if [ -s "${GATE_TESTS_OUT:-}" ]; then out="$(cat "$GATE_TESTS_OUT")"
  else out="$(bash devops/template/.github/scripts/test-release-gate.sh 2>&1)"; fi
  for t in "Spec is a draft or missing" "Issue fix story waits for approval like any story"; do
    grep -qxF "ok   $t" <<<"$out" || { echo "    the gate's own test didn't pass: $t"; bad=1; }
  done
  return "$bad"
}
the_plan_is_built_as_one_epic() {
  local bad=0
  both_say "Four or more stories are one epic" || bad=1
  both_say "every story names the same \`# Branch: feature/<epic's short name>\`" || bad=1
  both_say "in the plan's order, with one pull request" || bad=1
  return "$bad"
}
a_release_is_already_open() {
  local bad=0
  both_say "If a release branch is open with unfinished work" || bad=1
  both_say "the stories wait for that release, and name it" || bad=1
  both_say "A branch that only holds an Agent Hub update isn't unfinished work" || bad=1
  return "$bad"
}

a_plan_skips_the_interview; result "A plan skips the interview" $?
one_approval_for_the_whole_plan; result "One approval for the whole plan" $?
only_my_merge_approves_a_story; result "Only my merge approves a story" $?
the_plan_is_built_as_one_epic; result "The plan is built as one epic" $?
a_release_is_already_open; result "A release is already open" $?
exit "$failed"
