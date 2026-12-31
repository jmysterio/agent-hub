#!/usr/bin/env bash
# Tests for the "Take Agent Hub back out of a repo" story
# (docs/requirements/features/uninstall-agent-hub.feature). One function per scenario.
# Each runs the real scripts (devops/shim/adopt.sh, then devops/shim/uninstall.sh) against
# throwaway git repos made in a temp folder. Nothing reaches GitHub: what needs real GitHub
# is printed as MANUAL lines.
# Usage, from the repo root: bash tests/uninstall-agent-hub.sh ["scenario name"]
#   (KEEP=1 keeps the temp folder)
set -u

root="$(pwd)"
adopt="$root/devops/shim/adopt.sh"
uninstall="$root/devops/shim/uninstall.sh"
template_wf="$root/devops/template/.github/workflows/version-tag.yml"
template_script="$root/devops/template/.github/scripts/next-version-tag.sh"
work="$(mktemp -d)"
trap '[ -n "${KEEP:-}" ] || rm -rf -- "$work"' EXIT
failed=0
ran=0

# Temp repos ignore the machine's own git settings (hooks, templates) and get a fixed author.
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
export GIT_AUTHOR_NAME=Test GIT_AUTHOR_EMAIL=test@example.com
export GIT_COMMITTER_NAME=Test GIT_COMMITTER_EMAIL=test@example.com
# The scripts compare against this Agent Hub folder's own copies.
export AGENT_HUB_DIR="$root"

# new_repo <name>: an empty git repo on main, with one empty commit.
new_repo() {
  local dir="$work/$1"
  git init -q -b main "$dir"
  git -C "$dir" commit -q --allow-empty -m "first"
  printf '%s\n' "$dir"
}

# adopted_repo <name>: a repo set up the way /adopt-agent-hub leaves it, with the version-tag files too, all committed.
adopted_repo() {
  local dir
  dir="$(new_repo "$1")"
  bash "$adopt" "$dir" v2026.12.17 >/dev/null
  mkdir -p "$dir/.github/workflows" "$dir/.github/scripts"
  cp "$template_wf" "$dir/.github/workflows/version-tag.yml"
  cp "$template_script" "$dir/.github/scripts/next-version-tag.sh"
  git -C "$dir" add -A
  git -C "$dir" commit -q -m "chore: follow Agent Hub v2026.12.17"
  git -C "$dir" tag v2026.12.17
  printf '%s\n' "$dir"
}

check() {
  local what="$1"; shift
  if "$@" >"$work/out" 2>&1; then return 0; fi
  echo "    not ok: $what"
  sed 's/^/      /' "$work/out"
  scenario_ok=0
}
check_not() {
  local what="$1"; shift
  # The refused command's message is kept in $work/said, for the next check to read.
  if "$@" >"$work/out" 2>&1; then
    echo "    not ok: $what (it should have failed)"
    sed 's/^/      /' "$work/out"
    scenario_ok=0
  fi
  cp "$work/out" "$work/said"
}
same() { [ "$1" = "$2" ] || { echo "got [$1], want [$2]"; return 1; }; }
changes() { git -C "$1" status --porcelain | sort | tr '\n' ' '; }
report() {
  ran=$((ran + 1))
  if [ "$scenario_ok" = 1 ]; then echo "PASS: $1"; else echo "FAIL: $1"; failed=$((failed + 1)); fi
}

# Scenario: Agent Hub comes out of a repo
agent_hub_comes_out_of_a_repo() {
  scenario_ok=1
  local repo hub
  # A repo the shim made CLAUDE.md for: everything Agent Hub added goes, CLAUDE.md too.
  repo="$(adopted_repo fresh)"
  bash "$uninstall" plan "$repo" >"$work/plan" 2>&1
  check "the plan runs" grep -q 'Plan to take Agent Hub out of' "$work/plan"
  check "the plan names AGENT-HUB.md" grep -q 'Remove AGENT-HUB.md' "$work/plan"
  check "the plan names the Process section" grep -q 'Remove the "## Process" section from CLAUDE.md' "$work/plan"
  check "the plan names the version-tag workflow" grep -q 'Remove .github/workflows/version-tag.yml' "$work/plan"
  check "the plan names the version-tag script" grep -q 'Remove .github/scripts/next-version-tag.sh' "$work/plan"
  check "the plan changed nothing" same "$(changes "$repo")" ""
  check "apply runs" bash "$uninstall" apply "$repo"
  check "only the shim and version-tag files are gone" same "$(changes "$repo")" \
    " D .github/scripts/next-version-tag.sh  D .github/workflows/version-tag.yml  D AGENT-HUB.md  D CLAUDE.md "

  # Taking the repo off Agent Hub's lists: the update list and Dan's table (the daily check reads that table).
  hub="$work/hub"
  mkdir -p "$hub/.github" "$hub/agents"
  printf '{"about": "x", "repos": ["me/app", "me/other"], "joined": {"me/app": {"version": "v1", "date": "d"}, "me/other": {"version": "v1", "date": "d"}}}\n' >"$hub/.github/agent-hub-repos.json"
  printf '| Project | Repo |\n|---|---|\n| App | `me/app` (private) |\n| Other | `me/other` (public) |\n' >"$hub/agents/project-manager.md"
  check "unlist runs" bash "$uninstall" unlist "$hub" me/app
  check "the repo is off the update list" same "$(jq -c .repos "$hub/.github/agent-hub-repos.json")" '["me/other"]'
  check "the repo's joined record is gone too" same "$(jq -c '.joined | keys' "$hub/.github/agent-hub-repos.json")" '["me/other"]'
  check "the about line stays" same "$(jq -r .about "$hub/.github/agent-hub-repos.json")" x
  check "the repo is off Dan's project table" bash -c "! grep -q 'me/app' '$hub/agents/project-manager.md'"
  check "other rows of Dan's table stay" grep -q '`me/other`' "$hub/agents/project-manager.md"
  check_not "unlist refuses a repo that isn't listed anywhere" bash "$uninstall" unlist "$hub" me/app

  check "the command opens pull requests and never merges" bash -c "grep -q 'gh pr create' '$root/devops/claude-global/commands/uninstall-agent-hub.md' && ! grep -qE 'gh pr merge|gh api [^\`]*merge' '$root/devops/claude-global/commands/uninstall-agent-hub.md'"
  check "the command waits for the owner's OK before changing anything" grep -q 'Wait for my OK' "$root/devops/claude-global/commands/uninstall-agent-hub.md"
  echo "    MANUAL: run /uninstall-agent-hub on a throwaway GitHub repo set up with /adopt-agent-hub; two pull requests open, neither merged."
  report "Agent Hub comes out of a repo"
}

# Scenario: The repo's own work stays
the_repos_own_work_stays() {
  scenario_ok=1
  local repo before_tags
  repo="$(new_repo own-work)"
  mkdir -p "$repo/docs/requirements/features" "$repo/src"
  printf '# My app\n\nMy own rules.\n\n## Commands\n- npm test\n' >"$repo/CLAUDE.md"
  printf 'Feature: mine\n' >"$repo/docs/requirements/features/mine.feature"
  printf 'console.log(1)\n' >"$repo/src/app.js"
  git -C "$repo" add -A && git -C "$repo" commit -q -m "own work"
  git -C "$repo" tag v2026.12.10
  bash "$adopt" "$repo" v2026.12.17 >/dev/null
  # The repo adds a section after the Process section later on.
  printf '\n## Notes\nKeep these.\n' >>"$repo/CLAUDE.md"
  git -C "$repo" add -A && git -C "$repo" commit -q -m "follow Agent Hub, then notes"
  git -C "$repo" tag v2026.12.17
  before_tags="$(git -C "$repo" tag | tr '\n' ' ')"

  check "apply runs" bash "$uninstall" apply "$repo"
  check "only AGENT-HUB.md and CLAUDE.md change" same "$(changes "$repo")" " D AGENT-HUB.md  M CLAUDE.md "
  check "CLAUDE.md is back to the repo's own sections" same "$(cat "$repo/CLAUDE.md")" \
    "$(printf '# My app\n\nMy own rules.\n\n## Commands\n- npm test\n\n## Notes\nKeep these.')"
  check "the stories stay" test -f "$repo/docs/requirements/features/mine.feature"
  check "the code stays" test -f "$repo/src/app.js"
  check "the tags stay" same "$(git -C "$repo" tag | tr '\n' ' ')" "$before_tags"
  check "old commits stay" same "$(git -C "$repo" rev-list --count HEAD)" 3
  report "The repo's own work stays"
}

# Scenario: A file I changed by hand
a_file_i_changed_by_hand() {
  scenario_ok=1
  local repo
  repo="$(adopted_repo hand-edited)"
  # The owner edits the Process section and the version-tag script after the setup.
  sed -i 's/^Small tweaks for this repo only.*/Small tweaks: my own wording here./' "$repo/CLAUDE.md"
  printf '# my tweak\n' >>"$repo/.github/scripts/next-version-tag.sh"
  git -C "$repo" commit -q -am "my edits"

  bash "$uninstall" plan "$repo" >"$work/plan" 2>&1
  check "the plan asks about the edited Process section" grep -q 'ASK: the "## Process" section in CLAUDE.md was changed by hand' "$work/plan"
  check "the plan shows the edits" grep -q '^ *+Small tweaks: my own wording here.' "$work/plan"
  check "the plan lists the edited script as kept" grep -q 'ASK: .github/scripts/next-version-tag.sh stays: it differs from Agent Hub' "$work/plan"
  check "the plan changed nothing" same "$(changes "$repo")" ""

  # Without an answer, apply leaves both edited things in place.
  check "apply runs" bash "$uninstall" apply "$repo"
  check "the edited section stays" grep -q '^## Process' "$repo/CLAUDE.md"
  check "the edited script stays" test -f "$repo/.github/scripts/next-version-tag.sh"
  check "the rest comes out" same "$(changes "$repo")" " D .github/workflows/version-tag.yml  D AGENT-HUB.md "

  # When the owner says yes to one, only that one goes.
  git -C "$repo" checkout -q -- .
  check "apply with a yes for CLAUDE.md runs" bash "$uninstall" apply "$repo" --also CLAUDE.md
  check "the edited section goes" bash -c "! grep -q '^## Process' '$repo/CLAUDE.md'"
  check "the script still stays" test -f "$repo/.github/scripts/next-version-tag.sh"
  check_not "apply refuses a path that isn't in the plan" bash "$uninstall" apply "$repo" --also src/app.js

  # A version-tag file that matches Agent Hub's copy at the repo's version (Agent Hub changed it since) isn't "changed by hand".
  local hub
  hub="$(new_repo old-hub)"
  mkdir -p "$hub/devops/template/.github/workflows" "$hub/devops/template/.github/scripts" "$hub/devops/shim"
  printf 'old workflow\n' >"$hub/devops/template/.github/workflows/version-tag.yml"
  printf 'old script\n' >"$hub/devops/template/.github/scripts/next-version-tag.sh"
  git -C "$hub" add -A && git -C "$hub" commit -q -m "old copies" && git -C "$hub" tag v2026.12.17
  printf 'new workflow\n' >"$hub/devops/template/.github/workflows/version-tag.yml"
  git -C "$hub" commit -q -am "newer workflow"
  repo="$(new_repo older-copy)"
  bash "$adopt" "$repo" v2026.12.17 >/dev/null
  mkdir -p "$repo/.github/workflows"
  printf 'old workflow\n' >"$repo/.github/workflows/version-tag.yml"
  git -C "$repo" add -A && git -C "$repo" commit -q -m "adopt at v2026.12.17"
  AGENT_HUB_DIR="$hub" bash "$uninstall" plan "$repo" >"$work/plan" 2>&1
  check "an older Agent Hub copy counts as Agent Hub's" grep -q 'Remove .github/workflows/version-tag.yml' "$work/plan"

  # A repo that also has DEVOPS.md: its version-tag files may be the DevOps baseline's, so they're asked about.
  repo="$(adopted_repo with-devops)"
  printf '# DEVOPS.md\n' >"$repo/DEVOPS.md"
  git -C "$repo" add -A && git -C "$repo" commit -q -m "devops too"
  bash "$uninstall" plan "$repo" >"$work/plan" 2>&1
  check "with DEVOPS.md, the workflow is asked about" grep -q 'ASK: .github/workflows/version-tag.yml stays: it may have come with /adopt-devops' "$work/plan"
  check "with DEVOPS.md, nothing says remove the workflow" bash -c "! grep -q 'Remove .github/workflows/version-tag.yml' '$work/plan'"

  # A "# " heading after the Process section is the repo's own, never part of the section.
  repo="$(new_repo appendix)"
  bash "$adopt" "$repo" v2026.12.17 >/dev/null
  printf '\n# Appendix\nMy notes.\n' >>"$repo/CLAUDE.md"
  git -C "$repo" add -A && git -C "$repo" commit -q -m "appendix"
  check "apply runs with an appendix" bash "$uninstall" apply "$repo"
  check "the appendix stays" grep -q '^My notes.' "$repo/CLAUDE.md"
  check "the Process section goes" bash -c "! grep -q '^## Process' '$repo/CLAUDE.md'"

  # A "# " line inside a code block in the section is a comment, not a heading: the whole section still goes.
  repo="$(new_repo fenced)"
  bash "$adopt" "$repo" v2026.12.17 >/dev/null
  printf '```bash\n# a shell comment\n```\n' >>"$repo/CLAUDE.md"
  git -C "$repo" add -A && git -C "$repo" commit -q -m "code block"
  bash "$uninstall" plan "$repo" >"$work/plan" 2>&1
  check "the code block counts as an edit to the section" grep -q 'ASK: the "## Process" section' "$work/plan"
  check "apply with a yes for CLAUDE.md runs" bash "$uninstall" apply "$repo" --also CLAUDE.md
  check "none of the section is left behind" bash -c "! grep -q 'a shell comment' '$repo/CLAUDE.md' 2>/dev/null"
  report "A file I changed by hand"
}

# Scenario: A repo without Agent Hub
a_repo_without_agent_hub() {
  scenario_ok=1
  local repo
  repo="$(new_repo plain)"
  printf '# My app\n\n## Process\nMy own process.\n' >"$repo/CLAUDE.md"
  git -C "$repo" add -A && git -C "$repo" commit -q -m "own"
  check_not "plan stops" bash "$uninstall" plan "$repo"
  check "it says the repo doesn't use Agent Hub" grep -q "doesn't use Agent Hub" "$work/said"
  check_not "apply stops" bash "$uninstall" apply "$repo"
  check "nothing changed" same "$(changes "$repo")" ""

  # Set up the old way with /adopt-devops: DEVOPS.md and no AGENT-HUB.md.
  repo="$(new_repo old-way)"
  printf '# DEVOPS.md\n' >"$repo/DEVOPS.md"
  git -C "$repo" add -A && git -C "$repo" commit -q -m "old way"
  check_not "plan stops on an /adopt-devops repo" bash "$uninstall" plan "$repo"
  check "it says it was set up the old way" grep -q '/adopt-devops' "$work/said"
  check "nothing changed there" same "$(changes "$repo")" ""
  report "A repo without Agent Hub"
}

# Scenario: Uncommitted work in the repo
uncommitted_work_in_the_repo() {
  scenario_ok=1
  local repo
  repo="$(adopted_repo dirty)"
  printf 'half done\n' >"$repo/wip.txt"
  printf '\nunsaved line\n' >>"$repo/CLAUDE.md"
  check_not "plan stops" bash "$uninstall" plan "$repo"
  check "it says there's uncommitted work" grep -q 'uncommitted' "$work/said"
  check_not "apply stops" bash "$uninstall" apply "$repo"
  check "the new file is still there" same "$(cat "$repo/wip.txt")" "half done"
  check "the unsaved line is still there" grep -q 'unsaved line' "$repo/CLAUDE.md"
  check "AGENT-HUB.md is still there" test -f "$repo/AGENT-HUB.md"
  check "the command asks what to do and discards nothing" grep -q 'ask me what to do with it' "$root/devops/claude-global/commands/uninstall-agent-hub.md"
  report "Uncommitted work in the repo"
}

# Scenario: Uninstall still knows its own text (docs/requirements/features/updates-carry-more.feature)
uninstall_still_knows_its_own_text() {
  scenario_ok=1
  local hub repo how
  # An Agent Hub whose Process section changed after v2026.12.17.
  hub="$(new_repo changed-hub)"
  mkdir -p "$hub/devops"; cp -R "$root/devops/shim" "$root/devops/template" "$hub/devops/"
  printf '## Process\nThe old text.\nIts second line.\n' >"$hub/devops/shim/claude-md-process.md"
  git -C "$hub" add -A && git -C "$hub" commit -q -m old && git -C "$hub" tag v2026.12.17
  printf '## Process\nThe new text.\n' >"$hub/devops/shim/claude-md-process.md"
  git -C "$hub" commit -q -am new && git -C "$hub" tag v2026.12.30
  for how in plain moved windows edited; do
    repo="$(new_repo "old-text-$how")"
    { printf '# My app\n\nMine.\n\n'; git -C "$hub" show v2026.12.17:devops/shim/claude-md-process.md; } >"$repo/CLAUDE.md"
    sed 's/{{VERSION}}/v2026.12.17/g' "$hub/devops/shim/AGENT-HUB.md" >"$repo/AGENT-HUB.md"
    case "$how" in
      moved) sed -n "s/^This repo's own rules, .*/&/p" "$root/devops/shim/move.sh" | head -n 1 | sed 's/\\//g; s/"$//; s/\.$/./' >>"$repo/CLAUDE.md" ;;
      windows) sed -i 's/$/\r/' "$repo/CLAUDE.md" ;;
      edited) sed -i 's/^Its second line\./My second line./' "$repo/CLAUDE.md" ;;
    esac
    git -C "$repo" add -A && git -C "$repo" commit -q -m "follow v2026.12.17"
    AGENT_HUB_DIR="$hub" bash "$hub/devops/shim/uninstall.sh" plan "$repo" >"$work/plan" 2>&1
    if [ "$how" = edited ]; then
      check "a real edit is still asked about" grep -q 'ASK: the "## Process" section' "$work/plan"
      check "and only that edit is shown" same "$(grep -cE '^ {4}[-+]' "$work/plan")" 2
    else
      check "$how: the plan removes the section" grep -q '^- Remove the "## Process" section from CLAUDE.md. Its other sections stay.' "$work/plan"
      check_not "$how: and asks about nothing" grep -q ASK "$work/plan"
    fi
  done
  # A version line that isn't a version is never handed to git.
  sed -i "s#v2026.12.17#--output=$work/made#g" "$repo/AGENT-HUB.md"; mkdir -p "$work/made:devops/shim"
  git -C "$repo" commit -q -am "odd version"
  AGENT_HUB_DIR="$hub" bash "$hub/devops/shim/uninstall.sh" plan "$repo" >"$work/plan" 2>&1
  check "an odd version line is not used" grep -q 'version not found' "$work/plan"
  check_not "and git wrote nothing for it" test -e "$work/made:devops/shim/claude-md-process.md"
  report "Uninstall still knows its own text"
}

run() {
  if [ -z "${only:-}" ] || [ "$only" = "$1" ]; then "$2"; fi
}
only="${1:-}"
run "Agent Hub comes out of a repo" agent_hub_comes_out_of_a_repo
run "The repo's own work stays" the_repos_own_work_stays
run "A file I changed by hand" a_file_i_changed_by_hand
run "A repo without Agent Hub" a_repo_without_agent_hub
run "Uncommitted work in the repo" uncommitted_work_in_the_repo
run "Uninstall still knows its own text" uninstall_still_knows_its_own_text

if [ "$ran" = 0 ]; then
  echo "No scenario named \"$only\"."
  exit 2
fi
if [ "$failed" -gt 0 ]; then
  echo "$failed scenario(s) failed."
  exit 1
fi
echo "All $ran scenario(s) passed."
