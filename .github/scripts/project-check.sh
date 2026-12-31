#!/usr/bin/env bash
# Daily project check: reads the repos below (read-only) and prints a Markdown brief:
# open pull requests, merged branches nobody deleted, what was done yesterday, what's planned today, and the stories
# (Review ready, In progress, Ready to build, Planning, a backlog count, and done).
# Used by .github/workflows/daily-project-check.yml. Needs GH_TOKEN set for the reads.
# Every call here is a GET. Posting the brief happens in the workflow, not here.
set -uo pipefail

# The projects in Dan's "Projects tracked" table (agents/project-manager.md), in priorities.md order.
# Each line: repo, tab, the file where that project's status or plan lives.
HUB="jmysterio/agent-hub"
sync="$(dirname "${BASH_SOURCE[0]}")/board-sync.py"
mapfile -t REPOS < <(python3 "$sync" --projects)
if [ -z "${REPOS[*]:-}" ]; then
  echo "No projects found in the \"Projects tracked\" table in agents/project-manager.md." >&2
  exit 1
fi

# "Yesterday" = from midnight Eastern yesterday until now, so late-night work counts.
SINCE=$(TZ=America/New_York date -d 'yesterday 00:00' -u +%Y-%m-%dT%H:%M:%SZ)
TODAY=$(TZ=America/New_York date '+%A, %B %-d, %Y')

# ghq: "gh api" that prints nothing when the call fails. gh writes GitHub's error message
# (JSON) to stdout on a failed call, which used to land in the brief. The exit code is kept.
ghq() { local out; out=$(gh api "$@" 2>/dev/null) || return 1; [ -z "$out" ] || printf '%s\n' "$out"; }
readable() { ghq "repos/$1" --jq .full_name >/dev/null; }
cant_read="Couldn't read this repo. If it's private, the PROJECT_CHECK_TOKEN secret needs read access to it."

echo "## Daily project check, $TODAY"
echo
# The workflow says whether the secret is there. Without it an update run changes nothing and stays green.
if [ "${UPDATE_TOKEN_SET:-}" = false ]; then
  echo "Updates to other repos aren't set up: add the \`AGENT_HUB_UPDATE_TOKEN\` secret (devops/README.md, \"Agent Hub versions\")."
  echo
fi

# 1. Open pull requests, across every repo.
echo "### Open pull requests"
echo
any_pr=0; unread=0
for entry in "${REPOS[@]}"; do
  repo=${entry%%$'\t'*}
  if ! prs=$(ghq "repos/$repo/pulls?state=open&per_page=50" \
    --jq '.[] | "- **'"${repo#*/}"'**: [#\(.number) \(.title)](\(.html_url)) (`\(.head.ref)` → `\(.base.ref)`)"'); then
    echo "- **${repo#*/}**: couldn't read its pull requests, so it may have open ones."
    unread=1; continue
  fi
  if [ -n "$prs" ]; then echo "$prs"; any_pr=1; fi
done
if [ "$any_pr" -eq 0 ] && [ "$unread" -eq 0 ]; then echo "No open pull requests."; fi
echo

# Merged branches that are still there (merged-branches-delete.feature). GitHub or the release gate deletes a
# branch when it merges, so one that's left means the setting is off, or a deletion failed.
branches_of() { # branches_of <repo>: one "name<tab>commit<tab>protected" line per branch, every page
  local page=1 got
  while :; do
    got=$(ghq "repos/$1/branches?per_page=100&page=$page" --jq '.[] | [.name, .commit.sha, .protected] | @tsv') || return 1
    [ -z "$got" ] || printf '%s\n' "$got"
    [ "$(grep -c . <<<"$got")" -ge 100 ] || return 0
    page=$((page + 1))
  done
}
merged_since=$(date -d '7 days ago' -u +%Y-%m-%dT%H:%M:%SZ)
merged_of() { # merged_of <repo>: "name<tab>commit<tab>link" of each branch of its own that merged since then
  local page=1 got
  while :; do
    # Every closed pull request touched since then, newest first, so an older one ends it. A deleted branch touches its old
    # pull request too, so one page can miss a merge from yesterday.
    got=$(ghq "repos/$1/pulls?state=closed&sort=updated&direction=desc&per_page=100&page=$page" --jq '.[] | select(.updated_at >= "'"$merged_since"'")
      | [.head.ref, .head.sha, "[#\(.number)](\(.html_url))", ((.merged_at // "") >= "'"$merged_since"'" and .head.repo.full_name == "'"$1"'")] | @tsv') || return 1
    awk -F'\t' -v OFS='\t' '$4 == "true" { print $1, $2, $3 }' <<<"$got"
    [ "$(grep -c . <<<"$got")" -ge 100 ] || return 0
    page=$((page + 1))
  done
}
leftovers=""
for entry in "${REPOS[@]}"; do
  repo=${entry%%$'\t'*}; left=""
  if ! merged=$(merged_of "$repo") || ! there=$(branches_of "$repo"); then
    leftovers+="- **${repo#*/}**: couldn't read its branches, so merged ones may still be there."$'\n'; continue
  fi
  while IFS=$'\t' read -r head sha link; do
    # Only if it's still on the commit that merged, and not protected: anything else is kept on purpose.
    if [ -n "$head" ] && [ "$head" != main ] && grep -qxF -- "$head"$'\t'"$sha"$'\t'false <<<"$there"; then
      left+="${left:+, }\`${head//[^A-Za-z0-9._\/#-]/?}\` ($link)" # plain characters only: the brief is Markdown
    fi
  done <<<"$merged"
  [ -z "$left" ] || leftovers+="- **${repo#*/}**: $left. Tick **Automatically delete head branches** in [its settings](https://github.com/$repo/settings) if it's off, then delete these on [its branches page](https://github.com/$repo/branches)."$'\n'
done
if [ -n "$leftovers" ]; then printf '### Merged branches still there\n\n%s\n' "$leftovers"; fi

# 2. Done yesterday: merged pull requests, then commits on the default branch.
echo "### Done yesterday"
echo
for entry in "${REPOS[@]}"; do
  repo=${entry%%$'\t'*}; name=${repo#*/}
  echo "**$name**"
  echo
  if ! readable "$repo"; then echo "$cant_read"; echo; continue; fi

  merged=$(ghq "repos/$repo/pulls?state=closed&sort=updated&direction=desc&per_page=30" \
    --jq '.[] | select(.merged_at != null and .merged_at >= "'"$SINCE"'")
          | "- Merged [#\(.number) \(.title)](\(.html_url))"') \
    || merged="- Couldn't read the merged pull requests."
  # Commits are shown only when nothing was merged, since merged PRs already list that work.
  commits=$(ghq "repos/$repo/commits?since=$SINCE&per_page=15" \
    --jq '.[] | .commit.message | split("\n")[0] | select(startswith("Merge ") | not) | "- \(.)"' 2>/dev/null)

  if [ -n "$merged" ]; then
    echo "$merged"
  elif [ -n "$commits" ]; then
    echo "$commits"
  else
    last=$(ghq "repos/$repo/commits?per_page=1" --jq '.[0].commit.author.date[0:10]' 2>/dev/null)
    echo "Nothing pushed. Last commit: ${last:-unknown}."
  fi
  echo
done

# 3. Planned today: open issues, plus the project's status or plan file.
echo "### Planned today"
echo
echo "Order comes from [priorities.md](https://github.com/jmysterio/agent-hub/blob/main/priorities.md)."
echo
for entry in "${REPOS[@]}"; do
  repo=${entry%%$'\t'*}; plan=${entry#*$'\t'}; name=${repo#*/}
  echo "**$name**: plan in [$plan](https://github.com/$repo/blob/HEAD/$plan)"
  echo
  if ! readable "$repo"; then echo "$cant_read"; echo; continue; fi
  # The issues endpoint also returns PRs; drop them, and drop this check's own issue.
  issues=$(ghq "repos/$repo/issues?state=open&per_page=50" \
    --jq '[.[] | select(.pull_request | not) | select(.title != "Daily project check")]
          | if length == 0 then "No open issues."
            else (.[:10] | map("- [#\(.number) \(.title)](\(.html_url))") | join("\n")) end' 2>/dev/null)
  [ -n "$issues" ] || issues="Couldn't read the open issues."
  echo "$issues"
  echo
done

# 4. Stories. The board sync's script works out every status (agents/project-manager.md, "Story status"),
# so this brief and the board always agree. A repo it couldn't fully read lists no stories, only that line.
week_ago=$(TZ=America/New_York date -d '7 days ago' +%Y-%m-%d)
ideas=$(ghq "repos/$HUB/contents/ideas.md?ref=main" --jq .content 2>/dev/null | base64 -d 2>/dev/null | grep -c '^## ')

echo "### Stories"
echo
echo "From each repo's \`docs/requirements/stories.md\`. Done, Review ready and In progress come from the story's build pull request and branch."
echo
if stories=$(python3 "$sync" --stories); then
  jq -r --arg week_ago "$week_ago" --arg ideas "${ideas:-0}" '
    def name: .repo | split("/")[1];
    def section(title; lines): [lines] | if length > 0 then "**\(title)**", "", .[], "" else empty end;
    . as $repos
    | ([$repos[] | select(.read | not) | "- **\(name)**: couldn\u0027t read its stories, so none are listed."]
       | if length > 0 then .[], "" else empty end),
      # More than three in one project: give the count and the next one in build order.
      (("Review ready", "In progress", "Ready to build", "Planning") as $status
       | section($status; $repos[] | name as $name | [.stories[] | select(.status == $status) | .story]
           | if length > 3 then "- \($name): \(length) stories, next is \(.[0])" else .[] | "- \($name), \(.)" end)),
      ([$repos[] | name as $name | [.stories[] | select(.status == "Backlog")] | length | select(. > 0) | "\($name) \(.)"]
       | "**Backlog:** stories: \(if length > 0 then join(", ") else "none" end). Ideas in ideas.md: \($ideas).", ""),
      section("Done in the last 7 days"; $repos[] | name as $name | .stories[]
        | select(.status == "Done" and .merged_on >= $week_ago) | "- \($name), \(.story) (\(.merged_on))")
  ' <<<"$stories"
else
  echo "Couldn't work out the stories: .github/scripts/board-sync.py stopped. The run's log says why."
  echo
fi

# 5. GitHub minutes (usage-alerts.feature): this month's minutes, and Agent Hub's own minutes log.
echo "### GitHub minutes"
echo
BILLING_TOKEN="${GH_TOKEN:-}" bash .github/scripts/usage-check.sh report
echo

echo "_Read-only check from GitHub. Work not pushed from the laptop, and plans made only in chat, don't show here._"
