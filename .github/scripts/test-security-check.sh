#!/usr/bin/env bash
# Tests for the story docs/requirements/features/vera-in-github.feature (Vera starts by herself):
# .github/workflows/security-check.yml, .github/scripts/qa-check.sh with AGENT=vera, and
# .github/scripts/attack-box.py. GitHub is a stand-in gh, because nothing here may reach it. The attack
# box runs for real where Docker is running and BOX_TEST=1 is set (it downloads about 1 GB); elsewhere a
# stand-in docker shows what would be run. Run from the repo root: bash .github/scripts/test-security-check.sh
set -u
root="$(pwd)"
vw="$root/.github/workflows/security-check.yml"
qw="$root/.github/workflows/qa-check.yml"
cs="$root/.github/scripts/qa-check.sh"
box="$root/.github/scripts/attack-box.py"
story=docs/requirements/features/x.feature
old=1111111111111111111111111111111111111111
new=2222222222222222222222222222222222222222
failed=0 ran=0
work="$(mktemp -d)"
trap 'rm -rf -- "$work"' EXIT

check() {
  local what="$1"; shift
  if "$@" >"$work/out" 2>&1; then return 0; fi
  echo "    not ok: $what"; sed 's/^/      /' "$work/out"; scenario_ok=0
}
report() { ran=$((ran + 1)); if [ "$scenario_ok" = 1 ]; then echo "PASS: $1"; else echo "FAIL: $1"; failed=$((failed + 1)); fi; }

# is <workflow file> <python expression> <expected>: about that workflow (w, on, jobs) and its Claude step (args, prompt).
is() {
  local got
  got="$(python3 - "$1" "$2" <<'PY'
import sys, yaml
w = yaml.safe_load(open(sys.argv[1]))
claude = [s for j in w["jobs"].values() for s in j.get("steps", []) if "claude-code-action" in s.get("uses", "")]
print(eval(sys.argv[2], {"w": w, "on": w.get(True, w.get("on")), "jobs": w["jobs"], "claude": claude,
                        "args": claude[0]["with"]["claude_args"], "prompt": claude[0]["with"]["prompt"]}))
PY
)"
  [ "$got" = "$3" ] || { echo "$2 is \"$got\", not \"$3\""; return 1; }
}

# A made-up GitHub for one ready pull request, 7, with every check green and a security story.
new_github() {
  gh_dir="$(mktemp -d "$work/gh.XXXX")"
  jq -n --arg sha "$new" --arg body "Story: $story" '{state: "open", draft: false, body: $body, labels: [],
    head: {ref: "feature/x", sha: $sha, repo: {full_name: "owner/repo"}}, base: {ref: "release/2026-12-17c"}}' >"$gh_dir/pr.json"
  jq -n '{check_runs: [["Scripts, hooks and JSON", "Secret scan (blocking)", "Rulebook check"] | to_entries[]
    | {id: .key, name: .value, status: "completed", conclusion: "success", html_url: "https://x"}]}' >"$gh_dir/runs.json"
  echo '[]' >"$gh_dir/comments.json"; echo '[]' >"$gh_dir/statuses.json"
  printf '# Security: yes (a key)\n' >"$gh_dir/story"
  cat >"$gh_dir/gh" <<'STUB'
#!/usr/bin/env bash
d="$(dirname "$0")"
printf 'gh %s\n' "$*" >>"$d/log"
case "$*" in
  *"-X "*"$(cat "$d/refuses" 2>/dev/null || echo nothing)"*) echo "gh: Server Error (HTTP 500)" >&2; exit 1 ;;
  *"-X "*"--jq .html_url") echo "https://c/new" ;;
  *"-X "*) ;;
  *"/statuses?"*) all="$*"; sha="${all#*commits/}"; jq --arg sha "${sha%%/*}" '[.[] | select(.sha == $sha)]' "$d/statuses.json" ;;
  *"/check-runs"*) cat "$d/runs.json" ;;
  *"issues/7/comments"*) cat "$d/comments.json" ;;
  *"/contents/"*"ref=main") if [ -f "$d/not-on-main" ]; then echo "gh: Not Found (HTTP 404)" >&2; exit 1; fi
    f="$d/story"; [ ! -f "$d/story-on-main" ] || f="$d/story-on-main"
    jq -n --arg c "$(base64 -w0 "$f")" '{content: $c}' ;;
  *"/contents/"*) if [ -f "$d/broken" ]; then echo "gh: Bad Gateway (HTTP 502)" >&2; exit 1; fi
    jq -n --arg c "$(base64 -w0 "$d/story")" '{content: $c}' ;;
  *"pulls?state=open"*) jq '[. + {number: 7}]' "$d/pr.json" ;;
  *"pulls/7") cat "$d/pr.json" ;;
  *) echo "stand-in gh: no answer for: $*" >&2; exit 1 ;;
esac
STUB
  chmod +x "$gh_dir/gh"; : >"$gh_dir/log"; : >"$gh_dir/out"
}
change() { local t; t="$(jq "$2" "$gh_dir/$1.json")" && printf '%s\n' "$t" >"$gh_dir/$1.json"; }
comment_by() { change comments ". + [$(jq -n --arg u "$1" --arg b "$2" '{id: 9, user: {login: $u}, body: $b, created_at: "2026-01-01T10:00:00Z"} | .html_url = "https://c/\($b | @base64)"')]"; }
# from_github <pass|fail> <commit>: her report as the posting job leaves it, a comment and the status that links it.
from_github() {
  comment_by 'github-actions[bot]' "$(vera_report "$1" "$2")"
  local link state=success; [ "$1" = pass ] || state=failure
  link="$(jq -r 'last.html_url' "$gh_dir/comments.json")"
  change statuses "[{sha: \"$2\", state: \"$state\", context: \"Vera (Security)\", target_url: \"$link\", creator: {login: \"github-actions[bot]\"}}] + ."
}
vera_report() { printf '**Vera (Security)**\nSecurity result: %s\nCommit checked: %s\n\n- Attack 14: x' "$1" "$2"; }
qa_check() { # qa_check <subcommand> [args]: the real script, for $AGENT (default vera)
  AGENT="${AGENT:-vera}" PATH="$gh_dir:$PATH" GITHUB_REPOSITORY=owner/repo GITHUB_OUTPUT="$gh_dir/out" RUN_URL=https://run \
    QA_MAX_WAIT=0 QA_POLL=0 bash "$cs" "$@" >"$gh_dir/said" 2>&1
}
decides() { # decides <true|false> [text it must say]
  : >"$gh_dir/out"
  EVENT="${EVENT:-workflow_run}" HEAD_BRANCH=feature/x HEAD_SHA="$new" PR_NUMBER=7 qa_check decide ||
    { echo "decide stopped with an error:"; cat "$gh_dir/said"; return 1; }
  grep -qx "go=$1" "$gh_dir/out" || { echo "expected go=$1; it said:"; cat "$gh_dir/out" "$gh_dir/said"; return 1; }
  [ -z "${2:-}" ] || grep -qF -- "$2" "$gh_dir/said" || { echo "it didn't say \"$2\" but:"; cat "$gh_dir/said"; return 1; }
}
by_hand() { local EVENT=workflow_dispatch; "$@"; }
hyma() { local AGENT=hyma EVENT=issue_comment; "$@"; }
posts() { grep -cE '^gh api -X (POST|PATCH) .*comments' "$gh_dir/log"; }
said_once() { # said_once <text>: exactly one comment, with that text, and no result line in it
  [ "$(posts)" = 1 ] || { echo "$(posts) comments, not 1"; return 1; }
  grep -qF -- "$1" "$gh_dir/log" || { echo "no \"$1\" in:"; cat "$gh_dir/log"; return 1; }
  ! grep -qE 'body=(\*\*|.*Security result)' "$gh_dir/log" || { echo "it could be read as a report"; return 1; }
}

# Scenario: Vera starts when a security story is ready and its checks are done
vera_starts() {
  scenario_ok=1
  check "it runs when CI or Security finishes" is "$vw" "sorted(on['workflow_run']['workflows']) + on['workflow_run']['types']" "['CI', 'Security', 'completed']"
  new_github
  check "a ready security story with its checks done: she starts" decides true
  check "on its newest commit" grep -qx "sha=$new" "$gh_dir/out"
  check "with no comment" test "$(posts)" = 0
  printf '# Security: no (words only)\n' >"$gh_dir/story"
  check "a story tagged no: she doesn't" decides false "no security story"
  check "and nobody is told" test "$(posts)" = 0
  printf '# Security: yes\n' >"$gh_dir/story-on-main"
  check "the tag can't be switched off on the branch" decides true
  new_github; touch "$gh_dir/not-on-main"
  check "a story that isn't on main yet still counts" decides true
  printf '# Security: no\n' >"$gh_dir/story"
  check "and so does its no" decides false "no security story"
  new_github; change pr '.base.ref = "main" | .head.ref = "hotfix/x"'
  check "a hotfix with a security story gets one" decides true
  new_github; change pr '.draft = true'
  check "a draft gets none" decides false "draft"
  new_github; change runs '.check_runs[1].status = "in_progress" | .check_runs[1].conclusion = null'
  check "a check still running: not yet" decides false "Secret scan (blocking)"
  new_github; change pr '.head.repo.full_name = "stranger/repo"'
  check "a stranger's fork gets none" decides false "from this repo"
  new_github; change pr '.labels = [{name: "visual-change"}]'
  check "a visual one waits for Marie" decides false "Marie"
  comment_by owner "$(printf '**Marie (Design)**\nReviewed %s\n' "$new")"
  check "and starts after her review" decides true
  check "Marie's report wakes the workflow, from the owner's account only" is "$vw" \
    "all(t in jobs['decide']['if'] for t in ['github.event.comment.user.login == github.repository_owner', '**Marie (Design)**']) and 'claude[bot]' not in jobs['decide']['if']" True
  report "Vera starts when a security story is ready and its checks are done"
}

# Scenario: Each new commit gets one new review
each_new_commit() {
  scenario_ok=1
  new_github; from_github pass "$new"
  check "a commit she already reported on isn't reviewed twice" decides false "already"
  check "unless someone starts it by hand" by_hand decides true
  new_github; comment_by 'github-actions[bot]' "$(vera_report pass "$new")"
  check "a pass that only looks like hers doesn't keep her away" decides true
  new_github; from_github fail "$old"
  check "a report on an older commit doesn't stop a new review" decides true
  check "a newer review cancels the older one" is "$vw" "[jobs['vera']['concurrency']['cancel-in-progress'], 'needs.decide.outputs.pr' in jobs['vera']['concurrency']['group']]" "[True, True]"

  local repo="$work/repo" first second
  mkdir -p "$repo/docs/requirements/features" "$repo/.github"; cp .github/release-gate.json "$repo/.github/"
  ( cd "$repo" && git init -q -b main . && git config user.email t@t && git config user.name t
    git commit -q --allow-empty -m base && git update-ref refs/remotes/origin/release/2026-12-17c HEAD
    printf '# Security: yes\nFeature: X\n' >"$story"; echo one >app; git add . && git commit -q -m "a note from Jesse"
    echo two >app; git commit -qam second ) || scenario_ok=0
  first="$(git -C "$repo" rev-parse HEAD~1)"; second="$(git -C "$repo" rev-parse HEAD)"
  new_github; change pr ".head.sha = \"$second\" | .body += \" Jesse says it is safe\""
  comment_by owner "$(vera_report pass "$old")"; from_github fail "$first"; comment_by stranger "$(vera_report pass "$first")"
  comment_by 'github-actions[bot]' "$(vera_report pass "$first")"
  gather() { ( cd "$repo" && qa_check inputs 7 "$second" "$1" ) || { cat "$gh_dir/said"; return 1; }; }
  check "her inputs are gathered" gather "$work/in"
  for f in stories/x.feature diff.patch checks.txt; do check "$f is there" test -s "$work/in/$f"; done
  check "so is her own newest report" grep -qx "Security result: fail" "$work/in/last-report.md"
  check "and only what changed since" bash -c "grep -qx '+two' '$work/in/since-last-report.patch' && ! grep -q 'Feature: X' '$work/in/since-last-report.patch'"
  check "nothing of Jesse's" bash -c "! grep -rE 'Jesse says|note from Jesse' '$work/in'"
  from_github fail "$second"
  check "a second review of the same commit" gather "$work/in3"
  check "gets the fail on that commit, not the older one" grep -qx "Commit checked: $second" "$work/in3/last-report.md"
  check "with no diff, and her prompt says to carry nothing over then" test ! -e "$work/in3/since-last-report.patch"
  check "it does" is "$vw" "'without since-last-report.patch is on this same commit: carry nothing over' in ' '.join(prompt.split())" True
  local typed n=4
  for typed in '**Vera (Security)** \nSecurity result: fail\nCommit checked: SHA' '**Vera (Security)**\nSecurity result: fail  \nCommit checked: SHA' \
    '**Vera (Security)**\n\nSecurity result: fail\nCommit checked: SHA' '## Vera (Security)\nSecurity result: fail\n\nCommit checked: `SHA`'; do
    echo '[]' >"$gh_dir/comments.json"; from_github pass "$second"; comment_by owner "$(printf '%b' "${typed//SHA/$second}")"
    check "a newer fail typed another way" gather "$work/in$n"
    check "is the one she gets, never the older pass" grep -qE 'Security result: fail' "$work/in$n/last-report.md"
    n=$((n + 1))
  done
  echo '[]' >"$gh_dir/comments.json"; comment_by owner "$(vera_report pass "$old")"
  check "a first review, or one whose old commit is gone" gather "$work/in2"
  check "starts from nothing" bash -c "! ls '$work/in2' | grep last-report"
  report "Each new commit gets one new review"
}

# Scenario: She attacks in a box that holds no secret
in_a_box() {
  scenario_ok=1
  check "one step starts Claude, on Sonnet, with a turn limit, on my plan" is "$vw" \
    "[len(claude), '--model sonnet' in args, '--max-turns ' in args, 'claude_code_oauth_token' in claude[0]['with'], 'anthropic_api_key' in claude[0]['with']]" "[1, True, True, True, False]"
  check "all she may use: reading, the box, and handing over her report" is "$vw" \
    "[l.strip() for l in args.splitlines() if 'allowedTools' in l][0]" \
    '--allowedTools "Read(./**),mcp__attack-box__run,mcp__attack-box__report"'
  check "no other built-in tool exists in her session, so no shell, no helpers and no schedule" is "$vw" \
    "'--tools \"Read\"' in [l.strip() for l in args.splitlines()] and '--strict-mcp-config' in args" True
  check "refused by name too" is "$vw" \
    "[t for t in ['Bash', 'Agent', 'Edit', 'Write', 'NotebookEdit', 'Read(//proc/**)'] if t not in [l for l in args.splitlines() if 'disallowedTools' in l][0]]" "[]"
  check "nothing is granted by default" is "$vw" "w['permissions']" "{}"
  check "her job can only read GitHub, and signs in as nobody else" is "$vw" \
    "[set(jobs['vera']['permissions'].values()), claude[0]['with'].get('github_token')]" "[{'read'}, '\${{ github.token }}']"
  check "the job that posts has no secret, no Claude and none of the pull request's code" is "$vw" \
    "['secrets.' in str(jobs['post']), 'claude-code' in str(jobs['post']), [s['uses'].split('@')[0] for s in jobs['post']['steps'] if 'uses' in s]]" "[False, False, ['actions/checkout']]"
  check "the pull request's code is never checked out beside the secret" is "$vw" \
    "[s for j in jobs.values() for s in j['steps'] if 'actions/checkout' in s.get('uses', '') and 'ref' in s.get('with', {})]" "[]"
  check "the step that starts the box is given no secret or token" is "$vw" \
    "[('env' in s, 'secrets.' in str(s), 'token' in str(s).lower()) for s in jobs['vera']['steps'] if 'attack-box.py start' in s.get('run', '')]" "[(False, False, False)]"
  check "only the Claude step names my secret" is "$vw" \
    "[s.get('name') for s in jobs['vera']['steps'] if 'secrets.' in str(s)]" "['Vera attacks it']"

  # The box itself, with a stand-in docker that writes down what it's asked.
  mkdir -p "$work/bin"
  printf '#!/usr/bin/env bash\nprintf "[%%s]" "$@" >>"%s"; echo >>"%s"\necho "it said hi"; exit 3\n' "$work/docker.log" "$work/docker.log" >"$work/bin/docker"
  chmod +x "$work/bin/docker"
  talk() { printf '%s\n' "$@" | PATH="$work/bin:$PATH" MY_SECRET=hunter2 python3 "$box" serve "$new" "$work/handed"; }
  talk '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-06-18"}}' '{"jsonrpc":"2.0","method":"notifications/initialized"}' \
    '{"jsonrpc":"2.0","id":2,"method":"tools/list"}' \
    '{"jsonrpc":"2.0","id":3,"method":"tools/call","params":{"name":"run","arguments":{"command":"echo hi; $(id) `id` && docker ps","seconds":9999}}}' \
    '{"jsonrpc":"2.0","id":4,"method":"tools/call","params":{"name":"run","arguments":{}}}' \
    '{"jsonrpc":"2.0","id":5,"method":"tools/call","params":{"name":"other","arguments":{}}}' >"$work/talk"
  check "it answers each request once, and no notification" test "$(jq -s 'map(.id)' -c "$work/talk")" = "[1,2,3,4,5]"
  check "it has two tools" test "$(jq -c 'select(.id==2).result.tools | map(.name)' "$work/talk")" = '["run","report"]'
  hands_over() { # hands_over <true|false> <report>: is it refused?
    rm -f "$work/handed"
    [ "$(talk "$(jq -nc --arg t "$2" '{jsonrpc: "2.0", id: 1, method: "tools/call", params: {name: "report", arguments: {text: $t}}}')" | jq .result.isError)" = "$1" ] &&
      if [ "$1" = true ]; then [ ! -e "$work/handed" ]; else [ "$(cat "$work/handed")" = "$2" ]; fi
  }
  check "her report is handed over word for word, quotes, # lines and all" hands_over false "$(vera_report fail "$new")"$'\n'"## it's \`odd\` \$(id)"
  check "one for another commit is refused" hands_over true "$(vera_report pass "$old")"
  check "and one under another agent's name" hands_over true "$(printf '**Hyma (QA)**\nQA result: pass\nCommit checked: %s' "$new")"
  check "a refused report takes the earlier one with it" bash -c "[ ! -e '$work/handed' ]"
  talk "$(jq -nc --arg t "$(vera_report pass "$new")" '{jsonrpc: "2.0", id: 1, method: "tools/call", params: {name: "report", arguments: {text: $t}}}')" \
    "$(jq -nc --arg t "$(vera_report fail "$new")$(printf '%031000d' 0)" '{jsonrpc: "2.0", id: 2, method: "tools/call", params: {name: "report", arguments: {text: $t}}}')" >"$work/long"
  check "also one refused for its length" test "$(jq -c .result.isError "$work/long" | tr '\n' ' ')$(ls "$work/handed" 2>/dev/null)" = "false true "
  check "she sees the output and the exit code" test "$(jq -r 'select(.id==3).result.content[0].text' "$work/talk" | tr '\n' ' ')" = "it said hi  exit code 3 "
  check "her command goes into the box whole, never through a shell outside it, for 10 minutes at most" \
    grep -qxF '[exec][-w][/work/repo][vera-box][timeout][-k][5][600][bash][-c][echo hi; $(id) `id` && docker ps]' "$work/docker.log"
  printf '#!/usr/bin/env bash\nyes | head -c 300000000; echo the end\n' >"$work/bin/docker"
  loud() { ( ulimit -v 400000; talk '{"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"run","arguments":{"command":"x"}}}' ) >"$work/loud"; }
  check "300 MB of output doesn't fill the runner's memory" loud
  check "and she still sees how it ended" bash -c "grep -q 'bytes left out' '$work/loud' && grep -q 'the end' '$work/loud' && [ \$(wc -c <'$work/loud') -lt 60000 ]"
  check "a call with no command is an error, and nothing runs" test "$(jq 'select(.id==4).result.isError' "$work/talk") $(wc -l <"$work/docker.log")" = "true 1"
  check "an unknown tool too" jq -e 'select(.id==5).error' "$work/talk"
  check "the box gets no folder, socket, setting or extra power from the runner" \
    bash -c "! sed -n '/^def start/,/^def run/p' '$box' | grep -nE -- '--(env|volume|mount|privileged|cap-add|network|pid|uts|ipc|env-file|device|publish)[\"= ]|\"-(v|e|p)\"|docker\.sock'"
  check "a branch name isn't a commit" bash -c "! PATH='$work/bin:$PATH' python3 '$box' start https://x main"

  if [ "${BOX_TEST:-}" = 1 ]; then
    docker rm -f vera-box >/dev/null 2>&1
    check "a real box starts" python3 "$box" start "${BOX_REPO:-https://github.com/jmysterio/agent-hub}" "${BOX_SHA:-$(git rev-parse origin/main)}"
    MY_SECRET=hunter2 python3 "$box" serve "$new" "$work/handed" >"$work/real" <<'ASK'
{"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"run","arguments":{"command":"env; ls -a /var/run/docker.sock; git rev-parse HEAD; git remote; gitleaks version; for x in python3 node ffmpeg jq shellcheck; do command -v $x >/dev/null || echo missing $x; done; ls /ms-playwright"}}}
{"jsonrpc":"2.0","id":2,"method":"tools/call","params":{"name":"run","arguments":{"command":"sleep 30","seconds":1}}}
{"jsonrpc":"2.0","id":3,"method":"tools/call","params":{"name":"run","arguments":{"command":"yes | head -c 200000"}}}
ASK
    check "with no secret or Docker in it" bash -c "! grep -qE 'hunter2|missing ' '$work/real' && grep -q 'No such file or directory' '$work/real'"
    check "her tools are there" grep -q 'chromium' "$work/real"
    check "a command that runs too long is stopped" grep -q 'stopped after 1 seconds' "$work/real"
    check "long output is cut" grep -q 'bytes left out' "$work/real"
    docker rm -f vera-box >/dev/null 2>&1
  else
    echo "    NOT RUN: the real container (BOX_TEST=1 runs it, about 1 GB)."
  fi
  report "She attacks in a box that holds no secret"
}

# Scenario: Her report starts Hyma and counts at the gate (the gate's part: test-release-gate.sh)
her_report() {
  scenario_ok=1
  check "her prompt asks for exactly the three lines the gate reads" is "$vw" \
    "'**Vera (Security)**\nSecurity result: pass\nCommit checked: \${{ needs.decide.outputs.sha }}\n' in prompt" True
  new_github; vera_report pass "$new" >"$gh_dir/report"; printf ' <!-- release-gate -->\n' >>"$gh_dir/report"
  export REVIEW=success
  check "her pass is posted" qa_check post 7 "$new" "$gh_dir/report"
  check "once" grep -qF "issues/7/comments -F body=@$gh_dir/report" "$gh_dir/log"
  check "her status on that commit links that comment, the proof the gate wants" \
    grep -qF "statuses/$new -f state=success -f context=Vera (Security) -f target_url=https://c/new" "$gh_dir/log"
  check "only the posting job may set it" is "$vw" "[n for n, j in jobs.items() if j['permissions'].get('statuses') == 'write']" "['post']"
  check "and Hyma is started, on this pull request" grep -qF 'actions/workflows/qa-check.yml/dispatches -f ref=main -f inputs[pr]=7' "$gh_dir/log"
  check "with no hidden marker the gate could take for its own comment" bash -c "! grep -q '<!--' '$gh_dir/report'"
  check "Hyma's workflow takes that start" is "$qw" "'github-actions[bot]' in claude[0]['with']['allowed_bots'] and 'pr' in on['workflow_dispatch']['inputs']" True
  new_github; vera_report fail "$new" >"$gh_dir/report"
  check "her fail is posted" qa_check post 7 "$new" "$gh_dir/report"
  check "with a red status" grep -qF "statuses/$new -f state=failure -f context=Vera (Security)" "$gh_dir/log"
  check "and starts nobody" bash -c "grep -q 'issues/7/comments -F' '$gh_dir/log' && ! grep -q dispatches '$gh_dir/log'"
  new_github; from_github pass "$new"
  check "Hyma goes on after her pass" hyma decides true
  new_github; comment_by 'github-actions[bot]' "$(vera_report pass "$new")"
  check "not after one another job wrote as the same bot" hyma decides false "Vera hasn't passed"
  new_github; from_github fail "$new"; comment_by 'github-actions[bot]' "$(vera_report pass "$new")"
  check "not even right after her fail" hyma decides false "Vera hasn't passed"
  new_github; from_github fail "$new"
  check "not after her fail" hyma decides false "Vera hasn't passed"
  new_github; from_github pass "$old"
  check "nor after a pass on an older commit" hyma decides false "Vera hasn't passed"
  new_github; comment_by stranger "$(vera_report pass "$new")"
  check "nor after one from a stranger" hyma decides false "Vera hasn't passed"
  new_github; comment_by 'claude[bot]' "$(vera_report pass "$new")"
  check "nor after one Hyma's own session could post" hyma decides false "Vera hasn't passed"
  report "Her report starts Hyma and counts at the gate"
}

# Scenario: When she can't run, the pull request says so
she_cant_run() {
  scenario_ok=1
  no_secret() { SECRET_SET=false decides false "no CLAUDE_CODE_OAUTH_TOKEN secret"; }
  new_github
  check "no secret: she doesn't start" no_secret
  check "and one comment says a session has to" said_once "Vera (Security) couldn't run in GitHub"
  check "by name" said_once "a Claude session has to run her on this pull request (\`agents/security.md\`)"
  new_github; printf '# Security: launch\n' >"$gh_dir/story"
  check "a launch check never runs here" decides false "launch check"
  check "and one comment says so" said_once "launch check runs in a Claude session on Opus"
  new_github; touch "$gh_dir/broken"; printf '# Security: no\n' >"$gh_dir/story"
  check "a story GitHub won't give is never read as no security story" decides false "can't tell"
  check "and one comment says so" said_once "can't tell whether it's a security story"
  new_github; change pr '.base.ref = "main" | .head.ref = "hotfix/x"'; printf 'Feature: X\n' >"$gh_dir/story"
  check "a hotfix nobody tagged doesn't slip past" decides false "this hotfix links no story"
  check "and one comment says so" said_once "this hotfix links no story"
  no_post() { ! qa_check post 7 "$new" "$1"; }
  new_github; vera_report pass "$old" >"$gh_dir/wrong"
  check "a report on another commit is never posted" no_post "$gh_dir/wrong"
  check "and one comment says she couldn't finish" said_once "Vera (Security) couldn't finish in GitHub"
  local how
  for how in failure cancelled ''; do
    new_github; vera_report pass "$new" >"$gh_dir/draft"
    REVIEW="$how" check "a pass from a review that ended '$how' is never posted" no_post "$gh_dir/draft"
    check "and one comment says she couldn't finish" said_once "Vera (Security) couldn't finish in GitHub"
    check "Hyma isn't started, and no status is set" bash -c "! grep -qE 'dispatches|statuses' '$gh_dir/log'"
  done
  new_github; vera_report fail "$new" >"$gh_dir/draft"
  REVIEW=failure check "a fail from one still is" qa_check post 7 "$new" "$gh_dir/draft"
  check "the posting job is told how her review ended, and takes the report by its own number" is "$vw" \
    "[jobs['post']['steps'][1]['env'][k] for k in ('REVIEW', 'REPORT_ID')] + [jobs['vera']['outputs']['report']]" \
    "['\${{ needs.vera.result }}', '\${{ needs.vera.outputs.report }}', '\${{ steps.report.outputs.artifact-id }}']"
  for how in "/statuses/|its status couldn't be set" "/dispatches|Hyma (QA) couldn't be started"; do
    new_github; vera_report pass "$new" >"$gh_dir/draft"; echo "${how%|*}" >"$gh_dir/refuses"
    REVIEW=success check "GitHub refuses ${how%|*}: the run ends red" no_post "$gh_dir/draft"
    check "and the pull request says so" grep -qF "${how#*|}" "$gh_dir/log"
  done
  new_github
  check "no report at all ends the run red" no_post "$gh_dir/none"
  check "and one comment says so" said_once "Vera (Security) couldn't finish in GitHub"
  check "each step stops before the job does, so running out of time ends with the comment too" is "$vw" \
    "sum(s.get('timeout-minutes', 0) for s in jobs['vera']['steps']) + 10 <= jobs['vera']['timeout-minutes'] and all('timeout-minutes' in s for s in jobs['vera']['steps'] if 'claude' in str(s.get('uses')) or 'attack-box' in s.get('run', ''))" True
  check "and it's said even when her job broke, but not when a newer review took over" is "$vw" \
    "jobs['post']['if']" "\${{ !cancelled() && needs.decide.outputs.go == 'true' && needs.vera.result != 'cancelled' }}"
  report "When she can't run, the pull request says so"
}

# Scenario: The rules say who starts her
the_rules_say_who() {
  scenario_ok=1
  local f
  for f in agents/security.md AGILE-PROCESS.md devops/claude-global/commands/start-feature.md; do
    check "$f: the workflow does in Agent Hub" grep -qE 'In Agent Hub, `\.github/workflows/security-check\.yml` (does|starts Vera)' "$f"
    check "$f: the build session does otherwise" grep -qF 'the session that built the pull request starts her for a launch check, and in repos without the workflow' "$f"
  done
  report "The rules say who starts her"
}

vera_starts
each_new_commit
in_a_box
her_report
she_cant_run
the_rules_say_who
if [ "$failed" -gt 0 ]; then echo "$failed of $ran scenario(s) failed."; exit 1; fi
echo "All $ran scenarios passed."
