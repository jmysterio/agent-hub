"""The pictures a script names. Screenshots come from a repo at one commit, outside artwork from the workspace.

Agent Hub keeps no image files (docs/requirements/features/marie-style-library.feature), so none are copied here.
"""
from __future__ import annotations

import hashlib

from .config import Config
from .contract import Finding, error
from .evidence import git_bytes, is_outside, need_commit


def read_asset(asset: dict, script: dict, cfg: Config) -> bytes | None:
    """The picture's bytes, or None if it isn't where the script says."""
    if is_outside(asset["path"]):
        return None
    if "repo" in asset:
        if asset["repo"] not in cfg.sources:
            return None
        return git_bytes(need_commit(asset["repo"], asset["commit"], cfg), "show", f"{asset['commit']}:{asset['path']}")
    file = cfg.workspace / "projects" / script["library"]["project"] / "visuals/imported" / asset["path"]
    return file.read_bytes() if file.is_file() else None


def check_assets(script: dict, cfg: Config) -> list[Finding]:
    found = []
    for asset in script["assets"]:
        data = read_asset(asset, script, cfg)
        if data is None:
            place = f"{asset['repo']} at {asset['commit'][:7]}" if "repo" in asset else "the workspace's visuals/imported folder"
            found.append(error(f"assets/{asset['id']}", f"{asset['path']} isn't in {place}."))
        elif hashlib.sha256(data).hexdigest() != asset["sha256"]:
            found.append(error(f"assets/{asset['id']}", f"{asset['path']} isn't the picture the script was written for."))
    return found
