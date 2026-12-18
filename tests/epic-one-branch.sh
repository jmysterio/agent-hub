#!/usr/bin/env bash
# Tests for the story docs/requirements/features/epic-one-branch.feature
# (one branch per epic, one commit per story). Each test reads the rule where the agents read it.
# The board scenario lives in .github/scripts/test-board-sync.py ("Epic story reads its epic branch").
# Run from the repo root: bash tests/epic-one-branch.sh
set -u
failed=0
result() { if [ "$2" -eq 0 ]; then echo "PASS: $1"; else echo "FAIL: $1"; failed=1; fi; }
# has <file> <text>: the file says it (fixed string, case-sensitive).
has() { grep -qF -- "$2" "$1" || { echo "    $1 doesn't say: $2"; return 1; }; }

okufre_names_the_epics_branch() {
  local bad=0
  has agents/solution-architect.md "Every story in it gets the same \`# Branch: feature/<epic's short name>\` line" || bad=1
  has agents/solution-architect.md "every story in an epic gets \`feature/<epic's short name>\`" || bad=1
  has AGILE-PROCESS.md "A story on its own (\`# Epic: none\`) gets \`feature/<story-name>\`" || bad=1
  return "$bad"
}

jesse_builds_an_epic_on_one_branch() {
  local bad=0
  has agents/developer.md "**An epic gets one branch,** \`feature/<epic's short name>\`" || bad=1
  has agents/developer.md "one commit per story, each commit's message starting with that story's file name" || bad=1
  has agents/developer.md "opens one pull request for the whole epic" || bad=1
  return "$bad"
}

the_process_says_it_once() {
  local bad=0
  has AGILE-PROCESS.md "An epic gets one branch, \`feature/<epic's short name>\`, for all its stories, and each story is one commit on it" || bad=1
  has AGILE-PROCESS.md "**An epic is built on one branch:**" || bad=1
  if grep -qF "\`feature/<story-name>\`, off the release branch, one per story." AGILE-PROCESS.md; then
    echo "    AGILE-PROCESS.md still says one branch per story for everything"; bad=1
  fi
  return "$bad"
}

dans_status_rule_knows_epics() {
  local bad=0
  has agents/project-manager.md "**The story's branch** is the one its \`# Branch:\` line names" || bad=1
  has agents/project-manager.md "An epic's stories all name the epic's one branch, so they share its status" || bad=1
  has .github/scripts/project-check.sh 'branch=$(story_branch "$repo" "$main_ref" "$file")' || bad=1
  return "$bad"
}

the_epics_stories_name_one_branch() {
  # This epic's own stories follow the rule.
  local bad=0 f
  for f in $(grep -lF "# Epic: Fewer GitHub minutes" docs/requirements/features/*.feature); do
    grep -q '^# Branch: feature/fewer-github-minutes ' "$f" || { echo "    $f doesn't name the epic's branch"; bad=1; }
  done
  return "$bad"
}

okufre_names_the_epics_branch; result "Okufre names the epic's branch on every story" $?
jesse_builds_an_epic_on_one_branch; result "Jesse builds an epic on one branch" $?
the_process_says_it_once; result "The process says it once" $?
dans_status_rule_knows_epics; result "Dan's status rule knows epics" $?
the_epics_stories_name_one_branch; result "This epic's stories all name its branch" $?
exit "$failed"
