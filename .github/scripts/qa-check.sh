#!/usr/bin/env bash
# Hyma's check inside GitHub: everything around the Claude step in .github/workflows/qa-check.yml.
# She checks a whole release once, on its pull request into main, and a hotfix. Rules: agents/qa.md.
# Stories: docs/requirements/features/hyma-in-github.feature (tests: test-qa-status.sh) and
# hyma-on-release.feature (tests: tests/hyma-on-release.sh).
#
# Usage:
#   qa-check.sh decide                            is it time to check, and which commit? (go, pr, sha, base, fix)
#   qa-check.sh tests <checkout> <base> <out dir> [fix]  runs every test in that checkout; fix=true
#                                                 also runs its new tests without the fix
#   qa-check.sh inputs <pr> <sha> <out dir>       writes the story, the diff and the check results
#   qa-check.sh posted <pr> <sha> [since]         did her report arrive? If not, says so on the pull request
#
# decide's env: EVENT, HEAD_BRANCH and HEAD_SHA (when a workflow finished) or PR_NUMBER, SECRET_SET.
set -euo pipefail

# The release gate's own readers (its pull request, checks, stories and Vera's report), so the two
# never disagree about what a security story or a finished check is.
# shellcheck source=/dev/null
source "$(dirname "${BASH_SOURCE[0]}")/../../devops/template/.github/scripts/release-gate.sh"
REPO="${GITHUB_REPOSITORY:?GITHUB_REPOSITORY is not set}"
# shellcheck disable=SC2034 # the gate's functions read it
CONFIG="${GATE_CONFIG:-.github/release-gate.json}"
OWNER="${REPO%%/*}"
PR=""
NOTE_MARKER='<!-- hyma-in-github -->'
WORDS='^docs/|\.md$' # files that hold only words

out() { printf '%s\n' "$1" >>"${GITHUB_OUTPUT:-/dev/stdout}"; }
stop() { echo "Hyma doesn't start: $1"; out "go=false"; exit 0; }
# stuck <sha> <why>: stop, and say so on the pull request, because nothing will start her again by itself.
stuck() {
  note "Hyma (QA) couldn't start in GitHub on commit $1: $2 Run **Hyma (QA) in GitHub** again from the Actions tab once that's sorted, or a Claude session has to check this pull request (\`agents/qa.md\`). This is not a pass."
  stop "$2"
}
# color <pending|success> <text>: her own "Hyma (QA)" check on the newest commit.
color() { gh api "repos/$REPO/statuses/$(pr_field .head.sha)" -f state="$1" -f context="Hyma (QA)" -f description="$2" >/dev/null; }
comments() { get_all "repos/$REPO/issues/$PR/comments?per_page=100"; }

# note <text>: the one comment this workflow keeps on a pull request, edited if it's already there.
# It never starts with Hyma's name line, so nothing can read it as her report.
note() {
  local id body="$1"$'\n\n'"$NOTE_MARKER"
  id="$(comments | jq -r --arg m "$NOTE_MARKER" \
    '[.[] | select(.user.login == "github-actions[bot]" and (.body | contains($m)))] | last | .id // empty')"
  if [ -n "$id" ]; then gh api -X PATCH "repos/$REPO/issues/comments/$id" -f body="$body" >/dev/null
  else gh api -X POST "repos/$REPO/issues/$PR/comments" -f body="$body" >/dev/null; fi
}

# has_report <sha> [since, ISO time]: her report on that commit is there, posted since then, with its
# first three lines in the right shape.
has_report() {
  comments | jq -e --arg owner "$OWNER" --arg sha "$1" --arg since "${2:-}" 'any(.[];
    (.created_at // "") >= $since and
    (.user.login == $owner or .user.login == "claude[bot]")
    and ((.body | split("\n") | map(sub("\\s+$"; "")))
      | .[0] == "**Hyma (QA)**" and (.[1] // "" | test("^QA result: (pass|fail)$")) and .[2] == "Commit checked: " + $sha))' >/dev/null
}

# unfinished <sha>: the checks she still has to wait for, one per line. A required check that was
# skipped (the draft's run) or cancelled (a newer run took its place) has no result yet. The
# release gate waits for her, so she never waits for it.
unfinished() {
  check_runs_for "$1" | jq -r --arg required "$(required_checks)" '
    (.check_runs | group_by(.name) | map(max_by(.id)) | map(select(.name != "Release gate"))) as $newest
    | ($required | split("\n") | map(select(. != ""))) as $required
    | [$newest[] | select(.status != "completed") | .name]
      + [$required[] | . as $n | select(any($newest[]; .name == $n and .status == "completed"
          and .conclusion != "skipped" and .conclusion != "cancelled") | not)]
    | unique | .[]'
}

is_release() { [[ "$(pr_field .base.ref)" == main && "$(pr_field .head.ref)" == release/* ]]; }

# load_stories: the stories she checks, into $stories, one path per line. For a hotfix, the ones it
# links. For a release, the ones built by the pull requests merged into it, minus any taken back out.
# A story that was only written or planned isn't built: its pull request changes nothing outside
# docs/requirements/, or the story's "# Branch:" line names another branch and it's still a draft or
# only words changed.
# Fails when GitHub won't give a list or a story, so a half-read release never looks small.
load_stories() {
  local merged pull n head title links other path text files
  # built: a story's path -> the branches that built it. links_of, dropped: what each pull request links or took out.
  # code: 1 when one of them changed more than words.
  local -A built=() links_of=() dropped=() code=()
  stories=""
  if ! is_release; then stories="$(linked_stories)"; return 0; fi
  merged="$(get_all "repos/$REPO/pulls?state=closed&base=$(pr_field .head.ref)&per_page=100" |
    jq -c 'map(select(.merged_at != null)) | sort_by(.merged_at) | .[]')" || return 1
  while IFS= read -r pull; do
    [ -n "$pull" ] || continue
    n="$(jq -r .number <<<"$pull")"; head="$(jq -r .head.ref <<<"$pull")"; title="$(jq -r .title <<<"$pull")"
    links="$(pr_json="$pull" linked_stories)"
    # GitHub's Revert button names only the pull request it undoes.
    other="$(jq -r '.body // ""' <<<"$pull" | grep -oE 'Reverts [^ ]*#[0-9]+' | sed -n '1s/.*#//p' || true)"
    if [[ "$title" == 'Reapply "'* || "$title" == 'Revert "Revert '* ]]; then
      links+=$'\n'"${other:+${dropped[$other]:-}}" # put back in
    elif [[ "$head" == revert-* ]] || pr_json="$pull" is_revert; then
      dropped[$n]="$links"$'\n'"${other:+${links_of[$other]:-}}"
      while IFS= read -r path; do
        if [ -n "$path" ]; then unset "built[$path]"; fi
      done <<<"${dropped[$n]}"
      continue
    fi
    links_of[$n]="$links"
    [ -n "${links//$'\n'/}" ] || continue
    files="$(get_all "repos/$REPO/pulls/$n/files?per_page=100" | jq -r '.[].filename')" || return 1
    grep -qv '^docs/requirements/' <<<"$files" || continue
    while IFS= read -r path; do
      [ -n "$path" ] || continue
      built[$path]+=" $head "
      if grep -qvE "$WORDS" <<<"$files"; then code[$path]=1; fi
    done <<<"$links"
  done <<<"$merged"
  for path in "${!built[@]}"; do
    if text="$(gh api "repos/$REPO/contents/$path?ref=$(pr_field .head.sha)" 2>&1)"; then
      text="$(jq -r '.content // ""' <<<"$text" | base64 -d)" || return 1
      if [[ "$text" == "# Status: draft"* || -z "${code[$path]:-}" ]] && ! names_a_branch "$text" "${built[$path]}"; then continue; fi
    elif [[ "$text" != *"HTTP 404"* ]]; then
      return 1
    fi # a file that's gone since stays on the list, so she says so
    stories+="$path"$'\n'
  done
  stories="$(sort <<<"$stories" | sed '/^$/d')"
}

# names_a_branch <story text> <branches>: its "# Branch:" line names one of them.
names_a_branch() {
  local line b
  line="$(grep -E '^# Branch:' <<<"$1" || true)"
  for b in $2; do
    if grep -qwF -- "$b" <<<"$line"; then return 0; fi
  done
  return 1
}

# nothing_built: only stories or docs changed, so there's nothing to check. A file list GitHub
# wouldn't give in full never counts. Call load_stories first.
nothing_built() {
  local files
  load_changed_files || return 1
  files="$(changed_files)"
  [ -n "$files" ] || return 1
  if ! grep -qv '^docs/requirements/' <<<"$files"; then return 0; fi
  [ -z "$stories" ] && ! grep -qvE "$WORDS" <<<"$files"
}

decide() {
  local sha base head waiting deadline p path fix=false
  if [ "$EVENT" = workflow_run ]; then
    PR="$(gh api "repos/$REPO/pulls?state=open&head=$OWNER:$HEAD_BRANCH&per_page=100" |
      jq -r --arg sha "$HEAD_SHA" '[.[] | select(.head.sha == $sha)] | first | .number // empty')"
    [ -n "$PR" ] || stop "no open pull request has $HEAD_SHA as its newest commit. It may have a newer commit."
  else
    PR="$PR_NUMBER"
  fi
  [[ "$PR" =~ ^[0-9]+$ ]] || { echo "Not a pull request number: $PR"; exit 2; }

  load_pr
  sha="$(pr_field .head.sha)"; base="$(pr_field .base.ref)"; head="$(pr_field .head.ref)"
  [ "$(pr_field .draft)" != true ] || stop "#$PR is a draft."
  if [[ "$base" == release/* ]]; then
    stop "#$PR goes into a release branch, so it gets the quick check only. Hyma checks the whole release once, on its pull request into main."
  fi
  if [ "$(pr_field .state)" != open ] || [ "$(pr_field .head.repo.full_name)" != "$REPO" ] ||
     [ "$base" != main ] || [[ "$head" != release/* && "$head" != hotfix/* ]]; then
    stop "#$PR isn't an open release or hotfix pull request from this repo into main."
  fi
  if [ "$EVENT" != workflow_dispatch ] && has_report "$sha"; then stop "she already reported on $sha."; fi
  load_stories || stuck "$sha" "GitHub wouldn't give the list of what was built, so she couldn't read every story."
  if nothing_built; then
    color success "Nothing was built, so there is nothing to check"
    stop "nothing was built: #$PR only changes stories or docs."
  fi
  # A merge the release gate made starts no other workflow, so qa-status.yml never saw this commit.
  if [ "$EVENT" = workflow_dispatch ]; then color pending "Waiting for Hyma (QA) to check this commit"; fi

  deadline=$(( $(date +%s) + ${QA_MAX_WAIT:-900} ))
  while :; do
    waiting="$(unfinished "$sha")" || waiting="GitHub didn't list them"
    [ -n "$waiting" ] || break
    if (( $(date +%s) >= deadline )); then stuck "$sha" "these checks aren't finished: ${waiting//$'\n'/, }."; fi
    sleep "${QA_POLL:-20}"
  done

  # On a hotfix, Marie first when it's visual, then Vera when it's a security story (agents/qa.md, When
  # she checks). In a release, the gate asked for both on each feature before it merged.
  problems=()
  if ! is_release; then
    if has_label visual-change &&
      [ "$(newest_report 'Marie (Design)' 'Design result')" != pass ]; then stop "Marie hasn't passed $sha yet. Her pass starts this again."; fi
    check_security
  fi
  if (( ${#problems[@]} )); then
    for p in "${problems[@]}"; do
      # Anything but Vera's missing or failed report means the gate couldn't read a story.
      [[ "$p" == *Vera* ]] || stuck "$sha" "$p"
    done
    stop "Vera hasn't passed $sha yet. Her pass starts this again."
  fi

  if [ "${SECRET_SET:-true}" != true ]; then
    note "Hyma (QA) couldn't run in GitHub: this repo has no \`CLAUDE_CODE_OAUTH_TOKEN\` secret. So a Claude session has to check this pull request (\`agents/qa.md\`). This is not a pass."
    stop "there's no CLAUDE_CODE_OAUTH_TOKEN secret."
  fi
  while IFS= read -r path; do
    if [ -n "$path" ] && story_at "$path" "$sha" | grep '^# From issue:' >/dev/null; then fix=true; fi
  done <<<"$stories"
  out "pr=$PR"; out "sha=$sha"; out "base=$base"; out "fix=$fix"; out "go=true"
  echo "Hyma checks #$PR at $sha."
}

# test_files: this repo's test scripts (agents/qa.md, item 7), from the folder it's run in.
test_files() {
  local f
  for f in tests/*.sh tests/*.py .github/scripts/test-* devops/claude-global/hooks/test-*.sh devops/template/.github/scripts/test-*.sh \
    .github/scripts/rulebook-check.py .github/scripts/model-check.py; do
    if [ -f "$f" ]; then printf '%s\n' "$f"; fi
  done
}

# run_tests <list of files on stdin, results file>: eight at a time, in the current folder. The tests that read
# what the release gate's long tests printed go last, so those run once, as in CI. The file
# starts with the counts and every failure, then holds each script's whole output.
run_tests() {
  local logs f code gate_tests ran=0 failed=0 unsure=0 summary=""
  logs="$(mktemp -d)"
  cat >"$logs/list"
  gate_tests="$logs/log-devops_template_.github_scripts_test-release-gate.sh"
  run_these() { # run_these <file listing them>
    # shellcheck disable=SC2016 # expanded by the inner bash
    xargs -r -P 8 -I{} bash -c '
    log="$1/log-$(tr / _ <<<"$2")"
    case "$2" in *.py) run=python3 ;; *) run=bash ;; esac
    timeout 600 "$run" "$2" >"$log" 2>&1 </dev/null; echo "$? $2" >"$log.code"' _ "$logs" {} <"$1"
  }
  xargs -r grep -l GATE_TESTS_OUT <"$logs/list" >"$logs/then" || true
  grep -vxFf "$logs/then" "$logs/list" >"$logs/first" || true
  run_these "$logs/first"
  GATE_TESTS_OUT="$gate_tests" run_these "$logs/then"
  for f in "$logs"/*.code; do
    [ -f "$f" ] || continue
    read -r code name <"$f"
    ran=$((ran + 1))
    # The same rule as CI's "Every test in the repo" step: a test that only lacked something it
    # needs (like pwsh) says NOT VERIFIED, has no FAIL line, and ends with 3 (or 0).
    if [[ "$code" = [03] ]] && grep -q '^NOT VERIFIED' "${f%.code}" && ! grep -qE '^ *FAIL' "${f%.code}"; then
      unsure=$((unsure + 1)); summary+="NOT VERIFIED, part of it couldn't run here: $name"$'\n'
    elif [ "$code" != 0 ] || grep -qE '^ *FAIL' "${f%.code}"; then
      failed=$((failed + 1)); summary+="FAILED (exit $code): $name"$'\n'
    fi
  done
  {
    printf '%s test scripts ran, %s failed, %s partly not verified\n%s' "$ran" "$failed" "$unsure" "$summary"
    for f in "$logs"/*.code; do
      [ -f "$f" ] || continue
      read -r code name <"$f"
      printf '\n===== %s (exit %s)\n' "$name" "$code"
      cat "${f%.code}"
    done
  } >"$1"
  rm -rf "$logs"
  head -n $((failed + unsure + 1)) "$1"
}

tests() {
  local checkout="$1" base="origin/$2" dir changed old
  mkdir -p "$3"; dir="$(cd "$3" && pwd)"
  cd "$checkout"
  test_files | run_tests "$dir/tests.txt"
  : >"$dir/without-fix.txt"
  # A fix story's own tests run once more on the release branch without the fix, where they must
  # fail (agents/qa.md, item 8). Only the test files are copied over.
  changed="$(git diff --name-only --diff-filter=d "$base...HEAD")"
  if [ "${4:-}" = true ]; then
    old="$(mktemp -d)"
    git worktree add -q --detach "$old" "$base"
    comm -12 <(test_files | sort) <(sort <<<"$changed") | while IFS= read -r f; do
      mkdir -p "$old/$(dirname "$f")"; cp "$f" "$old/$f"; printf '%s\n' "$f"
    done >"$dir/fix-tests"
    ( cd "$old" && run_tests "$dir/without-fix.txt" <"$dir/fix-tests" )
    rm "$dir/fix-tests"; git worktree remove --force "$old"
  fi
}

# The pull request's description is only searched for story links; its words are never passed on.
inputs() {
  local sha="$2" dir="$3" path
  PR="$1"
  mkdir -p "$dir/stories"
  load_pr
  load_stories || { echo "GitHub wouldn't give every story."; return 1; }
  while IFS= read -r path; do
    [ -n "$path" ] || continue
    git show "$sha:$path" >"$dir/stories/$(basename "$path")" ||
      echo "$path isn't on $sha: it was removed or renamed after its story was built. That's not a failure by itself. Say so in the report." >"$dir/stories/$(basename "$path")"
  done <<<"$stories"
  if [ -z "$(ls "$dir/stories")" ] && is_release; then
    echo "No pull request in this release links a built story, so there are no scenarios. Decide from the whole test suite and the GitHub checks, and say in the report that this code has no story." >"$dir/stories/no-story.txt"
  elif [ -z "$(ls "$dir/stories")" ]; then
    echo "The pull request links no story file, so there are no scenarios to check. That's a QA result: fail." >"$dir/stories/no-story.txt"
  fi
  git diff "origin/$(pr_field .base.ref)...$sha" >"$dir/diff.patch"
  check_runs_for "$sha" | jq -r '.check_runs | group_by(.name) | map(max_by(.id)) | .[]
    | select(.name != "Release gate") | "\(.name): \(.conclusion // .status) (\(.html_url))"' >"$dir/checks.txt"
}

posted() {
  PR="$1"
  if has_report "$2" "${3:-}"; then echo "Her report on $2 is posted."; return 0; fi
  note "Hyma (QA) couldn't finish in GitHub: no report in her format came back for commit $2 ([run](${RUN_URL:-})). Run it again from the Actions tab, or a Claude session has to check this pull request (\`agents/qa.md\`). This is not a pass."
  echo "No report from her on $2."
  return 1
}

case "${1:-}" in
  decide | tests | inputs | posted) "$@" ;;
  *) echo "usage: qa-check.sh decide | tests | inputs | posted"; exit 2 ;;
esac
