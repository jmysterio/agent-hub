#!/usr/bin/env python3
"""Board sync: keeps the "Agent Hub stories" GitHub Projects board in step with every story and
open pull request in the repos in Dan's "Projects tracked" table (agents/project-manager.md).

- One card per story, titled "<project>: <story>", linking to its .feature file, in the column
  Dan's "Story status" rules give it, with a Flags field from the story's "# Labels:" line.
  In progress, Review ready and Done come from GitHub (the story's build branch and build pull
  request), never from a word in stories.md: a merged build pull request means Done.
- Open pull requests go on as themselves, in Review ready, with their labels in Flags.
  Merged or closed ones move to Done.
- Never deletes a card. A card whose story is gone is listed as missing, for the owner to remove.
- If the board link (.github/project-board.json) or the PROJECT_BOARD_TOKEN secret is missing,
  or the token can't edit the board, it changes nothing and the summary says which one.

Writes a short summary (what moved, what's new, what's Review ready, the board link) to --out
and to the run page. Dan reads it before the morning post.
Used by .github/workflows/project-board.yml. Tests: .github/scripts/test-board-sync.py (offline).
Plain Python, no packages, no Claude.

The daily check (.github/scripts/project-check.sh) asks this script for its projects and story
statuses, so the rules live in one place. Those two modes only read, and never touch the board.

Usage: python3 .github/scripts/board-sync.py [--out board-sync-summary.md]
       python3 .github/scripts/board-sync.py --projects   (one line each: repo, tab, plan file; my order)
       python3 .github/scripts/board-sync.py --stories    (JSON: each project's stories and statuses)
Env: PROJECT_BOARD_TOKEN (edits the board), GH_TOKEN (reads the repos; falls back to the board token).
"""
import http.client
import json
import os
import re
import sys
import urllib.error
import urllib.request
from concurrent.futures import ThreadPoolExecutor
from datetime import datetime, timezone
from zoneinfo import ZoneInfo

STATUSES = ["Planning", "Backlog", "Ready to build", "In progress", "Review ready", "Done"]
STORIES = "docs/requirements/stories.md"
KEY = re.compile(r"^Board key: (\S+)$", re.M)


class ReadError(Exception):
    """A repo or file couldn't be read."""


# ---------- reading the markdown ----------

def parse_projects_table(text):
    """Dan's "Projects tracked" table -> [(project name, "owner/repo")], in table order."""
    return [(name, repo) for name, repo, _ in parse_projects(text)]


def parse_projects(text):
    """The same table -> [(project name, "owner/repo", plan file)]. The plan file is the first
    file named in the last column, or README.md."""
    part = text.split("## Projects tracked", 1)[-1].split("\n## ", 1)[0]
    out = []
    for line in part.splitlines():
        cells = [c.strip() for c in line.strip().strip("|").split("|")]
        if len(cells) < 2 or cells[0] in ("Project", "") or set(cells[0]) <= set("-: "):
            continue
        repo = re.search(r"`([\w.-]+/[\w.-]+)`", cells[1])
        if repo:
            plan_file = re.search(r"`([^`]+)`", cells[-1]) if len(cells) > 2 else None
            out.append((re.sub(r"\s*\(.*\)\s*$", "", cells[0]), repo.group(1),
                        plan_file.group(1) if plan_file else "README.md"))
    return out


def priority_items(priorities):
    """What each priority is about, in order. The priorities are the numbered headings, like
    "### 1. Agent Hub \u2014 Get it stable": the biggest size that has numbers, so numbered steps under one,
    as a list or as smaller headings, aren't priorities. A file with no numbered headings has them as
    numbered lines, like "1. Agent Hub: get it stable". What comes after the first colon, or after a
    spaced dash in a heading, is a remark. Code blocks don't count."""
    lines, fenced = [], False
    for ln in priorities.splitlines():
        if re.match(r"\s*(```|~~~)", ln):
            fenced = not fenced
        elif not fenced:
            lines.append(ln)
    headings = [m for m in (re.match(r"(#{1,6})\s+\d+\.\s+(.*)", ln) for ln in lines) if m]
    if headings:
        top = min(len(m.group(1)) for m in headings)
        return [re.split(r":|\s[\u2014\u2013-]\s", m.group(2), maxsplit=1)[0]
                for m in headings if len(m.group(1)) == top]
    return [ln.split(":", 1)[0] for ln in lines if re.match(r"\d+\. ", ln)]


def in_my_order(projects, priorities):
    """The projects in priorities.md order. An item is about what it names (priority_items): a project
    mentioned further on, or in a line under the item, isn't placed there. Then its place in that
    part. Projects no item is about come last, in table order."""
    lines = priority_items(priorities)

    def place(project):
        name, repo = project[:2]
        names = "|".join(re.escape(n) for n in (repo, repo.split("/")[1], name))
        for i, line in enumerate(lines):
            m = re.search(rf"(?<![\w-])(?:{names})(?![\w-])", line, re.I)
            if m:
                return i, m.start()
        return len(lines), 0

    return sorted(projects, key=place)


def parse_story_rows(text):
    """A stories.md table -> [{story, file, status, updated}], in row order. Files starting with _ are examples."""
    rows = []
    for line in (text or "").splitlines():
        cells = [c.strip() for c in line.strip().strip("|").split("|")]
        if not line.strip().startswith("|") or len(cells) < 5:
            continue
        story, _, path, status = cells[:4]
        if story == "Story" or set(story) <= set("-: ") or "/_" in path or not path:
            continue
        rows.append({"story": story, "file": path, "status": status, "updated": cells[4]})
    return rows


def parse_labels(feature_text):
    m = re.search(r"^# Labels:(.*)$", feature_text or "", re.M)
    return [x.strip() for x in m.group(1).split(",") if x.strip()] if m else []


def short_name(path):
    return os.path.basename(path).removesuffix(".feature")


def story_branch(feature_text, path):
    """The branch a story is built on: its # Branch: line names it (every story in an epic names
    the epic's one branch, AGILE-PROCESS.md section 2); otherwise feature/<short-name>."""
    m = re.search(r"^# Branch:.*?\b(feature/[\w.-]+)", feature_text or "", re.M)
    return m.group(1) if m else "feature/" + short_name(path)


def card_body(repo, ref, path):
    return (f"Story file: [{path}](https://github.com/{repo}/blob/{ref}/{path})\n\n"
            f"Kept by the board sync (.github/scripts/board-sync.py). Don't edit the line below.\n"
            f"Board key: {repo}:{path}")


# ---------- working out each story's status (agents/project-manager.md, "Story status") ----------
# The row in stories.md only says Backlog (or nothing). Everything after Ready to build comes from GitHub:
#   Done          - a build pull request from the story's branch merged into a release branch or main
#   Review ready  - a build pull request from the story's branch is open and not a draft
#   In progress   - the story's branch has build work on it and no pull request yet, or only a draft
# The story's branch is the one its # Branch: line names (an epic's stories share the epic's branch),
# else feature/<short-name>.
# A build pull request changes something outside docs/requirements/, so a pull request that only
# writes or updates the story never counts. (Not the "user story" label: docs-only builds carry it too.)
# Old rows from before 2026-12-17 may still say In progress, Building, Review ready or Done. Nobody
# writes those words any more, so on main they can only mean the build already merged: they count as Done.

REQ = "docs/requirements/"
OLD_WORDS = ("In progress", "Building", "Review ready", "Done")


def into_release_or_main(pr):
    return pr["base_ref"] == "main" or pr["base_ref"].startswith("release/")


def is_build_pr(pr, repo, gh):
    if not into_release_or_main(pr):
        return False
    return any(not f.startswith(REQ) for f in gh.pr_files(repo, pr["number"]))


def has_build_work(repo, gh, base, branch, path):
    """The branch changes something besides story-writing: a file outside docs/requirements/,
    or an edit to the story's own .feature file (Jesse's start step sets its # Status: line)."""
    return any(not f.startswith(REQ) or (f == path and st == "modified")
               for f, st in gh.compare_files(repo, base, branch))


def collect(project, repo, gh):
    """Read one repo. Returns (story cards, pull request cards). Raises ReadError."""
    branches = gh.branches(repo)
    releases = sorted(b for b in branches if b.startswith("release/"))
    main_ref = "main" if "main" in branches else (releases[-1] if releases else None)
    release = releases[-1] if releases and releases[-1] != main_ref else None
    prs = gh.open_prs(repo)
    merged = gh.merged_prs(repo)
    rows_cache = {}

    def rows(ref):
        if ref not in rows_cache:
            rows_cache[ref] = {r["file"]: r for r in parse_story_rows(gh.file(repo, ref, STORIES))}
        return rows_cache[ref]

    main = rows(main_ref) if main_ref else {}
    cards = []
    for path, row in main.items():
        word = row["status"]
        branch = story_branch(gh.file(repo, main_ref, path), path)
        ref, merged_on = main_ref, ""
        merged_build = next((p for p in merged if p["head_ref"] == branch and is_build_pr(p, repo, gh)), None)
        open_build = next((p for p in prs if p["head_ref"] == branch and is_build_pr(p, repo, gh)), None)
        # A draft isn't ready for my review yet: it's still In progress (draft-until-ready.feature).
        draft_build = open_build if open_build and open_build.get("draft") else None
        open_build = None if draft_build else open_build
        if merged_build:
            status, merged_on = "Done", merged_build.get("merged_on", "")
        elif word == "Backlog":
            status = "Backlog"
        elif open_build:
            status, ref = "Review ready", open_build["head_sha"]
        elif draft_build:
            status, ref = "In progress", draft_build["head_sha"]
        elif branch in branches and has_build_work(repo, gh, release or main_ref, branch, path):
            status, ref = "In progress", branch
        elif word in OLD_WORDS:
            status, merged_on = "Done", row["updated"]
        else:
            status = "Ready to build"
        cards.append(dict(story_card(project, repo, row, status, ref, gh), merged_on=merged_on))
    # Planning: on the open release branch or in an open pull request, but not on main yet.
    seen = set(main)
    for ref in ([release] if release else []) + [p["head_sha"] for p in prs]:
        for path, row in rows(ref).items():
            if path not in seen:
                seen.add(path)
                cards.append(story_card(project, repo, row, "Planning", ref, gh))
    # Links use branch names, not commit ids, so they stay readable.
    names = {p["head_sha"]: p["head_ref"] for p in prs}
    for c in cards:
        c["body"] = card_body(repo, names.get(c["ref"], c["ref"]), c["file"])
    pr_cards = [{"kind": "pr", "key": p["url"], "node_id": p["node_id"], "title": f"{project}: #{p['number']} {p['title']}",
                 "status": "Review ready", "flags": ", ".join(p["labels"])} for p in prs]
    return cards, pr_cards


def story_card(project, repo, row, status, ref, gh):
    return {"kind": "draft", "key": f"{repo}:{row['file']}", "title": f"{project}: {row['story']}",
            "story": row["story"], "file": row["file"], "ref": ref, "status": status,
            "flags": ", ".join(parse_labels(gh.file(repo, ref, row["file"])))}


def story_report(projects, gh):
    """Every project's stories for the daily check, read side by side because each read is a wait.
    A repo that couldn't be read says so and lists none."""
    def one(project):
        name, repo, _ = project
        try:
            cards, _ = collect(name, repo, gh)
        except ReadError as e:
            print(f"::warning::couldn't read {repo}: {e}", file=sys.stderr)
            return {"repo": repo, "read": False, "stories": []}
        return {"repo": repo, "read": True, "stories": [
            {"story": c["story"], "status": c["status"], "merged_on": c.get("merged_on", "")} for c in cards]}

    with ThreadPoolExecutor() as pool:
        return list(pool.map(one, projects))


# ---------- comparing with the board ----------

def item_key(item):
    if item["kind"] == "pr":
        return item.get("pr_url")
    m = KEY.search(item.get("body") or "")
    return m.group(1) if m else None


def plan(wanted, board_items, unread_repos):
    """What to change. Nothing here deletes: cards with no story are only listed as missing."""
    on_board = {}
    for item in board_items:
        k = item_key(item)
        if k and k not in on_board:
            on_board[k] = item
    new, moved, edits, missing = [], [], [], []
    for card in wanted:
        item = on_board.get(card["key"])
        if item is None:
            new.append(card)
            continue
        if item.get("status") != card["status"]:
            moved.append((item, card, item.get("status") or "no column"))
        if card["kind"] == "draft" and (item.get("title") != card["title"] or item.get("body") != card["body"]):
            edits.append(("draft", item, card))
        if (item.get("flags") or "") != card["flags"]:
            edits.append(("flags", item, card))
    wanted_keys = {c["key"] for c in wanted}
    for item in board_items:
        k = item_key(item)
        if not k or k in wanted_keys:
            continue
        if item["kind"] == "pr":
            if item.get("pr_state") in ("MERGED", "CLOSED") and item.get("status") != "Done":
                card = {"kind": "pr", "key": k, "title": f"{item.get('title') or 'Pull request'} ({k})", "status": "Done"}
                moved.append((item, card, item.get("status") or "no column"))
            continue
        if any(k.startswith(r + ":") for r in unread_repos):
            continue  # its repo couldn't be read today, so we can't say it's gone
        missing.append(item.get("title") or k)
    return new, moved, edits, missing


def flags_skipped(project):
    """True when the board's only Flags is a GitHub issue field, which the sync can't set."""
    return bool(project["fields"].get("Flags", {}).get("issue"))


def apply(board, project, new, moved, edits):
    opts = project["fields"]["Status"]["options"]
    flags = None if flags_skipped(project) else project["fields"]["Flags"]["id"]
    for card in new:
        if card["kind"] == "pr":
            item_id = board.add_pr(card["node_id"], card["key"])
        else:
            item_id = board.add_draft(card["title"], card["body"])
        board.set_status(item_id, opts[card["status"]])
        if card["flags"] and flags:
            board.set_text(item_id, flags, card["flags"])
    for item, card, _ in moved:
        board.set_status(item["id"], opts[card["status"]])
    for what, item, card in edits:
        if what == "draft":
            board.update_draft(item["draft_id"], card["title"], card["body"])
        elif flags:
            board.set_text(item["id"], flags, card["flags"])


# ---------- the whole run ----------

def setup_problems(config, token):
    out = []
    if not config.get("board_number"):
        out.append("the board link (board_number in .github/project-board.json is empty)")
    if not token:
        out.append("the PROJECT_BOARD_TOKEN secret")
    return out


def board_problems(project, number):
    if project is None:
        return [f"the board: couldn't find board {number} for this owner (or PROJECT_BOARD_TOKEN can't see it)"]
    out = []
    if not project["can_edit"]:
        out.append("edit rights: PROJECT_BOARD_TOKEN can't edit the board (it needs the project scope)")
    status = project["fields"].get("Status")
    if status and status.get("issue"):
        out.append("the board's own Status field: the only Status it has is a GitHub issue field, which the sync can't set")
    lacking = [s for s in STATUSES if not status or s not in status["options"]]
    if lacking:
        out.append("Status columns on the board: " + ", ".join(lacking))
    flags = project["fields"].get("Flags")
    if flags and flags.get("issue"):
        pass  # a GitHub issue field: the sync can't set it, so it goes on without Flags and says so
    elif not flags:
        out.append("a text field named Flags on the board")
    elif flags.get("type", "TEXT") != "TEXT":
        out.append("the Flags field as a text field (it's " + str(flags.get("type")).lower().replace("_", " ") + " now)")
    return out


def nothing_changed(now, problems):
    return (f"## Board sync, {now}\n\nNothing changed. Missing: " + "; ".join(problems) + ".\n\n"
            "The owner adds what's missing (agents/project-manager.md, \"Project board\"), then runs "
            "the sync again from the Actions tab.\n")


def sync(config, token, projects, gh, open_board, now):
    """Returns (summary markdown, exit code)."""
    problems = setup_problems(config, token)
    if problems:
        return nothing_changed(now, problems), 0
    board = open_board(config["owner"], config["board_number"], token)
    project = board.load()
    problems = board_problems(project, config["board_number"])
    if problems:
        return nothing_changed(now, problems), 0
    wanted, unread = [], []
    for name, repo in projects:
        try:
            cards, pr_cards = collect(name, repo, gh)
        except ReadError as e:
            unread.append(repo)
            print(f"::warning::couldn't read {repo}: {e}", file=sys.stderr)
            continue
        wanted += cards + pr_cards
    new, moved, edits, missing = plan(wanted, project["items"], unread)
    apply(board, project, new, moved, edits)
    text = summary(now, project["url"], new, moved, missing, unread, wanted)
    if flags_skipped(project):
        text += ("\nFlags left empty: the board's Flags is a GitHub issue field, which the sync can't set. "
                 "Every other change was made.\n")
    return text, 0


def summary(now, url, new, moved, missing, unread, wanted):
    out = [f"## Board sync, {now}", "", f"Board: {url}", ""]
    if moved:
        out += ["**Moved**", ""] + [f"- {c['title']}: {old} -> {c['status']}" for _, c, old in moved] + [""]
    if new:
        out += ["**New**", ""] + [f"- {c['title']} ({c['status']})" for c in new] + [""]
    if not moved and not new:
        out += ["No cards moved and none are new since the last sync.", ""]
    ready = [c for c in wanted if c["status"] == "Review ready"]
    out += ["**Review ready** (waits on you)", ""]
    out += [f"- {c['title']}" + (f" ({c['key']})" if c["kind"] == "pr" else "") for c in ready] or ["- None."]
    out.append("")
    if missing:
        out += ["**Missing** (card left on the board, its story is gone; remove it yourself)", ""]
        out += [f"- {t}" for t in missing] + [""]
    if unread:
        out += ["**Couldn't read** (their cards were left as they are): " + ", ".join(unread), ""]
    return "\n".join(out)


# ---------- the GitHub layer (the tests replace these with fixtures) ----------

API = os.environ.get("GITHUB_API_URL") or "https://api.github.com"
# What a read can fail with: refused, unreachable, timed out, cut off halfway, or not the JSON we asked for.
READ_ERRORS = (OSError, http.client.HTTPException, ValueError)


def request(url, token, data=None):
    req = urllib.request.Request(url, data=json.dumps(data).encode() if data is not None else None,
                                 headers={"Authorization": f"Bearer {token}", "Accept": "application/vnd.github+json",
                                          "User-Agent": "agent-hub-board-sync"})
    with urllib.request.urlopen(req, timeout=30) as resp:
        link = resp.headers.get("Link", "")
        return json.load(resp), link


def eastern_day(when):
    """GitHub's UTC time as my date: "2026-12-24T03:00:00Z" -> "2026-12-23"."""
    if not when:
        return ""
    return datetime.fromisoformat(when.replace("Z", "+00:00")).astimezone(ZoneInfo("America/New_York")).strftime("%Y-%m-%d")


class GitHub:
    """Read-only REST calls for the repos."""

    def __init__(self, token):
        self.token = token
        self._merged, self._files, self._texts = {}, {}, {}

    def _all(self, url):
        out = []
        while url:
            try:
                page, link = request(url, self.token)
            except READ_ERRORS as e:
                raise ReadError(f"{url}: {e}") from e
            out += page
            m = re.search(r'<([^>]+)>;\s*rel="next"', link)
            url = m.group(1) if m else None
        return out

    def branches(self, repo):
        return [b["name"] for b in self._all(f"{API}/repos/{repo}/branches?per_page=100")]

    @staticmethod
    def _pr(p):
        return {"number": p["number"], "title": p["title"], "url": p["html_url"], "node_id": p["node_id"],
                "head_ref": p["head"]["ref"], "head_sha": p["head"]["sha"], "base_ref": p["base"]["ref"],
                "labels": [lb["name"] for lb in p["labels"]], "draft": p.get("draft", False),
                "merged_on": eastern_day(p.get("merged_at"))}

    def open_prs(self, repo):
        return [self._pr(p) for p in self._all(f"{API}/repos/{repo}/pulls?state=open&per_page=100")]

    def merged_prs(self, repo):
        """Closed pull requests that were merged (a pull request closed without merging never counts)."""
        if repo not in self._merged:
            self._merged[repo] = [self._pr(p) for p in self._all(f"{API}/repos/{repo}/pulls?state=closed&per_page=100")
                                  if p.get("merged_at")]
        return self._merged[repo]

    def pr_files(self, repo, number):
        key = (repo, number)
        if key not in self._files:
            self._files[key] = [f["filename"] for f in self._all(f"{API}/repos/{repo}/pulls/{number}/files?per_page=100")]
        return self._files[key]

    def compare_files(self, repo, base, head):
        """[(file, status)] for what head changes since it split from base."""
        q = urllib.request.quote
        try:
            page, _ = request(f"{API}/repos/{repo}/compare/{q(base, safe='')}...{q(head, safe='')}", self.token)
        except READ_ERRORS as e:
            raise ReadError(f"compare {base}...{head} in {repo}: {e}") from e
        return [(f["filename"], f["status"]) for f in page.get("files", [])]

    def file(self, repo, ref, path):
        """The file's text, or None when it isn't there. Each one is read once."""
        key = (repo, ref, path)
        if key not in self._texts:
            self._texts[key] = self._read_file(repo, ref, path)
        return self._texts[key]

    def _read_file(self, repo, ref, path):
        url = f"{API}/repos/{repo}/contents/{path}?ref={urllib.request.quote(ref, safe='')}"
        req = urllib.request.Request(url, headers={"Authorization": f"Bearer {self.token}",
                                                   "Accept": "application/vnd.github.raw+json",
                                                   "User-Agent": "agent-hub-board-sync"})
        try:
            with urllib.request.urlopen(req, timeout=30) as resp:
                return resp.read().decode("utf-8")
        except urllib.error.HTTPError as e:
            if e.code == 404:
                return None
            raise ReadError(f"{repo} {path}@{ref}: {e}") from e
        except READ_ERRORS as e:
            raise ReadError(f"{repo} {path}@{ref}: {e}") from e


ITEM_FIELDS = """id
  status: fieldValueByName(name: "Status") { ... on ProjectV2ItemFieldSingleSelectValue { name } }
  flags: fieldValueByName(name: "Flags") { ... on ProjectV2ItemFieldTextValue { text } }
  content { __typename
    ... on DraftIssue { id title body }
    ... on PullRequest { url state title } }"""

LOAD = """query($login: String!, $number: Int!, $cursor: String) {
  user(login: $login) { projectV2(number: $number) { id url title viewerCanUpdate
    fields(first: 50) { nodes {
      ... on ProjectV2FieldCommon { id name dataType }
      ... on ProjectV2SingleSelectField { options { id name } } } }
    items(first: 100, after: $cursor) { pageInfo { hasNextPage endCursor } nodes { %s } } } } }""" % ITEM_FIELDS


class Board:
    """The Projects v2 board, through GraphQL with PROJECT_BOARD_TOKEN."""

    def __init__(self, owner, number, token):
        self.owner, self.number, self.token = owner, number, token
        self.id = self.status_field = None
        self.seen = ""

    def gql(self, query, **variables):
        try:
            data, _ = request(f"{API}/graphql", self.token, {"query": query, "variables": variables})
        except urllib.error.HTTPError as e:
            if e.code in (401, 403):
                return {"errors": [{"type": "FORBIDDEN", "message": str(e)}]}
            raise
        return data

    def load(self):
        items, cursor, project = [], None, None
        while True:
            data = self.gql(LOAD, login=self.owner, number=int(self.number), cursor=cursor)
            project = ((data.get("data") or {}).get("user") or {}).get("projectV2")
            if project is None:
                return None
            for node in project["items"]["nodes"]:
                items.append(to_item(node))
            page = project["items"]["pageInfo"]
            if not page["hasNextPage"]:
                break
            cursor = page["endCursor"]
        self.id = project["id"]
        issue_ids = self.issue_field_ids()
        fields = pick_fields(project["fields"]["nodes"], issue_ids)
        self.seen = ", ".join(f'{f["name"]} ({str(f.get("dataType") or "?").lower()}'
                              + (", issue field" if f["id"] in issue_ids else "") + ")"
                              for f in project["fields"]["nodes"] if "name" in f)
        self.status_field = fields.get("Status", {}).get("id")
        return {"id": project["id"], "url": project["url"], "title": project["title"],
                "can_edit": project["viewerCanUpdate"], "fields": fields, "items": items}

    def issue_field_ids(self):
        """Ids of the board's fields that are GitHub issue fields (shared fields the board shows but
        doesn't own), which updateProjectV2ItemFieldValue refuses. Only some field types can say,
        so each query asks for fewer types; empty when GitHub can't say at all."""
        for types in (("ProjectV2Field", "ProjectV2SingleSelectField"), ("ProjectV2Field",)):
            parts = " ".join("... on %s { id isIssueField }" % t for t in types)
            q = ("query($login: String!, $number: Int!) { user(login: $login) { projectV2(number: $number) {"
                 " fields(first: 50) { nodes { %s } } } } }" % parts)
            data = self.gql(q, login=self.owner, number=int(self.number))
            if data.get("errors"):
                continue
            project = ((data.get("data") or {}).get("user") or {}).get("projectV2") or {}
            return {f["id"] for f in project.get("fields", {}).get("nodes", []) if f.get("isIssueField")}
        return set()

    def mutate(self, query, **variables):
        data = self.gql(query, **variables)
        if data.get("errors"):
            raise RuntimeError(f"board change failed: {data['errors']}. Fields the board has: {self.seen or 'unknown'}")
        return data["data"]

    def add_draft(self, title, body):
        q = """mutation($p: ID!, $t: String!, $b: String!) {
          addProjectV2DraftIssue(input: {projectId: $p, title: $t, body: $b}) { projectItem { id } } }"""
        return self.mutate(q, p=self.id, t=title, b=body)["addProjectV2DraftIssue"]["projectItem"]["id"]

    def add_pr(self, node_id, url):
        q = """mutation($p: ID!, $c: ID!) {
          addProjectV2ItemById(input: {projectId: $p, contentId: $c}) { item { id } } }"""
        return self.mutate(q, p=self.id, c=node_id)["addProjectV2ItemById"]["item"]["id"]

    def update_draft(self, draft_id, title, body):
        q = """mutation($d: ID!, $t: String!, $b: String!) {
          updateProjectV2DraftIssue(input: {draftIssueId: $d, title: $t, body: $b}) { draftIssue { id } } }"""
        self.mutate(q, d=draft_id, t=title, b=body)

    def set_status(self, item_id, option_id):
        q = """mutation($p: ID!, $i: ID!, $f: ID!, $o: String!) {
          updateProjectV2ItemFieldValue(input: {projectId: $p, itemId: $i, fieldId: $f,
            value: {singleSelectOptionId: $o}}) { projectV2Item { id } } }"""
        self.mutate(q, p=self.id, i=item_id, f=self.status_field, o=option_id)

    def set_text(self, item_id, field_id, text):
        q = """mutation($p: ID!, $i: ID!, $f: ID!, $t: String!) {
          updateProjectV2ItemFieldValue(input: {projectId: $p, itemId: $i, fieldId: $f,
            value: {text: $t}}) { projectV2Item { id } } }"""
        self.mutate(q, p=self.id, i=item_id, f=field_id, t=text)


def pick_fields(nodes, issue_ids):
    """The board's fields by name. When a name belongs both to the board's own field and to an issue
    field, the board's own one is used, because only it can be set by the sync. A field that is only
    an issue field is kept, marked "issue", so the setup check can say so."""
    fields = {}
    for f in nodes:
        if "name" not in f:
            continue
        entry = {"id": f["id"], "type": f.get("dataType"), "issue": f["id"] in issue_ids,
                 "options": {o["name"]: o["id"] for o in f.get("options") or []}}
        if f["name"] in fields and entry["issue"] and not fields[f["name"]]["issue"]:
            continue
        fields[f["name"]] = entry
    return fields


def to_item(node):
    content = node.get("content") or {}
    kind = {"DraftIssue": "draft", "PullRequest": "pr"}.get(content.get("__typename"), "other")
    return {"id": node["id"], "kind": kind, "status": (node.get("status") or {}).get("name"),
            "flags": (node.get("flags") or {}).get("text") or "", "title": content.get("title"),
            "body": content.get("body"), "draft_id": content.get("id") if kind == "draft" else None,
            "pr_url": content.get("url"), "pr_state": content.get("state")}


def open_board(owner, number, token):
    return Board(owner, number, token)


def main(argv):
    out = "board-sync-summary.md"
    if "--out" in argv:
        out = argv[argv.index("--out") + 1]
    root = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
    with open(os.path.join(root, ".github", "project-board.json"), encoding="utf-8") as f:
        config = json.load(f)
    with open(os.path.join(root, "agents", "project-manager.md"), encoding="utf-8") as f:
        tracked = parse_projects(f.read())
    if "--projects" in argv or "--stories" in argv:
        with open(os.path.join(root, "priorities.md"), encoding="utf-8") as f:
            tracked = in_my_order(tracked, f.read())
        if "--projects" in argv:
            print("\n".join(f"{repo}\t{plan_file}" for _, repo, plan_file in tracked))
        else:
            print(json.dumps(story_report(tracked, GitHub(os.environ.get("GH_TOKEN", "")))))
        return 0
    projects = [(name, repo) for name, repo, _ in tracked]
    token = os.environ.get("PROJECT_BOARD_TOKEN", "")
    gh = GitHub(os.environ.get("GH_TOKEN") or token)
    now = datetime.now(timezone.utc).strftime("%Y-%m-%d %H:%M UTC")
    try:
        text, code = sync(config, token, projects, gh, open_board, now)
    except Exception as e:  # noqa: BLE001 - say so in the summary, then fail the run
        text, code = f"## Board sync, {now}\n\nThe sync stopped partway: {type(e).__name__}: {e}\n", 1
    if text.startswith(f"## Board sync, {now}\n\nNothing changed"):
        print("::warning::Board sync changed nothing: setup is missing. See the run summary.")
    with open(out, "w", encoding="utf-8") as f:
        f.write(text)
    if os.environ.get("GITHUB_STEP_SUMMARY"):
        with open(os.environ["GITHUB_STEP_SUMMARY"], "a", encoding="utf-8") as f:
            f.write(text)
    print(text)
    return code


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
