#!/usr/bin/env bash
# Tests for release-gate.sh. Runs with a fake gh that answers from fixture files
# and logs every write, so nothing reaches GitHub. Usage: bash test-release-gate.sh
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
gate="$here/release-gate.sh"
work="$(mktemp -d)"
trap 'rm -rf -- "$work"' EXIT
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
  file="$FIXTURES/$(printf '%s' "$path" | sed 's#[/?&=]#_#g').json"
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
  echo '{"first_look_minutes": 5, "dry_run": true}' >"$GATE_CONFIG"
  echo '[]' >"$FIXTURES/repos_me_app_issues_7_comments_per_page_100.json"
}

# pr_fixture <head ref> <base ref> [state]
pr_fixture() {
  cat >"$FIXTURES/repos_me_app_pulls_7.json" <<JSON
{"number": 7, "state": "${3:-open}", "created_at": "2026-01-01T00:00:00Z",
 "head": {"ref": "$1", "sha": "abc123", "repo": {"full_name": "me/app"}},
 "base": {"ref": "$2"}}
JSON
}

# run_gate [extra bash to run first, like test-only checks]
run_gate() {
  PATH="$work/bin:$PATH" GITHUB_REPOSITORY=me/app GATE_EVENT=workflow_dispatch \
    bash -c "source '$gate'; ${1:-:}; main 7" >"$work/$case_name/out.txt" 2>&1
}

pass() { printf 'ok   %s\n' "$1"; }
fail() { printf 'FAIL %s: %s\n' "$1" "$2"; failures=$((failures + 1)); }

# --- Scenario: Only feature PRs into a release branch are ever looked at
t="Only feature PRs into a release branch are ever looked at"
ok=1
for refs in "hotfix/x release/2026-01-01" "feature/x main" "feature/x release/2026-01-01 closed"; do
  new_case only-feature
  # shellcheck disable=SC2086
  pr_fixture $refs
  run_gate || { ok=0; break; }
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
  echo '[{"id": 55, "user": {"login": "github-actions[bot]"}, "body": "Release gate: not merged.\n\n<!-- release-gate -->"}]' \
    >"$FIXTURES/repos_me_app_issues_7_comments_per_page_100.json"
  : >"$GH_LOG"
  run_gate "$stop"
  if grep -q '^PATCH repos/me/app/issues/comments/55$' "$GH_LOG" && ! grep -q '^POST' "$GH_LOG"; then
    pass "$t"
  else fail "$t" "second run didn't edit the first comment: $(tr '\n' ' ' <"$GH_LOG")"; fi
else fail "$t" "expected one 'Release gate: not merged' comment: $(tr '\n' ' ' <"$GH_LOG")"; fi

# --- Scenario: Reports only until every check is built
t="Reports only until every check is built"
new_case report-only
pr_fixture feature/x release/2026-01-01
run_gate
if grep -q '^body=Release gate: would merge' "$GH_LOG" && ! grep -q 'merges$' "$GH_LOG"; then pass "$t"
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

if (( failures )); then echo "$failures release gate test(s) failed."; exit 1; fi
echo "All release gate tests passed."
