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
    --paginate) shift ;;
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
  [ -z "${GH_REFUSES_WRITES:-}" ] || { echo "fake gh: HTTP 403" >&2; exit 1; }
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
# marker <what's in it> [who wrote it]: one of this check's own comments, number 55.
marker() { printf '{"id": 55, "user": {"login": "%s"}, "body": "x <!-- merge-conflict-check %s -->"}' "${2:-github-actions[bot]}" "$1"; }

# run_check [VAR=value...]: runs the script. Its exit code goes to $code, what it printed to out.txt.
run_check() {
  code=0
  env PATH="$work/bin:$PATH" GITHUB_REPOSITORY=me/app POLL_SECONDS=0 "$@" \
    bash "$check" >"$work/$case_name/out.txt" 2>&1 || code=$?
}
comments_posted() { grep -c '^POST repos/me/app/issues/7/comments$' "$GH_LOG" || true; }

comments_edited() { grep -c '^PATCH repos/me/app/issues/comments/55$' "$GH_LOG" || true; }

pass() { printf 'ok   %s\n' "$1"; }
fail() { printf 'FAIL %s: %s\n' "$1" "$2"; failures=$((failures + 1)); }

# --- Scenario: A conflict tags me once
t="A conflict tags me once"
new_case conflict
run_check
first="$(comments_posted)" body="$(cat "$GH_LOG")"
# The next pushes: the comment is there, and the conflict still is, on a newer commit too.
new_case conflict-again
comments_fixture "$(marker 'state=open base=release/2026-01-01')"
prs_fixture '{"number": 7, "draft": false, "head": {"ref": "feature/x", "sha": "def456", "repo": {"full_name": "me/app"}}, "base": {"ref": "release/2026-01-01"}}'
run_check
if [ "$first" = 1 ] && grep -q '^body=@me .*merge conflict with `release/2026-01-01`' <<<"$body" &&
  grep -qi 'ask Claude to solve it' <<<"$body" && ! grep -q '@claude' <<<"$body" &&
  [ ! -s "$GH_LOG" ] && [ "$code" = 0 ]; then pass "$t"
else fail "$t" "first: $body then: $(tr '\n' ' ' <"$GH_LOG")"; fi

# --- updates-into-release-branch: an Agent Hub update branch gets no comment
t="An Agent Hub update branch gets no comment"
new_case agent-hub-update
prs_fixture '{"number": 7, "draft": false, "head": {"ref": "agent-hub/v2026.12.26", "sha": "abc123", "repo": {"full_name": "me/app"}}, "base": {"ref": "release/2026-01-01"}}'
run_check
if [ ! -s "$GH_LOG" ] && [ "$code" = 0 ] && grep -q '#7: skipped (Agent Hub update)' "$work/$case_name/out.txt"; then pass "$t"
else fail "$t" "$(cat "$GH_LOG" "$work/$case_name/out.txt")"; fi

# --- Scenario: No Claude run starts
t="No Claude run starts"
workflow="$here/../workflows/merge-conflict.yml"
code_lines="$(grep -v '^ *#' "$workflow")"
if ! grep -niE 'claude|anthropic|secrets\.|id-token|contents: *write|write-all' <<<"$code_lines" &&
  grep -q '^permissions: {}' "$workflow" && grep -q 'contents: read' <<<"$code_lines" &&
  [ "$(sed -n '/^jobs:/,$p' "$workflow" | grep -cE '^  [a-z-]+:')" = 1 ] &&
  ! grep -niE 'FIXER_READY|MAX_TRIES|after.fix' "$check"; then pass "$t"
else fail "$t" "the workflow or its script still has a part of the robot (above)"; fi

# --- conflict-check-when-it-counts.feature: which pushes start the check.
triggers="$(sed -n '/^on:/,/^permissions:/p' "$workflow" | grep -v '^ *#')"

t="A push to a feature branch starts no conflict check"
if [ "$(grep -c 'branches' <<<"$triggers")" = 1 ] && grep -qE '^    branches: \[main, "release/\*\*"\]' <<<"$triggers" &&
  ! grep -qE 'pull_request|schedule' <<<"$triggers"; then pass "$t"
else fail "$t" "$triggers"; fi

t="A push to a release branch or main still checks"
if grep -qE '^    branches: .*main.*"release/\*\*"' <<<"$triggers" && grep -q '^  workflow_dispatch:' <<<"$triggers" &&
  grep -q '"conflict_workflow": "merge-conflict.yml"' "$here/../release-gate.json"; then pass "$t"
else fail "$t" "$triggers"; fi

t="A conflict is caught before the pull request is marked ready"
step="$here/../../devops/claude-global/commands/start-feature.md"
if grep -qF 'Before you mark it ready, and after every push to a ready pull request, make sure it has no merge conflict' "$step" &&
  grep -qF 'Solve it first, or tell me.' "$step"; then pass "$t"
else fail "$t" "start-feature.md doesn't say to check for a conflict, and to solve it or tell me"; fi

# --- Scenario: A solved conflict that comes back tags me again
t="A solved conflict that comes back tags me again"
new_case solved
echo '{"mergeable": true}' >"$FIXTURES/repos_me_app_pulls_7.json"
comments_fixture "$(marker 'state=open base=release/2026-01-01')"
run_check
edited="$(comments_edited)" edit="$(cat "$GH_LOG")"
new_case comes-back
comments_fixture "$(marker 'state=solved base=release/2026-01-01')"
run_check
if [ "$edited" = 1 ] && grep -q 'state=solved' <<<"$edit" && ! grep -q '@me' <<<"$edit" &&
  [ "$(comments_posted)" = 1 ] && grep -q '^body=@me ' "$GH_LOG"; then pass "$t"
else fail "$t" "solved: $edit back: $(tr '\n' ' ' <"$GH_LOG")"; fi

# --- Scenario: The rulebooks say the same
t="The rulebooks say the same"
root="$here/../.."
bad=0
for f in agents/release-manager.md agents/project-manager.md AGILE-PROCESS.md; do
  # Their changelogs keep what was true once.
  text="$(sed '/^## Changelog/,$d' "$root/$f")"
  if grep -niE 'tagging @claude|after (its )?two tries|gets? merge conflicts( on open pull requests)? fixed' <<<"$text"; then
    echo "    $f still describes the robot"; bad=1
  fi
done
for f in agents/release-manager.md AGILE-PROCESS.md; do
  grep -qF "tags me once, and I ask Claude to solve it" "$root/$f" || { echo "    $f doesn't say I'm tagged and ask Claude"; bad=1; }
done
grep -qF "a merge conflict comment tagging me, until I ask Claude to solve it" "$root/agents/project-manager.md" ||
  { echo "    agents/project-manager.md doesn't say a conflict waits for me"; bad=1; }
if (( bad )); then fail "$t" "see above"; else pass "$t"; fi

# --- The rest of the check's behavior
t="No comment when there's no conflict"
new_case clean
echo '{"mergeable": true}' >"$FIXTURES/repos_me_app_pulls_7.json"
run_check
if [ ! -s "$GH_LOG" ] && [ "$code" = 0 ]; then pass "$t"
else fail "$t" "log: $(tr '\n' ' ' <"$GH_LOG")"; fi

t="Waits while GitHub is still working out the conflict"
new_case waits
echo '{"mergeable": null}' >"$FIXTURES/repos_me_app_pulls_7.1.json"
echo '{"mergeable": null}' >"$FIXTURES/repos_me_app_pulls_7.2.json"
run_check
if [ "$(comments_posted)" = 1 ] && [ "$(cat "$FIXTURES/.calls_repos_me_app_pulls_7")" = 3 ]; then pass "$t"
else fail "$t" "log: $(tr '\n' ' ' <"$GH_LOG")"; fi

t="The old robot's comments, and a marker someone else pastes, don't count as tagging me"
new_case not-mine
comments_fixture "$(marker 'head=abc123 fix=yes')" "$(marker 'state=open base=release/2026-01-01' stranger)"
run_check
if [ "$(comments_posted)" = 1 ] && [ "$(comments_edited)" = 0 ]; then pass "$t"
else fail "$t" "log: $(tr '\n' ' ' <"$GH_LOG")"; fi

t="A conflict with another branch tags me too"
new_case other-base
comments_fixture "$(marker 'state=open base=release/2025-12-01')"
run_check
if [ "$(comments_posted)" = 1 ]; then pass "$t"; else fail "$t" "log: $(tr '\n' ' ' <"$GH_LOG")"; fi

t="A conflict solved while the pull request is a draft is marked solved, and a draft is never tagged"
new_case draft-solved
draft='{"number": 7, "draft": true, "head": {"ref": "feature/x", "sha": "a", "repo": {"full_name": "me/app"}}, "base": {"ref": "release/2026-01-01"}}'
prs_fixture "$draft"
echo '{"mergeable": true}' >"$FIXTURES/repos_me_app_pulls_7.json"
comments_fixture "$(marker 'state=open base=release/2026-01-01')"
run_check
edited="$(comments_edited)"
new_case draft-conflict
prs_fixture "$draft"
run_check
if [ "$edited" = 1 ] && [ ! -s "$GH_LOG" ]; then pass "$t"
else fail "$t" "edited: $edited, then: $(tr '\n' ' ' <"$GH_LOG")"; fi

t="Moving to another branch closes the tag for the old one"
new_case moved
comments_fixture "$(marker 'state=open base=release/2025-12-01')"
run_check
if [ "$(comments_posted)" = 1 ] && [ "$(comments_edited)" = 1 ] && grep -q 'state=solved base=release/2025-12-01' "$GH_LOG"; then pass "$t"
else fail "$t" "log: $(tr '\n' ' ' <"$GH_LOG")"; fi

t="Comments it can't read, or a tag GitHub refuses, turn the check red instead of passing quietly"
new_case unreadable
mv "$FIXTURES/repos_me_app_issues_7_comments_per_page_100.json" "$FIXTURES/moved.json"
run_check
unread="$code/$(comments_posted)"
new_case refused
run_check GH_REFUSES_WRITES=yes
if [ "$unread" = 1/0 ] && [ "$code" = 1 ]; then pass "$t"
else fail "$t" "unreadable: $unread (want 1/0), refused: $code (want 1)"; fi

t="Drafts, forks and main are left alone"
new_case skips
prs_fixture \
  '{"number": 7, "draft": true, "head": {"ref": "feature/x", "sha": "a", "repo": {"full_name": "me/app"}}, "base": {"ref": "release/2026-01-01"}}' \
  '{"number": 8, "draft": false, "head": {"ref": "feature/y", "sha": "b", "repo": {"full_name": "someone/app"}}, "base": {"ref": "release/2026-01-01"}}' \
  '{"number": 9, "draft": false, "head": {"ref": "main", "sha": "c", "repo": {"full_name": "me/app"}}, "base": {"ref": "release/2026-01-01"}}'
run_check
if [ ! -s "$GH_LOG" ] && [ ! -f "$FIXTURES/.calls_repos_me_app_pulls_7" ]; then pass "$t"
else fail "$t" "log: $(tr '\n' ' ' <"$GH_LOG")"; fi

echo
if (( failures )); then echo "$failures failed"; exit 1; fi
echo "All merge conflict check tests passed."
