"""What this computer has and what it still needs. Looks only: it installs nothing."""
from __future__ import annotations

import os
import re
import shutil
import subprocess
import sys
from dataclasses import dataclass
from importlib.util import find_spec
from pathlib import Path

from .config import Config, UserError
from .speech import check_models, load_tts

FREE_GB = 5
VOICE_PACKAGES = {"kokoro": "kokoro_onnx", "piper": "piper_tts"}
BROWSERS = ("google-chrome", "google-chrome-stable", "chrome", "msedge", "microsoft-edge", "chromium", "chromium-browser")
BROWSER_FILES = (
    "{ProgramFiles}/Google/Chrome/Application/chrome.exe",
    "{ProgramFiles(x86)}/Google/Chrome/Application/chrome.exe",
    "{LOCALAPPDATA}/Google/Chrome/Application/chrome.exe",
    "{ProgramFiles(x86)}/Microsoft/Edge/Application/msedge.exe",
    "{ProgramFiles}/Microsoft/Edge/Application/msedge.exe",
    "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome",
    "/Applications/Microsoft Edge.app/Contents/MacOS/Microsoft Edge",
)


@dataclass(frozen=True)
class Check:
    name: str
    ok: bool
    found: str
    fix: str
    needed_for: str  # "video", or "voice" when a text-led video works without it


def output(*command: str) -> str | None:
    """What a program printed, or None if it isn't there or failed."""
    program = shutil.which(command[0])
    if not program:
        return None
    try:
        done = subprocess.run([program, *command[1:]], capture_output=True, text=True, encoding="utf-8",
                              errors="replace", timeout=30, stdin=subprocess.DEVNULL)
    except (OSError, subprocess.TimeoutExpired):
        return None
    return done.stdout if done.returncode == 0 else None


def node_is_new_enough(version: str) -> bool:
    match = re.match(r"v(\d+)\.(\d+)", version)
    return bool(match) and tuple(map(int, match.groups())) >= (22, 13)


def find_browser() -> Path | None:
    chosen = os.environ.get("CHROME_PATH")
    if chosen:
        return Path(chosen) if Path(chosen).is_file() else None
    for name in BROWSERS:
        if found := shutil.which(name):
            return Path(found)
    for pattern in BROWSER_FILES:
        path = Path(re.sub(r"\{(.+?)\}", lambda m: os.environ.get(m[1], "/none"), pattern))
        if path.is_file():
            return path
    return None


def _ffmpeg() -> tuple[bool, str]:
    encoders, filters = output("ffmpeg", "-hide_banner", "-encoders"), output("ffmpeg", "-hide_banner", "-filters")
    if encoders is None or filters is None:
        return False, "not found"
    missing = [name for name, text in (("libx264", encoders), ("subtitles", filters)) if f" {name} " not in text]
    return not missing, "found" if not missing else f"found, but without {' and '.join(missing)}"


def run_checks(cfg: Config) -> list[Check]:
    checks: list[Check] = []

    def add(name: str, ok: bool, found: str, fix: str, needed_for: str = "video") -> None:
        checks.append(Check(name, ok, found, "" if ok else fix, needed_for))

    version = sys.version_info
    add("python", (3, 10) <= version[:2] <= (3, 13), f"{version[0]}.{version[1]}", "Install Python 3.13 and make training/.venv with it.")

    node = (output("node", "--version") or "").strip()
    add("node", node_is_new_enough(node), node or "not found",
        "Install Node 22.13 or newer. Windows: winget install OpenJS.NodeJS.LTS")

    fix = "Windows: winget install Gyan.FFmpeg, then open a new terminal. Linux: sudo apt install ffmpeg"
    ok, found = _ffmpeg()
    add("ffmpeg", ok, found, fix)
    probe = output("ffprobe", "-version")
    add("ffprobe", probe is not None, "found" if probe else "not found", fix)

    browser = find_browser()
    add("browser", browser is not None, str(browser or "not found"),
        "Install Chrome or Edge, or set CHROME_PATH to the browser's program file.")

    modules = (cfg.repo / "training/node_modules/@marp-team/marp-cli").is_dir()
    add("slide tools", modules, "installed" if modules else "not installed", "In the training folder: npm ci")

    signed_in = output("gh", "api", "user", "--jq", ".login")
    add("github", bool(signed_in), f"signed in as {signed_in.strip()}" if signed_in else "not signed in",
        "Install the GitHub CLI (Windows: winget install GitHub.cli), then: gh auth login")

    for name, path in cfg.sources.items():
        there = (path / ".git").exists()
        add(f"repo {name}", there, str(path) if there else f"not at {path}",
            f'git clone https://github.com/{cfg.github[name]} "{path}"')

    for name, folder in (("video library", cfg.library), ("workspace", cfg.workspace)):
        there = folder.is_dir() or folder.parent.is_dir()
        add(name, there, str(folder), f"{folder.parent} doesn't exist. Connect that drive, or set another folder in "
            "training/config/production.local.json.")

    place = next((p for p in (cfg.workspace, *cfg.workspace.parents) if p.exists()), None)
    free = shutil.disk_usage(place).free / 1e9 if place else 0
    add("disk space", free >= FREE_GB, f"{free:.0f} GB free", f"Free up at least {FREE_GB} GB on the workspace's drive.")

    without = "Without a voice the video is text-led: words on screen and no sound."
    tts = load_tts(cfg.repo)
    packages = [name for name in tts["order"] if find_spec(VOICE_PACKAGES[name])]
    add("voice packages", bool(packages), ", ".join(packages) or "not installed", f"Run: pip install -e training[tts]. {without}", "voice")
    ready, problems = [], []
    for name in tts["order"]:
        try:
            check_models(tts["providers"][name]["models"], cfg.cache / "models")
            ready.append(name)
        except UserError as problem:
            problems.append(f"{name}: {problem}")
    add("voice models", bool(ready), ", ".join(ready) or "none ready", f"{' '.join(problems)} {without}", "voice")
    return checks
