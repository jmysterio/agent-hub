#!/usr/bin/env bash
# Release gate: looks at a feature PR into a release branch, then either merges it
# (every gate check passed) or leaves one comment saying what stopped it.
# Rules: agents/release-manager.md in Agent Hub. Settings: .github/release-gate.json.
# Needs gh (signed in through GH_TOKEN), jq and GNU date. Usage: release-gate.sh <pr-number>
set -euo pipefail

MARKER='<!-- release-gate -->'

# Every gate check, in the order they run. A check counts as built once a function
# named check_<name> exists. Until every one is built, the gate only reports.
ALL_CHECKS=(no_ci ci reviews qa screenshots current sensitive)

problems=()
after_notes=()
pr_json=""
no_ci=0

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

# required_checks: the names of the checks that must pass, from the settings file.
required_checks() {
  if [ -f "$CONFIG" ]; then jq -r '.required_checks // [] | .[]' "$CONFIG"; fi
}

# check_runs_for <sha>: every check run on a commit, as JSON.
check_runs_for() { gh api "repos/$REPO/commits/$1/check-runs?per_page=100"; }

# No CI: a repo with no listed checks, or a commit with no checks at all, never
# auto-merges. An empty green never counts as a pass.
check_no_ci() {
  local own runs
  if [ -z "$(required_checks)" ]; then
    problems+=("No CI here, merge by hand: the required checks aren't listed in \`$CONFIG\`.")
    no_ci=1; return 0
  fi
  own="${GATE_JOB_NAME:-Release gate}"
  runs="$(check_runs_for "$(pr_field .head.sha)")"
  if [ "$(jq --arg own "$own" '[.check_runs[] | select(.name != $own)] | length' <<<"$runs")" = 0 ]; then
    problems+=("No CI here, merge by hand: no checks ran on this commit.")
    no_ci=1
  fi
}

# CI: every required check passed on the PR's latest commit. Waits while any is
# still running or hasn't started, up to max_wait_minutes, then says which.
check_ci() {
  local sha deadline runs run name minutes
  local -a required pending failed missing
  if (( no_ci )); then return 0; fi
  mapfile -t required < <(required_checks)
  sha="$(pr_field .head.sha)"
  minutes="$(setting max_wait_minutes 20)"
  deadline=$(( $(date -u +%s) + minutes * 60 ))
  while :; do
    runs="$(check_runs_for "$sha")"
    pending=(); failed=(); missing=()
    for name in "${required[@]}"; do
      run="$(jq -c --arg n "$name" '[.check_runs[] | select(.name == $n)] | sort_by(.id) | last // empty' <<<"$runs")"
      if [ -z "$run" ]; then missing+=("$name")
      elif [ "$(jq -r .status <<<"$run")" != completed ]; then pending+=("$name")
      elif [ "$(jq -r .conclusion <<<"$run")" != success ]; then failed+=("$name|$(jq -r .conclusion <<<"$run")")
      fi
    done
    if (( ${#failed[@]} > 0 )) || (( ${#pending[@]} + ${#missing[@]} == 0 )) || (( $(date -u +%s) >= deadline )); then break; fi
    log "Waiting for: ${pending[*]} ${missing[*]}"
    sleep "$(setting poll_seconds 30)"
  done
  for name in "${failed[@]}"; do
    problems+=("CI: \`${name%%|*}\` ended as ${name#*|} on this commit. Fix it and push.")
  done
  if (( ${#failed[@]} > 0 )); then return 0; fi
  for name in "${pending[@]}"; do
    problems+=("CI: stopped waiting after $minutes minutes. \`$name\` was still running. Re-run the gate once it finishes.")
  done
  for name in "${missing[@]}"; do
    problems+=("CI hasn't run on the latest commit: no \`$name\` check yet. Re-run the gate once it has run.")
  done
}

# tests_section: the PR's "Tests that actually ran" text, minus HTML comments,
# blank lines and bare dashes. Empty means nothing was listed.
tests_section() {
  pr_field '.body // ""' | tr -d '\r' | awk '
    /^## / { in_tests = ($0 ~ /^## Tests that actually ran/); next }
    in_tests { print }' |
    perl -0pe 's/<!--.*?-->//gs' | grep -vE '^[[:space:]]*-?[[:space:]]*$' || true
}

# Reviews: a "Ponytail review:" comment by the repo owner that names the PR's
# latest commit (or "Code review:" from a session without Ponytail), and a real
# "Tests that actually ran" section. The review line may follow an agent's name line.
# Agents post from the owner's account, so this is proof a review ran, not of who ran it.
check_reviews() {
  local sha owner found
  sha="$(pr_field .head.sha)"
  owner="${REPO%%/*}"
  found="$(gh api "repos/$REPO/issues/$PR/comments?per_page=100" |
    jq -r --arg owner "$owner" --arg sha "$sha" --arg short "${sha:0:7}" '
      [.[] | select(.user.login == $owner)
           | select(.body | test("(^|\\n)\\s*(Ponytail|Code) review:"))
           | select((.body | contains($sha)) or (.body | test("\\b" + $short + "\\b")))]
      | length')"
  if [ "$found" = 0 ]; then
    problems+=("Reviews: no \`Ponytail review:\` or \`Code review:\` comment names commit ${sha:0:7}. Run \`/ponytail-review\` (or \`/code-review\` where Ponytail isn't installed) on the latest commit and post its comment.")
  fi
  if [ -z "$(tests_section)" ]; then
    problems+=("Reviews: the \"Tests that actually ran\" section is empty. List the commands that ran and their results.")
  fi
}

# QA: Hyma's report on the PR's latest commit, a comment by the repo owner's
# account with a "QA result: pass" or "QA result: fail" line. The newest report
# that names the commit decides.
check_qa() {
  local sha owner result
  sha="$(pr_field .head.sha)"
  owner="${REPO%%/*}"
  result="$(gh api "repos/$REPO/issues/$PR/comments?per_page=100" |
    jq -r --arg owner "$owner" --arg sha "$sha" --arg short "${sha:0:7}" '
      [.[] | select(.user.login == $owner)
           | select(.body | test("(^|\\n)\\s*QA result:"))
           | select((.body | contains($sha)) or (.body | test("\\b" + $short + "\\b")))]
      | last
      | if . == null then "none"
        elif (.body | test("(^|\\n)\\s*QA result:\\s*pass\\b")) then "pass"
        else "fail" end')"
  case "$result" in
    pass) ;;
    none) problems+=("QA: no report from Hyma names commit ${sha:0:7}. She checks the latest commit, and her report (\`QA result: pass\`) is posted on the pull request.") ;;
    *) problems+=("QA: Hyma's newest report on commit ${sha:0:7} isn't a pass. The work goes back to Jesse.") ;;
  esac
}

# changed_files: every file the PR changes, one per line.
changed_files() {
  if [ -z "${changed_cache:-}" ]; then
    changed_cache="$(gh api "repos/$REPO/pulls/$PR/files?per_page=100" | jq -r '.[].filename')"
  fi
  printf '%s\n' "$changed_cache"
}

# matching_files <settings key>: changed files that match any pattern listed under
# that key. A pattern is a shell pattern where * also crosses folders.
matching_files() {
  local -a patterns
  local file pattern
  [ -f "$CONFIG" ] || return 0
  mapfile -t patterns < <(jq -r --arg k "$1" '.[$k] // [] | .[]' "$CONFIG")
  (( ${#patterns[@]} )) || return 0
  while IFS= read -r file; do
    [ -n "$file" ] || continue
    for pattern in "${patterns[@]}"; do
      # shellcheck disable=SC2053 # the pattern is meant to match as a glob
      if [[ "$file" == $pattern ]]; then printf '%s\n' "$file"; break; fi
    done
  done < <(changed_files)
}

# Screenshots: a PR that changes a file on the visual list waits for my phone check.
# The screenshot tests themselves run in the repo's CI as a required check.
check_screenshots() {
  local first
  first="$(matching_files visual_paths | head -1)"
  if [ -n "$first" ]; then
    problems+=("Visual PR: it changes \`$first\`, so it waits for your phone check. Merge it yourself once the screens look right.")
  fi
}

# Current: the branch has everything on the release branch and no merge conflict.
# (CI having run on the latest commit is part of check_ci.)
check_current() {
  local base head behind mergeable tries=0
  base="$(pr_field .base.ref)"
  head="$(pr_field .head.sha)"
  behind="$(gh api "repos/$REPO/compare/$base...$head" | jq -r '.behind_by')"
  if [ "$behind" != 0 ]; then
    problems+=("Behind the release branch by $behind commit(s). Merge \`$base\` into this branch and push.")
  fi
  # GitHub works out mergeable in the background; null means "not yet".
  mergeable="$(pr_field .mergeable)"
  while [ "$mergeable" = null ] && (( tries < 5 )); do
    sleep "$(setting poll_seconds 30)"
    load_pr
    mergeable="$(pr_field .mergeable)"
    tries=$((tries + 1))
  done
  if [ "$mergeable" = false ]; then
    problems+=("Merge conflict with \`$base\`. Resolve the conflict and push.")
  elif [ "$mergeable" != true ]; then
    problems+=("GitHub couldn't say whether this PR merges cleanly. Re-run the gate in a few minutes.")
  fi
}

# spec_problems: why the PR's spec isn't approved, if it isn't. A spec is approved
# once it's on main; the copy on this branch must not still say "# Status: draft".
spec_problems() {
  local sha path first
  local -a specs
  sha="$(pr_field .head.sha)"
  mapfile -t specs < <(pr_field '.body // ""' | grep -oE 'docs/requirements/features/[A-Za-z0-9._/-]+\.feature' | sort -u || true)
  if (( ${#specs[@]} == 0 )); then
    problems+=("Spec: the PR links no \`.feature\` file. Link the approved story in the PR description.")
    return 0
  fi
  for path in "${specs[@]}"; do
    if ! gh api "repos/$REPO/contents/$path?ref=main" >/dev/null 2>&1; then
      problems+=("Spec: \`$path\` isn't on \`main\` yet, so you haven't approved it. It waits for you.")
      continue
    fi
    first="$(gh api "repos/$REPO/contents/$path?ref=$sha" 2>/dev/null | jq -r '.content // ""' | base64 -d 2>/dev/null | head -1 || true)"
    if [[ "$first" == "# Status: draft"* ]]; then
      problems+=("Spec: \`$path\` still says \`# Status: draft\` on this branch. Set it to approved, as \`/start-feature\` says.")
    fi
  done
}

# alert_problems: open critical or high Dependabot alerts block the merge, and so
# does not being able to read them.
alert_problems() {
  local alerts count
  if ! alerts="$(GH_TOKEN="${GATE_ALERTS_TOKEN:-${GH_TOKEN:-}}" gh api "repos/$REPO/dependabot/alerts?state=open&per_page=100" 2>/dev/null)"; then
    problems+=("Security: the gate couldn't read this repo's Dependabot alerts, so it can't tell whether one is open. Merge it yourself, or give the gate a token that can read them (\`RELEASE_GATE_ALERTS_TOKEN\`).")
    return 0
  fi
  count="$(jq '[.[] | select(.security_advisory.severity == "critical" or .security_advisory.severity == "high")] | length' <<<"$alerts")"
  if [ "$count" != 0 ]; then
    problems+=("Security: $count open critical or high Dependabot alert(s) in this repo. Fix them, then re-run the gate.")
  fi
}

# Sensitive: never auto-merge what DEVOPS.md says I must OK first, an unapproved
# spec, or a repo with an open serious security alert.
check_sensitive() {
  local first
  first="$(matching_files sensitive_paths | head -1)"
  if [ -n "$first" ]; then
    problems+=("Sensitive change: it changes \`$first\`, which is on the stop-and-ask list in \`DEVOPS.md\`. It waits for you.")
  fi
  spec_problems
  alert_problems
}

# merge_pr: merge with a merge commit, only if the PR's head is still the commit
# every check ran on. GitHub refuses the merge if anyone pushed since.
merge_pr() {
  local sha out
  sha="$(pr_field .head.sha)"
  if ! out="$(gh api -X PUT "repos/$REPO/pulls/$PR/merge" -f merge_method=merge -f sha="$sha" 2>&1)"; then
    post_comment "Release gate: not merged. Every gate check passed on commit $sha, but GitHub refused the merge (\`$(tail -1 <<<"$out")\`). Re-run the gate, or merge it yourself."
    log "Merge refused: $out"
    return 0
  fi
  after_notes=()
  if declare -F after_merge >/dev/null; then after_merge; fi
  local notes="" n
  for n in "${after_notes[@]}"; do notes+=$'\n'"- $n"; done
  post_comment "Release gate: merged with a merge commit. Every gate check passed on commit $sha.${notes:+$'\n'$notes}"
  log "Merged."
}

# what_changed: the bullets under the PR's "What changed" heading.
what_changed() {
  pr_field '.body // ""' | tr -d '\r' | awk '
    /^## / { in_section = ($0 ~ /^## What changed/); next }
    in_section && /^[[:space:]]*- [^[:space:]]/ { print }'
}

# release_entry: this feature's lines for the release PR's notes.
release_entry() {
  local base spec
  base="$(pr_field .base.ref)"
  spec="$(pr_field '.body // ""' | grep -oE 'docs/requirements/features/[A-Za-z0-9._/-]+\.feature' | head -1 || true)"
  printf '### %s ([#%s](%s))\n' "$(pr_field .title)" "$PR" "$(pr_field .html_url)"
  if [ -n "$spec" ]; then printf -- '- Spec: [%s](https://github.com/%s/blob/%s/%s)\n' "${spec##*/}" "$REPO" "$base" "$spec"; fi
  what_changed
}

# After a merge: add the feature to the release PR into main (opening it if needed),
# then start CI on the release branch. A merge made with the built-in token doesn't
# start other workflows by itself, but a workflow_dispatch does.
after_merge() {
  local base owner release entry body start='<!-- release-gate:start -->' end='<!-- release-gate:end -->' wf
  base="$(pr_field .base.ref)"
  owner="${REPO%%/*}"
  entry="$(release_entry)"
  release="$(gh api "repos/$REPO/pulls?state=open&base=main&head=$owner:$base" | jq -c '.[0] // empty')"
  if [ -z "$release" ]; then
    body="Opened by the release gate when the first feature merged. The release manager fills in the rest from \`.github/PULL_REQUEST_TEMPLATE.md\`. This PR is always merged by hand."$'\n\n'"## Features merged by the release gate"$'\n'"$start"$'\n'"$entry"$'\n'"$end"
    if gh api -X POST "repos/$REPO/pulls" -f title="Release $base" -f head="$base" -f base=main -f body="$body" >/dev/null 2>&1; then
      after_notes+=("Opened the release PR into \`main\` with this feature in its notes.")
    else
      after_notes+=("Couldn't open the release PR into \`main\`. Open it by hand, or let GitHub Actions create pull requests (see \`devops/README.md\` in Agent Hub).")
    fi
  else
    body="$(jq -r '.body // ""' <<<"$release")"
    if grep -qF "([#$PR](" <<<"$body"; then
      after_notes+=("The release PR into \`main\` already lists this feature.")
    else
      if grep -qF "$end" <<<"$body"; then
        body="$(awk -v entry="$entry" -v end="$end" '$0 == end { print entry } { print }' <<<"$body")"
      else
        body+=$'\n\n'"## Features merged by the release gate"$'\n'"$start"$'\n'"$entry"$'\n'"$end"
      fi
      if gh api -X PATCH "repos/$REPO/pulls/$(jq -r .number <<<"$release")" -f body="$body" >/dev/null 2>&1; then
        after_notes+=("Added this feature to the release PR into \`main\`.")
      else
        after_notes+=("Couldn't update the release PR's notes. Add this feature by hand.")
      fi
    fi
  fi
  [ -f "$CONFIG" ] || return 0
  while IFS= read -r wf; do
    [ -n "$wf" ] || continue
    if gh api -X POST "repos/$REPO/actions/workflows/$wf/dispatches" -f ref="$base" >/dev/null 2>&1; then
      after_notes+=("Started \`$wf\` on \`$base\`.")
    else
      after_notes+=("Couldn't start \`$wf\` on \`$base\`. Run it by hand from the Actions tab.")
    fi
  done < <(jq -r '.dispatch_workflows // [] | .[]' "$CONFIG")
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
    post_comment "Release gate: not merged. Checked commit $sha."$'\n\n'"$list"$'\n'"Fix these and push: the gate looks again after every push. A new comment (like Hyma's report) doesn't start it, so re-run the **Release gate** workflow for this PR after one, or merge it yourself."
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
