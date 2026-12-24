#!/usr/bin/env python3
"""Build docs/lessons-board.md: how the agents learn from their misses.

Reads the Lessons section of every rulebook in agents/ and the lessons in
guides/playbook.md, then writes a Mermaid flow chart and a table with one
row per agent. Standard library only, no internet. Run from the repo root:

    python3 scripts/lessons-board.py

Story: docs/requirements/features/lessons-board.feature
"""
import re
import sys
from pathlib import Path

# The team, in the order of AGILE-PROCESS.md section 1.
TEAM = [
    ("Dan", "Project Manager"),
    ("Okufre", "Solution Architect"),
    ("Jesse", "Developer"),
    ("Hyma", "QA"),
    ("Marie", "Design"),
    ("Vera", "Security"),
    ("Justin", "Release Manager"),
]

# The learning loop. The README shows the same chart under "### 5. Lessons board".
CHART = """flowchart TD
  W["⚠️ Something goes wrong<br/>(a check fails, a retry, a rejected pull request, a process miss)"] --> L["✍️ The agent writes a lesson<br/>(dated, in its rulebook or the playbook)"]
  L --> D["☀️ Dan reads it in the morning post<br/>(and flags repeats)"]
  D --> R["🗓️ Saturday review<br/>trims the lessons, lasting ones become rules"]
  R -. "fewer repeats" .-> W

  classDef me fill:#fde68a,stroke:#b45309,color:#111
  class R me"""

# "### 2026-12-16: Title" (a dash in place of the colon also counts).
LESSON = re.compile(r"^### (\d{4}-\d{2}-\d{2})\s*[:\-–]\s*(.+?)\s*$")
# A title ending with "(repeat)", in any case, counts as a repeat.
REPEAT = re.compile(r"\(repeat\)\W*$", re.I)


def lessons_in(path):
    """(date, title) for each dated lesson under the file's "## Lessons" heading."""
    found, on, fence = [], False, False
    for line in path.read_text(encoding="utf-8").splitlines():
        if line.lstrip().startswith("```"):
            fence = not fence  # headings inside a code sample don't count
            continue
        if fence:
            continue
        if line.startswith("## "):
            on = line.startswith("## Lessons")
            continue
        m = LESSON.match(line) if on else None
        if m:
            found.append((m.group(1), m.group(2)))
    return found


def agent_name(path):
    m = re.search(r"^Name: (\S+)", path.read_text(encoding="utf-8"), re.M)
    return m.group(1) if m else None


def collect(root):
    per = {name: [] for name, _ in TEAM}
    for f in sorted((root / "agents").glob("*.md")):
        name = agent_name(f)
        if name in per:
            per[name].extend(lessons_in(f))
    unsigned = []
    playbook = root / "guides" / "playbook.md"
    if playbook.exists():
        for date, title in lessons_in(playbook):
            # A playbook lesson belongs to the agent whose name starts its title.
            name = next((n for n in per if re.match(rf"{n}\b", title)), None)
            if name:
                per[name].append((date, title))
            else:
                unsigned.append(date)
    return per, unsigned


def board(per, unsigned):
    dates = [d for lessons in per.values() for d, _ in lessons] + unsigned
    newest = max(dates) if dates else "none yet"
    rows = []
    for name, role in TEAM:
        lessons = per[name]
        repeats = sum(1 for _, t in lessons if REPEAT.search(t))
        last = max(d for d, _ in lessons) if lessons else "none yet"
        if repeats:
            rows.append(f"| **{name}** | {role} | {len(lessons)} | **{repeats}** ⟲ | {last} |")
        else:
            rows.append(f"| {name} | {role} | {len(lessons)} | 0 | {last} |")
    return "\n".join([
        "# Lessons board",
        "",
        "How the agents learn from their misses. Built by `python3 scripts/lessons-board.py` "
        f"from the Lessons in `agents/` and `guides/playbook.md`; newest lesson: {newest}. "
        "Justin runs it when he closes out a release (`agents/release-manager.md`, job 5).",
        "",
        "```mermaid",
        CHART,
        "```",
        "",
        "A lesson whose title ends with \"(repeat)\" counts under Repeats, and its row is marked ⟲.",
        "",
        "| Agent | Role | Lessons | Repeats | Newest lesson |",
        "|---|---|---|---|---|",
        *rows,
        "",
        f"Not signed: {len(unsigned)} (playbook lessons that don't start with an agent's name).",
        "",
    ])


def main():
    root = Path.cwd()
    if not (root / "agents").is_dir():
        sys.exit("Run from the repo root: no agents/ folder here.")
    per, unsigned = collect(root)
    out = root / "docs" / "lessons-board.md"
    out.parent.mkdir(parents=True, exist_ok=True)
    text = board(per, unsigned)
    if not out.exists() or out.read_text(encoding="utf-8") != text:
        out.write_text(text, encoding="utf-8")
        print(f"Wrote {out.relative_to(root)}: commit it.")
    else:
        print(f"No change: {out.relative_to(root)} is already current.")


if __name__ == "__main__":
    main()
