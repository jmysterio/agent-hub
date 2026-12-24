#!/usr/bin/env bash
# Tests for the story docs/requirements/features/merge-ready-alert.feature (tell me when a pull request
# is ready to merge). The gate's part (scenarios 1-5) is in devops/template/.github/scripts/test-release-gate.sh;
# this runs it and checks the rules Justin and Dan read.
# Run from the repo root: bash tests/merge-ready-alert.sh
set -u
failed=0
result() { if [ "$2" -eq 0 ]; then echo "PASS: $1"; else echo "FAIL: $1"; failed=1; fi; }
has() { grep -qF -- "$2" "$1" || { echo "    $1 doesn't say: $2"; return 1; }; }

gate_scenarios() {
  local out t bad=0
  # This CI run's result of the gate's tests when there is one, else run them now.
  if [ -s "${GATE_TESTS_OUT:-}" ]; then out="$(cat "$GATE_TESTS_OUT")"
  else out="$(bash devops/template/.github/scripts/test-release-gate.sh 2>&1)"; fi
  for t in "An alert when only my approval is left" "An alert when only Justin's merge is left" \
    "Never two alerts for one pull request" "No alert while anything else is wrong" "The alert closes when it merges"; do
    grep -qxF "ok   $t" <<<"$out" || { echo "    gate test not passing: $t"; bad=1; }
  done
  return "$bad"
}

justin_closes_it() {
  local bad=0
  has agents/release-manager.md 'Close its `Ready to merge: <title> (#<n>)` issue if one is open' || bad=1
  has AGILE-PROCESS.md "**Ready-to-merge alert** (my call, 2026-12-18)" || bad=1
  return "$bad"
}

dan_lists_them() { has agents/project-manager.md 'Then every open `ready-to-merge` issue'; }

gate_scenarios; result "The gate opens, never repeats and closes the alert" $?
justin_closes_it; result "Justin closes the alert when he merges" $?
dan_lists_them; result "Dan lists open alerts in the brief" $?
exit "$failed"
