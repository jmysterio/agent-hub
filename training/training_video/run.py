"""Runs another program and turns its failure into a message a person can act on."""
from __future__ import annotations

import re
import shutil
import subprocess
from pathlib import Path

from .config import UserError


def run_tool(program: str, *args: str, cwd: Path | None = None, timeout: int = 600) -> subprocess.CompletedProcess:
    found = shutil.which(program)
    if not found:
        raise UserError(f"{program} isn't on this computer. Run: training-video doctor")
    try:
        done = subprocess.run([found, *map(str, args)], cwd=cwd, capture_output=True, text=True, encoding="utf-8",
                              errors="replace", stdin=subprocess.DEVNULL, timeout=timeout)
    except subprocess.TimeoutExpired:
        raise UserError(f"{program} was stopped after {timeout} seconds without finishing.") from None
    if done.returncode != 0:
        lines = (done.stderr or done.stdout).strip().splitlines()
        said = "\n".join([line for line in lines if re.search(r"\b(error|failed|invalid|do not match)\b", line, re.IGNORECASE)][:6] + lines[-6:])
        raise UserError(f"{program} failed:\n{said}")
    return done
