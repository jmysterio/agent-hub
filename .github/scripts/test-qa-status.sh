#!/usr/bin/env bash
# Tests for the "Hyma's pass shows as a GitHub check" story
# (docs/requirements/features/hyma-pass-check.feature): .github/workflows/qa-status.yml (yellow on
# each new commit), .github/workflows/qa-result.yml (green or red from her report) and agents/qa.md.
# Both workflows' real step scripts run here with a stand-in gh. One function per scenario.
# What needs a real pull request on GitHub is printed as MANUAL lines.
# Also the "Hyma checks pull requests inside GitHub on Sonnet" story
# (docs/requirements/features/hyma-in-github.feature): .github/workflows/qa-check.yml and its script,
# .github/scripts/qa-check.sh, run here with a stand-in gh, because nothing here may reach GitHub.
# Run from the repo root: bash .github/scripts/test-qa-status.sh
set -u
# The stand-ins below read these two. Hyma's own run in GitHub sets BASE for its step, and that one
# must not reach them.
unset BASE FROM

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

# Runs qa-result.yml's step for pull request 7 (from $FROM, default release/2026-12-17c, into $BASE, default main; commits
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
  *"pulls/7 --jq"*) echo "${BASE:-main} ${FROM:-release/2026-12-17c}" ;;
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
# the pull request's newest commit is $HEAD_SHA (default $new). The report is $REPORT (default: Vera's pass on $new). Prints the gh calls and what it said.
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
  *"pulls/7 --jq"*".base.ref"*) echo "$new ${BASE:-release/2026-12-17c}" ;;
  *"pulls/7 --jq"*) echo "${STATE:-open} ${DRAFT:-false} ${HEAD_SHA:-$new}" ;;
esac
exit 0
STUB
  printf '#!/bin/sh\necho slept >>"%s"\n' "$dir/log" >"$dir/sleep"
  chmod +x "$dir/gh" "$dir/sleep"
  : >"$dir/log"
  PATH="$dir:$PATH" REPO=owner/repo PR=7 BODY="${REPORT:-$(vera pass $new)}" bash -eo pipefail "$dir/step.sh" >"$dir/said" 2>&1 || echo "step exit $?" >>"$dir/log"
  cat "$dir/log" "$dir/said"
  rm -rf "$dir"
}
vera() { printf '**Vera (Security)**\nSecurity result: %s\nCommit checked: %s\n' "$1" "$2"; }
waiting_comment="Release gate: not merged. Checked commit $new.

- Security review: no report from Vera names commit ${new:0:7}."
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
draft_stops_it() { DRAFT=true leaves_it "55 completed skipped" "$waiting_comment" "It's a draft"; }
nothing_pasted_in() { ! { job_script result; job_script look-again; } | grep -nF '${{' || { echo "a value is pasted into a script"; return 1; }; }
with_report() { local REPORT="$1"; shift; "$@"; }
into_main_too() { BASE=main leaves_it "55 completed success" "$waiting_comment" "doesn't go into a release branch"; }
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
into_main() { FROM=feature/x sets_nothing "$(report_on pass $new)" 'Not a release or hotfix pull request'; }
hotfix_too() { FROM=hotfix/x sets fail $new failure "QA result: fail. Back to Jesse (developer)"; }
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
  check "into main, from a release or a hotfix (hyma-on-release.feature)" has "$wf" "(startsWith(github.head_ref, 'release/') || startsWith(github.head_ref, 'hotfix/'))"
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
  check "a fail turns it red and says how it's fixed" sets fail $new failure "QA result: fail. Fix it in a new feature pull request into this release"
  check "a hotfix's fail goes back to Jesse" hotfix_too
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
  check "pull requests from forks are skipped (their token can't set it)" has "$wf" 'github.event.pull_request.head.repo.full_name == github.repository &&'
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
  check "a feature into main is left alone" into_main
  check "her report counts from the owner's account" has "$rw" 'github.event.comment.user.login == github.repository_owner'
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

# Scenario: The gate looks again by itself after Hyma's report (justin-to-actions.feature). Since
# hyma-on-release.feature, a feature waits for Vera's and Marie's reports, not Hyma's.
the_gate_looks_again_by_itself_after_hymas_report() {
  scenario_ok=1
  check "Hyma's own report on a release starts no gate" bash -c "! grep -q 'needs: result' '$rw'"
  check "an older commit's report is left alone" with_report "$(vera pass $old)" leaves_it "55 completed success" "$waiting_comment" "isn't about"
  check "Marie's review counts too" with_report "$(printf '**Marie (Design)**\nDesign result: pass\nCommit checked: %s' $new)" starts_again "55 completed success" "Release gate: not merged. Checked commit $new.

- Design review: no review from Marie names commit ${new:0:7}."
  check "a fail after a pass is looked at too" with_report "$(vera fail $new)" starts_again "55 completed success" "Release gate: not merged. Checked commit $new."
  # A code review too, with or without an agent's name first (github-auto-merge.feature).
  local no_review="Release gate: waiting, nothing is broken. Checked commit $new.

- Reviews: no \`Ponytail review:\` or \`Code review:\` comment names commit ${new:0:7}."
  check "a late code review counts too" with_report "$(printf '**Jesse (Developer)**\n\nCode review: found 0. Reviewed %s.' "${new:0:7}")" starts_again "55 completed success" "$no_review"
  check "a review the gate has already read starts nothing" with_report "Code review: found 0. Reviewed $new." leaves_it "55 completed success" "Release gate: waiting, nothing is broken. Checked commit $new.

- Needs approval: labeled \`needs-approval\`." "already read"
  check "a hotfix has no gate" into_main_too
  check "it starts the pull request's own newest gate run again" starts_again "55 completed success" "$waiting_comment"
  check "also when that run was cancelled before it could comment" starts_again "55 completed cancelled" "Release gate: not merged. Checked commit $old."
  check "also after a fail on the same commit" starts_again "55 completed success" "Release gate: not merged. Checked commit $new.

- Security review: Vera's newest report on commit ${new:0:7} isn't a pass."
  check "a run that's still going is waited for first" waits_first
  check "one that never finishes ends red, not quietly" gives_up_red
  check "a gate that already read it is left alone" leaves_it "55 completed success" "Release gate: would merge. Checked commit $new." "already read"
  check "a new push since her report stops it" new_push_stops_it
  check "a closed pull request stops it" closed_stops_it
  check "a draft is left alone: marking it ready starts its own look" draft_stops_it
  check "a run skipped while it was a draft isn't started again" leaves_it "55 completed skipped" "$waiting_comment" "skipped"
  check "a pull request the gate never looked at is left alone" leaves_it "" "" "No release gate run"
  check "a late pass on an older commit doesn't stop the one that's waiting" bash -c "! grep -A99 '^  look-again:' '$rw' | grep -q 'concurrency:'"
  check "it looks only at the pull request's own runs of the gate" has "$rw" 'actions/workflows/release-gate.yml/runs?head_sha=$SHA&event=pull_request'
  echo "    MANUAL (once this is on main): post Vera's pass on a test pull request; its Release gate check starts again with no button pressed."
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
  check "CI runs every test beside a script, this one too" has "$root/.github/workflows/ci.yml" "'*/test-*.sh'"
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

# ---- Hyma inside GitHub (hyma-in-github.feature) ----
cw="$root/.github/workflows/qa-check.yml"
cs="$root/.github/scripts/qa-check.sh"
story=docs/requirements/features/x.feature

# wf <python expression on w (the workflow), on (its triggers) and args (the Claude step)>
wf() {
  python3 - "$cw" "$1" <<'PY'
import sys, yaml
w = yaml.safe_load(open(sys.argv[1]))
claude = [s for j in w["jobs"].values() for s in j.get("steps", []) if "claude-code-action" in s.get("uses", "")]
print(eval(sys.argv[2], {"w": w, "on": w.get(True, w.get("on")), "jobs": w["jobs"], "claude": claude, "args": claude[0]["with"]["claude_args"], "prompt": claude[0]["with"]["prompt"]}))
PY
}
is() { local got; got="$(wf "$1")"; [ "$got" = "$2" ] || { echo "$1 is \"$got\", not \"$2\""; return 1; }; }

# A made-up GitHub for one pull request, 7, with every check green. It's a hotfix: a release's own rules
# (which stories, nothing built, no Hyma on a feature) are tested in tests/hyma-on-release.sh. Each test changes what it needs.
new_github() {
  gh_dir="$(mktemp -d)"
  jq -n --arg sha "$new" --arg body "Story: $story" '{state: "open", draft: false, body: $body, labels: [],
    head: {ref: "hotfix/x", sha: $sha, repo: {full_name: "owner/repo"}}, base: {ref: "main"}, changed_files: 1}' >"$gh_dir/pr.json"
  jq -n '{check_runs: [["Scripts, hooks and JSON", "Secret scan (blocking)", "Rulebook check"] | to_entries[]
    | {id: .key, name: .value, status: "completed", conclusion: "success", html_url: "https://x"}]}' >"$gh_dir/runs.json"
  echo '[]' >"$gh_dir/comments.json"
  printf '# Security: no\n' >"$gh_dir/story"
  cat >"$gh_dir/gh" <<'STUB'
#!/usr/bin/env bash
d="$(dirname "$0")"
printf 'gh %s\n' "$*" >>"$d/log"
case "$*" in
  *"-X "* | *"/statuses/"*) ;;
  *"/check-runs"*) cat "$d/runs.json" ;;
  *"issues/7/comments"*) cat "$d/comments.json" ;;
  *"/contents/"*) jq -n --arg c "$(base64 -w0 "$d/story")" '{content: $c}' ;;
  *"pulls?state=open"*) jq '[. + {number: 7}]' "$d/pr.json" ;;
  *"pulls/7") cat "$d/pr.json" ;;
  *"pulls/7/files"*) echo '[{"filename": "app.sh"}]' ;;
  *) echo "stand-in gh: no answer for: $*" >&2; exit 1 ;;
esac
STUB
  chmod +x "$gh_dir/gh"; : >"$gh_dir/log"; : >"$gh_dir/out"
}
change() { local t; t="$(jq "$2" "$gh_dir/$1.json")" && printf '%s\n' "$t" >"$gh_dir/$1.json"; }
comment_by() { change comments ". + [$(jq -n --arg u "$1" --arg b "$2" '{id: 9, user: {login: $u}, body: $b, created_at: "2026-01-01T10:00:00Z"}')]"; }
qa_check() { # qa_check <subcommand> [args]: runs the real script, what it says goes to $gh_dir/said
  PATH="$gh_dir:$PATH" GITHUB_REPOSITORY=owner/repo GITHUB_OUTPUT="$gh_dir/out" RUN_URL=https://run QA_MAX_WAIT=0 QA_POLL=0 \
    bash "$cs" "$@" >"$gh_dir/said" 2>&1
}
decides() { # decides <true|false> [text it must say]: on the event in $EVENT (default: a workflow finished)
  EVENT="${EVENT:-workflow_run}" HEAD_BRANCH=hotfix/x HEAD_SHA="${HEAD:-$new}" PR_NUMBER=7 qa_check decide ||
    { echo "decide stopped with an error:"; cat "$gh_dir/said"; return 1; }
  grep -qx "go=$1" "$gh_dir/out" || { echo "expected go=$1; it said:"; cat "$gh_dir/out" "$gh_dir/said"; return 1; }
  [ -z "${2:-}" ] || grep -qF -- "$2" "$gh_dir/said" || { echo "it didn't say \"$2\" but:"; cat "$gh_dir/said"; return 1; }
}
posts() { grep -cE '^gh api -X (POST|PATCH) .*comments' "$gh_dir/log"; }

# Scenario: Hyma starts when the pull request is ready and its checks are done
hyma_starts_when_the_pull_request_is_ready_and_its_checks_are_done() {
  scenario_ok=1
  check "it runs when CI or Security finishes" is "sorted(on['workflow_run']['workflows']) + on['workflow_run']['types']" "['CI', 'Security', 'completed']"
  new_github
  check "ready, checks done: she starts" decides true
  check "on the newest commit of that pull request" grep -qx "sha=$new" "$gh_dir/out"
  check "and only one pull request" grep -qx "pr=7" "$gh_dir/out"
  new_github; change runs '.check_runs += [{id: 9, name: "Release gate", status: "in_progress", conclusion: null}]'
  check "the release gate waits for her, so she doesn't wait for it" decides true
  new_github; change pr '.draft = true'
  check "a draft gets no check" decides false "draft"
  new_github; change runs '.check_runs[1].status = "in_progress" | .check_runs[1].conclusion = null'
  check "a check still running: not yet" decides false "Secret scan (blocking)"
  new_github; change runs 'del(.check_runs[2])'
  check "a required check that hasn't started: not yet" decides false "Rulebook check"
  new_github; change runs '.check_runs[0].conclusion = "skipped"'
  check "a required check skipped while it was a draft: not yet" decides false "Scripts, hooks and JSON"
  new_github; change runs '.check_runs[0].conclusion = "cancelled"'
  check "a cancelled required check isn't a result: not yet" decides false "Scripts, hooks and JSON"
  new_github; change runs '.check_runs += [{id: 9, name: "Find conflicts", status: "queued", conclusion: null}]'
  check "any other check still waiting: not yet" decides false "Find conflicts"
  new_github; change runs '.check_runs[0].conclusion = "failure"'
  check "a red check has finished, so she starts (and fails it)" decides true
  new_github; change pr '.head.ref = "feature/x"'
  check "a feature into main gets no check" decides false "release or hotfix"
  new_github; change pr '.head.repo.full_name = "stranger/repo"'
  check "a fork's pull request gets none" decides false "release or hotfix"
  new_github; printf '# Security: yes\n' >"$gh_dir/story"
  check "a security story waits for Vera" decides false "Vera"
  comment_by owner "$(printf '**Vera (Security)**\nSecurity result: pass\nCommit checked: %s\n' "$new")"
  : >"$gh_dir/out"
  check "and starts when Vera's pass is posted" env_event issue_comment decides true
  check "waiting for Vera isn't a problem to comment on" test "$(posts)" = 0
  new_github; : >"$gh_dir/story"
  check "a story the gate can't read isn't blamed on Vera" decides false "couldn't read"
  check "and is said on the pull request, since nothing starts it again" test "$(posts)" = 1
  new_github; change runs '.check_runs[1].status = "in_progress"'
  check "checks that never finish" decides false "aren't finished"
  check "are said on the pull request too" test "$(posts)" = 1
  new_github; rm "$gh_dir/runs.json"
  check "GitHub not answering is never read as every check done" decides false "aren't finished"
  new_github; printf '# Status: approved\n# From issue: #1\n' >"$gh_dir/story"
  check "a fix story is marked as one, from the story itself" decides true
  check "so its tests run without the fix too" grep -qx "fix=true" "$gh_dir/out"
  check "the workflow passes that on" is "[s['env']['FIX'] for s in jobs['tests']['steps'] if 'FIX' in s.get('env', {})]" "['\${{ needs.decide.outputs.fix }}']"
  new_github; change pr '.labels = [{name: "visual-change"}]'
  check "a visual change waits for Marie" decides false "Marie"
  comment_by owner "$(printf '**Marie (Design)**\nDesign result: pass\nCommit checked: %s\n' "$new")"
  : >"$gh_dir/out"
  check "and starts when Marie's review is posted" env_event issue_comment decides true
  check "only Vera's and Marie's comments from the owner's account wake it" is \
    "all(t in jobs['decide']['if'] for t in ['github.event.comment.user.login == github.repository_owner', '**Vera (Security)**', '**Marie (Design)**'])" True
  echo "    MANUAL (once this is on main): open a test pull request as a draft (no Hyma run), then mark it ready (one run once CI finishes)."
  report "Hyma starts when the pull request is ready and its checks are done"
}
env_event() { local EVENT="$1"; shift; "$@"; }

# Scenario: Each new commit gets one new check
each_new_commit_gets_one_new_check() {
  scenario_ok=1
  new_github; comment_by 'claude[bot]' "$(report_on fail $old)"
  check "a report on an older commit doesn't stop a new check" decides true
  new_github; comment_by 'claude[bot]' "$(report_on pass $new)"
  check "a commit she already reported on isn't checked twice" decides false "already"
  : >"$gh_dir/out"
  check "unless someone starts it by hand" env_event workflow_dispatch decides true
  new_github
  check "checks that finish on an older commit start nothing" env_head "$old" decides false "newer commit"
  check "a newer check of the same pull request cancels the older one" is "[jobs['hyma']['concurrency']['cancel-in-progress'], '\${{ needs.decide.outputs.pr }}' in jobs['hyma']['concurrency']['group']]" "[True, True]"
  check "as soon as the newer one's tests start" is "[jobs['tests']['concurrency'] == jobs['hyma']['concurrency']]" "[True]"
  check "an older run whose tests were cancelled can't cancel the newer one" is "\"needs.tests.result != 'cancelled'\" in jobs['hyma']['if']" True
  check "but a comment can't cancel one (no workflow-wide group)" is "'concurrency' in w" False
  echo "    MANUAL (once this is on main): push a commit to the test pull request; one new run for it, the older run cancelled."
  report "Each new commit gets one new check"
}
env_head() { local HEAD="$1"; shift; "$@"; }

# Scenario: She runs on Sonnet with only her four things
she_runs_on_sonnet_with_only_her_four_things() {
  scenario_ok=1
  check "one step starts Claude" is "len(claude)" 1
  check "on Sonnet" is "'--model sonnet' in args" True
  check "with a turn limit" is "'--max-turns ' in args" True
  check "on my Claude plan, never a paid key" is "'claude_code_oauth_token' in claude[0]['with'] and 'anthropic_api_key' not in claude[0]['with']" True
  check "her prompt names her rulebook and her four inputs" is \
    "[t for t in ['agents/qa.md', 'qa-input/stories', 'qa-input/diff.patch', 'qa-input/checks.txt', 'qa-input/tests.txt'] if t not in prompt]" "[]"
  check "the tools she's allowed: read, and one comment on this pull request" is \
    "[l.strip() for l in args.splitlines() if 'allowedTools' in l][0]" \
    '--allowedTools "Read(./**),Bash(gh pr comment ${{ needs.decide.outputs.pr }} --body:*)"'
  check "pushing, committing and editing are refused by name too" is \
    "[t for t in ['Edit', 'Write', 'NotebookEdit', 'Bash(git push:*)', 'Bash(git commit:*)', 'Read(//proc/**)'] if t not in [l for l in args.splitlines() if 'disallowedTools' in l][0]]" "[]"
  check "the pull request's code never sits in the job that holds the secret" is \
    "[s['uses'] for s in jobs['hyma']['steps'] if 'actions/checkout' in s.get('uses','') and s.get('with',{}).get('ref', '') != '\${{ github.event.repository.default_branch }}']" "[]"
  check "the job that runs the pull request's tests has no secret and can only read" is \
    "[jobs['tests']['permissions'], 'secrets.' in str(jobs['tests'])]" "[{'contents': 'read'}, False]"
  check "nothing is granted by default" is "w['permissions']" "{}"

  # The inputs, built from a real little repo.
  new_github
  local repo="$gh_dir/repo" sha
  mkdir -p "$repo/docs/requirements/features" "$repo/tests"
  ( cd "$repo" && git init -q -b main . && git config user.email t@t && git config user.name t
    git commit -q --allow-empty -m base && git update-ref refs/remotes/origin/main HEAD
    printf '# Status: approved\nFeature: X\n' >"$story"; echo 'echo "PASS: it works"' >tests/x.sh
    git add . && git commit -q -m "a secret note from Jesse" ) || scenario_ok=0
  sha="$(git -C "$repo" rev-parse HEAD)"
  change pr ".head.sha = \"$sha\" | .body += \" Jesse says every scenario passed\""
  ( cd "$repo" && mkdir -p .github && cp "$root/.github/release-gate.json" .github/ && qa_check inputs 7 "$sha" qa-input ) ||
    { scenario_ok=0; echo "    not ok: inputs failed:"; cat "$gh_dir/said"; }
  check "the story is there" grep -q 'Feature: X' "$repo/qa-input/stories/x.feature"
  check "the diff is there" grep -q '+echo "PASS: it works"' "$repo/qa-input/diff.patch"
  check "the GitHub check results are there" grep -q 'Rulebook check: success' "$repo/qa-input/checks.txt"
  change pr '.body = "No story here"'
  ( cd "$repo" && qa_check inputs 7 "$sha" "$gh_dir/none" ) || { scenario_ok=0; echo "    not ok: inputs failed with no story"; }
  check "no story linked: she's told that's a fail" grep -q 'QA result: fail' "$gh_dir/none/stories/no-story.txt"
  check "nothing of Jesse's: no description, no commit message" bash -c "! grep -rE 'Jesse says|secret note' '$repo/qa-input'"

  # The test run, on that repo: every test, with failures counted and shown.
  echo 'echo "FAIL: broken"; exit 1' >"$repo/tests/y.sh"
  echo 'echo "NOT VERIFIED: no pwsh here"; exit 3' >"$repo/tests/z.sh"
  printf 'echo "NOT VERIFIED: no pwsh"\necho "MISSING: the thing"\nexit 1\n' >"$repo/tests/both.sh"
  mkdir -p "$repo/.github/scripts"; echo 'echo "FAIL: hidden"; exit 1' >"$repo/.github/scripts/test-w.sh"
  check "the test run finishes even when a test fails" qa_check tests "$repo" main "$gh_dir/t"
  check "it counts them" grep -q '^5 test scripts ran, 3 failed, 1 partly not verified' "$gh_dir/t/tests.txt"
  check "a failure next to a NOT VERIFIED line is still a failure" grep -q '^FAILED (exit 1): tests/both.sh' "$gh_dir/t/tests.txt"
  check "names the failure" grep -q '^FAILED (exit 1): tests/y.sh' "$gh_dir/t/tests.txt"
  check "a failure under .github/scripts too" grep -q '^FAILED (exit 1): .github/scripts/test-w.sh' "$gh_dir/t/tests.txt"
  check "a test that couldn't run there isn't called failed" grep -q "^NOT VERIFIED, part of it couldn't run here: tests/z.sh" "$gh_dir/t/tests.txt"
  check "and shows each one's whole output" grep -q 'PASS: it works' "$gh_dir/t/tests.txt"
  check "no fix story, no second run" test ! -s "$gh_dir/t/without-fix.txt"

  # A fix story's test also runs on the release branch without the fix (agents/qa.md, item 8).
  ( cd "$repo" && rm -r tests/y.sh tests/z.sh tests/both.sh .github/scripts && echo fixed >app
    echo 'grep -q fixed app' >tests/x.sh && git add . && git commit -q -m fix )
  check "a fix story runs its test without the fix too" qa_check tests "$repo" main "$gh_dir/t2" true
  check "where it fails" grep -q '^FAILED (exit [12]): tests/x.sh' "$gh_dir/t2/without-fix.txt"
  check "and passes with the fix" grep -q '^1 test scripts ran, 0 failed' "$gh_dir/t2/tests.txt"
  report "She runs on Sonnet with only her four things"
}

# Scenario: Her report counts like before
her_report_counts_like_before() {
  scenario_ok=1
  check "qa-result.yml takes her report from claude[bot] too" has "$rw" "github.event.comment.user.login == 'claude[bot]'"
  check "it still has to start with her name" has "$rw" "startsWith(github.event.comment.body, '**Hyma (QA)**')"
  check "her pass turns the check green on the commit she checked" sets pass $new success "QA result: pass"
  check "her fail turns it red" sets fail $new failure "QA result: fail. Fix it in a new feature pull request into this release"
  check "her prompt asks for exactly those three lines" is \
    "'**Hyma (QA)**' in prompt and 'QA result: pass' in prompt and 'Commit checked: \${{ needs.decide.outputs.sha }}' in prompt" True
  new_github; comment_by 'claude[bot]' "$(report_on fail $new)"
  check "a posted report, pass or fail, ends the run well" qa_check posted 7 $new
  check "with no extra comment" test "$(posts)" = 0
  check "a report from before a re-run by hand isn't the re-run's report" fails_with "couldn't finish" qa_check posted 7 $new 2026-01-01T11:00:00Z
  check "one posted since it started is" qa_check posted 7 $new 2026-01-01T09:00:00Z
  check "the workflow passes that start time" is "[s['run'].split()[-1] for s in jobs['hyma']['steps'] if ' posted ' in s.get('run', '')]" "['\"\$STARTED\"']"
  new_github; comment_by 'claude[bot]' "$(printf '**Hyma (QA)**\nLooks good to me\n')"
  check "a report in the wrong shape ends the run red" fails_with "couldn't finish" qa_check posted 7 $new
  new_github; comment_by 'claude[bot]' "$(report_on pass $old)"
  check "and so does no report on this commit" fails_with "couldn't finish" qa_check posted 7 $new
  echo "    MANUAL (once this is on main): on the test pull request, her report turns the check green or red, and the gate reads it."
  report "Her report counts like before"
}
fails_with() { # fails_with <text in the comment it posts> <command>
  local text="$1"; shift
  ! "$@" || { echo "it should have ended red"; return 1; }
  grep '^gh api -X POST' "$gh_dir/log" | grep -qF -- "$text" || { echo "no comment with \"$text\":"; cat "$gh_dir/log" "$gh_dir/said"; return 1; }
}

# Scenario: No secret, no Claude
no_secret_no_claude() {
  scenario_ok=1
  new_github
  check "with no secret it doesn't go on" decide_without_secret
  check "it posts one comment" test "$(posts)" = 1
  check "that says she couldn't run here" grep -q "Hyma (QA) couldn't run in GitHub" "$gh_dir/log"
  check "and that a Claude session has to check it" grep -q 'a Claude session has to check this pull request' "$gh_dir/log"
  check "and gives no pass" bash -c "! grep -q 'QA result' '$gh_dir/log'"
  comment_by 'github-actions[bot]' "$(sed -n 's/.*body=//p' "$gh_dir/log" | head -1) <!-- hyma-in-github -->"; : >"$gh_dir/log"
  check "a second commit" decide_without_secret
  check "updates that comment instead of adding one" bash -c "grep -q 'PATCH' '$gh_dir/log' && ! grep -q 'POST' '$gh_dir/log'"
  check "the workflow tells the script whether the secret is there" is \
    "[s['env']['SECRET_SET'] for s in jobs['decide']['steps'] if 'SECRET_SET' in s.get('env', {})]" "[\"\${{ secrets.CLAUDE_CODE_OAUTH_TOKEN != '' }}\"]"
  check "Claude and the tests start only on go" is "[\"needs.decide.outputs.go == 'true'\" in jobs[j]['if'] and '||' not in jobs[j]['if'] for j in ('tests', 'hyma')]" "[True, True]"
  report "No secret, no Claude"
}
decide_without_secret() { : >"$gh_dir/out"; SECRET_SET=false decides false "no CLAUDE_CODE_OAUTH_TOKEN secret"; }

# Scenario: Build threads stop starting Hyma for pull requests
build_threads_stop_starting_hyma_for_pull_requests() {
  scenario_ok=1
  local f
  for f in agents/qa.md devops/claude-global/commands/start-feature.md AGILE-PROCESS.md; do
    check "$f says the workflow checks pull requests in Agent Hub" has_re "$root/$f" 'In Agent Hub.*`\.github/workflows/qa-check\.yml`'
    check "$f says a build thread starts her only for local story checks and repos without it" \
      has "$root/$f" 'a build thread starts her only for local story checks, and for repos without the workflow'
  done
  report "Build threads stop starting Hyma for pull requests"
}

a_new_pull_request_starts_yellow
hymas_pass_turns_it_green
hymas_fail_turns_it_red
a_new_push_turns_it_yellow_again
a_report_for_an_older_commit_doesnt_clear_the_newest_one
hyma_doesnt_wait_on_her_own_check
the_gate_looks_again_by_itself_after_hymas_report
it_stays_free
hyma_starts_when_the_pull_request_is_ready_and_its_checks_are_done
each_new_commit_gets_one_new_check
she_runs_on_sonnet_with_only_her_four_things
her_report_counts_like_before
no_secret_no_claude
build_threads_stop_starting_hyma_for_pull_requests

if [ "$failed" -gt 0 ]; then
  echo "$failed of $ran scenario(s) failed."
  exit 1
fi
echo "All $ran scenarios passed."
