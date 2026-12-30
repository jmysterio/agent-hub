#!/usr/bin/env bash
# Tests for the "Move older repos onto Agent Hub" story
# (docs/requirements/features/move-older-repos.feature). One function per scenario.
# Each runs the real scripts (devops/shim/move.sh, the git-guard hook) against throwaway git
# repos in a temp folder, shaped like Fitness Tracker. Nothing reaches GitHub: what needs real
# GitHub is printed as MANUAL lines.
# Usage, from the repo root: bash tests/move-older-repos.sh   (KEEP=1 keeps the temp folder)
set -u

root="$(pwd)"
move="$root/devops/shim/move.sh"
guard="$root/devops/claude-global/hooks/git-guard.sh"
command_file="$root/devops/claude-global/commands/adopt-agent-hub.md"
work="$(mktemp -d)"
trap '[ -n "${KEEP:-}" ] || rm -rf -- "$work"' EXIT
failed=0

# Temp repos ignore the machine's own git settings (hooks, templates) and get a fixed author.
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

# new_hub <name> [ready]: a stand-in Agent Hub with version tags and a priorities.md.
# With "ready", priorities.md has the owner's line "Other repos: ready".
new_hub() {
  local dir="$work/$1"
  git init -q -b main "$dir"
  {
    printf '# Priorities\n\n1. **Agent Hub**: first.\n'
    [ "${2:-}" = ready ] && printf '\nOther repos: ready\n'
  } >"$dir/priorities.md"
  git -C "$dir" add -A && git -C "$dir" commit -q -m "priorities"
  git -C "$dir" tag v2026.12.16
  git -C "$dir" tag v2026.12.17c
  printf '%s\n' "$dir"
}

# old_repo <name>: a repo set up the old way (/adopt-devops), shaped like Fitness Tracker:
# DEVOPS.md with a "What's different here" section, a Process section in CLAUDE.md,
# and a story list with the old status words. Made-up stories only.
old_repo() {
  local dir="$work/$1"
  git init -q -b main "$dir"
  mkdir -p "$dir/docs/requirements/features"
  cat >"$dir/DEVOPS.md" <<'EOF'
# DEVOPS.md

How changes to Sample app reach `main`. Claude follows this file. Having it at the root also turns on the git-guard hook here, which blocks pushes to `main`, force-pushes and `--no-verify`.

The full process and its master copy live in Agent Hub (`jmysterio/agent-hub`): `devops/template/DEVOPS.md`. This file only says how this repo uses it.

## Same rules as every app

- Release branches are cut to order by the release manager: `release/YYYY-MM-DD`.
- Merge commits only.

## Features

- New features start as a user story with the solution architect.

## What's different here

- No app yet, so no CI checks or `/deploy`. A merge into `main` is the release.
- No release gate here: feature pull requests are merged by hand until this repo has CI.
- Ask me before adding `.github/` workflows or changing this file.
EOF
  cat >"$dir/CLAUDE.md" <<'EOF'
# CLAUDE.md

## Process
Follow DEVOPS.md for branches, features and releases. Feature stories: `docs/requirements/features/`, listed in `docs/requirements/stories.md`.

## Notes
This repo only: keep answers short.
EOF
  cat >"$dir/docs/requirements/stories.md" <<'EOF'
# Stories: sample-app

The solution architect adds a row for each story. Status: Draft, Ready to build, Building, Done.

| Story | Epic | File | Status | Updated |
|---|---|---|---|---|
| Draft notes screen | Sample | docs/requirements/features/draft-notes.feature | Draft | 2026-12-14 |
| Building blocks list | Sample | docs/requirements/features/blocks.feature | Building | 2026-12-14 |
| Ready one | Sample | docs/requirements/features/ready-one.feature | Ready to build | 2026-12-14 |
| Old one | Sample | docs/requirements/features/old-one.feature | Done | 2026-12-14 |
EOF
  printf '# Status: draft\nFeature: Draft notes screen\n' >"$dir/docs/requirements/features/draft-notes.feature"
  printf '# Sample app\n' >"$dir/README.md"
  git -C "$dir" add -A && git -C "$dir" commit -q -m "set up the old way"
  printf '%s\n' "$dir"
}

changed_files() { git -C "$1" status --porcelain --untracked-files=all | sed 's/^...//' | LC_ALL=C sort | tr '\n' ' '; }
# section <file> <heading>: the "## <heading>" section, up to the next "# " or "## " heading.
section() { awk -v h="## $2" '/^##? /{ inside = ($0 == h) } inside' "$1"; }

# Scenario: Fitness Tracker moves over
fitness_tracker_moves_over() {
  scenario_ok=1
  local hub repo
  hub="$(new_hub hub-moves ready)"
  repo="$(old_repo moves)"
  check "the move runs on a repo set up the old way" env AGENT_HUB_DIR="$hub" bash "$move" apply "$repo"
  check "AGENT-HUB.md is added" test -f "$repo/AGENT-HUB.md"
  check "it names Agent Hub's newest version" grep -q '^Agent Hub version: \[v2026\.12\.17c\]' "$repo/AGENT-HUB.md"
  check "CLAUDE.md still has exactly one Process section" same "$(grep -c '^## Process' "$repo/CLAUDE.md")" 1
  check "the old Process line is gone" bash -c "! grep -q 'Follow DEVOPS.md for branches' '$repo/CLAUDE.md'"
  check "the Process section is Agent Hub's now" bash -c "section() { awk -v h='## Process' '/^##? /{ inside = (\$0 == h) } inside' \"\$1\"; }; section '$repo/CLAUDE.md' | grep -q 'Follow Agent Hub, the shared process for all my repos'"
  check "it points to the repo's own rules in DEVOPS.md" bash -c "awk '/^##? /{ inside = (\$0 == \"## Process\") } inside' '$repo/CLAUDE.md' | grep -q \"What's different here\""
  check "it stays where the old one was, before the repo's own sections" bash -c "[ \"\$(grep -n '^## Process' '$repo/CLAUDE.md' | cut -d: -f1)\" -lt \"\$(grep -n '^## Notes' '$repo/CLAUDE.md' | cut -d: -f1)\" ]"
  check "the repo's own CLAUDE.md rules stay" grep -q 'This repo only: keep answers short.' "$repo/CLAUDE.md"
  check_not "a version Agent Hub has no tag for is refused" env AGENT_HUB_DIR="$hub" bash "$move" apply "$(old_repo moves-typo)" v2026.12.71
  check "  and nothing changed" same "$(changed_files "$work/moves-typo")" ""
  git -C "$hub" tag v2026.12.20
  check "a version given by hand is used" env AGENT_HUB_DIR="$hub" bash "$move" apply "$(old_repo moves-version)" v2026.12.20
  check "  and named in AGENT-HUB.md" grep -q '^Agent Hub version: \[v2026\.12\.20\]' "$work/moves-version/AGENT-HUB.md"

  # The command takes this path for an older repo, with the pull request into its open release branch.
  check "/adopt-agent-hub runs move.sh for a repo with a Process section" grep -q 'devops/shim/move.sh' "$command_file"
  check "/adopt-agent-hub no longer stops at a Process section" bash -c "! grep -q 'moving it onto the shim is a story of its own' '$command_file'"
  check "the move's pull request goes into the open release branch" grep -q 'pull request goes into that release branch' "$command_file"
  check "/adopt-agent-hub applies the move after my OK" grep -q 'move.sh apply' "$command_file"

  echo "    MANUAL: run /adopt-agent-hub in Fitness Tracker (after \"Other repos: ready\"); expect one pull request into its open release branch."
  report "Fitness Tracker moves over"
}

# Scenario: The repo's own rules stay
the_repos_own_rules_stay() {
  scenario_ok=1
  local hub repo before
  hub="$(new_hub hub-rules ready)"
  repo="$(old_repo rules)"
  before="$(section "$repo/DEVOPS.md" "What's different here")"
  check "the move runs" env AGENT_HUB_DIR="$hub" bash "$move" apply "$repo"
  check "DEVOPS.md is still at the root" test -f "$repo/DEVOPS.md"
  check "its \"What's different here\" section is word for word the same" same "$(section "$repo/DEVOPS.md" "What's different here")" "$before"
  check "the copied rules are gone" bash -c "! grep -q '^## Same rules as every app' '$repo/DEVOPS.md' && ! grep -q '^## Features' '$repo/DEVOPS.md'"
  check "the rest points to Agent Hub's template" grep -q 'devops/template/DEVOPS.md' "$repo/DEVOPS.md"
  check "  and to AGENT-HUB.md for the version" grep -q 'AGENT-HUB.md' "$repo/DEVOPS.md"
  check "  and keeps the repo's name" grep -q 'How changes to Sample app reach `main`' "$repo/DEVOPS.md"

  # DEVOPS.md stays at the root, so the git-guard hook still guards main in the moved repo.
  git -C "$repo" add -A && git -C "$repo" commit -q -m "moved"
  check "git-guard still blocks a push to main" bash -c "printf '{\"cwd\":\"%s\",\"tool_input\":{\"command\":\"git push origin main\"}}' '$repo' | bash '$guard'; [ \$? = 2 ]"
  check "git-guard still blocks a bare push from main" bash -c "printf '{\"cwd\":\"%s\",\"tool_input\":{\"command\":\"git push\"}}' '$repo' | bash '$guard'; [ \$? = 2 ]"

  # A DEVOPS.md with no "What's different here" section: the move can't tell the repo's own
  # rules from the copied ones, so it stops and changes nothing.
  repo="$(old_repo no-own-rules)"
  printf '# DEVOPS.md\n\n## Branches\nAll copied.\n' >"$repo/DEVOPS.md"
  git -C "$repo" commit -q -am "full copy"
  check_not "a DEVOPS.md with no \"What's different here\" section is refused" env AGENT_HUB_DIR="$hub" bash "$move" apply "$repo"
  cp "$work/out" "$work/said"
  check "  and it says why" grep -q "What's different here" "$work/said"
  check "  and nothing changed" same "$(changed_files "$repo")" ""

  report "The repo's own rules stay"
}

# Scenario: Old story status words are updated
old_story_status_words_are_updated() {
  scenario_ok=1
  local hub repo list
  hub="$(new_hub hub-words ready)"
  repo="$(old_repo words)"
  list="$repo/docs/requirements/stories.md"
  check "the move runs" env AGENT_HUB_DIR="$hub" bash "$move" apply "$repo"
  check "Building says In progress" grep -q '^| Building blocks list | Sample | docs/requirements/features/blocks.feature | In progress | 2026-12-14 |$' "$list"
  check "Draft says Backlog" grep -q '^| Draft notes screen | Sample | docs/requirements/features/draft-notes.feature | Backlog | 2026-12-14 |$' "$list"
  check "other statuses stay" grep -q '| Ready to build |' "$list"
  check "  Done too" grep -q '| Done |' "$list"
  check "only the Status column changes (story names keep their words)" grep -q '^| Draft notes screen |' "$list"
  check "no Draft or Building is left in the Status column" bash -c "! grep -Eq '\\| (Draft|Building) \\| [0-9]{4}-' '$list'"
  check "the status words above the table match Agent Hub's" grep -q 'Status: Backlog, Ready to build, In progress, Review ready, Done.' "$list"
  check "the story files themselves are left alone" grep -q '^# Status: draft' "$repo/docs/requirements/features/draft-notes.feature"
  report "Old story status words are updated"
}

# Scenario: Nothing else changes
nothing_else_changes() {
  scenario_ok=1
  local hub repo
  hub="$(new_hub hub-nothing ready)"
  repo="$(old_repo nothing)"
  check "plan runs" env AGENT_HUB_DIR="$hub" bash "$move" plan "$repo"
  cp "$work/out" "$work/said"
  check "plan doesn't list the kept section as one that goes" bash -c "! grep -q \"^    ## What's different here\" '$work/said'"
  check "plan names every file it would change" bash -c "for f in AGENT-HUB.md CLAUDE.md DEVOPS.md docs/requirements/stories.md .github/workflows/version-tag.yml .github/scripts/next-version-tag.sh; do grep -qF \"\$f\" '$work/said' || { echo \"plan doesn't name \$f\"; exit 1; }; done"
  check "plan shows the Process section it replaces" grep -q 'Follow DEVOPS.md for branches' "$work/said"
  check "plan changes nothing" same "$(changed_files "$repo")" ""
  check "the move runs" env AGENT_HUB_DIR="$hub" bash "$move" apply "$repo"
  check "only the move's files change" same "$(changed_files "$repo")" \
    ".github/scripts/next-version-tag.sh .github/workflows/version-tag.yml AGENT-HUB.md CLAUDE.md DEVOPS.md docs/requirements/stories.md "
  check "the version-tag workflow is Agent Hub's copy" cmp "$root/devops/template/.github/workflows/version-tag.yml" "$repo/.github/workflows/version-tag.yml"
  check "  and its script too" cmp "$root/devops/template/.github/scripts/next-version-tag.sh" "$repo/.github/scripts/next-version-tag.sh"

  # A repo that already has its own version-tag workflow keeps it.
  repo="$(old_repo own-tag)"
  mkdir -p "$repo/.github/workflows"
  printf 'name: my own\n' >"$repo/.github/workflows/version-tag.yml"
  git -C "$repo" add -A && git -C "$repo" commit -q -m "own tag workflow"
  check "the move runs with a version-tag workflow already there" env AGENT_HUB_DIR="$hub" bash "$move" apply "$repo"
  check "the repo's own version-tag workflow is kept" same "$(cat "$repo/.github/workflows/version-tag.yml")" "name: my own"

  # Refusals change nothing.
  git -C "$work/nothing" add -A && git -C "$work/nothing" commit -q -m "moved"
  check_not "a second move is refused" env AGENT_HUB_DIR="$hub" bash "$move" apply "$work/nothing"
  cp "$work/out" "$work/said"
  check "  because AGENT-HUB.md is there now" grep -q 'already has AGENT-HUB.md' "$work/said"
  repo="$(old_repo dirty)"
  printf 'half done\n' >>"$repo/README.md"
  check_not "uncommitted work is refused" env AGENT_HUB_DIR="$hub" bash "$move" apply "$repo"
  check "  and kept as it was" same "$(changed_files "$repo")" "README.md "
  repo="$work/new-style"
  git init -q -b main "$repo"
  printf '# My app\n' >"$repo/CLAUDE.md"
  git -C "$repo" add -A && git -C "$repo" commit -q -m "new"
  check_not "a repo with no Process section is refused (adopt.sh is for that)" env AGENT_HUB_DIR="$hub" bash "$move" apply "$repo"
  check_not "Agent Hub with no version tag is refused" env AGENT_HUB_DIR="$(cd "$hub" && git tag -d v2026.12.16 v2026.12.17c >/dev/null && pwd)" bash "$move" apply "$(old_repo no-tag)"
  check "  and nothing changed" same "$(changed_files "$work/no-tag")" ""

  echo "    MANUAL: the real pull request in Fitness Tracker lists only these six files."
  report "Nothing else changes"
}

# Scenario: Other repos wait for my word
other_repos_wait_for_my_word() {
  scenario_ok=1
  local hub repo clone
  hub="$(new_hub hub-hold)"
  repo="$(old_repo hold)"
  check_not "with no \"Other repos: ready\" line, the move stops" env AGENT_HUB_DIR="$hub" bash "$move" apply "$repo"
  cp "$work/out" "$work/said"
  check "  and says Agent Hub isn't released to other repos yet" grep -q "isn't released to other repos yet" "$work/said"
  check "  and nothing changed" same "$(changed_files "$repo")" ""
  check_not "plan stops too" env AGENT_HUB_DIR="$hub" bash "$move" plan "$repo"

  # A note that only mentions it isn't the word.
  printf '\nOther repos: ready when Fitness Tracker passes\n' >>"$hub/priorities.md"
  git -C "$hub" commit -q -am "a note"
  check_not "a note like \"Other repos: ready when ...\" doesn't count" env AGENT_HUB_DIR="$hub" bash "$move" apply "$repo"
  check "  and nothing changed" same "$(changed_files "$repo")" ""

  # The word counts once it's on Agent Hub's main: a line only in a local copy doesn't.
  clone="$work/hub-hold-clone"
  git clone -q "$hub" "$clone"
  printf '\nOther repos: ready\n' >>"$clone/priorities.md"
  check_not "a line that isn't on Agent Hub's main yet doesn't count" env AGENT_HUB_DIR="$clone" bash "$move" apply "$repo"
  check "  and nothing changed" same "$(changed_files "$repo")" ""

  # Once the owner's line is on main, the same repo moves.
  printf '\nOther repos: ready\n' >>"$hub/priorities.md"
  git -C "$hub" commit -q -am "Other repos: ready"
  git -C "$clone" fetch -q origin
  check "with the line on main, it moves" env AGENT_HUB_DIR="$clone" bash "$move" apply "$repo"

  check "/adopt-agent-hub checks the hold before anything else" grep -q 'Other repos: ready' "$command_file"
  check "the real priorities.md line is only the owner's to add" grep -q 'only I add' "$command_file"
  report "Other repos wait for my word"
}

# Scenario (priorities-read-right.feature): My word on other repos is understood
my_word_on_other_repos_is_understood() {
  scenario_ok=1
  local hub repo line n=0
  for line in '**Other repositories: READY**' 'Other repositories: ready.' '**Other repos:** Ready' '- Other repositories: READY' \
    $'```\ncode\n```\n<!-- a note -->\nOther repositories: READY' $'```inline```\nOther repositories: READY'; do
    n=$((n + 1))
    hub="$(new_hub "hub-word-$n")"; repo="$(old_repo "word-$n")"
    printf '\n%s\n' "$line" >>"$hub/priorities.md"
    git -C "$hub" commit -q -am "my word"
    check "\"$line\" lets it go on" env AGENT_HUB_DIR="$hub" bash "$move" apply "$repo"
  done
  check "/adopt-agent-hub says the same line counts" grep -qF 'Other repositories: READY' "$command_file"
  report "My word on other repos is understood"
}

# Scenario (priorities-read-right.feature): Anything less than ready still stops
anything_less_than_ready_still_stops() {
  scenario_ok=1
  local hub repo text n=0
  for text in 'Nothing about it.' '**Other repositories: NOT READY**' '**Other repositories: READY** when Kaizen passes' \
    '**Other repositories: READY soon**' $'```\n**Other repositories: READY**\n```' $'  ~~~\nOther repositories: READY\n  ~~~' \
    '> Other repositories: READY' '    Other repositories: READY' $'\tOther repositories: READY' \
    $'<!--\nOther repositories: READY\n-->' $'````\n```\nOther repositories: READY\n```\n````' \
    $'- ```\n  Other repositories: READY\n  ```' $'<!-- a --> <!--\nOther repositories: READY\n-->'; do
    n=$((n + 1))
    hub="$(new_hub "hub-less-$n")"; repo="$(old_repo "less-$n")"
    printf '\n%s\n' "$text" >>"$hub/priorities.md"
    git -C "$hub" commit -q -am "less"
    check_not "\"$text\" stops it" env AGENT_HUB_DIR="$hub" bash "$move" apply "$repo"
    check "  and nothing changed" same "$(changed_files "$repo")" ""
  done
  report "Anything less than ready still stops"
}

fitness_tracker_moves_over
the_repos_own_rules_stay
old_story_status_words_are_updated
nothing_else_changes
other_repos_wait_for_my_word
my_word_on_other_repos_is_understood
anything_less_than_ready_still_stops

if [ "$failed" -gt 0 ]; then
  echo "$failed scenario(s) failed."
  exit 1
fi
echo "All 5 scenarios passed."
