"""Is this exact script approved? Yes only if the owner merged these words into main through a pull request."""
from __future__ import annotations

import json
import subprocess
from dataclasses import dataclass
from pathlib import Path
from typing import Callable

from .config import UserError
from .contract import content_hash, load_script
from .evidence import default_branch, fetch_main, git


PRONUNCIATION = "training/config/pronunciation.json"  # it changes what the voice says in every video
WAY_OUT = "To approve it after all, take the file off main and merge all of it again, in two pull requests."


@dataclass(frozen=True)
class Approval:
    pr_number: int
    pr_url: str
    head_sha: str
    merge_sha: str
    content_hash: str
    merged_by: str


class ApprovalError(UserError):
    def __init__(self, code: str, message: str):
        super().__init__(f"Not approved ({code}). {message}")
        self.code = code


def ask_github(path: str) -> object:
    done = subprocess.run(["gh", "api", path], capture_output=True, text=True, encoding="utf-8", timeout=60,
                          stdin=subprocess.DEVNULL)
    if done.returncode != 0:
        raise OSError(done.stderr.strip() or "gh failed")
    return json.loads(done.stdout)


def _hash_at(repo: Path, commit: str, script_path: str) -> str | None:
    """The script's fingerprint in one commit, or None if it isn't there or can't be read."""
    text = git(repo, "show", f"{commit}:{script_path}")
    try:
        return content_hash(json.loads(text)) if text is not None else None
    except (ValueError, KeyError, TypeError, AttributeError, RecursionError):
        return None


def _respellings(text: str | None) -> object:
    """The shared list, or None if there isn't one. A broken one equals nothing, not even itself."""
    try:
        return json.loads(text) if text is not None else None
    except (ValueError, RecursionError):
        return float("nan")


def _owners_merge(repo: Path, main: str, merge: str, path: str, approver: str, gh: Callable[[str], object], github: str) -> dict:
    """The pull request that put a commit on main. Only the owner may have merged it."""
    try:
        listed = [pull for pull in gh(f"repos/{github}/commits/{merge}/pulls")
                  if pull["base"]["ref"] == main.removeprefix("origin/") and pull["merge_commit_sha"] == merge and pull["merged_at"]]
        pull = gh(f"repos/{github}/pulls/{listed[0]['number']}") if listed else None
        merged_by = pull["merged_by"]["login"] if pull else ""
    except (OSError, ValueError, KeyError, TypeError, subprocess.SubprocessError) as problem:
        raise ApprovalError("cannot-verify", f"GitHub didn't say who merged {path}: {problem}") from None
    if pull is None:
        raise ApprovalError("no-merged-pr", f"Commit {merge[:7]} changed {path} on main without a merged pull request. {WAY_OUT}")
    if merged_by != approver:
        raise ApprovalError("wrong-approver", f"{merged_by} merged pull request {pull['number']}, which changed {path}. Only {approver}'s merge counts. {WAY_OUT}")
    return pull


def _shown(repo: Path, before: str | None, head: str, merge: str, path: str) -> bool:
    """Did the pull request show what reached main? Its own copy may lack a line that another one brought in meanwhile."""
    now = git(repo, "show", f"{merge}:{path}")
    if git(repo, "show", f"{head}:{path}") == now:
        return True
    joined = git(repo, "merge-tree", "--write-tree", before, head) if before else None
    return joined is not None and git(repo, "show", f"{joined.strip()}:{path}") == now


def _old_name(repo: Path, before: str, merge: str, path: str) -> str | None:
    """What a file was called before a commit moved it. GitHub shows a move as only the lines that changed."""
    moved = (git(repo, "diff", "--name-status", "--find-renames", "-l0", "--diff-filter=R", "-z", before, merge) or "").split("\0")
    return next((old for old, new in zip(moved[1::3], moved[2::3]) if new == path), None)


def _owners_changes(repo: Path, main: str, path: str, approver: str, gh: Callable[[str], object], github: str) -> tuple[str, dict] | None:
    """Every change to a file on main, newest first, back to the pull request that showed all of it. Each has to be the owner's merge:
    a pull request shows only its own lines, so the last one says nothing about the others. The newest is the answer; None if the file never was there."""
    newest, at = None, main
    while True:
        merge = git(repo, "log", "--first-parent", "-1", "--format=%H", at, "--", f":(top,literal){path}")
        if merge is None:
            raise ApprovalError("cannot-verify", f"The history of {path} can't be read.")
        if not (merge := merge.strip()):
            return newest
        pull = _owners_merge(repo, main, merge, path, approver, gh, github)
        before = (git(repo, "rev-parse", "--verify", "-q", f"{merge}^1") or "").strip() or None
        there = git(repo, "cat-file", "-e", f"{merge}:{path}") is not None
        if there and not _shown(repo, before, pull["head"]["sha"], merge, path):
            raise ApprovalError("head-mismatch", f"Pull request {pull['number']} showed another {path} than the one it put on main. {WAY_OUT}")
        newest = newest or (merge, pull)
        if before is None or not there:
            return newest
        if git(repo, "cat-file", "-e", f"{before}:{path}") is None:
            if (old := _old_name(repo, before, merge, path)) is None:
                return newest  # the whole file was new, so the owner saw all of it
            path = old
        at = before


def verify_approval(repo: Path, script_path: str, approver: str, gh: Callable[[str], object], github: str) -> Approval:
    """`github` is the repo's name there, like owner/name. Anything that can't be checked counts as not approved."""
    local = content_hash(load_script(repo / script_path))
    if not fetch_main(repo):
        raise ApprovalError("cannot-verify", "GitHub can't be reached to fetch main. Try again when you're online.")
    main = default_branch(repo)
    if git(repo, "cat-file", "-e", f"{main}:{script_path}") is None:
        raise ApprovalError("not-on-main", f"{script_path} isn't on main. Merge its pull request, then the release, into main.")
    if _hash_at(repo, main, script_path) != local:
        raise ApprovalError("changed-since-approval", "Its words or pictures differ from the ones on main. "
                            "Go back to the approved script, or get the new one merged into main.")

    shared = repo / PRONUNCIATION
    said = _respellings(git(repo, "show", f"{main}:{PRONUNCIATION}"))
    if _respellings(shared.read_text(encoding="utf-8") if shared.is_file() else None) != said:
        raise ApprovalError("pronunciation-not-merged", f"{PRONUNCIATION} differs from the one on main, and it changes what the voice says. Get it merged into main first.")

    if (git(repo, "rev-parse", "--is-shallow-repository") or "").strip() != "false":
        raise ApprovalError("cannot-verify", f'This clone has only part of its history. Run: git -C "{repo}" fetch --unshallow origin')
    _owners_changes(repo, main, PRONUNCIATION, approver, gh, github)
    merge, pull = _owners_changes(repo, main, script_path, approver, gh, github)
    return Approval(pull["number"], pull["html_url"], pull["head"]["sha"], merge, local, approver)
