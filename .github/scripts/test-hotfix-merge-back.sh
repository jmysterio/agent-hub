#!/usr/bin/env bash
# Tests for hotfix-merge-back.sh and its workflow, from the story
# docs/requirements/features/justin-to-actions.feature, "A hotfix is merged back into the release
# branch". The real script runs with the real git on small repos in a temporary folder, and with a
# stand-in gh that logs every write. Usage: bash .github/scripts/test-hotfix-merge-back.sh
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
script="$here/hotfix-merge-back.sh"
wf="$here/../workflows/hotfix-merge-back.yml"
work="$(mktemp -d)"
trap 'rm -rf -- "$work"' EXIT
failures=0
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t

mkdir -p "$work/bin"
cat >"$work/bin/gh" <<'FAKE'
#!/usr/bin/env bash
# Stand-in gh: which release branches exist, which merged, and the release pull request, from the case's files.
shift; args="$*"
case "$args" in
  *"-X POST"*) printf '%s\n' "$args" >>"$CASE/gh.log" ;;
  *matching-refs*) [ ! -e "$CASE/gh-down" ] || exit 1; git -C "$CASE/origin.git" for-each-ref --format='%(refname)' refs/heads/release/ | jq -Rn '[inputs | {ref: .}]' ;;
  *"state=closed&base=main"*) if [ -e "$CASE/merged" ]; then echo '[{"merged_at": "2026-01-01T00:00:00Z"}]'; else echo '[]'; fi ;;
  *"state=open&base=main"*) if [ -e "$CASE/no-release-pr" ]; then echo '[]'; elif [ -e "$CASE/ready" ]; then echo '[{"number": 9, "draft": false}]'; else echo '[{"number": 9, "draft": true}]'; fi ;;
  *) echo "stand-in gh: unexpected call: $args" >&2; exit 1 ;;
esac
FAKE
chmod +x "$work/bin/gh"

# commit <repo> <file> <text> <message>
commit() { printf '%s\n' "$3" >"$1/$2"; git -C "$1" add -A; git -C "$1" commit -qm "$4"; }

# new_case <name> <text the release branch gives app.txt>: an origin whose main has a hotfix to
# app.txt that release/2026-01-02 lacks, a merged older release branch, and a full clone of main.
new_case() {
  export CASE="$work/$1"
  local seed="$CASE/seed"
  mkdir -p "$seed"; : >"$CASE/gh.log"
  git -C "$seed" init -q -b main
  commit "$seed" app.txt one seed
  git -C "$seed" branch release/2026-01-01
  git -C "$seed" checkout -q -b release/2026-01-02
  commit "$seed" feature.txt new feature
  [ "$2" = one ] || commit "$seed" app.txt "$2" "release edits app.txt"
  git -C "$seed" checkout -q main
  commit "$seed" app.txt fixed hotfix
  git clone -q --bare "$seed" "$CASE/origin.git"
  git clone -q "$CASE/origin.git" "$CASE/run"
  main_before="$(git -C "$CASE/origin.git" rev-parse main)"
  release_before="$(git -C "$CASE/origin.git" rev-parse release/2026-01-02)"
  older_before="$(git -C "$CASE/origin.git" rev-parse release/2026-01-01)"
}
status=0
run() {
  status=0
  (cd "$CASE/run" && PATH="$work/bin:$PATH" GITHUB_REPOSITORY=me/app HOTFIX_PR=12 RETRY_SECONDS=0 bash "$script") >"$CASE/out.txt" 2>&1 || status=$?
}
at() { git -C "$CASE/origin.git" rev-parse "$1"; }
nothing_pushed() { [ "$(at main) $(at release/2026-01-02) $(at release/2026-01-01)" = "$main_before $release_before $older_before" ]; }
said() { grep -qF -- "$1" "$CASE/gh.log"; }
result() { # result <name> <0 when it passed>
  if [ "$2" = 0 ]; then printf 'ok   %s\n' "$1"
  else printf 'FAIL %s\n' "$1"; sed 's/^/     /' "$CASE/out.txt" "$CASE/gh.log"; failures=$((failures + 1)); fi
}

new_case clean one; run; ok=1
if [ "$status" = 0 ] && [ "$(git -C "$CASE/origin.git" show release/2026-01-02:app.txt)" = fixed ] &&
  [ "$(at release/2026-01-02^1) $(at release/2026-01-02^2)" = "$release_before $main_before" ] &&
  [ "$(at main)" = "$main_before" ] && [ "$(at release/2026-01-01)" = "$older_before" ] &&
  said 'issues/9/comments' && said 'The hotfix #12 is in' &&
  said 'merge-conflict.yml/dispatches -f ref=main' && ! said 'ci.yml/dispatches'; then ok=0; fi
result "A hotfix is merged back into the release branch" "$ok"

# A push with the built-in token starts no checks, so a release already marked ready would go unchecked.
# Hyma's check starts too when it's switched on, and only then (lean-checks.feature).
new_case ready one; touch "$CASE/ready"; HYMA_ON_RELEASES=true run; ok=1
if said 'ci.yml/dispatches -f ref=release/2026-01-02' && said 'security.yml/dispatches -f ref=release/2026-01-02' && said 'qa-check.yml/dispatches -f ref=main -f inputs[pr]=9'; then ok=0; fi
new_case ready-lean one; touch "$CASE/ready"; run
if ! said 'ci.yml/dispatches -f ref=release/2026-01-02' || said 'qa-check.yml/dispatches'; then ok=1; fi
result "A release that's already marked ready is checked again" "$ok"

new_case conflict other; run; ok=1
if nothing_pushed && said 'issues/9/comments' && said '@me' && said 'merge conflict' && said 'app.txt'; then ok=0; fi
result "A merge conflict tags me on the release pull request instead of pushing anything" "$ok"

new_case no-pr other; touch "$CASE/no-release-pr"; run; ok=1
if nothing_pushed && said 'issues/12/comments' && said '@me'; then ok=0; fi
result "With no release pull request yet, I'm tagged on the hotfix" "$ok"

new_case none one; touch "$CASE/merged"; run; ok=1
if [ "$status" = 0 ] && nothing_pushed && [ ! -s "$CASE/gh.log" ]; then ok=0; fi
result "With no open release branch, nothing happens" "$ok"

new_case twice one; run; first="$(at release/2026-01-02)"; : >"$CASE/gh.log"; run; ok=1
if [ "$status" = 0 ] && [ "$(at release/2026-01-02)" = "$first" ] && [ ! -s "$CASE/gh.log" ]; then ok=0; fi
result "A second run changes nothing" "$ok"

new_case refused one; printf '#!/bin/sh\necho "refusing to allow a GitHub App to update workflow"\nexit 1\n' >"$CASE/origin.git/hooks/pre-receive"
chmod +x "$CASE/origin.git/hooks/pre-receive"; run; ok=1
if nothing_pushed && said 'issues/9/comments' && said '@me' && said "GitHub refused the push"; then ok=0; fi
result "A refused push tags me" "$ok"

new_case down one; touch "$CASE/gh-down"; run; ok=1
if [ "$status" != 0 ] && nothing_pushed; then ok=0; fi
result "If GitHub can't be read, the run is red" "$ok"

ok=1; : >"$CASE/out.txt"; : >"$CASE/gh.log"
python3 - "$wf" >"$CASE/out.txt" 2>&1 <<'PY' && ok=0
import sys, yaml
w = yaml.safe_load(open(sys.argv[1]))
on, job = w[True], w["jobs"]["merge-back"]
assert on == {"pull_request": {"types": ["closed"], "branches": ["main"]}}, on
assert "github.event.pull_request.merged == true" in job["if"] and "startsWith(github.head_ref, 'hotfix/')" in job["if"], job["if"]
assert w["permissions"] == {} and set(job["permissions"]) == {"contents", "pull-requests", "actions"}, job["permissions"]
assert "concurrency" not in w and "concurrency" in job, "skipped runs would take a hotfix's place in line"
assert any("hotfix-merge-back.sh" in s.get("run", "") for s in job["steps"])
PY
result "It runs only when a hotfix pull request into main is merged" "$ok"

if (( failures )); then echo "$failures hotfix merge-back test(s) failed."; exit 1; fi
echo "All hotfix merge-back tests passed."
