#!/usr/bin/env bash
# Tests for the "Hyma's pass shows as a GitHub check" story
# (docs/requirements/features/hyma-pass-check.feature): .github/workflows/qa-status.yml and the
# lines in agents/qa.md that set the "Hyma (QA)" check. One function per scenario.
# What needs a real pull request on GitHub is printed as MANUAL lines.
# Run from the repo root: bash .github/scripts/test-qa-status.sh
set -u

root="$(pwd)"
wf="$root/.github/workflows/qa-status.yml"
qa="$root/agents/qa.md"
failed=0
ran=0
out="$(mktemp)"
trap 'rm -f "$out"' EXIT

check() {
  local what="$1"; shift
  if "$@" >"$out" 2>&1; then return 0; fi
  echo "    not ok: $what"
  sed 's/^/      /' "$out"
  scenario_ok=0
}
has() { grep -qF -- "$2" "$1" || { echo "not found in $(basename "$1"): $2"; return 1; }; }
has_re() { grep -qE -- "$2" "$1" || { echo "no line in $(basename "$1") matches: $2"; return 1; }; }
report() {
  ran=$((ran + 1))
  if [ "$scenario_ok" = 1 ]; then echo "PASS: $1"; else echo "FAIL: $1"; failed=$((failed + 1)); fi
}

# Runs the workflow's step with a stand-in gh that answers the status read with $1 ("" = no
# Hyma (QA) status yet) and logs every call. Prints the log.
run_step() {
  local dir; dir="$(mktemp -d)"
  sed -n '/^        run: |$/,$p' "$wf" | sed '1d;s/^          //' >"$dir/step.sh"
  cat >"$dir/gh" <<STUB
#!/usr/bin/env bash
echo "gh \$*" >>"$dir/log"
case "\$*" in *"/status --jq"*) [ -n "$1" ] && echo "$1" ;; esac
exit 0
STUB
  chmod +x "$dir/gh"
  : >"$dir/log"
  PATH="$dir:$PATH" REPO=owner/repo SHA=abc123 bash "$dir/step.sh" >/dev/null
  cat "$dir/log"
  rm -rf "$dir"
}
sets_pending() { run_step "$1" | grep -q 'statuses/abc123 -f state=pending' || { echo "didn't set pending with \"$1\" already there"; return 1; }; }
keeps_result() { ! run_step "$1" | grep 'statuses/abc123' || { echo "overwrote \"$1\" with pending"; return 1; }; }

# Scenario: A new pull request starts yellow
a_new_pull_request_starts_yellow() {
  scenario_ok=1
  check "the workflow exists" test -f "$wf"
  check "it runs on pull requests" has_re "$wf" '^  pull_request:'
  check "into release branches" has "$wf" 'branches: ["release/**"]'
  check "when one opens" has_re "$wf" 'types: \[(.*, )?opened[],]'
  check "it sets a commit status" has "$wf" 'gh api "repos/$REPO/statuses/$SHA"'
  check "on this repo" has "$wf" 'REPO: ${{ github.repository }}'
  check "the status is pending" has "$wf" 'state=pending'
  check "the check is named Hyma (QA)" has "$wf" 'context="Hyma (QA)"'
  check "its text says it's waiting for Hyma" has "$wf" 'description="Waiting for Hyma (QA) to check this commit"'
  echo "    MANUAL: open a test pull request into the release branch; a yellow \"Hyma (QA)\" check says it's waiting for Hyma."
  report "A new pull request starts yellow"
}

# Scenario: Hyma's pass turns it green
hymas_pass_turns_it_green() {
  scenario_ok=1
  check "qa.md says how to set the check green on a pass" has "$qa" '-f state=success -f context="Hyma (QA)"'
  check "the green text names the pass" has "$qa" 'description="QA result: pass"'
  echo "    MANUAL: post a test report with \"QA result: pass\" and set the status as agents/qa.md says; the check is green on that commit."
  report "Hyma's pass turns it green"
}

# Scenario: Hyma's fail turns it red
hymas_fail_turns_it_red() {
  scenario_ok=1
  check "qa.md says how to set the check red on a fail" has "$qa" '-f state=failure -f context="Hyma (QA)"'
  check "the red text says the work goes back to Jesse" has "$qa" 'description="QA result: fail. Back to Jesse (developer)"'
  echo "    MANUAL: the same with \"QA result: fail\"; the check is red and says it goes back to Jesse."
  report "Hyma's fail turns it red"
}

# Scenario: A new push turns it yellow again
a_new_push_turns_it_yellow_again() {
  scenario_ok=1
  check "it runs on every push to the pull request" has_re "$wf" 'types: \[.*synchronize'
  check "and when a closed one reopens" has_re "$wf" 'types: \[.*reopened'
  check "it sets the newest commit (the pull request's head)" has "$wf" 'SHA: ${{ github.event.pull_request.head.sha }}'
  check "a new commit with no result yet is set yellow" sets_pending ""
  check "one already yellow stays yellow" sets_pending pending
  check "a reopened pull request or a re-run keeps a green result" keeps_result success
  check "and keeps a red one" keeps_result failure
  check "pull requests from forks are skipped (their token can't set it)" has "$wf" 'if: github.event.pull_request.head.repo.full_name == github.repository'
  echo "    MANUAL: push a commit to the test pull request; the newest commit's check is yellow, the older one keeps its color."
  report "A new push turns it yellow again"
}

# Scenario: A report for an older commit doesn't clear the newest one
a_report_for_an_older_commit_doesnt_clear_the_newest_one() {
  scenario_ok=1
  check "the status goes on the commit named in her report" has "$qa" 'statuses/<the commit she checked>'
  check "qa.md says an older commit's color never reaches the newest one" has "$qa" 'never sets it on a newer commit'
  echo "    MANUAL: set a pass on an older commit of the test pull request; the newest commit stays yellow."
  report "A report for an older commit doesn't clear the newest one"
}

# Scenario: Hyma doesn't wait on her own check
hyma_doesnt_wait_on_her_own_check() {
  scenario_ok=1
  check "her GitHub checks rule leaves out her own check, like the release gate" \
    has_re "$qa" '^10\. \*\*The GitHub checks\.\*\*.*except the release gate.*and her own "Hyma \(QA\)" check'
  check "AGILE-PROCESS.md says the posting session sets it too" has "$root/AGILE-PROCESS.md" 'that session turns the "Hyma (QA)" check on that commit green or red'
  check "her report section says the session that posts it sets the check" \
    has "$qa" 'the session that posted it sets the "Hyma (QA)" check on the commit she checked'
  report "Hyma doesn't wait on her own check"
}

# Scenario: It stays free
it_stays_free() {
  scenario_ok=1
  check "it uses GitHub's built-in token" has "$wf" 'GH_TOKEN: ${{ secrets.GITHUB_TOKEN }}'
  check "it names no other secret" lacks_re "$wf" 'secrets\.[A-Za-z_]*' -v
  check "nothing is granted by default" has_re "$wf" '^permissions: \{\}'
  check "the job asks only for statuses: write" bash -c "grep -E '^ +[a-z-]+: (read|write)$' '$wf' | tr -d ' ' | sort -u | tr '\n' ' ' | grep -qx 'statuses:write '"
  check "no auto-merge" lacks_re "$wf" '(auto[-_ ]?merge|pulls/[^ ]*/merge|gh pr merge)'
  check "it never checks out or runs the pull request's code" lacks_re "$wf" 'actions/checkout'
  check "the workflow is in CI's test list" has "$root/.github/workflows/ci.yml" 'bash .github/scripts/test-qa-status.sh'
  report "It stays free"
}

# lacks_re with -v: "no secret other than GITHUB_TOKEN".
lacks_re() {
  if [ "${3:-}" = "-v" ]; then
    ! grep -oE -- "$2" "$1" | grep -vx 'secrets.GITHUB_TOKEN' || { echo "other secrets named in $(basename "$1")"; return 1; }
  else
    ! grep -nE -- "$2" "$1" || { echo "should not be in $(basename "$1")"; return 1; }
  fi
}

a_new_pull_request_starts_yellow
hymas_pass_turns_it_green
hymas_fail_turns_it_red
a_new_push_turns_it_yellow_again
a_report_for_an_older_commit_doesnt_clear_the_newest_one
hyma_doesnt_wait_on_her_own_check
it_stays_free

if [ "$failed" -gt 0 ]; then
  echo "$failed of $ran scenario(s) failed."
  exit 1
fi
echo "All $ran scenarios passed."
