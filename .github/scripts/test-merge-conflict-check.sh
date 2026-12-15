#!/usr/bin/env bash
# Tests for merge-conflict-check.sh. Runs with a fake gh that answers from fixture files
# and logs every write, so nothing reaches GitHub. Usage: bash test-merge-conflict-check.sh
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
check="$here/merge-conflict-check.sh"
work="$(mktemp -d)"
trap '[ -n "${KEEP:-}" ] || rm -rf -- "$work"' EXIT
failures=0

mkdir -p "$work/bin"
cat >"$work/bin/gh" <<'FAKE'
#!/usr/bin/env bash
# Fake gh: GETs read $FIXTURES/<path with / ? & = as _>.json (filtered with --jq);
# writes go to $GH_LOG.
[ "${1:-}" = api ] || { echo "fake gh: only 'api' is supported" >&2; exit 2; }
shift
method=GET; path=""; jqf=""; fields=()
while [ $# -gt 0 ]; do
  case "$1" in
    -X) method="$2"; shift 2 ;;
    -f|-F) fields+=("$2"); shift 2 ;;
    --jq) jqf="$2"; shift 2 ;;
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
  [ -f "$file" ] || { echo "fake gh: no fixture for $path" >&2; exit 1; }
  if [ -n "$jqf" ]; then jq -r "$jqf" "$file"; else cat "$file"; fi
else
  printf '%s %s\n' "$method" "$path" >>"$GH_LOG"
  for f in "${fields[@]}"; do printf '%s\n' "$f" >>"$GH_LOG"; done
  echo '{}'
fi
FAKE
chmod +x "$work/bin/gh"

# new_case <name>: fresh fixtures and log. Defaults: one open PR, #7, with a conflict.
new_case() {
  case_name="$1"
  export FIXTURES="$work/$1/fixtures" GH_LOG="$work/$1/gh.log"
  mkdir -p "$FIXTURES"; : >"$GH_LOG"
  prs_fixture '{"number": 7, "draft": false, "head": {"ref": "feature/x", "sha": "abc123", "repo": {"full_name": "me/app"}}, "base": {"ref": "release/2026-01-01"}}'
  echo '{"mergeable": false}' >"$FIXTURES/repos_me_app_pulls_7.json"
  comments_fixture
}

prs_fixture() { local IFS=,; echo "[$*]" >"$FIXTURES/repos_me_app_pulls_state_open_per_page_100.json"; }
comments_fixture() { local IFS=,; echo "[$*]" >"$FIXTURES/repos_me_app_issues_7_comments_per_page_100.json"; }
marker() { printf '{"body": "x <!-- merge-conflict-check %s -->"}' "$1"; }

# run_check [VAR=value...] [-- script args...]: runs the script, output in out.txt.
run_check() {
  local vars=() args=()
  while [ $# -gt 0 ] && [ "$1" != -- ]; do vars+=("$1"); shift; done
  [ "${1:-}" = -- ] && shift
  args=("$@")
  env PATH="$work/bin:$PATH" GITHUB_REPOSITORY=me/app POLL_SECONDS=0 FIXER_READY=true "${vars[@]}" \
    bash "$check" "${args[@]}" >"$work/$case_name/out.txt" 2>"$work/$case_name/err.txt" ||
    echo "check exited with an error: $(tail -1 "$work/$case_name/err.txt")" >>"$GH_LOG"
}
comments_posted() { grep -c '^POST repos/me/app/issues/7/comments$' "$GH_LOG" || true; }

pass() { printf 'ok   %s\n' "$1"; }
fail() { printf 'FAIL %s: %s\n' "$1" "$2"; failures=$((failures + 1)); }

# --- Scenario: A conflict gets one comment tagging Claude, and is handed to the fix job
t="A conflict gets one comment tagging Claude, and is handed to the fix job"
new_case conflict
run_check
if [ "$(comments_posted)" = 1 ] && grep -q '^body=@claude This pull request has a merge conflict' "$GH_LOG" &&
  grep -q 'head=abc123 fix=yes' "$GH_LOG" &&
  [ "$(cat "$work/$case_name/out.txt")" = '[{"number":7,"head":"feature/x","base":"release/2026-01-01"}]' ]; then
  pass "$t"
else fail "$t" "log: $(tr '\n' ' ' <"$GH_LOG") out: $(cat "$work/$case_name/out.txt")"; fi

# --- Scenario: No comment when there's no conflict
t="No comment when there's no conflict"
new_case clean
echo '{"mergeable": true}' >"$FIXTURES/repos_me_app_pulls_7.json"
run_check
if [ ! -s "$GH_LOG" ] && [ "$(cat "$work/$case_name/out.txt")" = '[]' ]; then pass "$t"
else fail "$t" "log: $(tr '\n' ' ' <"$GH_LOG")"; fi

# --- Scenario: Waits while GitHub is still working out the conflict
t="Waits while GitHub is still working out the conflict"
new_case waits
echo '{"mergeable": null}' >"$FIXTURES/repos_me_app_pulls_7.1.json"
echo '{"mergeable": null}' >"$FIXTURES/repos_me_app_pulls_7.2.json"
run_check
if [ "$(comments_posted)" = 1 ] && [ "$(cat "$FIXTURES/.calls_repos_me_app_pulls_7")" = 3 ]; then pass "$t"
else fail "$t" "log: $(tr '\n' ' ' <"$GH_LOG")"; fi

# --- Scenario: The same conflict on the same commit isn't flagged twice
t="The same conflict on the same commit isn't flagged twice"
new_case once
comments_fixture "$(marker 'head=abc123 fix=yes')"
run_check
if [ ! -s "$GH_LOG" ] && [ "$(cat "$work/$case_name/out.txt")" = '[]' ]; then pass "$t"
else fail "$t" "log: $(tr '\n' ' ' <"$GH_LOG")"; fi

# --- Scenario: After two tries in a row, the owner is tagged instead of Claude
t="After two tries in a row, the owner is tagged instead of Claude"
new_case cap
comments_fixture "$(marker 'head=old1 fix=yes')" "$(marker 'result=failed')" "$(marker 'head=old2 fix=yes')"
run_check
if [ "$(comments_posted)" = 1 ] && grep -q '^body=@me .*Claude has already tried to fix conflicts here 2 times' "$GH_LOG" &&
  ! grep -q '@claude' "$GH_LOG" && [ "$(cat "$work/$case_name/out.txt")" = '[]' ]; then
  pass "$t"
else fail "$t" "log: $(tr '\n' ' ' <"$GH_LOG")"; fi

# --- Scenario: A fix that worked resets the count
t="A fix that worked resets the count"
new_case reset
comments_fixture "$(marker 'head=old1 fix=yes')" "$(marker 'head=old2 fix=yes')" "$(marker 'result=fixed')"
run_check
if grep -q '^body=@claude' "$GH_LOG" && grep -q 'attempt 1 of 2' "$GH_LOG"; then pass "$t"
else fail "$t" "log: $(tr '\n' ' ' <"$GH_LOG")"; fi

# --- Scenario: With no Claude secret, the owner is tagged
t="With no Claude secret, the owner is tagged"
new_case no-secret
run_check FIXER_READY=false
if [ "$(comments_posted)" = 1 ] && grep -q '^body=@me .*merge conflict' "$GH_LOG" &&
  grep -q 'CLAUDE_CODE_OAUTH_TOKEN' "$GH_LOG" && [ "$(cat "$work/$case_name/out.txt")" = '[]' ]; then
  pass "$t"
else fail "$t" "log: $(tr '\n' ' ' <"$GH_LOG")"; fi

# --- Scenario: Drafts, forks and main are left alone
t="Drafts, forks and main are left alone"
new_case skips
prs_fixture \
  '{"number": 7, "draft": true, "head": {"ref": "feature/x", "sha": "a", "repo": {"full_name": "me/app"}}, "base": {"ref": "release/2026-01-01"}}' \
  '{"number": 8, "draft": false, "head": {"ref": "feature/y", "sha": "b", "repo": {"full_name": "someone/app"}}, "base": {"ref": "release/2026-01-01"}}' \
  '{"number": 9, "draft": false, "head": {"ref": "main", "sha": "c", "repo": {"full_name": "me/app"}}, "base": {"ref": "release/2026-01-01"}}'
run_check
if [ ! -s "$GH_LOG" ] && [ ! -f "$FIXTURES/.calls_repos_me_app_pulls_7" ]; then pass "$t"
else fail "$t" "log: $(tr '\n' ' ' <"$GH_LOG")"; fi

# --- Scenario: After Claude's try, the pull request says whether it worked
t="After Claude's try, the pull request says whether it worked"
new_case after-fixed
echo '{"mergeable": true}' >"$FIXTURES/repos_me_app_pulls_7.json"
run_check -- after-fix 7 release/2026-01-01 https://run
ok=0
if grep -q '^body=Claude fixed the merge conflict' "$GH_LOG" && grep -q 'result=fixed' "$GH_LOG"; then
  new_case after-failed
  run_check -- after-fix 7 release/2026-01-01 https://run
  if grep -q "^body=@me Claude couldn't fix the merge conflict" "$GH_LOG" && grep -q 'result=failed' "$GH_LOG"; then ok=1; fi
fi
if (( ok )); then pass "$t"; else fail "$t" "log: $(tr '\n' ' ' <"$GH_LOG")"; fi

echo
if (( failures )); then echo "$failures failed"; exit 1; fi
echo "All merge conflict check tests passed."
