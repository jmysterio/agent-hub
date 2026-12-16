#!/usr/bin/env bash
# Tests for the story docs/requirements/features/process-guardrails.feature (limits on order, overlap, rollbacks, models and waiting).
# Each function is one scenario. Rules that live in markdown are checked in the rulebook that owns them;
# the model check is real code, so it runs for real, on the repo and on throwaway copies.
# Run from the repo root: bash tests/process-guardrails.sh
# Prints PASS or FAIL per scenario, and MANUAL for what only a real run of the agents can prove.
set -u

cd "$(dirname "${BASH_SOURCE[0]}")/.." || exit 2

dan="agents/project-manager.md"
okufre="agents/solution-architect.md"
justin="agents/release-manager.md"
jesse="agents/developer.md"
agile="AGILE-PROCESS.md"
models=".github/models.json"
check=".github/scripts/model-check.py"
failed=0
problems=()
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

# Print one section of a markdown file: from the "## <title>" heading (matched at the start) to the next "## " heading.
section() {
  awk -v want="$2" '
    /^## / { inside = (index($0, want) == 1); next }
    inside { print }
  ' "$1"
}

# need <file> <extended regex> <what it should say>: notes a problem when the file doesn't say it.
need() {
  if [ ! -f "$1" ]; then
    problems+=("$1 is missing, so it can't say: $3")
  elif ! grep -Eq -- "$2" "$1"; then
    problems+=("$1 doesn't say: $3")
  fi
}

# need_in <file> <section heading> <extended regex> <what it should say>: the rule is in that section.
need_in() {
  if ! section "$1" "$2" | grep -Eq -- "$3"; then
    problems+=("$1, section \"$2\", doesn't say: $4")
  fi
}

# never <file> <extended regex> <what it must not say>
never() {
  if [ -f "$1" ] && grep -Eq -- "$2" "$1"; then
    problems+=("$1 still says: $3")
  fi
}

report() { # report <scenario name>
  if [ "${#problems[@]}" -eq 0 ]; then
    echo "PASS $1"
  else
    echo "FAIL $1"
    printf '       - %s\n' "${problems[@]}"
    failed=1
  fi
  problems=()
}

priorities_md_sets_the_order_and_dan_reports_it() {
  # Dan lists Ready to build stories in priorities.md order, one line each from # From: and # Why:.
  need_in "$dan" "## What the post contains" 'Build order:\*\*.*`priorities\.md`' 'a build order item in the post'
  need_in "$dan" "## What the post contains" 'projects in its order, then the stories it names in its order, then each project.s `stories\.md` rows top to bottom' 'the three-step order (projects, named stories, stories.md rows)'
  need_in "$dan" "## What the post contains" 'one line per story on where it came from and why it.s needed.*`# From:` and `# Why:`' 'one line per story from its # From: and # Why: lines'
  need_in "$dan" "## What the post contains" 'Jesse builds in this order without waiting for my reply' 'Jesse builds in that order without a reply'
  need_in "$dan" "## What the post contains" 'never changes the order.*"Suggestion:"' 'Dan never changes the order; a change is labeled "Suggestion:"'
  need_in "$dan" "## Rules" 'never reorders it; any change it would make is labeled as a suggestion' 'the rule that Dan never reorders'
  # Okufre writes the two lines into every story.
  need_in "$okufre" "## The story format" '^# From: <' 'a "# From:" line in the story format'
  need_in "$okufre" "## The story format" '^# Why: <' 'a "# Why:" line in the story format'
  need_in "$okufre" "## Rules" 'Every story gets `# From:` and `# Why:` lines' 'a rule that every story gets # From: and # Why:'
  # Jesse follows the order without waiting.
  need_in "$jesse" "## What starts him" 'projects in its order, then the stories it names, then each project.s `stories\.md` rows top to bottom' 'Jesse builds in priorities.md order'
  need_in "$jesse" "## What starts him" '[Ww]ithout waiting for my reply' 'Jesse does not wait for a reply'
  never "$agile" '`# From:` and `# Why:` _\(planned\)_' '# From: and # Why: are planned'
  report "priorities.md sets the order and Dan reports it"
  echo "MANUAL priorities.md sets the order and Dan reports it: read the next morning brief -> stories in priorities.md order, a source and a reason per story, work starting in that order with no reply."
}

my_word_overrides_priorities_md() {
  need_in "$dan" "## What the post contains" 'Override:.*every post until `priorities\.md` matches' 'the override line in every post until priorities.md matches'
  need_in "$dan" "## Rules" 'My own word overrides the file until I update it, and every post notes that override' 'my word overrides, noted in every post'
  need_in "$jesse" "## What starts him" 'my word overrides it until `priorities\.md` is updated' 'Jesse follows my word over the file'
  report "My word overrides priorities.md"
  echo "MANUAL My word overrides priorities.md: tell Claude to move a story up -> it's built next and the next brief notes the override."
}

three_stories_may_share_a_file() {
  need_in "$okufre" "## The story format" '^# Files: <' 'a "# Files:" line in the story format'
  need_in "$okufre" "## Rules" 'Up to three open stories may name the same file in their `# Files:` lines' 'up to three open stories may share a file'
  need_in "$okufre" "## Worked example" '^# Files: ' 'the worked example shows a # Files: line'
  never "$agile" '`# Files:` _\(planned\)_' '# Files: is planned'
  report "Three stories may share a file"
  echo "MANUAL Three stories may share a file: draft test stories naming one file three times -> no change."
}

a_fourth_story_on_the_same_file_gets_a_merge_order() {
  need_in "$okufre" "## The story format" '^# Merge after: <' 'a "# Merge after:" line in the story format'
  need_in "$okufre" "## Rules" 'fourth.*every one of them gets a `# Merge after:` line, so they merge one after another in a set order' 'the fourth story on a file gives all four a # Merge after: line'
  need_in "$agile" "## 10. Limits" '`# Merge after:`' 'section 10 names the # Merge after: line'
  report "A fourth story on the same file gets a merge order"
  echo "MANUAL A fourth story on the same file gets a merge order: draft a fourth test story on the same file -> \"# Merge after:\" lines on all four."
}

justin_suggests_a_rollback() {
  need_in "$justin" "## Jobs" '^8\. \*\*Suggest a rollback\.\*\*' 'job 8, Suggest a rollback'
  need_in "$justin" "## Jobs" 'revert pull request into `main`' 'a revert pull request into main'
  local part
  for part in 'What happened' 'What broke' 'Why roll back' 'What the rollback will do'; do
    need_in "$justin" "## Jobs" "\*\*$part\*\*" "the rollback description part \"$part\""
  done
  need_in "$justin" "## Jobs" 'I merge it.*never merges it' 'I merge the rollback; Justin never does'
  need "$agile" '\*\*Rollback\*\*: Justin can suggest one as a revert pull request into `main` that I merge' 'section 8 rollback, not planned'
  never "$agile" '\*\*Rollback\*\* _\(planned\)_' 'Rollback is planned'
  report "Justin suggests a rollback"
  echo "MANUAL Justin suggests a rollback: on a test repo, ask Justin for a rollback -> a revert PR into main with the four-part summary, not merged."
}

# The model table must say what the scenario says, or a passing check would prove nothing.
table_says() { # table_says <agent file> <model> <also, as a JSON list>
  if ! jq -e --arg f "$1" --arg m "$2" --argjson a "$3" \
      '.agents[$f].model == $m and (.agents[$f].also | sort) == ($a | sort)' "$models" >/dev/null 2>&1; then
    problems+=("$models doesn't set $1 to $2 (also $3)")
  fi
}

each_agent_uses_its_set_model() {
  table_says agents/solution-architect.md opus '[]'
  table_says agents/developer.md sonnet '["opus"]'
  table_says agents/qa.md sonnet '[]'
  table_says agents/design.md sonnet '[]'
  table_says agents/release-manager.md haiku '["sonnet"]'
  table_says agents/project-manager.md sonnet '["opus"]'
  # Each file's front matter, and the notes that say when another model is allowed.
  local f
  for f in agents/*.md; do
    [ "$(head -n 1 "$f")" = "---" ] || problems+=("$f: doesn't start with front matter (---)")
  done
  need "$jesse" "^model_note: 'Opus only on a story Okufre marked \"# Hard: yes\"'$" "Jesse's model note"
  need "$justin" "^model_note: Sonnet only to write a rollback summary$" "Justin's model note"
  need "$dan" "^model_note: Sonnet or higher$" "Dan's model note"
  # The real check passes on the repo, and its own tests pass.
  local out
  if ! out="$(python3 "$check" 2>&1)"; then problems+=("model-check.py fails on the repo: $out"); fi
  if ! out="$(bash .github/scripts/test-model-check.sh 2>&1)"; then problems+=("test-model-check.sh fails: $(tail -n 1 <<<"$out")"); fi
  # A wrong model on a copy of the repo fails, naming the file and line.
  mkdir -p "$tmp/wrong/.github" && cp -R agents "$tmp/wrong/" && cp "$models" "$tmp/wrong/.github/"
  sed -i 's/^model: opus$/model: sonnet/' "$tmp/wrong/agents/solution-architect.md"
  if out="$(python3 "$check" "$tmp/wrong" 2>&1)" || ! grep -qF 'agents/solution-architect.md:2: model is sonnet, but Okufre uses opus' <<<"$out"; then
    problems+=("a wrong model for Okufre didn't fail with file and line: $out")
  fi
  # CI runs both, in the required "Rulebook check" job.
  local job
  job="$(awk '/^  rulebook:/{on=1} on && /^  [a-z]/ && !/^  rulebook:/{on=0} on' .github/workflows/ci.yml)"
  grep -q 'name: Rulebook check' <<<"$job" || problems+=("ci.yml: the Rulebook check job is gone or renamed")
  grep -q 'run: bash .github/scripts/test-model-check.sh' <<<"$job" || problems+=("ci.yml: the Rulebook check job doesn't run test-model-check.sh")
  grep -q 'run: python3 .github/scripts/model-check.py' <<<"$job" || problems+=("ci.yml: the Rulebook check job doesn't run model-check.py")
  jq -e '.required_checks | index("Rulebook check")' .github/release-gate.json >/dev/null || problems+=("release-gate.json: Rulebook check isn't required")
  need "$agile" 'front matter.*`\.github/scripts/model-check\.py`' 'section 1 says the model is in front matter and checked in CI'
  report "Each agent uses its set model"
  echo "MANUAL Each agent uses its set model: on the pull request, see the \"Rulebook check\" job run the model check steps green."
}

fable_is_never_used() {
  jq -e '.never | index("fable")' "$models" >/dev/null 2>&1 || problems+=("$models doesn't list fable under never")
  local out
  mkdir -p "$tmp/fable/.github" && cp -R agents "$tmp/fable/" && cp "$models" "$tmp/fable/.github/"
  sed -i 's/^model: haiku$/model: Fable/' "$tmp/fable/agents/release-manager.md"
  if out="$(python3 "$check" "$tmp/fable" 2>&1)" || ! grep -qF 'agents/release-manager.md:2: names Fable' <<<"$out"; then
    problems+=("Fable as Justin's model didn't fail: $out")
  fi
  rm -rf "$tmp/fable" && mkdir -p "$tmp/fable/.github" && cp -R agents "$tmp/fable/" && cp "$models" "$tmp/fable/.github/"
  sed -i 's/^model_note: Sonnet or higher$/model_note: Sonnet or fable/' "$tmp/fable/agents/project-manager.md"
  if out="$(python3 "$check" "$tmp/fable" 2>&1)" || ! grep -qF 'agents/project-manager.md:3: names Fable' <<<"$out"; then
    problems+=("fable in Dan's model note didn't fail: $out")
  fi
  # No agent file's front matter names it today.
  local f
  for f in agents/*.md; do
    if awk 'NR==1 && $0=="---"{on=1; next} on && $0=="---"{exit} on' "$f" | grep -qi fable; then
      problems+=("$f: front matter names Fable")
    fi
  done
  need "$agile" 'No agent ever uses the Fable model' 'the process says no agent uses Fable'
  report "Fable is never used"
  echo "MANUAL Fable is never used: sessions started outside an agent file (a chat, a hand-off) can't be checked by CI; check the model each session reports."
}

jesse_builds_until_the_usage_limit_stops_him() {
  need_in "$jesse" "## Rules" 'usage limit stops him partway through a story, the branch is already pushed, the story stays \*\*In progress\*\*, and his last commit says where he stopped' 'a stop leaves the branch pushed, the story In progress, and the last commit saying where'
  need_in "$jesse" "## Rules" 'next run finishes that story before starting another' 'the next run finishes that story first'
  need_in "$jesse" "## Rules" '[Nn]o daily cap' 'no daily cap'
  need "$agile" '^## 10\. Limits$' 'section 10 Limits, not planned'
  report "Jesse builds until the usage limit stops him"
  echo "MANUAL Jesse builds until the usage limit stops him: stop a test build partway through -> branch pushed, story In progress, last commit says where, next run resumes it first."
}

status_has_one_home() {
  # The board isn't live yet, so the rule is written for then, and stories.md keeps its Status column for now.
  need_in "$dan" "## Story status" 'once the board is live' 'Dan: status lives on the board once the board is live'
  need_in "$dan" "## Story status" 'Dropping the Status column from each repo.s `stories\.md` is a manual step' 'dropping the column is a manual step'
  need "$agile" 'One home for status\*\* _\(planned\)_: once the board is live' 'AGILE-PROCESS.md: one home, once the board is live'
  head -n 6 docs/requirements/stories.md | grep -Fq '| Story | Epic | File | Status | Updated |' \
    || problems+=("docs/requirements/stories.md lost its Status column before the board is live")
  report "Status has one home"
  echo "MANUAL Status has one home: once the board and sync are live, change a test story's status -> it changes on the board only; then drop the Status column from each stories.md (a manual follow-up)."
}

waiting_on_me_is_never_a_yes() {
  need_in "$dan" "## What the post contains" '`needs-approval` pull request that has waited on me a day is listed again.*how many days' 'a needs-approval PR waiting a day is listed again with days'
  need_in "$dan" "## What the post contains" 'three days with no word from me.*back to Backlog.*nothing merges' 'after three days its story goes back to Backlog and nothing merges'
  need_in "$dan" "## What the post contains" 'Never treat my silence as a yes' 'silence is never a yes'
  need_in "$justin" "## Rules" 'waited three days.*never merges it' 'Justin never merges a PR that waited three days'
  need "$agile" 'nothing is ever approved for me because I didn.t answer' 'section 10 waiting on me'
  report "Waiting on me is never a yes"
  echo "MANUAL Waiting on me is never a yes: leave a test needs-approval PR one day, then three -> flagged, then back in Backlog and unmerged."
}

small_metrics_in_the_brief() {
  need_in "$dan" "## What the post contains" 'Metrics, last 7 days, one line:\*\* stories finished, retries, failed checks, and the average time from Ready to build to Done' 'the one-line metrics item'
  need_in "$dan" "## What the post contains" '^> Metrics, last 7 days:' 'the example post shows the metrics line'
  report "Small metrics in the brief"
  echo "MANUAL Small metrics in the brief: read a brief after a test week -> the metrics line."
}

metrics_are_reviewed_on_saturdays() {
  need "$dan" '^## Agent review \(every other Saturday\)$' 'an Agent review section'
  need_in "$dan" "## Agent review" 'stories finished, retries, failed checks and the average time from Ready to build to Done.*next to the two weeks before' 'two-week metrics next to the two weeks before'
  need_in "$dan" "## Agent review" 'only as a draft.*my yes' 'agent changes are drafts for my yes'
  report "Metrics are reviewed on Saturdays"
  echo "MANUAL Metrics are reviewed on Saturdays: run a test agent review -> the two-week metrics next to the two weeks before, changes as drafts."
}

lessons_are_pruned() {
  need_in "$dan" "## Agent review" 'Lessons.*more than 10.*duplicate.*stale' 'it looks at rulebooks with more than 10, duplicate or stale lessons'
  need_in "$dan" "## Agent review" 'merging duplicates, dropping stale ones and moving settled ones into the Rules, leaving at most 10' 'merge, drop, move into rules, at most 10'
  local f
  for f in agents/*.md; do
    grep -q '^## Lessons (newest first, at most 10; pruned at the agent review)' "$f" || problems+=("$f: Lessons heading doesn't say at most 10, pruned at the agent review")
  done
  report "Lessons are pruned"
  echo "MANUAL Lessons are pruned: give a test rulebook 12 lessons, run the review -> a pruning suggestion down to 10."
}

priorities_md_sets_the_order_and_dan_reports_it
my_word_overrides_priorities_md
three_stories_may_share_a_file
a_fourth_story_on_the_same_file_gets_a_merge_order
justin_suggests_a_rollback
each_agent_uses_its_set_model
fable_is_never_used
jesse_builds_until_the_usage_limit_stops_him
status_has_one_home
waiting_on_me_is_never_a_yes
small_metrics_in_the_brief
metrics_are_reviewed_on_saturdays
lessons_are_pruned
exit "$failed"
