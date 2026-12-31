#!/usr/bin/env bash
# Tests for the story docs/requirements/features/lean-checks.feature. One function per scenario.
# The picker and CI's own test step run for real, on a small made-up repo.
# Run from the repo root: bash tests/lean-checks.sh
set -u
root="$(pwd)"
work="$(mktemp -d)"
trap 'rm -rf -- "${work:?}"' EXIT
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
failed=0; bad=0
no() { echo "    $*"; bad=1; }
flow() { # flow <workflow> <python expression on w and on>
  python3 -c 'import sys, yaml
w = yaml.safe_load(open(sys.argv[1])); on = w.get(True, w.get("on"))
print(eval(sys.argv[2]))' "$root/.github/workflows/$1" "$2"
}
is() { local got; got="$(flow "$1" "$2")"; [ "$got" = "$3" ] || no "$1: $2 is $got, not $3"; }

# A made-up repo. Each test says its own name in a file when it runs.
repo="$work/repo"
mkdir -p "$repo"/{tests,scripts,agents,docs/requirements/features,.github/scripts,.github/workflows}
cp .github/scripts/tests-to-run.sh "$repo/.github/scripts/"
git -C "$work" init -q -b main "$repo"
cd "$repo" || exit 1
git config user.name t; git config user.email t@t
new_test() { printf 'echo "%s" >>"$RAN"\n# %s\necho "PASS: x"\n' "$1" "$2" >"$1"; }
new_test scripts/test-pay.sh "sits beside pay.sh"
new_test tests/story-a.sh "nothing else"
new_test tests/reads-qa.sh "reads agents/qa.md"
new_test tests/reads-folder.sh "reads agents/*.md"
new_test tests/uses-shop.sh "runs scripts/shop.sh"
new_test tests/other.sh "reads something else"
echo 'echo "RELATED_TO is ${RELATED_TO-gone}" >"$RAN.env"' >>tests/other.sh
new_test tests/slow.sh "Slow, runs for: scripts/gate.sh"
# In two parts, or CI and the picker would take this file for one that reads the slow test's result.
result="GATE_TESTS""_OUT"
new_test tests/reads-slow.sh "reads $result and agents/qa.md"
echo x >scripts/pay.sh; echo "bash scripts/pay.sh" >scripts/shop.sh; echo x >scripts/gate.sh; echo x >scripts/nobody.py
echo x >agents/qa.md; echo x >docs/requirements/features/story-a.feature; echo x >.github/workflows/ci.yml
git add -A; git commit -qm base; base="$(git rev-parse HEAD)"

flow ci.yml "next(s['run'] for s in w['jobs']['checks']['steps'] if s.get('name') == 'Every test in the repo')" >"$work/step.sh"
# ran <related to, or empty> <file to change>...: CI's step on a commit that changes them. What ran is in $got.
ran() {
  local to="$1" f; shift
  git checkout -q --detach "$base"
  for f in "$@"; do echo "# changed" >>"$f"; done
  git commit -qam change
  export RAN="$work/ran"; : >"$RAN"
  out="$(env -u "$result" RELATED_TO="$to" bash -e "$work/step.sh" 2>&1)" || no "CI is red: $out"
  got="$(sed 's/.*\///; s/\.sh$//' "$RAN" | sort | paste -sd ' ')"
}
wants() { [ "$got" = "$1" ] || no "$2: it ran \"$got\", not \"$1\""; }
all="other reads-folder reads-qa reads-slow slow story-a test-pay uses-shop"

a_feature_runs_only_the_tests_its_changes_touch() {
  ran 'HEAD^1' tests/other.sh; wants "other" "a changed test"
  # A test that runs CI's step on a small repo of its own (tests/every-test-runs.sh) must not get the setting too.
  [ "$(cat "$RAN.env")" = "RELATED_TO is gone" ] || no "the setting reaches the tests: $(cat "$RAN.env")"
  ran 'HEAD^1' docs/requirements/features/story-a.feature; wants "story-a" "a changed story"
  ran 'HEAD^1' agents/qa.md; wants "reads-folder reads-qa" "a changed rulebook"
  ran 'HEAD^1' scripts/pay.sh; wants "test-pay uses-shop" "a changed script, and one that uses it"
  grep -qx '2 of 8 test files read something this changes\. The release runs them all\.' <<<"$out" || no "it doesn't say how many: $out"
  is ci.yml "next(s['env']['RELATED_TO'] for s in w['jobs']['checks']['steps'] if s.get('name') == 'Every test in the repo')" \
    "\${{ startsWith(github.base_ref, 'release/') && 'HEAD^1' || '' }}"
}

when_it_cant_tell_every_test_runs() {
  ran 'HEAD^1' .github/workflows/ci.yml; wants "$all" "a change to CI"
  ran 'HEAD^1' .github/scripts/tests-to-run.sh; wants "$all" "a change to the picker"
  ran 'HEAD^1' scripts/nobody.py; wants "$all" "a script no test reads"
}

the_slowest_test_waits_for_the_release() {
  ran 'HEAD^1' scripts/gate.sh; wants "slow" "a file it's worth running for"
  ran 'HEAD^1' scripts/gate.sh agents/qa.md; wants "reads-folder reads-qa reads-slow slow" "with the test that reads its result"
  ran 'HEAD^1' agents/qa.md; if [[ " $got " == *slow* ]]; then no "it ran for a rulebook: $got"; fi
  ran 'HEAD^1' tests/reads-slow.sh; wants "reads-slow slow" "a changed test that reads its result"
  # Agent Hub's real slow test names files that exist, the gate's script first.
  local f files; files="$(sed -n 's/^# Slow, runs for: //p' "$root/devops/template/.github/scripts/test-release-gate.sh")"
  [[ "$files" == devops/template/.github/scripts/release-gate.sh* ]] || no "the gate's long test doesn't name the gate's script"
  for f in $files; do [ -f "$root/$f" ] || no "it names $f, which is gone"; done
}

a_release_runs_every_test_once() {
  ran '' tests/other.sh; wants "$all" "a pull request into main"
  is ci.yml "sorted(on)" "['pull_request', 'workflow_dispatch']"
  is ci.yml "'main' in on['pull_request']['branches']" True
  is security.yml "on['push']['branches']" "['main']" # the secret scan does stay on main
}

hyma_doesnt_check_a_release_in_github_unless_i_ask() {
  # Every way she starts by herself is behind the switch; starting her by hand isn't.
  is qa-check.yml "' '.join(w['jobs']['decide']['if'].split()).startswith(\"github.event_name == 'workflow_dispatch' || (vars.HYMA_ON_RELEASES == 'true' && (\")" True
  is qa-check.yml "' '.join(w['jobs']['decide']['if'].split()).count('||') - ' '.join(w['jobs']['decide']['if'].split()).split('(vars.HYMA', 1)[1].count('||')" 1
  is qa-status.yml "w['jobs']['waiting']['if'].startswith(\"vars.HYMA_ON_RELEASES == 'true' && \")" True
  local f
  for f in release-gate.yml hotfix-merge-back.yml; do
    is "$f" "[s['env']['HYMA_ON_RELEASES'] for j in w['jobs'].values() for s in j['steps'] if 'HYMA_ON_RELEASES' in s.get('env', {})]" "['\${{ vars.HYMA_ON_RELEASES }}']"
  done
  # The gate, which starts her by name after a merge into a ready release, for real.
  local start="$work/start.sh"
  { sed -n '/^after_merge() {/,/^}/p' "$root/devops/template/.github/scripts/release-gate.sh"
    printf '%s\n' 'update_lessons_board() { :; }' 'update_release_pr() { release="{\"number\": 9, \"draft\": false}"; }' 'pr_field() { echo release/x; }' \
      'start_workflow() { echo "start $1"; }' 'setting() { jq -r --arg k "$1" --arg d "$2" ".[\$k] // \$d" "$CONFIG"; }' "CONFIG='$root/.github/release-gate.json'" after_merge; } >"$start"
  bash -e "$start" >"$work/off" && HYMA_ON_RELEASES=true bash -e "$start" >"$work/on" || no "the gate's step broke"
  grep -q 'start ci.yml' "$work/off" || no "the release's own checks don't start"
  if grep -q qa-check "$work/off"; then no "the gate starts her while she's switched off"; fi
  grep -q 'start qa-check.yml' "$work/on" || no "the gate doesn't start her when she's switched on"
}

hymas_own_test_run_doesnt_repeat_the_slowest_test() {
  local gate=devops/template/.github/scripts/test-release-gate.sh d="$work/hers"
  mkdir -p "$d/tests" "$d/${gate%/*}"
  printf 'echo ran >>"%s/runs"\necho "ok   the gate"\n' "$d" >"$d/$gate"
  # shellcheck disable=SC2016 # the made-up tests expand it
  for t in one two; do printf '%s\n' 'if [ -s "${'"$result"':-}" ]; then grep "ok   the gate" "$'"$result"'"; else bash '"$gate"'; fi' >"$d/tests/$t.sh"; done
  { sed -n '/^run_tests() {/,/^}/p' "$root/.github/scripts/qa-check.sh"; echo "cd '$d'; printf '%s\n' tests/one.sh tests/two.sh $gate | run_tests '$d/results'"; } >"$d/go.sh"
  bash "$d/go.sh" >/dev/null || no "her run broke"
  [ "$(wc -l <"$d/runs")" = 1 ] || no "it ran $(wc -l <"$d/runs") times"
  grep -q '^3 test scripts ran, 0 failed' "$d/results" || no "her results say: $(head -3 "$d/results")"
}

hyma_checks_merged_stories_once_a_week() {
  local rule; rule="$(grep -F '**The weekly check, in Agent Hub**' "$root/agents/qa.md")" || no "agents/qa.md has no weekly check"
  for want in 'once a week' 'every story that reached `main` since her last weekly check' "Hyma's weekly check" '`bug` issue' 'no GitHub minutes'; do
    grep -qF -- "$want" <<<"$rule" || no "the rule doesn't say: $want"
  done
  echo "    MANUAL: start the first weekly check; expect one comment on the issue \"Hyma's weekly check\" with a line per story."
}

the_audit_is_kept() {
  local f="$root/docs/audits/2026-12-31-hyma-vera-ci-audit.md"
  for want in '2,058 minutes' '## How to count again' 'started_at' '1,015'; do grep -qF -- "$want" "$f" || no "the audit doesn't have: $want"; done
}

for scenario in a_feature_runs_only_the_tests_its_changes_touch when_it_cant_tell_every_test_runs the_slowest_test_waits_for_the_release \
  a_release_runs_every_test_once hyma_doesnt_check_a_release_in_github_unless_i_ask hymas_own_test_run_doesnt_repeat_the_slowest_test \
  hyma_checks_merged_stories_once_a_week the_audit_is_kept; do
  bad=0; "$scenario"
  if [ "$bad" = 0 ]; then echo "PASS: $scenario"; else echo "FAIL: $scenario"; failed=1; fi
done
exit "$failed"
