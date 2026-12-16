#!/usr/bin/env bash
# Opens one update pull request in each repo that uses Agent Hub, when Agent Hub tags a new version.
# Each pull request changes only the version line in that repo's AGENT-HUB.md
# (devops/shim/set-version.sh), into the repo's main branch, for the owner to review and merge.
# Run by .github/workflows/agent-hub-update.yml.
# Env:
#   GH_TOKEN    the AGENT_HUB_UPDATE_TOKEN secret. Empty: nothing changes, and the summary says so.
#   TAG         the new version, like v2026.12.15b. Empty or not a version: the newest version tag here.
#   REPOS_FILE  the list of repos (default .github/agent-hub-repos.json)
#   AGENT_HUB   this repo's name, for links (default jmysterio/agent-hub)
#   GITHUB_STEP_SUMMARY  where the run summary goes (set by GitHub)
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root="$(cd "$here/../.." && pwd)"
set_version="$root/devops/shim/set-version.sh"
repos_file="${REPOS_FILE:-$root/.github/agent-hub-repos.json}"
hub="${AGENT_HUB:-${GITHUB_REPOSITORY:-jmysterio/agent-hub}}"
version_pattern='^v[0-9]{4}\.[0-9]{2}\.[0-9]{2}[b-z]?$'

say() {
  echo "$*"
  if [ -n "${GITHUB_STEP_SUMMARY:-}" ]; then echo "$*" >>"$GITHUB_STEP_SUMMARY"; fi
}

if [ -z "${GH_TOKEN:-}" ]; then
  say "No AGENT_HUB_UPDATE_TOKEN secret is set, so no update pull requests were opened. Nothing changed."
  say "To turn this on, add the secret (devops/README.md, \"Agent Hub versions\")."
  exit 0
fi

tag="${TAG:-}"
if ! [[ "$tag" =~ $version_pattern ]]; then
  tag="$(git -C "$root" tag --list 'v*' | grep -E "$version_pattern" | LC_ALL=C sort | tail -n 1 || true)"
fi
if [ -z "$tag" ]; then
  say "Agent Hub has no version tag yet, so there's nothing to send out."
  exit 1
fi

mapfile -t repos < <(jq -r '.repos[]' "$repos_file")
if [ "${#repos[@]}" -eq 0 ]; then
  say "No repos listed in .github/agent-hub-repos.json yet, so there's nothing to update for $tag."
  exit 0
fi

say "## Agent Hub $tag: update pull requests"
work="$(mktemp -d)"
trap 'rm -rf -- "$work"' EXIT
branch="agent-hub/$tag"
problems=0

# The caller runs this inside "if", where a failed command doesn't stop the script,
# so every GitHub call checks its own result.
update_repo() {
  local repo="$1" base file_sha head_sha open url
  fail() { say "- $repo: **$1** Stopped there for this repo."; return 1; }
  base="$(gh api "repos/$repo" --jq .default_branch)" && [ -n "$base" ] \
    || { fail "couldn't read the repo (does the token have access to it?)."; return 1; }

  open="$(gh pr list --repo "$repo" --head "$branch" --state open --json number --jq length)" \
    || { fail "couldn't list its pull requests."; return 1; }
  if [ "$open" != 0 ]; then
    say "- $repo: already has an update pull request for $tag."
    return 0
  fi

  if ! gh api "repos/$repo/contents/AGENT-HUB.md?ref=$base" >"$work/file.json" 2>/dev/null; then
    say "- $repo: **no AGENT-HUB.md on $base**, so it isn't on Agent Hub yet. Take it off the list or add the shim (/adopt-agent-hub)."
    return 1
  fi
  jq -r .content "$work/file.json" | base64 -d >"$work/AGENT-HUB.md"
  file_sha="$(jq -r .sha "$work/file.json")"
  cp "$work/AGENT-HUB.md" "$work/new.md"
  if ! bash "$set_version" "$work/new.md" "$tag"; then
    say "- $repo: **its AGENT-HUB.md has no single version line**, so nothing was changed."
    return 1
  fi
  if cmp -s "$work/AGENT-HUB.md" "$work/new.md"; then
    say "- $repo: already on $tag."
    return 0
  fi

  # A branch from the tip of main, with one commit that changes AGENT-HUB.md, then the pull request.
  head_sha="$(gh api "repos/$repo/git/ref/heads/$base" --jq .object.sha)" \
    || { fail "couldn't read its $base branch."; return 1; }
  gh api -X POST "repos/$repo/git/refs" -f ref="refs/heads/$branch" -f sha="$head_sha" >/dev/null \
    || { fail "couldn't make the branch $branch (is one left over from an earlier run?)."; return 1; }
  gh api -X PUT "repos/$repo/contents/AGENT-HUB.md" \
    -f message="chore: follow Agent Hub $tag" \
    -f content="$(base64 <"$work/new.md" | tr -d '\n')" \
    -f sha="$file_sha" -f branch="$branch" >/dev/null \
    || { fail "couldn't commit the new AGENT-HUB.md on $branch."; return 1; }
  url="$(gh pr create --repo "$repo" --base "$base" --head "$branch" \
    --title "Agent Hub $tag" \
    --body "Agent Hub released $tag. This changes only the version line in AGENT-HUB.md, so this repo follows Agent Hub at $tag.

What's in it: https://github.com/$hub/tree/$tag

Review it and merge it with a merge commit. It touches no other file, so it shouldn't conflict with this repo's own tweaks.")" \
    || { fail "made $branch but couldn't open the pull request. Open it by hand."; return 1; }
  say "- $repo: opened $url"
}

for repo in "${repos[@]}"; do
  if ! [[ "$repo" =~ ^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$ ]]; then
    say "- \"$repo\": **not a repo name** like owner/repo. Skipped."
    problems=$((problems + 1))
    continue
  fi
  if ! update_repo "$repo"; then
    problems=$((problems + 1))
  fi
done

if [ "$problems" -gt 0 ]; then
  say "$problems repo(s) need a look (above)."
  exit 1
fi
