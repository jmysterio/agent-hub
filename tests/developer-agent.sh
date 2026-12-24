#!/usr/bin/env bash
# Tests for the story docs/requirements/features/developer-agent.feature (Jesse, the developer agent).
# Each function is one scenario and checks that the rulebooks really say what the scenario needs.
# Run from the repo root: bash tests/developer-agent.sh
# Prints PASS or FAIL per scenario, and MANUAL for what can only be checked by hand on GitHub.
set -u

cd "$(dirname "${BASH_SOURCE[0]}")/.." || exit 2

dev="agents/developer.md"
start="devops/claude-global/commands/start-feature.md"
agile="AGILE-PROCESS.md"
failed=0
problems=()

# need <file> <extended regex> <what it should say>: notes a problem when the file doesn't say it.
need() {
  if [ ! -f "$1" ]; then
    [[ " ${problems[*]-} " == *" $1 is missing"* ]] || problems+=("$1 is missing")
  elif ! grep -Eq -- "$2" "$1"; then
    problems+=("$1 doesn't say: $3")
  fi
}

# never <file> <extended regex> <what it must not say>
never() {
  if [ -f "$1" ] && grep -Eq -- "$2" "$1"; then
    problems+=("$1 says what it shouldn't: $3")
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

developer_starts_an_approved_story() {
  need "$dev" '^# Developer$' 'the "# Developer" title'
  need "$dev" 'Opus only on a story Okufre marked `# Hard: yes`' 'Opus only on a story marked # Hard: yes'
  need "$dev" '^Sonnet' 'Sonnet as the model'
  need "$dev" '[Nn]ever (uses )?Fable' 'never Fable'
  # What starts him: the morning check's hand-off and section 5 item 1.
  need "$dev" 'Handing stories to Jesse' 'the hand-off in agents/project-manager.md'
  need "$dev" 'section 5, item 1' 'AGILE-PROCESS.md section 5 item 1'
  # He links to /start-feature's steps and DEVOPS.md instead of copying them.
  need "$dev" '\]\(\.\./devops/claude-global/commands/start-feature\.md\)' 'a link to start-feature.md'
  need "$dev" 'steps 0b, 5 and 6' 'which /start-feature steps he owns'
  need "$dev" '\]\(\.\./DEVOPS\.md\)' 'a link to DEVOPS.md'
  never "$dev" 'watch it fail for the right reason' 'a copy of /start-feature step 5 (link it instead)'
  # Starting writes no status: his first push to the branch is what shows In progress (from GitHub).
  need "$dev" 'That push is what makes the story \*\*In progress\*\*' 'his first push makes the story In progress'
  need "$dev" 'never writes a status into `docs/requirements/stories\.md`' 'he never writes a status row'
  never "$start" 'its row to \*\*In progress\*\*' '/start-feature step 0b writing In progress in the row'
  need "$start" 'Never write a status into the row' '/start-feature step 0b leaves the row alone'
  # The branch: feature/<story's file name> off the open release branch.
  need "$dev" '`feature/<story.s \.feature file name>` off the open release branch' 'the feature branch off the open release branch'
  # The process and the command name him.
  need "$agile" '^\| \*\*Jesse\*\* \| Developer \|' 'Jesse in the team table'
  never "$agile" '^\| \*\*Jesse\*\* _\(planned\)_' 'Jesse still planned in the team table'
  need "$agile" '\[`agents/developer\.md`\]\(agents/developer\.md\)' 'a link to his rulebook'
  need "$start" 'Jesse \(developer\) runs these steps.*`agents/developer\.md`' 'that Jesse runs /start-feature, rulebook agents/developer.md'
  report "Developer starts an approved story"
  echo "MANUAL Developer starts an approved story: on a test repo, start a merged story and see it show In progress once a feature/<name> branch off the release branch has his first push."
}

developer_opens_the_pull_request_and_qa_checks_it() {
  need "$dev" 'pull request into the release branch with the `\.feature` file linked' 'opens the PR into the release branch with the .feature linked'
  never "$dev" '\*\*Review ready\*\* in the same push that opens the pull request' 'a Review ready row written with the PR'
  need "$dev" 'Hyma \(QA\) checks it in a fresh session and never opens it' 'Hyma checks it fresh and never opens it'
  need "$dev" '[Nn]ever hands Hyma (\(QA\) )?his session, reasoning or notes' 'his session, reasoning and notes never go to Hyma'
  need "$dev" 'Every scenario needs a test Hyma can run' 'every scenario needs a test Hyma can run'
  need "$dev" 'without one is marked "not verified"' 'a scenario without a test is "not verified"'
  need "$dev" 'starts with `\*\*Jesse \(Developer\)\*\*`' 'every comment starts with **Jesse (Developer)** (its name line, story agent-name-line)'
  report "Developer opens the pull request and QA checks it"
  echo "MANUAL Developer opens the pull request and QA checks it: a real build's PR into the release branch, opened by Jesse, then Hyma's check on it in a fresh session (Hyma's rulebook comes with the QA agent story)."
}

jesse_never_updates_saved_screenshots() {
  need "$dev" '[Nn]ever makes or updates a saved \(baseline\) screenshot' 'never makes or updates a saved (baseline) screenshot'
  need "$dev" 'broke by accident, he fixes the screen' 'fixes the screen when it broke by accident'
  need "$dev" 'meant to change the screen, he hands it to Marie \(design\)' 'hands it to Marie when the story means to change it'
  report "Jesse never updates saved screenshots"
  echo "MANUAL Jesse never updates saved screenshots: on a test PR with a red screenshot check, see no saved screenshot change from Jesse."
}

every_agent_file_carries_its_name() {
  local f base want at title next
  # Role file name -> the agent's name. File names stay roles, so a name can change without a rename.
  declare -A names=(
    [solution-architect]=Okufre [developer]=Jesse [qa]=Hyma
    [design]=Marie [release-manager]=Justin [project-manager]=Dan [security]=Vera
  )
  for f in agents/*.md; do
    base="$(basename "$f" .md)"
    want="${names[$base]:-}"
    if [ -z "$want" ]; then
      problems+=("$f: file name isn't one of the known roles")
      continue
    fi
    # The H1 title comes first, after the front matter (the --- block with the model) if there is one.
    at="$(awk 'NR == 1 && $0 == "---" { fm = 1; next } fm && $0 == "---" { fm = 0; next } !fm && /^# / { print NR; exit }' "$f")"
    if [ -z "$at" ]; then
      problems+=("$f: no \"# Title\" line")
      continue
    fi
    title="$(sed -n "${at}p" "$f")"
    next="$(sed -n "$((at + 1))p" "$f")"
    if [ "$next" != "Name: $want" ]; then
      problems+=("$f: the line right after the title should be \"Name: $want\", is \"$next\"")
    fi
    if grep -q "$want" <<<"$title"; then
      problems+=("$f: the title should be the role, not the name $want")
    fi
  done
  for f in solution-architect developer release-manager project-manager; do
    [ -f "agents/$f.md" ] || problems+=("agents/$f.md is missing")
  done
  for want in Okufre Jesse Hyma Marie Vera Justin Dan; do
    [ -e "agents/${want,,}.md" ] && problems+=("agents/${want,,}.md is named after the agent, not the role")
  done
  report "Every agent file carries its name"
  echo "MANUAL Every agent file carries its name: agents/qa.md (Hyma) and agents/design.md (Marie) come with their own stories; check their Name lines then."
}

developer_starts_an_approved_story
developer_opens_the_pull_request_and_qa_checks_it
jesse_never_updates_saved_screenshots
every_agent_file_carries_its_name
exit "$failed"
