#!/usr/bin/env bash
# Tests for git-guard.sh. Run in Git Bash:
#   bash test-git-guard.sh                                  # tests the copy next to this file
#   bash test-git-guard.sh ~/.claude/hooks/git-guard.sh     # tests the installed copy
# Prints one line per failure and exits 1 if any fail.

guard="${1:-$(cd "$(dirname "$0")" && pwd)/git-guard.sh}"
fails=0

# A repo that adopted the baseline (DEVOPS.md at the root), on main, for the main-branch rules.
repo="$(mktemp -d)"
git -C "$repo" init -q -b main
touch "$repo/DEVOPS.md"
git -C "$repo" -c user.name=t -c user.email=t@t commit -q --allow-empty -m init
cd "$(mktemp -d)" || exit 1   # run from a folder that is not a repo

# expect <block|ask|allow> <command, JSON-escaped as Claude Code sends it> [cwd]
expect() {
  out="$(printf '{"cwd":"%s","tool_input":{"command":"%s"}}' "${3:-}" "$2" | bash "$guard" 2>/dev/null)"
  code=$?
  if [ "$code" = 2 ]; then got=block
  elif printf '%s' "$out" | grep -q '"permissionDecision":"ask"'; then got=ask
  else got=allow; fi
  [ "$got" = "$1" ] || { echo "FAIL: expected $1, got $got: $2"; fails=$((fails + 1)); }
}

expect block 'git push --force'
expect block 'git push -f origin release/2026-12-12'
expect block 'git push origin +release/2026-12-12'
expect block 'git commit --no-verify -m wip'
expect block 'Set-Location C:\\repo\ngit push --force'
expect block 'git -C C:/repo push --force-with-lease'
expect block 'git -C \"C:\\My Repos\\app\" push --force'
expect block '& \"C:\\Program Files\\Git\\cmd\\git.exe\" push --force'
expect block 'git branch -D main'
expect block 'git push origin main' "$repo"
expect block 'git push origin HEAD:main' "$repo"
expect block 'git push' "$repo"
expect ask   'gh pr merge 3'
expect ask   '& \"C:\\Program Files\\GitHub CLI\\gh.exe\" pr merge 3'
expect ask   'git reset --hard HEAD~1'
expect ask   'git branch -D old-feature'
expect allow 'git push -u origin release/2026-12-12' "$repo"
expect allow 'git push origin main'
expect allow 'git status'
expect allow 'ls -la'

[ "$fails" = 0 ] && echo "All git-guard tests passed." || exit 1
