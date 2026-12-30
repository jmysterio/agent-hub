#!/usr/bin/env bash
# Moves a repo set up the old way (/adopt-devops: DEVOPS.md, and a "## Process" section in
# CLAUDE.md) onto Agent Hub. It only changes files: /adopt-agent-hub makes the branch, commit and
# pull request. It changes these and nothing else:
#   AGENT-HUB.md                  added, naming the Agent Hub version (like adopt.sh)
#   CLAUDE.md                     the old "## Process" section becomes Agent Hub's, in the same place,
#                                 plus one line pointing to this repo's own rules in DEVOPS.md
#   DEVOPS.md                     its "## What's different here" section stays word for word; the rest
#                                 becomes a short pointer to Agent Hub. It stays at the root, so the
#                                 git-guard hook and /start-session still cover the repo.
#   docs/requirements/stories.md  Status column: Building -> In progress, Draft -> Backlog
#   .github/workflows/version-tag.yml, .github/scripts/next-version-tag.sh
#                                 copied from Agent Hub's devops/template/ when the repo has none
# Hold: it stops, changing nothing, until Agent Hub's priorities.md on main has the owner's line
# "Other repositories: READY", or "Other repos: ready" (move-older-repos.feature, priorities-read-right.feature).
#
# Usage:
#   bash move.sh plan  <repo folder> [version]   shows what would change; changes nothing
#   bash move.sh apply <repo folder> [version]   makes those changes
#   With no version, it uses the newest version tag in Agent Hub (run git fetch --tags there first).
#   AGENT_HUB_DIR points at another Agent Hub folder (the tests use this).
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
hub="${AGENT_HUB_DIR:-$here/../..}"
template="$here/../template"
mode="${1:-}"
repo="${2:-}"
version="${3:-}"
tag_files=(".github/workflows/version-tag.yml" ".github/scripts/next-version-tag.sh")
list="docs/requirements/stories.md"
own_heading="## What's different here"

if { [ "$mode" != plan ] && [ "$mode" != apply ]; } || [ -z "$repo" ]; then
  sed -n '17,21p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//' >&2
  exit 2
fi

stop() { echo "$1 Nothing changed." >&2; exit 1; }

# heading_section <file> <heading>: that section, up to the next "# " or "## " heading outside a code block.
heading_section() {
  awk -v h="$2" '/^```/{ fence = !fence } !fence && /^##? /{ inside = ($0 ~ "^" h "[[:space:]]*$") } inside' "$1"
}

# hub_priorities: Agent Hub's priorities.md as it is on main (origin/main when the folder has it),
# so a line that only sits in a local copy doesn't count as the owner's word.
hub_priorities() {
  if git -C "$hub" rev-parse -q --verify refs/remotes/origin/main >/dev/null 2>&1; then
    git -C "$hub" show origin/main:priorities.md 2>/dev/null || true
  elif [ -f "$hub/priorities.md" ]; then
    cat "$hub/priorities.md"
  fi
}

# --- Checks: all of them run before anything changes ---------------------------------
if [ ! -d "$repo" ] || ! git -C "$repo" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  stop "$repo isn't a git repo."
fi
# The line must say exactly that, in capitals or not, with nothing after "ready" but a full stop, starting
# at the edge of the page (indented is code, or part of something else), and not in a code block or a comment.
hold_lines="$(awk '
  # Backticks further on in the line make it code in a sentence, not a block.
  !comment && !/^ ? ? ?```+[^`]+`/ && match($0, /^ ? ? ?(```+|~~~+)/) {
    mark = substr($0, 1, RLENGTH); sub(/^ */, "", mark)
    if (!fence) { fence = mark; next }
    # Only the same mark, at least as long and alone on its line, ends the block.
    if (index(mark, fence) == 1 && substr($0, RLENGTH + 1) ~ /^[[:space:]]*$/) { fence = ""; next }
  }
  fence { next }
  comment || /<!--/ { if (/<!--|-->/) comment = ($0 ~ /<!--([^-]|-[^-]|--[^>])*$/); next }
  1' <<<"$(hub_priorities)")"
if ! grep -Eiq '^([*_-][[:space:]*_-]*)?Other repo(s|sitories):[[:space:]*_]*ready[*_]*\.?[*_]*[[:space:]]*$' <<<"$hold_lines"; then
  stop "Agent Hub isn't released to other repos yet: its priorities.md on main has no \"Other repositories: READY\" line, and only the owner adds it."
fi
if [ -n "$(git -C "$repo" status --porcelain)" ]; then
  git -C "$repo" status --short >&2
  stop "$repo has uncommitted work (above). Nothing was discarded. Commit it or put it aside first."
fi
if [ -e "$repo/AGENT-HUB.md" ]; then
  stop "$repo already has AGENT-HUB.md, so it already follows Agent Hub."
fi
if [ ! -f "$repo/CLAUDE.md" ] || [ -z "$(heading_section "$repo/CLAUDE.md" '## Process')" ]; then
  if [ -f "$repo/CLAUDE.md" ] && grep -q '^## Process' "$repo/CLAUDE.md"; then
    stop "$repo/CLAUDE.md has a heading that starts with \"## Process\" but isn't exactly that. Rename it to \"## Process\" first."
  fi
  stop "$repo/CLAUDE.md has no \"## Process\" section, so it wasn't set up the old way. Use adopt.sh instead."
fi
if [ ! -f "$repo/DEVOPS.md" ]; then
  stop "$repo has no DEVOPS.md, so it wasn't set up the old way. Move it by hand, or ask for a story."
fi
own_rules="$(heading_section "$repo/DEVOPS.md" "$own_heading")"
if [ -z "$own_rules" ]; then
  stop "$repo/DEVOPS.md has no \"$own_heading\" section, so the move can't tell this repo's own rules from the copied ones. Move it by hand, or ask for a story."
fi
if [ -z "$version" ]; then
  version="$(git -C "$hub" tag --list 'v*' \
    | grep -E '^v[0-9]{4}\.[0-9]{2}\.[0-9]{2}[b-z]?$' | LC_ALL=C sort | tail -n 1 || true)"
  [ -n "$version" ] || stop "Agent Hub ($hub) has no version tag yet. One appears when the next release merges into its main."
fi
if ! [[ "$version" =~ ^v[0-9]{4}\.[0-9]{2}\.[0-9]{2}[b-z]?$ ]]; then
  stop "\"$version\" isn't an Agent Hub version. It looks like v2026.12.15 or v2026.12.15b."
fi
if ! git -C "$hub" rev-parse -q --verify "refs/tags/$version" >/dev/null; then
  stop "Agent Hub ($hub) has no $version tag. Run git fetch --tags there, or check the version."
fi
for f in "$here/AGENT-HUB.md" "$here/claude-md-process.md" "$here/set-version.sh"; do
  [ -f "$f" ] || stop "Agent Hub's $f is missing."
done

# The new Process section: Agent Hub's, plus one line for this repo's own rules.
new_process="$(cat "$here/claude-md-process.md")
This repo's own rules, on top of Agent Hub's: the **What's different here** section of this repo's \`DEVOPS.md\`."

# The repo's name, as its DEVOPS.md says it ("How changes to <name> reach `main`").
name="$(sed -n 's/^How changes to \(.*\) reach `main`.*/\1/p' "$repo/DEVOPS.md" | head -n 1)"
[ -n "$name" ] || name="$(basename "$(cd "$repo" && pwd)")"

new_tags=()
for f in "${tag_files[@]}"; do
  if [ ! -e "$repo/$f" ]; then
    [ -f "$template/$f" ] || stop "Agent Hub's devops/template/$f is missing."
    new_tags+=("$f")
  fi
done

# --- plan ------------------------------------------------------------------------------
if [ "$mode" = plan ]; then
  echo "Move $repo onto Agent Hub $version. Files that change:"
  echo "- AGENT-HUB.md: added, naming Agent Hub $version."
  echo "- CLAUDE.md: this Process section is replaced by Agent Hub's, in the same place:"
  heading_section "$repo/CLAUDE.md" '## Process' | sed 's/^/    | /'
  echo "- DEVOPS.md: keeps \"$own_heading\" word for word; the rest becomes a pointer to Agent Hub. Sections that go:"
  gone="$(tr -d '\r' <"$repo/DEVOPS.md" | awk -v h="$own_heading" '/^```/{ fence = !fence } !fence && /^## / && $0 !~ ("^" h "[[:space:]]*$") { sub(/[[:space:]]+$/, ""); print "    " $0 }')"
  if [ -n "$gone" ]; then printf '%s\n' "$gone"; else echo "    (none)"; fi
  if [ -f "$repo/$list" ]; then
    echo "- $list: Status column Building -> In progress, Draft -> Backlog."
  fi
  for f in ${new_tags[@]+"${new_tags[@]}"}; do echo "- $f: added from Agent Hub's devops/template/."; done
  for f in "${tag_files[@]}"; do
    if [ -e "$repo/$f" ]; then echo "- $f: already there, left as it is."; fi
  done
  exit 0
fi

# --- apply -----------------------------------------------------------------------------
# Every check above runs first and every new file is written to a temporary folder, then all
# are swapped in at the end, so a refusal or a missing file never leaves a half-moved repo.
tmp="$(mktemp -d)"
trap 'rm -rf -- "$tmp"' EXIT

cp "$here/AGENT-HUB.md" "$tmp/AGENT-HUB.md"
bash "$here/set-version.sh" "$tmp/AGENT-HUB.md" "$version" >/dev/null

# CLAUDE.md: swap the Process section in place; everything else stays as it was.
printf '%s\n' "$new_process" >"$tmp/process.md"
awk -v newfile="$tmp/process.md" '
  /^```/ { fence = !fence }
  !fence && /^##? / {
    if (inside) { inside = 0; print "" }
    if ($0 ~ /^## Process[[:space:]]*$/ && !done) {
      while ((getline line < newfile) > 0) print line
      inside = 1; done = 1; next
    }
  }
  !inside
' "$repo/CLAUDE.md" >"$tmp/CLAUDE.md"

# DEVOPS.md: a pointer to Agent Hub, then this repo's own rules word for word.
{
  printf '# DEVOPS.md\n\n'
  printf 'How changes to %s reach `main`. Having this file at the root keeps the git-guard hook on here, which blocks pushes to `main`, force-pushes and `--no-verify`.\n\n' "$name"
  printf 'This repo follows Agent Hub (`jmysterio/agent-hub`); `AGENT-HUB.md` names the version it uses. Branches, features, releases and deploys: Agent Hub'"'"'s `devops/template/DEVOPS.md`. Stories and agents: Agent Hub'"'"'s `AGILE-PROCESS.md`. Only this repo'"'"'s own rules are below; anything else goes into Agent Hub, not here.\n\n'
  printf '%s\n' "$own_rules"
} >"$tmp/DEVOPS.md"

# Story list: only the Status column's cells, only in a table whose header names "Status".
if [ -f "$repo/$list" ]; then
  awk -F'|' -v OFS='|' '
    !/^[[:space:]]*\|/ { col = 0 }
    /^[[:space:]]*\|/ && !col {
      for (i = 1; i <= NF; i++) { c = $i; gsub(/^[[:space:]]+|[[:space:]]+$/, "", c); if (c == "Status") col = i }
      print; next
    }
    col && /^[[:space:]]*\|/ {
      c = $col; gsub(/^[[:space:]]+|[[:space:]]+$/, "", c)
      if (c == "Building") $col = " In progress "
      else if (c == "Draft") $col = " Backlog "
    }
    { sub(/Status: Draft, Ready to build, Building, Done\./, "Status: Backlog, Ready to build, In progress, Review ready, Done.") }
    { print }
  ' "$repo/$list" >"$tmp/stories.md"
fi

# Swap everything in.
mv "$tmp/AGENT-HUB.md" "$repo/AGENT-HUB.md"
cat "$tmp/CLAUDE.md" >"$repo/CLAUDE.md"
cat "$tmp/DEVOPS.md" >"$repo/DEVOPS.md"
if [ -f "$tmp/stories.md" ]; then cat "$tmp/stories.md" >"$repo/$list"; fi
for f in ${new_tags[@]+"${new_tags[@]}"}; do
  mkdir -p "$repo/$(dirname "$f")"
  cp "$template/$f" "$repo/$f"
done

echo "Moved $repo onto Agent Hub $version. Changed:"
git -C "$repo" status --porcelain --untracked-files=all | sed 's/^.../- /'
