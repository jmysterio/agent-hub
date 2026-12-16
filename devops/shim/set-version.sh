#!/usr/bin/env bash
# Changes the Agent Hub version named in a repo's AGENT-HUB.md, and nothing else.
# Only the one line that starts "Agent Hub version:" changes: the version on it (or the
# {{VERSION}} placeholder in a fresh copy of devops/shim/AGENT-HUB.md) becomes the new one.
# Usage: bash devops/shim/set-version.sh <path to AGENT-HUB.md> <version, like v2026.12.15b>
# Used by devops/shim/adopt.sh and .github/scripts/agent-hub-update.sh.
set -euo pipefail

file="${1:-}"
version="${2:-}"
if [ -z "$file" ] || [ -z "$version" ]; then
  echo "Usage: bash set-version.sh <AGENT-HUB.md> <version>" >&2
  exit 2
fi
if ! [[ "$version" =~ ^v[0-9]{4}\.[0-9]{2}\.[0-9]{2}[b-z]?$ ]]; then
  echo "\"$version\" isn't an Agent Hub version. It looks like v2026.12.15 or v2026.12.15b." >&2
  exit 1
fi
if [ ! -f "$file" ]; then
  echo "No file at $file." >&2
  exit 1
fi
count="$(grep -c '^Agent Hub version: ' "$file" || true)"
if [ "$count" != 1 ]; then
  echo "$file should have exactly one line starting \"Agent Hub version: \". It has $count. Nothing changed." >&2
  exit 1
fi

# Write the new copy next to the file, then swap it in, so a failure never leaves half a file.
tmp="$(mktemp "$file.XXXXXX")"
trap 'rm -f -- "$tmp"' EXIT
awk -v version="$version" '
  /^Agent Hub version: / {
    line = $0
    while ((i = index(line, "{{VERSION}}")) > 0)
      line = substr(line, 1, i - 1) version substr(line, i + 11)
    gsub(/v[0-9][0-9][0-9][0-9]\.[0-9][0-9]\.[0-9][0-9][b-z]?/, version, line)
    if (line == $0 && index(line, version) == 0) { bad = 1 }
    print line
    next
  }
  { print }
  END { if (bad) exit 3 }
' "$file" >"$tmp" || {
  echo "The version line in $file has no version or {{VERSION}} on it. Nothing changed." >&2
  exit 1
}
cat "$tmp" >"$file"
