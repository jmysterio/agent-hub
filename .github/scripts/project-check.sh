#!/usr/bin/env bash
# Daily project check: reads the repos below (read-only) and prints a Markdown brief:
# open pull requests, what was done yesterday, what's planned today, and the stories
# (Review ready, Ready to build, Planning, a backlog count, and done).
# Used by .github/workflows/daily-project-check.yml. Needs GH_TOKEN set for the reads.
# Every call here is a GET. Posting the brief happens in the workflow, not here.
set -uo pipefail

# Repo, then the file where that project's status or plan lives (from agents/project-manager.md).
REPOS=(
  "jmysterio/fieldnotes-ai|docs/learning/STATUS.md"
  "jmysterio/kaizen|DEVELOPMENT.md"
  "jmysterio/jmysterio.github.io|README.md"
  "jmysterio/agent-hub|priorities.md"
  "jmysterio/fitness-tracker|README.md"
)

# "Yesterday" = from midnight Eastern yesterday until now, so late-night work counts.
SINCE=$(TZ=America/New_York date -d 'yesterday 00:00' -u +%Y-%m-%dT%H:%M:%SZ)
TODAY=$(TZ=America/New_York date '+%A, %B %-d, %Y')

readable() { gh api "repos/$1" --jq .full_name >/dev/null 2>&1; }
cant_read="Couldn't read this repo. If it's private, the PROJECT_CHECK_TOKEN secret needs read access to it."

echo "## Daily project check, $TODAY"
echo

# 1. Open pull requests, across every repo.
echo "### Open pull requests"
echo
any_pr=0
for entry in "${REPOS[@]}"; do
  repo=${entry%%|*}
  prs=$(gh api "repos/$repo/pulls?state=open&per_page=50" \
    --jq '.[] | "- **'"${repo#*/}"'**: [#\(.number) \(.title)](\(.html_url)) (`\(.head.ref)` → `\(.base.ref)`)"' 2>/dev/null) || continue
  if [ -n "$prs" ]; then echo "$prs"; any_pr=1; fi
done
[ "$any_pr" -eq 0 ] && echo "No open pull requests."
echo

# 2. Done yesterday: merged pull requests, then commits on the default branch.
echo "### Done yesterday"
echo
for entry in "${REPOS[@]}"; do
  repo=${entry%%|*}; name=${repo#*/}
  echo "**$name**"
  echo
  if ! readable "$repo"; then echo "$cant_read"; echo; continue; fi

  merged=$(gh api "repos/$repo/pulls?state=closed&sort=updated&direction=desc&per_page=30" \
    --jq '.[] | select(.merged_at != null and .merged_at >= "'"$SINCE"'")
          | "- Merged [#\(.number) \(.title)](\(.html_url))"' 2>/dev/null)
  # Commits are shown only when nothing was merged, since merged PRs already list that work.
  commits=$(gh api "repos/$repo/commits?since=$SINCE&per_page=15" \
    --jq '.[] | .commit.message | split("\n")[0] | select(startswith("Merge ") | not) | "- \(.)"' 2>/dev/null)

  if [ -n "$merged" ]; then
    echo "$merged"
  elif [ -n "$commits" ]; then
    echo "$commits"
  else
    last=$(gh api "repos/$repo/commits?per_page=1" --jq '.[0].commit.author.date[0:10]' 2>/dev/null)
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
  repo=${entry%%|*}; plan=${entry#*|}; name=${repo#*/}
  echo "**$name**: plan in [$plan](https://github.com/$repo/blob/HEAD/$plan)"
  echo
  if ! readable "$repo"; then echo "$cant_read"; echo; continue; fi
  # The issues endpoint also returns PRs; drop them, and drop this check's own issue.
  issues=$(gh api "repos/$repo/issues?state=open&per_page=50" \
    --jq '[.[] | select(.pull_request | not) | select(.title != "Daily project check")]
          | if length == 0 then "No open issues."
            else (.[:10] | map("- [#\(.number) \(.title)](\(.html_url))") | join("\n")) end' 2>/dev/null)
  [ -n "$issues" ] || issues="Couldn't read the open issues."
  echo "$issues"
  echo
done

# 4. Stories. Status comes from where each story lives (agents/project-manager.md, "Story status"):
#   Planning       - its file isn't on main yet (open release branch or an open pull request)
#   Backlog        - on main, row says Backlog (counted, never named)
#   Ready to build - on main, row doesn't say Backlog, Building or Done
#   Review ready   - built and waiting for review: open PR from feature/<short-name>, or the
#                    release branch row says Building or Done while main's doesn't say Done
#   Done           - row on main says Done
# Rows come from docs/requirements/stories.md. Files starting with _ are examples.
HUB="jmysterio/agent-hub"
# Table rows: | Story | Epic | File | Status | Updated |  ->  file, story, status, updated, row order
story_rows() {
  gh api "repos/$1/contents/docs/requirements/stories.md?ref=$2" --jq .content 2>/dev/null | base64 -d 2>/dev/null \
    | awk -F'|' 'NF >= 6 && $2 !~ /^ *Story *$/ && $2 !~ /^ *-+ *$/ && $4 !~ /\/_/ {
        for (i = 2; i <= 6; i++) gsub(/^ +| +$/, "", $i); print $4 "\t" $2 "\t" $5 "\t" $6 "\t" ++n }'
}
newest_release() {
  gh api "repos/$1/branches?per_page=100" --jq '[.[].name | select(startswith("release/"))] | sort | last // empty' 2>/dev/null
}
week_ago=$(TZ=America/New_York date -d '7 days ago' +%Y-%m-%d)
stories=""   # status, project, story, row order
backlog=""   # project, count
done_week=""
for entry in "${REPOS[@]}"; do
  repo=${entry%%|*}; project=${repo#*/}
  readable "$repo" || continue
  main_ref=main
  gh api "repos/$repo/branches/main" --jq .name >/dev/null 2>&1 || main_ref=$(newest_release "$repo")
  [ -n "$main_ref" ] || continue
  main=$(story_rows "$repo" "$main_ref")
  rel=$(newest_release "$repo"); rel_rows=""
  [ -n "$rel" ] && [ "$rel" != "$main_ref" ] && rel_rows=$(story_rows "$repo" "$rel")
  prs=$(gh api "repos/$repo/pulls?state=open&per_page=50" --jq '.[] | "\(.head.ref)\t\(.head.sha)"' 2>/dev/null)
  pr_rows=""
  while IFS=$'\t' read -r head sha; do
    [ -n "$sha" ] && pr_rows+=$(story_rows "$repo" "$sha")$'\n'
  done <<< "$prs"
  heads=$(printf '%s\n' "$prs" | cut -f1)
  stories+=$(HEADS="$heads" REL="$rel_rows" OTHER="$rel_rows"$'\n'"$pr_rows" awk -F'\t' -v p="$project" '
    BEGIN {
      split(ENVIRON["HEADS"], h, "\n"); for (i in h) open_head[h[i]] = 1
      split(ENVIRON["REL"], r, "\n"); for (i in r) { split(r[i], f, "\t"); rel_status[f[1]] = f[3] }
    }
    $1 == "" { next }
    { on_main[$1] = 1; st = $3; short = $1; sub(/.*\//, "", short); sub(/\.feature$/, "", short)
      if (st == "Backlog" || st == "Done") next
      if (open_head["feature/" short] || ((rel_status[$1] == "Building" || rel_status[$1] == "Done") && st != "Done"))
        print "Review ready\t" p "\t" $2 "\t" $5
      else if (st != "Building") print "Ready to build\t" p "\t" $2 "\t" $5 }
    END {
      n = split(ENVIRON["OTHER"], o, "\n")
      for (i = 1; i <= n; i++) { split(o[i], f, "\t")
        if (f[1] != "" && !on_main[f[1]] && !seen[f[1]]++) print "Planning\t" p "\t" f[2] "\t" i }
    }' <<< "$main")$'\n'
  b=$(printf '%s\n' "$main" | awk -F'\t' '$3 == "Backlog"' | grep -c .)
  [ "$b" -gt 0 ] && backlog+="${backlog:+, }$project $b"
  done_week+=$(printf '%s\n' "$main" | awk -F'\t' -v p="$project" -v w="$week_ago" '$3 == "Done" && $4 >= w { print "- " p ", " $2 " (" $4 ")" }')
done
ideas=$(gh api "repos/$HUB/contents/ideas.md?ref=main" --jq .content 2>/dev/null | base64 -d 2>/dev/null | grep -c '^## ')

echo "### Stories"
echo
echo "From each repo's \`docs/requirements/stories.md\`. Status comes from where the story lives."
echo
for status in "Review ready" "Ready to build" "Planning"; do
  # More than three in one project: give the count and the next one in build order.
  list=$(printf '%s\n' "$stories" | awk -F'\t' -v s="$status" '$1 == s' | sort -t$'\t' -k2,2 -k4,4n \
    | awk -F'\t' '{ n[$2]++; if (n[$2] == 1) first[$2] = $3; names[$2] = names[$2] "- " $2 ", " $3 "\n" }
        END { for (p in n) if (n[p] > 3) printf "- %s: %d stories, next is %s\n", p, n[p], first[p]; else printf "%s", names[p] }')
  if [ -n "$list" ]; then echo "**$status**"; echo; echo "$list"; echo; fi
done
echo "**Backlog:** stories: ${backlog:-none}. Ideas in ideas.md: ${ideas:-0}."
echo
if [ -n "$done_week" ]; then echo "**Done in the last 7 days**"; echo; echo "$done_week"; echo; fi

echo "_Read-only check from GitHub. Work not pushed from the laptop, and plans made only in chat, don't show here._"
