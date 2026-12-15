#!/usr/bin/env bash
# Merge conflict check: looks at every open pull request and, when one has a merge
# conflict, leaves one comment on it. The comment tags @claude, and the workflow's
# "fix" job then has Claude resolve the conflict on the pull request's own branch.
# After MAX_TRIES fix attempts on a pull request, or when Claude can't be used, the
# comment tags the owner instead.
# Rules: agents/release-manager.md (job 6). Workflow: .github/workflows/merge-conflict.yml.
#
# Needs: GH_TOKEN (to read and comment), GITHUB_REPOSITORY (owner/repo).
# Optional: OWNER_LOGIN (who to tag when Claude can't fix it; default: the repo owner),
#   FIXER_READY ("true" when the CLAUDE_CODE_OAUTH_TOKEN secret is set),
#   MAX_TRIES (default 2), POLL_SECONDS (default 10), FIRST_WAIT_SECONDS (default 0).
# Prints the pull requests for Claude to fix as JSON, for example
#   [{"number":7,"head":"feature/x","base":"release/2026-12-15"}]
# and writes the same to $GITHUB_OUTPUT as fix=<json> when that's set.
#
# "after-fix <number> <base> <run link>" runs after Claude's attempt and says on the
# pull request whether the conflict is gone; if not, it tags the owner.
set -uo pipefail

REPO="${GITHUB_REPOSITORY:?GITHUB_REPOSITORY is not set}"
OWNER_LOGIN="${OWNER_LOGIN:-${REPO%%/*}}"
FIXER_READY="${FIXER_READY:-false}"
MAX_TRIES="${MAX_TRIES:-2}"
POLL_SECONDS="${POLL_SECONDS:-10}"
MARKER="merge-conflict-check"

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

# comment <number> <body>
comment() {
  gh api -X POST "repos/$REPO/issues/$1/comments" -f body="$2" >/dev/null ||
    echo "Couldn't comment on #$1." >&2
}

main() {
  local prs to_fix="[]" number head base sha draft fork comments tries
  sleep "${FIRST_WAIT_SECONDS:-0}"

  prs="$(gh api "repos/$REPO/pulls?state=open&per_page=100" \
    --jq '.[] | [.number, .head.ref, .base.ref, .head.sha, .draft, (.head.repo.full_name // "")] | @tsv')" || {
    echo "Couldn't list the open pull requests." >&2
    return 1
  }

  while IFS=$'\t' read -r number head base sha draft fork; do
    [ -n "$number" ] || continue
    # Leave alone: drafts (still being written), pull requests from other people's
    # copies of the repo, and anything whose branch is main.
    if [ "$draft" = true ] || [ "$fork" != "$REPO" ] || [ "$head" = main ]; then
      echo "#$number: skipped (draft, fork or main)." >&2
      continue
    fi

    case "$(mergeable_of "$number")" in
      false) ;;
      true) echo "#$number: no conflict." >&2; continue ;;
      *) echo "#$number: GitHub hasn't worked out whether it has a conflict yet. The next run will look again." >&2; continue ;;
    esac

    comments="$(gh api "repos/$REPO/issues/$number/comments?per_page=100" --jq '[.[].body]')" || comments="[]"
    # One comment per head commit: a run that finds the same conflict says nothing new.
    if jq -e --arg m "<!-- $MARKER head=$sha" 'any(.[]; contains($m))' <<<"$comments" >/dev/null; then
      echo "#$number: conflict already flagged for this commit." >&2
      continue
    fi
    # Tries = fix attempts since Claude last fixed a conflict here (the fix job marks that).
    tries="$(jq --arg m "<!-- $MARKER" '
      ([to_entries[] | select(.value | contains($m + " result=fixed")) | .key] | max // -1) as $last
      | [to_entries[] | select(.key > $last and (.value | contains($m + " head=")) and (.value | contains("fix=yes")))]
      | length' <<<"$comments")"

    if [ "$FIXER_READY" != true ]; then
      comment "$number" "$(printf '%s\n\n%s\n\n%s' \
        "@$OWNER_LOGIN This pull request has a merge conflict with \`$base\`." \
        "Claude can't fix it on its own yet: the \`CLAUDE_CODE_OAUTH_TOKEN\` secret isn't set in this repo (setup steps are in \`agents/release-manager.md\`, job 6). Until then, ask Claude to fix it or fix it by hand." \
        "<!-- $MARKER head=$sha fix=no -->")"
      echo "#$number: conflict flagged for the owner (no Claude secret)." >&2
    elif (( tries >= MAX_TRIES )); then
      comment "$number" "$(printf '%s\n\n%s\n\n%s' \
        "@$OWNER_LOGIN This pull request has a merge conflict with \`$base\` again, and Claude has already tried to fix conflicts here $tries times." \
        "That's the retry cap, so this one needs you: fix it by hand, or tell Claude how to resolve it." \
        "<!-- $MARKER head=$sha fix=no -->")"
      echo "#$number: conflict flagged for the owner (retry cap reached)." >&2
    else
      comment "$number" "$(printf '%s\n\n%s\n\n%s' \
        "@claude This pull request has a merge conflict with \`$base\`. Please resolve it on \`$head\`: merge \`$base\` into it with a merge commit, keep what both sides meant, and push. No rebase, no squash, no force-push, never push to \`main\`." \
        "Claude's fix runs from the Merge conflict check workflow (attempt $((tries + 1)) of $MAX_TRIES). If it can't resolve it, it says so here and tags @$OWNER_LOGIN." \
        "<!-- $MARKER head=$sha fix=yes -->")"
      to_fix="$(jq -c --argjson n "$number" --arg h "$head" --arg b "$base" \
        '. + [{number: $n, head: $h, base: $b}]' <<<"$to_fix")"
      echo "#$number: conflict flagged for Claude to fix." >&2
    fi
  done <<<"$prs"

  echo "$to_fix"
  if [ -n "${GITHUB_OUTPUT:-}" ]; then echo "fix=$to_fix" >>"$GITHUB_OUTPUT"; fi
}

after_fix() {
  local number="$1" base="$2" run="$3"
  sleep "${FIRST_WAIT_SECONDS:-0}" # lets GitHub see Claude's push first
  case "$(mergeable_of "$number")" in
    true)
      comment "$number" "$(printf '%s\n\n%s' \
        "Claude fixed the merge conflict with \`$base\` ([run]($run)). The checks run again on the new commit." \
        "<!-- $MARKER result=fixed -->")" ;;
    false)
      comment "$number" "$(printf '%s\n\n%s' \
        "@$OWNER_LOGIN Claude couldn't fix the merge conflict with \`$base\` ([run]($run)), so this one needs you: fix it by hand, or tell Claude how to resolve it." \
        "<!-- $MARKER result=failed -->")" ;;
    *)
      comment "$number" "$(printf '%s\n\n%s' \
        "@$OWNER_LOGIN Claude tried to fix the merge conflict with \`$base\` ([run]($run)), but GitHub hasn't said yet whether it's gone. Check the pull request before merging." \
        "<!-- $MARKER result=unknown -->")" ;;
  esac
}

if [ "${BASH_SOURCE[0]}" = "$0" ]; then
  if [ "${1:-}" = after-fix ]; then after_fix "$2" "$3" "$4"; else main "$@"; fi
fi
