#!/usr/bin/env bash
# Tests for the story docs/requirements/features/checks-only-when-they-count.feature.
# They read the workflow files' triggers, job conditions and concurrency lines (Python's yaml).
# The gate's part (drafts skipped, a skipped check isn't a pass) is in devops/template/.github/scripts/test-release-gate.sh.
# Run from the repo root: bash tests/checks-only-when-they-count.sh
set -u
failed=0
result() { if [ "$2" -eq 0 ]; then echo "PASS: $1"; else echo "FAIL: $1"; failed=1; fi; }
T=devops/template/.github/workflows
CHECKED=(.github/workflows/ci.yml .github/workflows/security.yml "$T/ci.yml" "$T/security.yml")

# wf <file> <python expression on w, the loaded workflow>: prints what the expression gives.
wf() {
  python3 - "$1" "$2" <<'PY'
import sys, yaml
w = yaml.safe_load(open(sys.argv[1]))
on = w.get(True, w.get("on"))
print(eval(sys.argv[2], {"w": w, "on": on}))
PY
}

no_checks_on_a_plain_push() {
  local bad=0 f
  # Agent Hub's own CI has no push at all: the pull request into main ran every test (lean-checks.feature).
  [ "$(wf .github/workflows/ci.yml "'push' in on")" = False ] || { echo "    .github/workflows/ci.yml runs on a push"; bad=1; }
  for f in "${CHECKED[@]:1}"; do
    [ "$(wf "$f" "on.get('push', {}).get('branches')")" = "['main']" ] || { echo "    $f runs on pushes to more than main"; bad=1; }
  done
  return "$bad"
}

drafts_skip_the_checks() {
  local bad=0 f job
  for f in "${CHECKED[@]}" .github/workflows/release-gate.yml "$T/release-gate.yml" .github/workflows/qa-status.yml; do
    [ "$(wf "$f" "'ready_for_review' in on['pull_request']['types']")" = True ] || { echo "    $f doesn't run when a draft is marked ready"; bad=1; }
    for job in $(wf "$f" "' '.join(w['jobs'])"); do
      wf "$f" "w['jobs']['$job']['if']" | grep -q '!github.event.pull_request.draft' || { echo "    $f job $job doesn't skip drafts"; bad=1; }
    done
  done
  return "$bad"
}

a_newer_push_cancels_the_older_run() {
  local bad=0 f
  for f in "${CHECKED[@]}"; do
    # github.ref is refs/pull/<n>/merge on a pull request, so the group is one per pull request,
    # and the event name keeps a scheduled or manual run on main apart from a push to main.
    wf "$f" "w['concurrency']['group']" | grep -q 'github.event_name }}-${{ github.ref' || { echo "    $f isn't one run per pull request"; bad=1; }
    [ "$(wf "$f" "w['concurrency']['cancel-in-progress']")" = True ] || { echo "    $f doesn't cancel the older run"; bad=1; }
  done
  return "$bad"
}

docs_only_finishes_at_once() {
  local bad=0
  [ "$(wf "$T/ci.yml" "w['jobs']['checks']['steps'][2]['id']")" = docs ] || { echo "    the docs-only step isn't right after checkout"; bad=1; }
  wf "$T/ci.yml" "w['jobs']['checks']['steps'][2]['if']" | grep -qF "github.base_ref != 'main'" || { echo "    docs-only also skips pull requests into main"; bad=1; }
  [ "$(wf "$T/ci.yml" "w['jobs']['checks']['steps'][3]['if']")" = "steps.docs.outputs.only != 'true'" ] || { echo "    the stack step doesn't skip on docs-only"; bad=1; }
  # The security scan has no docs-only skip, and Agent Hub's own CI has none either.
  if grep -q 'docs' "$T/security.yml" .github/workflows/ci.yml .github/workflows/security.yml; then echo "    a docs-only skip found outside the template's CI"; bad=1; fi
  # The gate's required check name is still there.
  [ "$(wf "$T/ci.yml" "'checks' in w['jobs']")" = True ] || bad=1
  return "$bad"
}

slow_checks_run_only_on_release_prs() {
  local bad=0 quick full
  quick="$(wf "$T/ci.yml" "' '.join(s.get('run','') for s in w['jobs']['checks']['steps'])")"
  full="$(wf "$T/ci.yml" "' '.join(s.get('run','') for s in w['jobs']['full']['steps'])")"
  grep -q 'npm run --if-present build' <<<"$quick" && { echo "    the build is still in the quick job"; bad=1; }
  grep -q 'npm run --if-present build' <<<"$full" || { echo "    the full job doesn't build"; bad=1; }
  wf "$T/ci.yml" "w['jobs']['full']['if']" | grep -qF "github.base_ref == 'main'" || { echo "    the full job isn't only for pull requests into main"; bad=1; }
  [ "$(wf .github/workflows/ci.yml "sorted(w['jobs'])")" = "['checks', 'rulebook']" ] || { echo "    Agent Hub's two quick jobs changed"; bad=1; }
  return "$bad"
}

main_is_still_fully_checked() {
  local bad=0 f
  for f in "${CHECKED[@]}"; do
    [ "$(wf "$f" "'main' in on['pull_request']['branches']")" = True ] || { echo "    $f skips pull requests into main"; bad=1; }
  done
  # The gate no longer starts CI on the release branch after each merge: the release pull request runs it.
  for f in .github/release-gate.json devops/template/.github/release-gate.json; do
    [ "$(jq -c '.dispatch_workflows' "$f")" = "[]" ] || { echo "    $f still starts workflows after a merge"; bad=1; }
  done
  return "$bad"
}

no_checks_on_a_plain_push; result "No checks on a plain push" $?
drafts_skip_the_checks; result "Drafts skip the checks" $?
a_newer_push_cancels_the_older_run; result "A newer push cancels the older run" $?
docs_only_finishes_at_once; result "Docs-only changes finish CI at once in the app repos" $?
slow_checks_run_only_on_release_prs; result "Slow checks run only on release pull requests" $?
main_is_still_fully_checked; result "Main is still fully checked" $?
exit "$failed"
