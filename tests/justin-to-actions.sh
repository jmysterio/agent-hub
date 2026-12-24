#!/usr/bin/env bash
# Tests for the story docs/requirements/features/justin-to-actions.feature (Justin's release jobs run
# as GitHub Actions). Scenarios 1, 2, 4 and 5 run in devops/template/.github/scripts/test-release-gate.sh,
# 3 in .github/scripts/test-qa-status.sh and 6 in .github/scripts/test-hotfix-merge-back.sh. This file
# checks the live settings, Justin's rulebook and that it all stays free.
# Run from the repo root: bash tests/justin-to-actions.sh
set -u
justin="agents/release-manager.md"
failed=0
result() { if [ "$2" -eq 0 ]; then echo "PASS: $1"; else echo "FAIL: $1"; failed=1; fi; }
job() { grep -m1 -E "^$1\. \*\*" "$justin"; }
says() { [[ "$2" == *"$3"* ]] || { echo "    $1 doesn't say: $3"; return 1; }; }

the_gate_really_merges_in_agent_hub() {
  local bad=0
  [ "$(jq -r .dry_run .github/release-gate.json)" = false ] || { echo "    dry_run is still on in .github/release-gate.json"; bad=1; }
  # Every other repo's gate stays as it is.
  [ "$(jq -r .dry_run devops/template/.github/release-gate.json)" = true ] || { echo "    the template's gate would merge in other repos"; bad=1; }
  # The gate runs this script with its own rights right after a merge, so a change to it waits for me.
  jq -e '.sensitive_paths | index("scripts/lessons-board.py")' .github/release-gate.json >/dev/null || { echo "    a change to scripts/lessons-board.py doesn't wait for me"; bad=1; }
  return "$bad"
}

what_its_merges_start() {
  # Merges made with GitHub's built-in token start nothing by themselves.
  local bad=0 f
  for f in $(jq -r '.conflict_workflow, .release_checks[]' .github/release-gate.json); do
    grep -q '^  workflow_dispatch:' ".github/workflows/$f" || { echo "    $f can't be started by name"; bad=1; }
  done
  [ "$(jq -c '[.conflict_workflow, .release_checks]' .github/release-gate.json)" = '["merge-conflict.yml",["ci.yml","security.yml"]]' ] || { echo "    the settings don't name the conflict check, CI and Security"; bad=1; }
  grep -q 'allowed_bots:.*github-actions\[bot\]' .github/workflows/merge-conflict.yml || { echo "    Claude's conflict fix would refuse a run the gate started"; bad=1; }
  grep -qE 'types: \[.*closed' .github/workflows/release-gate.yml || { echo "    the gate never sees my own merge"; bad=1; }
  return "$bad"
}

justins_rulebook_says_what_moved() {
  local bad=0 pair n file jobs
  # The job, and the workflow that does it now.
  for pair in 2:release-gate 3:release-gate 5:release-gate 6:merge-conflict 7:release-gate 7:qa-result 8:hotfix-merge-back; do
    n="${pair%%:*}" file=".github/workflows/${pair#*:}.yml"
    [ -f "$file" ] || { echo "    $file doesn't exist"; bad=1; }
    says "job $n" "$(job "$n")" "\`$file\`" || bad=1
  done
  jobs="$(awk '/^## Jobs/ { on = 1; next } on && /^## / { exit } on' "$justin")"
  says "the Jobs section" "$jobs" "The only job left for a Claude session is the rollback summary (job 9), written on Sonnet when I ask for a rollback." || bad=1
  says "job 9" "$(job 9)" "Write that summary on Sonnet" || bad=1
  if grep -qF "no GitHub Action writes it" "$justin"; then echo "    job 3 still says no GitHub Action writes the notes"; bad=1; fi
  if grep -qF "For now it only reports" AGILE-PROCESS.md; then echo "    AGILE-PROCESS.md still says the gate only reports"; bad=1; fi
  return "$bad"
}

it_stays_free() {
  local bad=0 f names
  # The gate, the re-run and the merge-back: only the built-in token and the alerts token that's already there.
  for f in .github/workflows/release-gate.yml .github/workflows/qa-result.yml .github/workflows/hotfix-merge-back.yml; do
    [ -f "$f" ] || { echo "    $f doesn't exist"; bad=1; continue; }
    names="$(grep -oE 'secrets\.[A-Za-z_]+' "$f" | sort -u | grep -vxE 'secrets\.(GITHUB_TOKEN|RELEASE_GATE_ALERTS_TOKEN)')"
    [ -z "$names" ] || { echo "    $f uses another secret: $names"; bad=1; }
    if grep -nE '^ +(- )?uses:' "$f" | grep -vE 'uses: actions/checkout@'; then echo "    $f uses an action that isn't GitHub's checkout"; bad=1; fi
    if grep -niE 'anthropic|claude-code|claude -p|auto_merge|--auto|runs-on: .*(large|cores)' "$f"; then echo "    $f calls Claude or a paid feature"; bad=1; fi
  done
  for f in devops/template/.github/scripts/release-gate.sh .github/scripts/hotfix-merge-back.sh; do
    [ -f "$f" ] || { echo "    $f doesn't exist"; bad=1; continue; }
    if grep -niE 'anthropic|claude -p|auto_merge|enablePullRequestAutoMerge' "$f"; then echo "    $f calls Claude or auto-merge"; bad=1; fi
  done
  [ "$(jq -c .dispatch_workflows .github/release-gate.json)" = "[]" ] || { echo "    the gate starts other workflows"; bad=1; }
  return "$bad"
}

the_gate_really_merges_in_agent_hub; result "The gate really merges, in Agent Hub only" $?
what_its_merges_start; result "What its merges start by name" $?
justins_rulebook_says_what_moved; result "Justin's rulebook says what moved" $?
it_stays_free; result "It stays free" $?
exit "$failed"
