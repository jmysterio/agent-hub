"""Finished steps, kept by what went into them. The same inputs and tools give back the saved result."""
from __future__ import annotations

import hashlib
import json
import os
import shutil
import tempfile
import time
from dataclasses import dataclass
from datetime import datetime, timezone
from pathlib import Path
from typing import Callable

from .config import Config, UserError

MANIFEST = "manifest.json"
LOCK_BYTE = 4096  # past the text, so the text stays readable on Windows while the file is locked


WAITS = (0.1, 0.3, 1, 2, 4)  # seconds


class StorageError(UserError):
    """The disk or another program is in the way. Making the thing differently won't help."""


def patiently(action: Callable[[], object]) -> None:
    """Windows won't move a folder while a virus scanner looks at it, so try for a few seconds."""
    for wait in (*WAITS, None):
        try:
            action()
            return
        except PermissionError as problem:
            if wait is None:
                raise StorageError(f"Another program is using the workspace: {problem}. Close it and run this again.") from None
            time.sleep(wait)


@dataclass(frozen=True)
class StageResult:
    folder: Path
    outputs: dict[str, Path]
    key: str
    cached: bool
    info: dict


def file_hash(path: Path) -> str:
    digest = hashlib.sha256()
    with open(path, "rb") as file:
        while block := file.read(1 << 20):
            digest.update(block)
    return digest.hexdigest()


def _now() -> str:
    return datetime.now(timezone.utc).isoformat(timespec="milliseconds")


def _try_lock(file) -> bool:
    """The system drops this lock when the process ends, however it ends."""
    try:
        if os.name == "nt":
            import msvcrt
            file.seek(LOCK_BYTE)
            msvcrt.locking(file.fileno(), msvcrt.LK_NBLCK, 1)
        else:
            import fcntl
            fcntl.flock(file, fcntl.LOCK_EX | fcntl.LOCK_NB)
        return True
    except OSError:
        return False


class Store:
    def __init__(self, cfg: Config, project: str, video_id: str):
        self.cfg, self.video_id = cfg, video_id
        self.folder = cfg.workspace / "projects" / project
        self._lock = None
        self.tools: dict = {}  # every tool and version used, for the video's record
        self.used: dict[str, list[str]] = {}  # the keys of the steps behind this video

    def __enter__(self) -> "Store":
        self.cfg.ensure_dirs()
        self.folder.mkdir(parents=True, exist_ok=True)
        path = self.folder / f"{self.video_id}.lock"
        file = open(path, "a+", encoding="utf-8")
        if not _try_lock(file):
            file.close()
            holder = path.read_text(encoding="utf-8").strip()
            raise UserError(f"{self.video_id} is already running ({holder}). Wait for it, or stop it first.")
        file.truncate(0)
        file.write(f"process {os.getpid()}, started {_now()}")
        file.flush()
        self._lock = file
        return self

    def __exit__(self, *_: object) -> None:
        if self._lock:
            self._lock.close()
            self._lock = None

    def stage(self, name: str, inputs: dict, tools: dict, build: Callable[[Path], dict]) -> StageResult:
        """Give back the saved result, or let `build` fill an empty folder and save that. It returns facts to keep."""
        canonical = json.dumps([name, inputs, tools], sort_keys=True, separators=(",", ":"), ensure_ascii=False)
        key = hashlib.sha256(canonical.encode("utf-8")).hexdigest()
        folder = self.cfg.cache / name / key[:32]
        self.tools.setdefault(name, {}).update(tools)
        self.used.setdefault(name, []).append(key)
        if saved := self._saved(folder, key):
            return saved

        started = _now()
        work = Path(tempfile.mkdtemp(prefix=f"{name}-", dir=self.cfg.temp))
        try:
            info = build(work) or {}
            outputs = {p.relative_to(work).as_posix(): file_hash(p) for p in sorted(work.rglob("*")) if p.is_file()}
            if not outputs:
                raise UserError(f"The step {name} made no files.")
            manifest = {"stage": name, "key": key, "inputs": inputs, "tools": tools, "outputs": outputs, "info": info,
                        "started": started, "finished": _now()}
            (work / MANIFEST).write_text(json.dumps(manifest, indent=2, ensure_ascii=False), encoding="utf-8")
            if folder.exists():
                patiently(lambda: shutil.rmtree(folder))
            folder.parent.mkdir(parents=True, exist_ok=True)
            patiently(lambda: work.rename(folder))
        finally:
            shutil.rmtree(work, ignore_errors=True)
        return StageResult(folder, {n: folder / n for n in outputs}, key, False, info)

    def _saved(self, folder: Path, key: str) -> StageResult | None:
        try:
            manifest = json.loads((folder / MANIFEST).read_text(encoding="utf-8"))
            whole = manifest["key"] == key and all(file_hash(folder / n) == h for n, h in manifest["outputs"].items())
        except (OSError, ValueError, KeyError):
            return None
        return StageResult(folder, {n: folder / n for n in manifest["outputs"]}, key, True, manifest["info"]) if whole else None

    @staticmethod
    def manifest(result: StageResult) -> dict:
        return json.loads((result.folder / MANIFEST).read_text(encoding="utf-8"))
