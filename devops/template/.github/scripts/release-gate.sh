#!/usr/bin/env bash
# Release gate: looks at a feature PR into a release branch, then either merges it
# (every gate check passed) or leaves one comment saying what stopped it.
# Rules: agents/release-manager.md in Agent Hub. Settings: .github/release-gate.json.
# Needs gh (signed in through GH_TOKEN), jq and GNU date. Usage: release-gate.sh <pr-number>
set -euo pipefail

MARKER='<!-- release-gate -->'

# Every gate check, in the order they run. A check counts as built once a function
# named check_<name> exists. Until every one is built, the gate only reports.
ALL_CHECKS=(ci no_ci reviews screenshots current sensitive)

problems=()
pr_json=""

log() { printf '%s\n' "$*" >&2; }

# setting <key> <default>: a value from the settings file, or the default.
setting() {
  if [ ! -f "$CONFIG" ]; then printf '%s\n' "$2"; return; fi
  jq -r --arg k "$1" --arg d "$2" 'if has($k) then .[$k] else $d end | tostring' "$CONFIG"
}

load_pr() { pr_json="$(gh api "repos/$REPO/pulls/$PR")"; }
pr_field() { jq -r "$1" <<<"$pr_json"; }

# Only open PRs from feature/... in this repo into release/... are ever looked at.
eligible() {
  [ "$(pr_field .state)" = open ] || return 1
  [[ "$(pr_field .head.ref)" == feature/* ]] || return 1
  [[ "$(pr_field .base.ref)" == release/* ]] || return 1
  [ "$(pr_field .head.repo.full_name)" = "$REPO" ] || return 1
}

# seconds_until_first_look <opened-at ISO time> <now, epoch seconds> <minutes>
seconds_until_first_look() {
  local opened left
  opened="$(date -u -d "$1" +%s)"
  left=$(( opened + $3 * 60 - $2 ))
  if (( left > 0 )); then echo "$left"; else echo 0; fi
}

# One gate comment per PR: edit the gate's earlier comment if there is one.
post_comment() {
  local body="$1"$'\n\n'"$MARKER" bot id
  bot="${GATE_BOT_LOGIN:-github-actions[bot]}"
  id="$(gh api "repos/$REPO/issues/$PR/comments?per_page=100" |
    jq -r --arg m "$MARKER" --arg bot "$bot" \
      '[.[] | select(.user.login == $bot and (.body | contains($m)))] | last | .id // empty')"
  if [ -n "$id" ]; then
    gh api -X PATCH "repos/$REPO/issues/comments/$id" -f body="$body" >/dev/null
  else
    gh api -X POST "repos/$REPO/issues/$PR/comments" -f body="$body" >/dev/null
  fi
}

count_built() {
  local c n=0
  for c in "${ALL_CHECKS[@]}"; do
    if declare -F "check_$c" >/dev/null; then n=$((n + 1)); fi
  done
  echo "$n"
}

report() {
  local sha built total
  sha="$(pr_field .head.sha)"
  built="$(count_built)"
  total="${#ALL_CHECKS[@]}"
  if (( ${#problems[@]} > 0 )); then
    local list="" p
    for p in "${problems[@]}"; do list+="- $p"$'\n'; done
    post_comment "Release gate: not merged. Checked commit $sha."$'\n\n'"$list"$'\n'"Fix these and push, then re-run the **Release gate** workflow for this PR, or merge it yourself."
    log "Not merged: ${#problems[@]} problem(s)."
    return 0
  fi
  if (( built < total )) || [ "$(setting dry_run true)" = true ] || ! declare -F merge_pr >/dev/null; then
    post_comment "Release gate: would merge. Checked commit $sha. The gate only reports until every gate check is built ($built of $total so far) and \`dry_run\` is off in \`.github/release-gate.json\`."
    log "Would merge (report only)."
    return 0
  fi
  merge_pr
}

main() {
  PR="${1:?usage: release-gate.sh <pr-number>}"
  if [[ ! "$PR" =~ ^[0-9]+$ ]]; then log "PR must be a number, not '$PR'."; return 2; fi
  REPO="${GITHUB_REPOSITORY:?GITHUB_REPOSITORY is not set}"
  CONFIG="${GATE_CONFIG:-.github/release-gate.json}"
  local event="${GATE_EVENT:-workflow_dispatch}" wait c

  load_pr
  if ! eligible; then log "PR $PR isn't an open feature PR into a release branch. Nothing to do."; return 0; fi

  # A manual run looks now. Otherwise look once, first_look_minutes after the PR opened.
  if [ "$event" != workflow_dispatch ]; then
    wait="$(seconds_until_first_look "$(pr_field .created_at)" "$(date -u +%s)" "$(setting first_look_minutes 5)")"
    log "Waiting ${wait}s for the first look."
    sleep "$wait"
    load_pr
    if ! eligible; then log "PR $PR was closed or changed. Nothing to do."; return 0; fi
  fi

  for c in "${ALL_CHECKS[@]}"; do
    if declare -F "check_$c" >/dev/null; then "check_$c"; fi
  done
  report
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then main "$@"; fi
