#!/usr/bin/env bash
# git-guard: Claude Code PreToolUse hook.
# Free stand-in for GitHub branch protection (paid on private repos).
#   Hard block (exit 2): push to main/master, force push, --no-verify, deleting main.
#   Ask first:           commands that throw away work, or merge a PR.
# Everything else passes through untouched.

input="$(cat)"

# Pull the "command" field out of the hook JSON without needing jq.
cmd="$(printf '%s' "$input" | tr -d '\n' \
  | sed -n 's/.*"command"[[:space:]]*:[[:space:]]*"\(\([^"\\]\|\\.\)*\)".*/\1/p')"
[ -z "$cmd" ] && exit 0

# Normalize so the checks below see plain "git push ...": a full path like "...\gh.exe" becomes gh,
# "git -C <dir>" / "git -c <key=value>" lose the option, and multi-line commands (JSON \n) become one line.
cmd="$(printf '%s' "$cmd" | sed -E 's/(git|gh)\.exe(\\")?/\1/g; s/git([[:space:]]+-[cC][[:space:]]+(\\"[^"]*\\"|[^[:space:]]+))+/git/g; s/\\[nrt]/ /g')"

# Only care about git and gh commands.
printf '%s' "$cmd" | grep -Eq '(^|[^[:alnum:]_-])(git|gh)[[:space:]]' || exit 0

block() {
  echo "BLOCKED by git-guard: $1" >&2
  echo "This rule comes from DEVOPS.md. Do not retry another way. Stop and tell the user what you were trying to do." >&2
  exit 2
}

ask() {
  reason="$1"
  printf '{"hookSpecificOutput":{"hookEventName":"PreToolUse","permissionDecision":"ask","permissionDecisionReason":"git-guard: %s"}}\n' "$reason"
  exit 0
}

# --- Hard blocks --------------------------------------------------------------
if printf '%s' "$cmd" | grep -Eq 'git[[:space:]].*--no-verify'; then
  block "--no-verify skips the safety hooks."
fi

# cwd from the hook JSON; Windows paths arrive as C:\\Users\\..., so turn \\ into /.
dir="$(printf '%s' "$input" | tr -d '\n' | sed -n 's/.*"cwd"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' | sed 's/\\\\/\//g')"
top="$(git -C "${dir:-.}" rev-parse --show-toplevel 2>/dev/null)"

# Force push is blocked in every repo.
if printf '%s' "$cmd" | grep -Eq 'git[[:space:]]+push' \
  && printf '%s' "$cmd" | grep -Eq -- '(--force|--force-with-lease|--mirror|[[:space:]]-[a-zA-Z]*f[a-zA-Z]*([[:space:]]|$)|[[:space:]]\+[^[:space:]]+)'; then
  block "force push is not allowed."
fi

# The main-branch rules only apply in repos that adopted the baseline (DEVOPS.md at the root).
if [ -n "$top" ] && [ -f "$top/DEVOPS.md" ] && printf '%s' "$cmd" | grep -Eq 'git[[:space:]]+push'; then
  if printf '%s' "$cmd" | grep -Eq '([[:space:]:]|refs/heads/)(main|master)([[:space:]]|$|\\|;|&)'; then
    block "pushing to main. Main only changes through an approved PR on GitHub."
  fi
  # Bare 'git push' while sitting on main.
  branch="$(git -C "$top" rev-parse --abbrev-ref HEAD 2>/dev/null)"
  # Count the non-flag words after 'git push' (remote, branch). 0 or 1 means "push the current branch".
  args="$(printf '%s' "$cmd" | sed -n 's/.*git[[:space:]]\{1,\}push\(.*\)/\1/p' | sed 's/[;&|].*//')"
  named=0
  for word in $args; do
    case "$word" in -*) ;; *) named=$((named + 1)) ;; esac
  done
  if [ "$named" -le 1 ] && { [ "$branch" = "main" ] || [ "$branch" = "master" ]; }; then
    block "you are on $branch. Switch to the session's release branch before pushing."
  fi
fi

if printf '%s' "$cmd" | grep -Eq 'git[[:space:]]+branch[[:space:]].*-[dD][[:space:]].*(main|master)([[:space:]]|$)'; then
  block "deleting main."
fi

# --- Ask the user first -------------------------------------------------------
if printf '%s' "$cmd" | grep -Eq 'gh[[:space:]]+pr[[:space:]]+merge'; then
  ask "merging a PR. Release PRs into main are merged by the user on GitHub, not by Claude."
fi

if printf '%s' "$cmd" | grep -Eq 'git[[:space:]]+(reset[[:space:]].*--hard|clean[[:space:]].*-[a-zA-Z]*f|checkout[[:space:]]+(--[[:space:]]+)?\.([[:space:]]|$)|restore[[:space:]]+\.|stash[[:space:]]+(drop|clear)|branch[[:space:]].*-D)'; then
  ask "this can throw away uncommitted work or a branch."
fi

exit 0
