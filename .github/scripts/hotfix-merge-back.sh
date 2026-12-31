#!/usr/bin/env bash
# Hotfix merge-back (agents/release-manager.md, job 8): after a hotfix pull request merges into main,
# merges main into the open release branch with a merge commit, so the next release doesn't undo it.
# On a merge conflict, or when GitHub refuses the push, nothing is pushed and the owner is tagged on
# the release pull request (on the hotfix's own if there isn't one yet).
# Never pushes to main. Never a rebase, squash or force-push.
# Workflow: .github/workflows/hotfix-merge-back.yml. Tests: test-hotfix-merge-back.sh.
# Needs: a full checkout, GH_TOKEN, GITHUB_REPOSITORY (owner/repo), HOTFIX_PR (its number).
set -euo pipefail

REPO="${GITHUB_REPOSITORY:?GITHUB_REPOSITORY is not set}"
HOTFIX_PR="${HOTFIX_PR:?HOTFIX_PR is not set}"
OWNER="${REPO%%/*}"

as_actions() {
  git -c credential.helper= -c "credential.helper=!gh auth git-credential" \
    -c user.name="github-actions[bot]" -c user.email="41898282+github-actions[bot]@users.noreply.github.com" "$@"
}

# tell <text>: a comment on the release pull request, or on the hotfix's when there isn't one yet.
tell() {
  gh api -X POST "repos/$REPO/issues/${release_pr:-$HOTFIX_PR}/comments" -f body="**Justin (Release Manager)**"$'\n\n'"$1" >/dev/null
}

# The open release branch: the newest one by name, if it hasn't merged into main yet (as the release gate finds it).
branch="$(gh api "repos/$REPO/git/matching-refs/heads/release/" | jq -r '.[].ref | sub("^refs/heads/"; "")' | LC_ALL=C sort | tail -1)"
if [ -z "$branch" ]; then echo "No release branch. Nothing to merge back."; exit 0; fi
merged="$(gh api "repos/$REPO/pulls?state=closed&base=main&head=$OWNER:$branch&per_page=100" | jq '[.[] | select(.merged_at != null)] | length')"
if [ "$merged" != 0 ]; then echo "$branch already merged into main, so no release branch is open. Nothing to merge back."; exit 0; fi
release="$(gh api "repos/$REPO/pulls?state=open&base=main&head=$OWNER:$branch" | jq -c '.[0] // {}')"
release_pr="$(jq -r '.number // empty' <<<"$release")"

# start <workflow file> <branch> [pull request number]: a push with the built-in token starts no workflow, so start it by name.
start() {
  local -a pr=()
  if [ -n "${3:-}" ]; then pr=(-f "inputs[pr]=$3"); fi
  gh api -X POST "repos/$REPO/actions/workflows/$1/dispatches" -f ref="$2" "${pr[@]}" >/dev/null ||
    echo "Couldn't start $1 on $2. Run it by hand from the Actions tab."
}

# Something else can reach the branch between the merge and the push: start over from its new tip.
for try in 1 2 3; do
  as_actions fetch -q origin main "$branch"
  git checkout -q --detach "origin/$branch"
  if git merge-base --is-ancestor origin/main HEAD; then echo "$branch already has everything on main."; exit 0; fi
  if ! as_actions merge -q --no-ff -m "Merge main into $branch (hotfix #$HOTFIX_PR)" origin/main; then
    files="$(git diff --name-only --diff-filter=U | sed 's/.*/`&`/' | paste -sd ' ')"
    git merge --abort || true
    tell "@$OWNER The hotfix #$HOTFIX_PR isn't in \`$branch\` yet: merging \`main\` into it has a merge conflict in ${files:-a file}. Nothing was pushed. Ask Claude to merge \`main\` into \`$branch\`, keeping what both sides meant, before you merge the release."
    echo "Merge conflict: $files. Nothing pushed."
    exit 0
  fi
  if out="$(as_actions push origin "HEAD:refs/heads/$branch" 2>&1)"; then
    tell "The hotfix #$HOTFIX_PR is in: \`main\` was merged into \`$branch\` with a merge commit."
    echo "Merged main into $branch."
    # A draft release runs its checks when it's marked ready. One that's ready already needs them now.
    # Hyma's check of the release (qa-check.yml, main's copy), when it's switched on, waits for the other two.
    if [ "$(jq -r .draft <<<"$release")" = false ]; then
      start ci.yml "$branch"; start security.yml "$branch"
      if [ "${HYMA_ON_RELEASES:-}" = true ]; then start qa-check.yml main "$release_pr"; fi
    fi
    start merge-conflict.yml main # another open pull request may conflict now
    exit 0
  fi
  echo "Push $try refused: $out"
  sleep "${RETRY_SECONDS:-5}"
done
tell "@$OWNER The hotfix #$HOTFIX_PR isn't in \`$branch\` yet: GitHub refused the push. That happens when the hotfix changes a file in \`.github/workflows/\`, which GitHub's built-in token may not push. Ask Claude to merge \`main\` into \`$branch\` before you merge the release."
