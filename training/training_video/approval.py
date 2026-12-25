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


def _owners_merge(repo: Path, main: str, path: str, approver: str, gh: Callable[[str], object], github: str) -> tuple[str, dict]:
    """The commit that last changed a file on main, and the pull request it came from, which only the owner may have merged."""
    merge = (git(repo, "log", "--first-parent", "-1", "--format=%H", main, "--", path) or "").strip()
    try:
        listed = [pull for pull in gh(f"repos/{github}/commits/{merge}/pulls")
                  if pull["base"]["ref"] == main.removeprefix("origin/") and pull["merge_commit_sha"] == merge and pull["merged_at"]]
        pull = gh(f"repos/{github}/pulls/{listed[0]['number']}") if listed else None
        merged_by = pull["merged_by"]["login"] if pull else ""
    except (OSError, ValueError, KeyError, TypeError, subprocess.SubprocessError) as problem:
        raise ApprovalError("cannot-verify", f"GitHub didn't say who merged {path}: {problem}") from None
    if pull is None:
        raise ApprovalError("no-merged-pr", f"Commit {merge[:7]} changed {path} on main without a merged pull request.")
    if merged_by != approver:
        raise ApprovalError("wrong-approver", f"{merged_by} merged pull request {pull['number']}, which changed {path}. Only {approver}'s merge counts.")
    return merge, pull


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

    if git(repo, "log", "--first-parent", "-1", "--format=%H", main, "--", PRONUNCIATION):  # it was there once, so its last change counts
        _, pull = _owners_merge(repo, main, PRONUNCIATION, approver, gh, github)
        if _respellings(git(repo, "show", f"{pull['head']['sha']}:{PRONUNCIATION}")) != said:
            raise ApprovalError("head-mismatch", f"Pull request {pull['number']} showed another {PRONUNCIATION} than the one now on main.")

    merge, pull = _owners_merge(repo, main, script_path, approver, gh, github)
    head = pull["head"]["sha"]
    if _hash_at(repo, head, script_path) != local:
        raise ApprovalError("head-mismatch", f"Pull request {pull['number']} showed other words than the ones now on main.")
    return Approval(pull["number"], pull["html_url"], head, merge, local, approver)
