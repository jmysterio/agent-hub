#!/usr/bin/env bash
# Tests for the "Agent Hub updates go into the release branch" story
# (docs/requirements/features/updates-into-release-branch.feature). One function per scenario.
# Each runs the real update script against real git repos made in a temp folder. Only GitHub's pull
# request pages are a stand-in: a small gh that keeps them in files and logs every write.
# Usage, from the repo root: bash tests/agent-hub-update.sh   (KEEP=1 keeps the temp folder)
set -u

root="$(pwd)"
update="$root/.github/scripts/agent-hub-update.sh"
set_version="$root/devops/shim/set-version.sh"
work="$(mktemp -d)"
trap '[ -n "${KEEP:-}" ] || rm -rf -- "$work"' EXIT
failed=0 scenario_ok=1

export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
export GIT_AUTHOR_NAME=Test GIT_AUTHOR_EMAIL=test@example.com
export GIT_COMMITTER_NAME=Test GIT_COMMITTER_EMAIL=test@example.com

check() {
  local what="$1"; shift
  if "$@" >"$work/out" 2>&1; then return 0; fi
  echo "    not ok: $what"
  sed 's/^/      /' "$work/out"
  scenario_ok=0
}
check_not() {
  local what="$1"; shift
  if "$@" >"$work/out" 2>&1; then echo "    not ok: $what"; sed 's/^/      /' "$work/out"; scenario_ok=0; fi
}
same() { [ "$1" = "$2" ] || { echo "got [$1], want [$2]"; return 1; }; }
report() { if [ "$scenario_ok" = 1 ]; then echo "PASS: $1"; else echo "FAIL: $1"; failed=$((failed + 1)); fi; scenario_ok=1; }

mkdir -p "$work/bin"
cat >"$work/bin/gh" <<'FAKE'
#!/usr/bin/env bash
# Stand-in gh: $FAKE/<owner>/<repo>/open.json and merged.json hold the pull requests; writes go to $FAKE/log.
[ "${1:-}" = api ] || { echo "fake gh: only 'api' is supported: $*" >&2; exit 2; }
shift
method=GET; path=""; jqf=.; declare -A field=()
while [ $# -gt 0 ]; do
  case "$1" in
    -X) method="$2"; shift 2 ;;
    -f) field["${2%%=*}"]="${2#*=}"; shift 2 ;;
    --jq) jqf="$2"; shift 2 ;;
    --paginate) shift ;;
    *) path="$1"; shift ;;
  esac
done
rest="${path#repos/}"; repo="$(cut -d/ -f1,2 <<<"${rest%%\?*}")"; dir="$FAKE/$repo"
[ -d "$dir" ] || { echo "fake gh: HTTP 404 $path" >&2; exit 1; }
case "$method $path" in
  "GET repos/$repo") echo '{"default_branch": "main"}' | jq -r "$jqf" ;;
  "GET repos/$repo/pulls?state=open&per_page=100") jq -r "$jqf" "$dir/open.json" ;;
  "GET repos/$repo/pulls?state=closed&base=main&head="*)
    head="${path#*&head=}"; head="${head%%&*}"
    jq --arg h "${head#*:}" '[.[] | select(.head.ref == $h)]' "$dir/merged.json" | jq -r "$jqf" ;;
  "POST repos/$repo/pulls")
    echo "POST $repo ${field[head]} -> ${field[base]}" >>"$FAKE/log"
    [ ! -e "$dir/refuse" ] || { echo "fake gh: HTTP 403" >&2; exit 1; }
    n=$(( $(jq length "$dir/open.json") + 1 ))
    jq --argjson n "$n" --arg r "$repo" --arg h "${field[head]}" --arg b "${field[base]}" --arg t "${field[title]}" --arg d "${field[body]}" \
      '. + [{number: $n, title: $t, body: $d, html_url: "https://github.com/\($r)/pull/\($n)", head: {ref: $h, repo: {full_name: $r}}, base: {ref: $b}}]' \
      "$dir/open.json" >"$dir/new.json" && mv "$dir/new.json" "$dir/open.json"
    jq '.[-1]' "$dir/open.json" | jq -r "$jqf" ;;
  "PATCH repos/$repo/pulls/"*)
    n="${path##*/}"; echo "PATCH $repo $n${field[base]:+ -> ${field[base]}}" >>"$FAKE/log"
    if [ -e "$dir/refuse-once" ]; then rm -f -- "$dir/refuse-once"; echo "fake gh: HTTP 502" >&2; exit 1; fi
    jq --argjson n "$n" --arg t "${field[title]}" --arg d "${field[body]}" --arg b "${field[base]:-}" \
      'map(if .number == $n then .title = $t | .body = $d | (if $b != "" then .base.ref = $b else . end) else . end)' "$dir/open.json" >"$dir/new.json" && mv "$dir/new.json" "$dir/open.json"
    echo '{}' ;;
  *) echo "fake gh: unexpected call: $method $path" >&2; exit 1 ;;
esac
FAKE
chmod +x "$work/bin/gh"

# new_case <name>: a fresh "GitHub" folder for this scenario.
new_case() {
  hosts="$work/$1/git"; export FAKE="$work/$1/gh"
  summary="$work/$1/summary.md"
  mkdir -p "$hosts" "$FAKE"; : >"$FAKE/log"
  repos='[]'
}

# add_repo <owner/name> <version> [release branch]: a connected repo on that version, and a checkout to edit it in.
add_repo() {
  local bare="$hosts/$1.git"; w="$work/checkout-$RANDOM$RANDOM"
  mkdir -p "$FAKE/$1"; echo '[]' >"$FAKE/$1/open.json"; echo '[]' >"$FAKE/$1/merged.json"
  git init -q --bare -b main "$bare"
  # Like GitHub, it hands out a clone without file contents, and each file when git asks for it.
  git -C "$bare" config uploadpack.allowFilter true; git -C "$bare" config uploadpack.allowAnySHA1InWant true
  git clone -q "$bare" "$w" 2>/dev/null
  git -C "$w" switch -q -c main 2>/dev/null
  cp "$root/devops/shim/AGENT-HUB.md" "$w/AGENT-HUB.md"
  bash "$set_version" "$w/AGENT-HUB.md" "$2"
  echo app >"$w/app.txt"
  save "adopt Agent Hub"
  if [ -n "${3:-}" ]; then on "$3" main; git -C "$w" push -q origin "$3"; fi
  repos="$(jq -c --arg r "$1" '. + [$r]' <<<"$repos")"
}
# on <branch> [from]: move the checkout to that branch, as it is on "GitHub" now.
on() {
  git -C "$w" fetch -q --prune origin
  if [ -n "${2:-}" ]; then git -C "$w" switch -q -C "$1" "origin/$2" --no-track; else git -C "$w" switch -q -C "$1" "origin/$1"; fi
}
save() { git -C "$w" add -A; git -C "$w" commit -q -m "$1"; git -C "$w" push -q origin HEAD; }

# send <tag>: the update job, for real. Its answer is in $status and its summary in $summary.
send() {
  jq -n --argjson r "$repos" '{repos: $r}' >"$FAKE/repos.json"
  : >"$summary"; : >"$FAKE/log"
  env PATH="$work/bin:$PATH" GIT_ALLOW_PROTOCOL=file GH_TOKEN=x TAG="$1" REPOS_FILE="$FAKE/repos.json" GIT_SERVER="file://$hosts" \
    TODAY=2026-12-30 RETRY_SECONDS=0 GITHUB_ACTIONS=true GITHUB_STEP_SUMMARY="$summary" bash "$update" >"$FAKE/out" 2>&1
  status=$?
}
at() { git -C "$hosts/$1.git" show "$2:${3:-AGENT-HUB.md}"; }
version_at() { at "$1" "$2" | sed -n 's/^Agent Hub version: \[\(v[^]]*\)\].*/\1/p'; }
tip() { git -C "$hosts/$1.git" rev-parse "refs/heads/$2"; }
refs() { git -C "$hosts/$1.git" for-each-ref --format='%(refname) %(objectname)'; }
pr() { jq -r ".[] | select(.number == ${3:-1}) | $2" "$FAKE/$1/open.json"; }
says() { grep -qF -- "$1" "$summary" || { cat "$summary" "$FAKE/out"; return 1; }; }
old=agent-hub/v2026.12.26
rel=release/2026-12-28

goes_out_by_itself() {
  check "a new version tag starts the update job" grep -q 'gh workflow run agent-hub-update.yml .*-f tag="\$TAG"' .github/workflows/version-tag.yml
  check "the job runs the update script" grep -q 'run: bash .github/scripts/agent-hub-update.sh' .github/workflows/agent-hub-update.yml
  check "a tag pushed by hand starts it too" grep -q 'tags: \["v\*"\]' .github/workflows/agent-hub-update.yml
  check "every connected repo is on its list" jq -e '.repos | length > 0' .github/agent-hub-repos.json
  report "A new version still goes out by itself"
}

goes_into_the_release_branch() {
  new_case release; add_repo me/app v2026.12.24 release/2026-12-20
  on "$rel" main; git -C "$w" push -q origin "$rel"
  local main_before; main_before="$(tip me/app main)"
  send v2026.12.26
  check "it runs" same "$status" 0
  check "one pull request, into the newest release branch" same "$(cat "$FAKE/log")" "POST me/app $old -> $rel"
  check "the branch names the new version" same "$(version_at me/app "$old")" v2026.12.26
  check "only AGENT-HUB.md changes" same "$(git -C "$hosts/me/app.git" diff --numstat "$rel" "$old")" "$(printf '1\t1\tAGENT-HUB.md')"
  check "the title says both versions" same "$(pr me/app .title)" "Agent Hub v2026.12.26 (from v2026.12.24)"
  check "main is untouched" same "$(tip me/app main)" "$main_before"
  # A release that is already in main isn't open.
  new_case shipped; add_repo me/app v2026.12.24 "$rel"
  echo "[{\"head\": {\"ref\": \"$rel\"}, \"merged_at\": \"2026-12-29T00:00:00Z\"}]" >"$FAKE/me/app/merged.json"
  send v2026.12.26
  check "a release already in main isn't used" same "$(cat "$FAKE/log")" "POST me/app $old -> release/2026-12-30"
  # Someone's fork can use any branch name. It's not the update pull request.
  new_case fork; add_repo me/app v2026.12.24 "$rel"
  echo "[{\"number\": 1, \"html_url\": \"x\", \"head\": {\"ref\": \"agent-hub/v2026.12.25\", \"repo\": {\"full_name\": \"them/app\"}}, \"base\": {\"ref\": \"$rel\"}}]" >"$FAKE/me/app/open.json"
  send v2026.12.26
  check "a fork's pull request isn't taken for the update" same "$(cat "$FAKE/log")" "POST me/app $old -> $rel"
  # GitHub refuses the pull request: red, and the summary says what was left behind.
  new_case refused; add_repo me/app v2026.12.24 "$rel"; : >"$FAKE/me/app/refuse"
  send v2026.12.26
  check "a refused pull request turns the run red" same "$status" 1
  check "and the summary names the branch it left" says "$old"
  report "The update goes into the release branch"
}

own_commit_on_the_open_pr() {
  new_case again; add_repo me/app v2026.12.24 "$rel"
  send v2026.12.26; local first; first="$(tip me/app "$old")"
  send v2026.12.30
  check "it runs" same "$status" 0
  check "no second pull request" same "$(cat "$FAKE/log")" "PATCH me/app 1"
  check "no second update branch" same "$(refs me/app | grep -c agent-hub/)" 1
  check "one commit on top of the old one" same "$(git -C "$hosts/me/app.git" rev-parse "$old^")" "$first"
  check "the commit names the new version" grep -q 'v2026\.12\.30' <(git -C "$hosts/me/app.git" log -1 --format=%s "$old")
  check "the file names the new version" same "$(version_at me/app "$old")" v2026.12.30
  check "the title names both versions" same "$(pr me/app .title)" "Agent Hub v2026.12.30 (from v2026.12.24)"
  check "the description names the new version" grep -q 'v2026\.12\.30' <(pr me/app .body)
  check "and the one it moved from" grep -q 'v2026\.12\.24' <(pr me/app .body)
  # GitHub hiccups on the title: it's asked again, because a later run would find nothing to do.
  new_case hiccup; add_repo me/app v2026.12.24 "$rel"
  send v2026.12.26; : >"$FAKE/me/app/refuse-once"; send v2026.12.30
  check "a hiccup on the title is tried again" same "$status $(pr me/app .title)" "0 Agent Hub v2026.12.30 (from v2026.12.24)"
  # Its release shipped without it: it moves to the open one, or it would never reach main.
  new_case left-behind; add_repo me/app v2026.12.24 "$rel"
  send v2026.12.26
  echo "[{\"head\": {\"ref\": \"$rel\"}, \"merged_at\": \"2026-12-29T00:00:00Z\"}]" >"$FAKE/me/app/merged.json"
  on release/2026-12-29 main; git -C "$w" push -q origin release/2026-12-29
  send v2026.12.30
  check "a pull request into a shipped release moves to the open one" same "$(cat "$FAKE/log")" "PATCH me/app 1 -> release/2026-12-29"
  check "and the summary says so" says "moved it there from $rel"
  # Into main: opened the old way, or GitHub moved it there when its shipped release branch was deleted.
  new_case old-way; add_repo me/app v2026.12.24 "$rel"
  on "$old" main; bash "$set_version" "$w/AGENT-HUB.md" v2026.12.26; save "chore: follow Agent Hub v2026.12.26"
  echo "[{\"number\": 1, \"html_url\": \"https://github.com/me/app/pull/1\", \"head\": {\"ref\": \"$old\", \"repo\": {\"full_name\": \"me/app\"}}, \"base\": {\"ref\": \"main\"}}]" >"$FAKE/me/app/open.json"
  send v2026.12.30
  check "one aimed at main gets the new version" same "$(version_at me/app "$old")" v2026.12.30
  check "and moves to the open release branch" same "$(cat "$FAKE/log")" "PATCH me/app 1 -> $rel"
  check "and the summary says so" says "moved it there from main"
  report "Each new version is its own commit on the open pull request"
}

never_moved_back() {
  local tag before
  new_case back; add_repo me/app v2026.12.24 "$rel"
  send v2026.12.30b; before="$(refs me/app)"
  for tag in v2026.12.30b v2026.12.30 v2026.12.26; do
    send "$tag"
    check "$tag: it runs" same "$status" 0
    check "$tag: no pull request writes" same "$(cat "$FAKE/log")" ""
    check "$tag: no branch moves" same "$(refs me/app)" "$before"
    check "$tag: the summary says so" says "already names v2026.12.30b"
  done
  new_case back-base; add_repo me/app v2026.12.30; before="$(refs me/app)"
  send v2026.12.26
  check "a repo on a newer version is left alone, with no release branch made" same "$(refs me/app)" "$before"
  check "and the summary says so" says "already on v2026.12.30"
  report "An open pull request is never moved back"
}

other_commits_stay() {
  new_case others; add_repo me/app v2026.12.24 "$rel"
  send v2026.12.26
  on "$old"; echo mine >"$w/mine.txt"; save "my own commit"
  local mine; mine="$(tip me/app "$old")"
  send v2026.12.30
  check "the new commit sits on top of it" same "$(git -C "$hosts/me/app.git" rev-parse "$old^")" "$mine"
  check "its file is still there" same "$(at me/app "$old" mine.txt)" mine
  report "Other commits on the open pull request stay"
}

conflict_settled_by_script() {
  local before
  new_case conflict; add_repo me/app v2026.12.24 "$rel"
  send v2026.12.26; before="$(tip me/app "$old")"
  on "$rel"; bash "$set_version" "$w/AGENT-HUB.md" v2026.12.25; echo more >>"$w/app.txt"; save "another update went in"
  check_not "the two really conflict" git -C "$hosts/me/app.git" merge-tree --write-tree "$rel" "$old"
  send v2026.12.30
  check "it runs" same "$status" 0
  check "the new commit merges the release branch in" same "$(git -C "$hosts/me/app.git" log -1 --format=%P "$old")" "$before $(tip me/app "$rel")"
  check "the conflict is gone" git -C "$hosts/me/app.git" merge-tree --write-tree "$rel" "$old"
  check "with Agent Hub's newest copy" same "$(version_at me/app "$old")" v2026.12.30
  check "no conflict marks are left" same "$(at me/app "$old" | grep -c '^[<=>]\{7\}')" 0
  check "the release branch's other work came along" same "$(at me/app "$old" app.txt | tail -n 1)" more
  check "the pull request still changes one file" same "$(git -C "$hosts/me/app.git" diff --name-only "$rel" "$old")" AGENT-HUB.md

  # Both sides already name the same version, so only the new commit itself makes the conflict.
  new_case same-both; add_repo me/app v2026.12.24 "$rel"
  send v2026.12.26
  on "$rel"; bash "$set_version" "$w/AGENT-HUB.md" v2026.12.26; save "the same update by hand"
  send v2026.12.30
  check "a conflict the new version makes is settled too" git -C "$hosts/me/app.git" merge-tree --write-tree "$rel" "$old"
  check "with the new version" same "$(version_at me/app "$old")" v2026.12.30

  # A conflict in a file of the repo's own isn't this script's to settle.
  new_case own-conflict; add_repo me/app v2026.12.24 "$rel"
  send v2026.12.26
  on "$old"; echo left >"$w/app.txt"; save "left"
  on "$rel"; echo right >"$w/app.txt"; save "right"
  send v2026.12.30
  check "the repo's own file is left as it was" same "$(at me/app "$old" app.txt)" left
  check "the new version still goes in" same "$(version_at me/app "$old")" v2026.12.30
  check "the summary names the file in conflict" says "app.txt"
  check "so does the pull request" grep -q 'app\.txt' <(pr me/app .body)

  # File names come from the repo: they can't start a line of their own in the log, summary or pull request.
  new_case odd-names; add_repo me/app v2026.12.24 "$rel"
  local odd=$'a\r::error::made-up\n## Heading ##[error]made-up'
  send v2026.12.26
  on "$old"; echo left >"$w/$odd"; echo left >"$w/"$'AGENT-HUB.md\n'; save "left"
  on "$rel"; echo right >"$w/$odd"; echo right >"$w/"$'AGENT-HUB.md\n'; save "right"
  send v2026.12.30
  check_not "no odd line in the log or summary" grep -qE $'\r|^::error|^## Heading' "$FAKE/out" "$summary"
  check_not "nor in the pull request" grep -qE $'\r|^::error|^## Heading' <(pr me/app .body)
  check_not "nor anything GitHub could read as a command" grep -qF '##[' "$FAKE/out"
  check "the conflict is still said" says "merge conflict"
  # A name that only looks like AGENT-HUB.md isn't it.
  new_case look-alike; add_repo me/app v2026.12.24 "$rel"
  send v2026.12.26
  on "$old"; echo left >"$w/"$'AGENT-HUB.md\n'; save "left"
  on "$rel"; echo right >"$w/"$'AGENT-HUB.md\n'; save "right"
  send v2026.12.30
  check "a look-alike file isn't settled with conflict marks in it" same "$(at me/app "$old" $'AGENT-HUB.md\n')" left
  new_case odd-branch; add_repo me/app v2026.12.24 'release/z<img/src=x>@someone'
  send v2026.12.26
  check "an odd release branch name is refused" same "$status$(cat "$FAKE/log")" 1
  check_not "and not repeated in the summary" says '<img'
  # The same, when the open pull request already names this version.
  new_case odd-base; add_repo me/app v2026.12.24 "$rel"
  send v2026.12.26
  jq '.[0].base.ref = "release/z<img/src=x>@someone"' "$FAKE/me/app/open.json" >"$FAKE/x" && mv "$FAKE/x" "$FAKE/me/app/open.json"
  send v2026.12.26
  check_not "nor when there's nothing to add" says '<img'

  check "the conflict check leaves update branches alone" bash .github/scripts/test-merge-conflict-check.sh
  check "and has a test that says so" grep -q 'agent-hub/v' .github/scripts/test-merge-conflict-check.sh
  report "A conflict on the update branch is settled without Claude"
}

hand_edit_flagged() {
  new_case hand; add_repo me/app v2026.12.24 "$rel"
  send v2026.12.26
  check_not "no edit, no flag" says "edited by hand"
  # On the release branch, right under the version line, so it conflicts too.
  on "$rel"; sed -i 's/^- Branches, stories.*/- My own rule./' "$w/AGENT-HUB.md"; bash "$set_version" "$w/AGENT-HUB.md" v2026.12.25; save "by hand"
  send v2026.12.30
  check "the edit is still there" grep -q '^- My own rule\.$' <(at me/app "$old")
  check "the version still moves" same "$(version_at me/app "$old")" v2026.12.30
  check "the summary names the file" says "AGENT-HUB.md was edited by hand"
  check "the pull request names it too" grep -q 'AGENT-HUB.md was edited by hand' <(pr me/app .body)

  new_case hand-new; add_repo me/app v2026.12.24 "$rel"
  on "$rel"; echo "- An extra line." >>"$w/AGENT-HUB.md"; save "by hand"
  send v2026.12.26
  check "a new pull request keeps the edit" grep -q '^- An extra line\.$' <(at me/app "$old")
  check "and flags it" grep -q 'AGENT-HUB.md was edited by hand' <(pr me/app .body)
  check "and so does the summary" says "AGENT-HUB.md was edited by hand"

  # Two different edits of the same line: neither is thrown away.
  new_case hand-both; add_repo me/app v2026.12.24 "$rel"
  send v2026.12.26
  on "$old"; sed -i 's/^- Branches, stories.*/- Left rule./' "$w/AGENT-HUB.md"; save "left"
  on "$rel"; sed -i 's/^- Branches, stories.*/- Right rule./' "$w/AGENT-HUB.md"; save "right"
  send v2026.12.30
  check "the update branch keeps its edit" grep -q '^- Left rule\.$' <(at me/app "$old")
  check "the conflict is left for the owner, and said" says "conflict"

  new_case hand-broken; add_repo me/app v2026.12.24 "$rel"
  on "$rel"; sed -i '/^Agent Hub version/d' "$w/AGENT-HUB.md"; save "by hand"
  local before; before="$(refs me/app)"
  send v2026.12.26
  check "no version line: nothing changes" same "$(refs me/app)" "$before"
  check "and the summary names the file" says "AGENT-HUB.md was edited by hand"
  report "A hand edit to an Agent Hub file is flagged, not fixed"
}

release_branch_made() {
  new_case cut; add_repo me/app v2026.12.24
  send v2026.12.26
  check "it runs" same "$status" 0
  check "the release branch is cut from main" same "$(tip me/app release/2026-12-30)" "$(tip me/app main)"
  check "the pull request goes into it" same "$(cat "$FAKE/log")" "POST me/app $old -> release/2026-12-30"
  check "the summary says it made the branch" says "made release/2026-12-30"
  # Today's release already shipped: the next letter, like version tags.
  new_case cut-again; add_repo me/app v2026.12.24 release/2026-12-30
  echo '[{"head": {"ref": "release/2026-12-30"}, "merged_at": "2026-12-30T00:00:00Z"}]' >"$FAKE/me/app/merged.json"
  send v2026.12.26
  check "a second release that day gets a letter" same "$(cat "$FAKE/log")" "POST me/app $old -> release/2026-12-30b"
  # It shipped and its branch was deleted: the name still isn't used again.
  new_case cut-deleted; add_repo me/app v2026.12.24
  echo '[{"head": {"ref": "release/2026-12-30"}, "merged_at": "2026-12-30T00:00:00Z"}]' >"$FAKE/me/app/merged.json"
  send v2026.12.26
  check "a shipped release's name isn't used again" same "$(cat "$FAKE/log")" "POST me/app $old -> release/2026-12-30b"
  report "No open release branch, so one is made"
}

summary_per_repo() {
  new_case many
  add_repo me/new v2026.12.24 "$rel"; add_repo me/adds v2026.12.24 "$rel"; add_repo me/current v2026.12.30 "$rel"
  repos='["me/adds"]'; send v2026.12.26
  repos='["me/new","me/adds","me/current","me/gone"]'; send v2026.12.30
  check "a repo it can't read turns the run red" same "$status" 1
  check "one line per repo" same "$(grep -c '^- me/' "$summary")" 4
  check "opened, with the link and branch" says "- me/new: opened https://github.com/me/new/pull/1 into $rel"
  check "added to, with the link and branch" says "- me/adds: added v2026.12.30 to https://github.com/me/adds/pull/1 into $rel"
  check "nothing to do, and why" says "- me/current: already on v2026.12.30"
  check "couldn't, and why" says "- me/gone: **couldn't read"
  # On GitHub, one line tells it to hide the login. Nothing else may print it.
  check_not "the login is never printed" grep -qi 'authorization\|eC1hY2Nlc3' <(grep -hv '^::add-mask::' "$FAKE/out" "$summary")
  check "GitHub is told to hide it" same "$(grep -c '^::add-mask::' "$FAKE/out")" 1
  report "The run summary names the branch for each repo"
}

goes_out_by_itself
goes_into_the_release_branch
own_commit_on_the_open_pr
never_moved_back
other_commits_stay
conflict_settled_by_script
hand_edit_flagged
release_branch_made
summary_per_repo
if [ "$failed" -gt 0 ]; then echo "$failed scenario(s) failed."; exit 1; fi
echo "All scenarios passed."
