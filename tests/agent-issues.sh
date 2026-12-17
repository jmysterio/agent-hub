#!/usr/bin/env bash
# Tests for the story docs/requirements/features/agent-issues.feature
# (agents file labeled GitHub issues, and Okufre turns them into stories).
# Agent Hub has no app, so each test checks that the right rulebook really states the rule.
# Opening real issues, labels and pull requests on GitHub can only be proved by a real run: those parts print MANUAL.
# Run from the repo root: bash tests/agent-issues.sh
set -u

process="AGILE-PROCESS.md"
dan="agents/project-manager.md"
okufre="agents/solution-architect.md"
justin="agents/release-manager.md"
jesse="agents/developer.md"
hyma="agents/qa.md"
marie="agents/design.md"
failed=0

# Print one section of a markdown file: from the heading that starts with "<title>" to the next heading
# of the same or a higher level. Lines inside ``` code blocks are never taken for headings.
section() {
  awk -v want="$2" '
    BEGIN { match(want, /^#+/); wantlvl = RLENGTH }
    /^```/ { fence = !fence }
    !fence && /^#+ / {
      match($0, /^#+/)
      if (inside && RLENGTH <= wantlvl) exit
      if (index($0, want) == 1) { inside = 1; next }
    }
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

has() { local file="$1"; shift; line_has "$@" < "$file"; }

# in_section <file> <heading> <words...>: one line of that section holds every word.
in_section() { local file="$1" head="$2"; shift 2; line_has "$@" < <(section "$file" "$head"); }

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

filing="### Filing an issue"
issue_link="(../AGILE-PROCESS.md#filing-an-issue)"

an_agent_opens_a_labeled_issue() {
  local bad=0
  check "section 9 is no longer marked planned" grep -qx '## 9. Issues' "$process" || bad=1
  check "section 9 has a '$filing' part" grep -qx "$filing" "$process" || bad=1
  check "it names the four agents who file issues" \
    in_section "$process" "$filing" "Hyma (QA)" "Jesse (developer)" "Marie (design)" "Justin (release manager)" || bad=1
  check "label bug: a defect, or a story that never got resolved" \
    in_section "$process" "$filing" '`bug`' "defect" "never got resolved" || bad=1
  check "label process: a gap in how the agents work" \
    in_section "$process" "$filing" '`process`' "gap in how the agents work" || bad=1
  check "label design: a design finding left for later" \
    in_section "$process" "$filing" '`design`' "design finding left for later" || bad=1
  check "the body names the agent that opened it" \
    in_section "$process" "$filing" "body starts with" "name" "**Hyma (QA)**" || bad=1
  check "the body links the story, pull request or check where it was found" \
    in_section "$process" "$filing" "links where it was found" ".feature" "pull request" "check" || bad=1
  check "filed with gh issue create --label in that repo" \
    in_section "$process" "$filing" "in the repo where it was found" "gh issue create" "--label" || bad=1
  check "agents never make labels; a missing label is flagged to the owner" \
    in_section "$process" "$filing" "Label needed:" "never" "label" || bad=1
  local who
  for who in "$jesse" "$hyma" "$marie" "$justin"; do
    check "$who has a rule line pointing to Filing an issue" \
      in_section "$who" "## Rules" "Loose ends become issues" "$issue_link" || bad=1
  done
  check "Justin's list of writes includes filing issues" \
    in_section "$justin" "## Rules" "The only writes" "issues" "Filing an issue" || bad=1
  echo "    MANUAL: in a test repo with the three labels, have an agent record a gap -> one issue with one label, signed with its name, linking where it was found."
  return "$bad"
}

unresolved_story_becomes_a_bug() {
  local bad=0
  check "Justin's close-out: a story past the three-fix cap gets a bug issue linking its .feature file" \
    in_section "$justin" "## Jobs" "Close out the stories" "three-fix cap" '`bug` issue' ".feature" || bad=1
  check "the same for a rejected pull request never reworked" \
    in_section "$justin" "## Jobs" "Close out the stories" "rejected" "never reworked" '`bug` issue' || bad=1
  check "section 9 says the same" \
    in_section "$process" "$filing" "Justin" "closes out a release" "three-fix cap" "never reworked" '`bug`' || bad=1
  echo "    MANUAL: leave a test story stuck past the cap, have Justin close out the release -> a bug issue linking its .feature file."
  return "$bad"
}

dan_keeps_issues_on_the_backlog() {
  local bad=0
  check "the Backlog line counts open issues per project and label" \
    in_section "$dan" "## What the post contains" "**Backlog:**" "open issues per project and label" || bad=1
  check "the Backlog line names the labels it counts" \
    in_section "$dan" "## What the post contains" "**Backlog:**" '`bug`' '`process`' '`design`' || bad=1
  check "the example post shows issue counts" \
    in_section "$dan" "## What the post contains" "> Backlog:" "open issues:" "bug" || bad=1
  echo "    MANUAL: run the morning check with open labeled issues -> the backlog line counts them per project and label."
  return "$bad"
}

new_bugs_and_process_issues_are_in_the_next_morning_brief() {
  local bad=0
  check "new bug and process issues since the last post, with project, what it is and what Okufre did" \
    in_section "$dan" "## What the post contains" "**New issues:**" '`bug` and `process`' "since the last post" "project" "one line on what it is" "what Okufre did" || bad=1
  check "they never wait for the Saturday review" \
    in_section "$dan" "## What the post contains" "**New issues:**" "never wait for the Saturday review" || bad=1
  check "section 9 says the same" \
    has "$process" "Reported daily, not on Saturday" '`bug` and `process`' || bad=1
  echo "    MANUAL: open a test bug and a test process issue, run the next morning check -> both listed with what Okufre did."
  return "$bad"
}

bi_weekly_agent_review_pulls_the_issues() {
  local bad=0
  check "the agent review runs every other Saturday from 2026-12-19" \
    has "$process" "Agent review" "every other Saturday" "2026-12-19" || bad=1
  check "it pulls bug, process and design issues from the last two weeks" \
    has "$process" "Issues it pulls" '`bug`' '`process`' '`design`' "last two weeks" || bad=1
  check "with how to pull them (gh issue list, all states, by label and date)" \
    has "$process" "gh issue list" "--state all" "--label" "created:>=" || bad=1
  check "each listed with its repo, label and the agent that opened it" \
    has "$process" "its repo" "its label" "the agent that opened it" || bad=1
  check "they were already in the daily briefs, and are read to suggest agent changes" \
    has "$process" "already in the daily briefs" "suggest changes" "rulebooks" || bad=1
  echo "    MANUAL: run the agent review -> a two-week list of labeled issues with repo, label and opening agent."
  return "$bad"
}

from_issue="## From an issue to a story"

okufre_turns_an_issue_into_a_story() {
  local bad=0
  check "Okufre's rulebook has '$from_issue'" grep -qx "$from_issue" "$okufre" || bad=1
  check "the story format has a '# From issue: #<n>' line right under '# Status:'" \
    line_has "# From issue: #<n>" "right under" "Status" < <(section "$okufre" "## The story format") || bad=1
  check "'# From issue' sits on the line right after '# Status: draft' in the format" \
    grep -q '^# From issue: #<n> ' < <(section "$okufre" "## The story format" | grep -A1 -m1 '^# Status: draft' | sed -n 2p) || bad=1
  check "the story format has a '# Proposed solution:' line" \
    line_has "# Proposed solution:" < <(section "$okufre" "## The story format") || bad=1
  check "the story starts with '# From issue: #<n>' and a proposed solution" \
    in_section "$okufre" "$from_issue" "# From issue: #<n>" "# Proposed solution:" || bad=1
  check "it waits for my review like any story, and Jesse builds it once it reaches main" \
    in_section "$okufre" "$from_issue" "waits for my review like any story" "Ready to build" '`main`' "Jesse" || bad=1
  check "the issue gets a comment linking the story's pull request" \
    in_section "$okufre" "$from_issue" "comment" "link" "on the issue" || bad=1
  check "an urgent bug gets bug and urgent for the fast lane" \
    in_section "$okufre" "$from_issue" '`bug`' '`urgent`' "fast lane" || bad=1
  check "the steps link to Okufre's issue step instead of copying them" \
    in_section "$okufre" "$from_issue" '`agents/project-manager.md`' "Okufre's issue step" || bad=1
  check "section 4 no longer marks '# From issue' as planned" \
    has "$process" '`# From issue: #<n>`:' "when written from a GitHub issue" || bad=1
  echo "    MANUAL: open a plain issue in a test repo, run the morning check -> a story pull request starting '# From issue: #<n>', linked on the issue."
  return "$bad"
}

an_issue_that_needs_my_decision() {
  local bad=0
  check "a choice only I can make: needs-decision label, one comment with the question and the options" \
    in_section "$okufre" "$from_issue" "choice only I can make" '`needs-decision`' "question" "options" || bad=1
  check "it gets no story and comes to me" \
    in_section "$okufre" "$from_issue" "no story" "comes to me" || bad=1
  check "Okufre's issue step says the same" \
    in_section "$dan" "## Okufre's issue step" "choice only I can make" '`needs-decision`' "question" "options" || bad=1
  echo "    MANUAL: open an issue that needs a choice in a test repo -> needs-decision label and a comment with the question and options, no story."
  return "$bad"
}

okufre_picks_up_new_issues_before_the_morning_brief() {
  local step="## Okufre's issue step"
  local bad=0
  check "it runs first, before the post" grep -qF "$step (runs first)" "$dan" || bad=1
  check "skips issues labeled needs-decision and issues that already have a story" \
    in_section "$dan" "$step" "Skip" '`needs-decision`' "already have a story" || bad=1
  check "only issues my account opened; others are listed and never written up" \
    in_section "$dan" "$step" "Only my issues" "listed in the post" "never written up" || bad=1
  check "story only, no code" in_section "$dan" "$step" "Story only, no code" || bad=1
  check "its own feature/issue-<n> branch and a pull request into the open release branch titled 'Story for #<n>'" \
    in_section "$dan" "$step" '`feature/issue-<n>' "pull request into that release branch" '`Story for #<n>' || bad=1
  check "the pull request is labeled needs-approval and user story and waits for me" \
    in_section "$dan" "$step" '`needs-approval`' '`user story`' "waits for me" || bad=1
  check "the issue gets the pull request's link" \
    in_section "$dan" "$step" "comment the pull request's link on the issue" || bad=1
  check "Dan reads each story and every scenario word for word" \
    in_section "$dan" "## What the post contains" "Okufre's new stories" "every scenario" "word for word" || bad=1
  echo "    MANUAL: open a test issue the evening before -> a story pull request on feature/issue-<n> in the next brief, read in full; none for an issue opened by another account."
  return "$bad"
}

jesse_starts_once_a_story_reaches_main() {
  local hand="## Handing stories to Jesse"
  local bad=0
  check "after the post, Jesse is handed stories that became Ready to build since the last check" \
    in_section "$dan" "$hand" "Once the post is written" "Ready to build since the last check" || bad=1
  check "in priorities.md order" in_section "$dan" "$hand" "Which stories" '`priorities.md` order' || bad=1
  check "each on its own feature branch" in_section "$dan" "$hand" "its own" '`feature/<story-name>`' || bad=1
  check "'build it' in the chat starts him right away" \
    in_section "$dan" "$hand" '"build it"' "right away" || bad=1
  echo "    MANUAL: merge a test story into main, run the next morning check -> Jesse handed it after the brief, on its own feature branch."
  return "$bad"
}

the_issue_closes_when_its_fix_reaches_main() {
  local bad=0
  check "Justin's release pull request says 'Closes #<n>' for each story from an issue" \
    in_section "$justin" "## Jobs" "Open the release pull request" "# From issue: #<n>" '`Closes #<n>`' || bad=1
  check "the story pull request says 'Story for #<n>', never Closes" \
    in_section "$okufre" "$from_issue" '`Story for #<n>`' "never" '`Closes #<n>`' || bad=1
  check "section 9 says the release pull request says Closes #<n>" \
    has "$process" "release pull request" '`Closes #<n>`' "reaches \`main\`" || bad=1
  echo "    MANUAL: merge a test release pull request that says 'Closes #<n>' into main -> the issue closes."
  return "$bad"
}

for scenario in \
  an_agent_opens_a_labeled_issue \
  unresolved_story_becomes_a_bug \
  dan_keeps_issues_on_the_backlog \
  new_bugs_and_process_issues_are_in_the_next_morning_brief \
  bi_weekly_agent_review_pulls_the_issues \
  okufre_turns_an_issue_into_a_story \
  an_issue_that_needs_my_decision \
  okufre_picks_up_new_issues_before_the_morning_brief \
  jesse_starts_once_a_story_reaches_main \
  the_issue_closes_when_its_fix_reaches_main
do
  "$scenario"
  result "$scenario" "$?"
done

exit "$failed"
