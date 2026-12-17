#!/usr/bin/env bash
# Adds the Agent Hub shim to a repo, and nothing else: AGENT-HUB.md (naming the Agent Hub
# version in use) and a "## Process" section in CLAUDE.md that points to Agent Hub.
# It only changes files. /adopt-agent-hub makes the branch, commit and pull request.
# Usage: bash devops/shim/adopt.sh <repo folder> [version]
#   With no version, it uses the newest version tag in Agent Hub (run git fetch --tags there first).
#   AGENT_HUB_DIR points at another Agent Hub folder (the tests use this).
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
hub="${AGENT_HUB_DIR:-$here/../..}"
repo="${1:-}"
version="${2:-}"
if [ -z "$repo" ] || [ ! -d "$repo" ]; then
  echo "Usage: bash adopt.sh <repo folder> [version]" >&2
  exit 2
fi

if [ -e "$repo/AGENT-HUB.md" ]; then
  echo "$repo already has AGENT-HUB.md, so it already follows Agent Hub. Nothing changed." >&2
  exit 1
fi
if [ -f "$repo/CLAUDE.md" ] && grep -q '^## Process' "$repo/CLAUDE.md"; then
  echo "$repo/CLAUDE.md already has a \"## Process\" section. To move it onto Agent Hub, use devops/shim/move.sh (or /adopt-agent-hub). Nothing changed." >&2
  exit 1
fi

if [ -z "$version" ]; then
  version="$(git -C "$hub" tag --list 'v*' \
    | grep -E '^v[0-9]{4}\.[0-9]{2}\.[0-9]{2}[b-z]?$' | LC_ALL=C sort | tail -n 1 || true)"
  if [ -z "$version" ]; then
    echo "Agent Hub ($hub) has no version tag yet. One appears when the next release merges into its main. Nothing changed." >&2
    exit 1
  fi
fi

cp "$here/AGENT-HUB.md" "$repo/AGENT-HUB.md"
if ! bash "$here/set-version.sh" "$repo/AGENT-HUB.md" "$version"; then
  rm -f -- "$repo/AGENT-HUB.md"
  exit 1
fi

if [ -f "$repo/CLAUDE.md" ]; then
  # Keep the repo's own CLAUDE.md as it is and add the section at the end.
  [ -z "$(tail -c 1 "$repo/CLAUDE.md")" ] || echo >>"$repo/CLAUDE.md"
  echo >>"$repo/CLAUDE.md"
  cat "$here/claude-md-process.md" >>"$repo/CLAUDE.md"
else
  { printf '# CLAUDE.md\n\n'; cat "$here/claude-md-process.md"; } >"$repo/CLAUDE.md"
fi

echo "Added the Agent Hub shim ($version): AGENT-HUB.md, and the Process section in CLAUDE.md."
