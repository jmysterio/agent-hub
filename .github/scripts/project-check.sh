#!/usr/bin/env bash
# Daily project check: reads the repos below (read-only) and prints a Markdown brief:
# open pull requests, what was done yesterday, what's planned today, and the stories
# (Review ready, In progress, Ready to build, Planning, a backlog count, and done).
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

# ghq: "gh api" that prints nothing when the call fails. gh writes GitHub's error message
# (JSON) to stdout on a failed call, which used to land in the brief. The exit code is kept.
ghq() { local out; out=$(gh api "$@" 2>/dev/null) || return 1; [ -z "$out" ] || printf '%s\n' "$out"; }
readable() { ghq "repos/$1" --jq .full_name >/dev/null; }
cant_read="Couldn't read this repo. If it's private, the PROJECT_CHECK_TOKEN secret needs read access to it."

echo "## Daily project check, $TODAY"
echo

# 1. Open pull requests, across every repo.
echo "### Open pull requests"
echo
any_pr=0; unread=0
for entry in "${REPOS[@]}"; do
  repo=${entry%%|*}
  if ! prs=$(ghq "repos/$repo/pulls?state=open&per_page=50" \
    --jq '.[] | "- **'"${repo#*/}"'**: [#\(.number) \(.title)](\(.html_url)) (`\(.head.ref)` → `\(.base.ref)`)"'); then
    echo "- **${repo#*/}**: couldn't read its pull requests, so it may have open ones."
    unread=1; continue
  fi
  if [ -n "$prs" ]; then echo "$prs"; any_pr=1; fi
done
if [ "$any_pr" -eq 0 ] && [ "$unread" -eq 0 ]; then echo "No open pull requests."; fi
echo

# 2. Done yesterday: merged pull requests, then commits on the default branch.
echo "### Done yesterday"
echo
for entry in "${REPOS[@]}"; do
  repo=${entry%%|*}; name=${repo#*/}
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
  repo=${entry%%|*}; plan=${entry#*|}; name=${repo#*/}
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

# 4. Stories. Status (agents/project-manager.md, "Story status"). The row in stories.md only says
# Backlog or nothing; everything after Ready to build comes from GitHub, never from a word in the row:
#   Planning       - its file isn't on main yet (open release branch or an open pull request)
#   Backlog        - on main, row says Backlog (counted, never named)
#   Done           - a build pull request from the story's branch merged into a release branch or main
#   Review ready   - a build pull request from the story's branch is open and not a draft
#   In progress    - the story's branch has build work on it and no pull request yet, or only a draft
# The story's branch is the one its "# Branch:" line names (an epic's stories share the epic's
# branch), else feature/<short-name>.
#   Ready to build - on main, none of the above
# A build pull request changes something outside docs/requirements/ (a story-only pull request never counts).
# Rows from before 2026-12-17 that still say In progress, Building, Review ready or Done count as Done.
# Rows come from docs/requirements/stories.md. Files starting with _ are examples.
HUB="jmysterio/agent-hub"
REQ="docs/requirements/"
# Table rows: | Story | Epic | File | Status | Updated |  ->  file, story, status, updated, row order
story_rows() {
  ghq "repos/$1/contents/docs/requirements/stories.md?ref=$2" --jq .content 2>/dev/null | base64 -d 2>/dev/null \
    | awk -F'|' 'NF >= 6 && $2 !~ /^ *Story *$/ && $2 !~ /^ *-+ *$/ && $4 !~ /\/_/ {
        for (i = 2; i <= 6; i++) gsub(/^ +| +$/, "", $i); print $4 "\t" $2 "\t" $5 "\t" $6 "\t" ++n }'
}
# Every branch name, a page at a time (a repo can have more than 100).
all_branches() {
  local page=1 names
  while names=$(ghq "repos/$1/branches?per_page=100&page=$page" --jq '.[].name' 2>/dev/null) && [ -n "$names" ]; do
    echo "$names"; page=$((page + 1))
  done
}
# The branch story file $3 is built on: its "# Branch:" line on ref $2, else feature/<short-name>.
story_branch() {
  local short=${3##*/} named
  named=$(ghq "repos/$1/contents/$3?ref=$2" --jq .content 2>/dev/null | base64 -d 2>/dev/null \
    | grep -m1 '^# Branch:' | grep -oE 'feature/[A-Za-z0-9_.-]+' | head -n 1)
  echo "${named:-feature/${short%.feature}}"
}
newest_release() { all_branches "$1" | grep '^release/' | sort | tail -n 1; }
# Pull requests from feature/ branches into main or a release branch: head, number, merged date (Eastern).
# Every page is read: a busy repo has more than 100 closed pull requests. Each page's first line is its size.
feature_prs() {
  local page=1 out
  while out=$(ghq "repos/$1/pulls?state=$2&per_page=100&page=$page" --jq '(length | tostring), (.[]
    | select((.head.ref | startswith("feature/")) and (.base.ref == "main" or (.base.ref | startswith("release/"))))
    | select(.state == "open" or .merged_at != null)
    | "\(.head.ref)\t\(.number)\t\(.merged_at // "" | .[0:10])\t\(.draft)")' 2>/dev/null) && [ "${out%%$'\n'*}" != 0 ]; do
    sed 1d <<< "$out"
    page=$((page + 1))
  done
}
# True when pull request $2 changes a file outside docs/requirements/.
is_build_pr() {
  local n
  n=$(ghq "repos/$1/pulls/$2/files?per_page=100" --jq "[.[].filename | select(startswith(\"$REQ\") | not)] | length" 2>/dev/null)
  [ "${n:-0}" -gt 0 ]
}
# True when branch $3 changes a file outside docs/requirements/ since $2, or edits the story's own file $4.
has_build_work() {
  local n
  n=$(ghq "repos/$1/compare/${2//\//%2F}...${3//\//%2F}" \
    --jq "[.files[]? | select((.filename | startswith(\"$REQ\") | not) or (.filename == \"$4\" and .status == \"modified\"))] | length" 2>/dev/null)
  [ "${n:-0}" -gt 0 ]
}
week_ago=$(TZ=America/New_York date -d '7 days ago' +%Y-%m-%d)
stories=""   # status, project, story, row order
backlog=""   # project, count
done_week=""
for entry in "${REPOS[@]}"; do
  repo=${entry%%|*}; project=${repo#*/}
  readable "$repo" || continue
  main_ref=main
  ghq "repos/$repo/branches/main" --jq .name >/dev/null 2>&1 || main_ref=$(newest_release "$repo")
  [ -n "$main_ref" ] || continue
  main=$(story_rows "$repo" "$main_ref")
  rel=$(newest_release "$repo"); rel_rows=""
  [ -n "$rel" ] && [ "$rel" != "$main_ref" ] && rel_rows=$(story_rows "$repo" "$rel")
  base=${rel:-$main_ref}
  branches=$(all_branches "$repo")
  open_prs=$(feature_prs "$repo" open)
  merged_prs=$(feature_prs "$repo" closed)
  prs=$(ghq "repos/$repo/pulls?state=open&per_page=50" --jq '.[] | "\(.head.ref)\t\(.head.sha)"' 2>/dev/null)
  pr_rows=""
  while IFS=$'\t' read -r _ sha; do
    [ -n "$sha" ] && pr_rows+=$(story_rows "$repo" "$sha")$'\n'
  done <<< "$prs"
  b=0
  while IFS=$'\t' read -r file story word updated order; do
    [ -n "$file" ] || continue
    branch=$(story_branch "$repo" "$main_ref" "$file")
    status=""; merged_on=""
    while IFS=$'\t' read -r head num day _; do
      if [ "$head" = "$branch" ] && is_build_pr "$repo" "$num"; then status="Done"; merged_on=$day; break; fi
    done <<< "$merged_prs"
    if [ -z "$status" ] && [ "$word" = "Backlog" ]; then b=$((b + 1)); continue; fi
    if [ -z "$status" ]; then
      while IFS=$'\t' read -r head num _ draft; do
        if [ "$head" = "$branch" ] && is_build_pr "$repo" "$num"; then
          # A draft isn't ready for my review yet: it's still In progress (draft-until-ready.feature).
          if [ "$draft" = true ]; then status="In progress"; else status="Review ready"; fi
          break
        fi
      done <<< "$open_prs"
    fi
    if [ -z "$status" ] && grep -qxF "$branch" <<< "$branches" && has_build_work "$repo" "$base" "$branch" "$file"; then
      status="In progress"
    fi
    case "$word" in "In progress"|Building|"Review ready"|Done) [ -z "$status" ] && { status="Done"; merged_on=$updated; } ;; esac
    [ -n "$status" ] || status="Ready to build"
    if [ "$status" = "Done" ]; then
      [ -n "$merged_on" ] && [[ ! "$merged_on" < "$week_ago" ]] && done_week+="- $project, $story ($merged_on)"$'\n'
    else
      stories+="$status"$'\t'"$project"$'\t'"$story"$'\t'"$order"$'\n'
    fi
  done <<< "$main"
  stories+=$(OTHER="$rel_rows"$'\n'"$pr_rows" awk -F'\t' -v p="$project" '
    $1 != "" { on_main[$1] = 1 }
    END {
      n = split(ENVIRON["OTHER"], o, "\n")
      for (i = 1; i <= n; i++) { split(o[i], f, "\t")
        if (f[1] != "" && !on_main[f[1]] && !seen[f[1]]++) print "Planning\t" p "\t" f[2] "\t" i }
    }' <<< "$main")$'\n'
  [ "$b" -gt 0 ] && backlog+="${backlog:+, }$project $b"
done
ideas=$(ghq "repos/$HUB/contents/ideas.md?ref=main" --jq .content 2>/dev/null | base64 -d 2>/dev/null | grep -c '^## ')

echo "### Stories"
echo
echo "From each repo's \`docs/requirements/stories.md\`. Done, Review ready and In progress come from the story's build pull request and branch."
echo
for status in "Review ready" "In progress" "Ready to build" "Planning"; do
  # More than three in one project: give the count and the next one in build order.
  list=$(printf '%s\n' "$stories" | awk -F'\t' -v s="$status" '$1 == s' | sort -t$'\t' -k2,2 -k4,4n \
    | awk -F'\t' '{ n[$2]++; if (n[$2] == 1) first[$2] = $3; names[$2] = names[$2] "- " $2 ", " $3 "\n" }
        END { for (p in n) if (n[p] > 3) printf "- %s: %d stories, next is %s\n", p, n[p], first[p]; else printf "%s", names[p] }')
  if [ -n "$list" ]; then echo "**$status**"; echo; echo "$list"; echo; fi
done
echo "**Backlog:** stories: ${backlog:-none}. Ideas in ideas.md: ${ideas:-0}."
echo
if [ -n "$done_week" ]; then echo "**Done in the last 7 days**"; echo; echo "$done_week"; echo; fi

# 5. GitHub minutes (usage-alerts.feature): this month's minutes, and Agent Hub's own minutes log.
echo "### GitHub minutes"
echo
BILLING_TOKEN="${GH_TOKEN:-}" bash .github/scripts/usage-check.sh report
echo

echo "_Read-only check from GitHub. Work not pushed from the laptop, and plans made only in chat, don't show here._"
