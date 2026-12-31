#!/usr/bin/env bash
# Tests for the story docs/requirements/features/every-test-runs.feature. One function per scenario.
# They take the "Every test in the repo" step out of .github/workflows/ci.yml and run it, as GitHub would,
# on small made-up repos. Scenario 4 breaks the draft rule in a copy of this repo's own files.
# Run from the repo root: bash tests/every-test-runs.sh
set -u
work="$(mktemp -d)"
trap 'rm -rf -- "$work"' EXIT
failed=0; bad=0
no() { echo "    $*"; bad=1; }
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1

python3 - >"$work/step.sh" <<'PY'
import yaml
job = yaml.safe_load(open(".github/workflows/ci.yml"))["jobs"]["checks"]
assert job["name"] == "Scripts, hooks and JSON"
print(next(s["run"] for s in job["steps"] if s.get("name") == "Every test in the repo"))
PY

# new_repo <name>: a made-up repo with one passing test in tests/ and one beside a script.
new_repo() {
  repo="$work/$1"
  mkdir -p "$repo/tests" "$repo/scripts"
  git -C "$work" init -q "$repo"
  echo 'echo "PASS: old"' >"$repo/tests/old.sh"
  echo 'print("PASS beside its script")' >"$repo/scripts/test-beside.py"
}
# ci: runs the step in the made-up repo, the way GitHub does (bash -e). What it printed is in $out.
ci() { git -C "$repo" add -A; out="$(cd "$repo" && env -u GATE_TESTS_OUT bash -e "$work/step.sh" 2>&1)"; }
says() { grep -qE -- "$1" <<<"$out" || no "the output doesn't say \"$1\". It says: $out"; }

a_new_test_is_picked_up_by_itself() {
  new_repo new
  ci || no "CI is red with only passing tests: $out"
  says '^::group::passed: tests/old\.sh'
  echo 'echo "PASS: brand new"' >"$repo/tests/brand-new.sh"
  ci || no "CI is red after adding a passing test: $out"
  says '^::group::passed: tests/brand-new\.sh'
  says '^PASS: brand new'
  says '^::group::passed: scripts/test-beside\.py'
  # Odd names count too.
  echo 'echo "PASS: odd"' >"$repo/tests/two words é.sh"
  ci || no "CI is red after adding a passing test with an odd name: $out"
  says '^::group::passed: tests/two words é\.sh'
}

one_failing_test_turns_ci_red() {
  local how
  # Each way a test can end badly: a FAIL line, a crash, a syntax error, and a fail beside a part that couldn't run.
  for how in 'echo "FAIL: the thing is broken"; exit 1' 'echo "FAIL: the thing is broken"; kill -9 $$' 'echo "the thing is broken"; if' \
    'echo "NOT VERIFIED: a part"; echo "FAIL: the thing is broken"; exit 1' 'echo "NOT VERIFIED: a part"; set -u; : "$the_thing_is_broken"; exit 3' \
    'echo "NOT VERIFIED: a part"; echo "the thing is broken"; exit 1' 'echo "FAIL: the thing is broken"; exit 3' 'echo "FAIL: the thing is broken"' \
    'echo "the thing is broken"; exit 3'; do
    new_repo "failing-$RANDOM"
    echo "$how" >"$repo/tests/bad.sh"
    if ci; then no "CI is green with a test that does: $how"; fi
    says '^FAILED: tests/bad\.sh'
    [[ "$how" == *"; if" ]] || says 'the.thing.is.broken'
    says '^::error::.*tests/bad\.sh'
    says '^::group::passed: tests/old\.sh'
  done
}

a_test_that_cant_run_there_says_so() {
  new_repo cannot-run
  printf '%s\n' 'echo "PASS: one part"' 'echo "    give a pull request number"' 'echo "NOT VERIFIED: the other part"' 'exit 3' >"$repo/tests/needs-a-pr.sh"
  ci || no "CI is red for a test that only can't run: $out"
  says '^NOT VERIFIED: tests/needs-a-pr\.sh'
  says 'give a pull request number'
  says '^2 passed, 0 failed, 1 not verified'
  if grep -q '^::group::passed: tests/needs-a-pr' <<<"$out"; then no "it's counted as passed"; fi
  # One that says so and forgets the exit code isn't counted as passed either.
  sed -i '$d' "$repo/tests/needs-a-pr.sh"
  ci || no "CI is red for a test that only can't run: $out"
  says '^2 passed, 0 failed, 1 not verified'
}

a_test_that_hangs_is_stopped_and_named() {
  # The real limit is 5 minutes (300 seconds). Here it's 2 seconds, so this doesn't take 5 minutes.
  grep -q 'timeout -k 5 300 ' "$work/step.sh" || { no "the limit for one test isn't 5 minutes"; return; }
  cp "$work/step.sh" "$work/step.whole"
  sed -i 's/timeout -k 5 300 /timeout -k 5 2 /' "$work/step.sh"
  new_repo hanging
  echo 'echo "PASS: one part"; sleep 60' >"$repo/tests/hangs.sh"
  local start=$SECONDS
  if ci; then no "CI is green with a test that hangs"; fi
  (( SECONDS - start < 30 )) || no "it wasn't stopped"
  says '^FAILED: tests/hangs\.sh'
  says '^Stopped: it was still running after 5 minutes\.'
  says '^::error::.*tests/hangs\.sh'
  says '^::group::passed: tests/old\.sh'
  mv "$work/step.whole" "$work/step.sh"
}

tests_of_a_script_run_the_script() {
  local copy="$work/copy"
  mkdir "$copy"
  git ls-files -z | xargs -0 cp --parents -t "$copy"
  (cd "$copy" && bash tests/draft-until-ready.sh >/dev/null 2>&1) || no "it fails before anything is broken"
  # The line about drafts stays, and its answer is now wrong.
  sed -i 's/status, ref = "In progress", draft_build/status, ref = "Review ready", draft_build/' "$copy/.github/scripts/board-sync.py"
  cmp -s .github/scripts/board-sync.py "$copy/.github/scripts/board-sync.py" && no "the draft rule wasn't broken, so this proves nothing"
  if (cd "$copy" && bash tests/draft-until-ready.sh >/dev/null 2>&1); then no "drafts are called Review ready and the test still passes"; fi
}

the_gates_long_tests_run_once() {
  local gate=devops/template/.github/scripts/test-release-gate.sh three="draft-release-prs merge-checks merge-ready-alert" t
  # The gate's own answers: from this CI run when there is one, so they really do run only once.
  cp "${GATE_TESTS_OUT:-/dev/null}" "$work/gate-answers"
  [ -s "$work/gate-answers" ] || bash "$gate" >"$work/gate-answers" 2>&1
  repo="$work/once"
  mkdir "$repo"; git -C "$work" init -q "$repo"
  git ls-files -z | grep -zvE '(^tests/|/test-)' | xargs -0 cp --parents -t "$repo"
  mkdir "$repo/tests"
  for t in $three; do cp "tests/$t.sh" "$repo/tests/"; done
  cp --parents .github/scripts/test-rulebook-check.sh "$repo" # merge-checks.sh runs this one too
  # Stands in for the gate's tests: counts each run, then gives the real answers.
  printf 'echo ran >>"%s"\ncat "%s"\n' "$work/runs" "$work/gate-answers" >"$repo/$gate"
  : >"$work/runs"
  ci || no "CI is red: $out"
  [ "$(wc -l <"$work/runs")" = 1 ] || no "the gate's tests ran $(wc -l <"$work/runs") times"
  says "^::group::passed: $gate"
  for t in $three; do says "^::group::passed: tests/$t\.sh"; done
  # That one result is really what the three read: with a wrong answer in it, all three fail.
  sed -i 's/^ok   /FAIL /' "$work/gate-answers"
  if ci; then no "the gate's tests fail and CI is green"; fi
  for t in $three; do says "^FAILED: tests/$t\.sh"; done
}

for scenario in a_new_test_is_picked_up_by_itself one_failing_test_turns_ci_red a_test_that_cant_run_there_says_so \
  a_test_that_hangs_is_stopped_and_named \
  tests_of_a_script_run_the_script the_gates_long_tests_run_once; do
  bad=0; "$scenario"
  if [ "$bad" = 0 ]; then echo "PASS: $scenario"; else echo "FAIL: $scenario"; failed=1; fi
done
exit "$failed"
