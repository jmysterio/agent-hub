#!/usr/bin/env bash
# Tests for the story docs/requirements/features/releases-only-into-main.feature.
# They take the step "Only releases and hotfixes go into main" out of both copies of ci.yml and run it
# with a stand-in gh, because the real one would need a pull request for every case.
# Run from the repo root: bash tests/releases-only-into-main.sh
set -u
failed=0
result() { if [ "$2" -eq 0 ]; then echo "PASS: $1"; else echo "FAIL: $1"; failed=1; fi; }
STEP="Only releases and hotfixes go into main"
COPIES=(.github/workflows/ci.yml devops/template/.github/workflows/ci.yml)
work="$(mktemp -d)"
trap 'rm -rf -- "$work"' EXIT

# The stand-in answers with the base in $work/base, the pull request's files in $work/files (JSON,
# read with the step's own jq filter) and main's ci.yml in $work/main-ci. A missing file fails the call.
mkdir "$work/bin"
cat >"$work/bin/gh" <<FAKE
#!/usr/bin/env bash
case "\$*" in
  "api repos/me/app/pulls/7 --jq .base.ref") cat "$work/base" ;;
  "api repos/me/app/pulls/7/files?per_page=100 --jq "*) jq -r "\$4" "$work/files" ;;
  "api repos/me/app/contents/.github/workflows/ci.yml?ref=main -H Accept: application/vnd.github.raw") cat "$work/main-ci" ;;
  *) echo "unexpected call: \$*" >&2; exit 2 ;;
esac
FAKE
chmod +x "$work/bin/gh"

# step <ci.yml> <key>: one value of the step, from its first job.
step() {
  python3 - "$1" "$STEP" "$2" <<'PY'
import sys, yaml
steps = yaml.safe_load(open(sys.argv[1]))["jobs"]["checks"]["steps"]
if sys.argv[3] == "place":
    print([s.get("name") for s in steps].index(sys.argv[2]))
else:
    print(next(s for s in steps if s.get("name") == sys.argv[2])[sys.argv[3]])
PY
}

# try <ci.yml> <branch> <base>: runs the step the way GitHub does. Its output is in $work/out.
try() {
  printf '%s\n' "$3" >"$work/base"
  step "$1" run >"$work/step.sh" || return 9
  PATH="$work/bin:$PATH" GITHUB_REPOSITORY=me/app PR=7 HEAD="$2" bash -e "$work/step.sh" >"$work/out" 2>&1
}

any_other_branch_into_main_is_red() {
  local bad=0 f head code
  for f in "${COPIES[@]}"; do
    for head in claude/some-work feature/x release releases/x my-release/x hotfix main; do
      try "$f" "$head" main; code=$?
      [ "$code" = 1 ] || { echo "    $f: $head into main ended $code, not red"; bad=1; }
      grep -q '^::error::.*Only release and hotfix branches go into main.*[Cc]hange the base to the open release branch' "$work/out" ||
        { echo "    $f: the message for $head doesn't say what to do"; bad=1; }
    done
    # GitHub won't say the base: red too, never a silent green.
    printf 'main\n' >"$work/base"; step "$f" run >"$work/step.sh"; rm "$work/base"
    if PATH="$work/bin:$PATH" GITHUB_REPOSITORY=me/app PR=7 HEAD=feature/x bash -e "$work/step.sh" >/dev/null 2>&1; then
      echo "    $f: green when GitHub couldn't say the base"; bad=1
    fi
    # It's the first step of the job that's already required, and only looks at pull requests.
    [ "$(step "$f" place)" = 0 ] || { echo "    $f: the step isn't first"; bad=1; }
    [ "$(step "$f" if)" = "github.event_name == 'pull_request'" ] || { echo "    $f: the step doesn't run on every pull request"; bad=1; }
    # The step needs this to read the pull request.
    python3 -c 'import sys, yaml; sys.exit(yaml.safe_load(open(sys.argv[1]))["permissions"].get("pull-requests") != "read")' "$f" ||
      { echo "    $f: it can't read pull requests"; bad=1; }
  done
  return "$bad"
}

releases_and_hotfixes_pass() {
  local bad=0 f head
  for f in "${COPIES[@]}"; do
    for head in release/2026-12-24 release/2026-12-24b hotfix/x hotfix/rollback-x; do
      try "$f" "$head" main || { echo "    $f: $head into main is red: $(cat "$work/out")"; bad=1; }
    done
    try "$f" feature/x release/2026-12-24 || { echo "    $f: a feature into the release branch is red"; bad=1; }
  done
  # In a project repo, Agent Hub's own version update (agent-hub/<tag>) goes straight into main.
  try "${COPIES[1]}" agent-hub/v2026.12.24b main || { echo "    the version update pull request is red in project repos"; bad=1; }
  try "${COPIES[0]}" agent-hub/v2026.12.24b main && { echo "    agent-hub/... is let into Agent Hub's own main"; bad=1; }
  return "$bad"
}

fixing_the_base_clears_it() {
  local bad=0 f
  for f in "${COPIES[@]}"; do
    try "$f" claude/some-work main && { echo "    $f: wasn't red to start with"; bad=1; }
    # The same branch, nothing pushed: GitHub now gives the new base.
    try "$f" claude/some-work release/2026-12-24 || { echo "    $f: still red after the base changed"; bad=1; }
  done
  echo "    MANUAL: on a test pull request into main, change the base and re-run the failed check -> green, with no new commit."
  return "$bad"
}

# files <name>...: the pull request changes these.
files() { printf '%s\n' "$@" | jq -R '{filename: .}' | jq -s . >"$work/files"; }

priorities_go_straight_to_main() {
  local bad=0 f="${COPIES[0]}" head
  cp "$f" "$work/main-ci" # main has the rule
  files priorities.md
  try "$f" priorities main || { echo "    priorities.md alone is red: $(cat "$work/out")"; bad=1; }
  files priorities.md agents/developer.md
  try "$f" priorities main && { echo "    another file rode in on priorities"; bad=1; }
  grep -q '^::error::.*priorities.md.*agents/developer.md' "$work/out" ||
    { echo "    the message doesn't name the extra file: $(cat "$work/out")"; bad=1; }
  echo '[{"filename": "priorities.md", "previous_filename": "DEVOPS.md"}]' >"$work/files"
  try "$f" priorities main && { echo "    a file renamed to priorities.md got in"; bad=1; }
  rm "$work/files"
  try "$f" priorities main && { echo "    green when GitHub couldn't list the files"; bad=1; }
  files priorities.md
  for head in priorities-x priorities/x my-priorities; do
    try "$f" "$head" main && { echo "    $head got into main"; bad=1; }
  done
  # The pull request that brings the rule in: main doesn't have it yet, so other files may come along.
  files priorities.md .github/workflows/ci.yml
  echo 'main:release/* | main:hotfix/*)' >"$work/main-ci"
  try "$f" priorities main || { echo "    the pull request that adds the rule is red: $(cat "$work/out")"; bad=1; }
  rm "$work/main-ci"
  try "$f" priorities main && { echo "    green when GitHub couldn't show main's ci.yml"; bad=1; }
  # Project repos have no priorities.md, so their copy doesn't allow the branch.
  try "${COPIES[1]}" priorities main && { echo "    priorities is let into a project repo's main"; bad=1; }
  return "$bad"
}

priorities_go_straight_to_main; result priorities_go_straight_to_main $?
any_other_branch_into_main_is_red; result any_other_branch_into_main_is_red $?
releases_and_hotfixes_pass; result releases_and_hotfixes_pass $?
fixing_the_base_clears_it; result fixing_the_base_clears_it $?
exit "$failed"
