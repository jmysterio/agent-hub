#!/usr/bin/env bash
# Tests for the story docs/requirements/features/merge-checks.feature (merge checks before a
# feature reaches the release branch). The release gate is real code, so its scenarios run the
# gate's own tests (devops/template/.github/scripts/test-release-gate.sh, a fake gh with fixtures)
# and look for the test named after each scenario. The rules that live in markdown are checked
# by reading the right file. Run from the repo root: bash tests/merge-checks.sh
set -u

justin="agents/release-manager.md"
dan="agents/project-manager.md"
okufre="agents/solution-architect.md"
workflow=".github/workflows/release-gate.yml"
template_workflow="devops/template/.github/workflows/release-gate.yml"
config=".github/release-gate.json"
failed=0

# What the gate's tests printed: from this CI run when there is one, else run them now.
gate_out="${GATE_TESTS_OUT:-}"
if [ ! -s "$gate_out" ]; then
  gate_out="$(mktemp)"
  trap 'rm -f -- "$gate_out"' EXIT
  bash devops/template/.github/scripts/test-release-gate.sh >"$gate_out" 2>&1
fi

# Succeed when one line of the input holds every word given (case doesn't matter).
# Each argument is one word or phrase, so a phrase can hold spaces or "|".
line_has() {
  local IFS=$'\x1f'
  awk -v words="$*" '
    BEGIN { n = split(tolower(words), w, "\x1f") }
    { l = tolower($0); ok = 1
      for (i = 1; i <= n; i++) if (index(l, w[i]) == 0) { ok = 0; break }
      if (ok) { found = 1 } }
    END { exit found ? 0 : 1 }
  '
}

has() { local file="$1"; shift; line_has "$@" < "$file"; }

# gate_test <name>: that release gate test ran and passed.
gate_test() { grep -qxF "ok   $1" "$gate_out"; }

check() {
  # check "<what>" <command...>: prints why when it fails.
  local what="$1"; shift
  if ! "$@"; then
    echo "    missing: $what"
    return 1
  fi
}

result() {
  if [ "$2" -eq 0 ]; then echo "PASS: $1"; else echo "FAIL: $1"; failed=1; fi
}

all_checks_green_justin_merges() {
  local bad=0
  check "gate test 'All checks green, Justin merges' passes" gate_test "All checks green, Justin merges" || bad=1
  check "gate test 'Three-per-file limit: waits for its merge order' passes" \
    gate_test "Three-per-file limit: waits for its merge order" || bad=1
  check "gate test 'Three-per-file limit: a fourth story on a file needs a merge order' passes" \
    gate_test "Three-per-file limit: a fourth story on a file needs a merge order" || bad=1
  check "gate test \"Hyma's pass names the latest commit\" passes" gate_test "Hyma's pass names the latest commit" || bad=1
  check "Justin merges only when Hyma's pass, green CI and the gate's \"would merge\" name the newest commit" \
    has "$justin" "only when Hyma's pass, green CI" "would merge" "newest commit" || bad=1
  check "Justin merges that exact commit with a merge commit" \
    has "$justin" "merge_method=merge" "sha=<newest commit>" || bad=1
  echo "    MANUAL: on a test repo, pass a non-visual PR through Hyma -> expect Justin's merge commit on the release branch, main untouched."
  return "$bad"
}

visual_or_sensitive_change_waits_for_my_approval() {
  local bad=0 f
  check "gate test 'Visual or sensitive change waits for my approval' passes" \
    gate_test "Visual or sensitive change waits for my approval" || bad=1
  check "Justin never merges while needs-approval is on" \
    has "$justin" 'Never while `needs-approval` is on' || bad=1
  check "my approval is the label coming off (me, or Claude on my word) or my own merge" \
    has "$justin" "My approval" "label coming off" "Claude on my word" "My own merge" || bad=1
  for f in "$workflow" "$template_workflow"; do
    check "$f looks again when a label comes off" grep -qE '^ *types: \[.*unlabeled.*\]' "$f" || bad=1
  done
  echo "    MANUAL: approve a labeled test PR -> expect Justin's merge only after you take the label off."
  return "$bad"
}

the_labels_go_on_the_story_and_the_pull_request() {
  local bad=0
  check "gate test 'The labels go on the story and the pull request' passes (each Examples row)" \
    gate_test "The labels go on the story and the pull request" || bad=1
  check "Okufre's story format names sensitive-change on the # Labels: line" \
    has "$okufre" "# Labels: needs-approval, visual-change" "sensitive-change" || bad=1
  check "an Okufre rule gives a sensitive story '# Labels: needs-approval, sensitive-change'" \
    has "$okufre" '`# Labels: needs-approval, sensitive-change`' "all three" "release gate" || bad=1
  check "AGILE-PROCESS.md no longer marks the # Labels: line planned" \
    has AGILE-PROCESS.md '`# Labels: needs-approval, visual-change`: on any visual story' || bad=1
  return "$bad"
}

labels_added_when_the_changes_show_it() {
  local bad=0
  check "gate test 'Labels added when the changes show it' passes" \
    gate_test "Labels added when the changes show it" || bad=1
  check "the gate's sensitive and visual lists are in $config" \
    jq -e 'has("visual_paths") and has("sensitive_paths")' "$config" >/dev/null || bad=1
  echo "    MANUAL: open a test PR that changes a file on sensitive_paths, with no # Labels: line -> expect needs-approval and sensitive-change on it, and the gate waiting."
  return "$bad"
}

one_of_the_release_gates_checks_fails() {
  local bad=0 f
  check "gate test \"One of the release gate's checks fails\" passes" \
    gate_test "One of the release gate's checks fails" || bad=1
  for f in "$workflow" "$template_workflow"; do
    check "$f may open issues" grep -qE '^ *issues: write' "$f" || bad=1
  done
  echo "    MANUAL: push a commit that turns a required check red on a test PR -> expect one bug issue naming the check, and no merge."
  return "$bad"
}

wrong_base_branch() {
  local bad=0 f
  check "gate test 'Wrong base branch' passes" gate_test "Wrong base branch" || bad=1
  for f in "$workflow" "$template_workflow"; do
    check "$f runs on feature pull requests into main too" grep -qE '^ *branches: \["release/\*\*", main\]' "$f" || bad=1
  done
  return "$bad"
}

issue_fix_story_waits_for_approval_like_any_story() {
  local bad=0
  check "gate test 'Issue fix story waits for approval like any story' passes" \
    gate_test "Issue fix story waits for approval like any story" || bad=1
  return "$bad"
}

rulebook_check_stops_a_mangled_agent_file() {
  local bad=0
  check "the rulebook check's own tests pass (bash .github/scripts/test-rulebook-check.sh)" \
    bash .github/scripts/test-rulebook-check.sh >/dev/null 2>&1 || bad=1
  check "\"Rulebook check\" is a required check in $config" \
    jq -e '.required_checks | index("Rulebook check")' "$config" >/dev/null || bad=1
  check "gate test 'Rulebook check stops a mangled agent file' passes" \
    gate_test "Rulebook check stops a mangled agent file" || bad=1
  return "$bad"
}

dan_hears_about_every_pass_fail_and_merge() {
  local bad=0
  check "Dan's post lists each Hyma and gate pass and fail and each Justin merge, with story and project" \
    has "$dan" "Checks and merges since the last post" "Hyma report" "release gate comment" "Justin merged" "story and project" || bad=1
  check "Dan's post lists every open needs-approval story and PR with its type label and whether checks are green" \
    has "$dan" 'every open story and pull request labeled `needs-approval`' "type label" "checks are green" || bad=1
  echo "    MANUAL: read the next brief after a test pass, a test fail, a merge and an open labeled PR -> expect all four listed."
  return "$bad"
}

for scenario in \
  all_checks_green_justin_merges \
  visual_or_sensitive_change_waits_for_my_approval \
  the_labels_go_on_the_story_and_the_pull_request \
  labels_added_when_the_changes_show_it \
  one_of_the_release_gates_checks_fails \
  wrong_base_branch \
  issue_fix_story_waits_for_approval_like_any_story \
  rulebook_check_stops_a_mangled_agent_file \
  dan_hears_about_every_pass_fail_and_merge
do
  "$scenario"
  result "$scenario" "$?"
done

exit "$failed"
