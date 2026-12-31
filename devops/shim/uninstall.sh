#!/usr/bin/env bash
# Takes Agent Hub back out of a repo: the reverse of adopt.sh. It removes only what the Agent Hub
# setup adds (AGENT-HUB.md, the "## Process" section in CLAUDE.md, and the version-tag files when
# they still match Agent Hub's copies). A file changed by hand is listed and left alone unless the
# owner says yes to it (--also). It only changes files: /uninstall-agent-hub makes the branches,
# commits and pull requests. Version tags and old commits are never touched.
#
# Usage:
#   bash uninstall.sh plan  <repo folder>                    shows what would change; changes nothing
#   bash uninstall.sh apply <repo folder> [--also <path>]... makes the plan's changes
#        --also CLAUDE.md, --also .github/workflows/version-tag.yml or
#        --also .github/scripts/next-version-tag.sh: remove that one even though it was changed by hand
#   bash uninstall.sh unlist <Agent Hub folder> <owner/repo> takes the repo off Agent Hub's update list
#        and Dan's project table (the daily project check reads its projects from that table)
# AGENT_HUB_DIR points at another Agent Hub folder for the comparisons (the tests use this).
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
hub="${AGENT_HUB_DIR:-$here/../..}"
# shellcheck source=process-section.sh
source "$here/process-section.sh"
tag_files=(".github/workflows/version-tag.yml" ".github/scripts/next-version-tag.sh")

usage() {
  sed -n '9,15p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//' >&2
  exit 2
}

# strip_trailing_blanks: prints stdin without the blank lines at its end.
strip_trailing_blanks() {
  awk '{ lines[NR] = $0 } /[^[:space:]]/ { last = NR } END { for (i = 1; i <= last; i++) print lines[i] }'
}

# process_section <CLAUDE.md>: prints the "## Process" section (to the next "# " or "## " heading outside a code block), trailing blanks dropped.
process_section() {
  awk '/^```/{ fence = !fence } !fence && /^##? /{ inside = ($0 ~ /^## Process[[:space:]]*$/) } inside' "$1" | strip_trailing_blanks
}

# without_process <CLAUDE.md>: prints CLAUDE.md with the "## Process" section taken out.
without_process() {
  local rest
  rest="$(awk '/^```/{ fence = !fence } !fence && /^##? /{ inside = ($0 ~ /^## Process[[:space:]]*$/) } !inside' "$1")"
  # When the section was the last one, the blank line before it goes too.
  printf '%s\n' "$rest" | strip_trailing_blanks
}

# known_section <text>: it's Agent Hub's own text, now or in any older version, so nobody edited it by hand.
known_section() {
  local known text ok=1
  known="$(mktemp -d)"
  known_process "$hub" "$known"
  process_text "$here/claude-md-process.md" >"$known/here"
  text="$(printf '%s\n' "$1" | tr -d '\r')"
  if is_agent_hubs "$text" "$known"; then ok=0; fi
  rm -rf -- "$known"
  return "$ok"
}

# their_version <version>: Agent Hub's text for the section at that version, or its newest when that's not known.
their_version() {
  { [ -n "$1" ] && git -C "$hub" show "$1:devops/shim/claude-md-process.md" 2>/dev/null; } || cat "$here/claude-md-process.md"
}

# only_heading_left <text>: true when nothing but a "# CLAUDE.md" heading (or nothing) is left.
only_heading_left() {
  [ -z "$(printf '%s\n' "$1" | grep -v -e '^[[:space:]]*$' -e '^# CLAUDE\.md[[:space:]]*$' || true)" ]
}

# check_repo <repo>: stops (exit 1) unless the repo uses Agent Hub and has no uncommitted work.
check_repo() {
  local repo="$1"
  if [ ! -d "$repo" ] || ! git -C "$repo" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    echo "$repo isn't a git repo. Nothing changed." >&2
    exit 1
  fi
  if [ -n "$(git -C "$repo" status --porcelain)" ]; then
    echo "$repo has uncommitted work. Nothing changed and nothing was discarded. Commit or put it aside first:" >&2
    git -C "$repo" status --short >&2
    exit 1
  fi
  if [ ! -e "$repo/AGENT-HUB.md" ]; then
    if [ -e "$repo/DEVOPS.md" ]; then
      echo "$repo has DEVOPS.md and no AGENT-HUB.md: it was set up the old way, with /adopt-devops, and doesn't use Agent Hub. This command only takes out Agent Hub. Nothing changed." >&2
    else
      echo "$repo has no AGENT-HUB.md, so it doesn't use Agent Hub. Nothing changed." >&2
    fi
    exit 1
  fi
}

# Fills these from the repo, without changing it.
remove=()         # paths to delete
ask=()            # paths changed by hand (CLAUDE.md here means its Process section)
claude_action=""  # "", "section" (remove the section) or "file" (remove CLAUDE.md, nothing else in it)
section_edited=0
version=""        # the Agent Hub version named in AGENT-HUB.md
declare -A why    # why each non-CLAUDE.md ASK item is asked about
look() {
  local repo="$1" f section
  remove=("AGENT-HUB.md")
  ask=()
  claude_action=""
  section_edited=0
  if [ -f "$repo/CLAUDE.md" ] && grep -q '^## Process[[:space:]]*$' "$repo/CLAUDE.md"; then
    section="$(process_section "$repo/CLAUDE.md")"
    if ! known_section "$section"; then
      section_edited=1
      ask+=("CLAUDE.md")
    fi
    if only_heading_left "$(without_process "$repo/CLAUDE.md")"; then claude_action="file"; else claude_action="section"; fi
  fi
  version="$(sed -n 's/^Agent Hub version: \[\([^]]*\)\].*/\1/p' "$repo/AGENT-HUB.md" | head -n 1)"
  # It goes into git commands, so only a real version will do.
  if ! [[ "$version" =~ ^v[0-9]{4}\.[0-9]{2}\.[0-9]{2}[b-z]?$ ]]; then version=""; fi
  for f in "${tag_files[@]}"; do
    [ -f "$repo/$f" ] || continue
    if [ -e "$repo/DEVOPS.md" ]; then
      # /adopt-devops copies these too, so in a repo with DEVOPS.md they may not be Agent Hub's.
      ask+=("$f")
      why["$f"]="it may have come with /adopt-devops (this repo has DEVOPS.md)"
    elif matches_hub_copy "$repo/$f" "$f"; then
      remove+=("$f")
    else
      ask+=("$f")
      why["$f"]="it differs from Agent Hub's copy (now${version:+ and at $version}), so it was probably changed by hand"
    fi
  done
}

# matches_hub_copy <file> <path>: true when the file is the same as Agent Hub's copy, now or at the repo's version.
matches_hub_copy() {
  cmp -s "$1" "$hub/devops/template/$2" && return 0
  [ -n "$version" ] && git -C "$hub" cat-file -e "$version:devops/template/$2" 2>/dev/null \
    && cmp -s "$1" <(git -C "$hub" show "$version:devops/template/$2")
}

plan() {
  local repo="$1" f
  check_repo "$repo"
  look "$repo"
  echo "Plan to take Agent Hub out of $repo:"
  echo "- Remove AGENT-HUB.md (Agent Hub ${version:-version not found})."
  if [ -n "$claude_action" ] && [ "$section_edited" = 0 ]; then
    if [ "$claude_action" = "file" ]; then
      echo "- Remove the \"## Process\" section from CLAUDE.md, and CLAUDE.md itself, since nothing else is left in it."
    else
      echo "- Remove the \"## Process\" section from CLAUDE.md. Its other sections stay."
    fi
  fi
  for f in "${remove[@]}"; do
    [ "$f" = "AGENT-HUB.md" ] || echo "- Remove $f (it matches Agent Hub's copy)."
  done
  for f in "${ask[@]}"; do
    if [ "$f" = "CLAUDE.md" ]; then
      echo "- ASK: the \"## Process\" section in CLAUDE.md was changed by hand. It stays unless you say to remove it (--also CLAUDE.md). Your edits (- Agent Hub's text, + yours):"
      diff <(their_version "$version" | strip_trailing_blanks) <(process_section "$repo/CLAUDE.md") | sed -n 's/^< /    -/p; s/^> /    +/p' || true
    else
      echo "- ASK: $f stays: ${why[$f]}. Say if you want it removed (--also $f)."
    fi
  done
  echo "Version tags and old commits stay. Nothing has changed yet."
}

apply() {
  local repo="$1"; shift
  local also=() f a ok rest
  while [ $# -gt 0 ]; do
    case "$1" in
      --also) [ $# -ge 2 ] || usage; also+=("$2"); shift 2 ;;
      *) usage ;;
    esac
  done
  check_repo "$repo"
  look "$repo"
  for a in "${also[@]+"${also[@]}"}"; do
    ok=0
    for f in "${ask[@]+"${ask[@]}"}"; do [ "$f" = "$a" ] && ok=1; done
    if [ "$ok" = 0 ]; then
      echo "\"$a\" isn't one of the plan's changed-by-hand items, so --also can't take it out. Nothing changed." >&2
      exit 2
    fi
  done
  for a in "${also[@]+"${also[@]}"}"; do
    if [ "$a" = "CLAUDE.md" ]; then section_edited=0; else remove+=("$a"); fi
  done

  for f in "${remove[@]}"; do rm -f -- "${repo:?}/$f"; done
  if [ -n "$claude_action" ] && [ "$section_edited" = 0 ]; then
    if [ "$claude_action" = "file" ]; then
      rm -f -- "$repo/CLAUDE.md"
    else
      rest="$(without_process "$repo/CLAUDE.md")"
      printf '%s\n' "$rest" >"$repo/CLAUDE.md"
    fi
  fi
  echo "Took Agent Hub out of $repo. git status shows what changed; nothing is committed yet."
}

unlist() {
  local hub_dir="$1" name="$2" json pm tmp changed=0
  if ! command -v jq >/dev/null 2>&1; then
    echo "jq isn't installed here, and it's needed to edit .github/agent-hub-repos.json. Nothing changed. Install it (on Windows: winget install jqlang.jq) and run this again." >&2
    exit 1
  fi
  if ! [[ "$name" =~ ^[A-Za-z0-9._-]+/[A-Za-z0-9._-]+$ ]]; then
    echo "\"$name\" isn't an owner/repo name, like jmysterio/kaizen. Nothing changed." >&2
    exit 2
  fi
  json="$hub_dir/.github/agent-hub-repos.json"
  pm="$hub_dir/agents/project-manager.md"
  tmp="$(mktemp)"
  if [ -f "$json" ] && jq -e --arg r "$name" '.repos | index($r)' "$json" >/dev/null; then
    jq --indent 2 --arg r "$name" '.repos -= [$r] | if has("joined") then del(.joined[$r]) else . end' "$json" >"$tmp" && cat "$tmp" >"$json"
    echo "Took $name off the update list (.github/agent-hub-repos.json)."
    changed=1
  fi
  if [ -f "$pm" ] && grep -qF "\`$name\`" "$pm"; then
    awk -v r="\`$name\`" '!(index($0, r) > 0 && $0 ~ /^\|/)' "$pm" >"$tmp" && cat "$tmp" >"$pm"
    echo "Took $name off Dan's project table (agents/project-manager.md), and so off the daily project check."
    changed=1
  fi
  rm -f -- "$tmp"
  if [ "$changed" = 0 ]; then
    echo "$name isn't on the update list or Dan's project table. Nothing changed." >&2
    exit 1
  fi
}

case "${1:-}" in
  plan) [ $# -eq 2 ] || usage; plan "$2" ;;
  apply) [ $# -ge 2 ] || usage; repo="$2"; shift 2; apply "$repo" "$@" ;;
  unlist) [ $# -eq 3 ] || usage; unlist "$2" "$3" ;;
  *) usage ;;
esac
