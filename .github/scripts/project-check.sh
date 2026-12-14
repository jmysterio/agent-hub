#!/usr/bin/env bash
# Daily project check: reads the repos below (read-only) and prints a Markdown brief:
# open pull requests, what was done yesterday, what's planned today, and the stories
# (Ready to build, backlog and done).
# Used by .github/workflows/daily-project-check.yml. Needs GH_TOKEN set for the reads.
# Every call here is a GET. Posting the brief happens in the workflow, not here.
set -uo pipefail

# Repo, then the file where that project's status or plan lives (from agents/project-manager.md).
REPOS=(
  "jmysterio/fieldnotes-ai|docs/learning/STATUS.md"
  "jmysterio/kaizen|DEVELOPMENT.md"
  "jmysterio/jmysterio.github.io|README.md"
  "jmysterio/build-ideas|priorities.md"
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
echo "Order comes from [priorities.md](https://github.com/jmysterio/build-ideas/blob/main/priorities.md)."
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

# 4. Stories (agents/solution-architect.md): Ready to build, backlog and done, read from the
# newest open release branch of build-ideas, or main if none. Files starting with _ are examples.
HUB="jmysterio/build-ideas"
ref=$(gh api "repos/$HUB/branches?per_page=100" \
  --jq '[.[].name | select(startswith("release/"))] | sort | last // "main"' 2>/dev/null)
[ -n "$ref" ] || ref=main
rows=""
for list in $(gh api "repos/$HUB/contents/stories?ref=$ref" \
    --jq '.[] | select(.type == "file" and (.name | endswith(".md")) and .name != "README.md" and (.name | startswith("_") | not)) | .name' 2>/dev/null); do
  project=${list%.md}
  # Table rows: | Story | Epic | File | Status | Updated |  (skip the header and the separator).
  rows+=$(gh api "repos/$HUB/contents/stories/$list?ref=$ref" --jq .content 2>/dev/null | base64 -d 2>/dev/null \
    | awk -F'|' -v p="$project" 'NF >= 6 && $2 !~ /^ *Story *$/ && $2 !~ /^ *-+ *$/ && $4 !~ /\/_/ {
        gsub(/^ +| +$/, "", $2); gsub(/^ +| +$/, "", $5); gsub(/^ +| +$/, "", $6); print $6 "\t" p "\t" $2 "\t" $5 }')
  rows+=$'\n'
done
week_ago=$(TZ=America/New_York date -d '7 days ago' +%Y-%m-%d)
ready=$(printf '%s\n' "$rows" | awk -F'\t' '$4 == "Ready to build"' | sort | awk -F'\t' '{ print "- " $2 ", " $3 " (since " $1 ")" }')
drafts=$(printf '%s\n' "$rows" | awk -F'\t' '$4 == "Draft" { n[$2]++ } END { for (p in n) printf "%s%s %d", (c++ ? ", " : ""), p, n[p] }')
done_week=$(printf '%s\n' "$rows" | awk -F'\t' -v w="$week_ago" '$4 == "Done" && $1 >= w' | sort -r | awk -F'\t' '{ print "- " $2 ", " $3 " (" $1 ")" }')
ideas=$(gh api "repos/$HUB/contents/ideas.md?ref=$ref" --jq .content 2>/dev/null | base64 -d 2>/dev/null | grep -c '^## ')

echo "### Stories"
echo
echo "From \`stories/\` on \`$ref\`."
echo
if [ -n "$ready" ]; then echo "**Ready to build**"; echo; echo "$ready"; echo; fi
echo "**Backlog:** draft stories: ${drafts:-none}. Ideas in ideas.md: ${ideas:-0}."
echo
if [ -n "$done_week" ]; then echo "**Done in the last 7 days**"; echo; echo "$done_week"; echo; fi

echo "_Read-only check from GitHub. Work not pushed from the laptop, and plans made only in chat, don't show here._"
