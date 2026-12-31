#!/usr/bin/env bash
# Release gate: looks at a feature PR into a release branch, then either merges it
# (every gate check passed) or leaves one comment saying what stopped it. It also puts
# the needs-approval labels on visual and sensitive PRs, and opens a bug issue for a red check.
# Rules: agents/release-manager.md in Agent Hub. Settings: .github/release-gate.json.
# Needs gh (signed in through GH_TOKEN), jq and GNU date. Usage: release-gate.sh <pr-number>
set -euo pipefail

MARKER='<!-- release-gate -->'

# Every gate check, in the order they run. A check counts as built once a function
# named check_<name> exists. Until every one is built, the gate only reports.
ALL_CHECKS=(no_ci base ci reviews tests security qa screenshots current sensitive approval merge_order)

problems=()
after_notes=()
# What find_exception found out: "revert", "lessons" or nothing, and what the comment says about it.
exception=""
exception_notes=()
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

# get_all <path ending in per_page=100>: every item of a GitHub list, all pages, as one JSON list.
# Fails if any page can't be read or isn't a list, so a half-read list never looks complete.
get_all() {
  local got all='[]' page=1 url="$1"
  while :; do
    got="$(gh api "$url")" || return 1
    jq -e 'type == "array"' <<<"$got" >/dev/null 2>&1 || { log "Not a list: $url"; return 1; }
    all="$(printf '%s\n%s\n' "$all" "$got" | jq -sc 'add')" || return 1
    [ "$(jq length <<<"$got")" -ge 100 ] || break
    page=$((page + 1)); url="$1&page=$page"
  done
  printf '%s\n' "$all"
}

# Only open PRs from feature/... in this repo into release/... are ever looked at, and
# into main, which fails the base check (a feature never goes straight into main).
eligible() {
  local base
  base="$(pr_field .base.ref)"
  [ "$(pr_field .state)" = open ] || return 1
  [[ "$(pr_field .head.ref)" == feature/* ]] || return 1
  [[ "$base" == release/* || "$base" == main ]] || return 1
  [ "$(pr_field .head.repo.full_name)" = "$REPO" ] || return 1
}

# A draft isn't finished: its checks haven't run. The gate says so and looks once it's marked ready.
stop_at_draft() {
  [ "$(pr_field '.draft // false')" = true ] || return 1
  post_comment "Release gate: not merged. This pull request is a draft, so it waits to be marked ready. The gate looks again then."
  log "PR $PR is a draft. Not merged."
}

# seconds_until_first_look <opened-at ISO time> <now, epoch seconds> <minutes>
seconds_until_first_look() {
  local opened left
  opened="$(date -u -d "$1" +%s)"
  left=$(( opened + $3 * 60 - $2 ))
  if (( left > 0 )); then echo "$left"; else echo 0; fi
}

# gate_comment: the gate's own comment on the PR, as JSON, or null.
gate_comment() {
  get_all "repos/$REPO/issues/$PR/comments?per_page=100" |
    jq -c --arg m "$MARKER" --arg bot "${GATE_BOT_LOGIN:-github-actions[bot]}" \
      '[.[] | select(.user.login == $bot and (.body | contains($m)))] | last'
}

# One gate comment per PR: edit the gate's earlier comment if there is one.
post_comment() {
  local body="$1"$'\n\n'"$MARKER" id
  id="$(gate_comment | jq -r '.id // empty')"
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

# Base: the PR goes into the open release branch: the newest release/* branch (by
# name, so release/2026-01-01b comes after release/2026-01-01), and one whose release
# PR hasn't merged into main yet. Never main, never an older release branch.
check_base() {
  local base refs newest merged
  base="$(pr_field .base.ref)"
  if [[ "$base" != release/* ]]; then
    problems+=("Base: this pull request goes into \`$base\`. A feature goes into the open release branch, never \`main\`. Change its base branch.")
    return 0
  fi
  if ! refs="$(gh api "repos/$REPO/git/matching-refs/heads/release/")"; then
    problems+=("Base: the gate couldn't list the release branches, so it can't tell whether \`$base\` is the open one. Re-run the gate.")
    return 0
  fi
  newest="$(jq -r '.[].ref | sub("^refs/heads/"; "")' <<<"$refs" | LC_ALL=C sort | tail -1)"
  if [ "$base" != "$newest" ]; then
    problems+=("Base: \`$base\` isn't the open release branch: \`$newest\` is. Change the base branch to \`$newest\`.")
    return 0
  fi
  if ! merged="$(gh api "repos/$REPO/pulls?state=closed&base=main&head=${REPO%%/*}:$base&per_page=100" |
    jq '[.[] | select(.merged_at != null)] | length')"; then
    problems+=("Base: the gate couldn't tell whether \`$base\` already merged into \`main\`. Re-run the gate.")
  elif [ "$merged" != 0 ]; then
    problems+=("Base: \`$base\` already merged into \`main\`, so it's closed. Justin cuts a new release branch; then change the base branch to it.")
  fi
}

# open_check_issue <check name> <how it ended>: a red required check opens a "bug"
# issue naming it, so the work goes back through the loops. Never two open at once.
open_check_issue() {
  local title found sha
  title="Release gate: \`$1\` failed on pull request #$PR"
  sha="$(pr_field .head.sha)"
  if ! found="$(gh api "repos/$REPO/issues?state=open&labels=bug&per_page=100" |
    jq --arg t "$title" '[.[] | select(.title == $t)] | length')"; then
    problems+=("Issue: the gate couldn't read the open issues, so it didn't open one for \`$1\`.")
    return 0
  fi
  [ "$found" = 0 ] || return 0
  if ! gh api -X POST "repos/$REPO/issues" -f title="$title" -f 'labels[]=bug' \
    -f body="**Release gate**"$'\n\n'"The required check \`$1\` ended as $2 on commit $sha of $(pr_field .html_url). Nothing merges until it's green. The work goes back to Jesse on the same branch (\`AGILE-PROCESS.md\`, section 6). Close this issue once the check is green." >/dev/null; then
    problems+=("Issue: the gate couldn't open a \`bug\` issue for \`$1\`. Open one by hand.")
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
      run="$(jq -c --arg n "$name" '[.check_runs[] | select(.name == $n and .conclusion != "skipped")] | sort_by(.id) | last // empty' <<<"$runs")"
      # "skipped" is the run from while it was a draft, and it can have the higher number. With only
      # that one, the real one hasn't started yet.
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
    open_check_issue "${name%%|*}" "${name#*|}"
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
  [ "$exception" != revert ] || return 0
  sha="$(pr_field .head.sha)"
  owner="${REPO%%/*}"
  found="$(get_all "repos/$REPO/issues/$PR/comments?per_page=100" |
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

# newest_report <agent, like "Hyma (QA)"> <label, like "QA result">: "pass", "fail" or "none" for her
# newest report on the PR's latest commit, among comments by the repo owner's account.
# Hyma's can also come from the Claude GitHub app, which posts them when she runs in GitHub (qa-check.yml).
# A pass has to be exactly the three lines the rulebooks give: her name line, "<label>: pass" and
# "Commit checked: <full SHA>". Everything unclear is a fail, so an older pass never outlives it: a
# comment with "<label>:" and anything else in its first three lines, a line that starts with a fail
# under her name, anything else with her name up there and a "Commit checked:" line for this commit, or "<label>: fail"
# at the start of any line. Not counted: a comment another agent signed, one whose third line is another
# commit's full SHA, and a pass whose three lines are only typed another way.
newest_report() {
  get_all "repos/$REPO/issues/$PR/comments?per_page=100" |
    jq -r --arg owner "${REPO%%/*}" --arg sha "$(pr_field .head.sha)" --arg name "$1" --arg label "$2" '
      # Letters, digits and colons, in lower case: "**QA  Result:**" and "qa-result:" read the same.
      def squash: ascii_downcase | gsub("[^a-z0-9:]"; "");
      . as $all | ($name | squash) as $me | ($label | squash) as $result
      | ["Dan (Project Manager)", "Okufre (Solution Architect)", "Jesse (Developer)", "Hyma (QA)", "Marie (Design)",
          "Vera (Security)", "Justin (Release Manager)"] - [$name] | map(squash) as $others
      | [$all[] | select(.user.login == $owner or ($name == "Hyma (QA)" and .user.login == "claude[bot]"))
          | [.body | splits("\\r?\\n") | gsub("^\\s+|\\s+$"; "") | select(. != "")] as $lines
          | $lines[0:3] as $top | ($top | map(squash)) as $flat
          | if $top == ["**\($name)**", "\($label): pass", "Commit checked: \($sha)"] then "pass"
            elif any($others[]; . as $o | $flat[0] // "" | startswith($o)) then empty
            elif $top[2] // "" | test("^Commit checked:[\\s`]*[0-9a-f]{40}`?$") and (contains($sha) | not) then empty
            elif any($lines[]; squash | test("^" + $result + ":?fail")) then "fail"
            elif ($flat[0] // "" | startswith($me)) and any($lines[]; squash | contains($result + ":fail")) then "fail"
            elif any($top[]; gsub("[*_`#>\\s]"; "") == ("\($label):pass" | gsub("\\s"; ""))) 
              and (.body | test("❌|✗|✘|⛔|🚫|withdraw|do not merge"; "i") | not)
              and all($flat[]; (rtrimstr(":") == ($me | rtrimstr(":")) or . == $result + ":pass" or test("^commitchecked:[0-9a-f]*$"))) then empty
            elif any($flat[]; contains($result + ":") or contains($result + "fail") or contains($result + "pass")) then "fail"
            elif any($flat[]; contains($me)) and any($flat[]; test("^(result:?)?fail")) then "fail"
            # Signed by her, about this commit, and not the exact pass: whatever it says, it is not a pass.
            elif (($flat[0] // "" | startswith($me)) or any($top[]; (contains("**\($name)**") or (squash | endswith($me))) and (test("next|waiting|needs"; "i") | not)))
              and any($lines[]; squash | test("^commitchecked:.*" + ($sha[0:6]))) then "fail"
            else empty end]
      | last // "none"'
}

# requested: the description says I asked for this revert, with the date and a link or my words, on a
# "Requested by the owner:" line. Only on a pull request from my account: that's where the agents work too.
requested() {
  local line
  [ "$(pr_field '.user.login // ""')" = "${REPO%%/*}" ] || return 1
  line="$(pr_field '.body // ""' | tr -d '\r' | perl -0pe 's/<!--.*?(-->|\z)//gs' |
    grep -E '^[[:space:]>*-]*Requested by the owner:.*20[0-9]{2}-[0-9]{2}-[0-9]{2}')" || return 1
  grep -qE 'https?://[^[:space:]]+|["“][^"“”]{3,}["”]' <<<"$line"
}

# get_branches <folder>: the release branch, main and this pull request's commit, in a new repo there.
get_branches() {
  git init -q --bare "$1" &&
    git -C "$1" -c credential.helper= -c "credential.helper=!gh auth git-credential" fetch -q "${GATE_GIT_URL:-https://github.com/$REPO.git}" \
      "+refs/heads/$(pr_field .base.ref):refs/heads/base" "+refs/heads/main:refs/heads/main" "+refs/heads/$(pr_field .head.ref):refs/heads/head" &&
    [ "$(git -C "$1" rev-parse refs/heads/head)" = "$(pr_field .head.sha)" ]
}

# own_commits_only <folder>: no other branch's commits come along. Files can match while another branch hides behind
# them, and git would then count that branch as merged. Merging the release branch in is fine, when the merge is
# exactly what git makes of it by itself.
own_commits_only() {
  local list merge one two more
  list="$(git -C "$1" rev-list --min-parents=2 --parents refs/heads/base..refs/heads/head)" || return 1
  while read -r merge one two more; do
    [ -n "$merge" ] || continue
    [ -z "$more" ] && git -C "$1" merge-base --is-ancestor "$two" refs/heads/base || return 1
    [ "$(git -C "$1" merge-tree --write-tree "$one" "$two" 2>/dev/null)" = "$(git -C "$1" rev-parse "$merge^{tree}")" ] || return 1
  done <<<"$list"
}

# undoes <folder> <commit before> <files after> <which merges, for git rev-list>: the merges that, undone on top
# of that commit, give exactly those files, newest first. Fails when git does.
undoes() {
  local merges merge files code
  merges="$(git -C "$1" rev-list --merges "${@:4}")" || return 1
  while IFS= read -r merge; do
    [ -n "$merge" ] || continue
    code=0; files="$(git -C "$1" merge-tree --write-tree --merge-base="$merge" "$2" "$merge^1" 2>/dev/null)" || code=$?
    (( code < 2 )) || return 1 # 1 is only a conflict
    if [ "$files" = "$3" ]; then echo "$merge"; fi
  done <<<"$merges"
}

# find_undone <folder> <where the branch started>: finds the one pull request, merged into this release branch,
# that this one undoes completely, in one commit and with nothing added. Undoing it with git has to give exactly
# these files. Not a pull request that was a revert itself: undoing that puts a feature back in.
# Leaves that pull request's description in $undone_body.
find_undone() {
  local dir="$1" from="$2" files merges merge undone earlier
  own_commits_only "$dir" || return 1
  [ "$(git -C "$dir" rev-list --count --no-merges refs/heads/base..refs/heads/head)" = 1 ] || return 1
  files="$(git -C "$dir" rev-parse 'refs/heads/head^{tree}')" || return 1
  [ "$files" != "$(git -C "$dir" rev-parse "$from^{tree}")" ] || return 1
  merges="$(undoes "$dir" "$from" "$files" --first-parent "refs/heads/main..$from")" || return 1
  while IFS= read -r merge; do
    [ -n "$merge" ] || continue
    undone="$(gh api "repos/$REPO/commits/$merge/pulls" | jq -c --arg m "$merge" --arg base "$(pr_field .base.ref)" \
      '[.[] | select(.merged_at != null and .merge_commit_sha == $m and .base.ref == $base)][0] // empty')" || continue
    [ -n "$undone" ] || continue
    # Was that one a revert, by what it did? It could undo something from any release, so look at every merge.
    earlier="$(undoes "$dir" "$merge^1" "$(git -C "$dir" rev-parse "$merge^{tree}")" "$merge^1")" || return 1
    if [ -n "$earlier" ] || jq -e '(.head.ref // "" | startswith("feature/revert-")) or (.title // "" | startswith("Revert "))' <<<"$undone" >/dev/null; then return 1; fi
    undone_body="$(jq -r '.body // ""' <<<"$undone")"
    return 0
  done <<<"$merges"
  return 1
}

# but_lessons: a rulebook without what's under its Lessons headings. The headings themselves stay. Any line that
# reads as a main heading ends a Lessons part: indented, underlined (=== or ---), or after a bare carriage return.
but_lessons() {
  tr '\r' '\n' | awk '
    /^ ? ? ?##?([ \t]|$)/ { skip = 0 }
    /^ ? ? ?(=+|-+)[ \t]*$/ && before ~ /[^ \t]/ { if (skip) print before; skip = 0 }
    !skip { print }
    /^## Lessons([^[:alnum:]]|$)/ { skip = 1 }
    { before = $0 }'
}

# not_lessons <folder> <commit> <later commit>: the first file with a change between them that isn't under a Lessons
# heading in agents/ or guides/playbook.md, or nothing. A new, deleted or renamed file is never only lessons.
# Fails when git does: a comparison that stopped halfway proves nothing.
not_lessons() {
  local dir="$1" from="$2" to="$3" old_mode new_mode kind file
  git -C "$dir" diff --raw -z --no-renames "$from" "$to" >"$dir/changes" || return 1
  while IFS= read -r -d '' kind && IFS= read -r -d '' file; do
    read -r old_mode new_mode _ _ kind <<<"$kind"
    if [ "$kind" = M ] && [ "${old_mode#:}" = "$new_mode" ] && [[ "$file" =~ ^(agents/[^/]+\.md|guides/playbook\.md)$ ]]; then
      git -C "$dir" show "$from:$file" >"$dir/old" && git -C "$dir" show "$to:$file" >"$dir/new" || return 1
      if [ "$(but_lessons <"$dir/old" | sha256sum)" = "$(but_lessons <"$dir/new" | sha256sum)" ]; then continue; fi
    fi
    printf '%s\n' "$file"
    return 0
  done <"$dir/changes"
}

# not_lessons_anywhere <folder> <where the branch started>: the same, for the whole branch and then for each of its
# commits, so a commit undone by the next one doesn't come along unseen.
not_lessons_anywhere() {
  local commits commit file
  commits="$(git -C "$1" rev-list --reverse --no-merges refs/heads/base..refs/heads/head)" || return 1
  [ -n "$commits" ] || return 1
  file="$(not_lessons "$1" "$2" refs/heads/head)" || return 1
  while [ -z "$file" ] && read -r commit; do file="$(not_lessons "$1" "$commit^" "$commit")" || return 1; done <<<"$commits"
  printf '%s\n' "$file"
}

# find_exception: two kinds of pull request can't have a story, so they skip some checks: a revert I asked for,
# and one that only adds lessons. The gate knows them by what they change, not by their name or label
# (gate-exceptions.feature). Anything it can't tell gets every usual check.
find_exception() {
  local dir from file lessons=0
  if has_label lessons; then lessons=1; elif ! is_revert; then return 0; fi
  dir="$(mktemp -d)"
  if ! get_branches "$dir" 2>/dev/null || ! from="$(git -C "$dir" merge-base refs/heads/base refs/heads/head)"; then
    exception_notes+=("The gate couldn't compare this pull request with the release branch, so it gets every usual check. Re-run the gate to try again.")
  elif (( lessons )); then
    if ! own_commits_only "$dir"; then exception_notes+=("It's labeled \`lessons\`, but it brings another branch's commits along, so it gets every usual check.")
    elif ! file="$(not_lessons_anywhere "$dir" "$from")"; then exception_notes+=("The gate couldn't compare its files, so it gets every usual check. Re-run the gate to try again.")
    elif [ -z "$file" ]; then exception=lessons
    else exception_notes+=("It's labeled \`lessons\`, but \`$file\` changes more than its lessons, so it gets every usual check."); fi
  elif ! find_undone "$dir" "$from"; then
    exception_notes+=("This revert doesn't only undo one pull request merged into this release branch, in one commit: it changes something else too, leaves part of it, brings other commits along, or puts back something that was taken out. So it gets every usual check.")
  else
    exception=revert
    if ! requested; then
      problems+=("Revert: nothing says you asked for it. Its description needs a line \`Requested by the owner:\` with the date and a link to your request, or your words in quotes, on a pull request from your account.")
    fi
  fi
  rm -rf -- "$dir"
}

# QA: Hyma's report on the PR's latest commit. The newest one decides. In a repo with a
# release_qa_workflow, she checks merged stories instead (hyma-on-release and lean-checks.feature), so a feature
# needs no report from her. Marie's review of a visual change, which Hyma used to wait for, is asked for here.
check_qa() {
  local sha result
  if [ -n "$(setting release_qa_workflow "")" ]; then
    load_story
    has_label visual-change || grep -qx visual-change < <(wanted_labels) || return 0
    sha="$(pr_field .head.sha)"
    case "$(newest_report 'Marie (Design)' 'Design result')" in
      pass) ;;
      none) problems+=("Design review: no review from Marie names commit ${sha:0:7}. This is a visual change, so she reviews the latest commit, and her review (\`Design result: pass\`, then \`Commit checked:\` and the full SHA) is posted on the pull request.") ;;
      *) problems+=("Design review: Marie's newest review on commit ${sha:0:7} isn't a pass. The work goes back to Jesse.") ;;
    esac
    return 0
  fi
  [ -z "$exception" ] || return 0
  sha="$(pr_field .head.sha)"
  result="$(newest_report 'Hyma (QA)' 'QA result')"
  case "$result" in
    pass) ;;
    none) problems+=("QA: no report from Hyma names commit ${sha:0:7}. She checks the latest commit, and her report (\`QA result: pass\`, then \`Commit checked:\` and the full SHA) is posted on the pull request.") ;;
    *) problems+=("QA: Hyma's newest report on commit ${sha:0:7} isn't a pass. The work goes back to Jesse.") ;;
  esac
}

# linked_stories [description]: the .feature files the PR's description (or that one) links, one per line.
linked_stories() {
  printf '%s\n' "${1-$(pr_field '.body // ""')}" | grep -oE 'docs/requirements/features/[A-Za-z0-9._/-]+\.feature' | sort -u || true
}

# story_at <path> <branch or commit>: that story's text there, or nothing if it can't be read.
story_at() {
  gh api "repos/$REPO/contents/$1?ref=$2" 2>/dev/null | jq -r '.content // ""' | base64 -d 2>/dev/null || true
}

# is_security_story <story text>: any comment line that starts with the word "security", however it's
# typed, counts, unless it's a tidy "# Security: no", with or without a reason in brackets.
# So a typo or a blank asks for a review instead of skipping one.
is_security_story() {
  local tags
  tags="$(grep -iE '^[[:space:]*_]*#[[:space:]#*_]*security([^[:alnum:]]|$)' <<<"$1" |
    grep -viE '^#[[:space:]]*security:[[:space:]]*no[[:space:]]*(\(.*)?$')"
  [ -n "$tags" ]
}

# Security: a security story needs Vera's pass on the PR's latest commit (newest_report). The tag is
# read on main too, so a branch can't switch it off. A story the gate can't read stops the merge.
check_security() {
  local sha path ref text result needed=0 unread_main=""
  sha="$(pr_field .head.sha)"
  # Undoing a security story can open the hole it closed, so a revert also goes by the stories it takes out.
  while IFS= read -r path; do
    [ -n "$path" ] || continue
    for ref in main "$sha"; do
      text="$(story_at "$path" "$ref")"
      if [ -z "$text" ]; then
        if [ "$ref" = main ]; then unread_main+="${unread_main:+, }\`$path\`"; continue; fi
        problems+=("Security review: the gate couldn't read \`$path\` on commit ${sha:0:7}, so it can't tell whether it's a security story. Re-run the gate.")
      elif is_security_story "$text"; then
        needed=1
      fi
    done
  done < <({ linked_stories; if [ "$exception" = revert ]; then linked_stories "$undone_body"; fi; } | sort -u)
  if [ -n "$unread_main" ]; then
    problems+=("Security review: the gate can't tell yet whether these are security stories, because it couldn't read them on \`main\`: $unread_main. A story merges there first.")
  fi
  (( needed )) || return 0
  result="$(newest_report 'Vera (Security)' 'Security result')"
  case "$result" in
    pass) ;;
    none) problems+=("Security review: no report from Vera names commit ${sha:0:7}. Its story is tagged \`# Security:\`, so she reviews the latest commit, and her report (\`Security result: pass\`, with the full SHA) is posted on the pull request.") ;;
    *) problems+=("Security review: Vera's newest report on commit ${sha:0:7} isn't a pass. The work goes back to Jesse.") ;;
  esac
}

# load_changed_files: read every file the PR changes, once. It fails if GitHub refuses a page, or gives
# fewer files than the pull request says it has (GitHub never lists more than 3,000).
load_changed_files() {
  local got
  changed_cache="" files_json='[]'
  got="$(get_all "repos/$REPO/pulls/$PR/files?per_page=100")" || return 1
  files_json="$got"
  changed_cache="$(jq -r '.[] | .filename, .previous_filename // empty' <<<"$got")"
  [ "$(jq length <<<"$got")" -ge "$(pr_field '.changed_files // 0')" ]
}

# changed_files: every file the PR changes (a renamed one under both names), one per line, as load_changed_files read them.
changed_files() { printf '%s\n' "${changed_cache:-}"; }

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

# first_match <settings key>: the first of those files, or nothing. Not "| head -1": with many files
# that closes the pipe early, and the gate would stop without a word.
first_match() {
  local all
  all="$(matching_files "$1")"
  printf '%s\n' "${all%%$'\n'*}"
}

# has_label <name>: the PR carries that label.
has_label() { jq -e --arg l "$1" '(.labels // []) | any(.name == $l)' <<<"$pr_json" >/dev/null; }

# owner_approved: I approved this PR, as it stands now, by taking needs-approval off it.
# It isn't on the PR now, the newest time it went on or off it was the repo owner's account
# taking it off, and that came after the newest commit was pushed (the first check suite
# GitHub made for that commit). A commit pushed after my approval needs a new one: the gate
# puts needs-approval back (check_approval).
owner_approved() {
  local events last ev who when pushed
  if [ -z "${approved_cache:-}" ]; then
    approved_cache=no
    if ! has_label needs-approval && events="$(get_all "repos/$REPO/issues/$PR/events?per_page=100")"; then
      last="$(jq -r '[.[] | select((.event == "labeled" or .event == "unlabeled") and .label.name == "needs-approval")]
        | last | if . == null then "" else .event + " " + .actor.login + " " + (.created_at // "") end' <<<"$events")"
      read -r ev who when <<<"$last"
      if [ "$ev $who" = "unlabeled ${REPO%%/*}" ] && [ -n "${when:-}" ]; then
        pushed="$(gh api "repos/$REPO/commits/$(pr_field .head.sha)/check-suites?per_page=100" 2>/dev/null \
          | jq -r '[(.check_suites // [])[].created_at] | min // ""' 2>/dev/null || true)"
        if [ -n "$pushed" ] && [[ "$when" > "$pushed" ]]; then approved_cache=yes; fi
      fi
    fi
  fi
  [ "$approved_cache" = yes ]
}

# is_test <path>: it's in a tests folder, or has the word test or spec in its name (not "latest" or "special").
# Stories and docs aren't tests.
is_test() {
  local name="${1##*/}"
  [[ "$name" != *.feature && "$name" != *.md ]] || return 1
  [[ "/${1,,}" =~ /(tests?|specs?|__tests__)/ || "${name,,}" =~ (^|[^a-z])(tests?|specs?)([^a-z]|$) ||
    "$name" =~ (^|[^A-Za-z])([Tt]ests?|[Ss]pecs?)([^a-z]|$) || "$name" =~ [A-Za-z0-9](Tests?|Specs?)([^a-z]|$) ]]
}

# skip_marks: what a skipped test looks like (and one marked "only", which skips all the others), as a JSON list:
# the repo's own "skip_marks" setting, or this list.
skip_marks() {
  local list='[".skip", ".skipif", ".fixme", ".only", "t.Skip", "t.Skipf", "t.SkipNow", "xit", "xtest", "xdescribe", "fit(", "fdescribe", "test.todo", "it.todo", "@pytest.mark.skip", "@pytest.mark.xfail", "@unittest.skip", "@Ignore", "@Disabled"]'
  if [ -f "$CONFIG" ]; then jq -c --argjson d "$list" '.skip_marks // $d' "$CONFIG"; else echo "$list"; fi
}

# file_at <path> <branch or commit>: a file's text there, which may be empty. Fails when GitHub doesn't give it: with 2
# when it's over the 1 MB GitHub sends, otherwise with 1.
file_at() {
  local got path
  path="$(jq -rn --arg path "$1" '$path | split("/") | map(@uri) | join("/")')"
  got="$(gh api "repos/$REPO/contents/$path?ref=$2" 2>/dev/null)" || return 1
  if jq -e '(.content // "") == "" and (.size // 0) > 1000000' <<<"$got" >/dev/null 2>&1; then return 2; fi
  jq -e '(.content // "") != "" or .size == 0' <<<"$got" >/dev/null 2>&1 || return 1
  jq -r '.content // ""' <<<"$got" | base64 -d 2>/dev/null | tr -d '\0'
}

# added_skip <file, as GitHub lists it>: the skip mark on the first line this change adds that has one, or nothing.
# Any added line counts, also when the same words went away elsewhere: that's a skip moving to another test. A big or
# binary file comes without its lines, so then both whole versions are compared. Fails when they can't be read.
added_skip() {
  local path was old="" new
  if jq -e '.patch != null' <<<"$1" >/dev/null; then
    new="$(jq -r '.patch' <<<"$1" | sed -n 's/^+//p')"
  else
    path="$(jq -r .filename <<<"$1")"; was="$(jq -r '.previous_filename // .filename' <<<"$1")"
    new="$(file_at "$path" "$(pr_field .head.sha)")" || return
    if [ "$(jq -r .status <<<"$1")" != added ]; then old="$(file_at "$was" "$(pr_field .base.ref)")" || return 1; fi
    new="$(diff -a <(printf '%s\n' "$old") <(printf '%s\n' "$new") | sed -n 's/^> //p')" || true
  fi
  printf '%s' "$new" | jq -Rrs --argjson marks "$(skip_marks)" '
    . as $new | first($marks[] | . as $mark
      | ((if test("^[A-Za-z0-9]") then "(?<![A-Za-z0-9_])" else "" end) + "\\Q" + . + "\\E"
        + (if test("[A-Za-z0-9]$") then "(?![a-z0-9_])" else "" end)) as $find
      | select($new | test($find)) | $mark) // ""'
}

# allowed_test_changes: the "# Test changes:" lines of the stories this pull request builds, one per line, from main:
# that's what I approved, so a branch can't give itself leave. A story is built here when its "# Branch:" line (or
# feature/<its name> without one) is this branch.
allowed_test_changes() {
  local path text branch
  while IFS= read -r path; do
    [ -n "$path" ] || continue
    text="$(story_at "$path" main | tr -d '\r')"
    branch="$(sed -nE 's#^\# Branch:[[:space:]`]*(feature/[A-Za-z0-9._/-]*[A-Za-z0-9]).*#\1#p' <<<"$text" | sed -n 1p)"
    if [ "${branch:-feature/$(basename "$path" .feature)}" = "$(pr_field .head.ref)" ]; then grep '^# Test changes:' <<<"$text" || true; fi
  done < <(linked_stories)
}

# line_naming <path> <lines>: the first of those lines that names the file, by its whole path or its own name.
line_naming() {
  local line words
  while IFS= read -r line; do
    words=" $(tr -s '`,;:()"'"'"' \t' ' ' <<<"$line" | sed 's/\. / /g; s/\.$//') "
    if [[ "$words" == *" $1 "* || "$words" == *" ${1##*/} "* ]]; then printf '%s\n' "$line"; return 0; fi
  done <<<"$2"
  return 1
}

# Tests: a deleted or newly skipped test stops the merge, unless the story said so up front. Any other change to an
# existing test is only listed, for Hyma to look at closer (protect-tests.feature). A revert I asked for takes the
# feature's tests out with it.
check_tests() {
  local file path was shown state what mark line lines="" asked=0 unread n i
  [ "$exception" != revert ] || return 0
  n="$(jq length <<<"${files_json:-[]}")"
  for (( i = 0; i < n; i++ )); do
    file="$(jq -c ".[$i]" <<<"$files_json")"
    path="$(jq -r .filename <<<"$file")"; was="$(jq -r 'if .status == "renamed" then .previous_filename else .filename end' <<<"$file")"
    state="$(jq -r '.status // "modified"' <<<"$file")"
    is_test "$was" || { was="$path" state="${state/renamed/new name}"; } # it only becomes a test now
    is_test "$was" || continue
    if (( ! asked )); then lines="$(allowed_test_changes)"; asked=1; fi
    # File names come from the branch: only plain characters go in the comment.
    shown="$(printf '%s' "$path" | LC_ALL=C tr -c 'A-Za-z0-9._/@+-' '?')"
    what="" mark="" unread=0
    if [ "$state" != removed ]; then mark="$(added_skip "$file")" || unread=$?; fi
    if [ "$state" = removed ]; then what="is deleted"
    elif [ "$state" = renamed ]; then what="was the test \`$(printf '%s' "$was" | LC_ALL=C tr -c 'A-Za-z0-9._/@+-' '?')\`, and may not run where it is now"
    elif [ "$unread" != 0 ]; then
      if [ "$state" = added ] && [ "$unread" = 2 ]; then exception_notes+=("New test file, too big for the gate to look for skipped tests: \`$shown\`."); continue; fi
      problems+=("Tests: the gate couldn't read \`$shown\` to see if a test in it is skipped now. Re-run the gate, or merge it yourself.")
      continue
    elif [ -n "$mark" ]; then what="has a test that's skipped now (\`$mark\`)"; fi
    if [ -z "$what" ] && [ "$state" = added ]; then continue; fi
    if line="$(line_naming "$was" "$lines")"; then
      exception_notes+=("Test change the story allows: \`$shown\` ${what:-is changed}. The story says: \"${line#\# }\"")
    elif [ -n "$what" ]; then
      problems+=("Tests: \`$shown\` $what. A test that caught a problem stays. Put it back and fix the code. If the test really has to go or move, the story needs a \`# Test changes:\` line on \`main\` that names it and says why.")
    else
      exception_notes+=("Test changed, for Hyma to look at closer: \`$shown\`.")
    fi
  done
}

# Screenshots: a PR that changes a file on the visual list waits for my phone check.
# The screenshot tests themselves run in the repo's CI as a required check.
check_screenshots() {
  local first
  first="$(first_match visual_paths)"
  if [ -n "$first" ] && ! owner_approved; then
    problems+=("Visual PR: it changes \`$first\`, so it waits for your phone check. Take \`needs-approval\` off once the screens look right, or merge it yourself.")
  fi
}

# check_behind: also asked again right before the merge, in case another PR merged meanwhile.
check_behind() {
  local base behind
  base="$(pr_field .base.ref)"
  behind="$(gh api "repos/$REPO/compare/$base...$(pr_field .head.sha)" | jq -r '.behind_by')"
  if [ "$behind" != 0 ]; then
    problems+=("Behind the release branch by $behind commit(s). Merge \`$base\` into this branch and push.")
  fi
}

# Current: the branch has everything on the release branch and no merge conflict.
# (CI having run on the latest commit is part of check_ci.)
check_current() {
  local base mergeable tries=0
  base="$(pr_field .base.ref)"
  check_behind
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
  mapfile -t specs < <(linked_stories)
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
  first="$(first_match sensitive_paths)"
  if [ -n "$first" ] && ! owner_approved; then
    problems+=("Sensitive change: it changes \`$first\`, which is on the stop-and-ask list in \`DEVOPS.md\`. It waits for you.")
  fi
  if [ -z "$exception" ]; then spec_problems; fi
  alert_problems
}

# load_story: read the linked story files as they are on this branch, once, into story_text.
load_story() {
  local path
  [ -z "${story_loaded:-}" ] || return 0
  story_loaded=1 story_text=""
  while IFS= read -r path; do
    [ -n "$path" ] || continue
    story_text+="$(story_at "$path" "$(pr_field .head.sha)")"$'\n'
  done < <(linked_stories)
}

# story_items <header>: the comma-separated items on the stories' "# <header>:" lines,
# one per line, with spaces and backticks trimmed. Call load_story first.
story_items() {
  sed -n "s/^# $1:[[:space:]]*//p" <<<"${story_text:-}" | tr ',' '\n' | tr -d '`\r' |
    sed 's/^[[:space:]]*//; s/[[:space:]]*$//' | grep -v '^$' || true
}

# in_list <item> <list...>: the item is one of the list.
in_list() {
  local want="$1" x; shift
  for x in "$@"; do [ "$x" = "$want" ] && return 0; done
  return 1
}

# wanted_labels: the approval labels this PR should carry: those on the story's
# "# Labels:" line, plus the ones its changed files call for. A type label always
# comes with needs-approval.
wanted_labels() {
  local -a want
  local l
  mapfile -t want < <(story_items Labels)
  if [ -n "$(first_match visual_paths)" ]; then want+=(visual-change); fi
  if [ -n "$(first_match sensitive_paths)" ]; then want+=(sensitive-change); fi
  if in_list visual-change "${want[@]}" || in_list sensitive-change "${want[@]}"; then want+=(needs-approval); fi
  for l in needs-approval visual-change sensitive-change; do
    if in_list "$l" "${want[@]}"; then echo "$l"; fi
  done
}

# Approval: a visual or sensitive change carries needs-approval plus its type label,
# and waits for me. The gate puts the labels on when the story or the changed files call
# for them. I approve by taking needs-approval off (or my own merge); then it passes,
# until a new commit is pushed: then the label goes back on and waits for me again.
check_approval() {
  local l names=""
  local -a wanted add=() fields=()
  load_story
  mapfile -t wanted < <(wanted_labels)
  if ! has_label needs-approval && { (( ${#wanted[@]} == 0 )) || owner_approved; }; then
    for l in "${wanted[@]}"; do
      if [ "$l" != needs-approval ] && ! has_label "$l"; then add+=("$l"); fi
    done
  else
    for l in "${wanted[@]}"; do has_label "$l" || add+=("$l"); done
    has_label needs-approval || in_list needs-approval "${add[@]}" || add+=(needs-approval)
  fi
  if (( ${#add[@]} )); then
    for l in "${add[@]}"; do fields+=(-f "labels[]=$l"); done
    if ! gh api -X POST "repos/$REPO/issues/$PR/labels" "${fields[@]}" >/dev/null; then
      problems+=("Labels: the gate couldn't add \`${add[*]}\` to this pull request. Add them by hand.")
    fi
  fi
  if has_label needs-approval || in_list needs-approval "${add[@]}"; then
    for l in needs-approval visual-change sensitive-change; do
      if has_label "$l" || in_list "$l" "${add[@]}"; then names+="${names:+ and }\`$l\`"; fi
    done
    problems+=("Needs approval: labeled $names, so it waits for you and Justin doesn't merge it. To approve, take \`needs-approval\` off (yourself, or tell Claude to) and the gate looks again, or merge it yourself.")
  fi
}

# Merge order (the three-per-file limit): a story with a "# Merge after:" line waits until
# every pull request (#<n>) or story it names has merged. A story's branch is the one on its
# "# Branch:" line (an epic's stories share one), or feature/<name> when there's no story file.
# Without that line, a file on the story's "# Files:" line may be changed by at most three
# open pull requests into the release branch, this one included.
check_merge_order() {
  local item name branch merged base n file count list open
  local -a after files
  [ -z "$exception" ] || return 0
  load_story
  mapfile -t after < <(story_items 'Merge after')
  if grep -q '^# Merge after:' <<<"$story_text"; then
    for item in "${after[@]}"; do
      case "$item" in
        none*|None*|first|First) continue ;;
        '#'[0-9]*)
          n="${item#\#}"; n="${n%%[!0-9]*}"
          merged="$(gh api "repos/$REPO/pulls/$n" 2>/dev/null | jq -r '.merged // false' || echo false)" ;;
        *)
          name="${item##*/}"; name="${name%.feature}"
          if [[ ! "$name" =~ ^[A-Za-z0-9._-]+$ ]]; then
            problems+=("Merge order: the gate can't read \`$item\` on the story's \`# Merge after:\` line. Name a pull request (\`#12\`) or a story (\`habit-streak\`).")
            continue
          fi
          branch="$(story_at "docs/requirements/features/$name.feature" main |
            sed -nE 's#^\# Branch:[[:space:]`]*(feature/[A-Za-z0-9._/-]*[A-Za-z0-9]).*#\1#p' | head -1)"
          branch="${branch:-feature/$name}"
          # Built on this same branch, so they merge together.
          [ "$branch" != "$(pr_field .head.ref)" ] || continue
          merged="$(gh api "repos/$REPO/pulls?state=closed&head=${REPO%%/*}:$branch&per_page=100" 2>/dev/null |
            jq '[.[] | select(.merged_at != null)] | length > 0' || echo false)" ;;
      esac
      if [ "$merged" != true ]; then
        problems+=("Merge order: the story says it merges after $item, which hasn't merged yet. It waits; re-run the gate once that has merged.")
      fi
    done
    return 0
  fi
  mapfile -t files < <(story_items Files)
  (( ${#files[@]} )) || return 0
  base="$(pr_field .base.ref)"
  if ! open="$(get_all "repos/$REPO/pulls?state=open&base=$base&per_page=100" | jq -r --arg me "$PR" '.[].number | tostring | select(. != $me)')"; then
    problems+=("Merge order: the gate couldn't list the open pull requests into \`$base\`. Re-run the gate.")
    return 0
  fi
  declare -A changes=()
  for n in $open; do
    changes[$n]="$(get_all "repos/$REPO/pulls/$n/files?per_page=100" 2>/dev/null | jq -r '.[].filename' || true)"
  done
  for file in "${files[@]}"; do
    list=""; count=1
    for n in $open; do
      if grep -qxF -- "$file" <<<"${changes[$n]}"; then list+="#$n, "; count=$((count + 1)); fi
    done
    if (( count > 3 )); then
      problems+=("Three-per-file limit: \`$file\` is changed by $count open pull requests into \`$base\` (${list%, } and this one), and this story has no \`# Merge after:\` line. Okufre gives each story on that file a merge order (\`AGILE-PROCESS.md\`, section 10).")
    fi
  done
}

# cut_off_after_merge: the gate merged this one, but a newer look cancelled it before it could say so
# (taking a label off starts one). What follows a merge is still to do.
cut_off_after_merge() {
  local said
  [ "$(pr_field '.merged_by.login // ""')" = "${GATE_BOT_LOGIN:-github-actions[bot]}" ] || return 1
  [[ "$(pr_field .base.ref)" == release/* && "$(pr_field .head.ref)" == feature/* ]] || return 1
  said="$(gate_comment)" || return 1
  [[ "$(jq -r '.body // ""' <<<"$said")" != "Release gate: merged"* ]]
}

# merge_pr: merge with a merge commit, only if the PR's head is still the commit
# every check ran on. GitHub refuses the merge if anyone pushed since.
merge_pr() {
  local sha="$checked_sha" base="$checked_base" out try merged=0
  # GitHub also refuses when the release branch moved a moment ago: look again, then try again.
  for try in 1 2 3; do
    # The checks can take minutes: read the pull request once more, and merge only what was checked.
    load_pr
    if [ "$(pr_field .state)" != open ]; then log "PR $PR was closed meanwhile. Nothing to do."; return 0; fi
    if [ "$(pr_field .head.sha)" != "$sha" ]; then out="Head branch was modified"; break; fi
    if stop_at_draft; then return 0; fi
    if [ "$(pr_field .base.ref)" != "$base" ]; then
      problems+=("Base: this pull request now goes into \`$(pr_field .base.ref)\`, but the checks looked at \`$base\`. Re-run the gate.")
    fi
    if has_label needs-approval; then
      problems+=("Needs approval: labeled \`needs-approval\` while the gate was looking, so it waits for you. Take the label off and the gate looks again, or merge it yourself.")
    fi
    check_behind
    if (( ${#problems[@]} )); then post_not_merged; return 0; fi
    if out="$(gh api -X PUT "repos/$REPO/pulls/$PR/merge" -f merge_method=merge -f sha="$sha" 2>&1)"; then merged=1; break; fi
    log "Merge try $try refused: $out"
    [[ "$out" == *"Base branch was modified"* ]] || break
    sleep "$(setting poll_seconds 30)"
  done
  if [[ "$out" == *"Head branch was modified"* ]]; then
    post_comment "Release gate: not merged. Someone pushed after the checks passed on commit $sha. The gate looks at the new commit by itself."
    return 0
  fi
  if (( ! merged )); then
    post_comment "Release gate: not merged. Every gate check passed on commit $sha, but GitHub refused the merge (\`$(tail -1 <<<"$out")\`). Re-run the gate, or merge it yourself."
    # That one just waits for me. Any other refusal is a real problem.
    if [[ "$out" == *workflow* ]]; then show pending "Waiting for you to merge it: GitHub wouldn't let the gate."
    else show failure "GitHub refused the merge: $(tail -1 <<<"$out")"; fi
    log "Merge refused: $out"
    # GitHub's built-in token can't merge a change to a workflow file, for one. So tell me: only I can.
    ready_alert "GitHub wouldn't let the gate merge it, so merge it yourself."
    return 0
  fi
  show success "Merged."
  finish_merge
}

# finish_merge: what follows a merge the gate made: the notes, the checks it starts, and the comment.
finish_merge() {
  local notes="" n
  after_notes=()
  if declare -F after_merge >/dev/null; then after_merge; fi
  delete_merged_branch
  for n in "${exception_notes[@]}" "${after_notes[@]}"; do notes+=$'\n'"- $n"; done
  close_ready_alert
  post_comment "Release gate: merged with a merge commit. Every gate check passed on commit $(pr_field .head.sha).${notes:+$'\n'$notes}"
  log "Merged."
}

# delete_merged_branch: GitHub's own "Automatically delete head branches" may skip a merge made with the
# built-in token, so the gate deletes the branch it just merged. Only a feature/ branch of this repo, still on
# the commit that merged, that no other open PR comes from or goes into (GitHub closes a PR whose base goes).
delete_merged_branch() {
  local head sha now open path shown
  head="$(pr_field .head.ref)"; sha="$(pr_field .head.sha)"
  [[ "$head" == feature/* && "$(pr_field '.head.repo.full_name // ""')" = "$REPO" ]] || return 0
  # A raw # would cut the address short, and that's another branch. The comment gets plain characters only.
  path="$(jq -rn --arg h "$head" '$h | split("/") | map(@uri) | join("/")')"
  shown="$(LC_ALL=C tr -c 'A-Za-z0-9._/#-' '?' <<<"$head")"; shown="${shown%\?}"
  # The commit is read last, so a push while the gate looks is seen.
  if ! open="$(get_all "repos/$REPO/pulls?state=open&per_page=100" 2>/dev/null |
    jq -r --arg h "$head" --arg me "$PR" '[.[] | select((.number | tostring) != $me and (.head.ref == $h or .base.ref == $h)) | "#\(.number)"] | join(", ")')" ||
    ! now="$(gh api "repos/$REPO/git/matching-refs/heads/$path" 2>/dev/null |
      jq -r --arg r "refs/heads/$head" '.[] | select(.ref == $r) | .object.sha')"; then
    after_notes+=("Couldn't tell whether \`$shown\` is still needed, so it stays. Delete it by hand.")
    return 0
  fi
  if [ -z "$now" ]; then return 0; fi # Gone already.
  if [ "$now" != "$sha" ]; then after_notes+=("Kept \`$shown\`: it has commits that aren't in this merge."); return 0; fi
  if [ -n "$open" ]; then after_notes+=("Kept \`$shown\`: $open still uses it."); return 0; fi
  gh api -X DELETE "repos/$REPO/git/refs/heads/$path" >/dev/null 2>&1 ||
    after_notes+=("Couldn't delete \`$shown\`. Delete it by hand.")
}

# what_changed: the bullets under the PR's "What changes for you" heading ("What changed" on older PRs).
what_changed() {
  pr_field '.body // ""' | tr -d '\r' | awk '
    /^## / { in_section = ($0 ~ /^## What chang(ed|es)/); next }
    in_section && /^[[:space:]]*- [^[:space:]]/ { print }'
}

# is_revert: this PR takes a merged feature back (agents/release-manager.md, job 9).
is_revert() { [[ "$(pr_field .head.ref)" == feature/revert-* || "$(pr_field .title)" == "Revert "* ]]; }

# closed_issues: the issues its stories were written from ("#12"), one per line.
# None for a pull request that only writes stories (docs/requirements/): what the issue asks for isn't built yet.
closed_issues() {
  grep -qvE '^(docs/requirements/.*)?$' <<<"$(changed_files)" || return 0
  load_story; story_items 'From issue' | grep -oE '^#[0-9]+' || true
}

# release_entry: this feature's lines for the release PR's notes.
release_entry() {
  local base spec issue
  base="$(pr_field .base.ref)"
  printf '### %s ([#%s](%s))\n' "$(pr_field .title)" "$PR" "$(pr_field .html_url)"
  while IFS= read -r spec; do
    [ -z "$spec" ] || printf -- '- Spec: [%s](https://github.com/%s/blob/%s/%s)\n' "${spec##*/}" "$REPO" "$base" "$spec"
  done < <(linked_stories)
  what_changed
  # A story written from an issue closes it when the release reaches main.
  if is_revert; then return 0; fi
  while IFS= read -r issue; do
    if [ -n "$issue" ]; then printf -- '- Closes %s\n' "$issue"; fi
  done < <(closed_issues)
}

PLAIN_START='<!-- release-gate:plain-start -->'
PLAIN_ROLLED_BACK='<!-- release-gate:plain-rolled-back -->'
PLAIN_END='<!-- release-gate:plain-end -->'

# agents_changed: the agents whose rulebooks this PR changes, by name ("Hyma, Justin").
agents_changed() {
  local file text name names=""
  while IFS= read -r file; do
    [[ "$file" =~ ^agents/[^/]+\.md$ ]] || continue
    text="$(story_at "$file" "$(pr_field .head.sha)")"
    name="$(sed -n 's/^Name:[[:space:]]*//p' <<<"$text" | sed -n '1s/[[:space:]]*$//p')"
    names+="${names:+, }${name:-\`$file\`}"
  done < <(changed_files)
  printf '%s\n' "$names"
}

# plain_entry: this feature's lines for the release PR's "In plain English" part: its own
# "What changes for you" bullets, which Jesse writes, and the agents whose rulebooks changed.
plain_entry() {
  local bullets agents
  bullets="$(what_changed)"
  agents="$(agents_changed)"
  printf '### %s (#%s)\n%s\n' "$(pr_field .title)" "$PR" "${bullets:-- Its description has no \"What changes for you\" bullets.}"
  if [ -n "$agents" ]; then printf -- '- Agent rulebooks changed: %s.\n' "$agents"; fi
}

# rolled_back: the last line of that part (agents/release-manager.md, job 9). It counts reverts merged
# into this release branch (feature/revert-..., or GitHub's own "Revert ..." title), and releases
# rolled back on main (hotfix/rollback-...) since the day in this branch's name.
rolled_back() {
  local base list here on_main
  base="$(pr_field .base.ref)"
  if ! here="$(gh api "repos/$REPO/pulls?state=closed&base=$base&per_page=100" 2>/dev/null)" ||
    ! on_main="$(gh api "repos/$REPO/pulls?state=closed&base=main&per_page=100" 2>/dev/null)" ||
    ! list="$(jq -rs --arg cut "${base#release/}" '
      (.[0] + [.[2] | .merged_at = "now"] | map(select(.merged_at != null and ((.head.ref | startswith("feature/revert-")) or (.title | startswith("Revert "))))))
      + (.[1] | map(select(.merged_at != null and .merged_at[:10] >= $cut[:10] and (.head.ref | startswith("hotfix/rollback-")))))
      | unique_by(.number) | map("\(.title) (#\(.number))") | join(", ")' <<<"$here $on_main $pr_json")"; then
    echo "The gate couldn't check whether anything was rolled back."
  elif [ -n "$list" ]; then echo "Rolled back: $list."
  else echo "Nothing rolled back."; fi
}

# with_plain_english <release PR body>: the body with this feature added to its "In plain English"
# part. The part is made if it's missing, under the name line if there is one. Text written there by
# hand stays, except an earlier "Nothing rolled back.", since the last line now says that.
with_plain_english() {
  local tail_lines
  tail_lines="$PLAIN_ROLLED_BACK"$'\n\n'"$(rolled_back)"$'\n'"$PLAIN_END"
  ENTRY="$(plain_entry)" TAIL="$tail_lines" START="$PLAIN_START" MARK="$PLAIN_ROLLED_BACK" END="$PLAIN_END" \
    awk '
      function block() { return ENVIRON["ENTRY"] "\n" ENVIRON["TAIL"] }
      { line[NR] = $0
        if ($0 == ENVIRON["START"]) start = NR
        if ($0 == ENVIRON["MARK"]) mark = NR
        if ($0 == ENVIRON["END"]) end = NR
        if (!heading && $0 ~ /^## In plain English/) heading = NR
        else if (heading && !next_heading && $0 ~ /^## /) next_heading = NR }
      END {
        if (start && start < mark && mark < end) {
          for (i = 1; i <= NR; i++) { if (i == mark) print block(); if (i < mark || i > end) print line[i] }
          exit
        }
        if (heading) {
          stop = next_heading ? next_heading : NR + 1
          for (i = 1; i < stop; i++) { if (i > heading) gsub(/ ?Nothing rolled back\./, "", line[i]); print line[i] }
          print ENVIRON["START"] "\n" block() "\n"
          for (i = stop; i <= NR; i++) print line[i]
          exit
        }
        i = 1
        if (line[1] ~ /^\*\*[^*]+\*\*$/) { print line[1] "\n"; i = 2 }
        print "## In plain English\n" ENVIRON["START"] "\n" block() "\n"
        for (; i <= NR; i++) print line[i]
      }'  <<<"$1"
}

# update_lessons_board: when the merged PR changed a file that holds lessons, rebuild
# docs/lessons-board.md and commit it on the release branch. Only ever pushes there, never to main.
# Only Agent Hub has the script; other repos are left alone.
update_lessons_board() {
  local base dir try
  local -a as_gate=(git -c credential.helper= -c "credential.helper=!gh auth git-credential"
    -c user.name="github-actions[bot]" -c user.email="41898282+github-actions[bot]@users.noreply.github.com")
  grep -qE '^(agents/[^/]+\.md|guides/playbook\.md)$' <<<"$(changed_files)" || return 0
  base="$(pr_field .base.ref)"
  [[ "$base" == release/* ]] || return 0
  # A push is refused when something else reached the branch first: start over from the new tip.
  for try in 1 2 3; do
    dir="$(mktemp -d)"
    "${as_gate[@]}" clone -q --depth 1 --branch "$base" "${GATE_GIT_URL:-https://github.com/$REPO.git}" "$dir" || break
    if [ ! -f "$dir/scripts/lessons-board.py" ]; then return 0; fi
    # It only needs the files: no tokens, and -I so no other file in scripts/ can stand in for a Python module.
    (cd "$dir" && env -u GH_TOKEN -u GATE_ALERTS_TOKEN python3 -I scripts/lessons-board.py) >&2 || break
    if [ -z "$(git -C "$dir" status --porcelain -- docs/lessons-board.md)" ]; then return 0; fi
    git -C "$dir" add docs/lessons-board.md || break
    "${as_gate[@]}" -C "$dir" commit -qm "Lessons board: refreshed after #$PR" || break
    if "${as_gate[@]}" -C "$dir" push -q origin "HEAD:refs/heads/$base"; then
      after_notes+=("Updated \`docs/lessons-board.md\` on \`$base\`.")
      return 0
    fi
    log "Lessons board push $try refused."
  done
  after_notes+=("Couldn't update \`docs/lessons-board.md\` on \`$base\`. Run \`python3 scripts/lessons-board.py\` there and commit it.")
}

# update_release_pr: add this pull request to the release PR into main, opening it if needed. Leaves what
# happened in after_notes, and the release PR it found (none: empty) in $release.
update_release_pr() {
  local base owner entry body issue start='<!-- release-gate:start -->' end='<!-- release-gate:end -->'
  base="$(pr_field .base.ref)"
  owner="${REPO%%/*}"
  entry="$(release_entry)"
  if ! release="$(gh api "repos/$REPO/pulls?state=open&base=main&head=$owner:$base" | jq -c '.[0] // empty')"; then
    after_notes+=("Couldn't read the release PR into \`main\`, so this feature isn't in its notes. Add it by hand.") notes_failed=1
  elif [ -z "$release" ]; then
    body="Opened by the release gate when the first feature merged, as a draft: mark it ready when you're done adding to it, which runs its checks once. The gate adds each pull request merged into the release branch, whoever merges it. This PR is always merged by hand."$'\n\n'"## Merged into this release"$'\n'"$start"$'\n'"$entry"$'\n'"$end"
    body="$(with_plain_english "$body")"
    # A draft (draft-release-prs.feature): its checks run once, when I mark it ready, not after every merge.
    if gh api -X POST "repos/$REPO/pulls" -f title="Release $base" -f head="$base" -f base=main -F draft=true -f body="$body" >/dev/null 2>&1; then
      after_notes+=("Opened the release PR into \`main\` as a draft, with this feature in its notes. Mark it ready when you're done adding to it.")
    else
      after_notes+=("Couldn't open the release PR into \`main\`. Open it by hand, or let GitHub Actions create pull requests (see \`devops/README.md\` in Agent Hub).") notes_failed=1
    fi
  else
    body="$(jq -r '.body // ""' <<<"$release" | tr -d '\r')"
    # A feature taken back no longer closes the issue it came from.
    if is_revert; then
      while IFS= read -r issue; do
        [ -z "$issue" ] || body="$(grep -vxF -- "- Closes $issue" <<<"$body" || true)"
      done < <(closed_issues)
    fi
    if grep -qF "([#$PR](" <<<"$body"; then
      after_notes+=("The release PR into \`main\` already lists this feature.")
    else
      if grep -qF "$end" <<<"$body"; then
        # Through the environment: awk -v would turn a \n in a title into a new line.
        body="$(entry="$entry" end="$end" awk '$0 == ENVIRON["end"] { print ENVIRON["entry"] } { print }' <<<"$body")"
      else
        body+=$'\n\n'"## Merged into this release"$'\n'"$start"$'\n'"$entry"$'\n'"$end"
      fi
      body="$(with_plain_english "$body")"
      if gh api -X PATCH "repos/$REPO/pulls/$(jq -r .number <<<"$release")" -f body="$body" >/dev/null 2>&1; then
        after_notes+=("Added this feature to the release PR into \`main\`.")
      else
        after_notes+=("Couldn't update the release PR's notes. Add this feature by hand.") notes_failed=1
      fi
    fi
  fi
}

# After a merge: refresh the lessons board, update the release PR, then start any workflow the settings
# list on the release branch. A merge made with the built-in token doesn't start other workflows by
# itself, but a workflow_dispatch does.
after_merge() {
  local release="" wf base
  base="$(pr_field .base.ref)"
  update_lessons_board
  update_release_pr
  [ -f "$CONFIG" ] || return 0
  while IFS= read -r wf; do start_workflow "$wf" "$base"; done < <(jq -r '.dispatch_workflows // [] | .[]' "$CONFIG")
  # A draft release PR runs its checks when I mark it ready. One that's ready already needs them now.
  if [ -n "$release" ] && [ "$(jq -r .draft <<<"$release")" = false ]; then
    while IFS= read -r wf; do start_workflow "$wf" "$base"; done < <(jq -r '.release_checks // [] | .[]' "$CONFIG")
    # Hyma's check of the whole release, from main's copy, when it's switched on (lean-checks.feature).
    # She waits for the checks above.
    [ "${HYMA_ON_RELEASES:-}" != true ] || start_workflow "$(setting release_qa_workflow "")" main "$(jq -r .number <<<"$release")"
  fi
  # Another open PR may conflict now.
  start_workflow "$(setting conflict_workflow "")" main
}

# in_release_notes: a release PR from this release branch already lists this pull request: the open one, or
# one that's on main (so a late look at an old pull request opens nothing). A line I wrote by hand counts:
# a bullet or heading that starts with #7, or has (#7) in it. A #7 mentioned in passing doesn't.
in_release_notes() {
  local base query listed="(^|\\n)[ \\t]*([-*]|#+|[0-9]+\\.)[ \\t]+([^\\n]*\\()?\\[?#$PR(?![0-9])"
  base="$(pr_field .base.ref)"
  for query in "state=open&base=main&head=${REPO%%/*}:$base" "state=closed&base=main&head=${REPO%%/*}:$base&per_page=100"; do
    if gh api "repos/$REPO/pulls?$query" 2>/dev/null |
      jq -e --arg me "$listed" 'any(.[]; (.state != "closed" or .merged_at != null) and (.body // "" | test($me)))' >/dev/null 2>&1; then return 0; fi
  done
  return 1
}

# merged_by_hand: a pull request into the release branch that merged without the gate, from any branch of
# this repo. (One from main only brings the release branch up to date, so it isn't news.)
merged_by_hand() {
  [ "$(pr_field '.merged // false')" = true ] || return 1
  [[ "$(pr_field .base.ref)" == release/* && "$(pr_field .head.ref)" != main ]] || return 1
  [ "$(pr_field '.head.repo.full_name // ""')" = "$REPO" ]
}

# after_hand_merge: only the release PR's notes. It starts no checks and comments only when it couldn't.
# Two merges in a row can overwrite each other's notes, so it looks again, and adds its own again if they're gone.
after_hand_merge() {
  local release="" try notes_failed=0
  after_notes=()
  load_changed_files || log "Couldn't read every changed file, so the notes may miss an agent's name."
  for try in 1 2 3; do
    if in_release_notes; then log "PR $PR is in the release PR's notes."; return 0; fi
    after_notes=(); notes_failed=0
    update_release_pr
    log "Notes, try $try: ${after_notes[*]}"
    # Couldn't open it: maybe another merge just did. Couldn't read or write it: try again too.
    sleep "$(setting poll_seconds 30)"
  done
  if (( notes_failed )); then post_comment "Release gate: you merged this one. ${after_notes[*]}"; fi
}

# start_workflow <file name> <branch> [pull request number]: start it by name, and say so in the gate's comment.
start_workflow() {
  local -a pr=()
  [ -n "$1" ] || return 0
  if [ -n "${3:-}" ]; then pr=(-f "inputs[pr]=$3"); fi
  if gh api -X POST "repos/$REPO/actions/workflows/$1/dispatches" -f ref="$2" "${pr[@]}" >/dev/null 2>&1; then
    after_notes+=("Started \`$1\` on \`$2\`.")
  else
    after_notes+=("Couldn't start \`$1\` on \`$2\`. Run it by hand from the Actions tab.")
  fi
}

# Merge-ready alert (merge-ready-alert.feature): when every gate check passed on the newest commit
# and only a merge is left (Justin's, or mine on a needs-approval pull request), one issue tells me,
# so it merges before new pushes run the checks again. GitHub emails a new issue to the repo's owner.
# Never two for one pull request; it's closed when the gate merges it, and Justin closes it when he does.
ready_title() { printf 'Ready to merge: %s (#%s)' "$(pr_field .title)" "$PR"; }
open_ready_issues() {
  gh api "repos/$REPO/issues?state=open&labels=ready-to-merge&per_page=100" 2>/dev/null |
    jq -r --arg t "$(ready_title)" --arg said "${1:-}" \
      '.[] | select(.title == $t and ($said == "" or (.body // "" | contains($said) | not))) | .number' 2>/dev/null
}
ready_alert() {
  local found body n
  if ! found="$(open_ready_issues)"; then log "Couldn't read the open ready-to-merge issues, so no alert."; return 0; fi
  body="**Release gate**"$'\n\n'"$(pr_field .html_url) passed every gate check on commit $(pr_field .head.sha). $1 Merging it soon keeps new pushes from running its checks again. This issue is closed when it merges."
  if [ -z "$found" ]; then
    gh api -X POST "repos/$REPO/issues" -f title="$(ready_title)" -f 'labels[]=ready-to-merge' -f body="$body" >/dev/null ||
      log "Couldn't open the ready-to-merge alert."
    return 0
  fi
  # One is open already. If it asks me for something else, it says the new thing, in a comment too: an edit alone doesn't notify me.
  while IFS= read -r n; do
    gh api -X PATCH "repos/$REPO/issues/$n" -f body="$body" >/dev/null &&
      gh api -X POST "repos/$REPO/issues/$n/comments" -f body="**Release gate**"$'\n\n'"$1" >/dev/null ||
      log "Couldn't update the ready-to-merge alert #$n."
  done < <(open_ready_issues "$1")
}
close_ready_alert() {
  local n
  while IFS= read -r n; do
    [ -n "$n" ] || continue
    gh api -X PATCH "repos/$REPO/issues/$n" -f state=closed >/dev/null || log "Couldn't close the ready-to-merge alert #$n."
  done < <(open_ready_issues || true)
}

# only_waits_on_me: every problem is my approval (the needs-approval label, a sensitive or visual change).
only_waits_on_me() {
  local p
  (( ${#problems[@]} > 0 )) || return 1
  for p in "${problems[@]}"; do
    [[ "$p" == "Needs approval:"* || "$p" == "Sensitive change:"* || "$p" == "Visual PR:"* ]] || return 1
  done
}

# waits_for <problem>: what it waits for, in a few words, when nothing is broken. Fails for a real problem.
waits_for() {
  case "$1" in
    "Needs approval:"* | "Sensitive change:"* | "Visual PR:"*) echo "your approval" ;;
    "Merge order: the story says it merges after"*) echo "another story to merge" ;;
    "Reviews: no "*) echo "the code review" ;;
    "Design review: no review"*) echo "Marie's review" ;;
    "Security review: no report"*) echo "Vera's review" ;;
    "QA: no report"*) echo "Hyma's check" ;;
    "CI: stopped waiting"* | "CI hasn't run"*) echo "GitHub's checks" ;;
    "Spec: "*"isn't on \`main\` yet"* | "Security review: the gate can't tell yet"*) echo "its story to reach main" ;;
    "Revert: nothing says you asked"*) echo "the line that says you asked for it" ;;
    *) return 1 ;;
  esac
}

# show <pending|success|failure> <words>: the gate's mark in the pull request's list of checks: yellow while it
# only waits, green, or red when something is broken. The gate's own run is always green, so that one says nothing.
show() {
  gh api -X POST "repos/$REPO/statuses/$checked_sha" -f state="$1" -f context="Release gate result" -f description="${2:0:140}" >/dev/null ||
    log "Couldn't set the gate's mark on the pull request. Its workflow needs \`statuses: write\`."
}

count_built() {
  local c n=0
  for c in "${ALL_CHECKS[@]}"; do
    if declare -F "check_$c" >/dev/null; then n=$((n + 1)); fi
  done
  echo "$n"
}

# post_not_merged: the comment that lists every problem.
post_not_merged() {
  local sha list="" broken="" waits="" what p
  sha="$(pr_field .head.sha)"
  for p in "${problems[@]}"; do
    if ! what="$(waits_for "$p")"; then broken="${broken:-$p}"
    elif [[ ", $waits, " != *", $what, "* ]]; then waits+="${waits:+, }$what"; fi
  done
  for p in "${problems[@]}" "${exception_notes[@]}"; do list+="- $p"$'\n'; done
  if [ -z "$broken" ]; then
    show pending "Waiting for $waits."
    post_comment "Release gate: waiting, nothing is broken. It waits for $waits. Checked commit $sha."$'\n\n'"$list"$'\n'"The gate looks again by itself after a push and when \`needs-approval\` comes off (in Agent Hub, also after a code review or a report from Vera or Marie). For anything else, re-run this PR's own **Release gate** check with **Re-run all jobs** (Checks tab), or merge it yourself."
    log "Waiting for $waits."
    if only_waits_on_me; then ready_alert "It waits only for your approval: take \`needs-approval\` off (or tell Claude to), or merge it yourself."; fi
    return 0
  fi
  show failure "$broken"
  post_comment "Release gate: not merged. Checked commit $sha."$'\n\n'"$list"$'\n'"Fix these and push: the gate looks again after every push. A new comment (like a review or a report) doesn't always start it, so if it stays quiet after one, re-run this PR's own **Release gate** check with **Re-run all jobs** (Checks tab), or merge it yourself."
  log "Not merged: ${#problems[@]} problem(s)."
}

report() {
  local sha built total notes="" n
  sha="$(pr_field .head.sha)"
  built="$(count_built)"
  total="${#ALL_CHECKS[@]}"
  if (( ${#problems[@]} > 0 )); then
    post_not_merged
    return 0
  fi
  if (( built < total )) || [ "$(setting dry_run true)" = true ] || ! declare -F merge_pr >/dev/null; then
    for n in "${exception_notes[@]}"; do notes+=$'\n'"- $n"; done
    post_comment "Release gate: would merge. Checked commit $sha. The gate only reports until every gate check is built ($built of $total so far) and \`dry_run\` is off in \`.github/release-gate.json\`.${notes:+$'\n'$notes}"
    show success "Every gate check passed. Ready to merge."
    log "Would merge (report only)."
    ready_alert "Justin can merge it now."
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
  # I merged or closed it myself: its ready-to-merge issue has done its job.
  if [ "$(pr_field .state)" = closed ]; then
    if cut_off_after_merge; then load_changed_files || true; finish_merge; return 0; fi
    close_ready_alert
    if merged_by_hand; then after_hand_merge; return 0; fi
    log "PR $PR is closed. Nothing else to do."; return 0
  fi
  if ! eligible; then log "PR $PR isn't an open feature PR into a release branch. Nothing to do."; return 0; fi
  if stop_at_draft; then return 0; fi

  # A manual run looks now. Otherwise look once, first_look_minutes after the PR opened.
  if [ "$event" != workflow_dispatch ]; then
    wait="$(seconds_until_first_look "$(pr_field .created_at)" "$(date -u +%s)" "$(setting first_look_minutes 5)")"
    log "Waiting ${wait}s for the first look."
    sleep "$wait"
    load_pr
    if ! eligible; then log "PR $PR was closed or changed. Nothing to do."; return 0; fi
    if stop_at_draft; then return 0; fi
  fi

  # Every check below looks at this commit and base, so only these may merge.
  checked_sha="$(pr_field .head.sha)"; checked_base="$(pr_field .base.ref)"
  # Without the file list, the visual and sensitive checks see nothing, so nothing merges.
  if ! load_changed_files; then
    problems+=("Changed files: the gate couldn't read every file this pull request changes, so it can't tell whether one is visual or sensitive. Re-run the gate, or merge it yourself.")
  fi
  find_exception
  for c in "${ALL_CHECKS[@]}"; do
    if declare -F "check_$c" >/dev/null; then "check_$c"; fi
  done
  report
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then main "$@"; fi
