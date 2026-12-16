#!/usr/bin/env python3
"""Model check: each agent runs on the model I set for it, and never on Fable.

Every agents/*.md file starts with front matter like this, before its "# Title" line:

    ---
    model: sonnet
    model_note: 'Opus only on a story Okufre marked "# Hard: yes"'
    ---

"model" is the family name only (opus, sonnet or haiku), with no version number.
"model_note" says when another model is allowed, in plain words.
The expected models live in one small table: .github/models.json.

Fails (exit 1), naming the file and line, when:
  - an agent file has no front matter, or no "model:" line in it
  - the model isn't the one in the table for that agent, or has a version number
  - model_note names a model the table doesn't allow for that agent
  - the word "fable" appears anywhere in the front matter (any case, whole word only)
  - an agent file isn't in the table, or a file in the table is gone

Usage: python3 .github/scripts/model-check.py [repo root]   (default: the current folder)
Plain Python, no packages, no Claude.
"""
import glob
import json
import os
import re
import sys


def front_matter(lines):
    """Return [(line number, line)] between the opening and closing '---', or None if there's none."""
    if not lines or lines[0].strip() != "---":
        return None
    out = []
    for n, line in enumerate(lines[1:], 2):
        if line.strip() == "---":
            return out
        out.append((n, line))
    return None  # never closed


def value(raw):
    raw = raw.strip()
    if len(raw) >= 2 and raw[0] == raw[-1] and raw[0] in "'\"":
        return raw[1:-1]
    return raw


def check_file(root, rel, want, families, never):
    problems = []
    with open(os.path.join(root, rel), encoding="utf-8") as f:
        lines = f.read().splitlines()
    block = front_matter(lines)
    if block is None:
        return [f"{rel}:1: no front matter at the top (a '---' block with a 'model:' line, then '---')"]
    keys = {}
    for n, line in block:
        for bad in never:
            if re.search(r"\b" + re.escape(bad) + r"\b", line, re.IGNORECASE):
                problems.append(f"{rel}:{n}: names {bad.capitalize()}, which no agent ever uses")
        m = re.match(r"^([A-Za-z_]+)\s*:\s*(.*)$", line)
        if m:
            keys[m.group(1)] = (n, value(m.group(2)))
    if "model" not in keys:
        problems.append(f"{rel}:1: front matter has no 'model:' line")
        return problems
    n, model = keys["model"]
    who = want.get("name", rel)
    if model.lower() not in families:
        problems.append(f"{rel}:{n}: model is '{model}': use a family name only ({', '.join(families)}), no version number")
    elif model.lower() != want["model"]:
        problems.append(f"{rel}:{n}: model is {model}, but {who} uses {want['model']} (.github/models.json)")
    if "model_note" in keys:
        n, note = keys["model_note"]
        allowed = {want["model"], *want.get("also", [])}
        for fam in families:
            if re.search(rf"\b{fam}\b", note, re.I) and fam not in allowed:
                problems.append(f"{rel}:{n}: model_note names {fam}, which {who} never uses (.github/models.json)")
    return problems


def main():
    root = sys.argv[1] if len(sys.argv) > 1 else "."
    with open(os.path.join(root, ".github", "models.json"), encoding="utf-8") as f:
        table = json.load(f)
    families = [x.lower() for x in table["families"]]
    never = [x.lower() for x in table.get("never", [])]
    agents = table["agents"]
    problems = []
    found = sorted(os.path.relpath(p, root).replace(os.sep, "/") for p in glob.glob(os.path.join(root, "agents", "*.md")))
    for rel in found:
        if rel not in agents:
            problems.append(f"{rel}:1: no model set for this agent in .github/models.json")
            continue
        problems += check_file(root, rel, agents[rel], families, never)
    for rel in sorted(agents):
        if rel not in found:
            problems.append(f".github/models.json: lists {rel}, which doesn't exist")
    if problems:
        print("Model check failed:")
        for p in problems:
            print(f"  - {p}")
        print(f"{len(problems)} problem(s). Set each agent's model in its front matter to the one in .github/models.json.")
        return 1
    print(f"Model check passed: {len(found)} agent files, each on its set model, none on Fable.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
