"""The pictures a script names. Screenshots come from a repo at one commit, outside artwork from the workspace.

Agent Hub keeps no image files (docs/requirements/features/marie-style-library.feature), so none are copied here.
"""
from __future__ import annotations

import hashlib
import math
import struct
import zlib

from .config import Config, UserError
from .contract import Finding, error
from .evidence import git, git_bytes, is_outside, need_commit


MAX_BYTES = 20 << 20
MAX_PIXELS = 40_000_000
SAMPLES = {0: 1, 2: 3, 3: 1, 4: 2, 6: 4}  # numbers per pixel, for each PNG color type
WHOLE, INTERLACED = [(0, 0, 1, 1)], [(0, 0, 8, 8), (4, 0, 8, 8), (0, 4, 4, 8), (2, 0, 4, 4), (0, 2, 2, 4), (1, 0, 2, 2), (0, 1, 1, 2)]


class BadPicture(UserError):
    """The file is there, and it can't be used."""


def _chunks(data: bytes) -> list[tuple[bytes, bytes]]:
    """A PNG's parts, each checked against its own checksum."""
    if data[:8] != b"\x89PNG\r\n\x1a\n":
        raise ValueError("it doesn't start like one")
    found, at = [], 8
    while not found or found[-1][0] != b"IEND":
        size, kind = struct.unpack_from(">I4s", data, at)
        body = data[at + 8:at + 8 + size]
        if struct.unpack_from(">I", data, at + 8 + size)[0] != zlib.crc32(kind + body):
            raise ValueError("part of it is damaged")
        found.append((kind, body))
        at += 12 + size
    return found


def picture_size(data: bytes, name: str) -> tuple[int, int]:
    """Width and height, once every pixel is known to be there. A browser shows a broken picture as a small icon and says nothing."""
    try:
        chunks = _chunks(data)
        if chunks[0][0] != b"IHDR":
            raise ValueError("it doesn't say its size first")
        wide, high, bits, color, _, _, interlaced = struct.unpack(">IIBBBBB", chunks[0][1])
        if wide * high > MAX_PIXELS:
            raise BadPicture(f"{name} is {wide} by {high}. The most is {MAX_PIXELS // 10**6} million pixels.")
        sizes = [(math.ceil((wide - x) / dx), math.ceil((high - y) / dy)) for x, y, dx, dy in (INTERLACED if interlaced else WHOLE)]
        needed = sum(h * (1 + math.ceil(w * bits * SAMPLES[color] / 8)) for w, h in sizes if w > 0 and h > 0)
        unpacker = zlib.decompressobj()
        pixels = unpacker.decompress(b"".join(body for kind, body in chunks if kind == b"IDAT"), needed + 1)
        if not needed or len(pixels) != needed:
            raise ValueError("it has more or fewer pixels than it says")
    except (ValueError, KeyError, struct.error, zlib.error) as problem:
        raise BadPicture(f"{name} isn't a whole PNG: {problem}.") from None
    return wide, high


def _refuse_big(size: int, asset: dict) -> None:
    if size > MAX_BYTES:
        raise BadPicture(f"{asset['path']} is {size / (1 << 20):.0f} MB. A picture may be {MAX_BYTES >> 20} MB at most.")


def read_asset(asset: dict, script: dict, cfg: Config) -> bytes | None:
    """The picture's bytes, or None if it isn't where the script says."""
    if is_outside(asset["path"]):
        return None
    if "repo" in asset:
        if asset["repo"] not in cfg.sources:
            return None
        clone, blob = need_commit(asset["repo"], asset["commit"], cfg), f"{asset['commit']}:{asset['path']}"
        if (size := git(clone, "cat-file", "-s", blob)) is None:
            return None
        _refuse_big(int(size), asset)
        return git_bytes(clone, "show", blob)
    folder = cfg.workspace / "projects" / script["library"]["project"] / "visuals/imported"
    file = folder / asset["path"]
    if not file.is_file() or not file.resolve().is_relative_to(folder.resolve()):  # a link can lead anywhere
        return None
    _refuse_big(file.stat().st_size, asset)
    return file.read_bytes()


def check_assets(script: dict, cfg: Config) -> list[Finding]:
    found = []
    for asset in script["assets"]:
        used = [f"scene {scene['id']}" for scene in script["scenes"] if any(asset["id"] in (s.get("screenshot"), s.get("asset")) for s in scene["states"])]
        try:
            data = read_asset(asset, script, cfg)
            if data is not None:
                picture_size(data, asset["path"])
        except BadPicture as problem:
            found.append(error(f"assets/{asset['id']}", f"{problem} Used in: {', '.join(used) or 'no scene'}."))
            continue
        if data is None:
            place = f"{asset['repo']} at {asset['commit'][:7]}" if "repo" in asset else "the workspace's visuals/imported folder"
            found.append(error(f"assets/{asset['id']}", f"{asset['path']} isn't in {place}."))
        elif hashlib.sha256(data).hexdigest() != asset["sha256"]:
            found.append(error(f"assets/{asset['id']}", f"{asset['path']} isn't the picture the script was written for."))
    return found
