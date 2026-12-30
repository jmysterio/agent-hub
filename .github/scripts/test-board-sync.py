#!/usr/bin/env python3
"""Tests for board-sync.py, one per scenario in docs/requirements/features/project-board.feature.

Runs offline: the repos and the board are small fixtures held in memory (FakeGitHub, FakeBoard),
and the real sync code runs against them. Nothing here talks to GitHub.
Prints PASS or FAIL per scenario, and MANUAL: lines for what only the real board can show.
Run: python3 .github/scripts/test-board-sync.py   (exits 1 if any scenario fails)
"""
import importlib.util
import os
import re
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
SCRIPT = os.path.join(HERE, "board-sync.py")


def load_sync():
    sys.dont_write_bytecode = True  # no __pycache__ folder left in the repo
    spec = importlib.util.spec_from_file_location("board_sync", SCRIPT)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


# ---------- fixtures ----------

HEADER = "| Story | Epic | File | Status | Updated |\n|---|---|---|---|---|\n"
F = "docs/requirements/features/"


def stories_md(*rows):
    """rows: (story, short name, status)"""
    return "# Stories\n\n" + HEADER + "".join(
        f"| {s} | Epic | {F}{short}.feature | {st} | 2026-12-15 |\n" for s, short, st in rows)


def feature(labels=None):
    head = "# Status: approved 2026-12-15\n"
    if labels:
        head += f"# Labels: {labels}\n"
    return head + "Feature: x\n"


MAIN_ROWS = [
    ("Parked one", "parked", "Backlog"),
    ("Shipped one", "shipped", "Done"),          # an old row word from before 2026-12-17
    ("Old one", "old", "In progress"),           # built and released under another branch name
    ("Fresh one", "fresh", ""),
    ("Busy one", "busy", ""),
    ("Waiting one", "waiting", ""),
    ("Merged one", "merged", "Review ready"),    # the 2026-12-17 miss: the row still says Review ready
    ("Story-only one", "story-only", ""),
]


def pr(number, head, base="release/2026-12-15", labels=(), title="Build"):
    return {"number": number, "title": title, "url": f"https://github.com/me/app/pull/{number}",
            "node_id": f"PR_{number}", "head_ref": head, "base_ref": base, "labels": list(labels),
            "draft": False}


def app_repo():
    """A repo with one story in every status (Planning lives only on the release branch).
    In progress, Review ready and Done come from branches and pull requests, not from the rows."""
    main = {"docs/requirements/stories.md": stories_md(*MAIN_ROWS)}
    for _, short, _ in MAIN_ROWS:
        main[F + short + ".feature"] = feature()
    main[F + "fresh.feature"] = feature("needs-approval, visual-change")
    release = dict(main)
    release["docs/requirements/stories.md"] = stories_md(*MAIN_ROWS, ("Idea one", "idea", ""))
    release[F + "idea.feature"] = feature()
    return {
        "branches": {"main": main, "release/2026-12-15": release, "feature/busy": dict(main),
                     "feature/waiting": dict(main), "feature/fresh": dict(main), "feature/merged": dict(main),
                     "feature/story-only": dict(main)},
        "prs": [dict(pr(7, "feature/waiting", labels=["visual-change"]), title="Build the waiting one")],
        "merged": [pr(5, "feature/merged", labels=["user story"]),  # docs-only builds carry the label too
                   # Pull requests that only wrote or updated a story never make it Done.
                   pr(3, "feature/story-only", labels=["user story"]),
                   pr(4, "feature/story-only")],
        "files": {7: ["src/waiting.js", F + "waiting.feature"], 5: ["src/merged.js"],
                  3: [F + "story-only.feature", "docs/requirements/stories.md"],
                  4: ["docs/requirements/stories.md"]},
        # What each branch changes since it split from the release branch.
        "compare": {"feature/busy": [(F + "busy.feature", "modified"), ("src/busy.js", "added")],
                    # An old story-writing branch: it only added the story. Still Ready to build.
                    "feature/fresh": [(F + "fresh.feature", "added"), ("docs/requirements/stories.md", "modified")]},
    }


def tracked():
    return [("My App", "me/app")]


class FakeGitHub:
    def __init__(self, repos):
        self.repos = repos

    def _repo(self, repo):
        r = self.repos.get(repo)
        if r is None or r.get("unreadable"):
            raise self.sync.ReadError(f"can't read {repo}")
        return r

    def branches(self, repo):
        return list(self._repo(repo)["branches"])

    def file(self, repo, ref, path):
        return self._repo(repo)["branches"].get(ref, {}).get(path)

    def open_prs(self, repo):
        return [dict(p, head_sha=p["head_ref"]) for p in self._repo(repo)["prs"]]

    def merged_prs(self, repo):
        return [dict(p, head_sha=p["head_ref"]) for p in self._repo(repo).get("merged", [])]

    def pr_files(self, repo, number):
        return self._repo(repo).get("files", {}).get(number, ["src/app.js"])

    def compare_files(self, repo, base, head):
        return self._repo(repo).get("compare", {}).get(head, [])


STATUSES = ["Planning", "Backlog", "Ready to build", "In progress", "Review ready", "Done"]


class FakeBoard:
    """An in-memory board. Records every change it's asked to make; has no way to delete."""

    def __init__(self, items=None, can_edit=True, statuses=STATUSES, flags=True, exists=True):
        self.items = items if items is not None else []
        self.can_edit, self.statuses, self.flags, self.exists = can_edit, statuses, flags, exists
        self.calls = []
        self.n = 0

    def load(self):
        self.calls.append("load")
        if not self.exists:
            return None
        fields = {"Status": {"id": "F_status", "options": {s: "O_" + s for s in self.statuses}}}
        if self.flags:
            fields["Flags"] = {"id": "F_flags", "type": "TEXT" if self.flags is True else self.flags}
        return {"id": "P1", "url": "https://github.com/users/me/projects/1", "title": "Agent Hub stories",
                "can_edit": self.can_edit, "fields": fields,
                "items": [dict(i) for i in self.items]}

    def _new(self, **kw):
        self.n += 1
        item = {"id": f"I{self.n}", "status": None, "flags": "", **kw}
        self.items.append(item)
        return item["id"]

    def _get(self, item_id):
        return next(i for i in self.items if i["id"] == item_id)

    def add_draft(self, title, body):
        self.calls.append(("add_draft", title))
        return self._new(kind="draft", draft_id=f"D{self.n + 1}", title=title, body=body)

    def add_pr(self, node_id, url):
        self.calls.append(("add_pr", node_id))
        return self._new(kind="pr", pr_url=url, pr_state="OPEN", title="")

    def update_draft(self, draft_id, title, body):
        self.calls.append(("update_draft", title))
        item = next(i for i in self.items if i.get("draft_id") == draft_id)
        item["title"], item["body"] = title, body

    def set_status(self, item_id, option_id):
        self.calls.append(("set_status", item_id, option_id))
        self._get(item_id)["status"] = option_id[2:]

    def set_text(self, item_id, field_id, text):
        self.calls.append(("set_text", item_id, text))
        self._get(item_id)["flags"] = text

    def writes(self):
        return [c for c in self.calls if c != "load"]


CONFIG = {"owner": "me", "board_number": 1, "board_title": "Agent Hub stories"}


def run_sync(sync, repos, board, config=CONFIG, token="t0ken", projects=None):
    gh = FakeGitHub(repos)
    gh.sync = sync
    return sync.sync(config, token, projects or tracked(), gh, lambda owner, number, tok: board,
                     now="2026-12-16 10:15 UTC")


def card(board, title):
    found = [i for i in board.items if i.get("title") == title]
    return found


# ---------- scenarios ----------

def every_story_has_one_card_in_the_right_column(sync):
    board = FakeBoard()
    summary, code = run_sync(sync, {"me/app": app_repo()}, board)
    assert code == 0, summary
    want = {"Parked one": "Backlog", "Shipped one": "Done", "Fresh one": "Ready to build",
            "Busy one": "In progress", "Waiting one": "Review ready", "Merged one": "Done",
            "Story-only one": "Ready to build", "Old one": "Done", "Idea one": "Planning"}
    for story, status in want.items():
        found = card(board, f"My App: {story}")
        assert len(found) == 1, f"{story}: {len(found)} cards"
        assert found[0]["status"] == status, f"{story}: {found[0]['status']} != {status}"
        short = story.split()[0].lower()
        assert re.search(r"\]\(https://github\.com/me/app/blob/[^)]+/docs/requirements/features/"
                         + short + r"\.feature\)", found[0]["body"]), found[0]["body"]
    # The Planning story links to the release branch it lives on.
    assert "/blob/release/2026-12-15/" in card(board, "My App: Idea one")[0]["body"]
    # A second run adds nothing: still exactly one card each.
    before = len(board.items)
    board.calls.clear()
    run_sync(sync, {"me/app": app_repo()}, board)
    assert len(board.items) == before, "second run added cards"
    assert not board.writes(), f"second run changed {board.writes()}"
    # Dan's real "Projects tracked" table can be read: every row is a project with its repo.
    with open(os.path.join(ROOT, "agents/project-manager.md"), encoding="utf-8") as f:
        text = f.read()
    table = sync.parse_projects_table(text)
    part = text.split("## Projects tracked", 1)[1].split("\n## ", 1)[0]
    assert len(table) == len(re.findall(r"^\|", part, re.M)) - 2, table
    assert ("Portfolio Producer", "jmysterio/jmysterio.github.io") in table, table


def open_prs_are_on_the_board_in_review_ready_with_labels(sync):
    repo = app_repo()
    repo["prs"].append({"number": 9, "title": "Draft work", "url": "https://github.com/me/app/pull/9",
                        "node_id": "PR_9", "head_ref": "feature/other", "draft": True,
                        "labels": ["needs-approval", "visual-change", "sensitive-change", "urgent"]})
    board = FakeBoard()
    summary, code = run_sync(sync, {"me/app": repo}, board)
    assert code == 0, summary
    prs = {i["pr_url"]: i for i in board.items if i["kind"] == "pr"}
    assert set(prs) == {"https://github.com/me/app/pull/7", "https://github.com/me/app/pull/9"}, prs
    for p in prs.values():
        assert p["status"] == "Review ready", p
    assert prs["https://github.com/me/app/pull/9"]["flags"] == \
        "needs-approval, visual-change, sensitive-change, urgent"
    assert prs["https://github.com/me/app/pull/7"]["flags"] == "visual-change"


def labels_on_story_cards(sync):
    board = FakeBoard()
    run_sync(sync, {"me/app": app_repo()}, board)
    assert card(board, "My App: Fresh one")[0]["flags"] == "needs-approval, visual-change"
    assert card(board, "My App: Busy one")[0]["flags"] == ""
    assert sync.parse_labels("# Status: draft\n# Labels: urgent ,  sensitive-change\nFeature: x\n") == \
        ["urgent", "sensitive-change"]


def cards_move_when_status_changes_and_closed_prs_go_to_done(sync):
    board = FakeBoard()
    repo = app_repo()
    run_sync(sync, {"me/app": repo}, board)
    # The PR card for #7 is on the board; now it merges, and "Fresh one" starts being built.
    pr7 = next(i for i in board.items if i.get("pr_url", "").endswith("/pull/7"))
    pr7["pr_state"] = "MERGED"
    repo["merged"].append(repo["prs"].pop())
    repo["compare"]["feature/fresh"].append(("src/fresh.js", "added"))
    summary, code = run_sync(sync, {"me/app": repo}, board)
    assert code == 0, summary
    assert card(board, "My App: Fresh one")[0]["status"] == "In progress"
    assert pr7["status"] == "Done", pr7
    assert "My App: Fresh one: Ready to build -> In progress" in summary, summary
    assert "pull/7" in summary and "-> Done" in summary, summary
    # Nobody touched the Waiting one's row: its merged build pull request alone makes it Done.
    assert card(board, "My App: Waiting one")[0]["status"] == "Done"
    assert "My App: Waiting one: Review ready -> Done" in summary, summary


def done_comes_from_the_merged_pull_request(sync):
    repo = app_repo()
    board = FakeBoard()
    run_sync(sync, {"me/app": repo}, board)
    # A row word never makes a story In progress or Review ready any more: the branch does.
    repo["compare"]["feature/fresh"].append(("src/fresh.js", "added"))
    repo["branches"]["main"]["docs/requirements/stories.md"] = stories_md(
        *[(s, sh, "Review ready" if sh == "fresh" else st) for s, sh, st in MAIN_ROWS])
    summary, code = run_sync(sync, {"me/app": repo}, board)
    assert code == 0, summary
    assert card(board, "My App: Fresh one")[0]["status"] == "In progress", summary
    repo["compare"]["feature/fresh"].pop()
    repo["branches"]["main"]["docs/requirements/stories.md"] = stories_md(*MAIN_ROWS)
    # A build merged straight into main counts too; one into any other branch doesn't.
    repo["merged"].append(pr(11, "feature/fresh", base="feature/other"))
    repo["files"][11] = ["src/fresh.js"]
    run_sync(sync, {"me/app": repo}, board)
    assert card(board, "My App: Fresh one")[0]["status"] == "Ready to build"
    repo["merged"].append(pr(12, "feature/fresh", base="main"))
    repo["files"][12] = ["src/fresh.js"]
    run_sync(sync, {"me/app": repo}, board)
    assert card(board, "My App: Fresh one")[0]["status"] == "Done"
    # Nothing in the sync writes to a repo: it only reads them.
    with open(SCRIPT, encoding="utf-8") as f:
        code_text = f.read().split("class GitHub", 1)[1].split("class Board", 1)[0]
    assert "data=" not in code_text and "method=" not in code_text, "the repo reader writes"


def nothing_is_deleted_missing_cards_listed(sync):
    gone = {"id": "OLD", "kind": "draft", "draft_id": "DOLD", "title": "My App: Gone one",
            "body": sync.card_body("me/app", "main", F + "gone.feature"), "status": "Ready to build",
            "flags": ""}
    other = {"id": "OTH", "kind": "draft", "draft_id": "DOTH", "title": "Other: kept",
             "body": sync.card_body("me/other", "main", F + "kept.feature"), "status": "Backlog",
             "flags": ""}
    mine = {"id": "MINE", "kind": "draft", "draft_id": "DMINE", "title": "A note I typed",
            "body": "no key here", "status": None, "flags": ""}
    board = FakeBoard(items=[gone, other, mine])
    repos = {"me/app": app_repo(), "me/other": {"unreadable": True}}
    summary, code = run_sync(sync, repos, board, projects=[("My App", "me/app"), ("Other", "me/other")])
    assert code == 0, summary
    ids = {i["id"] for i in board.items}
    assert {"OLD", "OTH", "MINE"} <= ids
    touched = {c[1] for c in board.writes() if c[0] in ("set_status", "set_text")}
    assert not touched & {"OLD", "OTH", "MINE"}, touched
    assert "Missing" in summary and "My App: Gone one" in summary, summary
    assert "Other: kept" not in summary.split("Missing", 1)[1].split("\n\n")[0], \
        "a card from a repo that couldn't be read was listed as missing"
    assert "Couldn't read" in summary and "me/other" in summary, summary
    assert "A note I typed" not in summary


def brief_reports_changes_only(sync):
    board = FakeBoard()
    repo = app_repo()
    run_sync(sync, {"me/app": repo}, board)
    repo["branches"]["main"]["docs/requirements/stories.md"] = stories_md(
        *[(s, sh, "Backlog" if sh == "fresh" else st) for s, sh, st in MAIN_ROWS])
    summary, code = run_sync(sync, {"me/app": repo}, board)
    assert code == 0, summary
    assert "https://github.com/users/me/projects/1" in summary, summary
    assert "My App: Fresh one: Ready to build -> Backlog" in summary, summary
    rr = summary.split("Review ready", 1)[1]
    assert "Waiting one" in rr and "pull/7" in rr, summary
    for quiet in ("Parked one", "Shipped one", "Busy one", "Idea one", "Merged one"):
        assert quiet not in summary, f"{quiet} unchanged but named in the summary"
    with open(os.path.join(ROOT, "agents/project-manager.md"), encoding="utf-8") as f:
        dan = f.read()
    section = dan.split("## Project board", 1)[1].split("\n## ", 1)[0]
    for must in ("board-sync-summary", "`.github/workflows/project-board.yml`", "`.github/scripts/board-sync.py`"):
        assert must in section, f"Dan's Project board section doesn't name {must}"


def cron_minutes(path):
    with open(path, encoding="utf-8") as f:
        text = f.read()
    m = re.search(r'cron:\s*"(\d+) (\d+) \* \* \*"', text)
    assert m, f"no daily cron in {path}"
    return int(m.group(2)) * 60 + int(m.group(1)), text


def sync_runs_before_the_brief(sync):
    board_at, board_yml = cron_minutes(os.path.join(ROOT, ".github/workflows/project-board.yml"))
    check_at, _ = cron_minutes(os.path.join(ROOT, ".github/workflows/daily-project-check.yml"))
    assert board_at < check_at, "board sync doesn't start before the daily check"
    # Dan's own morning session starts at 5:45 AM Eastern (10:45 UTC in winter): give the sync 30 minutes.
    assert board_at <= 10 * 60 + 45 - 30, "board sync starts less than 30 minutes before Dan's 5:45 AM run"
    assert "workflow_dispatch:" in board_yml, "can't be run by hand from the Actions tab"
    assert "secrets.PROJECT_BOARD_TOKEN" in board_yml
    assert re.search(r"permissions:\s*\n\s*contents: read\s*\n(?!\s+\w+:)", board_yml), \
        "workflow should only read contents"
    for line in re.findall(r"uses:\s*(\S+)", board_yml):
        assert re.search(r"@[0-9a-f]{40}$", line), f"action not pinned to a SHA: {line}"


def missing_board_or_token_changes_nothing(sync):
    cases = [
        ("no board link", dict(CONFIG, board_number=None), "t0ken", FakeBoard(), "board link"),
        ("no token", CONFIG, "", FakeBoard(), "PROJECT_BOARD_TOKEN"),
        ("board not found", CONFIG, "t0ken", FakeBoard(exists=False), "couldn't find board 1"),
        ("token can't edit", CONFIG, "t0ken", FakeBoard(can_edit=False), "can't edit the board"),
        ("no Review ready column", CONFIG, "t0ken",
         FakeBoard(statuses=[s for s in STATUSES if s != "Review ready"]), "Review ready"),
        ("no Flags field", CONFIG, "t0ken", FakeBoard(flags=False), "Flags"),
        ("Flags isn't a text field", CONFIG, "t0ken", FakeBoard(flags="SINGLE_SELECT"), "Flags field as a text field"),
    ]
    for name, config, token, board, text in cases:
        summary, code = run_sync(sync, {"me/app": app_repo()}, board, config=config, token=token)
        assert code == 0, f"{name}: exit {code}"
        assert not board.writes(), f"{name}: changed {board.writes()}"
        assert "Nothing changed" in summary and text in summary, f"{name}: {summary}"
    both = run_sync(sync, {}, FakeBoard(), config=dict(CONFIG, board_number=None), token="")[0]
    assert "board link" in both and "PROJECT_BOARD_TOKEN" in both, both
    # The real command, with no token: writes the summary file, exits 0, never reaches the network.
    with tempfile.TemporaryDirectory() as tmp:
        out, step = os.path.join(tmp, "summary.md"), os.path.join(tmp, "step.md")
        env = {k: v for k, v in os.environ.items() if k not in ("PROJECT_BOARD_TOKEN", "GH_TOKEN")}
        env.update(GITHUB_STEP_SUMMARY=step, HTTPS_PROXY="http://127.0.0.1:9", https_proxy="http://127.0.0.1:9")
        run = subprocess.run([sys.executable, SCRIPT, "--out", out], cwd=ROOT, env=env,
                             capture_output=True, text=True, timeout=60)
        assert run.returncode == 0, run.stdout + run.stderr
        for path in (out, step):
            with open(path, encoding="utf-8") as f:
                text = f.read()
            assert "Nothing changed" in text and "PROJECT_BOARD_TOKEN" in text, text


def epic_story_reads_its_epic_branch(sync):
    """epic-one-branch.feature: a story whose # Branch: line names its epic's branch takes its status
    from that branch, not from feature/<short-name>."""
    repo = app_repo()
    main = repo["branches"]["main"]
    main[F + "fresh.feature"] = "# Status: approved 2026-12-18\n# Epic: Big one\n" \
        "# Branch: feature/big-one off the open release branch (the epic's branch)\nFeature: x\n"
    assert sync.story_branch(main[F + "fresh.feature"], F + "fresh.feature") == "feature/big-one"
    assert sync.story_branch(feature(), F + "fresh.feature") == "feature/fresh"
    board = FakeBoard()
    # Build work on feature/fresh no longer counts: the story names the epic's branch.
    repo["compare"]["feature/fresh"].append(("src/fresh.js", "added"))
    run_sync(sync, {"me/app": repo}, board)
    assert card(board, "My App: Fresh one")[0]["status"] == "Ready to build"
    # Build work on the epic's branch makes it In progress.
    repo["branches"]["feature/big-one"] = dict(main)
    repo["compare"]["feature/big-one"] = [("src/big.js", "added")]
    summary, code = run_sync(sync, {"me/app": repo}, board)
    assert code == 0, summary
    assert card(board, "My App: Fresh one")[0]["status"] == "In progress", summary
    # The epic's pull request merging makes it Done.
    repo["merged"].append(pr(21, "feature/big-one"))
    repo["files"][21] = ["src/big.js"]
    run_sync(sync, {"me/app": repo}, board)
    assert card(board, "My App: Fresh one")[0]["status"] == "Done"


def draft_pr_counts_as_in_progress(sync):
    """draft-until-ready.feature: a draft build pull request is In progress; marked ready, Review ready."""
    repo = app_repo()
    repo["prs"][0]["draft"] = True          # the Waiting one's build pull request, still a draft
    board = FakeBoard()
    run_sync(sync, {"me/app": repo}, board)
    assert card(board, "My App: Waiting one")[0]["status"] == "In progress"
    repo["prs"][0]["draft"] = False         # I said yes: marked ready for review
    summary, code = run_sync(sync, {"me/app": repo}, board)
    assert code == 0, summary
    assert card(board, "My App: Waiting one")[0]["status"] == "Review ready", summary


def the_daily_check_gets_my_order_and_my_dates(sync):
    """daily-check-shares-status.feature: what the daily check asks this script for."""
    projects = [("Late", "me/late", "a.md"), ("Pie", "me/apple", "b.md"), ("Hub", "me/hub", "c.md")]
    order = "1. hub-dashboard and me/hub-two aren't on the list, so only PIE counts: `late` is a remark.\n   1. Late\n2. `hub`\nlate\n"
    assert [p[1] for p in sync.in_my_order(projects, order)] == ["me/apple", "me/hub", "me/late"]
    # A merge late in the evening counts for that day, not for the next one in UTC.
    assert sync.eastern_day("2026-12-24T03:00:00Z") == "2026-12-23"
    assert sync.eastern_day(None) == ""
    # An old row that says Done carries the row's own date.
    gh = FakeGitHub({"me/app": app_repo()})
    stories = {s["story"]: s for s in sync.story_report([("My App", "me/app", "README.md")], gh)[0]["stories"]}
    assert stories["Shipped one"]["merged_on"] == "2026-12-15", stories["Shipped one"]


MINE = [("Pie", "me/pie", "a.md"), ("Agent Hub Dashboard", "me/agent-hub-dashboard", "b.md"),
        ("Trip Book", "me/trip-notes", "c.md"), ("Agent Hub", "me/agent-hub", "d.md")]
# The shape of the owner's priorities.md on 2026-12-28. A copy, so no test pins what the real list says.
MY_FILE = """# Priorities

**Last updated:** 2026-12-19

## Active Priorities

### 1. Agent Hub \u2014 Build a dependable development ecosystem
**Repository:** `agent-hub`

Focus on:
- Agents, workflows and pie working together.

**Other repositories: READY**

### 2. Notes app \u2014 Plan its introduction, maybe with pie

1. Pie is a practical use case.
2. Start small.

## Ongoing Strategic Objectives

### 3. Trip Book \u2014 Plan and create

```
### 0. Pie
```

## Operating Principles

1. **Prioritize pie.** Focus.
"""


def order_of(sync, priorities):
    return [p[1].split("/")[1] for p in sync.in_my_order(MINE, priorities)]


def numbered_headings_set_the_order(sync):
    """priorities-read-right.feature. Named by no heading: after the rest, in the table's order."""
    assert order_of(sync, MY_FILE) == ["agent-hub", "trip-notes", "pie", "agent-hub-dashboard"], order_of(sync, MY_FILE)
    both = "## 1. Pie: first\n## 2. `me/agent-hub`\n"
    assert order_of(sync, both)[:2] == ["pie", "agent-hub"]
    assert order_of(sync, both.replace("\n", "\r\n"))[:2] == ["pie", "agent-hub"]


def steps_under_a_heading_dont_count(sync):
    """priorities-read-right.feature: steps as a list, and steps as smaller headings."""
    for steps in ("1. Pie comes in here\n", "#### 1. Pie comes in here\n"):
        text = f"### 1. Agent Hub\n{steps}### 2. Trip Book\n"
        assert order_of(sync, text) == ["agent-hub", "trip-notes", "pie", "agent-hub-dashboard"], (steps, order_of(sync, text))


def the_old_format_still_works(sync):
    """priorities-read-right.feature: numbered lines, and headings with no number."""
    old = "# Priorities\n\n## Now\n\n1. Trip Book: get it stable, then pie\n   1. Agent Hub\n2. **Pie**: next\n"
    assert order_of(sync, old) == ["trip-notes", "pie", "agent-hub-dashboard", "agent-hub"], order_of(sync, old)


def the_boards_own_status_field_wins_over_an_issue_field(sync):
    nodes = [{"id": "F_issue", "name": "Status", "dataType": "SINGLE_SELECT", "options": [{"id": "x", "name": "Open"}]},
             {"id": "F_own", "name": "Status", "dataType": "SINGLE_SELECT", "options": [{"id": "o1", "name": "Backlog"}]},
             {"id": "F_flags", "name": "Flags", "dataType": "TEXT"}]
    for order in (nodes, list(reversed(nodes))):
        fields = sync.pick_fields(order, {"F_issue"})
        assert fields["Status"]["id"] == "F_own", fields
        assert not fields["Status"]["issue"]


def an_issue_field_only_status_is_named_in_the_setup_check(sync):
    fields = sync.pick_fields([{"id": "F_issue", "name": "Status", "dataType": "SINGLE_SELECT",
                                "options": [{"id": "o" + s, "name": s} for s in STATUSES]},
                               {"id": "F_flags", "name": "Flags", "dataType": "TEXT"}], {"F_issue"})
    problems = sync.board_problems({"can_edit": True, "fields": fields}, 1)
    assert any("issue field" in p and "Status" in p for p in problems), problems


def an_issue_field_flags_is_left_empty_and_the_rest_still_syncs(sync):
    project = {"fields": {"Status": {"id": "F_status", "issue": False, "options": {s: "O_" + s for s in STATUSES}},
                          "Flags": {"id": "F_flags", "type": "TEXT", "issue": True}}}
    assert sync.board_problems({"can_edit": True, **project}, 1) == []
    assert sync.flags_skipped(project)
    calls = []

    class Board:
        def add_draft(self, title, body):
            calls.append("add"); return "I1"
        def set_status(self, item_id, option_id):
            calls.append("status")
        def set_text(self, item_id, field_id, text):
            calls.append("text")

    card = {"kind": "draft", "title": "t", "body": "b", "status": "Backlog", "flags": "needs-approval"}
    sync.apply(Board(), project, [card], [], [("flags", {"id": "I9"}, card)])
    assert calls == ["add", "status"], calls


SCENARIOS = [
    ("An issue-field Flags is left empty and the rest still syncs", an_issue_field_flags_is_left_empty_and_the_rest_still_syncs),
    ("The board's own Status field wins over an issue field", the_boards_own_status_field_wins_over_an_issue_field),
    ("An issue-field-only Status is named in the setup check", an_issue_field_only_status_is_named_in_the_setup_check),
    ("Every story has a card in the right column", every_story_has_one_card_in_the_right_column),
    ("Open pull requests are on the board", open_prs_are_on_the_board_in_review_ready_with_labels),
    ("Labels on story cards", labels_on_story_cards),
    ("Cards move when a status changes", cards_move_when_status_changes_and_closed_prs_go_to_done),
    ("Done comes from the merged build pull request", done_comes_from_the_merged_pull_request),
    ("Nothing is deleted", nothing_is_deleted_missing_cards_listed),
    ("The brief reports changes, not the whole board", brief_reports_changes_only),
    ("Sync runs before the brief", sync_runs_before_the_brief),
    ("Missing board or token", missing_board_or_token_changes_nothing),
    ("Epic story reads its epic branch", epic_story_reads_its_epic_branch),
    ("Draft PR counts as In progress", draft_pr_counts_as_in_progress),
    ("The daily check gets my order and my dates", the_daily_check_gets_my_order_and_my_dates),
    ("Numbered headings set the order", numbered_headings_set_the_order),
    ("Steps under a heading don't count", steps_under_a_heading_dont_count),
    ("The old format still works", the_old_format_still_works),
]

MANUAL = [
    "the real board shows the cards in its columns, and a story card's link opens the .feature file",
    "pull request cards show their labels on the real board (GitHub's own Labels field), and Flags too",
    "the scheduled run really finishes before 5:45 AM Eastern (GitHub can start a scheduled run late)",
    "the token reads the private repos' pull requests and can add them to the board",
    "the board is the only home for status once it's live (stories.md keeps its Status column until then)",
]


def main():
    try:
        sync = load_sync()
    except Exception as e:  # noqa: BLE001 - report it as a failure of every scenario
        sync, load_error = None, e
    failed = 0
    for name, test in SCENARIOS:
        try:
            if sync is None:
                raise load_error
            test(sync)
            print(f"PASS {name}")
        except Exception as e:  # noqa: BLE001
            failed += 1
            print(f"FAIL {name}: {type(e).__name__}: {e}")
    for line in MANUAL:
        print(f"MANUAL: {line}")
    print(f"{len(SCENARIOS) - failed} passed, {failed} failed.")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
