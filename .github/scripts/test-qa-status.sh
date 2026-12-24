#!/usr/bin/env bash
# Tests for the "Hyma's pass shows as a GitHub check" story
# (docs/requirements/features/hyma-pass-check.feature): .github/workflows/qa-status.yml (yellow on
# each new commit), .github/workflows/qa-result.yml (green or red from her report) and agents/qa.md.
# Both workflows' real step scripts run here with a stand-in gh. One function per scenario.
# What needs a real pull request on GitHub is printed as MANUAL lines.
# Run from the repo root: bash .github/scripts/test-qa-status.sh
set -u

root="$(pwd)"
wf="$root/.github/workflows/qa-status.yml"
rw="$root/.github/workflows/qa-result.yml"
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
  PATH="$dir:$PATH" REPO=owner/repo SHA=abc123 bash -eo pipefail "$dir/step.sh" >/dev/null
  cat "$dir/log"
  rm -rf "$dir"
}
sets_pending() { run_step "$1" | grep -q 'statuses/abc123 -f state=pending' || { echo "didn't set pending with \"$1\" already there"; return 1; }; }
keeps_result() { ! run_step "$1" | grep 'statuses/abc123' || { echo "overwrote \"$1\" with pending"; return 1; }; }

# Runs qa-result.yml's step for pull request 7 (base $BASE, default release/2026-12-17c; commits
# old111… and new222…) on the report text in $1, with a stand-in gh. Prints the gh calls.
# job_script <job id>: the script of that job's one step in qa-result.yml.
job_script() {
  awk -v job="  $1:" '
    /^  [a-z-]+:$/ { in_job = ($0 == job); on = 0; next }
    in_job && /^        run: \|$/ { on = 1; next }
    on' "$rw" | sed 's/^          //'
}
# job_perms <job id>: what that job may do, on one line.
job_perms() { awk -v job="  $1:" '/^  [a-z-]+:$/ { in_job = ($0 == job) } in_job' "$rw" | grep -E '^ +[a-z-]+: (read|write)$' | tr -d ' ' | sort -u | tr '\n' ' '; }
perms_are() { [ "$(job_perms "$1")" = "$2 " ] || { echo "$1 asks for: $(job_perms "$1")"; return 1; }; }
old=1111111111111111111111111111111111111111
new=2222222222222222222222222222222222222222
run_result() {
  local dir; dir="$(mktemp -d)"
  job_script result >"$dir/step.sh"
  cat >"$dir/gh" <<STUB
#!/usr/bin/env bash
echo "gh \$*" >>"$dir/log"
[ -n "${GH_FAILS:-}" ] && exit 1
case "\$*" in
  *"pulls/7/commits"*) printf '%s\n%s\n' $old $new ;;
  *"pulls/7 --jq"*) echo "${BASE:-release/2026-12-17c}" ;;
esac
exit 0
STUB
  chmod +x "$dir/gh"
  : >"$dir/log"
  : >"$dir/output"
  PATH="$dir:$PATH" GITHUB_OUTPUT="$dir/output" REPO=owner/repo PR=7 BODY="$1" bash -eo pipefail "$dir/step.sh" >"$dir/said" 2>&1 || echo "step exit $?" >>"$dir/log"
  sed 's/^/output: /' "$dir/output" >>"$dir/log"
  cat "$dir/log" "$dir/said"
  rm -rf "$dir"
}

# Runs the "look-again" job's step for commit $new with a stand-in gh. The gate's newest run is $1
# ("<id> <status> <conclusion>", several calls apart by |, "" = none), its newest comment is $2, and
# the pull request's newest commit is $HEAD_SHA (default $new). Prints the gh calls and what it said.
run_again() {
  local dir; dir="$(mktemp -d)"
  job_script look-again >"$dir/step.sh"
  tr '|' '\n' <<<"$1" >"$dir/runs"
  printf '%s' "$2" | base64 -w0 >"$dir/comment"
  cat >"$dir/gh" <<STUB
#!/usr/bin/env bash
echo "gh \$*" >>"$dir/log"
case "\$*" in
  *"/rerun"*) ;;
  *"actions/workflows/release-gate.yml/runs"*) sed -n 1p "$dir/runs"; [ "\$(wc -l <"$dir/runs")" -gt 1 ] && sed -i 1d "$dir/runs" ;;
  *"issues/7/comments"*) cat "$dir/comment"; echo ;;
  *"pulls/7 --jq"*) echo "${STATE:-open} ${HEAD_SHA:-$new}" ;;
esac
exit 0
STUB
  printf '#!/bin/sh\necho slept >>"%s"\n' "$dir/log" >"$dir/sleep"
  chmod +x "$dir/gh" "$dir/sleep"
  : >"$dir/log"
  PATH="$dir:$PATH" REPO=owner/repo PR=7 SHA=$new bash -eo pipefail "$dir/step.sh" >"$dir/said" 2>&1 || echo "step exit $?" >>"$dir/log"
  cat "$dir/log" "$dir/said"
  rm -rf "$dir"
}
waiting_comment="Release gate: not merged. Checked commit $new.

- QA: no report from Hyma names commit ${new:0:7}."
starts_again() { # starts_again <runs> <comment>: exactly one re-run, of run 55
  local log; log="$(run_again "$1" "$2")"
  [ "$(grep -c -- '-X POST repos/owner/repo/actions/runs/55/rerun$' <<<"$log")" = 1 ] && [ "$(grep -c -- '-X ' <<<"$log")" = 1 ] ||
    { echo "expected one re-run of run 55; it did:"; echo "$log"; return 1; }
}
leaves_it() { # leaves_it <runs> <comment> <the reason it must give>
  local log; log="$(run_again "$1" "$2")"
  ! grep -- '-X POST' <<<"$log" || { echo "started something it shouldn't have"; return 1; }
  grep -qF -- "$3" <<<"$log" || { echo "didn't say \"$3\"; it said:"; echo "$log"; return 1; }
}
waits_first() {
  local log; log="$(run_again "55 in_progress null|55 in_progress null|55 completed success" "$waiting_comment")"
  [ "$(grep -c slept <<<"$log")" = 2 ] && grep -q '55/rerun$' <<<"$log" || { echo "didn't wait for the run to finish, then re-run it:"; echo "$log"; return 1; }
}
gives_up_red() {
  local log; log="$(run_again "55 in_progress null" "$waiting_comment")"
  grep -q 'step exit 1' <<<"$log" && ! grep -q 'rerun$' <<<"$log" || { echo "a run that never finishes should end red:"; tail -3 <<<"$log"; return 1; }
}
new_push_stops_it() { HEAD_SHA=$old leaves_it "55 completed success" "$waiting_comment" "isn't the newest commit"; }
closed_stops_it() { STATE=closed leaves_it "55 completed success" "$waiting_comment" "isn't the newest commit"; }
nothing_pasted_in() { ! { job_script result; job_script look-again; } | grep -nF '${{' || { echo "a value is pasted into a script"; return 1; }; }
passes_on() { # passes_on <pass or fail>: the commit handed to look-again, or nothing
  run_result "$(report_on "$1" $new)" | sed -n 's/^output: passed=//p'
}
report_on() { printf '**Hyma (QA)**\nQA result: %s\nCommit checked: %s\n\n- Scenario: x: passed\n' "$1" "$2"; }
sets() { # sets <report result> <commit> <state> <description>
  local log; log="$(run_result "$(report_on "$1" "$2")")"
  grep -qF -- "statuses/$2 -f state=$3 -f context=Hyma (QA) -f description=$4" <<<"$log" ||
    { echo "expected statuses/$2 $3 \"$4\"; gh calls were:"; echo "$log"; return 1; }
}
sets_nothing() { # sets_nothing <report text> <the reason it must give>
  local log; log="$(run_result "$1")"
  ! grep 'statuses/' <<<"$log" || { echo "set a status it shouldn't have"; return 1; }
  grep -qF -- "$2" <<<"$log" || { echo "stopped, but not with \"$2\"; it said:"; echo "$log"; return 1; }
}
into_main() { BASE=main sets_nothing "$(report_on pass $new)" 'Not a pull request into a release branch'; }
fails_loudly() { # a failed GitHub call ends the run red, with no status set
  local log; log="$(GH_FAILS=1 run_result "$(report_on pass $new)")"
  grep -q 'step exit' <<<"$log" && ! grep 'statuses/' <<<"$log" || { echo "a failed GitHub call didn't stop the run red:"; echo "$log"; return 1; }
}
only_on() { # only_on <commit>: a report on it touches no other commit
  ! run_result "$(report_on pass "$1")" | grep 'statuses/' | grep -v "statuses/$1 " ||
    { echo "set a status on a commit other than $1"; return 1; }
}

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
  check "a workflow reads her report when it's posted" test -f "$rw"
  check "it runs on new comments" has_re "$rw" 'types: \[created\]'
  check "a pass on the newest commit turns it green" sets pass $new success "QA result: pass"
  echo "    MANUAL (once this is on main): post a report with \"QA result: pass\"; the check turns green on that commit."
  report "Hyma's pass turns it green"
}

# Scenario: Hyma's fail turns it red
hymas_fail_turns_it_red() {
  scenario_ok=1
  check "a fail turns it red and says it goes back to Jesse" sets fail $new failure "QA result: fail. Back to Jesse (developer)"
  echo "    MANUAL (once this is on main): the same with \"QA result: fail\"; the check is red and says it goes back to Jesse."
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
  check "a report on an older commit sets only that commit" only_on $old
  check "and it does set that one" sets pass $old success "QA result: pass"
  check "a commit that isn't on this pull request is left alone" sets_nothing "$(report_on pass 3333333333333333333333333333333333333333)" "isn't on this pull request"
  check "a short commit id is left alone" sets_nothing "$(report_on pass 2222222)" "isn't a full commit SHA"
  check "a comment that isn't her report is left alone" sets_nothing "$(printf 'Looks good\nQA result: pass\nCommit checked: %s\n' $new)" "Not Hyma's report"
  check "a report with no result line is left alone" sets_nothing "$(printf '**Hyma (QA)**\nCommit checked: %s\n' $new)" "isn't a QA result"
  check "a result line further down (like a quoted older report) doesn't count" sets_nothing "$(printf '**Hyma (QA)**\nQA result:pass\nCommit checked: %s\n\nQA result: pass\n' $new)" "isn't a QA result"
  check "a failed GitHub call ends the run red instead of dropping her result quietly" fails_loudly
  check "a pull request into main is left alone" into_main
  check "only her own report, posted from the owner's account, counts" has "$rw" 'github.event.comment.user.login == github.repository_owner'
  echo "    MANUAL (once this is on main): post a pass naming an older commit; the newest commit stays yellow."
  report "A report for an older commit doesn't clear the newest one"
}

# Scenario: Hyma doesn't wait on her own check
hyma_doesnt_wait_on_her_own_check() {
  scenario_ok=1
  check "her GitHub checks rule leaves out her own check, like the release gate" \
    has_re "$qa" '^10\. \*\*The GitHub checks\.\*\*.*except the release gate.*and her own "Hyma \(QA\)" check'
  check "AGILE-PROCESS.md says the posting session sets it too" has "$root/AGILE-PROCESS.md" 'turns the "Hyma (QA)" check on that commit green or red'
  check "her report section says a workflow sets it from her report" \
    has "$qa" '`.github/workflows/qa-result.yml` sets the "Hyma (QA)" check on the commit she checked'
  report "Hyma doesn't wait on her own check"
}

# Scenario: The gate looks again by itself after Hyma's report (justin-to-actions.feature)
the_gate_looks_again_by_itself_after_hymas_report() {
  scenario_ok=1
  check "a pass is handed on with its commit" test "$(passes_on pass)" = $new
  check "a fail isn't" test -z "$(passes_on fail)"
  check "the second job runs only on a pass" has "$rw" "if: needs.result.outputs.passed != ''"
  check "it starts the pull request's own newest gate run again" starts_again "55 completed success" "$waiting_comment"
  check "also when that run was cancelled before it could comment" starts_again "55 completed cancelled" "Release gate: not merged. Checked commit $old."
  check "also after a fail on the same commit" starts_again "55 completed success" "Release gate: not merged. Checked commit $new.

- QA: Hyma's newest report on commit ${new:0:7} isn't a pass."
  check "a run that's still going is waited for first" waits_first
  check "one that never finishes ends red, not quietly" gives_up_red
  check "a gate that already read her pass is left alone" leaves_it "55 completed success" "Release gate: would merge. Checked commit $new." "already read"
  check "a new push since her report stops it" new_push_stops_it
  check "a closed pull request stops it" closed_stops_it
  check "a pull request the gate never looked at is left alone" leaves_it "" "" "No release gate run"
  check "a late pass on an older commit doesn't stop the one that's waiting" has "$rw" 'group: gate-look-again-${{ github.event.issue.number }}-${{ needs.result.outputs.passed }}'
  check "it looks only at the pull request's own runs of the gate" has "$rw" 'actions/workflows/release-gate.yml/runs?head_sha=$SHA&event=pull_request'
  echo "    MANUAL (once this is on main): post a pass on a test pull request; its Release gate check starts again with no button pressed."
  report "The gate looks again by itself after Hyma's report"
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
  check "the result workflow uses GitHub's built-in token" has "$rw" 'GH_TOKEN: ${{ secrets.GITHUB_TOKEN }}'
  check "it names no other secret" lacks_re "$rw" 'secrets\.[A-Za-z_]*' -v
  check "nothing is granted by default there either" has_re "$rw" '^permissions: \{\}'
  check "the job that sets her check asks only to set statuses and read pull requests" perms_are result "pull-requests:read statuses:write"
  check "the job that starts the gate again asks only for that and to read pull requests" perms_are look-again "actions:write pull-requests:read"
  check "it never checks out code" lacks_re "$rw" 'actions/checkout'
  check "her report's text reaches the script only as data (an env value)" has "$rw" 'BODY: ${{ github.event.comment.body }}'
  check "and is never pasted into the script" nothing_pasted_in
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
the_gate_looks_again_by_itself_after_hymas_report
it_stays_free

if [ "$failed" -gt 0 ]; then
  echo "$failed of $ran scenario(s) failed."
  exit 1
fi
echo "All $ran scenarios passed."
