#!/usr/bin/env bash
# Tests for the story docs/requirements/features/gate-rerun.feature
# (re-run the gate on the pull request itself).
# Scenarios 2 and 3 read the repo's files. Scenario 1 reads a real pull request on GitHub
# (needs `gh` signed in): pass its number as the first argument, or GATE_RERUN_PR.
# Run from the repo root: bash tests/gate-rerun.sh [pr-number]
set -u

pr="${1:-${GATE_RERUN_PR:-}}"
repo="${GATE_RERUN_REPO:-jmysterio/agent-hub}"
failed=0

result() {
  case "$2" in
    0) echo "PASS: $1" ;;
    2) echo "NOT VERIFIED: $1"; [ "$failed" = 1 ] || failed=3 ;; # 3: nothing failed, but not everything could run
    *) echo "FAIL: $1"; failed=1 ;;
  esac
}

# Job 7 of Justin's rulebook (one long line starting "7. ").
job7() { grep -m1 -E '^7\. \*\*Merge checked feature pull requests' agents/release-manager.md; }

# What the gate's "not merged" comment says: the script's own line, run with a stand-in that prints the comment.
not_merged_line() (
  # shellcheck disable=SC2034 # the script's line uses both
  sha=abc123 list="- a problem"
  post_comment() { printf '%s\n' "$1"; }
  eval "$(grep -m1 -F 'post_comment "Release gate: not merged. Checked commit $sha."' devops/template/.github/scripts/release-gate.sh)"
)

second_look_after_hymas_report() {
  # A real PR whose own Release gate run was re-run after Hyma's report: its run shows a later attempt
  # started after her newest report, it finished, and no Release gate check on the PR's newest commit is cancelled.
  if [ -z "$pr" ]; then echo "    NOT VERIFIED: give a pull request number (bash tests/gate-rerun.sh <pr>)"; return 2; fi
  if ! command -v gh >/dev/null || ! command -v jq >/dev/null; then echo "    NOT VERIFIED: needs gh and jq"; return 2; fi
  local sha runs checks qa bad=0
  sha="$(gh api "repos/$repo/pulls/$pr" --jq .head.sha 2>/dev/null)" || { echo "    NOT VERIFIED: can't read PR $pr"; return 2; }
  runs="$(gh api "repos/$repo/actions/workflows/release-gate.yml/runs?head_sha=$sha&per_page=100" --jq '.workflow_runs' 2>/dev/null)" \
    || { echo "    NOT VERIFIED: can't read the gate runs"; return 2; }
  checks="$(gh api "repos/$repo/commits/$sha/check-runs?per_page=100" --jq '[.check_runs[] | select(.name=="Release gate")]' 2>/dev/null)" \
    || { echo "    NOT VERIFIED: can't read the checks"; return 2; }
  # Hyma's newest report on the PR (a comment with a "QA result:" line).
  qa="$(gh api "repos/$repo/issues/$pr/comments?per_page=100" --jq '[.[] | select(.body | test("(^|\\n)QA result: "))] | last | .created_at // ""' 2>/dev/null)" \
    || { echo "    NOT VERIFIED: can't read the comments"; return 2; }
  if [ -z "$qa" ]; then echo "    NOT VERIFIED: PR $pr has no report from Hyma yet"; return 2; fi
  echo "    PR $pr, commit ${sha:0:7}: $(jq length <<<"$runs") gate run(s), attempts $(jq -r '[.[].run_attempt] | map(tostring) | join(",")' <<<"$runs")"
  if [ "$(jq --arg qa "$qa" '[.[] | select(.event=="pull_request" and .run_attempt > 1 and .run_started_at > $qa)] | length' <<<"$runs")" = 0 ]; then
    echo "    the PR's own gate run (event pull_request) wasn't run again after Hyma's report ($qa)"; bad=1
  fi
  if [ "$(jq '[.[] | select(.status != "completed")] | length' <<<"$runs")" != 0 ]; then
    echo "    NOT VERIFIED: a gate run is still going; run again when it finishes"; return 2
  fi
  if [ "$(jq '[.[] | select(.conclusion=="cancelled")] | length' <<<"$checks")" != 0 ]; then
    echo "    a Release gate check on the PR shows as cancelled"; bad=1
  fi
  return "$bad"
}

rulebook_says_how() {
  local line bad=0
  line="$(job7)"
  [ -n "$line" ] || { echo "    no job 7 in agents/release-manager.md"; return 1; }
  [[ "$line" == *"re-run the pull request's own **Release gate** run"* ]] \
    || { echo "    job 7 doesn't say to re-run the pull request's own Release gate run"; bad=1; }
  [[ "$line" == *"Re-run all jobs"* ]] \
    || { echo "    job 7 doesn't say Re-run all jobs (re-run failed jobs does nothing: the gate's run ends green)"; bad=1; }
  [[ "$line" == *"actions/workflows/release-gate.yml/runs?head_sha="*"event=pull_request"* ]] \
    || { echo "    job 7 doesn't say how to find the gate's own pull_request run (not another workflow's)"; bad=1; }
  [[ "$line" == *"wait for it to finish first"* ]] \
    || { echo "    job 7 doesn't say to wait while the gate's run is still going"; bad=1; }
  [[ "$line" == *"actions/workflows/release-gate.yml/dispatches"* ]] \
    && { echo "    job 7 still tells Justin to start a new run by hand (dispatch)"; bad=1; }
  return "$bad"
}

the_gates_comment_says_how() {
  local line bad=0
  line="$(not_merged_line)"
  [ -n "$line" ] || { echo "    release-gate.sh posts no \"not merged\" comment"; return 1; }
  [[ "$line" == *"re-run this PR's own **Release gate** check"* ]] \
    || { echo "    the comment doesn't say to re-run this PR's own Release gate check"; bad=1; }
  [[ "$line" == *"Re-run all jobs"* ]] \
    || { echo "    the comment doesn't say Re-run all jobs"; bad=1; }
  [[ "$line" == *"re-run the **Release gate** workflow for this PR"* ]] \
    && { echo "    the comment still says to re-run the workflow (a new run)"; bad=1; }
  return "$bad"
}

for scenario in \
  second_look_after_hymas_report \
  rulebook_says_how \
  the_gates_comment_says_how
do
  "$scenario"
  result "$scenario" "$?"
done

exit "$failed"
