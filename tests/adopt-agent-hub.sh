#!/usr/bin/env bash
# Tests for the "Adopt Agent Hub, with versions" story
# (docs/requirements/features/adopt-agent-hub.feature). One function per scenario.
# Each runs the real scripts against throwaway git repos made in a temp folder.
# Nothing reaches GitHub: what needs real GitHub is printed as MANUAL lines.
# Usage, from the repo root: bash tests/adopt-agent-hub.sh   (KEEP=1 keeps the temp folder)
set -u

root="$(pwd)"
adopt="$root/devops/shim/adopt.sh"
set_version="$root/devops/shim/set-version.sh"
next_tag="$root/devops/template/.github/scripts/next-version-tag.sh"
update="$root/.github/scripts/agent-hub-update.sh"
work="$(mktemp -d)"
trap '[ -n "${KEEP:-}" ] || rm -rf -- "$work"' EXIT
failed=0

# Temp repos ignore the machine's own git settings (hooks, templates) and get a fixed author.
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
export GIT_AUTHOR_NAME=Test GIT_AUTHOR_EMAIL=test@example.com
export GIT_COMMITTER_NAME=Test GIT_COMMITTER_EMAIL=test@example.com

# new_repo <name>: an empty git repo on main, with one empty commit so tags have something to point at.
new_repo() {
  local dir="$work/$1"
  git init -q -b main "$dir"
  git -C "$dir" commit -q --allow-empty -m "first"
  printf '%s\n' "$dir"
}

# check <what> <command...>: runs the command; a failure is reported and counted against the scenario.
check() {
  local what="$1"; shift
  if "$@" >"$work/out" 2>&1; then return 0; fi
  echo "    not ok: $what"
  sed 's/^/      /' "$work/out"
  scenario_ok=0
}
check_not() {
  local what="$1"; shift
  if "$@" >"$work/out" 2>&1; then
    echo "    not ok: $what (it should have failed)"
    sed 's/^/      /' "$work/out"
    scenario_ok=0
  fi
}
same() { [ "$1" = "$2" ] || { echo "got [$1], want [$2]"; return 1; }; }
report() {
  if [ "$scenario_ok" = 1 ]; then echo "PASS: $1"; else echo "FAIL: $1"; failed=$((failed + 1)); fi
}

# Scenario: New repo adopts Agent Hub
new_repo_adopts_agent_hub() {
  scenario_ok=1
  local hub repo out
  # A stand-in Agent Hub with some version tags; the newest is the current version.
  hub="$(new_repo hub)"
  git -C "$hub" tag v2026.12.14
  git -C "$hub" tag v2026.12.15
  git -C "$hub" tag v2026.12.15b
  git -C "$hub" tag not-a-version

  # A repo with no Agent Hub files: only the two shim files appear.
  repo="$(new_repo empty-app)"
  check "adopt runs on an empty repo" env AGENT_HUB_DIR="$hub" bash "$adopt" "$repo"
  out="$(git -C "$repo" status --porcelain | sort | tr '\n' ' ')"
  check "only the shim files are added" same "$out" "?? AGENT-HUB.md ?? CLAUDE.md "
  check "AGENT-HUB.md names the current version" grep -q '^Agent Hub version: \[v2026\.12\.15b\]' "$repo/AGENT-HUB.md"
  check "AGENT-HUB.md has no placeholder left" bash -c "! grep -q '{{VERSION}}' '$repo/AGENT-HUB.md'"
  check "CLAUDE.md gets the Process section" grep -q '^## Process' "$repo/CLAUDE.md"
  check "the Process section points to AGENT-HUB.md" grep -q 'AGENT-HUB.md' "$repo/CLAUDE.md"

  # A repo with its own CLAUDE.md keeps it, with the Process section added at the end.
  repo="$(new_repo own-claude-md)"
  printf '# My app\n\nMy own rules.\n' >"$repo/CLAUDE.md"
  git -C "$repo" add CLAUDE.md && git -C "$repo" commit -q -m "own rules"
  check "adopt runs with a version given" bash "$adopt" "$repo" v2026.12.20
  out="$(git -C "$repo" status --porcelain | sort | tr '\n' ' ')"
  check "only CLAUDE.md changes and AGENT-HUB.md is added" same "$out" " M CLAUDE.md ?? AGENT-HUB.md "
  check "the repo's own rules stay" bash -c "head -3 '$repo/CLAUDE.md' | grep -q 'My own rules.'"
  check "the version given is used" grep -q '^Agent Hub version: \[v2026\.12\.20\]' "$repo/AGENT-HUB.md"

  # Already on Agent Hub, or a Process section already there: adopt changes nothing.
  check_not "adopt refuses a repo that already has AGENT-HUB.md" bash "$adopt" "$repo" v2026.12.20
  repo="$(new_repo has-process)"
  printf '# My app\n\n## Process\nOld rules.\n' >"$repo/CLAUDE.md"
  check_not "adopt refuses a CLAUDE.md that already has a Process section" bash "$adopt" "$repo" v2026.12.20
  check "nothing was added there" test ! -e "$repo/AGENT-HUB.md"
  check_not "adopt refuses a bad version" bash "$adopt" "$(new_repo bad-version)" 2026-12-20
  check_not "adopt refuses when Agent Hub has no version tag" env AGENT_HUB_DIR="$(new_repo untagged-hub)" bash "$adopt" "$(new_repo no-tags)"

  echo "    MANUAL: run /adopt-agent-hub on a throwaway repo; its pull request lists only AGENT-HUB.md and CLAUDE.md."
  report "New repo adopts Agent Hub"
}

# Scenario: Release or hotfix into main gets a version tag
release_or_hotfix_into_main_gets_a_version_tag() {
  scenario_ok=1
  local repo today
  repo="$(new_repo tags)"
  check "first release of the day gets the plain date" same "$(cd "$repo" && VERSION_DATE=2026.12.15 bash "$next_tag")" v2026.12.15
  git -C "$repo" tag v2026.12.15
  git -C "$repo" tag v2026.12.14c
  check "the second one that day gets b" same "$(cd "$repo" && VERSION_DATE=2026.12.15 bash "$next_tag")" v2026.12.15b
  git -C "$repo" tag v2026.12.15b
  check "the third one gets c" same "$(cd "$repo" && VERSION_DATE=2026.12.15 bash "$next_tag")" v2026.12.15c
  check "another day starts over" same "$(cd "$repo" && VERSION_DATE=2026.12.16 bash "$next_tag")" v2026.12.16
  today="$(TZ=America/New_York date +%Y.%m.%d)"
  check "with no date given, it uses today in Eastern time" same "$(cd "$repo" && bash "$next_tag")" "v$today"
  check_not "a bad date is refused" bash -c "cd '$repo' && VERSION_DATE=2026-12-15 bash '$next_tag'"
  check_not "outside a git repo it fails" bash -c "cd '$work' && VERSION_DATE=2026.12.15 bash '$next_tag'"

  # Both workflows tag only merged release or hotfix pull requests into main, with the shared script.
  local wf
  for wf in .github/workflows/version-tag.yml devops/template/.github/workflows/version-tag.yml; do
    check "$wf exists" test -f "$root/$wf"
    check "$wf runs when a pull request into main closes" grep -q 'branches: \[main\]' "$root/$wf"
    check "$wf needs the pull request merged" grep -q 'github.event.pull_request.merged == true' "$root/$wf"
    check "$wf takes release branches" grep -q "startsWith(github.head_ref, 'release/')" "$root/$wf"
    check "$wf takes hotfix branches" grep -q "startsWith(github.head_ref, 'hotfix/')" "$root/$wf"
    check "$wf uses next-version-tag.sh" grep -q 'next-version-tag.sh' "$root/$wf"
  done

  echo "    MANUAL: merge a test release pull request into main in a throwaway repo; a new tag (vYYYY.MM.DD) appears on main."
  report "Release or hotfix into main gets a version tag"
}

# Scenario: New Agent Hub version opens update pull requests
new_agent_hub_version_opens_update_pull_requests() {
  scenario_ok=1
  local repo before after changed
  repo="$(new_repo bump)"
  AGENT_HUB_DIR="$(new_repo bump-hub)" bash "$adopt" "$repo" v2026.12.15 >/dev/null 2>&1
  printf '\nExtra notes that mention v2026.12.15 stay as they are.\n' >>"$repo/AGENT-HUB.md"
  before="$(cat "$repo/AGENT-HUB.md")"
  check "set-version runs" bash "$set_version" "$repo/AGENT-HUB.md" v2026.12.16b
  after="$(cat "$repo/AGENT-HUB.md")"
  changed="$(diff <(printf '%s\n' "$before") <(printf '%s\n' "$after") | grep -c '^[<>]')"
  check "exactly one line changes" same "$changed" 2
  check "that line is the version line, with the new version" grep -q '^Agent Hub version: \[v2026\.12\.16b\](https://github.com/jmysterio/agent-hub/tree/v2026\.12\.16b)$' "$repo/AGENT-HUB.md"
  check "other mentions of the old version stay" grep -q 'mention v2026.12.15 stay' "$repo/AGENT-HUB.md"

  printf '# No version line here\n' >"$work/no-line.md"
  check_not "a file with no version line is refused" bash "$set_version" "$work/no-line.md" v2026.12.16
  check "and it is left as it was" same "$(cat "$work/no-line.md")" "# No version line here"
  check_not "a bad version is refused" bash "$set_version" "$repo/AGENT-HUB.md" latest

  # The update workflow's script, run for real with no GitHub: no secret means nothing changes.
  local summary="$work/summary.md"
  : >"$summary"
  check "no secret: it stops cleanly" env GH_TOKEN= TAG=v2026.12.16 GITHUB_STEP_SUMMARY="$summary" bash "$update"
  check "no secret: the run summary says so" grep -q 'AGENT_HUB_UPDATE_TOKEN' "$summary"
  printf '{"repos": []}\n' >"$work/no-repos.json"
  : >"$summary"
  check "no repos listed: it stops cleanly" env GH_TOKEN=x TAG=v2026.12.16 REPOS_FILE="$work/no-repos.json" GITHUB_STEP_SUMMARY="$summary" bash "$update"
  check "no repos listed: the run summary says so" grep -q 'No repos' "$summary"
  # One listed repo, with a stand-in gh (GitHub can't run offline; this is the only stand-in):
  # it answers reads from the throwaway repo's own AGENT-HUB.md and logs every write.
  local fake="$work/fake-gh" log="$work/gh.log"
  mkdir -p "$fake/bin"
  base64 <"$repo/AGENT-HUB.md" | tr -d '\n' >"$fake/content.b64"
  cat >"$fake/bin/gh" <<'FAKE'
#!/usr/bin/env bash
case "$*" in
  "api repos/me/app --jq .default_branch") echo main ;;
  "pr list --repo me/app --head agent-hub/v2026.12.17 --state open --json number --jq length") echo 0 ;;
  "api repos/me/app/contents/AGENT-HUB.md?ref=main") printf '{"sha":"filesha","content":"%s"}\n' "$(cat "$FAKE_DIR/content.b64")" ;;
  "api repos/me/app/git/ref/heads/main --jq .object.sha") echo mainsha ;;
  "pr create "*) printf '%s\n' "$*" >>"$GH_LOG"; echo https://github.com/me/app/pull/1 ;;
  "api -X "*) printf '%s\n' "$*" >>"$GH_LOG"; echo '{}' ;;
  *) echo "fake gh: unexpected call: $*" >&2; exit 1 ;;
esac
FAKE
  chmod +x "$fake/bin/gh"
  printf '{"repos": ["me/app"]}\n' >"$work/one-repo.json"
  : >"$log"; : >"$summary"
  check "one repo listed: it runs" env PATH="$fake/bin:$PATH" FAKE_DIR="$fake" GH_LOG="$log" GH_TOKEN=x TAG=v2026.12.17 \
    REPOS_FILE="$work/one-repo.json" GITHUB_STEP_SUMMARY="$summary" bash "$update"
  check "it makes a branch from main" grep -q 'POST repos/me/app/git/refs -f ref=refs/heads/agent-hub/v2026.12.17 -f sha=mainsha' "$log"
  check "it opens a pull request into main" grep -q '^pr create --repo me/app --base main --head agent-hub/v2026.12.17' "$log"
  check "the summary links the pull request" grep -q 'me/app: opened https://github.com/me/app/pull/1' "$summary"
  sed -n 's/.* -f content=\([^ ]*\) .*/\1/p' "$log" | base64 -d >"$work/sent.md"
  changed="$(diff "$repo/AGENT-HUB.md" "$work/sent.md" | grep -c '^[<>]')"
  check "the file it sends changes exactly one line" same "$changed" 2
  check "and that line names the new version" grep -q '^Agent Hub version: \[v2026\.12\.17\]' "$work/sent.md"
  check "it writes only AGENT-HUB.md" same "$(grep -c '^api -X' "$log")" 2

  check "the repo list file is valid JSON with a repos list" jq -e '.repos | type == "array"' "$root/.github/agent-hub-repos.json"
  check "the update workflow exists" test -f "$root/.github/workflows/agent-hub-update.yml"
  check "it runs when a version tag is pushed" grep -q "tags: \[\"v\*\"\]" "$root/.github/workflows/agent-hub-update.yml"
  check "it uses the AGENT_HUB_UPDATE_TOKEN secret" grep -q 'secrets.AGENT_HUB_UPDATE_TOKEN' "$root/.github/workflows/agent-hub-update.yml"
  check "Agent Hub's tag workflow starts it (a tag made by a workflow can't)" grep -q 'gh workflow run agent-hub-update.yml' "$root/.github/workflows/version-tag.yml"

  echo "    MANUAL: add the AGENT_HUB_UPDATE_TOKEN secret and a throwaway repo to .github/agent-hub-repos.json, tag Agent Hub's main; the throwaway repo gets a pull request that changes one line of AGENT-HUB.md."
  report "New Agent Hub version opens update pull requests"
}

# Scenario: Update pull request has no conflicts
update_pull_request_has_no_conflicts() {
  scenario_ok=1
  local repo
  repo="$(new_repo merge)"
  AGENT_HUB_DIR="$(new_repo merge-hub)" bash "$adopt" "$repo" v2026.12.15 >/dev/null 2>&1
  git -C "$repo" add -A && git -C "$repo" commit -q -m "adopt Agent Hub"

  # The update pull request's branch: made from main, changes only the version line.
  git -C "$repo" switch -q -c agent-hub/v2026.12.16
  bash "$set_version" "$repo/AGENT-HUB.md" v2026.12.16 >/dev/null
  git -C "$repo" commit -q -am "Agent Hub v2026.12.16"
  git -C "$repo" switch -q main

  # Meanwhile the repo makes its own small tweaks in its own files.
  printf '\nThis repo only: run the tests twice.\n' >>"$repo/CLAUDE.md"
  printf '# Local notes\n' >"$repo/NOTES.md"
  git -C "$repo" add -A && git -C "$repo" commit -q -m "own tweaks"

  check "GitHub's merge check finds no conflict" git -C "$repo" merge-tree --write-tree main agent-hub/v2026.12.16
  check "the merge goes through with a merge commit" git -C "$repo" merge --no-ff --no-edit agent-hub/v2026.12.16
  check "after the merge, the new version is in" grep -q '^Agent Hub version: \[v2026\.12\.16\]' "$repo/AGENT-HUB.md"
  check "and the repo's tweaks are kept" grep -q 'run the tests twice' "$repo/CLAUDE.md"

  echo "    MANUAL: on the throwaway repo's update pull request, GitHub shows \"This branch has no conflicts\"."
  report "Update pull request has no conflicts"
}

new_repo_adopts_agent_hub
release_or_hotfix_into_main_gets_a_version_tag
new_agent_hub_version_opens_update_pull_requests
update_pull_request_has_no_conflicts

if [ "$failed" -gt 0 ]; then
  echo "$failed scenario(s) failed."
  exit 1
fi
echo "All 4 scenarios passed."
