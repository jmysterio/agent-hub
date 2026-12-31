#!/usr/bin/env bash
# Tests for release-gate.sh. Runs with a fake gh that answers from fixture files
# and logs every write, so nothing reaches GitHub. Usage: bash test-release-gate.sh
# It takes minutes, so Agent Hub's CI runs it on every release, and on a feature only when one of these changes:
# Slow, runs for: devops/template/.github/scripts/release-gate.sh devops/template/.github/workflows/release-gate.yml .github/workflows/release-gate.yml .github/workflows/qa-result.yml .github/release-gate.json devops/template/.github/release-gate.json scripts/lessons-board.py
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
gate="$here/release-gate.sh"
work="$(mktemp -d)"
trap '[ -n "${KEEP:-}" ] || rm -rf -- "$work"' EXIT
failures=0

mkdir -p "$work/bin"
cat >"$work/bin/gh" <<'FAKE'
#!/usr/bin/env bash
# Fake gh: GETs read $FIXTURES/<path with / ? & = as _>.json; writes go to $GH_LOG.
[ "${1:-}" = api ] || { echo "fake gh: only 'api' is supported" >&2; exit 2; }
shift
method=GET; path=""; fields=()
while [ $# -gt 0 ]; do
  case "$1" in
    -X) method="$2"; shift 2 ;;
    -f|-F) fields+=("$2"); shift 2 ;;
    *) path="$1"; shift ;;
  esac
done
if [ "$method" = GET ]; then
  # <key>.1.json, <key>.2.json ... answer successive calls; <key>.json answers the rest.
  key="$(printf '%s' "$path" | sed 's#[/?&=]#_#g')"
  n=$(( $(cat "$FIXTURES/.calls_$key" 2>/dev/null || echo 0) + 1 ))
  echo "$n" >"$FIXTURES/.calls_$key"
  file="$FIXTURES/$key.$n.json"
  [ -f "$file" ] || file="$FIXTURES/$key.json"
  if [ -f "$file" ]; then cat "$file"; else echo "fake gh: no fixture for $path" >&2; exit 1; fi
else
  printf '%s %s\n' "$method" "$path" >>"$GH_LOG"
  for f in "${fields[@]}"; do printf '%s\n' "$f" >>"$GH_LOG"; done
  echo '{}'
fi
FAKE
chmod +x "$work/bin/gh"

# new_case <name>: fresh fixtures, log and settings for one test.
new_case() {
  case_name="$1"
  export FIXTURES="$work/$1/fixtures" GH_LOG="$work/$1/gh.log" GATE_CONFIG="$work/$1/release-gate.json"
  mkdir -p "$FIXTURES"; : >"$GH_LOG"
  echo '{"first_look_minutes": 5, "max_wait_minutes": 0, "poll_seconds": 0, "required_checks": ["test", "Secret scan (blocking)"], "visual_paths": ["src/app/*", "*.css"], "sensitive_paths": ["*migrations/*", ".github/*", "DEVOPS.md"], "dry_run": true}' >"$GATE_CONFIG"
  comments_fixture '{"id": 1, "user": {"login": "me"}, "body": "Ponytail review: found 1, fixed 1, declined 0. Reviewed abc123."}' \
    '{"id": 2, "user": {"login": "me"}, "body": "**Hyma (QA)**\nQA result: pass\nCommit checked: abc123"}'
  pr_body='## What changed\n<!-- Simple bullets. -->\n- Adds x to the home screen.\n-\n\n## Features\n- [x](docs/requirements/features/x.feature): all scenarios tested\n\n## Tests that actually ran\n- npm test: 12 passed\n\n## Risks\n- none'
  runs_fixture "" "test:completed:success" "Secret scan (blocking):completed:success"
  files_fixture README.md
  echo '{"behind_by": 0}' >"$FIXTURES/repos_me_app_compare_release_2026-01-01...abc123.json"
  echo '[]' >"$FIXTURES/repos_me_app_dependabot_alerts_state_open_per_page_100.json"
  echo '[]' >"$FIXTURES/repos_me_app_pulls_state_open_base_main_head_me:release_2026-01-01.json"
  spec_fixture main "# Status: draft"
  spec_fixture abc123 "# Status: approved 2026-01-01"
  # The open release branch, nothing merged into main yet, no label history, no other open PRs, no open bug issues.
  refs_fixture release/2026-01-01
  branch_fixture abc123
  echo '[]' >"$FIXTURES/repos_me_app_pulls_state_open_per_page_100.json"
  echo '[]' >"$FIXTURES/repos_me_app_pulls_state_closed_base_main_head_me:release_2026-01-01_per_page_100.json"
  echo '[]' >"$FIXTURES/repos_me_app_issues_7_events_per_page_100.json"
  echo '{"check_suites": [{"created_at": "2026-01-01T10:00:00Z"}, {"created_at": "2026-01-01T10:00:05Z"}]}' >"$FIXTURES/repos_me_app_commits_abc123_check-suites_per_page_100.json"
  echo '[{"number": 7}]' >"$FIXTURES/repos_me_app_pulls_state_open_base_release_2026-01-01_per_page_100.json"
  echo '[]' >"$FIXTURES/repos_me_app_issues_state_open_labels_bug_per_page_100.json"
}

# refs_fixture <branch>...: the release/* branches in the repo.
refs_fixture() {
  local b list=""
  for b in "$@"; do list+="${list:+,}{\"ref\": \"refs/heads/$b\"}"; done
  echo "[$list]" >"$FIXTURES/repos_me_app_git_matching-refs_heads_release_.json"
}

# branch_fixture <commit>: feature/x is on that commit, next to a branch whose name only starts the same.
branch_fixture() {
  echo "[{\"ref\": \"refs/heads/feature/x\", \"object\": {\"sha\": \"$1\"}}, {\"ref\": \"refs/heads/feature/x-2\", \"object\": {\"sha\": \"abc123\"}}]" \
    >"$FIXTURES/repos_me_app_git_matching-refs_heads_feature_x.json"
}

# spec_fixture <ref> <first line> [more header lines]: docs/requirements/features/x.feature at that ref.
spec_fixture() {
  local ref="$1"; shift
  echo "{\"content\": \"$(printf '%s\n' "$@" "Feature: x" | base64 -w0)\"}" \
    >"$FIXTURES/repos_me_app_contents_docs_requirements_features_x.feature_ref_$ref.json"
}

# files_fixture <path>...: the files the PR changes.
files_fixture() {
  local f list=""
  for f in "$@"; do list+="${list:+,}{\"filename\": \"$f\"}"; done
  echo "[$list]" >"$FIXTURES/repos_me_app_pulls_7_files_per_page_100.json"
}

# comments_fixture <comment JSON>...: the PR's comments.
comments_fixture() {
  local IFS=,
  echo "[$*]" >"$FIXTURES/repos_me_app_issues_7_comments_per_page_100.json"
}

# pr_fixture <head ref> <base ref> [state]  (body: $pr_body, JSON-escaped; labels: $labels, a JSON list)
pr_fixture() {
  cat >"$FIXTURES/repos_me_app_pulls_7.json" <<JSON
{"number": 7, "title": "Add x", "html_url": "https://github.com/me/app/pull/7", "state": "${3:-open}", "user": {"login": "${author:-me}"}, "created_at": "2026-01-01T00:00:00Z", "body": "$pr_body", "mergeable": ${mergeable:-true}, "labels": ${labels:-[]},
 "head": {"ref": "$1", "sha": "abc123", "repo": {"full_name": "me/app"}},
 "base": {"ref": "$2"}}
JSON
}

# run_gate [extra bash to run first, like test-only checks]
run_gate() {
  PATH="$work/bin:$PATH" GITHUB_REPOSITORY=me/app GATE_EVENT=workflow_dispatch \
    bash -c "source '$gate'; ${1:-:}; main 7" >"$work/$case_name/out.txt" 2>&1 ||
    echo "gate exited with an error: $(tail -1 "$work/$case_name/out.txt")" >>"$GH_LOG"
}

# runs_fixture <file suffix> <name:status:conclusion>... : check runs on commit abc123.
runs_fixture() {
  local suffix="$1" item name status conclusion list="" id=0; shift
  for item in "$@"; do
    IFS=: read -r name status conclusion <<<"$item"; id=$((id + 1))
    if [ -n "$conclusion" ]; then conclusion="\"$conclusion\""; else conclusion=null; fi
    list+="${list:+,}{\"id\": $id, \"name\": \"$name\", \"status\": \"$status\", \"conclusion\": $conclusion}"
  done
  echo "{\"check_runs\": [$list]}" >"$FIXTURES/repos_me_app_commits_abc123_check-runs_per_page_100$suffix.json"
}

pass() { printf 'ok   %s\n' "$1"; }
fail() { printf 'FAIL %s: %s\n' "$1" "$2"; failures=$((failures + 1)); }

# --- Scenario: Only feature PRs into a release branch are ever looked at
# (A feature PR into main is looked at too, and fails the base check: see "Wrong base branch".)
t="Only feature PRs into a release branch are ever looked at"
ok=1
for refs in "hotfix/x release/2026-01-01" "hotfix/x main" "feature/x release/2026-01-01 closed"; do
  new_case only-feature
  # shellcheck disable=SC2086
  pr_fixture $refs
  run_gate
  if [ -s "$GH_LOG" ]; then ok=0; break; fi
done
if (( ok )); then pass "$t"; else fail "$t" "the gate wrote to GitHub for '$refs'"; fi

# --- Scenario: One comment when a check stops the merge
t="One comment when a check stops the merge"
new_case one-comment
pr_fixture feature/x release/2026-01-01
stop='check_ci() { problems+=("CI: the test job failed. Fix it and push."); }'
run_gate "$stop"
if [ "$(grep -c '^POST repos/me/app/issues/7/comments$' "$GH_LOG")" = 1 ] &&
  grep -q '^body=Release gate: not merged' "$GH_LOG" && grep -q '^- CI: the test job failed' "$GH_LOG" &&
  ! grep -q 'merges$' "$GH_LOG"; then
  # A second run edits the gate's earlier comment instead of adding another.
  comments_fixture '{"id": 55, "user": {"login": "github-actions[bot]"}, "body": "Release gate: not merged.\n\n<!-- release-gate -->"}' \
    '{"id": 1, "user": {"login": "me"}, "body": "Ponytail review: reviewed abc123."}' 
  : >"$GH_LOG"
  run_gate "$stop"
  if grep -q '^PATCH repos/me/app/issues/comments/55$' "$GH_LOG" && ! grep -q '^POST repos/me/app/issues' "$GH_LOG"; then
    pass "$t"
  else fail "$t" "second run didn't edit the first comment: $(tr '\n' ' ' <"$GH_LOG")"; fi
else fail "$t" "expected one 'Release gate: not merged' comment: $(tr '\n' ' ' <"$GH_LOG")"; fi

# --- Scenario: Reports only until every check is built
t="Reports only until every check is built"
new_case report-only
pr_fixture feature/x release/2026-01-01
echo '{"first_look_minutes": 5, "max_wait_minutes": 0, "poll_seconds": 0, "required_checks": ["test"], "dry_run": false}' >"$GATE_CONFIG"
run_gate "unset -f check_current"
if grep -q '^body=Release gate: would merge.*(11 of 12 so far)' "$GH_LOG" && ! grep -q '/merge$' "$GH_LOG"; then pass "$t"
else fail "$t" "$(tr '\n' ' ' <"$GH_LOG")"; fi

# --- Scenario: Gate looks once, 5 minutes after a feature PR opens (the timing part)
t="Gate looks once, 5 minutes after a feature PR opens"
# shellcheck source=/dev/null
source "$gate"
opened=2026-01-01T00:00:00Z
start="$(date -u -d "$opened" +%s)"
if [ "$(seconds_until_first_look "$opened" "$((start + 120))" 5)" = 180 ] &&
  [ "$(seconds_until_first_look "$opened" "$((start + 600))" 5)" = 0 ]; then pass "$t"
else fail "$t" "wrong wait time"; fi

# --- A PR number that isn't a number is refused
t="A PR number that isn't a number is refused"
if ! PATH="$work/bin:$PATH" GITHUB_REPOSITORY=me/app bash "$gate" "7/merge" 2>/dev/null; then pass "$t"
else fail "$t" "accepted '7/merge'"; fi

# --- Story: CI runs on feature PRs before the merge
t="Every required check green on the latest commit"
new_case all-green
pr_fixture feature/x release/2026-01-01
runs_fixture "" "test:completed:success" "Secret scan (blocking):completed:success" "lint:completed:failure"
run_gate
if grep -q '^body=Release gate: would merge' "$GH_LOG"; then pass "$t"
else fail "$t" "$(tr '\n' ' ' <"$GH_LOG")"; fi

t="A required check failed"
new_case one-failed
pr_fixture feature/x release/2026-01-01
runs_fixture "" "test:completed:failure" "Secret scan (blocking):completed:success"
run_gate
if grep -q '^body=Release gate: not merged' "$GH_LOG" && grep -q '^- CI: `test` ended as failure on this commit. Fix it and push.' "$GH_LOG"; then pass "$t"
else fail "$t" "$(tr '\n' ' ' <"$GH_LOG")"; fi

t="Checks still running"
new_case still-running
pr_fixture feature/x release/2026-01-01
echo '{"first_look_minutes": 5, "max_wait_minutes": 1, "poll_seconds": 0, "required_checks": ["test"], "dry_run": true}' >"$GATE_CONFIG"
runs_fixture ".1" "test:in_progress:"
runs_fixture ".2" "test:queued:"
runs_fixture "" "test:completed:success"
run_gate
if grep -q '^body=Release gate: would merge' "$GH_LOG" && [ "$(cat "$FIXTURES/.calls_repos_me_app_commits_abc123_check-runs_per_page_100")" = 3 ]; then
  new_case gave-up
  pr_fixture feature/x release/2026-01-01
  runs_fixture "" "test:in_progress:" "Secret scan (blocking):completed:success"
  run_gate
  if grep -q '^- CI: stopped waiting after 0 minutes. `test` was still running.' "$GH_LOG"; then pass "$t"
  else fail "$t" "didn't say it stopped waiting: $(tr '\n' ' ' <"$GH_LOG")"; fi
else fail "$t" "didn't wait and look again: $(tr '\n' ' ' <"$GH_LOG")"; fi

# --- Story: No CI, no auto-merge
t="PR shows zero checks"
new_case zero-checks
pr_fixture feature/x release/2026-01-01
runs_fixture "" "Release gate:in_progress:"
run_gate
if grep -q '^- No CI here, merge by hand: no checks ran on this commit.' "$GH_LOG" && grep -q '^body=Release gate: not merged' "$GH_LOG"; then pass "$t"
else fail "$t" "$(tr '\n' ' ' <"$GH_LOG")"; fi

t="Repo has no gate settings"
new_case no-settings
pr_fixture feature/x release/2026-01-01
rm -f "$GATE_CONFIG"
run_gate
if grep -q "^- No CI here, merge by hand: the required checks aren't listed in" "$GH_LOG" && grep -q '^body=Release gate: not merged' "$GH_LOG"; then pass "$t"
else fail "$t" "$(tr '\n' ' ' <"$GH_LOG")"; fi

# --- Story: Proof of reviews
t="Ponytail comment names the latest commit"
new_case ponytail-ok
pr_fixture feature/x release/2026-01-01
run_gate
if grep -q '^body=Release gate: would merge' "$GH_LOG"; then pass "$t"
else fail "$t" "$(tr '\n' ' ' <"$GH_LOG")"; fi

t="No Ponytail comment, or it names an older commit"
ok=1
for comment in '' \
  '{"id": 1, "user": {"login": "me"}, "body": "Ponytail review: reviewed 999fff0."}' \
  '{"id": 1, "user": {"login": "someone-else"}, "body": "Ponytail review: reviewed abc123."}' \
  '{"id": 1, "user": {"login": "me"}, "body": "Code review (not Ponytail). Reviewed abc123."}'; do
  new_case no-ponytail
  pr_fixture feature/x release/2026-01-01
  comments_fixture "$comment"
  run_gate
  grep -q '^- Reviews: no `Ponytail review:` or `Code review:` comment names commit abc123. Run `/ponytail-review`' "$GH_LOG" || { ok=0; break; }
done
if (( ok )); then pass "$t"; else fail "$t" "passed with: ${comment:-no comment}"; fi

t="A Code review comment after an agent's name line counts"
new_case code-review-ok
pr_fixture feature/x release/2026-01-01
comments_fixture '{"id": 1, "user": {"login": "me"}, "body": "**Jesse (developer)**\nCode review: found 0. Reviewed abc123."}' \
  '{"id": 2, "user": {"login": "me"}, "body": "**Hyma (QA)**\nQA result: pass\nCommit checked: abc123"}'
run_gate
if grep -q '^body=Release gate: would merge' "$GH_LOG"; then pass "$t"
else fail "$t" "$(tr '\n' ' ' <"$GH_LOG")"; fi

# --- Story: Hyma passes it first
t="Hyma's pass names the latest commit"
new_case qa-ok
pr_fixture feature/x release/2026-01-01
run_gate
if grep -q '^body=Release gate: would merge' "$GH_LOG" && ! grep -q '^- QA:' "$GH_LOG"; then pass "$t"
else fail "$t" "$(tr '\n' ' ' <"$GH_LOG")"; fi

t="Hyma's report from GitHub (claude[bot]) counts like one from the owner's account"
new_case qa-bot
pr_fixture feature/x release/2026-01-01
comments_fixture '{"id": 1, "user": {"login": "me"}, "body": "Ponytail review: reviewed abc123."}' \
  '{"id": 2, "user": {"login": "claude[bot]"}, "body": "**Hyma (QA)**\nQA result: pass\nCommit checked: abc123\n\n- all passed"}'
run_gate
if grep -q '^body=Release gate: would merge' "$GH_LOG" && ! grep -q '^- QA:' "$GH_LOG"; then pass "$t"
else fail "$t" "$(tr '\n' ' ' <"$GH_LOG")"; fi

t="No Hyma pass on the latest commit"
ok=1
for comment in '' \
  '{"id": 2, "user": {"login": "me"}, "body": "**Hyma (QA)**\nQA result: pass\nCommit checked: 999fff0"}' \
  '{"id": 2, "user": {"login": "someone-else"}, "body": "**Hyma (QA)**\nQA result: pass\nCommit checked: abc123"}'; do
  new_case no-qa
  pr_fixture feature/x release/2026-01-01
  review='{"id": 1, "user": {"login": "me"}, "body": "Ponytail review: reviewed abc123."}'
  if [ -n "$comment" ]; then comments_fixture "$review" "$comment"; else comments_fixture "$review"; fi
  run_gate
  grep -q '^- QA: no report from Hyma names commit abc123.' "$GH_LOG" || { ok=0; break; }
done
if (( ok )); then pass "$t"; else fail "$t" "passed with: ${comment:-no QA comment}"; fi

t="A claude[bot] comment that isn't Hyma's exact report is never her pass"
ok=1
for body in 'Looks fine.\nQA result: pass\nChecked abc123.' '**Hyma (QA)**\nSummary\nQA result: pass\nCommit checked: abc123' \
  '**Hyma (QA)**\nQA result: pass\nCommit checked: 999fff0\n\nabc123 is newer.' '**Hyma (QA)**\nQA result: fail\nCommit checked: abc123\n\nQA result: pass'; do
  new_case qa-bot-unclear
  pr_fixture feature/x release/2026-01-01
  comments_fixture '{"id": 1, "user": {"login": "me"}, "body": "Ponytail review: reviewed abc123."}' \
    "{\"id\": 2, \"user\": {\"login\": \"claude[bot]\"}, \"body\": \"$body\"}"
  run_gate
  grep -q '^- QA: ' "$GH_LOG" || { ok=0; break; }
done
if (( ok )); then pass "$t"; else fail "$t" "passed with: $body"; fi

t="Hyma's newest report on the latest commit is a fail"
new_case qa-fail
pr_fixture feature/x release/2026-01-01
comments_fixture '{"id": 1, "user": {"login": "me"}, "body": "Ponytail review: reviewed abc123."}' \
  '{"id": 2, "user": {"login": "me"}, "body": "**Hyma (QA)**\nQA result: pass\nCommit checked: abc123"}' \
  '{"id": 3, "user": {"login": "me"}, "body": "**Hyma (QA)**\nQA result: fail\nCommit checked: abc123\n\nScenario 2 failed."}'
run_gate
if grep -q "^- QA: Hyma's newest report on commit abc123 isn't a pass." "$GH_LOG" && grep -q '^body=Release gate: not merged' "$GH_LOG"; then pass "$t"
else fail "$t" "$(tr '\n' ' ' <"$GH_LOG")"; fi

# --- Story: No merge without Vera's pass (security-gate.feature)
# vera_comments [<comment JSON>...]: the usual review and Hyma pass, plus Vera's comments.
vera_comments() {
  comments_fixture '{"id": 1, "user": {"login": "me"}, "body": "Ponytail review: reviewed abc123."}' \
    '{"id": 2, "user": {"login": "me"}, "body": "**Hyma (QA)**\nQA result: pass\nCommit checked: abc123"}' "$@"
}
# vera_report <id> <login> <result line> <commit>: one report from Vera, as comment JSON.
vera_report() { printf '{"id": %s, "user": {"login": "%s"}, "body": "**Vera (Security)**\\n%s\\nCommit checked: %s\\n\\n- Attack 1: x"}' "$@"; }
# security_case <name> <# Security: line on main> <the same on the branch>: a new case with that story.
security_case() {
  new_case "$1"
  pr_fixture feature/x release/2026-01-01
  spec_fixture main "# Status: draft" "$2"
  spec_fixture abc123 "# Status: approved 2026-01-01" "$3"
}

t="Vera's pass names the latest commit"
security_case vera-ok "# Security: yes" "# Security: yes"
vera_comments "$(vera_report 3 me 'Security result: pass' abc123)"
run_gate
if grep -q '^body=Release gate: would merge' "$GH_LOG" && ! grep -q '^- Security review:' "$GH_LOG"; then pass "$t"
else fail "$t" "$(tr '\n' ' ' <"$GH_LOG")"; fi

t="No Vera pass on the latest commit"
ok=1
# Each way to write the tag, with no report at all.
for line in '# Security: yes' '# Security: Yes (sign-in)' '# Security: launch' '# Security:' '# security: yes'; do
  security_case no-vera "$line" "$line"
  run_gate
  if ! grep -q '^- Security review: no report from Vera names commit abc123.' "$GH_LOG" || ! grep -q '^body=Release gate: \(not merged\|waiting\)' "$GH_LOG"; then ok=0; break; fi
done
# Each comment that isn't her report on this commit: an older commit, another account, another agent
# quoting her, and a report on an older commit that only mentions this one.
if (( ok )); then
  line='# Security: yes'
  for comment in "$(vera_report 3 me 'Security result: pass' 999fff0)" "$(vera_report 3 someone-else 'Security result: pass' abc123)" \
    '{"id": 3, "user": {"login": "me"}, "body": "**Jesse (Developer)**\nVera said:\nSecurity result: pass\nCommit checked: abc123"}' \
    '{"id": 3, "user": {"login": "me"}, "body": "**Vera (Security)**\nSecurity result: pass\nCommit checked: 999fff0\n\nabc123 came in after this."}'; do
    security_case no-vera "$line" "$line"
    vera_comments "$comment"
    run_gate
    grep -q '^- Security review: no report from Vera names commit abc123.' "$GH_LOG" || { ok=0; break; }
  done
fi
if (( ok )); then pass "$t"; else fail "$t" "let through '$line' with: ${comment:-no Vera comment}"; fi

t="Vera's newest report on the latest commit isn't a pass"
ok=1
for line in 'Security result: fail' 'Security result: pass, with one open risk' 'Security result: passed most of it'; do
  security_case vera-fail "# Security: yes" "# Security: yes"
  vera_comments "$(vera_report 3 me 'Security result: pass' abc123)" "$(vera_report 4 me "$line" abc123)"
  run_gate
  if ! grep -q "^- Security review: Vera's newest report on commit abc123 isn't a pass. The work goes back to Jesse." "$GH_LOG" ||
    ! grep -q '^body=Release gate: \(not merged\|waiting\)' "$GH_LOG"; then ok=0; break; fi
done
if (( ok )); then pass "$t"; else fail "$t" "counted as a pass: $line"; fi

# Only the first line of each kind counts, so an old result quoted further down changes nothing.
t="A fail that quotes an old pass is still a fail"
ok=1
for body in 'Security result: fail\nCommit checked: abc123\n\nLast time I wrote:\nSecurity result: pass|isn'"'"'t a pass' \
  'Security result: pass\nCommit checked: 999fff0\n\nThe newest one, not looked at yet:\nCommit checked: abc123|no report from Vera'; do
  security_case vera-quote "# Security: yes" "# Security: yes"
  vera_comments "{\"id\": 3, \"user\": {\"login\": \"me\"}, \"body\": \"**Vera (Security)**\\n${body%|*}\"}"
  run_gate
  if ! grep -qF "${body#*|}" < <(grep '^- Security review: ' "$GH_LOG") || ! grep -q '^body=Release gate: \(not merged\|waiting\)' "$GH_LOG"; then ok=0; break; fi
done
if (( ok )); then pass "$t"; else fail "$t" "let through: $body"; fi

# A story pull request: the stories aren't on main yet, which the Spec line already says for each.
t="Stories not on main yet get one Security review line, not one each"
security_case story-only "# Security: no" "# Security: no"
rm -f "$FIXTURES/repos_me_app_contents_docs_requirements_features_x.feature_ref_main.json"
cp "$FIXTURES/repos_me_app_contents_docs_requirements_features_x.feature_ref_abc123.json" "$FIXTURES/repos_me_app_contents_docs_requirements_features_y.feature_ref_abc123.json"
pr_body='- Spec: docs/requirements/features/x.feature and docs/requirements/features/y.feature\n\n## Tests that actually ran\n- npm test: passed'
pr_fixture feature/x release/2026-01-01
run_gate
if [ "$(grep -c '^- Security review: ' "$GH_LOG")" = 1 ] && grep -q 'on `main`.*x.feature.*y.feature' < <(grep '^- Security review: ' "$GH_LOG") &&
  grep -q '^body=Release gate: \(not merged\|waiting\)' "$GH_LOG"; then pass "$t"
else fail "$t" "$(grep '^- S' "$GH_LOG" | tr '\n' ' ')"; fi

t="A story that isn't a security story skips Vera"
ok=1
for line in '# Security: no' '# Security: no (words only)' '# Security: No' '# Out of scope: x'; do
  security_case not-security "$line" "$line"
  run_gate
  grep -q '^body=Release gate: would merge' "$GH_LOG" || { ok=0; break; }
done
if (( ok )); then pass "$t"; else fail "$t" "'$line': $(tr '\n' ' ' <"$GH_LOG")"; fi

# Hyma's tries (2026-12-23): each of these said "would merge" with no report. Only a tidy no skips Vera.
t="A mistyped security tag asks for a review, never skips one"
ok=1
for line in '# Security : yes' '  # Security: yes' '# Security - yes' '**# Security:** yes' '# Security: no-wait, yes' '# Security: no, yes' '# **Security**: yes'; do
  security_case mistyped "$line" "$line"
  run_gate
  grep -q '^- Security review: no report from Vera names commit abc123.' "$GH_LOG" || { ok=0; break; }
done
if (( ok )); then pass "$t"; else fail "$t" "'$line' skipped her"; fi

t="The tag can't be switched off on the branch"
ok=1
for line in '# Security: no' '# Out of scope: x'; do
  security_case tag-off "# Security: yes" "$line"
  run_gate
  grep -q '^- Security review: no report from Vera names commit abc123.' "$GH_LOG" || { ok=0; break; }
done
if (( ok )); then pass "$t"; else fail "$t" "switched off with '$line'"; fi

t="The gate can't read the story"
security_case unreadable "# Security: no" "# Security: no"
rm -f "$FIXTURES/repos_me_app_contents_docs_requirements_features_x.feature_ref_abc123.json"
run_gate
if grep -q "^- Security review: the gate couldn't read \`docs/requirements/features/x.feature\` on commit abc123" "$GH_LOG" &&
  grep -q '^body=Release gate: not merged' "$GH_LOG"; then pass "$t"
else fail "$t" "$(tr '\n' ' ' <"$GH_LOG")"; fi

t="Tests section is blank or a placeholder"
ok=1
for body in '## Tests that actually ran\n<!-- Commands and results. Never list a test that didn'"'"'t run. -->\n-\n\n## Risks\n- x' \
  '## What changed\n- x' '## Tests that actually ran\n\n## Risks\n- tests are fine'; do
  new_case no-tests
  pr_body="$body"
  pr_fixture feature/x release/2026-01-01
  run_gate
  grep -q '^- Reviews: the "Tests that actually ran" section is empty.' "$GH_LOG" || { ok=0; break; }
done
if (( ok )); then pass "$t"; else fail "$t" "passed with body: $body"; fi

# --- Story: Screenshot checks on visual PRs (the gate's part)
t="Visual PR waits for my phone check"
ok=1
for f in src/app/page.tsx src/styles/site.css; do
  new_case visual
  pr_fixture feature/x release/2026-01-01
  files_fixture README.md "$f"
  run_gate
  grep -q "^- Visual PR: it changes \`$f\`, so it waits for your phone check." "$GH_LOG" || { ok=0; break; }
done
if (( ok )); then pass "$t"; else fail "$t" "no wait for $f: $(tr '\n' ' ' <"$GH_LOG")"; fi

t="Non-visual PR skips the screenshot wait"
new_case not-visual
pr_fixture feature/x release/2026-01-01
files_fixture README.md src/lib/db.ts
run_gate
if grep -q '^body=Release gate: would merge' "$GH_LOG"; then pass "$t"
else fail "$t" "$(tr '\n' ' ' <"$GH_LOG")"; fi

# --- Story: Current with the release branch
t="Branch is behind the release branch"
new_case behind
pr_fixture feature/x release/2026-01-01
echo '{"behind_by": 3}' >"$FIXTURES/repos_me_app_compare_release_2026-01-01...abc123.json"
run_gate
if grep -q '^- Behind the release branch by 3 commit(s). Merge `release/2026-01-01` into this branch and push.' "$GH_LOG"; then pass "$t"
else fail "$t" "$(tr '\n' ' ' <"$GH_LOG")"; fi

t="Merge conflict"
new_case conflict
mergeable=false pr_fixture feature/x release/2026-01-01
run_gate
if grep -q '^- Merge conflict with `release/2026-01-01`. Resolve the conflict and push.' "$GH_LOG"; then pass "$t"
else fail "$t" "$(tr '\n' ' ' <"$GH_LOG")"; fi

t="CI didn't run on the latest commit"
new_case ci-not-run
pr_fixture feature/x release/2026-01-01
runs_fixture "" "Secret scan (blocking):completed:success"
run_gate
if grep -q "^- CI hasn't run on the latest commit: no \`test\` check yet." "$GH_LOG"; then pass "$t"
else fail "$t" "$(tr '\n' ' ' <"$GH_LOG")"; fi

# --- Story: Sensitive changes always wait for me
t="PR touches a sensitive file"
ok=1
for f in db/migrations/001_add.sql .github/workflows/ci.yml DEVOPS.md; do
  new_case sensitive
  pr_fixture feature/x release/2026-01-01
  files_fixture src/lib/a.ts "$f"
  run_gate
  grep -q "^- Sensitive change: it changes \`$f\`, which is on the stop-and-ask list" "$GH_LOG" || { ok=0; break; }
done
if (( ok )); then pass "$t"; else fail "$t" "no wait for $f: $(tr '\n' ' ' <"$GH_LOG")"; fi

t="Spec is a draft or missing"
new_case no-spec
pr_body='## Tests that actually ran\n- npm test: passed'
pr_fixture feature/x release/2026-01-01
run_gate
if grep -q '^- Spec: the PR links no `.feature` file.' "$GH_LOG"; then
  new_case draft-spec
  pr_fixture feature/x release/2026-01-01
  spec_fixture abc123 "# Status: draft"
  run_gate
  if grep -q '^- Spec: `docs/requirements/features/x.feature` still says `# Status: draft`' "$GH_LOG"; then
    new_case spec-not-on-main
    pr_fixture feature/x release/2026-01-01
    rm "$FIXTURES/repos_me_app_contents_docs_requirements_features_x.feature_ref_main.json"
    run_gate
    if grep -q "^- Spec: \`docs/requirements/features/x.feature\` isn't on \`main\` yet" "$GH_LOG"; then pass "$t"
    else fail "$t" "a spec not on main passed: $(tr '\n' ' ' <"$GH_LOG")"; fi
  else fail "$t" "a draft spec passed: $(tr '\n' ' ' <"$GH_LOG")"; fi
else fail "$t" "no spec link passed: $(tr '\n' ' ' <"$GH_LOG")"; fi

t="Open security alert"
new_case alert
pr_fixture feature/x release/2026-01-01
echo '[{"security_advisory": {"severity": "critical"}}, {"security_advisory": {"severity": "high"}}, {"security_advisory": {"severity": "low"}}]' \
  >"$FIXTURES/repos_me_app_dependabot_alerts_state_open_per_page_100.json"
run_gate
if grep -q '^- Security: 2 open critical or high Dependabot alert(s) in this repo.' "$GH_LOG"; then pass "$t"
else fail "$t" "$(tr '\n' ' ' <"$GH_LOG")"; fi

t="Alerts can't be read"
new_case alerts-unreadable
pr_fixture feature/x release/2026-01-01
rm "$FIXTURES/repos_me_app_dependabot_alerts_state_open_per_page_100.json"
run_gate
if grep -q "^- Security: the gate couldn't read this repo's Dependabot alerts" "$GH_LOG" && ! grep -q 'would merge' "$GH_LOG"; then pass "$t"
else fail "$t" "$(tr '\n' ' ' <"$GH_LOG")"; fi

# --- Story: Merge commits only
t="Gate merges with a merge commit"
new_case merges
pr_fixture feature/x release/2026-01-01
echo '{"first_look_minutes": 5, "max_wait_minutes": 0, "poll_seconds": 0, "required_checks": ["test"], "dry_run": false}' >"$GATE_CONFIG"
run_gate
if grep -q '^merge_method=merge$' < <(grep -A2 '^PUT repos/me/app/pulls/7/merge$' "$GH_LOG") &&
  grep -q '^sha=abc123$' < <(grep -A2 '^PUT repos/me/app/pulls/7/merge$' "$GH_LOG") &&
  grep -q '^body=Release gate: merged with a merge commit' "$GH_LOG"; then pass "$t"
else fail "$t" "$(tr '\n' ' ' <"$GH_LOG")"; fi

t="Dry run never merges"
new_case dry-run
pr_fixture feature/x release/2026-01-01
run_gate
if ! grep -q '/merge$' "$GH_LOG" && grep -q '^body=Release gate: would merge' "$GH_LOG"; then pass "$t"
else fail "$t" "$(tr '\n' ' ' <"$GH_LOG")"; fi

# --- Story: Release notes after the merge
live='{"first_look_minutes": 5, "max_wait_minutes": 0, "poll_seconds": 0, "required_checks": ["test"], "dispatch_workflows": ["ci.yml", "security.yml"], "dry_run": false}'

t="First feature merged opens the release PR"
new_case open-release-pr
pr_fixture feature/x release/2026-01-01
echo "$live" >"$GATE_CONFIG"
run_gate
if grep -q '^POST repos/me/app/pulls$' "$GH_LOG" && grep -q '^head=release/2026-01-01$' "$GH_LOG" && grep -q '^base=main$' "$GH_LOG" &&
  grep -q '^### Add x (\[#7\](https://github.com/me/app/pull/7))$' "$GH_LOG" &&
  grep -q '^- Spec: \[x.feature\](https://github.com/me/app/blob/release/2026-01-01/docs/requirements/features/x.feature)$' "$GH_LOG" &&
  grep -q '^- Adds x to the home screen.$' "$GH_LOG"; then pass "$t"
else fail "$t" "$(tr '\n' ' ' <"$GH_LOG")"; fi

t="The release PR opens as a draft"
if grep -q '^draft=true$' < <(awk '/^POST repos\/me\/app\/pulls$/ { on = 1 } on' "$work/open-release-pr/gh.log"); then pass "$t"
else fail "$t" "$(tr '\n' ' ' <"$work/open-release-pr/gh.log")"; fi

t="Release notes read the new What changes for you section"
new_case notes-what-changes-for-you
pr_body='## What changes for you\n- Adds y to the home screen.\n\n## Stories\n- [x](docs/requirements/features/x.feature): commit abc123, look at the home screen, risk low\n\n## Tests that actually ran\n- npm test: 12 passed'
pr_fixture feature/x release/2026-01-01
echo "$live" >"$GATE_CONFIG"
run_gate
if grep -q '^- Adds y to the home screen.$' "$GH_LOG"; then pass "$t"
else fail "$t" "$(tr '\n' ' ' <"$GH_LOG")"; fi

t="Later feature merged updates the release PR"
new_case update-release-pr
pr_fixture feature/x release/2026-01-01
echo "$live" >"$GATE_CONFIG"
echo '[{"number": 9, "body": "Notes.\n\n## Features merged by the release gate\n<!-- release-gate:start -->\n### Add w ([#5](https://github.com/me/app/pull/5))\n- Adds w.\n<!-- release-gate:end -->\n\n## Risks\n- none"}]' \
  >"$FIXTURES/repos_me_app_pulls_state_open_base_main_head_me:release_2026-01-01.json"
run_gate
if grep -q '^PATCH repos/me/app/pulls/9$' "$GH_LOG" &&
  grep -q '### Add w (\[#5\].*- Adds w\.~### Add x (\[#7\].*- Adds x to the home screen\.~<!-- release-gate:end -->~~## Risks' \
    < <(awk '/^PATCH repos\/me\/app\/pulls\/9$/ { on = 1 } on' "$GH_LOG" | tr '\n' '~'); then pass "$t"
else fail "$t" "$(tr '\n' ' ' <"$GH_LOG")"; fi

t="Release branch CI runs on the merge"
if grep -q '^ref=release/2026-01-01$' < <(grep -A1 '^POST repos/me/app/actions/workflows/ci.yml/dispatches$' "$GH_LOG") &&
  grep -q '^ref=release/2026-01-01$' < <(grep -A1 '^POST repos/me/app/actions/workflows/security.yml/dispatches$' "$GH_LOG"); then pass "$t"
else fail "$t" "$(tr '\n' ' ' <"$GH_LOG")"; fi

# --- Story: Merge checks before a feature reaches the release branch (merge-checks.feature)
live_gate='{"first_look_minutes": 5, "max_wait_minutes": 0, "poll_seconds": 0, "required_checks": ["test", "Secret scan (blocking)", "Rulebook check"], "visual_paths": ["src/app/*", "*.css"], "sensitive_paths": [".github/*", "DEVOPS.md"], "dry_run": false}'
not_merged() { grep -q '^body=Release gate: \(not merged\|waiting\)' "$GH_LOG" && ! grep -q '/merge$' "$GH_LOG"; }
labels_posted() { grep -A3 '^POST repos/me/app/issues/7/labels$' "$GH_LOG" | grep '^labels\[\]=' | tr '\n' ' '; }

t="All checks green, Justin merges"
new_case all-checks-green
pr_fixture feature/x release/2026-01-01
comments_fixture '{"id": 1, "user": {"login": "me"}, "body": "**Jesse (developer)**\nPonytail review: found 0. Reviewed abc123."}' \
  '{"id": 2, "user": {"login": "me"}, "body": "**Hyma (QA)**\nQA result: pass\nCommit checked: abc123\n- Scenario 1: bash tests/x.sh PASS"}'
run_gate
if grep -q '^body=Release gate: would merge. Checked commit abc123.' "$GH_LOG" && ! grep -q '^labels\[\]=bug$' "$GH_LOG" && ! grep -q '/labels$' "$GH_LOG"; then
  new_case all-checks-green-live
  pr_fixture feature/x release/2026-01-01
  echo "$live_gate" >"$GATE_CONFIG"
  runs_fixture "" "test:completed:success" "Secret scan (blocking):completed:success" "Rulebook check:completed:success"
  run_gate
  if grep -q '^merge_method=merge$' < <(grep -A2 '^PUT repos/me/app/pulls/7/merge$' "$GH_LOG"); then pass "$t"
  else fail "$t" "dry_run off didn't merge with a merge commit: $(tr '\n' ' ' <"$GH_LOG")"; fi
else fail "$t" "$(tr '\n' ' ' <"$GH_LOG")"; fi

t="Visual or sensitive change waits for my approval"
new_case approval-label-on
labels='[{"name": "needs-approval"}, {"name": "visual-change"}]' pr_fixture feature/x release/2026-01-01
echo "$live_gate" >"$GATE_CONFIG"
runs_fixture "" "test:completed:success" "Secret scan (blocking):completed:success" "Rulebook check:completed:success"
files_fixture src/app/page.tsx
run_gate
if not_merged && grep -q '^- Needs approval: labeled `needs-approval` and `visual-change`, so it waits for you' "$GH_LOG"; then
  # I take the label off: the newest needs-approval event is mine, so the gate looks again and says it would merge.
  new_case approval-label-off
  labels='[{"name": "visual-change"}]' pr_fixture feature/x release/2026-01-01
  files_fixture src/app/page.tsx
  echo '[{"event": "labeled", "label": {"name": "needs-approval"}, "actor": {"login": "github-actions[bot]"}, "created_at": "2026-01-01T09:00:00Z"},
         {"event": "unlabeled", "label": {"name": "needs-approval"}, "actor": {"login": "me"}, "created_at": "2026-01-01T11:00:00Z"}]' >"$FIXTURES/repos_me_app_issues_7_events_per_page_100.json"
  run_gate
  if grep -q '^body=Release gate: would merge' "$GH_LOG" && ! grep -q '^labels\[\]=needs-approval$' "$GH_LOG"; then
    # Someone else taking it off isn't my approval: the gate puts it back and waits.
    new_case approval-label-off-by-other
    labels='[{"name": "visual-change"}]' pr_fixture feature/x release/2026-01-01
    files_fixture src/app/page.tsx
    echo '[{"event": "unlabeled", "label": {"name": "needs-approval"}, "actor": {"login": "someone-else"}, "created_at": "2026-01-01T11:00:00Z"}]' >"$FIXTURES/repos_me_app_issues_7_events_per_page_100.json"
    run_gate
    if grep -q '^body=Release gate: \(not merged\|waiting\)' "$GH_LOG" && grep -q '^labels\[\]=needs-approval$' "$GH_LOG"; then
      # A commit pushed after I took the label off isn't approved: the gate puts it back and waits.
      new_case approval-then-new-commit
      labels='[{"name": "visual-change"}]' pr_fixture feature/x release/2026-01-01
      files_fixture src/app/page.tsx
      echo '[{"event": "unlabeled", "label": {"name": "needs-approval"}, "actor": {"login": "me"}, "created_at": "2026-01-01T09:00:00Z"}]' >"$FIXTURES/repos_me_app_issues_7_events_per_page_100.json"
      run_gate
      if grep -q '^body=Release gate: \(not merged\|waiting\)' "$GH_LOG" && grep -q '^labels\[\]=needs-approval$' "$GH_LOG"; then pass "$t"
      else fail "$t" "my approval of an older commit counted for a newer one: $(tr '\n' ' ' <"$GH_LOG")"; fi
    else fail "$t" "a label taken off by someone else counted as my approval: $(tr '\n' ' ' <"$GH_LOG")"; fi
  else fail "$t" "didn't say would merge after I took the label off: $(tr '\n' ' ' <"$GH_LOG")"; fi
else fail "$t" "merged or didn't wait while labeled: $(tr '\n' ' ' <"$GH_LOG")"; fi

t="The labels go on the story and the pull request"
ok=1
for row in "needs-approval, visual-change" "needs-approval, sensitive-change" "needs-approval, visual-change, sensitive-change"; do
  new_case story-labels
  pr_fixture feature/x release/2026-01-01
  spec_fixture abc123 "# Status: approved 2026-01-01" "# Labels: $row"
  run_gate
  want="labels[]=${row//, / labels[]=} "
  if [ "$(labels_posted)" != "$want" ] || ! grep -q '^- Needs approval:' "$GH_LOG" || grep -q 'would merge' "$GH_LOG"; then ok=0; break; fi
done
if (( ok )); then pass "$t"; else fail "$t" "story labels '$row' gave '$(labels_posted)': $(tr '\n' ' ' <"$GH_LOG")"; fi

t="Labels added when the changes show it"
ok=1
for row in "src/app/page.tsx|needs-approval visual-change" "DEVOPS.md|needs-approval sensitive-change" \
  "src/styles/a.css .github/workflows/ci.yml|needs-approval visual-change sensitive-change"; do
  new_case labels-from-files
  pr_fixture feature/x release/2026-01-01
  # shellcheck disable=SC2086 # one or two file names
  files_fixture README.md ${row%%|*}
  run_gate
  want="labels[]=${row#*|}"; want="${want// / labels[]=} "
  if [ "$(labels_posted)" != "$want" ] || ! grep -q '^- Needs approval: labeled `needs-approval`' "$GH_LOG" || grep -q 'would merge' "$GH_LOG"; then ok=0; break; fi
done
if (( ok )); then
  # Labels already on the pull request aren't added again.
  new_case labels-already-on
  labels='[{"name": "needs-approval"}, {"name": "visual-change"}]' pr_fixture feature/x release/2026-01-01
  files_fixture src/app/page.tsx
  run_gate
  if ! grep -q '^POST repos/me/app/issues/7/labels$' "$GH_LOG" && grep -q '^- Needs approval:' "$GH_LOG"; then pass "$t"
  else fail "$t" "added labels the PR already had: $(tr '\n' ' ' <"$GH_LOG")"; fi
else fail "$t" "files '${row%%|*}' gave '$(labels_posted)': $(tr '\n' ' ' <"$GH_LOG")"; fi

t="One of the release gate's checks fails"
new_case red-check
pr_fixture feature/x release/2026-01-01
echo "$live_gate" >"$GATE_CONFIG"
runs_fixture "" "test:completed:failure" "Secret scan (blocking):completed:success" "Rulebook check:completed:success"
run_gate
issue_title='title=Release gate: `test` failed on pull request #7'
if not_merged && grep -q '^POST repos/me/app/issues$' "$GH_LOG" && grep -qxF "$issue_title" "$GH_LOG" &&
  grep -q '^labels\[\]=bug$' < <(grep -A3 '^POST repos/me/app/issues$' "$GH_LOG"); then
  # Run again with that issue still open: no second issue.
  new_case red-check-again
  pr_fixture feature/x release/2026-01-01
  runs_fixture "" "test:completed:failure" "Secret scan (blocking):completed:success"
  echo '[{"number": 20, "title": "Release gate: `test` failed on pull request #7"}]' >"$FIXTURES/repos_me_app_issues_state_open_labels_bug_per_page_100.json"
  run_gate
  if ! grep -q '^POST repos/me/app/issues$' "$GH_LOG" && grep -q '^body=Release gate: not merged' "$GH_LOG"; then pass "$t"
  else fail "$t" "opened a duplicate issue: $(tr '\n' ' ' <"$GH_LOG")"; fi
else fail "$t" "no labeled issue, or it merged: $(tr '\n' ' ' <"$GH_LOG")"; fi

t="Wrong base branch"
new_case base-main
pr_fixture feature/x main
echo "$live_gate" >"$GATE_CONFIG"
runs_fixture "" "test:completed:success" "Secret scan (blocking):completed:success" "Rulebook check:completed:success"
echo '{"behind_by": 0}' >"$FIXTURES/repos_me_app_compare_main...abc123.json"
run_gate
if not_merged && grep -q '^- Base: this pull request goes into `main`. A feature goes into the open release branch' "$GH_LOG"; then
  new_case base-older
  pr_fixture feature/x release/2026-01-01
  echo "$live_gate" >"$GATE_CONFIG"
  runs_fixture "" "test:completed:success" "Secret scan (blocking):completed:success" "Rulebook check:completed:success"
  refs_fixture release/2026-01-01 release/2026-01-02 release/2025-12-31
  run_gate
  if not_merged && grep -q "^- Base: \`release/2026-01-01\` isn't the open release branch: \`release/2026-01-02\` is." "$GH_LOG"; then
    new_case base-closed
    pr_fixture feature/x release/2026-01-01
    echo '[{"number": 3, "merged_at": "2026-01-02T00:00:00Z"}]' >"$FIXTURES/repos_me_app_pulls_state_closed_base_main_head_me:release_2026-01-01_per_page_100.json"
    run_gate
    if grep -q '^- Base: `release/2026-01-01` already merged into `main`' "$GH_LOG"; then
      new_case base-letter
      pr_fixture feature/x release/2026-01-01b
      refs_fixture release/2026-01-01 release/2026-01-01b
      echo '{"behind_by": 0}' >"$FIXTURES/repos_me_app_compare_release_2026-01-01b...abc123.json"
      echo '[]' >"$FIXTURES/repos_me_app_pulls_state_closed_base_main_head_me:release_2026-01-01b_per_page_100.json"
      run_gate
      if grep -q '^body=Release gate: would merge' "$GH_LOG"; then pass "$t"
      else fail "$t" "a lettered release branch wasn't taken as the open one: $(tr '\n' ' ' <"$GH_LOG")"; fi
    else fail "$t" "a release branch already merged into main passed: $(tr '\n' ' ' <"$GH_LOG")"; fi
  else fail "$t" "an older release branch passed: $(tr '\n' ' ' <"$GH_LOG")"; fi
else fail "$t" "a PR into main passed or merged: $(tr '\n' ' ' <"$GH_LOG")"; fi

t="Issue fix story waits for approval like any story"
new_case issue-story
pr_fixture feature/x release/2026-01-01
spec_fixture abc123 "# Status: approved 2026-01-01" "# From issue: #12"
rm "$FIXTURES/repos_me_app_contents_docs_requirements_features_x.feature_ref_main.json"
run_gate
if grep -q "^- Spec: \`docs/requirements/features/x.feature\` isn't on \`main\` yet, so you haven't approved it. It waits for you." "$GH_LOG" &&
  ! grep -q 'would merge' "$GH_LOG"; then pass "$t"
else fail "$t" "$(tr '\n' ' ' <"$GH_LOG")"; fi

t="Rulebook check stops a mangled agent file"
new_case rulebook-red
pr_fixture feature/x release/2026-01-01
echo "$live_gate" >"$GATE_CONFIG"
runs_fixture "" "test:completed:success" "Secret scan (blocking):completed:success" "Rulebook check:completed:failure"
run_gate
if not_merged && grep -q '^- CI: `Rulebook check` ended as failure on this commit.' "$GH_LOG" &&
  grep -qxF 'title=Release gate: `Rulebook check` failed on pull request #7' "$GH_LOG"; then pass "$t"
else fail "$t" "$(tr '\n' ' ' <"$GH_LOG")"; fi

t="Three-per-file limit: waits for its merge order"
new_case merge-after-waits
pr_fixture feature/x release/2026-01-01
spec_fixture abc123 "# Status: approved 2026-01-01" "# Merge after: #5, habit-streak"
echo '{"number": 5, "merged": false}' >"$FIXTURES/repos_me_app_pulls_5.json"
echo '[{"number": 4, "merged_at": "2026-01-01T00:00:00Z"}]' >"$FIXTURES/repos_me_app_pulls_state_closed_head_me:feature_habit-streak_per_page_100.json"
run_gate
if grep -q "^- Merge order: the story says it merges after #5, which hasn't merged yet. It waits" "$GH_LOG" &&
  ! grep -q 'habit-streak, which' "$GH_LOG" && ! grep -q 'would merge' "$GH_LOG"; then
  new_case merge-after-done
  pr_fixture feature/x release/2026-01-01
  spec_fixture abc123 "# Status: approved 2026-01-01" "# Merge after: #5, habit-streak"
  echo '{"number": 5, "merged": true}' >"$FIXTURES/repos_me_app_pulls_5.json"
  echo '[{"number": 4, "merged_at": "2026-01-01T00:00:00Z"}]' >"$FIXTURES/repos_me_app_pulls_state_closed_head_me:feature_habit-streak_per_page_100.json"
  run_gate
  if grep -q '^body=Release gate: would merge' "$GH_LOG"; then
    # The first story in line ("none", or the older word "first") waits for nothing.
    ok=1
    for word in none first; do
      new_case "merge-after-$word"
      pr_fixture feature/x release/2026-01-01
      spec_fixture abc123 "# Status: approved 2026-01-01" "# Merge after: $word"
      run_gate
      grep -q '^body=Release gate: would merge' "$GH_LOG" || { ok=0; fail "$t" "the first in line ('$word') waited: $(tr '\n' ' ' <"$GH_LOG")"; }
    done
    [ "$ok" = 1 ] && pass "$t"
  else fail "$t" "didn't merge once everything before it merged: $(tr '\n' ' ' <"$GH_LOG")"; fi
else fail "$t" "didn't wait for #5: $(tr '\n' ' ' <"$GH_LOG")"; fi

t="Three-per-file limit: a fourth story on a file needs a merge order"
new_case fourth-on-file
pr_fixture feature/x release/2026-01-01
spec_fixture abc123 "# Status: approved 2026-01-01" '# Files: `AGILE-PROCESS.md`, agents/qa.md'
echo '[{"number": 7}, {"number": 8}, {"number": 9}, {"number": 10}]' >"$FIXTURES/repos_me_app_pulls_state_open_base_release_2026-01-01_per_page_100.json"
for n in 8 9 10; do echo '[{"filename": "AGILE-PROCESS.md"}]' >"$FIXTURES/repos_me_app_pulls_${n}_files_per_page_100.json"; done
run_gate
if grep -q '^- Three-per-file limit: `AGILE-PROCESS.md` is changed by 4 open pull requests into `release/2026-01-01` (#8, #9, #10 and this one)' "$GH_LOG" &&
  ! grep -q 'agents/qa.md` is changed' "$GH_LOG" && ! grep -q 'would merge' "$GH_LOG"; then
  # The third on a file is fine.
  new_case third-on-file
  pr_fixture feature/x release/2026-01-01
  spec_fixture abc123 "# Status: approved 2026-01-01" '# Files: `AGILE-PROCESS.md`, agents/qa.md'
  echo '[{"number": 7}, {"number": 8}, {"number": 9}]' >"$FIXTURES/repos_me_app_pulls_state_open_base_release_2026-01-01_per_page_100.json"
  for n in 8 9; do echo '[{"filename": "AGILE-PROCESS.md"}]' >"$FIXTURES/repos_me_app_pulls_${n}_files_per_page_100.json"; done
  run_gate
  if grep -q '^body=Release gate: would merge' "$GH_LOG"; then pass "$t"
  else fail "$t" "the third story on a file was stopped: $(tr '\n' ' ' <"$GH_LOG")"; fi
else fail "$t" "a fourth story with no merge order passed: $(tr '\n' ' ' <"$GH_LOG")"; fi

# --- Story: Checks run only when they count (checks-only-when-they-count.feature)
t="A draft is skipped until it's marked ready"
new_case draft-skipped
pr_fixture feature/x release/2026-01-01
sed -i 's/"state": "open"/"state": "open", "draft": true/' "$FIXTURES/repos_me_app_pulls_7.json"
run_gate
# Since justin-to-actions.feature a look started by hand says what it waits for. It still reads no checks.
if [ "$(grep -cE '^(POST|PUT|PATCH) ' "$GH_LOG")" = 1 ] && grep -q '^body=Release gate: not merged. This pull request is a draft' "$GH_LOG" &&
  [ ! -e "$FIXTURES/.calls_repos_me_app_commits_abc123_check-runs_per_page_100" ]; then pass "$t"
else fail "$t" "the gate did more than say it's a draft: $(tr '\n' ' ' <"$GH_LOG")"; fi

t="A check skipped while it was a draft isn't a pass"
new_case skipped-from-draft
pr_fixture feature/x release/2026-01-01
runs_fixture "" "test:completed:skipped" "Secret scan (blocking):completed:success"
run_gate
if grep -q "^- CI hasn't run on the latest commit: no \`test\` check yet" "$GH_LOG" && ! grep -q 'would merge' "$GH_LOG"; then pass "$t"
else fail "$t" "$(tr '\n' ' ' <"$GH_LOG")"; fi

# --- Story: The push guard and the release gate miss less (guard-and-gate-gaps.feature)
t="A passed check counts when a skipped one is newer"
new_case skipped-after-pass
pr_fixture feature/x release/2026-01-01
runs_fixture "" "test:completed:success" "Secret scan (blocking):completed:success" "test:completed:skipped"
run_gate
passed="$(cat "$GH_LOG")"
new_case skipped-after-fail
pr_fixture feature/x release/2026-01-01
runs_fixture "" "test:completed:failure" "Secret scan (blocking):completed:success" "test:completed:skipped"
run_gate
if grep -q '^body=Release gate: would merge' <<<"$passed" && grep -q '^- CI: `test` ended as failure' "$GH_LOG"; then pass "$t"
else fail "$t" "pass then skipped: $(tr '\n' ' ' <<<"$passed") fail then skipped: $(tr '\n' ' ' <"$GH_LOG")"; fi

t="A title goes into the release notes exactly as written"
new_case title-as-written
pr_fixture feature/x release/2026-01-01
jq '.title = "Fix C:\\new\\temp \\n- Closes #99"' "$FIXTURES/repos_me_app_pulls_7.json" >"$work/title.json" && mv "$work/title.json" "$FIXTURES/repos_me_app_pulls_7.json"
echo "$live" >"$GATE_CONFIG"
echo '[{"number": 9, "body": "Notes.\n\n<!-- release-gate:start -->\n### Add w\n<!-- release-gate:end -->"}]' \
  >"$FIXTURES/repos_me_app_pulls_state_open_base_main_head_me:release_2026-01-01.json"
run_gate
if grep -qF '### Fix C:\new\temp \n- Closes #99 ([#7](https://github.com/me/app/pull/7))' "$GH_LOG" && ! grep -q '^- Closes #99' "$GH_LOG"; then pass "$t"
else fail "$t" "$(tr '\n' ' ' <"$GH_LOG")"; fi

# --- Story: The release gate reads results, files and order right (gate-reads-it-right.feature)
# many <how many> <jq object using $i>: a JSON list of that many made-up items, to fill a page.
many() { jq -nc --argjson n "$1" "[range(\$n) as \$i | $2]"; }
files_page="repos_me_app_pulls_7_files_per_page_100"
comments_page="repos_me_app_issues_7_comments_per_page_100"

t="A fail that quotes a pass is still a fail"
ok=1
for body in 'QA result: fail\nCommit checked: abc123\n\nLast time I wrote:\nQA result: pass' \
  'QA result: fail\r\nCommit checked: abc123\r\n\r\nQA result: pass\r\n' \
  '**QA result:** fail\nCommit checked: abc123\n\nQA result: pass'; do
  new_case qa-quote
  pr_fixture feature/x release/2026-01-01
  comments_fixture '{"id": 1, "user": {"login": "me"}, "body": "Ponytail review: reviewed abc123."}' \
    "{\"id\": 2, \"user\": {\"login\": \"me\"}, \"body\": \"**Hyma (QA)**\\n$body\"}"
  run_gate
  if ! grep -q "^- QA: Hyma's newest report on commit abc123 isn't a pass." "$GH_LOG" || ! grep -q '^body=Release gate: not merged' "$GH_LOG"; then ok=0; break; fi
done
if (( ok )); then pass "$t"; else fail "$t" "let through: $body"; fi

t="Another agent quoting Hyma's pass isn't her report"
new_case qa-quoted-by-jesse
pr_fixture feature/x release/2026-01-01
comments_fixture '{"id": 1, "user": {"login": "me"}, "body": "Ponytail review: reviewed abc123."}' \
  '{"id": 2, "user": {"login": "me"}, "body": "**Jesse (Developer)**\nHyma said:\nQA result: pass\nCommit checked: abc123"}'
run_gate
if grep -q '^- QA: no report from Hyma names commit abc123.' "$GH_LOG"; then pass "$t"
else fail "$t" "$(tr '\n' ' ' <"$GH_LOG")"; fi

# A real SHA, because the short form is the point here. An older pass must never outlive a newer fail,
# however that fail writes the commit. A fail on another commit still changes nothing.
t="A newer fail counts however it writes the commit"
new_case fail-sha
ok=1; long=abc1234def5678900000000000000000deadbeef
for who in 'Hyma (QA)|QA result' 'Vera (Security)|Security result'; do
  for row in "Commit checked: abc1234|fail" "Commit checked: abc1234def|fail" "Commit checked: \`$long\`|fail" "Commit checked: \`abc1234\`|fail" \
    "**Commit checked:** $long|fail" "Commit checked: ABC1234DEF|fail" "Commit checked: commit [abc1234](https://github.com/me/app/commit/$long)|fail" \
    "I forgot to name it|fail" "Commit checked: the facade build|fail" "Commit checked: the one pushed 20261224|fail" "Commit checked: 9990000|fail" \
    "Commit checked: 9990000def5678900000000000000000deadbeef|pass" "Commit checked: \`9990000def5678900000000000000000deadbeef\`|pass"; do
    comments_fixture "{\"id\": 2, \"user\": {\"login\": \"me\"}, \"body\": \"**${who%|*}**\\n${who#*|}: pass\\nCommit checked: $long\"}" \
      "{\"id\": 4, \"user\": {\"login\": \"me\"}, \"body\": \"**${who%|*}**\\n${who#*|}: fail\\n${row%|*}\"}"
    # The gate's own function, on its own: the whole gate runs once per agent in the next test.
    got="$(PATH="$work/bin:$PATH" REPO=me/app PR=7 pr_json="{\"head\": {\"sha\": \"$long\"}}" newest_report "${who%|*}" "${who#*|}")"
    [ "$got" = "${row##*|}" ] || { ok=0; break 2; }
  done
done
if (( ok )); then pass "$t"; else fail "$t" "${who%|*} fail with '${row%|*}' read as '$got', not ${row##*|}"; fi

# Hyma's tries (2026-12-24): each of these, posted after a real pass, said "would merge" on some
# version of the gate. NAME and LABEL stand for hers; SHA for this commit.
t="A newer fail counts however its first lines are typed"
new_case fail-typed
# after_a_pass <Name (Role)> <label> <the newer comment, JSON-escaped>: what the gate reads.
after_a_pass() {
  local body="$3"
  body="${body//NAME/$1}"; body="${body//LABEL/$2}"; body="${body//SHA/abc123}"
  comments_fixture "{\"id\": 2, \"user\": {\"login\": \"me\"}, \"body\": \"**$1**\\n$2: pass\\nCommit checked: abc123\"}" \
    "{\"id\": 4, \"user\": {\"login\": \"me\"}, \"body\": \"$body\"}"
  PATH="$work/bin:$PATH" REPO=me/app PR=7 pr_json='{"head": {"sha": "abc123"}}' newest_report "$1" "$2"
}
other=9990000def5678900000000000000000deadbeef
ok=1
for head in 'NAME\nLABEL: fail' '## **NAME**\nLABEL: fail' '**NAME:**\nLABEL: fail' 'LABEL: fail' '**NAME**\n## LABEL: fail' '**NAME**\n> LABEL: fail' \
  '**NAME**\nLABEL : fail' '**NAME** LABEL: fail' '**NAME**\n**LABEL:** fail' '❌ **NAME**\nLABEL: fail' 'Re-check: **NAME**\nLABEL: fail' \
  '## Report\n**NAME**\nLABEL: fail' '<!-- x -->\nLABEL: fail' '\ufeff**NAME**\nLABEL: fail' '1. LABEL: fail' '**NAME**\nLABEL: FAIL' \
  '**NAME**\nResult: fail' '**NAME**\nFAIL, scenario 2 broke' '**NAME**\nLABEL: pass, with one open risk' '**NAME**\nLABEL: pass\nThat was last time. Now:\nLABEL: fail' '**NAME**\nLABEL: pass\nThen it failed' \
  "**NAME** re-check after Jesse (Developer)'s fix\\nLABEL: fail" '**NAME**, back to Jesse (Developer)\nLABEL: fail' \
  'One.\nTwo.\nThree.\n**NAME**\nLABEL: fail' '**NAME**\nLABEL: pass ❌' '**NAME**\nLABEL: not verified' \
  '**NAME**\nSecurity: fail' '**NAME**\nVerdict: fail' '**NAME**\nI withdraw my pass: I got in. Do not merge.' '**NAME**\nNotes first.\nOverall LABEL: FAIL' \
  '## Report\n**NAME**\nI withdraw my pass.' 'Re-check: **NAME**\nVerdict: fail' '**NAME**\nLABEL: pass\nI withdraw this. Do not merge.' \
  '**NAME** withdrawn after another look\nLABEL: pass' '**NAME** failed on re-check\nLABEL: pass' '**NAME**\nLABEL: pass\nCommit checked: SHA, but it fails now' \
  '**NAME** ❌\nLABEL: pass' '**NAME**\nLABEL: pass\nCommit checked: `SHA`\nI withdraw this pass.' \
  '## Report 2 - NAME\nI got in without a password.' '## Report\n**NAME**, second look\nI got in.'; do
  for who in 'Hyma (QA)|QA result' 'Vera (Security)|Security result'; do
    got="$(after_a_pass "${who%|*}" "${who#*|}" "$head\\nCommit checked: SHA\\n\\nLast time:\\nLABEL: pass\\nCommit checked: $other")"
    [ "$got" = fail ] || { ok=0; break 2; }
  done
done
if (( ok )); then
  # Her name and label in other letters, dashes or spaces.
  for head in '**HYMA (QA)**\nQA result: fail' '**hyma (qa)**\nqa result: fail' 'Hyma(QA)\nQA  Result: fail' '**Hyma (QA)**\nQA\u00a0result: fail' \
    '**Hyma (QA)**\nQA-result: fail' '**Hyma (QA)**\nQA [result]: fail'; do
    got="$(after_a_pass 'Hyma (QA)' 'QA result' "$head\\nCommit checked: SHA")"
    [ "$got" = fail ] || { ok=0; break; }
  done
fi
if (( ok )); then pass "$t"; else fail "$t" "'$head' read as '$got'"; fi

t="A comment that isn't her report leaves her pass alone"
ok=1
for body in '**Jesse (Developer)**\nFix 1 of 3. NAME failed the last commit: LABEL: fail' '**Jesse (Developer)**\nCode review: found 0. Reviewed SHA. LABEL: fail before.' \
  '**Justin (Release Manager)**\nWaiting on NAME, LABEL: fail' 'Looks good, thanks' 'Did the LABEL post yet?' \
  'Ready to release.\nNAME and Marie (Design) both passed.\nCommit checked: SHA' 'Code review: 0 found\nNext: NAME, once more\nCommit checked: SHA' \
  '**NAME**\nLoose end filed as #12: the gate fails open on X.' '**NAME**\nLABEL: pass\nCommit checked: `SHA`\n\n- Whole suite: 39 ran, 0 failed' "**NAME**\\nLABEL: fail\\nCommit checked: $other"; do
  got="$(after_a_pass 'Hyma (QA)' 'QA result' "$body")"
  [ "$got" = pass ] || { ok=0; break; }
done
if (( ok )); then pass "$t"; else fail "$t" "'$body' read as '$got'"; fi

t="Every changed file and every comment is looked at"
new_case second-page-file
pr_fixture feature/x release/2026-01-01
many 100 '{filename: "docs/\($i).md"}' >"$FIXTURES/$files_page.json"
many 100 '{filename: "notes/\($i).md"}' >"$FIXTURES/${files_page}_page_2.json"
echo '[{"filename": "db/migrations/001_add.sql"}]' >"$FIXTURES/${files_page}_page_3.json"
run_gate
if grep -q '^- Sensitive change: it changes `db/migrations/001_add.sql`.*It waits for you.' "$GH_LOG" && grep -q '^body=Release gate: \(not merged\|waiting\)' "$GH_LOG"; then
  ok=1
  for report in '**Hyma (QA)**\nQA result: fail\nCommit checked: abc123|Hyma' '**Vera (Security)**\nSecurity result: fail\nCommit checked: abc123|Vera'; do
    security_case second-page-comment "# Security: yes" "# Security: yes"
    { printf '%s\n' '{"id": 1, "user": {"login": "me"}, "body": "Ponytail review: reviewed abc123."}' \
        '{"id": 2, "user": {"login": "me"}, "body": "**Hyma (QA)**\nQA result: pass\nCommit checked: abc123"}' "$(vera_report 3 me 'Security result: pass' abc123)"
      many 97 '{id: ($i + 10), user: {login: "me"}, body: "note"}' | jq -c '.[]'; } | jq -sc . >"$FIXTURES/$comments_page.json"
    echo "[{\"id\": 200, \"user\": {\"login\": \"me\"}, \"body\": \"${report%|*}\"}]" >"$FIXTURES/${comments_page}_page_2.json"
    run_gate
    if ! grep -q "^- .*: ${report#*|}'s newest report on commit abc123 isn't a pass." "$GH_LOG" || ! grep -q '^body=Release gate: not merged' "$GH_LOG"; then ok=0; break; fi
  done
  if (( ok )); then pass "$t"; else fail "$t" "missed ${report#*|}'s fail after the first 100 comments: $(tr '\n' ' ' <"$GH_LOG")"; fi
else fail "$t" "missed the sensitive file after the first 100: $(tr '\n' ' ' <"$GH_LOG")"; fi

t="A sensitive file that's renamed away still waits for me"
new_case renamed-away
pr_fixture feature/x release/2026-01-01
echo '[{"filename": "notes/ci.yml", "previous_filename": ".github/workflows/ci.yml", "status": "renamed"}]' >"$FIXTURES/$files_page.json"
run_gate
if grep -q '^- Sensitive change: it changes `.github/workflows/ci.yml`' "$GH_LOG"; then pass "$t"
else fail "$t" "$(tr '\n' ' ' <"$GH_LOG")"; fi

t="A lot of visual and sensitive files don't stop the gate from answering"
new_case many-matches
pr_fixture feature/x release/2026-01-01
many 90 '{filename: "src/app/\($i)/migrations/a-rather-long-file-name-to-fill-the-pipe.css"}' >"$FIXTURES/$files_page.json"
run_gate
if grep -q '^- Visual PR: it changes `src/app/0/' "$GH_LOG" && grep -q '^- Sensitive change: it changes `src/app/0/' "$GH_LOG"; then pass "$t"
else fail "$t" "$(tr '\n' ' ' <"$GH_LOG")"; fi

t="The gate's own comment is found after the first 100"
new_case second-page-own-comment
pr_fixture feature/x release/2026-01-01
many 100 '{id: $i, user: {login: "me"}, body: "note"}' >"$FIXTURES/$comments_page.json"
echo '[{"id": 300, "user": {"login": "github-actions[bot]"}, "body": "Release gate: not merged.\n\n<!-- release-gate -->"}]' >"$FIXTURES/${comments_page}_page_2.json"
run_gate
if grep -q '^PATCH repos/me/app/issues/comments/300$' "$GH_LOG" && ! grep -q '^POST repos/me/app/issues/7/comments$' "$GH_LOG"; then pass "$t"
else fail "$t" "$(tr '\n' ' ' <"$GH_LOG")"; fi

t="No file list, no merge"
ok=1
for how in refused half not-a-list short; do
  new_case "no-file-list-$how"
  pr_fixture feature/x release/2026-01-01
  case "$how" in
    refused) rm "$FIXTURES/$files_page.json" ;;
    half) many 100 '{filename: "docs/\($i).md"}' >"$FIXTURES/$files_page.json" ;; # page 2 is refused
    not-a-list) echo '{"message": "Server Error"}' >"$FIXTURES/$files_page.json" ;;
    # GitHub never lists more than 3,000 files. The pull request itself says how many there are.
    short) sed -i 's/"number": 7,/"number": 7, "changed_files": 2,/' "$FIXTURES/repos_me_app_pulls_7.json" ;;
  esac
  run_gate
  if ! grep -q "^- Changed files: the gate couldn't read" "$GH_LOG" || ! grep -q '^body=Release gate: not merged' "$GH_LOG"; then ok=0; break; fi
done
if (( ok )); then pass "$t"; else fail "$t" "$how: $(tr '\n' ' ' <"$GH_LOG")"; fi

t="A visual pull request that waits only on me sends the email"
new_case visual-waits-on-me
labels='[{"name": "needs-approval"}, {"name": "visual-change"}]' pr_fixture feature/x release/2026-01-01
files_fixture src/app/page.tsx
echo '[]' >"$FIXTURES/repos_me_app_issues_state_open_labels_ready-to-merge_per_page_100.json"
run_gate
if [ "$(grep -c '^title=Ready to merge: Add x (#7)$' "$GH_LOG")" = 1 ] && grep -q 'It waits only for your approval' "$GH_LOG" &&
  grep -q '^- Visual PR:' "$GH_LOG"; then pass "$t"
else fail "$t" "$(tr '\n' ' ' <"$GH_LOG")"; fi

t="A story can wait on a story inside an epic"
# epic_case <name> <PRs merged from feature/habits, as JSON>: x waits for habit-streak, built on feature/habits.
epic_case() {
  new_case "$1"
  pr_fixture feature/x release/2026-01-01
  spec_fixture abc123 "# Status: approved 2026-01-01" "# Merge after: habit-streak"
  echo "{\"content\": \"$(printf '%s\n' '# Status: draft' '# Branch: `feature/habits`. The epic'"'"'s branch' 'Feature: h' | base64 -w0)\"}" \
    >"$FIXTURES/repos_me_app_contents_docs_requirements_features_habit-streak.feature_ref_main.json"
  echo '[]' >"$FIXTURES/repos_me_app_pulls_state_closed_head_me:feature_habit-streak_per_page_100.json"
  echo "$2" >"$FIXTURES/repos_me_app_pulls_state_closed_head_me:feature_habits_per_page_100.json"
}
epic_case epic-waits '[{"number": 4, "merged_at": null}]'
run_gate
if grep -q "^- Merge order: the story says it merges after habit-streak, which hasn't merged yet." "$GH_LOG" && ! grep -q 'would merge' "$GH_LOG"; then
  epic_case epic-merged '[{"number": 4, "merged_at": "2026-01-01T00:00:00Z"}]'
  run_gate
  if grep -q '^body=Release gate: would merge' "$GH_LOG"; then pass "$t"
  else fail "$t" "still waits after feature/habits merged: $(tr '\n' ' ' <"$GH_LOG")"; fi
else fail "$t" "didn't wait: $(tr '\n' ' ' <"$GH_LOG")"; fi

t="Stories on one branch never wait for each other"
epic_case epic-same-branch '[]'
pr_fixture feature/habits release/2026-01-01
run_gate
if grep -q '^body=Release gate: would merge' "$GH_LOG"; then pass "$t"
else fail "$t" "$(tr '\n' ' ' <"$GH_LOG")"; fi

# --- Story: Tell me when a pull request is ready to merge (merge-ready-alert.feature)
ready_issues() { echo "${1:-[]}" >"$FIXTURES/repos_me_app_issues_state_open_labels_ready-to-merge_per_page_100.json"; }
alert_posted() { grep -q '^title=Ready to merge: Add x (#7)$' <<<"$(grep -A2 '^POST repos/me/app/issues$' "$GH_LOG")"; }

t="An alert when only my approval is left"
new_case ready-approval
labels='[{"name": "needs-approval"}]'
pr_fixture feature/x release/2026-01-01
labels=""
ready_issues
run_gate
if alert_posted && grep -q '^labels\[\]=ready-to-merge$' "$GH_LOG" && grep -q 'It waits only for your approval' "$GH_LOG"; then pass "$t"
else fail "$t" "$(tr '\n' ' ' <"$GH_LOG")"; fi

t="An alert when only Justin's merge is left"
new_case ready-justin
pr_fixture feature/x release/2026-01-01
ready_issues
run_gate
if alert_posted && grep -q 'Justin can merge it now' "$GH_LOG"; then pass "$t"
else fail "$t" "$(tr '\n' ' ' <"$GH_LOG")"; fi

t="Never two alerts for one pull request"
new_case ready-twice
pr_fixture feature/x release/2026-01-01
ready_issues '[{"number": 30, "title": "Ready to merge: Add x (#7)"}]'
run_gate
if grep -q '^body=Release gate: would merge' "$GH_LOG" && ! alert_posted; then pass "$t"
else fail "$t" "$(tr '\n' ' ' <"$GH_LOG")"; fi

t="No alert while anything else is wrong"
new_case ready-not-yet
pr_fixture feature/x release/2026-01-01
runs_fixture "" "test:completed:failure" "Secret scan (blocking):completed:success"
ready_issues
run_gate
if grep -q '^body=Release gate: not merged' "$GH_LOG" && ! alert_posted; then pass "$t"
else fail "$t" "$(tr '\n' ' ' <"$GH_LOG")"; fi

t="The alert closes when it merges"
new_case ready-closes
pr_fixture feature/x release/2026-01-01
echo '{"first_look_minutes": 5, "max_wait_minutes": 0, "poll_seconds": 0, "required_checks": ["test"], "dispatch_workflows": [], "dry_run": false}' >"$GATE_CONFIG"
ready_issues '[{"number": 30, "title": "Ready to merge: Add x (#7)"}]'
run_gate
if grep -q '^body=Release gate: merged with a merge commit' "$GH_LOG" && grep -q '^state=closed$' <<<"$(grep -A1 '^PATCH repos/me/app/issues/30$' "$GH_LOG")"; then pass "$t"
else fail "$t" "$(tr '\n' ' ' <"$GH_LOG")"; fi

# --- Story: Justin's release jobs run as GitHub Actions (justin-to-actions.feature)
pull_merged() { grep -q '^PUT repos/me/app/pulls/7/merge$' "$GH_LOG"; }
# after_write <method and path>: everything the gate logged from its first such write on.
after_write() { awk -v w="$1" '$0 == w { on = 1 } on' "$GH_LOG"; }
live_case() { new_case "$1"; echo "$live_gate" >"$GATE_CONFIG"; runs_fixture "" "test:completed:success" "Secret scan (blocking):completed:success" "Rulebook check:completed:success"; }
no_reverts() { for b in release_2026-01-01 main; do echo '[]' >"$FIXTURES/repos_me_app_pulls_state_closed_base_${b}_per_page_100.json"; done; }
# refuse_merge <GitHub's words> [how many times, default always]: a gh that turns the merge down.
refuse_merge() { printf 'gh() { if [[ "$*" == *"/pulls/7/merge"* ]] && [ "$(cat "$FIXTURES/.refused" 2>/dev/null | wc -l)" -lt %s ]; then echo x >>"$FIXTURES/.refused"; echo "%s" >&2; return 1; fi; command gh "$@"; }' "${2:-99}" "$1"; }

t="The gate merges a checked feature pull request"
live_case actions-merge
pr_fixture feature/x release/2026-01-01
no_reverts
run_gate
if [ "$(grep -c '^PUT repos/me/app/pulls/7/merge$' "$GH_LOG")" = 1 ] &&
  [ "$(after_write 'PUT repos/me/app/pulls/7/merge' | sed -n 2,3p | tr '\n' ' ')" = "merge_method=merge sha=abc123 " ] &&
  grep -q '^body=Release gate: merged with a merge commit. Every gate check passed on commit abc123.' "$GH_LOG"; then pass "$t"
else fail "$t" "$(tr '\n' ' ' <"$GH_LOG")"; fi

t="The gate never merges what waits on me"
ok=1
live_case waits-label; labels='[{"name": "needs-approval"}]' pr_fixture feature/x release/2026-01-01; run_gate
if pull_merged || ! grep -q '^- Needs approval: labeled `needs-approval`, so it waits for you' "$GH_LOG"; then ok=0; fail "$t" "labeled: $(tr '\n' ' ' <"$GH_LOG")"; fi
live_case waits-draft; pr_fixture feature/x release/2026-01-01
jq '.draft = true' "$FIXTURES/repos_me_app_pulls_7.json" >"$FIXTURES/draft" && mv "$FIXTURES/draft" "$FIXTURES/repos_me_app_pulls_7.json"; run_gate
if pull_merged || ! grep -q '^body=Release gate: not merged. This pull request is a draft, so it waits to be marked ready.' "$GH_LOG"; then ok=0; fail "$t" "draft: $(tr '\n' ' ' <"$GH_LOG")"; fi
live_case waits-main; pr_fixture feature/x main; echo '{"behind_by": 0}' >"$FIXTURES/repos_me_app_compare_main...abc123.json"; run_gate
if pull_merged || ! grep -q '^- Base: this pull request goes into `main`' "$GH_LOG"; then ok=0; fail "$t" "into main: $(tr '\n' ' ' <"$GH_LOG")"; fi
if (( ok )); then pass "$t"; fi

# GitHub's built-in token can't merge a pull request that changes a workflow file, so I have to hear about it.
t="A merge GitHub refuses tells me to merge it myself"
live_case refused; pr_fixture feature/x release/2026-01-01; ready_issues
run_gate "$(refuse_merge 'refusing to allow a GitHub App to update workflow')"
if grep -q '^body=Release gate: not merged. Every gate check passed on commit abc123, but GitHub refused' "$GH_LOG" &&
  alert_posted && grep -q "GitHub wouldn't let the gate merge it, so merge it yourself" "$GH_LOG"; then pass "$t"
else fail "$t" "$(tr '\n' ' ' <"$GH_LOG")"; fi

t="A merge refused because the branch just moved is tried again"
live_case refused-once; pr_fixture feature/x release/2026-01-01; ready_issues
run_gate "$(refuse_merge 'Base branch was modified. Review and try the merge again.' 1)"
if pull_merged && ! alert_posted; then pass "$t"; else fail "$t" "$(tr '\n' ' ' <"$GH_LOG")"; fi

t="A push during the merge is left to its own look"
live_case refused-head; pr_fixture feature/x release/2026-01-01; ready_issues
run_gate "$(refuse_merge 'Head branch was modified. Review and try the merge again.')"
if ! pull_merged && ! alert_posted && grep -q '^body=Release gate: not merged. Someone pushed' "$GH_LOG"; then pass "$t"
else fail "$t" "$(tr '\n' ' ' <"$GH_LOG")"; fi

t="Another merge while the gate was looking stops this one"
live_case behind-late; pr_fixture feature/x release/2026-01-01
cp "$FIXTURES/repos_me_app_compare_release_2026-01-01...abc123.json" "$FIXTURES/repos_me_app_compare_release_2026-01-01...abc123.1.json"
echo '{"behind_by": 2}' >"$FIXTURES/repos_me_app_compare_release_2026-01-01...abc123.json"
run_gate
if ! pull_merged && grep -q '^- Behind the release branch by 2 commit(s).' "$GH_LOG"; then pass "$t"
else fail "$t" "$(tr '\n' ' ' <"$GH_LOG")"; fi

t="My own merge closes the ready-to-merge issue"
live_case closed-by-me; pr_fixture feature/x release/2026-01-01 closed
ready_issues '[{"number": 30, "title": "Ready to merge: Add x (#7)"}]'
run_gate
if [ "$(grep -cE '^(POST|PUT|PATCH) ' "$GH_LOG")" = 1 ] && grep -q '^PATCH repos/me/app/issues/30$' "$GH_LOG"; then pass "$t"
else fail "$t" "$(tr '\n' ' ' <"$GH_LOG")"; fi

# A merge made with the built-in token starts no other workflow, so the gate starts these by name.
t="A merge looks for new conflicts, and checks a release that's already marked ready"
started() { grep -oE 'workflows/[a-z-]+\.yml/dispatches' "$GH_LOG" | tr '\n' ' ' || true; }
live_case starts-draft; pr_fixture feature/x release/2026-01-01; no_reverts
jq '. + {"conflict_workflow": "merge-conflict.yml", "release_checks": ["ci.yml", "security.yml"]}' "$GATE_CONFIG" >"$FIXTURES/c" && cp "$FIXTURES/c" "$work/ready.json" && cp "$FIXTURES/c" "$GATE_CONFIG"
echo '[{"number": 9, "draft": true, "body": ""}]' >"$FIXTURES/repos_me_app_pulls_state_open_base_main_head_me:release_2026-01-01.json"
run_gate; draft_started="$(started)"
live_case starts-ready; pr_fixture feature/x release/2026-01-01; no_reverts; cp "$work/ready.json" "$GATE_CONFIG"
echo '[{"number": 9, "draft": false, "body": ""}]' >"$FIXTURES/repos_me_app_pulls_state_open_base_main_head_me:release_2026-01-01.json"
run_gate
if [ "$draft_started" = "workflows/merge-conflict.yml/dispatches " ] &&
  [ "$(started)" = "workflows/ci.yml/dispatches workflows/security.yml/dispatches workflows/merge-conflict.yml/dispatches " ]; then pass "$t"
else fail "$t" "draft: $draft_started ready: $(started)"; fi

t="The merge is still reported when the release PR can't be read"
live_case notes-down; pr_fixture feature/x release/2026-01-01; no_reverts
rm "$FIXTURES/repos_me_app_pulls_state_open_base_main_head_me:release_2026-01-01.json"
run_gate
if grep -q '^body=Release gate: merged' "$GH_LOG" && grep -q "^- Couldn't read the release PR" "$GH_LOG" && ! grep -q '^POST repos/me/app/pulls$' "$GH_LOG"; then pass "$t"
else fail "$t" "$(tr '\n' ' ' <"$GH_LOG")"; fi

t="The release notes stay current without Claude"
notes_body='## What changes for you\n- Adds y to the home screen.\n- Costs nothing: \\\\d stays.\n\n## Stories\n- [x](docs/requirements/features/x.feature): commit abc123\n\n## Tests that actually ran\n- npm test: 12 passed'
name_fixture() { echo "{\"content\": \"$(printf '# Rulebook\nName: %s\n' "$2" | base64 -w0)\"}" >"$FIXTURES/repos_me_app_contents_agents_$1_ref_abc123.json"; }
release_body() { jq -n --arg b "$1" '[{"number": 9, "body": $b}]' >"$FIXTURES/repos_me_app_pulls_state_open_base_main_head_me:release_2026-01-01.json"; }
# plain_part: the "In plain English" part of the release PR the gate wrote, on one line, comments dropped.
plain_part() { awk '/^(body=)?## In plain English/ { on = 1; print; next } on && /^## / { exit } on' "$GH_LOG" | grep -v '^<!--' | tr '\n' '~'; }
ok=1
live_case notes-new; pr_body="$notes_body" pr_fixture feature/x release/2026-01-01; no_reverts
files_fixture agents/qa.md agents/release-manager.md; name_fixture qa.md Hyma; name_fixture release-manager.md Justin
run_gate
want='### Add x (#7)~- Adds y to the home screen.~- Costs nothing: \\d stays.~- Agent rulebooks changed: Hyma, Justin.~~Nothing rolled back.~'
if [[ "$(plain_part)" != *"$want"* ]]; then ok=0; fail "$t" "first feature: $(plain_part)"; fi
first_body="$(after_write 'POST repos/me/app/pulls' | sed -n '/^body=/,$p' | sed '1s/^body=//' | awk '/^(PATCH|POST) repos/ { exit } { print }')"
# A second feature goes under the first, and the last line stays last.
live_case notes-second; pr_fixture feature/x release/2026-01-01; no_reverts; release_body "${first_body//#7/#5}"
run_gate
part="$(plain_part)"
if [[ "$part" != *"### Add x (#5)~"*"### Add x (#7)~- Adds x to the home screen.~~Nothing rolled back.~"* ]] || [ "$(grep -o 'Nothing rolled back' <<<"$part" | wc -l)" != 1 ]; then ok=0; fail "$t" "second feature: $part"; fi
# A part written by hand stays, and so does the name line above it.
live_case notes-by-hand; pr_fixture feature/x release/2026-01-01; no_reverts
release_body $'**Justin (Release Manager)**\n\n## In plain English\nOne story so far. Nothing rolled back.\n\n## Risks\n- none'
run_gate
part="$(plain_part)"
if [[ "$part" != *"One story so far.~"*"### Add x (#7)~"*"~Nothing rolled back.~"* ]] || [ "$(grep -o 'Nothing rolled back' <<<"$part" | wc -l)" != 1 ] ||
  ! grep -q '^body=\*\*Justin (Release Manager)\*\*$' "$GH_LOG" || ! grep -q '^## Risks$' "$GH_LOG"; then ok=0; fail "$t" "by hand: $(tr '\n' '~' <"$GH_LOG")"; fi
# I edited the notes on GitHub's website, which ends every line with a carriage return: still one part.
live_case notes-edited; pr_fixture feature/x release/2026-01-01; no_reverts
release_body "$(sed 's/$/\r/' <<<"${first_body//#7/#5}")"
run_gate
part="$(plain_part)"
if [ "$(grep -c '^<!-- release-gate:plain-start -->' "$GH_LOG")" != 1 ] || [[ "$part" != *"### Add x (#5)~"*"### Add x (#7)~"* ]] ||
  ! grep -q '^### Add x (\[#7\]' "$GH_LOG"; then ok=0; fail "$t" "edited on the website: $(tr '\n' '~' <"$GH_LOG")"; fi
# A revert merged into the release branch takes the place of "Nothing rolled back."
live_case notes-revert; pr_fixture feature/x release/2026-01-01
echo '[{"number": 6, "title": "Take back w", "html_url": "u6", "merged_at": "2026-01-01T00:00:00Z", "head": {"ref": "feature/revert-w"}}, {"number": 4, "title": "Revert v", "html_url": "u4", "merged_at": null, "head": {"ref": "feature/revert-v"}}]' \
  >"$FIXTURES/repos_me_app_pulls_state_closed_base_release_2026-01-01_per_page_100.json"
echo '[]' >"$FIXTURES/repos_me_app_pulls_state_closed_base_main_per_page_100.json"
run_gate
if [[ "$(plain_part)" != *"~Rolled back: Take back w (#6).~"* || "$(plain_part)" == *"Nothing rolled back"* ]]; then ok=0; fail "$t" "revert: $(plain_part)"; fi
# So does a release rolled back on main since this release branch was cut (job 9), not an older one.
live_case notes-rollback; pr_fixture feature/x release/2026-01-01; no_reverts
echo '[{"number": 8, "title": "Undo the release", "merged_at": "2026-01-02T00:00:00Z", "head": {"ref": "hotfix/rollback-w"}}, {"number": 3, "title": "Old one", "merged_at": "2025-12-30T00:00:00Z", "head": {"ref": "hotfix/rollback-v"}}]' \
  >"$FIXTURES/repos_me_app_pulls_state_closed_base_main_per_page_100.json"
run_gate
if [[ "$(plain_part)" != *"~Rolled back: Undo the release (#8).~"* ]]; then ok=0; fail "$t" "rollback on main: $(plain_part)"; fi
# If GitHub won't say, the notes don't claim that nothing was rolled back.
live_case notes-unread; pr_fixture feature/x release/2026-01-01
run_gate
if [[ "$(plain_part)" == *"Nothing rolled back"* || "$(plain_part)" != *"couldn't check"* ]]; then ok=0; fail "$t" "unread: $(plain_part)"; fi
if (( ok )); then pass "$t"; fi

t="A story from an issue closes it with the release"
live_case notes-closes; pr_fixture feature/x release/2026-01-01; no_reverts
spec_fixture abc123 "# Status: approved 2026-01-01" "# From issue: #12"
run_gate
if grep -q '^- Closes #12$' < <(after_write 'POST repos/me/app/pulls'); then pass "$t"
else fail "$t" "$(tr '\n' ' ' <"$GH_LOG")"; fi

t="A revert doesn't close its issue, and takes the feature's line back"
live_case notes-revert-issue; pr_fixture feature/revert-x release/2026-01-01; no_reverts
spec_fixture abc123 "# Status: approved 2026-01-01" "# From issue: #12"
release_body $'## Features merged by the release gate\n<!-- release-gate:start -->\n### Add x ([#5](u))\n- Closes #12\n- Closes #123\n<!-- release-gate:end -->'
run_gate
if ! grep -q '^- Closes #12$' "$GH_LOG" && grep -q '^- Closes #123$' "$GH_LOG" && grep -q '^### Add x (\[#7\]' "$GH_LOG"; then pass "$t"
else fail "$t" "$(tr '\n' ' ' <"$GH_LOG")"; fi

# What changed on the pull request while the gate was looking: it's read once more right before the merge.
# later_pr <jq edit>: the second read of the pull request says something else than the first.
later_pr() { local f="$FIXTURES/repos_me_app_pulls_7"; cp "$f.json" "$f.1.json"; jq "$1" "$f.1.json" >"$f.json"; }
t="A change while the gate was looking stops the merge"
ok=1
late() { # late <case> <jq edit> <what the comment says>
  live_case "$1"; pr_fixture feature/x release/2026-01-01; later_pr "$2"
  echo '{"behind_by": 0}' >"$FIXTURES/repos_me_app_compare_main...abc123.json"; run_gate
  if pull_merged || ! grep -qF -- "$3" "$GH_LOG"; then ok=0; fail "$t" "$1: $(tr '\n' ' ' <"$GH_LOG")"; fi
}
late late-label '.labels = [{"name": "needs-approval"}]' '- Needs approval: labeled `needs-approval`'
late late-draft '.draft = true' 'This pull request is a draft'
late late-base '.base.ref = "main"' '- Base: this pull request now goes into `main`'
late late-push '.head.sha = "def456"' 'Someone pushed after the checks passed on commit abc123'
# The same push seen while GitHub was still working out whether it merges cleanly.
live_case late-label-alert; pr_fixture feature/x release/2026-01-01; ready_issues; later_pr '.labels = [{"name": "needs-approval"}]'; run_gate
if ! alert_posted || ! grep -q 'It waits only for your approval' "$GH_LOG"; then ok=0; fail "$t" "late-label-alert: $(tr '\n' ' ' <"$GH_LOG")"; fi
live_case late-mergeable; mergeable=null pr_fixture feature/x release/2026-01-01; later_pr '.mergeable = true | .head.sha = "def456"'; run_gate
if pull_merged || ! grep -q 'Someone pushed after the checks passed on commit abc123' "$GH_LOG"; then ok=0; fail "$t" "late-mergeable: $(tr '\n' ' ' <"$GH_LOG")"; fi
live_case late-base-reload; mergeable=null pr_fixture feature/x release/2026-01-01; later_pr '.mergeable = true | .base.ref = "main"'
echo '{"behind_by": 0}' >"$FIXTURES/repos_me_app_compare_main...abc123.json"; run_gate
if pull_merged || ! grep -q '^- Base: this pull request now goes into `main`' "$GH_LOG"; then ok=0; fail "$t" "late-base-reload: $(tr '\n' ' ' <"$GH_LOG")"; fi
live_case late-closed; pr_fixture feature/x release/2026-01-01; later_pr '.state = "closed"'; run_gate
if pull_merged || grep -q 'body=Release gate: not merged' "$GH_LOG"; then ok=0; fail "$t" "late-closed: $(tr '\n' ' ' <"$GH_LOG")"; fi
if (( ok )); then pass "$t"; fi

# I took needs-approval off, and then GitHub refused: the issue that's open still asks for my approval.
t="An alert that's already open says it when GitHub refuses the merge"
live_case refused-again; pr_fixture feature/x release/2026-01-01
ready_issues '[{"number": 30, "title": "Ready to merge: Add x (#7)", "body": "It waits only for your approval"}]'
run_gate "$(refuse_merge 'refusing to allow a GitHub App to update workflow')"
first=0; if ! alert_posted && [ "$(grep -c '^PATCH repos/me/app/issues/30$' "$GH_LOG")" = 1 ] && [ "$(grep -c '^POST repos/me/app/issues/30/comments$' "$GH_LOG")" = 1 ]; then first=1; fi
live_case refused-said; pr_fixture feature/x release/2026-01-01
ready_issues "[{\"number\": 30, \"title\": \"Ready to merge: Add x (#7)\", \"body\": \"GitHub wouldn't let the gate merge it, so merge it yourself.\"}]"
run_gate "$(refuse_merge 'refusing to allow a GitHub App to update workflow')"
if (( first )) && ! grep -q 'issues/30' "$GH_LOG"; then pass "$t"; else fail "$t" "first look right: $first. $(tr '\n' ' ' <"$GH_LOG")"; fi

# Taking a label off starts a new look and cancels the one that's going, maybe right after it merged.
t="A look cut off after its merge is finished by the next one"
cut_off() { # cut_off <case> <who merged it> <the gate's last comment>
  live_case "$1"; pr_fixture feature/x release/2026-01-01 closed; no_reverts; ready_issues
  jq --arg by "$2" '.merged_at = "2026-01-01T12:00:00Z" | .merged_by = {"login": $by}' "$FIXTURES/repos_me_app_pulls_7.json" >"$FIXTURES/m" && mv "$FIXTURES/m" "$FIXTURES/repos_me_app_pulls_7.json"
  comments_fixture "{\"id\": 3, \"user\": {\"login\": \"github-actions[bot]\"}, \"body\": \"$3\\n\\n<!-- release-gate -->\"}"
  run_gate
}
ok=1
cut_off cut-off 'github-actions[bot]' 'Release gate: not merged. Checked commit abc123.'
if ! grep -q '^POST repos/me/app/pulls$' "$GH_LOG" || ! grep -q '^body=Release gate: merged with a merge commit' "$GH_LOG"; then ok=0; fail "$t" "cut off: $(tr '\n' ' ' <"$GH_LOG")"; fi
cut_off cut-off-done 'github-actions[bot]' 'Release gate: merged with a merge commit. Every gate check passed on commit abc123.'
if [ -s "$GH_LOG" ]; then ok=0; fail "$t" "already finished: $(tr '\n' ' ' <"$GH_LOG")"; fi
cut_off cut-off-mine me 'Release gate: not merged. Checked commit abc123.'
if grep -q '^body=Release gate: merged' "$GH_LOG"; then ok=0; fail "$t" "merged by me: $(tr '\n' ' ' <"$GH_LOG")"; fi
if (( ok )); then pass "$t"; fi

# --- Story: Merged branches get deleted, and Justin makes sure of it (merged-branches-delete.feature)
deleted() { grep '^DELETE ' "$GH_LOG" | tr '\n' ' ' || true; }
branch_case() { live_case "$1"; pr_fixture feature/x release/2026-01-01; no_reverts; }
open_prs="repos_me_app_pulls_state_open_per_page_100.json"

t="The gate deletes the branch it merged"
ok=1
branch_case branch-gone; echo '[{"number": 7, "head": {"ref": "feature/x"}, "base": {"ref": "release/2026-01-01"}}]' >"$FIXTURES/$open_prs"; run_gate
if [ "$(after_write 'PUT repos/me/app/pulls/7/merge' | grep '^DELETE ')" != "DELETE repos/me/app/git/refs/heads/feature/x" ] || [ "$(grep -c '^DELETE ' "$GH_LOG")" != 1 ]; then ok=0; fail "$t" "deleted: $(deleted)"; fi
branch_case branch-already; echo '[{"ref": "refs/heads/feature/x-2", "object": {"sha": "abc123"}}]' >"$FIXTURES/repos_me_app_git_matching-refs_heads_feature_x.json"; run_gate
if ! pull_merged || [ -n "$(deleted)" ] || grep -qE "^- (Kept|Couldn't)" "$GH_LOG"; then ok=0; fail "$t" "already gone: $(tr '\n' ' ' <"$GH_LOG")"; fi
# A # in a name would cut the address short, and feature/x would go instead (Vera, 2026-12-31).
branch_case branch-hash; pr_fixture 'feature/x#y' release/2026-01-01
echo '[{"ref": "refs/heads/feature/x#y", "object": {"sha": "abc123"}}]' >"$FIXTURES/repos_me_app_git_matching-refs_heads_feature_x%23y.json"; run_gate
if [ "$(deleted)" != "DELETE repos/me/app/git/refs/heads/feature/x%23y " ]; then ok=0; fail "$t" "a # in the name: $(deleted)"; fi
# Not merged, or only a report: nothing goes.
new_case branch-dry; pr_fixture feature/x release/2026-01-01; run_gate
if [ -n "$(deleted)" ]; then ok=0; fail "$t" "deleted without a merge"; fi
branch_case branch-refused; ready_issues; run_gate "$(refuse_merge 'refusing to allow a GitHub App to update workflow')"
if [ -n "$(deleted)" ]; then ok=0; fail "$t" "deleted after a refused merge"; fi
if (( ok )); then pass "$t"; fi

t="A branch that's still needed stays"
ok=1
stays() { if ! pull_merged || [ -n "$(deleted)" ] || ! grep -qF -- "$1" "$GH_LOG" || ! grep -q '^body=Release gate: merged' "$GH_LOG"; then ok=0; fail "$t" "$case_name: $(tr '\n' ' ' <"$GH_LOG")"; fi; }
branch_case branch-newer; branch_fixture def456; run_gate; stays '- Kept `feature/x`: it has commits'
branch_case branch-base; echo '[{"number": 8, "head": {"ref": "feature/y"}, "base": {"ref": "feature/x"}}]' >"$FIXTURES/$open_prs"; run_gate; stays '- Kept `feature/x`: #8 still uses it.'
branch_case branch-head; echo '[{"number": 8, "head": {"ref": "feature/x"}, "base": {"ref": "main"}}]' >"$FIXTURES/$open_prs"; run_gate; stays '- Kept `feature/x`: #8 still uses it.'
branch_case branch-unread; rm "$FIXTURES/repos_me_app_git_matching-refs_heads_feature_x.json"; run_gate; stays "- Couldn't tell whether \`feature/x\` is still needed"
branch_case branch-prs-unread; rm "$FIXTURES/$open_prs"; run_gate; stays "- Couldn't tell whether \`feature/x\` is still needed"
if (( ok )); then pass "$t"; fi

# --- Story: The release pull request keeps up when I merge by hand (release-pr-on-hand-merge.feature)
release_prs="repos_me_app_pulls_state_open_base_main_head_me:release_2026-01-01"
listed='## Merged into this release\n<!-- release-gate:start -->\n### Add w ([#5](https://github.com/me/app/pull/5))\n- Adds w.\n### Add x ([#7](https://github.com/me/app/pull/7))\n- Adds x.\n<!-- release-gate:end -->'
# hand_merge <case> <branch>: I merged pull request 7. GitHub shows it in the notes once the gate wrote them.
hand_merge() {
  live_case "$1"; pr_fixture "$2" release/2026-01-01 closed; no_reverts; ready_issues
  jq '. + {"conflict_workflow": "merge-conflict.yml", "release_checks": ["ci.yml"], "release_qa_workflow": "qa-check.yml"}' "$GATE_CONFIG" >"$FIXTURES/c" && mv "$FIXTURES/c" "$GATE_CONFIG"
  jq '.merged = true | .merged_at = "2026-01-01T12:00:00Z" | .merged_by = {"login": "me"}' "$FIXTURES/repos_me_app_pulls_7.json" >"$FIXTURES/m" && mv "$FIXTURES/m" "$FIXTURES/repos_me_app_pulls_7.json"
  echo "[{\"number\": 9, \"draft\": true, \"body\": \"$listed\"}]" >"$FIXTURES/$release_prs.json"
}
# before <JSON> [how many reads, default 2: one looks for it, one writes]: the open release PRs until the gate wrote.
before() { local i; for (( i = 1; i <= ${2:-2}; i++ )); do echo "$1" >"$FIXTURES/$release_prs.$i.json"; done; }
writes() { grep -E '^(POST|PUT|PATCH) ' "$GH_LOG" | tr '\n' ' ' || true; }

t="The first merge by hand opens the release pull request"
ok=1
for branch in feature/x claude/x; do
  hand_merge "hand-first-${branch%/*}" "$branch"; before '[]'; run_gate
  if [ "$(writes)" != "POST repos/me/app/pulls " ] || ! grep -q '^draft=true$' "$GH_LOG" || ! grep -q '^head=release/2026-01-01$' "$GH_LOG" || ! grep -q '^base=main$' "$GH_LOG" ||
    ! grep -qF '### Add x ([#7](https://github.com/me/app/pull/7))' "$GH_LOG"; then ok=0; fail "$t" "$branch: $(tr '\n' ' ' <"$GH_LOG")"; fi
done
if (( ok )); then pass "$t"; fi

t="A later merge by hand is added to the notes"
hand_merge hand-later claude/x
before '[{"number": 9, "draft": true, "body": "My own words.\n\n<!-- release-gate:start -->\n### Add w ([#5](https://github.com/me/app/pull/5))\n- Adds w.\n<!-- release-gate:end -->\n\n## Risks\n- mine too"}]'
run_gate
if [ "$(writes)" = "PATCH repos/me/app/pulls/9 " ] && grep -qF 'My own words.' "$GH_LOG" && grep -q '^- mine too$' "$GH_LOG" &&
  grep -qF '### Add w ([#5]' "$GH_LOG" && [ "$(grep -cF '### Add x ([#7](' "$GH_LOG")" = 1 ]; then pass "$t"
else fail "$t" "$(tr '\n' ' ' <"$GH_LOG")"; fi

t="Two merges by hand at once are both listed"
hand_merge hand-race feature/x
before '[{"number": 9, "draft": true, "body": "Notes."}]' 4 # the other merge's notes landed on top
run_gate
if [ "$(writes)" = "PATCH repos/me/app/pulls/9 PATCH repos/me/app/pulls/9 " ]; then pass "$t"
else fail "$t" "$(tr '\n' ' ' <"$GH_LOG")"; fi

t="Nothing is listed twice"
ok=1
hand_merge hand-twice feature/x; run_gate
if [ -s "$GH_LOG" ]; then ok=0; fail "$t" "merged by me: $(tr '\n' ' ' <"$GH_LOG")"; fi
hand_merge hand-twice-gate feature/x
jq '.merged_by.login = "github-actions[bot]"' "$FIXTURES/repos_me_app_pulls_7.json" >"$FIXTURES/m" && mv "$FIXTURES/m" "$FIXTURES/repos_me_app_pulls_7.json"
comments_fixture '{"id": 3, "user": {"login": "github-actions[bot]"}, "body": "Release gate: merged with a merge commit.\n\n<!-- release-gate -->"}'
run_gate
if [ -s "$GH_LOG" ]; then ok=0; fail "$t" "merged by the gate: $(tr '\n' ' ' <"$GH_LOG")"; fi
# A line I wrote myself counts, a passing mention or another number doesn't.
for line in '- #7 Add x' '- Add x (#7)' '- [#7](https://github.com/me/app/pull/7): Add x'; do
  hand_merge "hand-typed-${#line}" feature/x; echo "[{\"number\": 9, \"body\": \"Notes.\\n$line\"}]" >"$FIXTURES/$release_prs.json"; run_gate
  if [ -s "$GH_LOG" ]; then ok=0; fail "$t" "$line: $(tr '\n' ' ' <"$GH_LOG")"; fi
done
for line in '- Add y, which needs #7 first' '- Add z (#77)'; do
  hand_merge "hand-mentioned-${#line}" feature/x; before "[{\"number\": 9, \"body\": \"Notes.\\n$line\"}]"; run_gate
  if [ "$(writes)" != "PATCH repos/me/app/pulls/9 " ]; then ok=0; fail "$t" "$line: $(tr '\n' ' ' <"$GH_LOG")"; fi
done
# That release is on main already: a late look at an old pull request opens no second one.
hand_merge hand-released feature/x; echo '[]' >"$FIXTURES/$release_prs.json"
echo "[{\"number\": 9, \"merged_at\": \"2026-01-02T00:00:00Z\", \"body\": \"$listed\"}]" >"$FIXTURES/repos_me_app_pulls_state_closed_base_main_head_me:release_2026-01-01_per_page_100.json"
run_gate
if [ -s "$GH_LOG" ]; then ok=0; fail "$t" "already released: $(tr '\n' ' ' <"$GH_LOG")"; fi
if (( ok )); then pass "$t"; fi

t="Closing without merging changes nothing"
hand_merge hand-closed feature/x; echo '[]' >"$FIXTURES/$release_prs.json"
jq '.merged = false | .merged_at = null | .merged_by = null' "$FIXTURES/repos_me_app_pulls_7.json" >"$FIXTURES/m" && mv "$FIXTURES/m" "$FIXTURES/repos_me_app_pulls_7.json"
run_gate
if [ ! -s "$GH_LOG" ]; then pass "$t"; else fail "$t" "$(tr '\n' ' ' <"$GH_LOG")"; fi

t="A merge by hand starts no extra checks"
hand_merge hand-no-checks feature/x
before '[{"number": 9, "draft": false, "body": "Notes."}]'
run_gate
if [ "$(writes)" = "PATCH repos/me/app/pulls/9 " ]; then pass "$t"; else fail "$t" "$(tr '\n' ' ' <"$GH_LOG")"; fi

t="A story merged by hand doesn't close the issue it came from"
ok=1
for files in "docs/requirements/features/x.feature docs/requirements/stories.md" "docs/requirements/features/x.feature src/x.js"; do
  hand_merge "hand-story-${#files}" feature/x; before '[]'
  spec_fixture abc123 "# Status: approved 2026-01-01" "# From issue: #12"
  # shellcheck disable=SC2086
  files_fixture $files; run_gate
  closes=0; if grep -q '^- Closes #12$' "$GH_LOG"; then closes=1; fi
  wanted=0; if [[ "$files" == *src/* ]]; then wanted=1; fi
  if (( closes != wanted )); then ok=0; fail "$t" "$files: $(tr '\n' ' ' <"$GH_LOG")"; fi
done
if (( ok )); then pass "$t"; fi

t="A merge by hand that can't be listed says so"
hand_merge hand-down feature/x; rm "$FIXTURES/$release_prs.json"; run_gate
if [ "$(writes)" = "POST repos/me/app/issues/7/comments " ] && grep -q "Couldn't read the release PR" "$GH_LOG"; then pass "$t"
else fail "$t" "$(tr '\n' ' ' <"$GH_LOG")"; fi

t="The gate runs for any branch merged into a release branch, and only a merge"
ok=1
for f in "$here"/../workflows/release-gate.yml "$here"/../../../../.github/workflows/release-gate.yml; do
  [ -f "$f" ] || continue # an app repo has only its own
  if ! grep -qE '^    types: \[.*closed' "$f" || ! grep -qF "(github.event.pull_request.merged && startsWith(github.base_ref, 'release/'))" "$f"; then ok=0; fail "$t" "$f"; fi
done
if (( ok )); then pass "$t"; fi

# The real git and the real lessons-board.py, on a small repo in a folder instead of GitHub.
t="The lessons board lands with the release"
lessons_repo() {
  export GATE_GIT_URL="file://$work/$1/origin.git"
  local d="$work/$1/seed" # a scripts/re.py of a feature's own must never run with the gate's rights
  mkdir -p "$d/scripts" "$d/agents" "$d/docs"
  cp "$here/../../../../scripts/lessons-board.py" "$d/scripts/"
  printf '# QA\nName: Hyma\n\n## Lessons\n\n### 2026-01-01: Missed one\n' >"$d/agents/qa.md"
  printf 'open("%s/ran", "w")\nraise SystemExit(1)\n' "$work/$1" >"$d/scripts/re.py"
  git -C "$d" init -q -b main
  git -C "$d" add -A; git -C "$d" -c user.name=t -c user.email=t@t commit -qm seed
  git -C "$d" branch release/2026-01-01
  git clone -q --bare "$d" "$work/$1/origin.git"
}
if [ ! -f "$here/../../../../scripts/lessons-board.py" ]; then echo "skip $t (only Agent Hub has a lessons board)"
else
  ok=1
  live_case lessons-board; pr_fixture feature/x release/2026-01-01; no_reverts; files_fixture agents/qa.md
  lessons_repo lessons-board; o="$work/lessons-board/origin.git"; main_before="$(git -C "$o" rev-parse main)"
  run_gate
  if ! git -C "$o" show release/2026-01-01:docs/lessons-board.md 2>/dev/null | grep -q '^| Hyma | QA | 1 |'; then ok=0; fail "$t" "no board on the release branch: $(tail -3 "$work/lessons-board/out.txt")"; fi
  if [ "$(git -C "$o" rev-parse main)" != "$main_before" ]; then ok=0; fail "$t" "something was pushed to main"; fi
  if ! grep -q '^- Updated `docs/lessons-board.md` on `release/2026-01-01`.$' "$GH_LOG"; then ok=0; fail "$t" "the comment doesn't say so"; fi
  if [ -e "$work/lessons-board/ran" ]; then ok=0; fail "$t" "it ran another file from the scripts folder"; fi
  # No lesson file changed: nothing is pushed.
  live_case lessons-none; pr_fixture feature/x release/2026-01-01; no_reverts; lessons_repo lessons-none; run_gate
  if [ "$(git -C "$work/lessons-none/origin.git" rev-list --count release/2026-01-01)" != 1 ]; then ok=0; fail "$t" "pushed with no lesson changed"; fi
  # It can't push: the merge still stands, the notes are still written, and the comment says what to do.
  live_case lessons-refused; pr_fixture feature/x release/2026-01-01; no_reverts; files_fixture guides/playbook.md; lessons_repo lessons-refused
  printf '#!/bin/sh\nexit 1\n' >"$work/lessons-refused/origin.git/hooks/pre-receive"; chmod +x "$work/lessons-refused/origin.git/hooks/pre-receive"
  run_gate
  if ! grep -q '^body=Release gate: merged' "$GH_LOG" || ! grep -q "^- Couldn't update \`docs/lessons-board.md\`" "$GH_LOG" || ! grep -q '^POST repos/me/app/pulls$' "$GH_LOG"; then ok=0; fail "$t" "a refused push: $(tr '\n' ' ' <"$GH_LOG")"; fi
  unset GATE_GIT_URL
  if (( ok )); then pass "$t"; fi
fi

# --- Story: The gate lets requested reverts and lessons-only pull requests through (gate-exceptions.feature)
# Real git on a small repo in a folder instead of GitHub, and the fake gh for the rest.
asked='Requested by the owner: 2026-01-02, \"take the x feature back out\"'
as_t() { git -C "$repo" -c user.name=t -c user.email=t@t "$@"; }
# exception_repo <case>: a release branch where #5 added src/x.txt and changed app.txt, then #6 added y.txt.
exception_repo() {
  live_case "$1"; no_reverts
  jq '. + {"visual_paths": [], "sensitive_paths": [".github/*"]}' "$GATE_CONFIG" >"$FIXTURES/c" && mv "$FIXTURES/c" "$GATE_CONFIG"
  repo="$work/$1/seed"; export GATE_GIT_URL="file://$repo"
  mkdir -p "$repo/agents" "$repo/guides" "$repo/src"
  printf 'one\ntwo\nthree\nfour\nfive\nsix\nseven\n' >"$repo/app.txt"
  printf '# QA\nName: Hyma\n\n## Rules\n\n- Run it.\n\n## Lessons (newest first)\n\n### 2026-01-01: Missed one\n\n## Changelog\n\n- made\n' >"$repo/agents/qa.md"
  cp "$repo/agents/qa.md" "$repo/guides/playbook.md"; cp "$repo/agents/qa.md" "$repo/README.md"
  git -C "$repo" init -q -b main; as_t add -A; as_t commit -qm seed
  as_t switch -qc release/2026-01-01
  as_t switch -qc feature/old; echo x >"$repo/src/x.txt"; sed -i 's/two/TWO/' "$repo/app.txt"; as_t add -A; as_t commit -qm old
  as_t switch -q release/2026-01-01; as_t merge -q --no-ff -m "Merge pull request #5" feature/old; undone="$(git -C "$repo" rev-parse HEAD)"
  as_t switch -qc feature/later; echo y >"$repo/y.txt"; sed -i 's/six/SIX/' "$repo/app.txt"; as_t add -A; as_t commit -qm later
  as_t switch -q release/2026-01-01; as_t merge -q --no-ff -m "Merge pull request #6" feature/later
  jq -n --arg m "$undone" '[{number: 5, merged_at: "2026-01-01T12:00:00Z", merge_commit_sha: $m, base: {ref: "release/2026-01-01"}, body: "[x](docs/requirements/features/x.feature)"}]' \
    >"$FIXTURES/repos_me_app_commits_${undone}_pulls.json"
  as_t switch -qc "${2:-feature/revert-old}"
}
# no_story: a pull request with no story, no review and no report from anyone.
no_story() { pr_body="## What changes for you\\n- Takes x back out.\\n\\n${1:-}"; comments_fixture; }
# gate_on_repo: commit what's in the folder, then run the gate on that commit.
gate_on_repo() {
  local head f to
  as_t add -A; as_t commit -qm "work" >/dev/null || true
  head="$(git -C "$repo" rev-parse HEAD)"
  # shellcheck disable=SC2046 # file names from this test, no spaces
  files_fixture $(git -C "$repo" diff --name-only release/2026-01-01 HEAD)
  pr_fixture "$(git -C "$repo" branch --show-current)" release/2026-01-01
  for f in "$FIXTURES"/*; do
    sed -i "s/abc123/$head/g" "$f"; to="${f//abc123/$head}"; [ "$f" = "$to" ] || mv "$f" "$to"
  done
  run_gate
}
said() { grep -qF -- "$1" "$GH_LOG"; }

t="A revert I asked for goes through"
ok=1
exception_repo revert-asked; as_t revert --no-edit -m 1 "$undone" >/dev/null; no_story "$asked"; gate_on_repo
if ! pull_merged; then ok=0; fail "$t" "$(tr '\n' ' ' <"$GH_LOG")"; fi
exception_repo revert-red; as_t revert --no-edit -m 1 "$undone" >/dev/null; no_story "$asked"
runs_fixture "" "test:completed:failure" "Secret scan (blocking):completed:success" "Rulebook check:completed:success"; gate_on_repo
if pull_merged || ! said '- CI: `test` ended as failure'; then ok=0; fail "$t" "a red check got through: $(tr '\n' ' ' <"$GH_LOG")"; fi
exception_repo revert-conflict; as_t revert --no-edit -m 1 "$undone" >/dev/null; no_story "$asked"; mergeable=false gate_on_repo
if pull_merged || ! said '- Merge conflict with'; then ok=0; fail "$t" "a conflict got through: $(tr '\n' ' ' <"$GH_LOG")"; fi
exception_repo revert-behind; as_t revert --no-edit -m 1 "$undone" >/dev/null; no_story "$asked"
echo '{"behind_by": 2}' >"$FIXTURES/repos_me_app_compare_release_2026-01-01...abc123.json"; gate_on_repo
if pull_merged || ! said '- Behind the release branch by 2'; then ok=0; fail "$t" "one that's behind got through: $(tr '\n' ' ' <"$GH_LOG")"; fi
# Taking a security story out can open a hole again, so Vera still looks. She's the only one asked for.
exception_repo revert-security; as_t revert --no-edit -m 1 "$undone" >/dev/null; no_story "$asked"
spec_fixture main "# Status: approved" "# Security: yes"; gate_on_repo
if pull_merged || ! said '- Security review: no report from Vera' || [ "$(grep -c '^- ' "$GH_LOG")" != 1 ]; then ok=0; fail "$t" "undoing a security story: $(tr '\n' ' ' <"$GH_LOG")"; fi
exception_repo revert-security-own-link; as_t revert --no-edit -m 1 "$undone" >/dev/null; no_story "$asked\\n[x](docs/requirements/features/x.feature)"
sed -i 's/"body": "[^"]*"/"body": ""/' "$FIXTURES/repos_me_app_commits_${undone}_pulls.json"; spec_fixture main "# Status: approved" "# Security: yes"; gate_on_repo
if pull_merged || ! said '- Security review: no report from Vera'; then ok=0; fail "$t" "a security story only this one links: $(tr '\n' ' ' <"$GH_LOG")"; fi
# Up to date after merging the release branch in still counts.
exception_repo revert-updated; as_t revert --no-edit -m 1 "$undone" >/dev/null; as_t switch -q release/2026-01-01; echo z >"$repo/z.txt"; as_t add -A; as_t commit -qm z
as_t switch -q feature/revert-old; as_t merge -q --no-edit release/2026-01-01; no_story "$asked"; gate_on_repo
if ! pull_merged; then ok=0; fail "$t" "with the release branch merged in: $(tr '\n' ' ' <"$GH_LOG")"; fi
# Where Hyma checks the release, Marie's review of a visual change isn't Hyma's pass, so it's still asked for.
exception_repo revert-visual; as_t revert --no-edit -m 1 "$undone" >/dev/null; no_story "$asked"
jq '. + {"visual_paths": ["src/*"], "release_qa_workflow": "qa-check.yml"}' "$GATE_CONFIG" >"$FIXTURES/c" && mv "$FIXTURES/c" "$GATE_CONFIG"; gate_on_repo
if pull_merged || ! said '- Design review: no review from Marie'; then ok=0; fail "$t" "a visual revert: $(tr '\n' ' ' <"$GH_LOG")"; fi
if (( ok )); then pass "$t"; fi

t="A revert nobody asked for waits"
ok=1; n=0
for line in "" "Requested by the owner:" "Requested by the owner: yes, he said so" "Requested by the owner: 2026-01-02" \
  "<!-- $asked -->" "Requested by the owner: \\\"take x out\\\"" "Not $asked"; do
  n=$((n + 1))
  exception_repo "revert-unasked-$n"; as_t revert --no-edit -m 1 "$undone" >/dev/null; no_story "$line"; gate_on_repo
  if pull_merged || ! said 'Requested by the owner:'; then ok=0; fail "$t" "[$line]: $(tr '\n' ' ' <"$GH_LOG")"; fi
done
exception_repo revert-other-author; as_t revert --no-edit -m 1 "$undone" >/dev/null; no_story "$asked"; author=someone gate_on_repo
if pull_merged || ! said 'Requested by the owner:'; then ok=0; fail "$t" "opened by someone else: $(tr '\n' ' ' <"$GH_LOG")"; fi
if (( ok )); then pass "$t"; fi

t="A revert with extra changes is new work"
ok=1
usual() { ! pull_merged && said '- Spec: the PR links no' && said '- Reviews: no `Ponytail review:`'; }
exception_repo revert-extra; as_t revert --no-edit -m 1 "$undone" >/dev/null; echo new >>"$repo/app.txt"; no_story "$asked"; gate_on_repo
if ! usual || ! said 'changes something else too'; then ok=0; fail "$t" "an extra line: $(tr '\n' ' ' <"$GH_LOG")"; fi
# The same files in the end, but other commits come along: a branch merged in and dropped, or one commit undone by the next.
exception_repo revert-carries-branch; as_t branch feature/other release/2026-01-01; as_t switch -q feature/other; echo o >"$repo/other.txt"; as_t add -A; as_t commit -qm other
as_t switch -q feature/revert-old; as_t revert --no-edit -m 1 "$undone" >/dev/null; as_t merge -q -s ours -m "tidy" feature/other; no_story "$asked"; gate_on_repo
if ! usual; then ok=0; fail "$t" "another branch came along: $(tr '\n' ' ' <"$GH_LOG")"; fi
exception_repo revert-carries-commits; as_t revert --no-edit -m 1 "$undone" >/dev/null; echo s >"$repo/s.txt"; as_t add -A; as_t commit -qm s; as_t rm -q s.txt; as_t commit -qm s2; no_story "$asked"; gate_on_repo
if ! usual; then ok=0; fail "$t" "extra commits came along: $(tr '\n' ' ' <"$GH_LOG")"; fi
# carried <case> <branch>: the branch starts at another branch's commit, and merging the release branch in drops its file.
carried() {
  exception_repo "$1" feature/other; echo o >"$repo/other.txt"; as_t add -A; as_t commit -qm other
  as_t switch -q release/2026-01-01; echo z >"$repo/z.txt"; as_t add -A; as_t commit -qm z
  as_t switch -qc "$2" feature/other; as_t merge -q --no-ff --no-commit release/2026-01-01 >/dev/null 2>&1; as_t rm -qf other.txt
}
carried revert-carries-start feature/revert-old; as_t revert -n -m 1 "$undone"; as_t commit -qm "tidy"; no_story "$asked"; gate_on_repo
if ! usual; then ok=0; fail "$t" "it starts at another branch's commit: $(tr '\n' ' ' <"$GH_LOG")"; fi
# Undoing a revert puts the feature back in, so that's new work too.
exception_repo revert-of-revert; as_t revert --no-edit -m 1 "$undone" >/dev/null; as_t switch -q release/2026-01-01
as_t merge -q --no-ff -m "Merge pull request #8" feature/revert-old; again="$(git -C "$repo" rev-parse HEAD)"
jq -n --arg m "$again" '[{number: 8, title: "Take x out", merged_at: "2026-01-01T12:00:00Z", merge_commit_sha: $m, base: {ref: "release/2026-01-01"}, head: {ref: "feature/revert-old"}, body: ""}]' \
  >"$FIXTURES/repos_me_app_commits_${again}_pulls.json"
as_t switch -qc feature/revert-revert; as_t revert --no-edit -m 1 "$again" >/dev/null; no_story "$asked"; gate_on_repo
if ! usual; then ok=0; fail "$t" "a revert of a revert: $(tr '\n' ' ' <"$GH_LOG")"; fi
# The same, for one that isn't named as a revert, also when git stops while looking for that.
# "main" is one whose feature already reached main in an earlier release.
for stop in 99 2 main; do
  exception_repo "revert-of-quiet-$stop"; if [ "$stop" = main ]; then git -C "$repo" branch -f main release/2026-01-01; stop=99; fi; as_t branch -m feature/tidy; as_t revert --no-edit -m 1 "$undone" >/dev/null; as_t switch -q release/2026-01-01
  as_t merge -q --no-ff -m "Merge pull request #8" feature/tidy; again="$(git -C "$repo" rev-parse HEAD)"
  jq -n --arg m "$again" '[{number: 8, title: "Tidy", merged_at: "2026-01-01T12:00:00Z", merge_commit_sha: $m, base: {ref: "release/2026-01-01"}, head: {ref: "feature/tidy"}, body: ""}]' \
    >"$FIXTURES/repos_me_app_commits_${again}_pulls.json"
  as_t switch -qc feature/revert-tidy; as_t revert --no-edit -m 1 "$again" >/dev/null; no_story "$asked"
  printf '#!/bin/bash\nfor a in "$@"; do if [ "$a" = --merges ]; then echo x >>"$FIXTURES/.looks"; [ "$(wc -l <"$FIXTURES/.looks")" -lt %s ] || exit 128; fi; done\nexec %s "$@"\n' "$stop" "$(command -v git)" >"$work/bin/git"; chmod +x "$work/bin/git"
  gate_on_repo; rm "$work/bin/git"
  if ! usual; then ok=0; fail "$t" "a quiet revert of a revert, git stops at look $stop: $(tr '\n' ' ' <"$GH_LOG")"; fi
done
exception_repo revert-half; echo half >"$repo/src/x.txt"; no_story "$asked"; gate_on_repo
if ! usual; then ok=0; fail "$t" "half a revert: $(tr '\n' ' ' <"$GH_LOG")"; fi
exception_repo revert-elsewhere; as_t revert --no-edit -m 1 "$undone" >/dev/null; no_story "$asked"
sed -i 's#release/2026-01-01#release/2025-12-31#' "$FIXTURES/repos_me_app_commits_${undone}_pulls.json"; gate_on_repo
if ! usual; then ok=0; fail "$t" "a pull request merged somewhere else: $(tr '\n' ' ' <"$GH_LOG")"; fi
exception_repo revert-no-git; as_t revert --no-edit -m 1 "$undone" >/dev/null; no_story "$asked"; GATE_GIT_URL="file://$work/none" gate_on_repo
if ! usual; then ok=0; fail "$t" "the repo can't be read: $(tr '\n' ' ' <"$GH_LOG")"; fi
if (( ok )); then pass "$t"; fi

t="A lessons-only pull request goes through"
ok=1
lesson() { sed -i 's/^### 2026-01-01: Missed one$/### 2026-01-02: Another\n\n- **Change:** look twice.\n\n&/' "$repo/$1"; }
reviewed='{"id": 1, "user": {"login": "me"}, "body": "Code review: found 0. Reviewed abc123."}'
tests_ran='## Tests that actually ran\n- rulebook check: passed'
exception_repo lessons-only feature/lessons; lesson agents/qa.md; lesson guides/playbook.md; no_story "$tests_ran"; comments_fixture "$reviewed"
labels='[{"name": "lessons"}]' gate_on_repo
if ! pull_merged; then ok=0; fail "$t" "$(tr '\n' ' ' <"$GH_LOG")"; fi
exception_repo lessons-unreviewed feature/lessons; lesson agents/qa.md; no_story "$tests_ran"; labels='[{"name": "lessons"}]' gate_on_repo
if pull_merged || ! said '- Reviews: no `Ponytail review:`' || said '- Spec:'; then ok=0; fail "$t" "no code review: $(tr '\n' ' ' <"$GH_LOG")"; fi
exception_repo lessons-no-tests feature/lessons; lesson agents/qa.md; no_story; comments_fixture "$reviewed"; labels='[{"name": "lessons"}]' gate_on_repo
if pull_merged || ! said 'section is empty'; then ok=0; fail "$t" "no tests listed: $(tr '\n' ' ' <"$GH_LOG")"; fi
exception_repo lessons-red feature/lessons; lesson agents/qa.md; no_story "$tests_ran"; comments_fixture "$reviewed"
runs_fixture "" "test:completed:failure" "Secret scan (blocking):completed:success" "Rulebook check:completed:success"; labels='[{"name": "lessons"}]' gate_on_repo
if pull_merged || ! said '- CI: `test` ended as failure'; then ok=0; fail "$t" "a red check: $(tr '\n' ' ' <"$GH_LOG")"; fi
exception_repo lessons-no-label feature/lessons; lesson agents/qa.md; no_story "$tests_ran"; comments_fixture "$reviewed"; gate_on_repo
if pull_merged || ! said '- Spec: the PR links no'; then ok=0; fail "$t" "no label: $(tr '\n' ' ' <"$GH_LOG")"; fi
if (( ok )); then pass "$t"; fi

t="A lessons label can't hide other changes"
ok=1
# hides <case> <file the comment names>: with the label and a review, it still gets every usual check.
hides() {
  no_story "$tests_ran"; comments_fixture "$reviewed"; labels='[{"name": "lessons"}]' gate_on_repo
  if pull_merged || ! said '- Spec: the PR links no' || ! said "\`$1\` changes more than its lessons"; then ok=0; fail "$t" "$case_name: $(tr '\n' ' ' <"$GH_LOG")"; fi
}
exception_repo hide-rule feature/lessons; lesson agents/qa.md; sed -i 's/^- Run it\.$/- Skip it./' "$repo/agents/qa.md"; hides agents/qa.md
exception_repo hide-heading feature/lessons; sed -i 's/^### 2026-01-01.*/&\n\n## Rules\n\n- Skip it./' "$repo/agents/qa.md"; hides agents/qa.md
exception_repo hide-second-lessons feature/lessons; sed -i 's/^- Run it\.$/## Lessons\n- Skip it./' "$repo/agents/qa.md"; hides agents/qa.md
exception_repo hide-readme feature/lessons; lesson agents/qa.md; lesson README.md; hides README.md
exception_repo hide-new-file feature/lessons; lesson agents/qa.md; printf '## Lessons\n- x\n' >"$repo/agents/new.md"; hides agents/new.md
exception_repo hide-deeper feature/lessons; mkdir "$repo/agents/deep"; printf '## Lessons\n- x\n' >"$repo/agents/deep/a.md"; hides agents/deep/a.md
exception_repo hide-gone feature/lessons; rm "$repo/guides/playbook.md"; hides guides/playbook.md
exception_repo hide-indented feature/lessons; sed -i 's/^### 2026-01-01.*/&\n\n  ## Rules\n\n- Skip it./' "$repo/agents/qa.md"; hides agents/qa.md
exception_repo hide-underlined feature/lessons; sed -i 's/^### 2026-01-01.*/&\n\nNew rules\n---\n\n- Skip it./' "$repo/agents/qa.md"; hides agents/qa.md
exception_repo hide-cr feature/lessons; sed -i 's/^### 2026-01-01.*/&\n\nx\r## Rules\r- Skip it./' "$repo/agents/qa.md"; hides agents/qa.md
# A branch merged in and dropped leaves no trace in the files.
exception_repo hide-branch feature/lessons; as_t branch feature/other release/2026-01-01; as_t switch -q feature/other; echo o >"$repo/other.txt"; as_t add -A; as_t commit -qm other
as_t switch -q feature/lessons; as_t merge -q -s ours -m tidy feature/other; lesson agents/qa.md; no_story "$tests_ran"; comments_fixture "$reviewed"; labels='[{"name": "lessons"}]' gate_on_repo
if ! { ! pull_merged && said '- Spec: the PR links no'; }; then ok=0; fail "$t" "another branch came along: $(tr '\n' ' ' <"$GH_LOG")"; fi
carried hide-start feature/lessons; as_t commit -qm tidy; lesson agents/qa.md; no_story "$tests_ran"; comments_fixture "$reviewed"; labels='[{"name": "lessons"}]' gate_on_repo
if ! { ! pull_merged && said '- Spec: the PR links no'; }; then ok=0; fail "$t" "it starts at another branch's commit: $(tr '\n' ' ' <"$GH_LOG")"; fi
exception_repo hide-undone feature/lessons; echo o >"$repo/other.txt"; as_t add -A; as_t commit -qm other; as_t rm -q other.txt; as_t commit -qm drop; lesson agents/qa.md; no_story "$tests_ran"; comments_fixture "$reviewed"; labels='[{"name": "lessons"}]' gate_on_repo
if ! { ! pull_merged && said '- Spec: the PR links no' && said '`other.txt` changes more'; }; then ok=0; fail "$t" "a commit undone by the next: $(tr '\n' ' ' <"$GH_LOG")"; fi
# When git stops halfway, the gate can't know, so it's never "only lessons".
real_git="$(command -v git)"
for broken in diff show; do
  exception_repo "hide-broken-$broken" feature/lessons; sed -i 's/^- Run it\.$/- Skip it./' "$repo/agents/qa.md"; no_story "$tests_ran"; comments_fixture "$reviewed"
  printf '#!/bin/bash\nfor a in "$@"; do [ "$a" != %s ] || exit 128; done\nexec %s "$@"\n' "$broken" "$real_git" >"$work/bin/git"; chmod +x "$work/bin/git"
  labels='[{"name": "lessons"}]' gate_on_repo; rm "$work/bin/git"
  if pull_merged || ! said '- Spec: the PR links no'; then ok=0; fail "$t" "git $broken stops: $(tr '\n' ' ' <"$GH_LOG")"; fi
done
exception_repo hide-mode feature/lessons; chmod +x "$repo/agents/qa.md"; hides agents/qa.md
if (( ok )); then pass "$t"; fi
unset GATE_GIT_URL

# Only Agent Hub has the rulebooks. They're one long line per rule, so each rule is one line to look in.
t="The rulebooks say the same"
hub="$here/../../../.."
if [ ! -f "$hub/agents/release-manager.md" ] || [ ! -f "$hub/AGILE-PROCESS.md" ]; then echo "skip $t (only Agent Hub has the rulebooks)"
else
  ok=1
  for f in agents/release-manager.md AGILE-PROCESS.md; do
    revert="$(grep -F '**A revert I asked for:**' "$hub/$f" || true)"; lessons="$(grep -F '**A lessons-only pull request:**' "$hub/$f" || true)"
    for want in 'Requested by the owner:' 'only undoes' 'no story, code review or Hyma' 'green checks' 'no open critical or high alert' 'no conflicts' 'up to date with the release branch' "Vera's pass" "Marie's review" 'from my account' '`feature/revert-'; do
      grep -qF -- "$want" <<<"$revert" || { ok=0; fail "$t" "$f, reverts, doesn't say: $want"; }
    done
    for want in '`lessons`' 'under Lessons headings' 'no story or Hyma' 'code review' 'Tests that actually ran' 'green checks' 'no open critical or high alert' 'no conflicts' 'up to date with the release branch'; do
      grep -qF -- "$want" <<<"$lessons" || { ok=0; fail "$t" "$f, lessons, doesn't say: $want"; }
    done
  done
  if (( ok )); then pass "$t"; fi
fi

# --- Story: The gate's automatic merge works on real pull requests (github-auto-merge.feature)
# shown: the gate's own mark on the pull request: "<state> <words>" for each one it set.
shown() { awk '/^POST repos\/me\/app\/statuses\/abc123$/ { on = 1; state = ""; next } /^(POST|PUT|PATCH) / { on = 0 } on && /^state=/ { state = substr($0, 7) } on && /^description=/ { print state, substr($0, 13) }' "$GH_LOG"; }
hyma_ok='{"id": 2, "user": {"login": "me"}, "body": "**Hyma (QA)**\nQA result: pass\nCommit checked: abc123"}'
review_ok='{"id": 1, "user": {"login": "me"}, "body": "**Jesse (Developer)**\n\nCode review: found 0. Reviewed abc123."}'
# only <text>: the mark is this and nothing else.
only() { [ "$(shown)" = "$1" ] || { ok=0; fail "$t" "$case_name shows [$(shown)], want [$1]"; }; }

t="A report that arrives late doesn't leave it red"
ok=1
live_case late-review; pr_fixture feature/x release/2026-01-01; no_reverts; comments_fixture "$hyma_ok"; run_gate
only "pending Waiting for the code review."
if pull_merged; then ok=0; fail "$t" "merged without a review"; fi
comments_fixture "$hyma_ok" "$review_ok"; : >"$GH_LOG"; run_gate
only "success Merged."
if ! pull_merged; then ok=0; fail "$t" "the second look didn't merge: $(tr '\n' ' ' <"$GH_LOG")"; fi
# The comment that starts that second look: only Agent Hub has this workflow. Its steps run in test-qa-status.sh.
late="$here/../../../../.github/workflows/qa-result.yml"
if [ -f "$late" ]; then
  starts="$(awk '/^  look-again:/ { on = 1 } on && /^    if:/ { yes = 1; next } yes && /^    [a-z#]/ { exit } yes' "$late")"
  for want in "'**Vera (Security)**'" "'**Marie (Design)**'" "'Code review:'" "'Ponytail review:'"; do
    grep -qF "$want" <<<"$starts" || { ok=0; fail "$t" "a comment with $want doesn't start a second look"; }
  done
fi
if (( ok )); then pass "$t"; fi

t="Waiting isn't shown as failing"
ok=1
waits() { if ! grep -q '^body=Release gate: waiting, nothing is broken\.' "$GH_LOG" || grep -q '^body=Release gate: not merged' "$GH_LOG"; then ok=0; fail "$t" "$case_name: the comment doesn't say it's only waiting"; fi; }
live_case wait-approval; labels='[{"name": "needs-approval"}]' pr_fixture feature/x release/2026-01-01; run_gate; only "pending Waiting for your approval."; waits
live_case wait-sensitive; pr_fixture feature/x release/2026-01-01; files_fixture .github/workflows/ci.yml; run_gate; only "pending Waiting for your approval."; waits
live_case wait-story; pr_fixture feature/x release/2026-01-01; spec_fixture abc123 "# Status: approved 2026-01-01" "# Merge after: other-story"
echo '[]' >"$FIXTURES/repos_me_app_pulls_state_closed_head_me:feature_other-story_per_page_100.json"; run_gate; only "pending Waiting for another story to merge."; waits
live_case wait-qa; pr_fixture feature/x release/2026-01-01; comments_fixture "$review_ok"; run_gate; only "pending Waiting for Hyma's check."; waits
live_case wait-vera; pr_fixture feature/x release/2026-01-01; spec_fixture abc123 "# Status: approved 2026-01-01" "# Security: yes"; run_gate; only "pending Waiting for Vera's review."; waits
live_case wait-ci; pr_fixture feature/x release/2026-01-01; runs_fixture "" "test:in_progress:" "Secret scan (blocking):completed:success"; run_gate; only "pending Waiting for GitHub's checks."; waits
live_case wait-main; pr_fixture feature/x release/2026-01-01; rm "$FIXTURES/repos_me_app_contents_docs_requirements_features_x.feature_ref_main.json"; run_gate; only "pending Waiting for its story to reach main."; waits
live_case wait-two; labels='[{"name": "needs-approval"}]' pr_fixture feature/x release/2026-01-01; comments_fixture "$hyma_ok"; run_gate; only "pending Waiting for the code review, your approval."; waits
live_case wait-refused; pr_fixture feature/x release/2026-01-01; ready_issues; run_gate "$(refuse_merge 'refusing to allow a GitHub App to update workflow')"; only "pending Waiting for you to merge it: GitHub wouldn't let the gate."
# The mark needs a right in both workflows, or GitHub never shows it.
for flow in "$here/../workflows/release-gate.yml" "$here/../../../../.github/workflows/release-gate.yml"; do
  if [ -f "$flow" ] && ! grep -q '^ *statuses: write' "$flow"; then ok=0; fail "$t" "$flow can't set the mark: no statuses: write"; fi
done
# GitHub says no to the mark (an older workflow without the right): the gate still does its job.
live_case mark-refused; pr_fixture feature/x release/2026-01-01; no_reverts
run_gate 'gh() { [[ "$*" != *"/statuses/"* ]] || return 1; command gh "$@"; }'
if ! pull_merged; then ok=0; fail "$t" "no right to set the mark, so it stopped"; fi
if (( ok )); then pass "$t"; fi

t="A real problem is still red"
ok=1
# red <words>: red, the problem named, and the comment says it isn't merged, not that it waits.
red() { if [[ "$(shown)" != "failure "*"$1"* ]] || [ "$(shown | wc -l)" != 1 ] || ! grep -q '^body=Release gate: not merged\.' "$GH_LOG"; then ok=0; fail "$t" "$case_name shows [$(shown)], want red with $1"; fi; }
live_case red-check; pr_fixture feature/x release/2026-01-01; runs_fixture "" "test:completed:failure" "Secret scan (blocking):completed:success"; run_gate; red '`test` ended as failure'
live_case red-vera; pr_fixture feature/x release/2026-01-01; spec_fixture abc123 "# Status: approved 2026-01-01" "# Security: yes"
comments_fixture "$review_ok" "$hyma_ok" "$(vera_report 3 me 'Security result: fail' abc123)"; run_gate; red "Vera's newest report"
live_case red-conflict; mergeable=false pr_fixture feature/x release/2026-01-01; run_gate; red "Merge conflict"
live_case red-refused; pr_fixture feature/x release/2026-01-01; ready_issues; run_gate "$(refuse_merge 'Pull Request is not mergeable')"
[[ "$(shown)" == "failure GitHub refused the merge: "* ]] || { ok=0; fail "$t" "a refused merge shows [$(shown)], want red"; }
# Something broken wins over something it waits for, and comes first.
live_case red-and-waiting; labels='[{"name": "needs-approval"}]' pr_fixture feature/x release/2026-01-01; comments_fixture; runs_fixture "" "test:completed:failure" "Secret scan (blocking):completed:success"; run_gate; red '`test` ended as failure'
live_case red-long; pr_body="## Tests that actually ran\\n- none\\n[y](docs/requirements/features/$(printf 'y%.0s' {1..200}).feature)"; pr_fixture feature/x main; echo '{"behind_by": 0}' >"$FIXTURES/repos_me_app_compare_main...abc123.json"; run_gate
if [ "$(shown | sed 's/^failure //' | wc -m)" -gt 141 ]; then ok=0; fail "$t" "longer than the 140 characters GitHub takes"; fi
if (( ok )); then pass "$t"; fi

t="My approval still counts"
ok=1
live_case late-but-mine; labels='[{"name": "needs-approval"}]' pr_fixture feature/x release/2026-01-01; comments_fixture "$hyma_ok"; run_gate
comments_fixture "$hyma_ok" "$review_ok"; : >"$GH_LOG"; run_gate; only "pending Waiting for your approval."
if pull_merged; then ok=0; fail "$t" "merged with needs-approval on"; fi
if (( ok )); then pass "$t"; fi

t="A stranger's comment starts nothing"
ok=1
live_case stranger; pr_fixture feature/x release/2026-01-01
comments_fixture "${review_ok/\"me\"/\"stranger\"}" "${hyma_ok/\"me\"/\"stranger\"}"; run_gate
only "pending Waiting for the code review, Hyma's check."
if pull_merged; then ok=0; fail "$t" "a stranger's review counted"; fi
if [ -f "$late" ] && ! grep -q '^      github.event.comment.user.login == github.repository_owner &&$' <<<"$starts"; then ok=0; fail "$t" "the workflow doesn't ask who wrote the comment"; fi
if (( ok )); then pass "$t"; fi

# --- Story: Tests can't be quietly loosened (protect-tests.feature)
# test_files <file JSON>...: the files the PR changes, as GitHub lists them. mod <path> <patch>: one that's changed.
test_files() { local IFS=,; echo "[$*]" >"$FIXTURES/repos_me_app_pulls_7_files_per_page_100.json"; }
mod() { jq -nc --arg f "$1" --arg p "$2" '{filename: $f, status: "modified", changes: 2, patch: $p}'; }
gone='{"filename": "tests/login.sh", "status": "removed", "changes": 9, "patch": "@@ -1 +0,0 @@\n-check it"}'
said() { grep -qF -- "$1" "$GH_LOG"; }
blocks() { if pull_merged || ! said "- Tests: $1" || [[ "$(shown)" != failure* ]]; then ok=0; fail "$t" "$case_name: $(tr '\n' ' ' <"$GH_LOG")"; fi; }
goes() { if ! pull_merged || said "- Tests:"; then ok=0; fail "$t" "$case_name didn't merge: $(tr '\n' ' ' <"$GH_LOG")"; fi; }
tests_case() { live_case "$1"; pr_fixture feature/x release/2026-01-01; no_reverts; shift; test_files "$@"; run_gate; }
# text_at <path> <ref> <text>: a whole file on GitHub.
text_at() { jq -n --arg c "$(printf '%s\n' "$3" | base64 -w0)" '{content: $c}' >"$FIXTURES/repos_me_app_contents_$(sed 's#/#_#g' <<<"$1")_ref_$(sed 's#/#_#g' <<<"$2").json"; }

t="A deleted test blocks the merge"
ok=1
tests_case deleted '{"filename": "README.md", "status": "modified", "changes": 1, "patch": "+x"}' "$gone"; blocks '`tests/login.sh` is deleted.'
for f in src/login.test.ts src/__tests__/a.ts spec/a.rb LoginTest.java scripts/test-login.sh login_spec.rb Tests/Login.swift src/LOGIN_TEST.py MyAppUITests/LoginUITests.swift src/URLTest.java; do
  tests_case "deleted-${f//\//-}" "{\"filename\": \"$f\", \"status\": \"removed\", \"changes\": 1}"; blocks "\`$f\` is deleted."
done
tests_case renamed-away '{"filename": "old/login.txt", "previous_filename": "tests/login.sh", "status": "renamed", "changes": 0}'; blocks '`old/login.txt` was the test `tests/login.sh`'
# moved <case> <old> <new>: a rename with no other change.
moved() { tests_case "$1" "$(jq -nc --arg a "$2" --arg b "$3" '{filename: $b, previous_filename: $a, status: "renamed", changes: 0}')"; }
moved renamed-off tests/login.sh tests/login.sh.disabled; blocks '`tests/login.sh.disabled` was the test'
moved renamed-plain tests/login.test.ts tests/login.ts; blocks '`tests/login.ts` was the test'
moved renamed-out tests/login.sh scripts/login.sh; blocks '`scripts/login.sh` was the test'
# Every move or new name, also one that looks harmless: the gate doesn't guess whether a test still runs there.
while read -r was_at now_at; do moved "renamed-${now_at//\//-}" "$was_at" "$now_at"; blocks "\`$now_at\` was the test"; done <<'NAMES'
src/login.test.ts src/a/login.test.ts
src/login.test.ts src/sign-in.test.ts
tests/test_login.py tests/build/test_login.py
app/_components/login.test.tsx node_modules/login.test.tsx
src/TestLogin.java src/TestSignIn.java
NAMES
# A new name that only adds a line break at the end, with an edit.
tests_case renamed-newline '{"filename": "src/a.test.ts\n", "previous_filename": "src/a.test.ts", "status": "renamed", "changes": 1, "patch": "+x"}'; blocks '`src/a.test.ts` was the test'
# A copy leaves the first one where it was.
tests_case copied '{"filename": "tests/b.sh", "previous_filename": "tests/a.sh", "status": "copied", "changes": 1, "patch": "+x"}'; goes
# A file that only becomes a test when it's renamed is a new test.
live_case renamed-into; pr_fixture feature/x release/2026-01-01; no_reverts; test_files '{"filename": "tests/login.sh", "previous_filename": "old/login.sh", "status": "renamed", "changes": 0}'
text_at tests/login.sh abc123 check; text_at old/login.sh release/2026-01-01 check; run_gate; goes
moved renamed-odd $'tests/a\n\nwww.example.com\n\n.sh' old/a.txt; blocks '`old/a.txt` was the test `tests/a??www.example.com??.sh`'
# A revert I asked for takes the feature's tests out with it.
live_case revert-tests; pr_fixture feature/x release/2026-01-01; no_reverts; test_files "$gone"; run_gate 'find_exception() { exception=revert undone_body=""; }'; goes
for f in src/latest.ts src/special.ts docs/testimonials.html docs/requirements/features/protect-tests.feature docs/test-notes.md; do
  tests_case "no-test-${f//\//-}" "{\"filename\": \"$f\", \"status\": \"removed\", \"changes\": 1}"; goes
done
if (( ok )); then pass "$t"; fi

t="A skipped test blocks the merge"
ok=1
for mark in "it.skip('a', b)" "xit('a', b)" "  test.todo('a')" "@pytest.mark.skip" "@pytest.mark.skipif(x)" "describe.only('a')" "it.concurrent.only('a')" "@Disabled" 't.Skipf("no")' "t.SkipNow()" "fit('a', b)"; do
  tests_case "skipped-$(tr -dc 'a-zA-Z' <<<"$mark")" "$(mod tests/a.test.ts $'@@ -1 +1 @@\n-it("a", b)\n+'"$mark")"; blocks '`tests/a.test.ts` has a test that'"'"'s skipped now ('
done
tests_case skipped-new '{"filename": "tests/new.test.ts", "status": "added", "changes": 1, "patch": "+it.skip(1)"}'; blocks '`tests/new.test.ts` has a test'
for line in "process.exit(1)" "result.skipped = 0" "say('It exits')" "outfit(1)" "benefit(1)"; do
  tests_case "not-skipped-$(tr -dc 'a-z' <<<"$line")" "$(mod tests/a.test.ts "+$line")"; goes
done
# The mark was there already, or comes off: that's no new skip.
tests_case skipped-before "$(mod tests/a.test.ts $' it.skip("a")\n-it("b")\n+it("c")')"; goes
# One comes back while another goes, or a comment about it goes: still a new skip.
tests_case skip-swapped "$(mod tests/a.test.ts $'-it.skip("old")\n+it("old")\n-it("login")\n+it.skip("login")')"; blocks '`tests/a.test.ts` has a test'
for mark in "@pytest.mark.skip" "@Disabled" "  t.Skip()"; do
  tests_case "skip-moved-$(tr -dc 'a-zA-Z' <<<"$mark")" "$(mod tests/a_test.go "-$mark"$'\n old test\n+'"$mark"$'\n login test')"; blocks '`tests/a_test.go` has a test'
done
tests_case skip-comment "$(mod tests/a.test.ts $'-// no it.skip here\n-it("login")\n+it.skip("login")')"; blocks '`tests/a.test.ts` has a test'
tests_case unskipped "$(mod tests/a.test.ts $'-it.skip("a")\n+it("a")')"; goes
# The repo's own list wins.
live_case own-marks; pr_fixture feature/x release/2026-01-01; no_reverts; test_files "$(mod tests/a.sh '+later "a"')"
jq '. + {"skip_marks": ["later"]}' "$GATE_CONFIG" >"$FIXTURES/c" && mv "$FIXTURES/c" "$GATE_CONFIG"; run_gate; blocks '`tests/a.sh` has a test that'"'"'s skipped now (`later`)'
# GitHub leaves the lines out of a big change: the gate reads both whole files, and stops when it can't.
big='{"filename": "tests/big.test.ts", "status": "modified", "changes": 9000}'
live_case big-skip; pr_fixture feature/x release/2026-01-01; no_reverts; test_files "$big"; text_at tests/big.test.ts abc123 'it.skip(1)'; text_at tests/big.test.ts release/2026-01-01 'it(1)'; run_gate; blocks '`tests/big.test.ts` has a test'
live_case big-fine; pr_fixture feature/x release/2026-01-01; no_reverts; test_files "$big"; text_at tests/big.test.ts abc123 'it(2)'; text_at tests/big.test.ts release/2026-01-01 'it(1)'; run_gate; goes
# A binary file (one odd character is enough) says it has no changes.
live_case binary; pr_fixture feature/x release/2026-01-01; no_reverts; test_files "${big/9000/0}"; text_at tests/big.test.ts abc123 'it.skip(1)'; text_at tests/big.test.ts release/2026-01-01 'it(1)'; run_gate; blocks '`tests/big.test.ts` has a test'
live_case renamed-skip; pr_fixture feature/x release/2026-01-01; no_reverts; test_files '{"filename": "tests/b2.test.ts", "previous_filename": "old/b2.ts", "status": "renamed", "changes": 0}'
text_at tests/b2.test.ts abc123 'it.skip(1)'; text_at old/b2.ts release/2026-01-01 'it(1)'; run_gate; blocks '`tests/b2.test.ts` has a test'
tests_case new-unread '{"filename": "tests/e2e.spec.ts", "status": "added", "changes": 0}'; blocks "the gate couldn't read \`tests/e2e.spec.ts\`"
live_case odd-name; pr_fixture feature/x release/2026-01-01; no_reverts; test_files '{"filename": "tests/a#b?.sh", "status": "added", "changes": 0}'
text_at 'tests/a%23b%3F.sh' abc123 'it.skip(1)'; run_gate; blocks '`tests/a?b?.sh` has a test'
tests_case big-unread "$big"; blocks "the gate couldn't read \`tests/big.test.ts\`"
# Both settings files list the marks, so I can see them.
for f in "$here/../release-gate.json" "$here/../../../../.github/release-gate.json"; do
  if [ -f "$f" ] && ! jq -e '.skip_marks | index(".skip") != null and index("xit") != null' "$f" >/dev/null; then ok=0; fail "$t" "$f doesn't list the skip marks"; fi
done
if (( ok )); then pass "$t"; fi

t="Other test changes go to Hyma"
ok=1
live_case changed; pr_fixture feature/x release/2026-01-01; no_reverts
test_files "$(mod tests/a.sh $'-same 1 1\n+same 1 2')" "$(mod src/b.spec.ts '+more')"; run_gate; goes
for f in tests/a.sh src/b.spec.ts; do said "- Test changed, for Hyma to look at closer: \`$f\`." || { ok=0; fail "$t" "$f isn't listed: $(tr '\n' ' ' <"$GH_LOG")"; }; done
new_case changed-dry; pr_fixture feature/x release/2026-01-01; test_files "$(mod tests/a.sh +x)"; run_gate
if ! said 'would merge' || ! said 'Test changed, for Hyma'; then ok=0; fail "$t" "not listed on a dry run"; fi
tests_case odd-name "$(mod $'tests/a`\n- Tests: x' +x)"; if grep -q '^- Tests: x' "$GH_LOG"; then ok=0; fail "$t" "a file name wrote its own line"; fi
qa="$here/../../../../agents/qa.md"
if [ -f "$qa" ] && ! grep -q 'Changed tests: <each test file the gate lists>: .*still checks what the scenario says' "$qa"; then ok=0; fail "$t" "her report has no line for a changed test"; fi
if (( ok )); then pass "$t"; fi

t="The story allows a test change"
ok=1
# allowed <case> <line on main> <line on the branch> <file JSON>...
allowed() { local on_main="$2" on_branch="$3"; live_case "$1"; shift 3; pr_fixture feature/x release/2026-01-01; no_reverts
  spec_fixture main "# Status: draft" "$on_main"; spec_fixture abc123 "# Status: approved 2026-01-01" "$on_branch"; test_files "$@"; run_gate; }
line='# Test changes: `tests/login.sh` (sign-in is gone), a.test.ts: the old name.'
allowed allow-all "$line" "$line" "$gone" "$(mod src/a.test.ts '+it.skip(1)')"; goes
said 'Test change the story allows: `tests/login.sh` is deleted. The story says: "Test changes: `tests/login.sh` (sign-in is gone), a.test.ts: the old name."' || { ok=0; fail "$t" "doesn't quote the line: $(tr '\n' ' ' <"$GH_LOG")"; }
allowed allow-change "$line" "$line" "$(mod tests/login.sh +x)"; goes
said 'Test change the story allows: `tests/login.sh` is changed. The story says: "Test changes:' || { ok=0; fail "$t" "a plain change isn't quoted"; }
allowed allow-one "$line" "$line" "$gone" '{"filename": "tests/other.sh", "status": "removed", "changes": 1}'; blocks '`tests/other.sh` is deleted.'
if said '- Tests: `tests/login.sh`'; then ok=0; fail "$t" "the one it names is stopped too"; fi
# A move goes through when the line names the test that moves. Naming only its new name isn't enough.
away='{"filename": "tests/a/login.sh", "previous_filename": "tests/login.sh", "status": "renamed", "changes": 0}'
allowed allow-move '# Test changes: tests/login.sh moves to a folder of its own' x "$away"; goes
allowed allow-new-name '# Test changes: tests/a/login.sh, the old one' x "$away"; blocks '`tests/a/login.sh` was the test `tests/login.sh`'
# Nearly the same name isn't the name, and a line only the branch has isn't my yes.
allowed allow-near '# Test changes: tests/login.sh.bak, mytests/login.sh' x "$gone"; blocks '`tests/login.sh` is deleted.'
allowed allow-self x "$line" "$gone"; blocks '`tests/login.sh` is deleted.'
# Nor is a line in a story another branch builds.
allowed allow-other "# Branch: feature/other"$'\n'"$line" x "$gone"; blocks '`tests/login.sh` is deleted.'
allowed allow-branch "# Branch: \`feature/x\`, off the release"$'\n'"$line" x "$gone"; goes
if (( ok )); then pass "$t"; fi

t="New tests are fine"
ok=1
tests_case new-only '{"filename": "tests/new.sh", "status": "added", "changes": 3, "patch": "+check"}'; goes
live_case new-empty; pr_fixture feature/x release/2026-01-01; no_reverts; test_files '{"filename": "tests/__init__.py", "status": "added", "changes": 0}'
echo '{"content": "", "size": 0}' >"$FIXTURES/repos_me_app_contents_tests___init__.py_ref_abc123.json"; run_gate; goes
live_case new-big; pr_fixture feature/x release/2026-01-01; no_reverts; test_files '{"filename": "tests/shot.png", "status": "added", "changes": 0}'
echo '{"content": "", "encoding": "none", "size": 2000000}' >"$FIXTURES/repos_me_app_contents_tests_shot.png_ref_abc123.json"; run_gate; goes
if said 'Test change'; then ok=0; fail "$t" "flagged: $(tr '\n' ' ' <"$GH_LOG")"; fi
if (( ok )); then pass "$t"; fi

if (( failures )); then echo "$failures release gate test(s) failed."; exit 1; fi
echo "All release gate tests passed."
