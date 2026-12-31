#!/usr/bin/env bash
# Tests for the story docs/requirements/features/daily-check-shares-status.feature, and scenario 3 of
# merged-branches-delete.feature. One function per scenario.
# They run the real daily check (.github/scripts/project-check.sh) and the real board sync
# (.github/scripts/board-sync.py) on made-up repos: a small web server here plays GitHub, and a
# stand-in gh asks it too, because real repos change every hour. Nothing reaches GitHub.
# Usage, from the repo root: bash tests/project-check.sh [scenario function]
set -u
root="$(pwd)"
work="$(mktemp -d)"
server=""
trap '[ -z "$server" ] || kill "$server" 2>/dev/null; rm -rf -- "$work"' EXIT
failed=0; ran=0
bad=0
no() { echo "    $*"; bad=1; }
result() { ran=$((ran + 1)); if [ "$bad" = 0 ]; then echo "PASS: $1"; else echo "FAIL: $1"; failed=1; fi; }

# ---- The made-up GitHub ----
cat >"$work/github.py" <<'PY'
import base64, datetime, json, os, re, sys
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import parse_qs, unquote, urlsplit
work = sys.argv[1]
NOW = datetime.datetime.now(datetime.timezone.utc)
STORIES, F = "docs/requirements/stories.md", "docs/requirements/features/"
ago = lambda days: (NOW - datetime.timedelta(days=days)).strftime("%Y-%m-%dT%H:%M:%SZ")

def table(rows):
    return "| Story | Epic | File | Status | Updated |\n|---|---|---|---|---|\n" + "".join(
        f"| {s} | none | {F}{f}.feature | {w} | {u} |\n" for s, f, w, u in rows)

def pr(n, head, files, base="release/2026-12-24", draft=False, merged=None, state="open"):
    return {"number": n, "title": f"PR {n}", "html_url": f"https://github.com/x/pull/{n}", "node_id": f"PR_{n}", "draft": draft,
            "state": state, "merged_at": merged, "updated_at": merged or ago(0), "head": {"ref": head, "sha": f"sha{n}", "repo": {"full_name": "me/agent-hub"}}, "base": {"ref": base}, "labels": [], "_files": files}

hub_rows = [("Draft one", "draft-one", "Ready to build", "2026-12-01"), ("Epic one", "epic-one", "", ""), ("Epic two", "epic-two", "", ""),
            ("Just merged", "just-merged", "", ""), ("Merged long ago", "old-merge", "", ""), ("Parked", "parked", "Backlog", ""),
            ("Untouched", "untouched", "Ready to build", ""), ("Being built", "being-built", "", ""), ("Only words", "only-words", "", ""),
            ("Closed build", "closed-build", "", ""), ("Old row", "old-row", "Done", "2026-01-01")]
hub_files = {STORIES: table(hub_rows), "ideas.md": "## One\n"}
for _, f, _, _ in hub_rows:
    hub_files[f"{F}{f}.feature"] = "# Status: draft\n" + ("# Branch: feature/the-epic off the release branch\n" if f.startswith("epic") else "")
planned = dict(hub_files, **{STORIES: table(hub_rows + [("New idea", "new-idea", "", "")]), f"{F}new-idea.feature": "# Status: draft\n"})
code = ["src/a.sh"]
one = lambda s, f: {STORIES: table([(s, f, "", "")]), f"{F}{f}.feature": "# Status: draft\n"}
REPOS = {
    "me/agent-hub": {"branches": {"main": hub_files, "release/2026-12-24": hub_files, "feature/draft-one": hub_files, "feature/the-epic": hub_files,
                                  "feature/being-built": hub_files, "sha20": planned},
                     "compare": {"feature/being-built": code},
                     "prs": [pr(10, "feature/draft-one", code, draft=True), pr(11, "feature/the-epic", code),
                             pr(12, "feature/just-merged", code, merged=ago(1), state="closed"), pr(13, "feature/old-merge", code, merged=ago(40), state="closed"),
                             pr(14, "feature/only-words", [f"{F}only-words.feature"]), pr(15, "feature/closed-build", code, state="closed"),
                             pr(20, "claude/ideas", [STORIES]),
                             pr(21, "main", [], merged=ago(1), state="closed"), pr(22, "feature/a`@you", [], merged=ago(1), state="closed")]},
    "me/zebra": {"branches": {"main": one("Zebra story", "zebra")}, "compare": {}, "prs": []},
    "me/apple": {"branches": {"main": one("Apple story", "apple")}, "compare": {}, "prs": []},
    "me/late": {"branches": {"main": {STORIES: table([(f"Late {n}", f"late-{n}", "", "") for n in range(1, 5)])}}, "compare": {}, "prs": []},
}
OPTIONS = ["Planning", "Backlog", "Ready to build", "In progress", "Review ready", "Done"]
cards = {}

def rest(path, q):
    m = re.match(r"/repos/([^/]+/[^/]+)(/.*)?$", path)
    repo = REPOS.get(m.group(1)) if m else None
    if not repo:
        return None
    rest_, page = m.group(2) or "", int(q.get("page", "1"))
    if rest_ == "":
        return {"full_name": m.group(1)}
    if rest_ == "/branches":
        names = [{"name": b, "commit": {"sha": "tip"}, "protected": False} for b in repo["branches"] if not b.startswith("sha")]
        if m.group(1) == "me/agent-hub":  # a test's extra branches, 100 to a page as GitHub gives them
            try: names += json.load(open(os.path.join(work, "leftover.json")))
            except OSError: pass
        return names[(page - 1) * 100:page * 100]
    if rest_.startswith("/branches/"):
        return {"name": rest_[10:]} if rest_[10:] in repo["branches"] else None
    if rest_ == "/pulls":
        prs = [p for p in repo["prs"] if p["state"] == q.get("state", "open")]
        if q.get("sort") == "updated" and q.get("per_page") == "100" and m.group(1) == "me/agent-hub":  # 100 old ones were touched today
            prs = [pr(n, f"feature/old-{n}", [], merged=ago(40), state="closed") | {"updated_at": ago(0)} for n in range(100, 200)] + prs
            return prs[(page - 1) * 100:page * 100]
        return prs if page == 1 else []
    if m2 := re.match(r"/pulls/(\d+)/files$", rest_):
        return [{"filename": f, "status": "modified"} for p in repo["prs"] if p["number"] == int(m2.group(1)) for f in p["_files"]] if page == 1 else []
    if rest_.startswith("/contents/"):
        files = repo["branches"].get(q.get("ref", "main"), repo["branches"]["main"] if q.get("ref", "").startswith("sha") else {})
        text = files.get(rest_[10:])
        return None if text is None else {"content": base64.b64encode(text.encode()).decode(), "_raw": text}
    if m2 := re.match(r"/compare/(.+)\.\.\.(.+)$", rest_):
        return {"files": [{"filename": f, "status": "modified"} for f in repo["compare"].get(m2.group(2), [])]}
    return [] if rest_ in ("/commits", "/issues") else None

def graphql(body):
    q, v = body["query"], body["variables"]
    if q.startswith("query"):
        return {"user": {"projectV2": {"id": "B", "url": "https://board", "title": "t", "viewerCanUpdate": True, "fields": {"nodes": [
            {"id": "S", "name": "Status", "dataType": "SINGLE_SELECT", "options": [{"id": o, "name": o} for o in OPTIONS]},
            {"id": "G", "name": "Flags", "dataType": "TEXT"}]}, "items": {"pageInfo": {"hasNextPage": False, "endCursor": None}, "nodes": []}}}}
    if "addProjectV2DraftIssue" in q:
        cards[v["t"]] = None
        return {"addProjectV2DraftIssue": {"projectItem": {"id": v["t"]}}}
    if "addProjectV2ItemById" in q:
        return {"addProjectV2ItemById": {"item": {"id": "pr"}}}
    if "o" in v and v["i"] in cards:
        cards[v["i"]] = v["o"]
        json.dump(cards, open(os.path.join(work, "cards.json"), "w"))
    return {}

class H(BaseHTTPRequestHandler):
    def log_message(self, *a): pass
    def send(self, code, data):
        data = data if isinstance(data, bytes) else json.dumps(data).encode()
        self.send_response(code); self.send_header("Content-Length", str(len(data))); self.end_headers(); self.wfile.write(data)
    def do_GET(self):
        u = urlsplit(self.path); path = unquote(u.path); q = {k: v[0] for k, v in parse_qs(u.query).items()}
        try: refuse = open(os.path.join(work, "refuse")).read().strip()
        except OSError: refuse = ""
        if refuse and re.search(refuse, unquote(self.path)):
            return self.send(403, {"message": "API rate limit exceeded"})
        out = rest(path, q)
        if out is None: return self.send(404, {"message": "Not Found"})
        if "raw" in self.headers.get("Accept", "") and "_raw" in out: return self.send(200, out["_raw"].encode())
        self.send(200, out)
    def do_POST(self):
        self.send(200, {"data": graphql(json.loads(self.rfile.read(int(self.headers["Content-Length"]))))})

s = ThreadingHTTPServer(("127.0.0.1", 0), H)
open(os.path.join(work, "port.tmp"), "w").write(str(s.server_port)); os.rename(os.path.join(work, "port.tmp"), os.path.join(work, "port"))
s.serve_forever()
PY
python3 "$work/github.py" "$work" & server=$!
for _ in $(seq 100); do [ -f "$work/port" ] && break; sleep 0.1; done
GITHUB_API_URL="http://127.0.0.1:$(cat "$work/port")"; export GITHUB_API_URL
export no_proxy=127.0.0.1 NO_PROXY=127.0.0.1

mkdir "$work/bin"
cat >"$work/bin/gh" <<'GH'
#!/usr/bin/env bash
# Stand-in gh: "gh api <path> [--jq <filter>]", reads only, asked of the made-up GitHub.
[ "${1:-}" = api ] || exit 2
shift; path="$1"; shift; filter=.
while [ $# -gt 0 ]; do case "$1" in --jq) filter="$2"; shift 2 ;; *) echo "stand-in gh: only reads, not $1" >&2; exit 2 ;; esac; done
out="$(curl -sS -w '\n%{http_code}' "$GITHUB_API_URL/$path")" || exit 1
if [ "${out##*$'\n'}" != 200 ]; then printf '%s\n' "${out%$'\n'*}"; exit 1; fi
jq -r "$filter" <<<"${out%$'\n'*}"
GH
chmod +x "$work/bin/gh"

# A copy of the real scripts beside a made-up project table and priorities.md.
hub="$work/hub"
mkdir -p "$hub/.github" "$hub/agents"
cp -R "$root/.github/scripts" "$hub/.github/scripts"
echo '{"owner": "me", "board_number": 1}' >"$hub/.github/project-board.json"
cat >"$hub/agents/project-manager.md" <<'MD'
## Projects tracked

| Project | Repo | Goal | Deadline | Where status lives |
|---|---|---|---|---|
| Not in the order | `me/late` (public) | x | None | `README.md` |
| Zebra | `me/zebra` (private) | x | None | `docs/STATUS.md`, my notes |
| Apple Pie (the pie one) | `me/apple` (public) | x | None | `README.md` |
| Agent Hub | `me/agent-hub` (private) | x | None | `priorities.md` |

## Next
MD
cat >"$hub/priorities.md" <<'MD'
# Priorities

Updated: 2026-12-19. zebra comes up here, but this isn't a numbered line.

1. **Agent Hub** (`agent-hub`): first. The apple test worked. Then:
   1. The agent-hub-dashboard.
2. **Zebra**: next.
3. Apple pie, and zebra again.
MD

# check: runs the daily check. The brief is in $work/brief.
check() { (cd "$hub" && env PATH="$work/bin:$PATH" GH_TOKEN=x "$@" bash .github/scripts/project-check.sh) >"$work/brief" 2>"$work/err" || no "the daily check stopped: $(tail -3 "$work/err")"; }
# under <status>: the brief's lines under that status.
under() { awk -v s="**$1**" '$0 == s { on = 1; next } on && /^(\*\*|#)/ { exit } on && NF' "$work/brief"; }
listed() { under "$1" | grep -qxF -- "- $2" || no "\"$2\" isn't under $1. That part says: $(under "$1" | tr '\n' ';')"; }

a_draft_is_in_progress() {
  check
  listed "In progress" "agent-hub, Draft one"
  if under "Review ready" | grep -q "Draft one"; then no "the draft is under Review ready"; fi
}

an_epics_stories_move_together() {
  check
  listed "Review ready" "agent-hub, Epic one"
  listed "Review ready" "agent-hub, Epic two"
}

when_github_refuses_a_read_the_brief_says_so() {
  local refuse
  for refuse in '/repos/me/agent-hub/pulls\?state=closed' '/repos/me/agent-hub/pulls/11/files' '/repos/me/agent-hub/contents/docs/requirements/stories.md' \
    '/repos/me/agent-hub/compare/' '/repos/me/agent-hub/contents/.*epic-two' '/repos/me/agent-hub'; do
    echo "$refuse" >"$work/refuse"
    check
    grep -q "^- \*\*agent-hub\*\*: couldn't read its stories" "$work/brief" || no "refused $refuse, and the brief doesn't say so"
    sed -n '/^### Stories/,$p' "$work/brief" | grep -E '^- agent-hub,|^- agent-hub:|agent-hub [0-9]' && no "refused $refuse, and it still lists agent-hub's stories"
    listed "Ready to build" "zebra, Zebra story"
  done
  rm "$work/refuse"
}

one_set_of_rules() {
  local status name title
  check
  rm -f "$work/cards.json"
  (cd "$hub" && GH_TOKEN=x PROJECT_BOARD_TOKEN=x python3 .github/scripts/board-sync.py --out "$work/sync.md") >"$work/err" 2>&1 || no "the board sync stopped: $(tail -3 "$work/err")"
  # Every story on the board is in the brief under the same status. Backlog is only counted, and an old Done drops off.
  jq -r 'to_entries[] | "\(.value)\t\(.key)"' "$work/cards.json" >"$work/cards"
  [ "$(wc -l <"$work/cards")" = 18 ] || no "the board has $(wc -l <"$work/cards") stories, not 18"
  while IFS=$'\t' read -r status title; do
    name="${title#*: }"
    case "$status:$name" in
      Backlog:*) grep -q "stories: agent-hub 1\." "$work/brief" || no "the brief doesn't count agent-hub's one Backlog story" ;;
      Done:"Just merged") grep -qE '^- agent-hub, Just merged \([0-9-]{10}\)$' "$work/brief" || no "Just merged isn't in the done list" ;;
      Done:*) if grep -q ", $name" "$work/brief"; then no "$name was done long ago and is still in the brief"; fi ;;
      *:"Late "*) ;; # four in one status: the brief only counts them (checked just below)
      *) under "$status" | grep -q ", $name\$" || no "the board says $name is $status, and the brief doesn't" ;;
    esac
  done <"$work/cards"
  # And the brief names no story the board doesn't: Backlog's and the old Done's aside, the counts match.
  for status in Planning "Ready to build" "In progress" "Review ready"; do
    [ "$(under "$status" | awk '/: [0-9]+ stories, next is/ { sub(/.*: /, ""); n += $1; next } { n++ } END { print n + 0 }')" = "$(grep -c "^$status" "$work/cards")" ] || no "$status holds other stories in the brief than on the board"
  done
  # And each status is really there, so the comparison isn't of two empty lists.
  for status in Planning Backlog "Ready to build" "In progress" "Review ready" Done; do
    grep -q "^$status" "$work/cards" || no "no made-up story is $status"
  done
}

projects_come_from_dans_table_in_my_order() {
  local order
  check
  order="$(sed -n '/^### Planned today/,/^### Stories/p' "$work/brief" | sed -nE 's/^\*\*([^*]+)\*\*: plan in \[([^]]+)\].*/\1=\2/p' | tr '\n' ' ')"
  [ "$order" = "agent-hub=priorities.md zebra=docs/STATUS.md apple=README.md late=README.md " ] || no "the projects came as: $order"
  [ "$(under "Ready to build" | grep -E 'zebra|apple|late' | tr '\n' ' ')" = "- zebra, Zebra story - apple, Apple story - late: 4 stories, next is Late 1 " ] ||
    no "the stories came as: $(under "Ready to build" | tr '\n' ' ')"
  # Taking a project out means changing only the table.
  cp "$hub/agents/project-manager.md" "$work/table"
  sed -i '/me\/apple/d' "$hub/agents/project-manager.md"
  check
  if grep -q apple "$work/brief"; then no "apple is out of the table and still in the brief"; fi
  # An empty table is a mistake, not a quiet morning.
  sed -i '/`me\//d' "$hub/agents/project-manager.md"
  if (cd "$hub" && PATH="$work/bin:$PATH" bash .github/scripts/project-check.sh) >/dev/null 2>&1; then no "no projects in the table, and the check is green"; fi
  cp "$work/table" "$hub/agents/project-manager.md"
}

the_brief_says_what_isnt_set_up() {
  local line='AGENT_HUB_UPDATE_TOKEN'
  check UPDATE_TOKEN_SET=false
  [ "$(grep -c "$line" "$work/brief")" = 1 ] || no "it says it $(grep -c "$line" "$work/brief") times, not once"
  grep "$line" "$work/brief" | grep -qi "updates to other repos aren't set up" || no "the line doesn't say updates aren't set up"
  check UPDATE_TOKEN_SET=true
  if grep -q "$line" "$work/brief"; then no "the secret is there and the line still shows"; fi
  # The workflow tells the script whether the secret is there, never what it is.
  grep -qF "UPDATE_TOKEN_SET: \${{ secrets.AGENT_HUB_UPDATE_TOKEN != '' }}" .github/workflows/daily-project-check.yml || no "the workflow doesn't pass it on"
}

merged_branches_still_there_are_named() {
  # PR 12 merged yesterday and PR 13 40 days ago. 100 other branches come first, so it's on the second page. So is PR 12.
  left() { jq -nc --arg s "$1" --argjson p "$2" '[range(100) | {name: "other-\(.)", commit: {sha: "x"}, protected: false}] + [{name: "feature/just-merged", commit: {sha: $s}, protected: $p}, {name: "main", commit: {sha: "sha21"}, protected: false}, {name: "feature/old-merge", commit: {sha: "sha13"}, protected: false}]' >"$work/leftover.json"; }
  part() { sed -n '/^### Merged branches still there/,/^### Done/p' "$work/brief"; }
  check
  [ -z "$(part)" ] || no "nothing is left and it says: $(part)"
  left sha12 false; check
  part | grep -qF -- '- **agent-hub**: `feature/just-merged` ([#12](https://github.com/x/pull/12)). Tick **Automatically delete head branches** in [its settings](https://github.com/me/agent-hub/settings)' || no "the branch isn't named: $(part)"
  part | grep -qF 'https://github.com/me/agent-hub/branches' || no "no link to delete it"
  if part | grep -qE 'old-merge|other-|zebra|`main`'; then no "it names one it shouldn't: $(part)"; fi
  left newer false; check; [ -z "$(part)" ] || no "a branch with a newer commit is named"
  left sha12 true; check; [ -z "$(part)" ] || no "a protected branch is named"
  # A name can't write its own Markdown.
  echo '[{"name": "feature/a`@you", "commit": {"sha": "sha22"}, "protected": false}]' >"$work/leftover.json"; check
  part | grep -qF '`feature/a??you` ([#22]' || no "an odd name went in raw: $(part)"
  rm "$work/leftover.json"
  echo '/repos/me/zebra/branches' >"$work/refuse"; check; rm "$work/refuse"
  part | grep -qF -- "- **zebra**: couldn't read its branches" || no "an unread repo looks clean: $(part)"
}

# retire-usage-alerts.feature
no_usage_alert_runs_start() {
  local f
  for f in .github/workflows/usage-alerts.yml .github/scripts/usage-check.sh .github/usage-alerts.json; do
    [ ! -e "$root/$f" ] || no "$f is still there"
  done
  if grep -rlE 'usage-check|usage-alerts' "$root/.github"; then no "something in .github still names them (above)"; fi
}

the_daily_project_check_still_passes() {
  check
  if grep -qiE 'GitHub minutes|usage check' "$work/brief"; then no "the report still has a minutes line: $(grep -iE 'minutes|usage' "$work/brief" | head -3)"; fi
  grep -qF 'GH_TOKEN: ${{ secrets.PROJECT_CHECK_TOKEN || github.token }}' "$root/.github/workflows/daily-project-check.yml" || no "the daily check doesn't read with the Project Check token any more"
}

the_morning_brief_stops_asking_for_minutes() {
  if sed '/^## Changelog/,$d' "$root/agents/project-manager.md" | grep -niE 'GitHub minutes|usage-alert|usage-check|usage check'; then
    no "Dan's rulebook still asks for them (above)"
  fi
}

for scenario in merged_branches_still_there_are_named a_draft_is_in_progress an_epics_stories_move_together when_github_refuses_a_read_the_brief_says_so one_set_of_rules \
  projects_come_from_dans_table_in_my_order the_brief_says_what_isnt_set_up no_usage_alert_runs_start the_daily_project_check_still_passes the_morning_brief_stops_asking_for_minutes; do
  if [ -n "${1:-}" ] && [ "$1" != "$scenario" ]; then continue; fi
  bad=0; "$scenario"; result "$scenario"
done
[ "$ran" -gt 0 ] || { echo "No scenario named $1"; exit 2; }
echo "    MANUAL: run the daily check from the Actions tab on the branch -> faster than the 102 seconds of 2026-12-23."
exit "$failed"
