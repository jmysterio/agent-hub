#!/usr/bin/env bash
# Tests for the story docs/requirements/features/update-my-pc.feature (the update-my-pc script).
# Runs the real PowerShell script with pwsh against throwaway ~/.claude folders in /tmp,
# answering its questions by piping y or n into it.
# Run from the repo root: bash tests/update-my-pc.sh
# pwsh is PowerShell 7. Set PWSH=/path/to/pwsh if it isn't on the PATH.
set -u

script="devops/claude-global/update-my-pc.ps1"
kit="devops/claude-global"
readme="devops/README.md"
today="$(date +%F)"
failed=0
pwsh="${PWSH:-$(command -v pwsh || true)}"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
# What git sees in the repo before any run, to show the script writes nothing here.
repo_before="$(git status --porcelain --untracked-files=all)"

check() {
  # check "<what>" <command...>: prints why when it fails.
  local what="$1"; shift
  if ! "$@"; then
    echo "    missing: $what"
    return 1
  fi
}

result() {
  if [ "$2" -eq 0 ]; then echo "PASS: $1"; else echo "FAIL: $1"; failed=1; fi
}

# A new, empty ~/.claude stand-in. Prints its path.
new_home() {
  local home
  home="$(mktemp -d "$work/claude.XXXX")"
  printf '%s\n' "$home"
}

# run_update <claude home> <answers, one per line> [extra args...]
# Runs the script; its output goes to <claude home>.out.
# The script ends by running the push guard's whole test, 10 seconds or more each time. Only
# hook_checked_at_the_end looks at that, so it sets HOOK_TEST=yes. The other runs find no bash and
# skip it: running it a dozen times here went over CI's 3-minute limit.
run_update() {
  local home="$1" answers="$2"; shift 2
  if [ "${HOOK_TEST:-}" != yes ] && [ $# = 0 ]; then set -- -BashPath "$work/no-such-bash"; fi
  printf '%b' "$answers" | "$pwsh" -NoProfile -File "$script" -ClaudeHome "$home" "$@" > "$home.out" 2>&1
}

out_has() { grep -qF -- "$2" "$1.out"; }
same_file() { cmp -s "$1" "$2"; }
# Print every file under a folder with its modification time, to spot any write.
stamps() { find "$1" -type f -printf '%P %T@\n' | sort; }
# Count the lines that start with a heading.
heading_count() { grep -c "^$2" "$1"; }

# Print one "## " section of a markdown file, heading included, up to the next "#" or "##" heading.
section() {
  awk -v want="$2" '
    /^#{1,2} / { inside = (index($0, want) == 1) }
    inside { print }
  ' "$1" | sed -e :a -e '/^\n*$/{$d;N;ba' -e '}'
}

first_run_on_a_pc_with_nothing_installed() {
  local bad=0 home f name
  home="$(new_home)"
  run_update "$home" 'y\n' || { echo "    script failed:"; sed 's/^/      /' "$home.out"; bad=1; }
  for f in "$kit"/commands/*; do
    name="$(basename "$f")"
    check "commands/$name copied unchanged" same_file "$f" "$home/commands/$name" || bad=1
    check "output names commands/$name as copied" out_has "$home" "Copied: commands/$name" || bad=1
  done
  check "the git-guard hook copied unchanged" same_file "$kit/hooks/git-guard.sh" "$home/hooks/git-guard.sh" || bad=1
  check "output names hooks/git-guard.sh as copied" out_has "$home" "Copied: hooks/git-guard.sh" || bad=1
  check "output says skills are linked by README step 7, not copied" out_has "$home" "step 7" || bad=1
  return "$bad"
}

name_clash_with_a_command_i_made_myself() {
  local bad=0 home kept
  # Yes: the old file is kept as .bak-<date>, then replaced.
  home="$(new_home)"
  mkdir -p "$home/commands"
  printf 'my own start-feature\n' > "$home/commands/start-feature.md"
  run_update "$home" 'y\ny\n'
  check "output names the clash" out_has "$home" "Clash: commands/start-feature.md" || bad=1
  check "it asks before replacing" out_has "$home" "Replace commands/start-feature.md" || bad=1
  check "old file kept as start-feature.md.bak-$today" \
    grep -qx 'my own start-feature' "$home/commands/start-feature.md.bak-$today" || bad=1
  check "the file now holds Agent Hub's copy" same_file "$kit/commands/start-feature.md" "$home/commands/start-feature.md" || bad=1
  # No: the owner's file stays as it was, and no backup is made.
  kept="$(new_home)"
  mkdir -p "$kept/commands"
  printf 'my own start-feature\n' > "$kept/commands/start-feature.md"
  run_update "$kept" 'n\nn\n'
  check "answering n keeps the owner's file" grep -qx 'my own start-feature' "$kept/commands/start-feature.md" || bad=1
  check "answering n makes no backup" test ! -e "$kept/commands/start-feature.md.bak-$today" || bad=1
  check "answering n says it was kept" out_has "$kept" "Kept your commands/start-feature.md" || bad=1
  return "$bad"
}

nothing_changed_since_the_last_run() {
  local bad=0 home before after
  home="$(new_home)"
  run_update "$home" 'y\n'
  before="$(stamps "$home")"
  sleep 1.1
  run_update "$home" ''
  after="$(stamps "$home")"
  check "no file added or written on the second run (same names and times)" test "$before" = "$after" || bad=1
  check "says everything is up to date" out_has "$home" "Everything is up to date." || bad=1
  check "asks no question" test "$(grep -c '(y/n)' "$home.out")" -eq 0 || bad=1
  return "$bad"
}

global_claude_md_sections_stay_in_step() {
  local bad=0 home md fresh kept mine
  home="$(new_home)"
  md="$home/CLAUDE.md"
  printf '%s\n' '# My rules' '' 'keep this line' '' \
    '## DevOps baseline (all coding projects)' '' '- an old devops rule' '' \
    '## Tools (all coding projects)' '' '- an old tools rule' '' \
    '## My own section' '' 'keep me too' > "$md"
  cp "$md" "$work/claude-md-before"
  run_update "$home" 'y\n'
  check "shows the old Tools text as Before" out_has "$home" "- an old tools rule" || bad=1
  check "shows a Before and an After" grep -qF -- "--- After" "$home.out" || bad=1
  check "doesn't show the rest of the file" test "$(grep -c 'keep me too' "$home.out")" -eq 0 || bad=1
  check "asks before saving" out_has "$home" "Save these changes to CLAUDE.md? (y/n)" || bad=1
  check "one DevOps baseline section" test "$(heading_count "$md" '## DevOps baseline')" -eq 1 || bad=1
  check "one Tools section" test "$(heading_count "$md" '## Tools')" -eq 1 || bad=1
  check "Tools section now matches claude-md-addition.md" \
    test "$(section "$md" '## Tools')" = "$(section "$kit/claude-md-addition.md" '## Tools')" || bad=1
  check "DevOps baseline section now matches claude-md-addition.md" \
    test "$(section "$md" '## DevOps baseline')" = "$(section "$kit/claude-md-addition.md" '## DevOps baseline')" || bad=1
  check "the rest of the file is untouched (top)" \
    test "$(section "$md" '# My rules')" = "$(section "$work/claude-md-before" '# My rules')" || bad=1
  check "the rest of the file is untouched (own section)" \
    test "$(section "$md" '## My own section')" = "$(section "$work/claude-md-before" '## My own section')" || bad=1
  check "old CLAUDE.md kept as CLAUDE.md.bak-$today" same_file "$work/claude-md-before" "$md.bak-$today" || bad=1
  # A second run finds nothing to do.
  cp "$md" "$work/claude-md-after"
  run_update "$home" ''
  check "second run leaves CLAUDE.md as it is" same_file "$work/claude-md-after" "$md" || bad=1
  # Answering n leaves the file exactly as it was.
  kept="$(new_home)"
  cp "$work/claude-md-before" "$kept/CLAUDE.md"
  run_update "$kept" 'n\n'
  check "answering n leaves CLAUDE.md unchanged" same_file "$work/claude-md-before" "$kept/CLAUDE.md" || bad=1
  # Missing sections are added at the end, once.
  fresh="$(new_home)"
  printf '%s\n' '# My rules' '' 'keep this line' > "$fresh/CLAUDE.md"
  run_update "$fresh" 'y\n'
  check "missing sections added at the end" test "$(head -3 "$fresh/CLAUDE.md")" = "$(printf '%s\n' '# My rules' '' 'keep this line')" || bad=1
  check "added DevOps baseline once" test "$(heading_count "$fresh/CLAUDE.md" '## DevOps baseline')" -eq 1 || bad=1
  check "added Tools once" test "$(heading_count "$fresh/CLAUDE.md" '## Tools')" -eq 1 || bad=1
  # A section of my own whose heading only starts with "Tools", and a "#" line inside a code
  # block, are mine: left exactly as they are.
  mine="$(new_home)"
  printf '%s\n' '# My rules' '' '## Tools and skills' '' '- my own tools list' '' \
    '## My notes' '' '### Tools' '' '- my subheading list' '' '```bash' '# a comment, not a heading' 'echo hi' '```' '' 'last line' > "$mine/CLAUDE.md"
  cp "$mine/CLAUDE.md" "$work/claude-md-mine"
  run_update "$mine" 'y\n'
  check "my own '## Tools and skills' section is untouched" \
    test "$(section "$mine/CLAUDE.md" '## Tools and skills')" = "$(section "$work/claude-md-mine" '## Tools and skills')" || bad=1
  check "Agent Hub's Tools section added on its own" \
    test "$(heading_count "$mine/CLAUDE.md" '## Tools (all coding projects)')" -eq 1 || bad=1
  check "a '### Tools' subheading and a '#' line inside a code block stay where they were" \
    test "$(head -18 "$mine/CLAUDE.md")" = "$(head -18 "$work/claude-md-mine")" || bad=1
  return "$bad"
}

hook_settings_merged_not_overwritten() {
  local bad=0 home s
  home="$(new_home)"
  s="$home/settings.json"
  cat > "$s" <<'JSON'
{
  "model": "opus",
  "madeUpSetting": { "keep": [1, 2] },
  "hooks": {
    "PreToolUse": [
      { "matcher": "Write", "hooks": [ { "type": "command", "command": "echo mine" } ] }
    ],
    "Stop": [
      { "hooks": [ { "type": "command", "command": "echo stop" } ] }
    ]
  }
}
JSON
  cp "$s" "$work/settings-before"
  run_update "$home" 'y\n'
  check "settings.json is still valid JSON" jq empty "$s" || bad=1
  check "model setting kept" test "$(jq -r '.model' "$s")" = "opus" || bad=1
  check "made-up setting kept" test "$(jq -c '.madeUpSetting' "$s")" = '{"keep":[1,2]}' || bad=1
  check "own PreToolUse hook kept" test "$(jq '[.. | .command? // empty | select(. == "echo mine")] | length' "$s")" -eq 1 || bad=1
  check "own Stop hook kept" test "$(jq '[.hooks.Stop[].hooks[].command] | index("echo stop")' "$s")" = 0 || bad=1
  check "git-guard hook added once" \
    test "$(jq '[.hooks.PreToolUse[].hooks[].command | select(contains("git-guard.sh"))] | length' "$s")" -eq 1 || bad=1
  check "git-guard entry matches settings-snippet.json" \
    test "$(jq -c '.hooks.PreToolUse[] | select(.hooks[].command | contains("git-guard.sh"))' "$s")" = \
         "$(jq -c '.hooks.PreToolUse[0]' "$kit/hooks/settings-snippet.json")" || bad=1
  check "old settings.json kept as settings.json.bak-$today" same_file "$work/settings-before" "$s.bak-$today" || bad=1
  cp "$s" "$work/settings-after"
  run_update "$home" ''
  check "second run leaves settings.json as it is (hook not added twice)" same_file "$work/settings-after" "$s" || bad=1
  return "$bad"
}

guard_blocks_when_it_crashes() {
  local bad=0 home s own guard='.hooks.PreToolUse[].hooks[] | select(.command | contains("git-guard.sh"))'
  # A new install gets the setting.
  home="$(new_home)"
  run_update "$home" 'y\n'
  check "a new install blocks when the guard crashes" \
    test "$(jq -r "$guard | .onFailure" "$home/settings.json")" = block || bad=1
  # A PC that already has the guard, without the setting, gets just that setting.
  home="$(new_home)"
  s="$home/settings.json"
  cat > "$s" <<'JSON'
{
  "model": "opus",
  "hooks": {
    "PreToolUse": [
      { "matcher": "Write", "hooks": [ { "type": "command", "command": "echo mine" } ] },
      { "matcher": "Bash|PowerShell", "hooks": [
        { "type": "command", "command": "bash \"$HOME/.claude/hooks/git-guard.sh\"", "timeout": 90 },
        { "type": "command", "command": "echo also mine" } ] }
    ]
  }
}
JSON
  cp "$s" "$work/settings-no-crash-rule"
  run_update "$home" 'y\n'
  check "an old install gets the setting on the guard, and nothing else changes" \
    test "$(jq -cS . "$s")" = "$(jq -cS '.hooks.PreToolUse[1].hooks[0].onFailure = "block"' "$work/settings-no-crash-rule")" || bad=1
  check "says what it changed" out_has "$home" "now blocks if it crashes" || bad=1
  check "old settings.json kept as settings.json.bak-$today" same_file "$work/settings-no-crash-rule" "$s.bak-$today" || bad=1
  cp "$s" "$work/settings-crash-rule"
  run_update "$home" ''
  check "second run leaves settings.json as it is" same_file "$work/settings-crash-rule" "$s" || bad=1
  # My own choice for the setting stays.
  own="$(new_home)"
  jq '.hooks.PreToolUse[1].hooks[0].onFailure = "continue"' "$work/settings-no-crash-rule" > "$own/settings.json"
  cp "$own/settings.json" "$work/settings-own-choice"
  run_update "$own" 'y\n'
  check "a value I set myself is left alone" same_file "$work/settings-own-choice" "$own/settings.json" || bad=1
  return "$bad"
}

hook_checked_at_the_end() {
  local bad=0 home nobash tail_lines
  home="$(new_home)"
  HOOK_TEST=yes run_update "$home" 'y\n'
  check "prints the git-guard test result" out_has "$home" "All git-guard tests passed." || bad=1
  cp "$home.out" "$work/guard-test.out"
  tail_lines="$(grep -v '^[[:space:]]*$' "$home.out" | tail -2)"
  check "ends with the restart reminder, after the test" \
    grep -qF "Restart Claude Code" <<< "$tail_lines" || bad=1
  # With no bash on the PATH it says how to run the test instead.
  nobash="$(new_home)"
  run_update "$nobash" 'y\n' -BashPath "$work/no-such-bash"
  check "says bash wasn't found" out_has "$nobash" "Git Bash not found" || bad=1
  check "says how to run the test by hand" \
    out_has "$nobash" "bash devops/claude-global/hooks/test-git-guard.sh ~/.claude/hooks/git-guard.sh" || bad=1
  return "$bad"
}

# The last run above went through the push guard's whole test, so this reads what it printed.
the_guards_test_names_every_rule() {
  local bad=0 test="$kit/hooks/test-git-guard.sh" rule count=0 broken="$work/lets-everything-through.sh"
  while IFS= read -r rule; do
    count=$((count + 1))
    check "the guard's test says it checked: $rule" grep -qF -- "PASS: $rule" "$work/guard-test.out" || bad=1
  done < <(sed -n 's/^begin "\(.*\)"$/\1/p' "$test")
  check "the rules are found in the test (found $count)" test "$count" -ge 20 || bad=1
  # A guard that blocks nothing: the rules it breaks are named as failed, never as passed.
  printf '#!/usr/bin/env bash\ncat >/dev/null\n' > "$broken"
  if bash "$test" "$broken" > "$work/guard-broken.out" 2>&1; then echo "    missing: the test fails on a broken guard"; bad=1; fi
  for rule in "Less usual ways to push to main are blocked" "Turning the safety hooks off is stopped"; do
    check "a broken guard fails: $rule" grep -qF -- "FAIL: $rule" "$work/guard-broken.out" || bad=1
    if grep -qF -- "PASS: $rule" "$work/guard-broken.out"; then echo "    missing: a broken guard doesn't pass: $rule"; bad=1; fi
  done
  # A guard that only crashes where it should let a command through: that's a fail too, not a yes.
  printf '#!/usr/bin/env bash\nout="$(bash "%s")"; code=$?\nif [ "$code" = 0 ] && [ -z "$out" ]; then exit 1; fi\nprintf "%%s" "$out"; exit "$code"\n' "$PWD/$kit/hooks/git-guard.sh" > "$broken"
  if bash "$test" "$broken" > "$work/guard-crash.out" 2>&1; then echo "    missing: the test fails on a guard that crashes"; bad=1; fi
  rule="Harmless commands go through"
  check "a crashing guard fails: $rule" grep -qF -- "FAIL: $rule: expected allow, got crash" "$work/guard-crash.out" || bad=1
  if grep -qF -- "PASS: $rule" "$work/guard-crash.out"; then echo "    missing: a crashing guard doesn't pass: $rule"; bad=1; fi
  return "$bad"
}

only_touches_the_claude_folder_and_never_deletes() {
  local bad=0
  check "the script never removes or moves a file" \
    test "$(grep -ciE 'Remove-Item|Move-Item|Rename-Item|\bdel\b|\brm\b|Clear-Content' "$script")" -eq 0 || bad=1
  check "the agent-hub folder is unchanged after the runs" \
    test "$(git status --porcelain --untracked-files=all)" = "$repo_before" || bad=1
  check "$readme Install (one time) says to run the script" \
    grep -qF 'powershell -ExecutionPolicy Bypass -File .\devops\claude-global\update-my-pc.ps1' "$readme" || bad=1
  check "$readme keeps the manual steps, for when the script can't run" \
    grep -qF "By hand, only if the script can't run." "$readme" || bad=1
  echo "    MANUAL: on the Windows PC, run the script from the agent-hub folder in Windows PowerShell (not only pwsh 7) -> same results."
  return "$bad"
}

scenarios="first_run_on_a_pc_with_nothing_installed
name_clash_with_a_command_i_made_myself
nothing_changed_since_the_last_run
global_claude_md_sections_stay_in_step
hook_settings_merged_not_overwritten
guard_blocks_when_it_crashes
hook_checked_at_the_end
the_guards_test_names_every_rule
only_touches_the_claude_folder_and_never_deletes"

if [ -z "$pwsh" ] || [ ! -x "$pwsh" ]; then
  for scenario in $scenarios; do echo "NOT VERIFIED: pwsh not found ($scenario)"; done
  exit 3 # nothing failed, but nothing could run
fi

for scenario in $scenarios; do
  "$scenario"
  result "$scenario" "$?"
done

exit "$failed"
