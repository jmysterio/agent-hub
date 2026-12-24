#!/usr/bin/env python3
"""Launch check: is every security rule and attack settled before anyone but me uses an app?

Reads an app's docs/security-check.md and says "Ready to launch" or "Not ready", with why.
The rules and attacks come from guides/security.md, so adding one there reopens every old check.

    python3 scripts/launch-check.py --new "<app>" <app folder>/docs/security-check.md   start a blank check
    python3 scripts/launch-check.py <app folder>/docs/security-check.md                 read a filled-in one

Exit code: 0 ready, 1 not ready, 2 it couldn't read a file. It never edits a check that exists.
Standard library only, no internet. Story: docs/requirements/features/security-launch-check.feature
"""
import argparse
import datetime
import re
import sys
from itertools import dropwhile, takewhile
from pathlib import Path

CLEARED = ("pass", "doesn't apply")
OPEN = ("fail", "can't test until there's a server")  # only my written yes covers these


def sections(text):
    """[(heading, [lines])] for each "## " section, in order."""
    out = [("", [])]
    for line in text.splitlines():
        if line.startswith("## "):
            out.append((line[3:].strip(), []))
        else:
            out[-1][1].append(line)
    return out


def cells(line):
    """The cells of a table row, or [] when the line isn't one. An escaped \\| stays in its cell."""
    if not line.strip().startswith("|"):
        return []
    return [c.replace("\\|", "|").strip() for c in re.split(r"(?<!\\)\|", line.strip())[1:-1]]


def plain(word):
    return word.replace("\u2019", "'").strip().lower()


def rows_shown(lines):
    """Every row under a table's heading and dashes that GitHub shows, however it's typed."""
    after = list(dropwhile(lambda x: not re.match(r"[\s|:-]*---", x), lines))[1:]
    table = list(takewhile(str.strip, after))
    return table + [x for x in after[len(table):] if x.lstrip().startswith("|")]


def policy(page):
    """[("Rule", "1", "Data"), ...] then every attack, in the page's order. One it can't number is an error, never skipped."""
    items = []
    for heading, lines in sections(page.read_text(encoding="utf-8-sig")):
        if re.fullmatch(r"The \w+ rules", heading):
            kind, found = "Rule", [(x, re.match(r"### (\d+)\. (.+?)\s*$", x)) for x in lines if x.lstrip().startswith("### ")]
        elif re.fullmatch(r"The \w+ attacks", heading):
            kind, found = "Attack", [(x, re.match(r"\| (\d+) \| (.+?) \|", x)) for x in rows_shown(lines)]
        else:
            continue
        for line, match in found:
            if not match:
                raise ValueError(f"can't read the number on this line of {page}: {line}")
            items.append((kind, *match.groups()))
    return items


def blank(app, items):
    def table(kind):
        return "\n".join([f"| # | {kind} | Result | Proof |", "|---|---|---|---|"] +
                         [f"| {n} | {name} |  |  |" for k, n, name in items if k == kind])
    return f"""# Security check: {app}

Vera (security) fills this in before anyone but me uses the app. The rules, the attacks and the four result words are in Agent Hub's `guides/security.md`.

Commit checked: <full SHA>

## Rules

{table("Rule")}

## Attacks

{table("Attack")}

## Risks I accepted

Only I accept a risk. Each row has the date, the rule or attack (like "Attack 7") and my words, exactly as I said them.

| Date | What | My words |
|---|---|---|
"""


def is_date(text):
    try:
        return bool(re.fullmatch(r"\d{4}-\d{2}-\d{2}", text)) and bool(datetime.date.fromisoformat(text))
    except ValueError:
        return False


def judge(items, text):
    """(what's not settled, what I accepted), each a list of lines."""
    text = re.sub(r"<!--.*?(-->|\Z)", "", text, flags=re.S)  # GitHub hides these, so they never count
    rows, accepted, problems, risks = {}, {}, [], []
    for heading, lines in sections(text):
        table = [c for c in map(cells, lines) if c]
        if heading in ("Rules", "Attacks"):
            for c in table:
                if c[0].isdigit():
                    rows.setdefault((heading[:-1], c[0]), []).append((c + ["", "", ""])[1:4])
        elif heading == "Risks I accepted":
            for c in table:
                date, what, words = (c + ["", "", ""])[:3]
                m = re.fullmatch(r"(rule|attack) (\d+)", what, re.I)
                if m:
                    accepted[(m.group(1).capitalize(), m.group(2))] = (date, words)

    if not re.search(r"^Commit checked: [0-9a-f]{40}\s*$", text, re.M):
        problems.append('"Commit checked:" has no full SHA, so nobody knows which version was checked')
    for kind, number, name in items:
        label, found = f"{kind} {number}, {name}", rows.get((kind, number), [])
        if len(found) != 1:
            problems.append(f"{label}: " + ("listed twice" if found else "no row, so it was never checked"))
            continue
        row_name, raw, proof = found[0]
        result = plain(raw)
        if row_name != name:
            problems.append(f'{label}: the row is named "{row_name}", so its result may be for something else')
        elif not result:
            problems.append(f"{label}: no result yet")
        elif result not in CLEARED + OPEN:
            problems.append(f"{label}: \"{raw}\" isn't one of the four results")
        elif not proof:
            problems.append(f"{label}: no proof")
        elif result in OPEN:
            date, words = accepted.get((kind, number), (None, None))
            if date is None:
                problems.append(f"{label}: {result} ({proof})")
            elif not is_date(date) or not words:
                missing = " and ".join(["no date"] * (not is_date(date)) + ["no words of mine"] * (not words))
                problems.append(f"{label}: {result}, and the accepted risk has {missing}")
            else:
                risks.append(f"{label}: {result} ({proof}), accepted {date}: {words}")
    return problems, risks


def main():
    sys.stdout.reconfigure(encoding="utf-8")
    ap = argparse.ArgumentParser(description="Is every security rule and attack settled?")
    ap.add_argument("check", type=Path, help="the app's docs/security-check.md")
    ap.add_argument("--new", metavar="APP", help="start a blank check for this app")
    ap.add_argument("--rules", type=Path, default=Path(__file__).resolve().parent.parent / "guides" / "security.md")
    args = ap.parse_args()
    try:
        items = policy(args.rules)
        if not {"Rule", "Attack"} <= {kind for kind, _, _ in items}:
            raise ValueError(f"no rules or no attacks found in {args.rules}")
        if args.new:
            args.check.parent.mkdir(parents=True, exist_ok=True)
            with open(args.check, "x", encoding="utf-8") as f:  # "x": never write over a check
                f.write(blank(args.new, items))
            print(f"Started {args.check}: {len(items)} rows to fill in.")
            return 0
        text = args.check.read_text(encoding="utf-8-sig")
    except (OSError, ValueError) as e:
        print(f"Can't tell: {e}", file=sys.stderr)
        return 2
    problems, risks = judge(items, text)
    print("Not ready" if problems else "Ready to launch")
    for line in problems:
        print(f"- {line}")
    if risks:
        print(f"{len(risks)} accepted risk{'s' * (len(risks) > 1)}:")
        for line in risks:
            print(f"- {line}")
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
