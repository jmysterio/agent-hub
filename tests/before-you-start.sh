#!/usr/bin/env bash
# Tests for the story docs/requirements/features/before-you-start.feature (a short list to read before you start).
# Each runs against throwaway folders. Nothing reaches GitHub.
# Run from the repo root: bash tests/before-you-start.sh
set -u
root="$(pwd)"
page=devops/shim/claude-md-process.md
hub_link=https://github.com/jmysterio/agent-hub/blob/main/
work="$(mktemp -d)"
trap 'rm -rf -- "$work"' EXIT
failed=0
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
export GIT_AUTHOR_NAME=Test GIT_AUTHOR_EMAIL=test@example.com
export GIT_COMMITTER_NAME=Test GIT_COMMITTER_EMAIL=test@example.com
result() { if [ "$2" -eq 0 ]; then echo "PASS: $1"; else echo "FAIL: $1"; failed=1; fi; }

# the_list <file>: the list items under "Before you start", up to the first line after them that isn't one.
the_list() { awk '/^\*\*Before you start/ { on = 1; next } on && /^- / { print; seen = 1; next } seen { exit }' "$1"; }

the_list_is_in_the_process_section() {
  local bad=0 repo="$work/app" list count want
  git init -q -b main "$repo"
  git -C "$repo" commit -q --allow-empty -m first
  bash devops/shim/adopt.sh "$repo" v2026.12.24 >/dev/null || return 1
  awk '/^## / { on = ($0 == "## Process") } on' "$repo/CLAUDE.md" >"$work/section.md"
  list="$(the_list "$work/section.md")"
  count="$(grep -c '^- ' <<<"$list")"
  [ "$count" -ge 1 ] && [ "$count" -le 10 ] || { echo "    the list has $count lines, want 1 to 10"; bad=1; }
  for want in "Read \`DEVOPS.md\` before the first branch" "One release branch at a time" "gets a letter" \
    "branch off it and merge into it" "draft release pull request opens after the first merge" \
    "Four or more stories are one epic, on one branch" "approved once it's on \`main\`" \
    "Only I merge into \`main\`, then \`/deploy\`" "Never stop a server you didn't start" "Only I open a \`.env\` file"; do
    grep -qF -- "$want" <<<"$list" || { echo "    the list doesn't say: $want"; bad=1; }
  done
  return "$bad"
}

it_says_which_version_to_read() {
  local home="$work/home" hub app cmd got before after
  hub="$home/Documents/Repositories/agent-hub"; app="$work/named-app"
  mkdir -p "$hub/devops/template" "$app"
  git init -q -b main "$hub"
  echo "rules of the 24th" >"$hub/devops/template/DEVOPS.md"
  git -C "$hub" add -A && git -C "$hub" commit -q -m one && git -C "$hub" tag v2026.12.24
  echo "rules of the 30th" >"$hub/devops/template/DEVOPS.md"
  git -C "$hub" commit -q -am two && git -C "$hub" tag v2026.12.30b
  sed 's/{{VERSION}}/v2026.12.24/g' devops/shim/AGENT-HUB.md >"$app/AGENT-HUB.md"
  cmd="$(awk '/^```/ { on = !on; next } on' "$page")"
  [ -n "$cmd" ] || { echo "    $page gives no command"; return 1; }
  before="$(git -C "$hub" rev-parse HEAD; git -C "$hub" status --porcelain --branch)"
  got="$(cd "$app" && HOME="$home" bash -c "$cmd" 2>&1)"
  after="$(git -C "$hub" rev-parse HEAD; git -C "$hub" status --porcelain --branch)"
  [ "$got" = "rules of the 24th" ] || { echo "    the command printed: $got"; return 1; }
  [ "$before" = "$after" ] || { echo "    the command changed the laptop folder"; return 1; }
}

# slugs <file>: each heading as GitHub writes it in a link.
slugs() { sed -n 's/^##* //p' "$1" | tr '[:upper:]' '[:lower:]' | sed -E 's/[^a-z0-9 _-]//g; s/ /-/g'; }

# check_links <Agent Hub folder>: every line links to a file and section that are there. Names each line that doesn't.
check_links() {
  local hub="$1" line link file section bad=0 seen=0
  while IFS= read -r line; do
    seen=1
    link="$(grep -oE "\]\(${hub_link}[^)]*\)" <<<"$line" | head -n 1)"
    link="${link#"]($hub_link"}"; link="${link%)}"
    file="${link%%#*}"; section="${link#*#}"
    if [ -z "$link" ]; then echo "    no link to its rule: $line"; bad=1
    elif [ ! -f "$hub/$file" ]; then echo "    $file is gone: $line"; bad=1
    elif [ "$file" = "$link" ] || ! slugs "$hub/$file" | grep -qxF -- "$section"; then echo "    no such section in $file: $line"; bad=1
    fi
  done < <(the_list "$hub/$page")
  [ "$seen" -eq 1 ] || { echo "    no list in $page"; return 1; }
  return "$bad"
}

the_list_cant_drift_from_the_rules() {
  local copy="$work/copy" out
  check_links "$root" || return 1
  mkdir "$copy" && cp -R agents guides devops AGILE-PROCESS.md "$copy/"
  check_links "$copy" >/dev/null || { echo "    the untouched copy fails"; return 1; }
  # A section taken out.
  sed -i.bak '/^### 4\. Secrets/d' "$copy/guides/security.md"
  out="$(check_links "$copy")" && { echo "    a missing section passed"; return 1; }
  grep -qF "Only I open a \`.env\` file" <<<"$out" && [ "$(grep -c . <<<"$out")" -eq 1 ] || { echo "    it didn't name that line only: $out"; return 1; }
  # A file taken out.
  mv "$copy/guides/security.md.bak" "$copy/guides/security.md"
  mv "$copy/devops/template/DEVOPS.md" "$copy/gone.md"
  out="$(check_links "$copy")" && { echo "    a missing file passed"; return 1; }
  grep -qF "DEVOPS.md is gone: - Read" <<<"$out" || { echo "    it didn't name the line: $out"; return 1; }
}

the_list_is_in_the_process_section; result "The list is in the Process section" $?
it_says_which_version_to_read; result "It says which version to read" $?
the_list_cant_drift_from_the_rules; result "The list can't drift from the rules" $?
exit "$failed"
