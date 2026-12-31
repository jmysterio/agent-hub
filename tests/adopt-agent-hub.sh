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

  echo "    MANUAL: run /adopt-agent-hub on a throwaway repo; its pull request lists only the shim and the two version-tag files."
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
  # What it does in a listed repo: tests/agent-hub-update.sh.

  check "the repo list file is valid JSON with a repos list" jq -e '.repos | type == "array"' "$root/.github/agent-hub-repos.json"
  check "the update workflow exists" test -f "$root/.github/workflows/agent-hub-update.yml"
  check "it runs when a version tag is pushed" grep -q "tags: \[\"v\*\"\]" "$root/.github/workflows/agent-hub-update.yml"
  check "it uses the AGENT_HUB_UPDATE_TOKEN secret" grep -q 'secrets.AGENT_HUB_UPDATE_TOKEN' "$root/.github/workflows/agent-hub-update.yml"
  check "Agent Hub's tag workflow starts it (a tag made by a workflow can't)" grep -q 'gh workflow run agent-hub-update.yml' "$root/.github/workflows/version-tag.yml"

  echo "    MANUAL: add the AGENT_HUB_UPDATE_TOKEN secret and a throwaway repo to .github/agent-hub-repos.json, tag Agent Hub's main; the throwaway repo gets a pull request into its release branch that changes one line of AGENT-HUB.md."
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

# --- Story: Set up Agent Hub in one run (docs/requirements/features/adopt-agent-hub-one-run.feature)
# Claude follows the command file, so these read it for each rule and its order, and run its own commands.
command_file="$root/devops/claude-global/commands/adopt-agent-hub.md"
# step <n>: that numbered step of the command. says <text> <what it has to say...>: each one is in there.
step() { awk -v n="$1" '/^## / { on = ($2 == n ".") } on' "$command_file"; }
says() { local text="$1" want; shift; for want in "$@"; do grep -qF -- "$want" <<<"$text" || { echo "doesn't say: $want"; return 1; }; done; }
# code <step> <text in it>: the bash block in that step with that text, without its indent.
code() { step "$1" | awk -v want="$2" '/^ *```/ { if (on && index(block, want)) { printf "%s", block; exit } on = !on; block = ""; next } on { sub(/^   /, ""); block = block $0 "\n" }'; }
before() { [ "$(grep -nF -- "$1" "$command_file" | head -1 | cut -d: -f1)" -lt "$(grep -nF -- "$2" "$command_file" | head -1 | cut -d: -f1)" ]; }

clashing_rules_come_up_before_anything_changes() {
  scenario_ok=1
  check "step 1 looks for them under any heading" says "$(step 1)" "**Clashing rules.**" "branch, merge or release rules" "under any heading" "the exact words"
  check "step 2 quotes each one" says "$(step 2)" "quote each one word for word" "next to what Agent Hub says"
  check "step 2 asks one question" says "$(step 2)" "ask one question for all of them" "Agent Hub's way, or keep the app's way as a written exception?"
  check "the plan has one question mark in bold" same "$(step 2 | grep -o '?\*\*' | wc -l | tr -d ' ')" 1
  check "it's found and asked before a file changes" before "Clashing rules" "devops/shim/adopt.sh"
  check "the OK comes before a file changes" before "Wait for my OK" "devops/shim/adopt.sh"
  check "the answer goes into the same pull request" says "$(step 4)" "My answer on clashing rules goes in here too" "This repo's exceptions" "what happened to each clashing rule"
  # An update only brings the new Process section along when nobody edited it, so the exceptions stay out of it.
  local heading copy="$work/exceptions.md"; heading="$(step 4 | sed -n "s/.*\`\(#* This repo's exceptions\)\` heading.*/\1/p")"
  { cat "$root/devops/shim/claude-md-process.md"; printf '\n%s\nThese win over Agent Hub here.\n' "$heading"; } >"$copy"
  check "the exceptions stay out of the Process section" same "$(. "$root/devops/shim/process-section.sh"; process_text "$copy")" "$(. "$root/devops/shim/process-section.sh"; process_text "$root/devops/shim/claude-md-process.md")"
  report "Clashing rules come up before anything changes"
}

one_run_opens_both_pull_requests() {
  scenario_ok=1
  local home hub repo out list
  # The command's own lines, on a throwaway repo, with Agent Hub where the laptop has it.
  home="$work/one-run-home"; hub="$home/Documents/Repositories/agent-hub"; mkdir -p "$hub"
  cp -R "$root/devops" "$root/agents" "$hub/"; mkdir -p "$hub/.github"; cp "$root/.github/agent-hub-repos.json" "$hub/.github/"
  git init -q -b main "$hub"; git -C "$hub" add -A; git -C "$hub" commit -q -m hub; git -C "$hub" tag v2026.12.30
  repo="$(new_repo one-run-app)"
  code 4 adopt.sh >"$work/shim-lines"
  check "step 4 gives its lines" test -s "$work/shim-lines"
  check "they run" bash -c "cd '$repo' && HOME='$home' bash '$work/shim-lines'"
  out="$(git -C "$repo" status --porcelain -uall | sort | tr '\n' ' ')"
  check "this repo gets the shim and the version-tag files, nothing else" same "$out" \
    "?? .github/scripts/next-version-tag.sh ?? .github/workflows/version-tag.yml ?? AGENT-HUB.md ?? CLAUDE.md "
  check "CLAUDE.md has the Process section" grep -q '^## Process' "$repo/CLAUDE.md"

  code 5 agent-hub-repos.json | sed 's#<owner>/<repo>#jmysterio/new-app#; s#<version>#v2026.12.30#; s#<YYYY-MM-DD>#2026-12-30#' >"$work/list-lines"
  check "step 5 gives its lines" test -s "$work/list-lines"
  check "they run" bash -c "cd '$hub' && bash '$work/list-lines'"
  list="$hub/.github/agent-hub-repos.json"
  check "the repo is on the update list" jq -e '.repos | index("jmysterio/new-app")' "$list"
  check "with the version and date it joined" jq -e '.joined["jmysterio/new-app"] == {version: "v2026.12.30", date: "2026-12-30"}' "$list"
  check "every other repo is still on it, in the same order" same "$(jq -c '.repos[:-1]' "$list")" "$(jq -c .repos "$root/.github/agent-hub-repos.json")"
  check "nothing else in Agent Hub changed" same "$(git -C "$hub" status --porcelain | tr -d '\n')" " M .github/agent-hub-repos.json"

  check "Agent Hub's pull request adds it to Dan's list too" says "$(step 5)" "Dan's project list" "**Projects tracked**" "agents/project-manager.md"
  check "it says to merge it second" says "$(step 5)" "**Merge this second, after**"
  check "it's the same run, with no new question" says "$(step 5)" "In the same run, without asking again"
  report "One run opens both pull requests"
}

i_protect_main_on_a_public_repo_from_simple_steps() {
  scenario_ok=1
  local six; six="$(step 6)"
  check "a direct link and the exact boxes" says "$six" "https://github.com/<owner>/<repo>/settings/branch_protection_rules/new" "type \`main\`" \
    "Tick **Require a pull request before merging**" "Untick **Require approvals**" "Tick **Do not allow bypassing the above settings**" "every other box unticked"
  check "one line warns about approvals" says "$(grep -F 'Warning, in one line' <<<"$six")" "Require approvals" "locked out"
  check "it's read back" says "$six" "When I say it's done, read it back" "branches/main/protection" "whether \`main\` is protected"
  # The command's own read, on GitHub's answer: only a full rule may read as protected.
  local read_back; read_back="$(sed -n "s/^gh api .*branches\/main\/protection --jq '\(.*\)'$/\1/p" "$command_file")"
  reads() { jq -c "$read_back" <<<"{\"required_pull_request_reviews\": $1, \"enforce_admins\": {\"enabled\": $2}, \"allow_force_pushes\": {\"enabled\": $3}}"; }
  check "a full rule reads as protected" same "$(reads '{"required_approving_review_count": 0}' true false)" '{"pull_request":true,"approvals":0,"no_bypassing":true,"force_pushes":false}'
  check "one my own account can skip doesn't" same "$(reads '{"required_approving_review_count": 0}' false false)" '{"pull_request":true,"approvals":0,"no_bypassing":false,"force_pushes":false}'
  check "one with no pull request doesn't" same "$(reads null true false)" '{"pull_request":false,"approvals":0,"no_bypassing":true,"force_pushes":false}'
  check "the command says what counts" says "$six" 'only when the second one says `pull_request: true`, `approvals: 0`, `no_bypassing: true` and `force_pushes: false`' 'never "protected"'
  check "Claude never changes it" says "$six" "Claude never touches this setting"
  check "a private repo skips it, in one line" says "$(grep -F -- '- **Private:**' <<<"$six")" "skip it" "in one line"
  check "a protected one skips it, in one line" says "$(grep -F -- '- **Already protected:**' <<<"$six")" "skip it" "in one line"
  check_not "nothing in the command writes to GitHub's settings" grep -nE 'gh api.*(-X|--method|-f |-F )' "$command_file"
  report "I protect main on a public repo from simple steps"
}

my_steps_come_once_at_the_end() {
  scenario_ok=1
  local seven n; seven="$(step 7)"
  check "one list, after everything Claude can do" says "$seven" "Do everything you can yourself first" "one numbered list" "nothing for me to do outside it"
  check "each step has a link, the values and how to tell" says "$seven" "Each step has a link, the exact values and how to tell it worked"
  check "it comes after both pull requests" before "## 5. Agent Hub's pull request" "## 7. Hand off"
  check "the protection steps go into it" says "$(step 6)" "these steps go into my list in step 7"
  n="$(grep -c 'ask me two' "$command_file")"
  check "the old questions at the end are gone" same "$n" 0
  report "My steps come once, at the end"
}

done_means_it_was_read_back() {
  scenario_ok=1
  local eight; eight="$(step 8)"
  check "done needs both read back from GitHub" says "$eight" "Call it done only when you've read all of this back from GitHub" "on the update list on Agent Hub's \`main\`" ".github/agent-hub-repos.json?ref=main" "\`main\` is protected, read back"
  check "until then it names what's missing" says "$eight" "Until then, say it isn't finished and name what's missing"
  report "Done means it was read back"
}

# --- Story: Merged branches get deleted, and Justin makes sure of it (docs/requirements/features/merged-branches-delete.feature)
a_new_repo_gets_the_setting_when_it_joins() {
  scenario_ok=1
  local six read_back; six="$(step 6)"
  check "a direct link and the exact box" says "$six" "https://github.com/<owner>/<repo>/settings\`" "tick **Automatically delete head branches**"
  check "a branch that stays is protected first" before "protect that branch first" "tick **Automatically delete head branches**"
  check "the steps go into my list" says "$(step 7)" "Turn on deleting merged branches"
  read_back="$(sed -n "s/^gh api repos\/<owner>\/<repo> --jq '\(.*delete_branch.*\)'$/\1/p" "$command_file")"
  check "its own read sees on" same "$(jq -r "$read_back" <<<'{"delete_branch_on_merge": true}')" true
  check "its own read sees off" same "$(jq -r "$read_back" <<<'{"delete_branch_on_merge": false}')" false
  check "one GitHub won't show isn't on" same "$(jq -r "$read_back" <<<'{}')" null
  check "and the command says so" says "$six" 'never "it'"'"'s on"'
  check "done needs it read back" says "$(step 8)" "\`delete_branch_on_merge\` reads \`true\`"
  report "A new repo gets the setting when it joins Agent Hub"
}

justins_rulebook_says_its_his_job() {
  scenario_ok=1
  local justin="$root/agents/release-manager.md" job
  job="$(grep -E '^10\. \*\*' "$justin")"
  check "a job says who deletes them" says "$job" "Automatically delete head branches" ".github/workflows/release-gate.yml"
  check "and how he checks" says "$job" ".github/workflows/daily-project-check.yml" "Merged branches still there"
  check "he still never deletes one that hasn't merged" says "$(grep '^- Never deletes a branch' "$justin")" "that hasn't merged"
  report "Justin's rulebook says it's his job"
}

new_repo_adopts_agent_hub
release_or_hotfix_into_main_gets_a_version_tag
new_agent_hub_version_opens_update_pull_requests
update_pull_request_has_no_conflicts
clashing_rules_come_up_before_anything_changes
one_run_opens_both_pull_requests
i_protect_main_on_a_public_repo_from_simple_steps
my_steps_come_once_at_the_end
done_means_it_was_read_back
a_new_repo_gets_the_setting_when_it_joins
justins_rulebook_says_its_his_job

if [ "$failed" -gt 0 ]; then
  echo "$failed scenario(s) failed."
  exit 1
fi
echo "All 11 scenarios passed."
