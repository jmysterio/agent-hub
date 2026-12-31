#!/usr/bin/env bash
# Tests for the story docs/requirements/features/hyma-on-release.feature: a feature pull request gets
# the quick check, and Hyma checks the whole release once. The real release gate, qa-check.sh and
# workflow steps run here with a stand-in gh, because nothing here may reach GitHub.
# Run from the repo root: bash tests/hyma-on-release.sh
# shellcheck disable=SC2016 # the backticks and ${{ }} below are text to look for
set -u
root="$(pwd)"
gate="$root/devops/template/.github/scripts/release-gate.sh"
qa="$root/.github/scripts/qa-check.sh"
flows="$root/.github/workflows"
work="$(mktemp -d)"
trap 'rm -rf -- "${work:?}"' EXIT
failed=0; ran=0
sha=""
rel=release/2026-01-01

scenario() { name="$1"; ok=1; ran=$((ran + 1)); }
check() { # check <what> <command...>
  local what="$1"; shift
  "$@" >"$work/why" 2>&1 && return 0
  echo "    not ok: $what"; sed 's/^/      /' "$work/why"; ok=0
}
done_scenario() { if [ "$ok" = 1 ]; then echo "PASS: $name"; else echo "FAIL: $name"; failed=$((failed + 1)); fi; }
not() { ! "$@"; }

# ---- the stand-in GitHub: a GET reads $gh/<path, with / ? & = : as _>, a write goes to $gh/log ----
mkdir -p "$work/bin"
cat >"$work/bin/gh" <<'STUB'
#!/usr/bin/env bash
shift; method=GET path="" fields=() jq=""
while [ $# -gt 0 ]; do
  case "$1" in
    -X) method="$2"; shift 2 ;;
    -f | -F) fields+=("$2"); [ "$method" != GET ] || method=POST; shift 2 ;;
    --jq) jq="$2"; shift 2 ;;
    --paginate) shift ;;
    *) path="$1"; shift ;;
  esac
done
if [ "$method" != GET ]; then
  printf '%s %s\n' "$method" "$path" >>"$GH_DIR/log"
  [ ${#fields[@]} = 0 ] || printf '  %s\n' "${fields[@]}" >>"$GH_DIR/log"
  echo '{}'; exit 0
fi
f="$GH_DIR/$(tr '/?&=:' _____ <<<"$path")"
[ -f "$f" ] || { echo "gh: $(cat "$f.error" 2>/dev/null || echo "nothing at $path")" >&2; exit 1; }
if [ -n "$jq" ]; then jq -r "$jq" "$f"; else cat "$f"; fi
STUB
chmod +x "$work/bin/gh"
at() { printf '%s/%s' "$gh" "$(tr '/?&=:' _____ <<<"$1")"; }
put() { cat >"$(at "$1")"; } # put <path> <stdin: GitHub's answer>
pull() { # pull <number> <head> <base> [jq edit]
  jq -n --argjson n "$1" --arg h "$2" --arg b "$3" --arg s "$sha" "{number: \$n, title: \"Add x\", state: \"open\", draft: false,
    html_url: \"https://x/pull\", created_at: \"2026-01-01T00:00:00Z\", mergeable: true, labels: [], changed_files: 1, merged_at: null,
    body: \"## What changes for you\n- x\n\n## Features\n- docs/requirements/features/x.feature\n\n## Tests that actually ran\n- all\n\",
    head: {ref: \$h, sha: \$s, repo: {full_name: \"me/app\"}}, base: {ref: \$b}} | ${4:-.}"
}
files() { printf '%s\n' "$@" | jq -Rn '[inputs | {filename: .}]'; }
story() { # story <name> <ref> <header line>...
  local n="$1" ref="$2"; shift 2
  jq -n --arg c "$(printf '%s\n' "$@" "Feature: $n" | base64 -w0)" '{content: $c}' | put "repos/me/app/contents/docs/requirements/features/$n.feature?ref=$ref"
}
new_github() {
  gh="$(mktemp -d "$work/gh.XXXX")"; : >"$gh/log"; : >"$gh/out"; : >"$gh/said"
  jq -n --slurpfile c "$root/.github/release-gate.json" '{check_runs: [$c[0].required_checks | to_entries[]
    | {id: .key, name: .value, status: "completed", conclusion: "success", html_url: "https://x"}]}' |
    put "repos/me/app/commits/$sha/check-runs?per_page=100"
}
as_me() { env PATH="$work/bin:$PATH" GH_DIR="$gh" GITHUB_REPOSITORY=me/app GH_TOKEN=x "$@"; }

# Feature 7 into the release branch, everything green except a report from Hyma: there is none.
feature_case() { # feature_case [the story's extra header line]
  new_github
  pull 7 feature/x $rel | put repos/me/app/pulls/7
  files app.sh | put "repos/me/app/pulls/7/files?per_page=100"
  jq -n --arg s "$sha" '[{id: 1, user: {login: "me"}, body: ("Code review: nothing found on " + $s)}]' | put "repos/me/app/issues/7/comments?per_page=100"
  story x main "# Status: draft" "${1:-# Security: no}"
  story x "$sha" "# Status: approved 2026-01-01" "${1:-# Security: no}"
  echo '{"behind_by": 0}' | put "repos/me/app/compare/$rel...$sha"
  echo "[{\"ref\": \"refs/heads/$rel\"}]" | put repos/me/app/git/matching-refs/heads/release/
  local p
  for p in "dependabot/alerts?state=open&per_page=100" "pulls?state=closed&base=main&head=me:$rel&per_page=100" \
    "pulls?state=closed&base=main&per_page=100" "pulls?state=closed&base=$rel&per_page=100" "pulls?state=open&base=main&head=me:$rel" \
    "issues/7/events?per_page=100" "issues?state=open&labels=ready-to-merge&per_page=100"; do
    echo '[]' | put "repos/me/app/$p"
  done
}
add_comment() { # add_comment <text>: one from my account on pull request 7
  local f now; f="$(at "repos/me/app/issues/7/comments?per_page=100")"
  now="$(jq --arg b "$1" '. + [{id: 5, user: {login: "me"}, body: $b, created_at: "2026-01-01T10:00:00Z"}]' "$f")"; printf '%s\n' "$now" >"$f"
}
run_gate() { # run_gate [settings to change]: the real gate, with Agent Hub's real settings, only quicker
  local more="${1:-}"
  jq ". + {first_look_minutes: 0, max_wait_minutes: 0, poll_seconds: 0} + ${more:-{\}}" "$root/.github/release-gate.json" >"$gh/settings.json"
  : >"$gh/log"
  as_me env GATE_CONFIG="$gh/settings.json" bash "$gate" 7 >"$gh/said" 2>&1 || echo "the gate ended with $?" >>"$gh/said"
}
logged() { grep -qF -- "$1" "$gh/log" || { echo "not in what it sent: $1"; cat "$gh/log" "$gh/said"; return 1; }; }
merged() { logged 'PUT repos/me/app/pulls/7/merge'; }
the_release_is() { pull 9 $rel main "${1:-.}" | jq '[.]' | put "repos/me/app/pulls?state=open&base=main&head=me:$rel"; }

# Release pull request 9 into main, and the pull requests merged into it.
release_case() { # release_case <file it changes>...
  new_github; merged_list='[]'
  pull 9 $rel main ".body = \"Release\" | .changed_files = $#" | put repos/me/app/pulls/9
  pull 9 $rel main | jq '[.]' | put "repos/me/app/pulls?state=open&head=me:$rel&per_page=100"
  files "$@" | put "repos/me/app/pulls/9/files?per_page=100"
  echo '[]' | put "repos/me/app/issues/9/comments?per_page=100"
  echo '[]' | put "repos/me/app/pulls?state=closed&base=$rel&per_page=100"
}
built() { # built <number> <branch> <story, or - for none> <file it changed>...
  local n="$1" branch="$2" body="docs/requirements/features/$3.feature"
  [ "$3" != - ] || body="No story."
  shift 3
  merged_list="$(jq --argjson p "$(pull "$n" "$branch" $rel ".body = \"${BODY:-$body}\" | .state = \"closed\" | .merged_at = \"2026-01-01T10:00:0${n}Z\" | .title = \"${TITLE:-Add x}\"")" '[$p] + .' <<<"$merged_list")"
  put "repos/me/app/pulls?state=closed&base=$rel&per_page=100" <<<"$merged_list"
  files "$@" | put "repos/me/app/pulls/$n/files?per_page=100"
}
approved() { story "$1" "$sha" "# Status: approved 2026-01-01"; }
decide() { # decide <true|false> [what it says]
  : >"$gh/out"
  as_me env EVENT="${EVENT:-workflow_run}" HEAD_BRANCH=$rel HEAD_SHA="$sha" PR_NUMBER="${PR:-9}" SECRET_SET=true \
    QA_MAX_WAIT=0 QA_POLL=0 GITHUB_OUTPUT="$gh/out" bash "$qa" decide >"$gh/said" 2>&1 || { echo "decide broke:"; cat "$gh/said"; return 1; }
  grep -qx "go=$1" "$gh/out" || { echo "expected go=$1:"; cat "$gh/out" "$gh/said"; return 1; }
  [ -z "${2:-}" ] || grep -qF -- "$2" "$gh/said" || { echo "it didn't say \"$2\":"; cat "$gh/said"; return 1; }
}
by_hand() { local EVENT=workflow_dispatch; "$@"; }
on_seven() { local PR=7; "$@"; }
checks_stories() { # checks_stories <name>...: exactly these stories reach Hyma
  local in got; in="$(mktemp -d "$work/in.XXXX")"
  ( cd "$repo" && as_me bash "$qa" inputs 9 "$sha" "$in" ) >"$gh/said" 2>&1 || { echo "inputs broke:"; cat "$gh/said"; return 1; }
  got="$(cd "$in/stories" && echo *)"
  [ "$got" = "$*" ] || { echo "she got: $got, not: $*"; return 1; }
}

yaml() { # yaml <workflow> <python expression on w, on and jobs>
  python3 -c 'import sys, yaml
w = yaml.safe_load(open(sys.argv[1])); on = w.get(True, w.get("on")); jobs = w["jobs"]
print(eval(sys.argv[2]))' "$flows/$1" "$2"
}
is() { local got; got="$(yaml "$1" "$2")"; [ "$got" = "$3" ] || { echo "$1: $2 is $got, not $3"; return 1; }; }

# Her inputs come from git, so the release's newest commit is a real one in a little repo.
repo="$work/repo"; mkdir -p "$repo/docs/requirements/features" "$repo/.github"
cp "$root/.github/release-gate.json" "$repo/.github/"
( cd "$repo" && git init -q -b main . && git config user.email t@t && git config user.name t && git commit -q --allow-empty -m base &&
  git update-ref refs/remotes/origin/main HEAD &&
  for s in a b c; do echo "Feature: $s" >"docs/requirements/features/$s.feature"; done && git add . && git commit -q -m built ) || exit 1
sha="$(git -C "$repo" rev-parse HEAD)"

scenario "A feature pull request gets the quick check only"
feature_case
check "her full check doesn't start" on_seven by_hand decide false "Hyma checks the whole release once"
check "a feature's finished checks don't even wake her workflow" is qa-check.yml \
  "all('startsWith(github.event.workflow_run.head_branch, \'%s/\')' % b in jobs['decide']['if'] for b in ('release', 'hotfix'))" True
check "it gets no yellow \"Hyma (QA)\" check to wait on" is qa-status.yml "on['pull_request']['branches']" "['main']"
check "CI, with every test, still runs on it" is ci.yml "on['pull_request']['branches']" "['main', 'release/**']"
check "the rulebook check too" is ci.yml "jobs['rulebook']['name']" "Rulebook check"
check "and the secret scan" is security.yml "on['pull_request']['branches']" "['main', 'release/**']"
done_scenario

scenario "The release gate merges a feature without Hyma"
feature_case; run_gate
check "it merges with no report from her" merged
feature_case; run_gate '{release_qa_workflow: ""}'
check "a repo whose release she doesn't check still needs her report on each feature" logged '- QA: no report from Hyma'
feature_case "# Security: yes"; run_gate
check "a security story still waits for Vera" logged '- Security review: no report from Vera'
check "and isn't merged" not merged
add_comment "$(printf '**Vera (Security)**\nSecurity result: pass\nCommit checked: %s' "$sha")"; run_gate
check "until she passes it" merged
feature_case; pull 7 feature/x $rel '.labels = [{name: "visual-change"}]' | put repos/me/app/pulls/7; run_gate
check "a visual change still waits for Marie" logged '- Design review: no review from Marie names commit'
check "and isn't merged either" not merged
add_comment "$(printf '**Marie (Design)**\nDesign result: fail\nCommit checked: %s\n\nThe button is off the screen.' "$sha")"; run_gate
check "a review that says fail doesn't let it through" logged "- Design review: Marie's newest review on commit"
check "still not merged" not merged
add_comment "$(printf '**Marie (Design)**\nDesign result: pass\nCommit checked: %s' "$sha")"; run_gate
check "until she passes it" merged
check "agents/design.md gives her those lines" grep -q '^ *Design result: pass$' agents/design.md
feature_case "# Labels: needs-approval, visual-change"; run_gate
check "the story's own visual tag counts, before the label is on" logged '- Design review: no review from Marie names commit'
check "Vera's or Marie's report from my account starts the gate again" is qa-result.yml \
  "all(t in jobs['look-again']['if'] for t in ('**Vera (Security)**', '**Marie (Design)**', 'github.event.comment.user.login == github.repository_owner'))" True
done_scenario

scenario "Hyma checks the whole release once"
release_case app.sh lib.sh; approved a; approved b
built 1 feature/a a app.sh; built 2 feature/b b lib.sh
check "ready, checks done: she starts" decide true
check "on the release's newest commit" grep -qx "sha=$sha" "$gh/out"
check "against main" grep -qx "base=main" "$gh/out"
check "every story in the release reaches her" checks_stories a.feature b.feature
story c "$sha" "# Status: draft" "# Branch: feature/c off the open release branch"
built 3 feature/story-c c docs/requirements/features/c.feature
built 4 claude/plan c agents/qa.md docs/requirements/features/c.feature
check "a story that was only written, or planned, isn't one of them" checks_stories a.feature b.feature
built 5 feature/c c c.sh
check "one built on its own branch is, even if its status line still says draft" checks_stories a.feature b.feature c.feature
built 6 feature/revert-b b lib.sh
check "one taken back out isn't" checks_stories a.feature c.feature
BODY="Reverts me/app#1" built 7 revert-1-feature/a - app.sh
check "nor one taken back with GitHub's Revert button" checks_stories c.feature
TITLE='Reapply \"Add x\"' BODY="Reverts me/app#7" built 8 revert-7-revert-1-feature/a - app.sh
check "one put back that way is checked again" checks_stories a.feature c.feature
built 9 feature/gone gone app.sh; gone="repos/me/app/contents/docs/requirements/features/gone.feature?ref=$sha"
echo 'HTTP 404' >"$(at "$gone").error"
check "a story file that was removed since doesn't stop her for good" decide true
check "and she's told about it" checks_stories a.feature c.feature gone.feature
echo 'HTTP 502' >"$(at "$gone").error"
check "one GitHub couldn't give does stop her" decide false "couldn't read"
echo '{}' | put "repos/me/app/pulls?state=closed&base=$rel&per_page=100"
check "a list GitHub won't give is never read as an empty release" decide false "couldn't read"
check "it's said on the pull request" logged 'POST repos/me/app/issues/9/comments'
check "her report has a line per story, with pass or fail" is qa-check.yml "'- Story: <file name>: pass or fail' in str(jobs['hyma'])" True
done_scenario

report_step() { # report_step <pass|fail>: qa-result.yml's own step, on her report for release pull request 9
  yaml qa-result.yml "jobs['result']['steps'][0]['run']" >"$gh/step.sh"
  echo "[{\"sha\": \"$sha\"}]" | put "repos/me/app/pulls/9/commits?per_page=100"
  as_me env REPO=me/app PR=9 GITHUB_OUTPUT="$gh/out" BODY="$(printf '**Hyma (QA)**\nQA result: %s\nCommit checked: %s' "$1" "$sha")" bash -eo pipefail "$gh/step.sh" >"$gh/said" 2>&1
}
scenario "A failed release check stops the release, not the features"
release_case app.sh; report_step fail
check "her fail turns the release's check red" logged 'state=failure'
check "and says the fix is a new feature pull request" logged 'description=QA result: fail. Fix it in a new feature pull request into this release'
release_case app.sh; report_step pass
check "her pass turns it green" logged 'state=success'
check "agents/qa.md says how a failed release is fixed" grep -q 'new feature pull request into the same release branch' agents/qa.md
echo "    MANUAL: plant a failing scenario in a test release; expect a red Hyma (QA) check on the release pull request, and her report naming that story."
done_scenario

scenario "A release with only stories or docs isn't a fail"
release_case docs/requirements/stories.md docs/requirements/features/c.feature ideas.md agents/project-manager.md
story c "$sha" "# Status: draft" "# Branch: feature/c"
built 4 claude/plan c agents/project-manager.md docs/requirements/features/c.feature
check "she doesn't start" decide false "nothing was built"
check "her check is green" logged 'state=success'
check "and says why" logged 'description=Nothing was built, so there is nothing to check'
release_case README.md; built 1 docs/readme - README.md
check "a release with only docs is the same" decide false "nothing was built"
release_case README.md docs/requirements/features/c.feature; story c "$sha" "# Status: approved 2026-01-01" "# Branch: feature/c"
built 4 claude/plan c README.md docs/requirements/features/c.feature
check "nor is an approved story that a planning pull request edited" decide false "nothing was built"
release_case agents/qa.md; story a "$sha" "# Status: approved 2026-01-01" "# Branch: feature/a"; built 1 feature/a a agents/qa.md
check "a story built in a rulebook is checked: the agents run on those" decide true
release_case README.md app.sh; built 1 docs/readme - README.md app.sh
check "code with no story still gets her check" decide true
release_case README.md; pull 9 $rel main '.changed_files = 2' | put repos/me/app/pulls/9
check "a file list that isn't complete is never read as nothing built" decide true
release_case docs/requirements/features/c.feature
pull 9 hotfix/typo main | jq '.body = "docs/requirements/features/c.feature"' | put repos/me/app/pulls/9
check "a hotfix that only changes a story is the same" by_hand decide false "nothing was built"
done_scenario

scenario "A fix the gate merges is checked too"
feature_case; the_release_is; HYMA_ON_RELEASES=true run_gate # her check in GitHub, switched on (lean-checks.feature)
check "the gate merges it" merged
order="$(tr -d '\n' <"$gh/log")"
says_order() { grep -qE "$1" <<<"$order" || { echo "$order"; return 1; }; }
check "and starts her check for the release, from main's copy" says_order 'workflows/qa-check\.yml/dispatches  ref=main  inputs\[pr\]=9'
check "after the release's own checks" says_order 'workflows/ci\.yml.*workflows/security\.yml.*workflows/qa-check\.yml'
release_case app.sh; approved a; built 1 feature/a a app.sh
check "she takes that start" by_hand decide true
check "her check is yellow meanwhile, since that merge starts nothing else" logged 'state=pending'
check "a start that a newer one cancelled halfway doesn't start her, or she'd say she couldn't finish" is qa-check.yml \
  "\"needs.decide.result == 'success'\" in jobs['hyma']['if']" True
check "a start by GitHub's own bot isn't turned away" is qa-check.yml "[s['with']['allowed_bots'] for s in jobs['hyma']['steps'] if 'allowed_bots' in s.get('with', {})][0].split(',')[-1]" "github-actions[bot]"
check "the job that sets that color is allowed to" is qa-check.yml "jobs['decide']['permissions'].get('statuses')" write
done_scenario

scenario "A push to the release branch checks again only when it's ready"
feature_case; the_release_is '.draft = true'; run_gate
check "a merge while the release is a draft" merged
check "doesn't start her" not grep -q 'qa-check.yml' "$gh/log"
release_case app.sh; pull 9 $rel main '.draft = true' | put repos/me/app/pulls/9
check "and she won't start on a draft" decide false "draft"
check "marking it ready turns her check yellow" is qa-status.yml "'!github.event.pull_request.draft' in jobs['waiting']['if'] and 'ready_for_review' in on['pull_request']['types']" True
done_scenario

if [ "$failed" -gt 0 ]; then echo "$failed of $ran scenario(s) failed."; exit 1; fi
echo "All $ran scenarios passed."
