#!/usr/bin/env bash
# Merge conflict check: looks at every open pull request and, when one has a merge conflict,
# leaves one comment tagging the owner, who asks Claude to solve it. It starts no Claude run.
# Once the conflict is gone it edits its own comment to say so, and a later conflict gets a new one.
# Rules: agents/release-manager.md (job 6). Workflow: .github/workflows/merge-conflict.yml.
#
# Needs: GH_TOKEN (to read and comment), GITHUB_REPOSITORY (owner/repo).
# Optional: OWNER_LOGIN (who to tag; default: the repo owner),
#   POLL_SECONDS (default 10), FIRST_WAIT_SECONDS (default 0).
# Exits 1 when it couldn't read or write a comment, so a conflict nobody was told about shows up red.
set -uo pipefail

REPO="${GITHUB_REPOSITORY:?GITHUB_REPOSITORY is not set}"
OWNER_LOGIN="${OWNER_LOGIN:-${REPO%%/*}}"
POLL_SECONDS="${POLL_SECONDS:-10}"
MARKER="<!-- merge-conflict-check state="

# mergeable_of <number>: true, false or null (GitHub works it out in the background;
# asking starts that work, so ask again a few times before giving up).
mergeable_of() {
  local value tries=0
  value="$(gh api "repos/$REPO/pulls/$1" --jq '.mergeable')" || { echo error; return; }
  while [ "$value" = null ] && (( tries < 6 )); do
    sleep "$POLL_SECONDS"
    tries=$((tries + 1))
    value="$(gh api "repos/$REPO/pulls/$1" --jq '.mergeable')" || { echo error; return; }
  done
  echo "$value"
}

# open_tags <number>: this check's own comments about a conflict that isn't marked solved,
# one line each: the comment's id, then the branch it names. Anyone can comment on a public
# repo, so only comments GitHub Actions wrote count.
open_tags() {
  gh api --paginate "repos/$REPO/issues/$1/comments?per_page=100" --jq '
    .[] | select(.user.login == "github-actions[bot]")
    | .id as $id | .body
    | capture("<!-- merge-conflict-check state=open base=(?<base>[^ ]+) -->")
    | "\($id)\t\(.base)"'
}

# solved <number> <open tags> [base to keep]: edits the comments to say their conflict is gone, except
# the one about the base to keep.
solved() {
  local id tagged bad=0
  while IFS=$'\t' read -r id tagged; do
    if [ -z "$id" ] || [ "$tagged" = "${3:-}" ]; then continue; fi
    gh api -X PATCH "repos/$REPO/issues/comments/$id" -f body="$(printf '%s\n\n%s' \
      "Solved: this pull request had a merge conflict with \`$tagged\`, and it's gone." \
      "${MARKER}solved base=$tagged -->")" >/dev/null || {
      echo "#$1: couldn't mark its conflict as solved." >&2
      bad=1
    }
  done <<<"$2"
  return "$bad"
}

main() {
  local prs number head base draft fork state tags failed=0
  sleep "${FIRST_WAIT_SECONDS:-0}"

  prs="$(gh api "repos/$REPO/pulls?state=open&per_page=100" \
    --jq '.[] | [.number, .head.ref, .base.ref, .draft, (.head.repo.full_name // "")] | @tsv')" || {
    echo "Couldn't list the open pull requests." >&2
    return 1
  }

  while IFS=$'\t' read -r number head base draft fork; do
    [ -n "$number" ] || continue
    # Leave alone: pull requests from other people's copies of the repo, and anything whose branch is main.
    if [ "$fork" != "$REPO" ] || [ "$head" = main ]; then
      echo "#$number: skipped (fork or main)."
      continue
    fi
    # Agent Hub's own update branches: the update script settles those (agent-hub-update.sh).
    if [[ "$head" == agent-hub/v* ]]; then
      echo "#$number: skipped (Agent Hub update)."
      continue
    fi
    tags="$(open_tags "$number")" || {
      echo "#$number: couldn't read its comments, so nothing was posted." >&2
      failed=1
      continue
    }
    # A draft is still being written, so it's never tagged. One that was tagged before is still looked
    # at, or a conflict solved while it's a draft would count as the same one forever.
    if [ "$draft" = true ] && [ -z "$tags" ]; then
      echo "#$number: skipped (draft)."
      continue
    fi

    state="$(mergeable_of "$number")"
    if [ "$state" != true ] && [ "$state" != false ]; then
      echo "#$number: GitHub hasn't worked out whether it has a conflict yet. The next run will look again."
      continue
    fi

    if [ "$state" = true ]; then
      solved "$number" "$tags" || failed=1
      echo "#$number: no conflict."
      continue
    fi

    # It was moved to another branch: the tag about the old one is done with.
    solved "$number" "$tags" "$base" || failed=1
    if [ "$draft" = true ]; then
      echo "#$number: conflict with $base, but it's a draft."
      continue
    fi
    # The same conflict is still there: one tag is enough, whatever was pushed since.
    if grep -qxF -- "$base" < <(cut -f2 <<<"$tags"); then
      echo "#$number: conflict with $base, already tagged."
      continue
    fi
    if gh api -X POST "repos/$REPO/issues/$number/comments" -f body="$(printf '%s\n\n%s\n\n%s' \
      "@$OWNER_LOGIN This pull request has a merge conflict with \`$base\`." \
      "Nothing fixes it by itself. When you want it gone, ask Claude to solve it: \"Solve the merge conflict on pull request $number\"." \
      "${MARKER}open base=$base -->")" >/dev/null; then
      echo "#$number: conflict with $base, tagged @$OWNER_LOGIN."
    else
      echo "#$number: has a conflict with $base, but the comment couldn't be posted." >&2
      failed=1
    fi
  done <<<"$prs"

  return "$failed"
}

if [ "${BASH_SOURCE[0]}" = "$0" ]; then main; fi
