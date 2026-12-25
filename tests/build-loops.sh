#!/usr/bin/env bash
# Tests for the story docs/requirements/features/build-loops.feature (loops, the retry cap and hotfixes).
# Agent Hub has no app, so each test checks that the right rulebook really states the rule.
# A part that only a real GitHub run can prove prints a MANUAL: line.
# Run from the repo root: bash tests/build-loops.sh
set -u

process="AGILE-PROCESS.md"
jesse="agents/developer.md"
hyma="agents/qa.md"
okufre="agents/solution-architect.md"
justin="agents/release-manager.md"
dan="agents/project-manager.md"
dan_changelog="guides/project-manager/changelog.md"
devops="DEVOPS.md"
template="devops/template/DEVOPS.md"
hotfix="devops/claude-global/commands/hotfix.md"
failed=0

# Print one section of a markdown file: from the heading that starts with <title> to the next heading of the same level.
section() {
  awk -v want="$2" '
    BEGIN { level = substr(want, 1, index(want, " ")) }
    index($0, level) == 1 && inside { exit }
    index($0, want) == 1 { inside = 1; next }
    inside { print }
  ' "$1"
}

# Succeed when one line of the input holds every word given (case doesn't matter).
# Each argument is one word or phrase, so a phrase can hold spaces or "|".
line_has() {
  local IFS=$'\x1f'
  awk -v words="$*" '
    BEGIN { n = split(tolower(words), w, "\x1f") }
    { l = tolower($0); ok = 1
      for (i = 1; i <= n; i++) if (index(l, w[i]) == 0) { ok = 0; break }
      if (ok) { found = 1 } }
    END { exit found ? 0 : 1 }
  '
}

# says <file> <section heading> <words...>: one line of that section holds every word.
says() { local file="$1" head="$2"; shift 2; line_has "$@" < <(section "$file" "$head"); }

check() {
  # check "<what>" <command...>: prints why when it fails.
  local what="$1"; shift
  if ! "$@"; then
    echo "    missing: $what"
    return 1
  fi
}

result() {
  if [ "$2" -eq 0 ]; then echo "PASS: $1"; else echo "FAIL: $1"; failed=1; fi
}

loops_not_planned() { grep -qx '## 6. The two loops and the retry cap' "$process"; }

changelog_names_story() {
  says "$1" "## Changelog" "2026-12-16" "build-loops.feature"
}

loop_1_a_failed_check_goes_back_to_jesse() {
  local bad=0
  check "AGILE-PROCESS.md section 6 is no longer marked planned" loops_not_planned || bad=1
  check "section 6: loop 1 sends a failure back to Jesse on the same branch, linking his rulebook" \
    says "$process" "## 6." "Loop 1" "back to Jesse" "same branch" "agents/developer.md" || bad=1
  check "Jesse: a failed check from Hyma or the release gate comes back to him" \
    says "$jesse" "## When a check fails" "Hyma (QA)" "release gate" "comes back to him" || bad=1
  check "Jesse fixes it on the same feature branch and pull request, never a new one" \
    says "$jesse" "## When a check fails" "same feature branch" "never a new branch" || bad=1
  check "Hyma: failures go back to Jesse on the same branch (loop 1)" \
    says "$hyma" "## Rules" "back to Jesse" "same branch" "loop 1" || bad=1
  check "Jesse's Changelog names the story" changelog_names_story "$jesse" || bad=1
  echo "    MANUAL: on a test pull request, let Hyma post 'QA result: fail' -> Jesse pushes a fix to the same branch and pull request."
  return "$bad"
}

retry_cap() {
  local bad=0
  check "section 6: three fixes, a fourth failure stops the work and comes to me with what failed each time" \
    says "$process" "## 6." "Retry cap" "three fixes" "fourth time" "what failed each time" || bad=1
  check "Jesse counts his fixes on the pull request ('Fix 1 of 3')" \
    says "$jesse" "## When a check fails" "counts his fixes" "Fix 1 of 3" || bad=1
  check "a fourth failure stops him: no fourth fix" \
    says "$jesse" "## When a check fails" "fails a fourth time" "stops" "no fourth fix" || bad=1
  check "he reports each failure in order ('Retry cap reached')" \
    says "$jesse" "## When a check fails" "Retry cap reached" "each failure" || bad=1
  check "his Rules point the retry cap at that section" \
    says "$jesse" "## Rules" "Retry cap" "When a check fails" || bad=1
  check "Hyma: after three failed fixes the work comes to me" \
    says "$hyma" "## Rules" "three failed fixes" "comes to me" || bad=1
  echo "    MANUAL: on a test branch, make a check fail four times -> three 'Fix n of 3' comments, then 'Retry cap reached' listing each failure."
  return "$bad"
}

loop_2_i_reject_a_pull_request_on_github() {
  local bad=0
  check "section 6: loop 2, a closed pull request with my comment goes to Okufre, who updates the story" \
    says "$process" "## 6." "Loop 2" "close a pull request with a comment" "Okufre" "updates the story" || bad=1
  check "Okufre: on GitHub I comment my reason and close the pull request" \
    says "$okufre" "## When I reject a pull request" "On GitHub" "comment my reason" "close it" || bad=1
  check "Okufre finds closed pull requests in the morning check" \
    says "$okufre" "## When I reject a pull request" "closed without merging" "morning check" || bad=1
  check "Okufre updates the story from my reason, waiting for my merge like any story" \
    says "$okufre" "## When I reject a pull request" "updates the story" "my reason" "user story" || bad=1
  check "Okufre's Changelog names the story" changelog_names_story "$okufre" || bad=1
  echo "    MANUAL: close a test pull request with a comment -> Okufre's story pull request quotes the reason."
  return "$bad"
}

i_reject_by_voice() {
  local bad=0
  check "section 6: by voice, Claude posts my reason as a comment, word for word" \
    says "$process" "## 6." "by voice" "word for word" || bad=1
  check "Okufre: by voice, Claude posts my reason on the pull request word for word" \
    says "$okufre" "## When I reject a pull request" "By voice" "posts my reason" "word for word" || bad=1
  check "the voice reason then goes to Okufre" \
    says "$okufre" "## When I reject a pull request" "By voice" "hands the reason to Okufre" || bad=1
  echo "    MANUAL: reject a test pull request by voice -> a comment with my exact words, then Okufre's story change."
  return "$bad"
}

rejection_with_no_reason() {
  local bad=0
  check "section 6: with no reason, Claude asks me why first" \
    says "$process" "## 6." "no reason" "asks me why first" || bad=1
  check "Okufre: a rejection without a reason gets one question before the story goes back" \
    says "$okufre" "## When I reject a pull request" "without saying why" "one question" "before the story goes back" || bad=1
  check "the story doesn't change until I answer" \
    says "$okufre" "## When I reject a pull request" "doesn't change until I answer" || bad=1
  echo "    MANUAL: close a test pull request with no comment -> one comment asking why, and no story change."
  return "$bad"
}

story_status_follows_the_work() {
  local bad=0
  check "Dan: Ready to build -> In progress when Jesse pushes -> Review ready when the PR opens -> Done when Justin merges it" \
    says "$dan" "## Story status" "Ready to build" "In progress" "when Jesse pushes his first work" "Review ready" "pull request opens" "Done" "when Justin merges it" || bad=1
  check "Dan: In progress, Review ready and Done come from GitHub, nobody writes them" \
    says "$dan" "## Story status" "come from GitHub" "nobody writes them" || bad=1
  check "Dan: nobody writes Building or In review either" \
    says "$dan" "## Story status" "Nobody writes" "\`Building\`" "\`In review\`" || bad=1
  check "Jesse writes no status row when he starts" \
    says "$jesse" "## How he builds" "Start (step 0b)" "**In progress**" "never writes a status" || bad=1
  check "Jesse's pull request is what shows Review ready" \
    says "$jesse" "## How he builds" "Finish (step 6)" "open the pull request" || bad=1
  check "Justin writes nothing to mark Done" \
    says "$justin" "## Jobs" "Nothing is written to mark a story **Done**" "release branch" || bad=1
  check "Dan's Changelog names the story" changelog_names_story "$dan_changelog" || bad=1
  echo "    MANUAL: walk a test story through first push, pull request and merge -> In progress, Review ready, Done in that order."
  return "$bad"
}

an_urgent_bug_goes_on_the_board() {
  local bad=0
  check "Okufre: an urgent bug's story and its issue carry bug and urgent" \
    says "$okufre" "## Rules" "Urgent bugs" "\`bug\`" "\`urgent\`" "# Labels:" "issue" || bad=1
  check "Okufre: whether he or I write the story" \
    says "$okufre" "## Rules" "Urgent bugs" "or I do" || bad=1
  check "Okufre: it shows on the board like any story" \
    says "$okufre" "## Rules" "Urgent bugs" "on the board" "like any story" || bad=1
  check "section 8: urgent bugs are stories labeled bug and urgent on the board" \
    says "$process" "## 8." "labeled \`bug\` and \`urgent\`" "board" || bad=1
  echo "    MANUAL: label a test story 'bug' and 'urgent' -> it shows on the board."
  return "$bad"
}

the_fast_lane() {
  local bad=0
  check "Jesse picks an urgent story first, whatever priorities.md says" \
    says "$jesse" "## Urgent bugs" "first" "\`urgent\`" "whatever \`priorities.md\` says" || bad=1
  check "nothing else is skipped: PR, Hyma fresh with real runs, gate checks green" \
    says "$jesse" "## Urgent bugs" "opens the pull request" "Hyma (QA)" "fresh session" "real test runs" "release gate" "green" || bad=1
  check "his 'What starts him' order points to the fast lane" \
    says "$jesse" "## What starts him" "\`urgent\` first" "Urgent bugs" || bad=1
  check "section 8: the fast lane links Jesse's rulebook" \
    says "$process" "## 8." "fast lane" "agents/developer.md" || bad=1
  echo "    MANUAL: with an urgent story and other Ready to build stories, run the morning check -> the urgent one is handed to Jesse first."
  return "$bad"
}

urgent_bug_that_isnt_live_yet() {
  local bad=0
  check "Jesse: a bug only on the open release branch is fixed on feature/<name> off it" \
    says "$jesse" "## Urgent bugs" "only on the open release branch" "\`feature/<name>\`" "off the release branch" || bad=1
  check "Justin merges it when every check passes" \
    says "$jesse" "## Urgent bugs" "Justin" "merges it" "every check passes" || bad=1
  check "Justin's rule: merged into the release branch like any feature" \
    says "$justin" "## Rules" "only on the release branch" "like any feature" || bad=1
  echo "    MANUAL: fix a test urgent bug that's only on the release branch -> feature/<name> off it, merged by Justin on green."
  return "$bad"
}

hotfix_for_a_live_bug() {
  local bad=0
  check "Jesse: a live bug goes on hotfix/<name> off main, a PR into main I review and merge" \
    says "$jesse" "## Urgent bugs" "\`hotfix/<name>\` off \`main\`" "pull request into \`main\`" "I review and merge" || bad=1
  check "Jesse: Justin never merges it and nobody pushes to main" \
    says "$jesse" "## Urgent bugs" "Justin never merges it" "nobody pushes to \`main\`" || bad=1
  check "Justin's job: never merges a hotfix pull request" \
    says "$justin" "## Jobs" "hotfix" "never merges the hotfix pull request" || bad=1
  check "Justin's job: after I merge it, merges origin/main into the open release branch with a merge commit" \
    says "$justin" "## Jobs" "after I merge" "\`origin/main\` into the open release branch" "merge commit" || bad=1
  check "Justin's writes list includes the hotfix merge-back" \
    says "$justin" "## Rules" "The only writes" "\`main\` into the open release branch" || bad=1
  check "DEVOPS.md: the release manager never merges a hotfix; main is merged into the release branch after" \
    line_has "hotfix" "never the release manager's" "\`main\` is merged into the open release branch" < "$devops" || bad=1
  check "the app template's DEVOPS.md says the same" \
    line_has "hotfix" "never the release manager's" "merges \`main\` into the open release branch" < "$template" || bad=1
  check "/hotfix step 8 hands the merge-back to the release manager" \
    line_has "After the deploy" "agents/release-manager.md" "merge \`origin/main\` into it" < "$hotfix" || bad=1
  check "Justin's Changelog names the story" changelog_names_story "$justin" || bad=1
  echo "    MANUAL: run /hotfix on a test repo -> hotfix/<name> off main, a PR into main that only I merge, then main merged into the release branch."
  return "$bad"
}

dan_reports_urgent_work_first() {
  local bad=0
  check "the post's first item lists every urgent story, issue or pull request, with its project and where it stands" \
    says "$dan" "## What the post contains" "1. **Urgent** first" "story, issue or pull request" "\`urgent\`" "project" "where it stands" || bad=1
  check "section 11: the morning brief starts with urgent work" \
    says "$process" "## 11." "Morning brief" "\`urgent\` story first" || bad=1
  echo "    MANUAL: run the morning brief with an open urgent story -> it's listed first."
  return "$bad"
}

for scenario in \
  loop_1_a_failed_check_goes_back_to_jesse \
  retry_cap \
  loop_2_i_reject_a_pull_request_on_github \
  i_reject_by_voice \
  rejection_with_no_reason \
  story_status_follows_the_work \
  an_urgent_bug_goes_on_the_board \
  the_fast_lane \
  urgent_bug_that_isnt_live_yet \
  hotfix_for_a_live_bug \
  dan_reports_urgent_work_first
do
  "$scenario"
  result "$scenario" "$?"
done

exit "$failed"
