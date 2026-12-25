#!/usr/bin/env bash
# Hyma's pull request check inside GitHub: everything around the Claude step in
# .github/workflows/qa-check.yml. Rules: agents/qa.md.
# Story: docs/requirements/features/hyma-in-github.feature. Tests: test-qa-status.sh.
# With AGENT=vera it does the same for Vera's review in .github/workflows/security-check.yml (agents/security.md).
# Story: docs/requirements/features/vera-in-github.feature. Tests: test-security-check.sh.
#
# Usage:
#   qa-check.sh decide                            is it time to check, and which commit? (go, pr, sha, base, fix)
#   qa-check.sh tests <checkout> <base> <out dir> [fix]  runs every test in that checkout; fix=true
#                                                 also runs its new tests without the fix
#   qa-check.sh inputs <pr> <sha> <out dir>       writes the story, the diff and the check results
#                                                 (for Vera also her last report and what changed since)
#   qa-check.sh post <pr> <sha> <report file>     posts Vera's report (result)
#   qa-check.sh start_hyma <pr> <sha>             starts Hyma's workflow after Vera's pass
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
case "${AGENT:-hyma}" in
  hyma) AGENT=hyma NAME='Hyma (QA)' LABEL='QA result' BOT='claude[bot]' RULES=agents/qa.md JOB='check this pull request' ;;
  vera) NAME='Vera (Security)' LABEL='Security result' BOT='github-actions[bot]' RULES=agents/security.md JOB='run her on this pull request' ;;
  *) echo "Unknown AGENT: $AGENT"; exit 2 ;;
esac
FIRST="${NAME%% *}"
NOTE_MARKER="<!-- $AGENT-in-github -->"

out() { printf '%s\n' "$1" >>"${GITHUB_OUTPUT:-/dev/stdout}"; }
stop() { echo "$FIRST doesn't start: $1"; out "go=false"; exit 0; }
# stuck <sha> <why>: stop, and say so on the pull request, because nothing will start her again by itself.
stuck() {
  note "$NAME couldn't start in GitHub on commit $1: $2 Run **$NAME in GitHub** again from the Actions tab once that's sorted, or a Claude session has to $JOB (\`$RULES\`). This is not a pass."
  stop "$2"
}
comments() { get_all "repos/$REPO/issues/$PR/comments?per_page=100"; }

# note <text>: the one comment this workflow keeps on a pull request, edited if it's already there.
# It never starts with the agent's bold name line, so nothing can read it as a report.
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
  comments | jq -e --arg owner "$OWNER" --arg sha "$1" --arg since "${2:-}" --arg name "$NAME" --arg label "$LABEL" --arg bot "$BOT" 'any(.[];
    (.created_at // "") >= $since and
    (.user.login == $owner or .user.login == $bot)
    and ((.body | split("\n") | map(sub("\\s+$"; "")))
      | .[0] == "**\($name)**" and (.[1] // "" | test("^\($label): (pass|fail)$")) and .[2] == "Commit checked: " + $sha))' >/dev/null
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

# security_kind <sha>: "launch", "yes", "unread" when GitHub didn't give a story, "untagged" for a hotfix with
# no "# Security:" line anywhere, or nothing when no linked story is a security story. Read on main too, like
# the gate does, so a branch can't switch it off.
security_kind() {
  local path ref text why kind="" tagged=0
  while IFS= read -r path; do
    [ -n "$path" ] || continue
    for ref in main "$1"; do
      text="$(story_at "$path" "$ref")"
      if [ -z "$text" ]; then
        # A story that isn't on main yet is normal. Anything else unread must never look like "not a security story".
        why="$(gh api "repos/$REPO/contents/$path?ref=main" 2>&1 >/dev/null || true)"
        if [ "$ref" != main ] || [[ "$why" != *"HTTP 404"* ]]; then kind="${kind:-unread}"; fi
        continue
      fi
      if grep -qiE '^#[[:space:]]*security:' <<<"$text"; then tagged=1; fi
      is_security_story "$text" || continue
      if [ "$kind" = unread ]; then kind=""; fi
      kind="${kind:-yes}"
      if grep -qiE '^[[:space:]*_]*#[[:space:]#*_]*security[^[:alnum:]]+launch' <<<"$text"; then kind=launch; fi
    done
  done < <(linked_stories)
  if [ -z "$kind" ] && (( ! tagged )) && [[ "$(pr_field .head.ref)" == hotfix/* ]]; then kind=untagged; fi
  printf '%s' "$kind"
}

decide() {
  local sha base head waiting deadline p path kind fix=false
  if [ "$EVENT" = workflow_run ]; then
    PR="$(ask "repos/$REPO/pulls?state=open&head=$OWNER:$HEAD_BRANCH&per_page=100" |
      jq -r --arg sha "$HEAD_SHA" '[.[] | select(.head.sha == $sha)] | first | .number // empty')"
    [ -n "$PR" ] || stop "no open pull request has $HEAD_SHA as its newest commit. It may have a newer commit."
  else
    PR="$PR_NUMBER"
  fi
  [[ "$PR" =~ ^[0-9]+$ ]] || { echo "Not a pull request number: $PR"; exit 2; }

  load_pr
  sha="$(pr_field .head.sha)"; base="$(pr_field .base.ref)"; head="$(pr_field .head.ref)"
  [ "$(pr_field .draft)" != true ] || stop "#$PR is a draft."
  if [ "$(pr_field .state)" != open ] || [ "$(pr_field .head.repo.full_name)" != "$REPO" ] ||
     ! { [[ "$base" == release/* ]] || [[ "$base" == main && "$head" == hotfix/* ]]; }; then
    stop "#$PR isn't an open pull request from this repo into a release branch (or a hotfix into main)."
  fi
  if [ "$EVENT" != workflow_dispatch ]; then
    # Vera's has to count at the gate too, so a pass that only looks like hers never keeps her from starting.
    if has_report "$sha"; then
      if [ "$AGENT" = hyma ] || [[ "$(newest_report "$NAME" "$LABEL")" = @(pass|fail) ]]; then stop "she already reported on $sha."; fi
    fi
  fi

  deadline=$(( $(date +%s) + ${QA_MAX_WAIT:-900} ))
  while :; do
    waiting="$(unfinished "$sha")" || waiting="GitHub didn't list them"
    [ -n "$waiting" ] || break
    if (( $(date +%s) >= deadline )); then stuck "$sha" "these checks aren't finished: ${waiting//$'\n'/, }."; fi
    sleep "${QA_POLL:-20}"
  done

  # Marie first on a visual change, then Vera on a security story (agents/qa.md, When she checks).
  if has_label visual-change && ! comments | jq -e --arg owner "$OWNER" --arg sha "${sha:0:7}" \
    'any(.[]; .user.login == $owner and (.body | startswith("**Marie (Design)**") and contains($sha)))' >/dev/null; then
    stop "Marie hasn't reviewed $sha yet. Her review starts this again."
  fi
  problems=()
  if [ "$AGENT" = vera ]; then
    kind="$(security_kind "$sha")"
    [ -n "$kind" ] || stop "#$PR has no security story."
    [ "$kind" != unread ] || stuck "$sha" "GitHub didn't give a story it links, so it can't tell whether it's a security story."
    [ "$kind" != untagged ] || stuck "$sha" "this hotfix links no story with a \`# Security:\` line. If it touches the list in \`guides/security.md\`, she has to review it."
    [ "$kind" != launch ] || stuck "$sha" "its story is tagged \`# Security: launch\`, and the launch check runs in a Claude session on Opus, never here."
  else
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
    note "$NAME couldn't run in GitHub: this repo has no \`CLAUDE_CODE_OAUTH_TOKEN\` secret. So a Claude session has to $JOB (\`$RULES\`). This is not a pass."
    stop "there's no CLAUDE_CODE_OAUTH_TOKEN secret."
  fi
  while IFS= read -r path; do
    if [ -n "$path" ] && story_at "$path" "$sha" | grep '^# From issue:' >/dev/null; then fix=true; fi
  done < <(linked_stories)
  out "pr=$PR"; out "sha=$sha"; out "base=$base"; out "fix=$fix"; out "go=true"
  echo "$FIRST checks #$PR at $sha."
}

# test_files: this repo's test scripts (agents/qa.md, item 7), from the folder it's run in.
test_files() {
  local f
  for f in tests/*.sh tests/*.py .github/scripts/test-* devops/claude-global/hooks/test-*.sh devops/template/.github/scripts/test-*.sh \
    .github/scripts/rulebook-check.py .github/scripts/model-check.py; do
    if [ -f "$f" ]; then printf '%s\n' "$f"; fi
  done
}

# run_tests <list of files on stdin, results file>: four at a time, in the current folder. The file
# starts with the counts and every failure, then holds each script's whole output.
run_tests() {
  local logs f code ran=0 failed=0 unsure=0 summary=""
  logs="$(mktemp -d)"
  # shellcheck disable=SC2016 # expanded by the inner bash
  xargs -r -P 4 -I{} bash -c '
    log="$1/log-$(tr / _ <<<"$2")"
    case "$2" in *.py) run=python3 ;; *) run=bash ;; esac
    timeout 600 "$run" "$2" >"$log" 2>&1 </dev/null; echo "$? $2" >"$log.code"' _ "$logs" {}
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
  while IFS= read -r path; do
    [ -n "$path" ] || continue
    git show "$sha:$path" >"$dir/stories/$(basename "$path")" || echo "$path isn't on $sha." >"$dir/stories/$(basename "$path")"
  done < <(linked_stories)
  if [ -z "$(ls "$dir/stories")" ]; then
    echo "The pull request links no story file, so there are no scenarios to check. That's a $LABEL: fail." >"$dir/stories/no-story.txt"
  fi
  git diff "origin/$(pr_field .base.ref)...$sha" >"$dir/diff.patch"
  check_runs_for "$sha" | jq -r '.check_runs | group_by(.name) | map(max_by(.id)) | .[]
    | select(.name != "Release gate") | "\(.name): \(.conclusion // .status) (\(.html_url))"' >"$dir/checks.txt"
  if [ "$AGENT" = vera ]; then last_report "$sha" "$dir"; fi
}

# last_report <sha> <dir>: her newest report on this pull request, on this commit or an older one, and the diff since
# that commit, so she can carry over what the change doesn't touch (agents/security.md, "When she reviews").
# Only the exact three lines make a report. Anything newer about her result that isn't one (the gate reads most of
# those as a fail) goes in above it, so it neither hides nor replaces hers. She gets no diff then, and so nothing to carry over.
# Nor when the report is on this same commit, its commit can't be found, or it has no proof (vera_proof). A pass with
# no proof is left out, and so is another agent's comment.
last_report() {
  local row old result code plain=1
  while IFS= read -r row; do
    result="$(jq -r .result <<<"$row")"; old="$(jq -r .commit <<<"$row")"; code=0
    if [ "$result" != unclear ] && [ "$(jq -r .user.login <<<"$row")" = "$BOT" ]; then vera_proof "$old" "$result" "$row" || code=$?; fi
    if [ "$code" = 1 ] && [ "$result" = pass ]; then continue; fi
    jq -r '.body | gsub("\r"; "") + "\n"' <<<"$row" >>"$2/last-report.md"
    if [ "$result" = unclear ]; then plain=0; continue; fi
    if [ "$plain$code" = 10 ] && [ "$old" != "$1" ] && git merge-base --is-ancestor "$old" "$1" 2>/dev/null; then
      git diff "$old..$1" >"$2/since-last-report.patch"
    fi
    return 0
  done < <(comments | jq -c --arg owner "$OWNER" --arg bot "$BOT" --arg name "$NAME" --arg label "$LABEL" '
    def squash: ascii_downcase | gsub("[^a-z0-9:]"; "");
    ($name | squash) as $me | ($label | squash) as $result
    | (["Dan (Project Manager)", "Okufre (Solution Architect)", "Jesse (Developer)", "Hyma (QA)", "Marie (Design)",
        "Vera (Security)", "Justin (Release Manager)"] - [$name] | map(squash)) as $others
    | [.[] | select(.user.login == $owner or (.user.login == $bot and (.body | startswith("**\($name)**"))))
      | [.body | splits("\r?\n") | gsub("^\\s+|\\s+$"; "") | select(. != "")] as $lines | ($lines | map(squash)) as $flat
      | select(any($others[]; . as $o | $flat[0] // "" | startswith($o)) | not)
      | if $lines[0] == "**\($name)**" and ($lines[1] // "" | test("^\($label): (pass|fail)$")) and ($lines[2] // "" | test("^Commit checked: [0-9a-f]{40}$"))
        then .result = $lines[1][-4:] | .commit = $lines[2][-40:]
        elif any($flat[]; contains($result)) or any($flat[0:3][]; contains($me)) then .result = "unclear"
        else empty end]
    | reverse | .[]')
}

# no_report <sha>: says on the pull request that no report came back, and ends red.
no_report() {
  note "$NAME couldn't finish in GitHub: no report in her format came back for commit $1 ([run](${RUN_URL:-})). Run it again from the Actions tab, or a Claude session has to $JOB (\`$RULES\`). This is not a pass."
  echo "No report from her on $1."
  return 1
}

posted() {
  PR="$1"
  if has_report "$2" "${3:-}"; then echo "Her report on $2 is posted."; return 0; fi
  no_report "$2"
}

# post <pr> <sha> <report file>: Vera's session can't post anything itself, so this puts the one report it handed
# over on the pull request, if its first three lines are right, with a link to this run. "result" then names the
# workflow's next job, which is the proof the gate wants (vera_proof). A pass also needs REVIEW=success: her session
# got to its end. Otherwise the pull request says no report came back.
post() {
  local top result
  PR="$1"
  top="$(head -n 3 "$3" 2>/dev/null || true)"
  case "$top" in
    "**$NAME**"$'\n'"$LABEL: pass"$'\n'"Commit checked: $2") result=pass ;;
    "**$NAME**"$'\n'"$LABEL: fail"$'\n'"Commit checked: $2") result=fail ;;
    *) no_report "$2"; return 1 ;;
  esac
  if [ "$result" = pass ] && [ "${REVIEW:-}" != success ]; then no_report "$2"; return 1; fi
  # Hidden markers are how the gate and note() find their own comments, so a report can't hold one.
  sed -i 's/<!--/<! --/g' "$3"
  printf '\n[The run that posted this](%s)\n' "$RUN_URL" >>"$3"
  if ! send "$3"; then
    if [ "$result" = pass ]; then no_report "$2"; return 1; fi
    # A fail always has to land, or an earlier pass on this commit would still count.
    printf '%s\n\nGitHub refused her full report. It is a file on [the run that posted this](%s).\n' "$top" "$RUN_URL" >"$3"
    send "$3" || { no_report "$2"; return 1; }
  fi
  out "result=$result"
  echo "Her report on $2 is posted."
}
send() { gh api -X POST "repos/$REPO/issues/$PR/comments" -F body="@$1" >/dev/null; }

# start_hyma <pr> <sha>: after Vera's pass, because GitHub starts nothing by itself for a comment from its own bot.
start_hyma() {
  PR="$1"
  if ! gh api -X POST "repos/$REPO/actions/workflows/qa-check.yml/dispatches" -f ref=main -f "inputs[pr]=$PR"; then
    note "$FIRST passed commit $2, but Hyma (QA) couldn't be started. Run **Hyma (QA) in GitHub** from the Actions tab for this pull request."
    return 1
  fi
  echo "Hyma is started."
}

case "${1:-}" in
  decide | tests | inputs | posted | post | start_hyma) "$@" ;;
  *) echo "usage: qa-check.sh decide | tests | inputs | posted | post | start_hyma"; exit 2 ;;
esac
