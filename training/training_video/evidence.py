"""Checks each claim against the exact text in git. Files are read from commits, never from the working folder."""
from __future__ import annotations

import hashlib
import re
import subprocess
from collections import Counter
from pathlib import Path, PurePosixPath

from .config import Config, UserError, check_schema, read_json
from .contract import Finding, error
from .theme import load_theme, token_drift

DEFINES = r"(?:function|const|let|var|class|interface|type|enum|def|fn|struct|trait|mod)"


def load_evidence(path: Path) -> dict:
    evidence = read_json(path)
    check_schema(evidence, "evidence", str(path))
    return evidence


def _squeeze(text: str) -> str:
    return " ".join(text.split())


def fingerprint(excerpt: str) -> str:
    return hashlib.sha256(_squeeze(excerpt).encode("utf-8")).hexdigest()


def git_bytes(clone: Path, *args: str) -> bytes | None:
    """What git printed, or None if it said no."""
    done = subprocess.run(["git", "-C", str(clone), *args], capture_output=True, stdin=subprocess.DEVNULL)
    return done.stdout if done.returncode == 0 else None


def git(clone: Path, *args: str) -> str | None:
    printed = git_bytes(clone, *args)
    return None if printed is None else printed.decode("utf-8", errors="replace")


def clone_of(repo: str, cfg: Config) -> Path:
    clone = cfg.sources[repo]
    if git(clone, "rev-parse", "--git-dir") is None:
        raise UserError(f'{repo} isn\'t on this computer. Get it with: git clone https://github.com/{cfg.github[repo]} "{clone}"')
    return clone


def default_branch(clone: Path) -> str:
    """The clone's copy of the main branch, like origin/main."""
    named = git(clone, "symbolic-ref", "--short", "refs/remotes/origin/HEAD")
    for branch in ([named.strip()] if named else []) + ["origin/main", "origin/master"]:
        if git(clone, "rev-parse", "--verify", "-q", f"{branch}^{{commit}}"):
            return branch
    raise UserError(f'{clone} has no main branch from GitHub. Run: git -C "{clone}" fetch origin')


def fetch_main(clone: Path) -> bool:
    """Get GitHub's newest main, whatever branches the clone follows. False if GitHub can't be reached."""
    head = git(clone, "ls-remote", "--symref", "origin", "HEAD")
    named = re.match(r"ref: refs/heads/(\S+)\s+HEAD", head or "")
    if not named:
        return False
    branch = named[1]
    return (git(clone, "fetch", "--quiet", "origin", f"+refs/heads/{branch}:refs/remotes/origin/{branch}") is not None
            and git(clone, "symbolic-ref", "refs/remotes/origin/HEAD", f"refs/remotes/origin/{branch}") is not None)


def need_commit(repo: str, commit: str, cfg: Config) -> Path:
    """The clone, once it surely holds that commit."""
    clone = clone_of(repo, cfg)
    if git(clone, "cat-file", "-e", f"{commit}^{{commit}}") is None:
        raise UserError(f"{repo} doesn't have commit {commit[:7]} yet. Run: git -C \"{clone}\" fetch origin")
    return clone


def is_outside(path: str) -> bool:
    return path.startswith("/") or "\\" in path or ":" in path or ".." in PurePosixPath(path).parts


def _section(text: str, heading: str) -> str | None:
    """The text from a Markdown heading to the next one of its level or higher."""
    level, lines = 0, []
    for line in text.splitlines():
        match = re.match(r"(#{1,6})\s+(.*?)\s*#*\s*$", line)
        if match and level and len(match[1]) <= level:
            break
        if match and not level and match[2] == heading:
            level = len(match[1])
        if level:
            lines.append(line)
    return "\n".join(lines) if level else None


def _anchored(text: str, anchor: dict) -> str | None:
    """The part of a file the anchor points at, or None if there's no such part."""
    kind, value = anchor["type"], anchor["value"]
    if kind == "heading":
        return _section(text, value)
    if kind == "lines":
        match = re.fullmatch(r"(\d+)-(\d+)", value)
        return "\n".join(text.splitlines()[int(match[1]) - 1:int(match[2])]) if match and int(match[1]) else None
    pattern = rf'"{re.escape(value)}"\s*:' if kind == "key" else rf"\b{DEFINES}\s+{re.escape(value)}\b"
    return text if re.search(pattern, text) else None


def _problem(text: str | None, claim: dict) -> str | None:
    """Why this version of the file doesn't back the claim, or None if it does."""
    if text is None:
        return f"{claim['path']} isn't in that commit."
    anchor = claim["anchor"]
    part = _anchored(text, anchor)
    if part is None:
        return f"{claim['path']} has no {anchor['type']} {anchor['value']}."
    if _squeeze(claim["excerpt"]) not in _squeeze(part):
        return f"The excerpt is not in {claim['path']}, at {anchor['type']} {anchor['value']}."
    return None


def _check_claim(claim: dict, cfg: Config) -> str | None:
    if claim["repo"] not in cfg.sources:
        return f"{claim['repo']} isn't one of the sources in training/config/production.json."
    if is_outside(claim["path"]):
        return f"{claim['path']} points outside the repo."
    if fingerprint(claim["excerpt"]) != claim["fingerprint"]:
        return "The excerpt doesn't match its fingerprint: someone edited one and not the other."
    clone = need_commit(claim["repo"], claim["commit"], cfg)
    if problem := _problem(git(clone, "show", f"{claim['commit']}:{claim['path']}"), claim):
        return problem
    branch = default_branch(clone)
    if problem := _problem(git(clone, "show", f"{branch}:{claim['path']}"), claim):
        return f"The source changed since this was written (now on {branch}). {problem}"
    return None


def check_evidence(script: dict, evidence: dict, cfg: Config) -> list[Finding]:
    counts = Counter(claim["id"] for claim in evidence["claims"])
    found = [error(f"evidence/{id}", "Two claims have this id.") for id, count in counts.items() if count > 1]
    used = set()
    for scene in script["scenes"]:
        for segment in scene["segments"]:
            used.update(segment["claims"])
            found += [error(f"scenes/{scene['id']}/segments/{segment['id']}", f"It cites {id}, which isn't in the evidence.")
                      for id in segment["claims"] if id not in counts]
    for claim in evidence["claims"]:
        if problem := _check_claim(claim, cfg):
            found.append(error(f"evidence/{claim['id']}", problem))
    found += [Finding("warning", f"evidence/{id}", "No sentence uses it.") for id in counts if id not in used]
    return found


def add_claim(evidence: dict, *, id: str, claim: str, repo: str, path: str, anchor: dict, excerpt: str, cfg: Config) -> None:
    """Add a claim, pinned to the newest commit on the source's main branch. Refuses one it can't find there."""
    clone = clone_of(repo, cfg)
    commit = (git(clone, "rev-parse", default_branch(clone)) or "").strip()
    new = {"id": id, "claim": claim, "repo": repo, "path": path, "anchor": anchor, "commit": commit,
           "excerpt": excerpt, "fingerprint": fingerprint(excerpt)}
    if problem := _check_claim(new, cfg):
        raise UserError(f"Claim {id}: {problem}")
    evidence["claims"].append(new)


def fetch_sources(cfg: Config) -> list[Finding]:
    """Get the newest main of each source, so old evidence is noticed. Offline, the last known one is used."""
    return [Finding("warning", f"repo {name}", "GitHub couldn't be reached, so this used the last version fetched.")
            for name in cfg.sources if not fetch_main(clone_of(name, cfg))]


def app_drift(cfg: Config) -> list[Finding]:
    """Where our look and the app's newest one no longer agree."""
    theme = load_theme(cfg.repo)
    look = theme["source"]
    clone = clone_of(look["repo"], cfg)
    tokens = git(clone, "show", f"{default_branch(clone)}:{look['path']}")
    return token_drift(theme, tokens) if tokens is not None else [error("theme", f"{look['repo']} no longer has {look['path']}.")]
