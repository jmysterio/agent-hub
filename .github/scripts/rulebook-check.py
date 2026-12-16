#!/usr/bin/env python3
"""Rulebook check: the agents run on markdown files, so catch a mangled one before it merges.

Fails (exit 1) when:
  - a markdown file links to a file in the repo that doesn't exist, or to a heading (#part) that isn't there
  - a rulebook file names an Agent Hub path in backticks (like `agents/release-manager.md`) that doesn't exist
  - a rulebook file named in .github/rulebook.json is missing, or is missing a section its agent needs
  - a rulebook file doesn't start with a '# Title' line (front matter before it, like an agent's model, is fine)

Usage: python3 .github/scripts/rulebook-check.py [repo root]   (default: the current folder)
Plain Python, no packages, no Claude. Links to websites aren't checked.
"""
import fnmatch
import json
import os
import re
import subprocess
import sys

LINK = re.compile(r"!?\[[^\]]*\]\(\s*<?([^)\s>]+)>?(?:\s+\"[^\"]*\")?\s*\)")
HEADING = re.compile(r"^(#{1,6})\s+(.*?)\s*#*\s*$")
FENCE = re.compile(r"^\s*(```|~~~)")
INLINE_CODE = re.compile(r"`[^`]*`")


def md_files(root):
    out = subprocess.run(["git", "-C", root, "ls-files", "-z", "*.md"],
                         capture_output=True, text=True, check=True).stdout
    return sorted(f for f in out.split("\0") if f)


def lines_outside_code(text):
    """Yield (line number, line) for lines that aren't inside a fenced code block, inline code removed."""
    fenced = False
    for n, line in enumerate(text.splitlines(), 1):
        if FENCE.match(line):
            fenced = not fenced
            continue
        if not fenced:
            yield n, INLINE_CODE.sub("", line)


def headings(text):
    return [m.group(2) for _, line in lines_outside_code(text) if (m := HEADING.match(line))]


def slug(heading):
    """GitHub's anchor for a heading: lower case, punctuation dropped, spaces become hyphens."""
    text = re.sub(r"!?\[([^\]]*)\]\([^)]*\)", r"\1", heading)  # keep a link's words
    text = text.lower()
    text = re.sub(r"[^\w\- ]", "", text)
    return text.replace(" ", "-")


def anchors(text):
    seen, out = {}, set()
    for h in headings(text):
        s = slug(h)
        n = seen.get(s, 0)
        out.add(s if n == 0 else f"{s}-{n}")
        seen[s] = n + 1
    return out


def read(root, rel):
    with open(os.path.join(root, rel), encoding="utf-8") as f:
        return f.read()


def check_links(root, files, skip):
    problems = []
    for rel in files:
        if any(rel.startswith(s) for s in skip):
            continue
        text = read(root, rel)
        for n, line in lines_outside_code(text):
            for target in LINK.findall(line):
                if re.match(r"^[a-z][a-z0-9+.-]*:", target, re.I):  # http:, mailto: and the like
                    continue
                path, _, part = target.partition("#")
                if path:
                    dest = os.path.normpath(os.path.join(os.path.dirname(rel), path))
                    if dest.startswith(".."):
                        continue  # points outside this repo; can't check it here
                    full = os.path.join(root, dest)
                    if not os.path.exists(full):
                        problems.append(f"{rel}:{n}: broken link to {target} (no file {dest})")
                        continue
                else:
                    dest, full = rel, os.path.join(root, rel)
                if part and dest.endswith(".md") and os.path.isfile(full):
                    if part.lower() not in anchors(read(root, dest)):
                        problems.append(f"{rel}:{n}: broken link to {target} (no heading #{part} in {dest})")
    return problems


PATH_MENTION = re.compile(r"`([^`\s]+)`")


def check_path_mentions(root, rulebooks, prefixes):
    """Rulebook files name other files in backticks; a renamed or deleted one leaves the agent lost."""
    problems = []
    for rel in rulebooks:
        if not os.path.isfile(os.path.join(root, rel)):
            continue  # check_sections reports the missing file
        fenced = False
        for n, line in enumerate(read(root, rel).splitlines(), 1):
            if FENCE.match(line):
                fenced = not fenced
                continue
            if fenced:
                continue
            for path in PATH_MENTION.findall(line):
                if not any(path.startswith(p) for p in prefixes):
                    continue
                if "<" in path or "YYYY" in path or "*" in path:
                    continue  # a pattern, not a real path
                if not os.path.exists(os.path.join(root, path.rstrip("/"))):
                    problems.append(f"{rel}:{n}: names `{path}`, which doesn't exist")
    return problems


def without_front_matter(text):
    """Agent files start with a '---' block (front matter, the agent's model) before the title. Drop it."""
    lines = text.splitlines(keepends=True)
    if lines and lines[0].strip() == "---":
        for n, line in enumerate(lines[1:], 1):
            if line.strip() == "---":
                return "".join(lines[n + 1:])
    return text


def rulebook_files(files, config):
    """Each rulebook file and the sections it must have."""
    needs = {}
    every = config.get("every_agent_file")
    if every:
        for rel in files:
            if fnmatch.fnmatch(rel, every["glob"]):
                needs.setdefault(rel, []).extend(every["sections"])
    for rel, sections in config.get("files", {}).items():
        needs.setdefault(rel, []).extend(sections)
    return needs


def check_sections(root, needs):
    problems = []
    for rel, sections in sorted(needs.items()):
        if not os.path.isfile(os.path.join(root, rel)):
            problems.append(f"{rel}: missing file (the rulebook check expects it)")
            continue
        text = read(root, rel)
        if not without_front_matter(text).lstrip().startswith("# "):
            problems.append(f"{rel}:1: must start with a '# Title' line (after the front matter, if any)")
        found = [h.lower() for h in headings(text)]
        for section in sections:
            want = section.lower()
            # Matches "## Lessons (newest first...)" and "## 4. Writing stories (Okufre)" too.
            if not any(re.sub(r"^\d+\.\s*", "", h).startswith(want) for h in found):
                problems.append(f"{rel}: missing section \"{section}\"")
    return problems


def main():
    root = sys.argv[1] if len(sys.argv) > 1 else "."
    with open(os.path.join(root, ".github", "rulebook.json"), encoding="utf-8") as f:
        config = json.load(f)
    files = md_files(root)
    problems = check_links(root, files, config.get("link_check_skip", []))
    needs = rulebook_files(files, config)
    problems += check_path_mentions(root, sorted(needs), config.get("path_mention_prefixes", []))
    problems += check_sections(root, needs)
    if problems:
        print("Rulebook check failed:")
        for p in problems:
            print(f"  - {p}")
        print(f"{len(problems)} problem(s). Fix each link or file name, or put the section back, then push again.")
        return 1
    print(f"Rulebook check passed: {len(files)} markdown files, links, named paths and required sections OK.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
