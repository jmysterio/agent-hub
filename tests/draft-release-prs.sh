#!/usr/bin/env bash
# Tests for the story docs/requirements/features/draft-release-prs.feature (release pull requests stay
# drafts until I'm done adding to them). Scenario 1 runs in devops/template/.github/scripts/test-release-gate.sh.
# Run from the repo root: bash tests/draft-release-prs.sh
set -u
failed=0
result() { if [ "$2" -eq 0 ]; then echo "PASS: $1"; else echo "FAIL: $1"; failed=1; fi; }
has() { grep -qF -- "$2" "$1" || { echo "    $1 doesn't say: $2"; return 1; }; }

the_gate_opens_a_draft() {
  local out
  # This CI run's result of the gate's tests when there is one, else run them now.
  if [ -s "${GATE_TESTS_OUT:-}" ]; then out="$(cat "$GATE_TESTS_OUT")"
  else out="$(bash devops/template/.github/scripts/test-release-gate.sh 2>&1)"; fi
  grep -qxF "ok   The release PR opens as a draft" <<<"$out"
}

justin_opens_a_draft_too() {
  local bad=0
  has agents/release-manager.md 'into `main` **as a draft** as soon as the first feature merges' || bad=1
  has agents/release-manager.md "Never mark it ready yourself." || bad=1
  has agents/release-manager.md "a release pull request into \`main\` is always mine to review and merge" || bad=1
  return "$bad"
}

i_mark_it_ready() {
  has AGILE-PROCESS.md "When I'm done adding, I mark it ready, which runs its checks once (the full ones too), then I merge it."
}

the_gate_opens_a_draft; result "The gate opens the release pull request as a draft" $?
justin_opens_a_draft_too; result "Justin opens it as a draft too" $?
i_mark_it_ready; result "I mark it ready when I'm done adding" $?
exit "$failed"
