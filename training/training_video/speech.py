"""Narration: one voice for the whole video, tried in order. If none works, the video is text-led."""
from __future__ import annotations

import array
import errno
import hashlib
import re
import sys
import urllib.error
import urllib.request
import wave
from dataclasses import dataclass, field
from pathlib import Path
from typing import Protocol

from .config import Config, UserError, check_schema, read_json
from .store import StorageError, Store, file_hash

QUIET = 300  # of 32767: a recording that never gets louder than this has no speech in it
SHORTEST = 0.15  # seconds


class Provider(Protocol):
    name: str

    def version(self) -> str: ...

    def synthesize(self, text: str, voice: str, speed: float, out: Path) -> None:
        """Write a 16-bit mono WAV."""


@dataclass(frozen=True)
class Narration:
    mode: str  # "narrated" or "text-led"
    provider: str | None = None
    voice: str | None = None
    segments: dict[str, Path] = field(default_factory=dict)  # "scene/segment" to its WAV
    failures: list[dict] = field(default_factory=list)


def load_tts(repo: Path) -> dict:
    path = Path(repo) / "training/config/tts.json"
    tts = read_json(path)
    check_schema(tts, "tts", str(path))
    return tts


def spoken(text: str, *overrides: dict[str, str]) -> str:
    """The text as the voice should read it. A later override beats an earlier one."""
    said = {word: way for override in overrides for word, way in override.items()}
    if not said:
        return text
    words = "|".join(re.escape(word) for word in sorted(said, key=len, reverse=True))
    return re.sub(rf"(?<!\w)(?:{words})(?!\w)", lambda match: said[match[0]], text)


def wav_seconds(path: Path) -> float:
    with wave.open(str(path), "rb") as file:
        return file.getnframes() / file.getframerate()


def _check_wav(path: Path) -> None:
    with wave.open(str(path), "rb") as file:
        if (file.getnchannels(), file.getsampwidth()) != (1, 2):
            raise UserError("The voice didn't write a 16-bit mono WAV.")
        samples = array.array("h", file.readframes(file.getnframes()))
        seconds = len(samples) / file.getframerate()
    if sys.byteorder == "big":
        samples.byteswap()
    if seconds < SHORTEST or max(max(samples), -min(samples)) < QUIET:
        raise UserError("The voice wrote an empty or silent recording.")


def _why(problem: Exception) -> str:
    if isinstance(problem, ImportError):
        return f"Its package isn't installed ({problem}). Run: pip install -e training[tts]"
    if isinstance(problem, MemoryError):
        return "This computer ran out of memory."
    return str(problem) if isinstance(problem, UserError) else f"{type(problem).__name__}: {problem}"


def narrate(script: dict, cfg: Config, store: Store, providers: list[Provider]) -> Narration:
    tts, shared = load_tts(cfg.repo), read_json(cfg.repo / "training/config/pronunciation.json")
    failures = []
    for provider in providers:
        settings, segments = tts["providers"][provider.name], {}
        for scene in script["scenes"]:
            for segment in scene["segments"]:
                name, text = f"{scene['id']}/{segment['id']}", spoken(segment["text"], shared, scene["pronunciation"])
                try:
                    segments[name] = _say(text, provider, settings, store, tts["retries"])
                except StorageError:
                    raise
                except Exception as problem:  # a voice can fail in any way, and the video goes on
                    failures.append({"provider": provider.name, "segment": name, "why": _why(problem)})
                    break
            else:
                continue
            break
        else:
            return Narration("narrated", provider.name, settings["voice"], segments, failures)
    return Narration("text-led", failures=failures)


def _say(text: str, provider: Provider, settings: dict, store: Store, retries: int) -> Path:
    def build(folder: Path) -> dict:
        provider.synthesize(text, settings["voice"], settings["speed"], folder / "speech.wav")
        _check_wav(folder / "speech.wav")
        return {"seconds": wav_seconds(folder / "speech.wav")}

    inputs = {"text": text} | {k: v for k, v in settings.items() if k != "models"}
    tools = {provider.name: provider.version(), "models": [m["sha256"] for m in settings["models"]]}
    for left in range(retries, -1, -1):
        try:
            return store.stage("voice", inputs, tools, build).outputs["speech.wav"]
        except (ImportError, MemoryError, StorageError):
            raise  # trying again won't help
        except OSError as problem:
            if problem.errno == errno.ENOSPC:
                raise StorageError(f"The disk is full: {problem}") from None
            if not left:
                raise
        except Exception:
            if not left:
                raise
    raise AssertionError("unreachable")


def _check_model(model: dict, path: Path) -> None:
    if model["sha256"] is None:
        raise UserError(f"{model['file']} has no fingerprint in training/config/tts.json yet, so it isn't used. "
                        f"This copy's is {file_hash(path)}.")
    if file_hash(path) != model["sha256"]:
        raise UserError(f"{model['file']} isn't the file named in training/config/tts.json. Its fingerprint differs.")


def check_models(models: list[dict], folder: Path) -> None:
    for model in models:
        path = folder / model["file"]
        if not path.is_file():
            raise UserError(f"{model['file']} is missing. Run: training-video doctor --download-voices")
        _check_model(model, path)


def download_models(models: list[dict], folder: Path) -> dict[str, str]:
    """Fetch what isn't there yet or isn't right. A broken or wrong download is thrown away. Gives back each fingerprint."""
    folder.mkdir(parents=True, exist_ok=True)
    got = {}
    for model in models:
        path, partial = folder / model["file"], folder / f"{model['file']}.part"
        if not path.is_file() or model["sha256"] not in (None, file_hash(path)):
            try:
                digest, size, most = hashlib.sha256(), 0, model["max_mb"] << 20
                too_big = UserError(f"{model['file']} is more than {model['max_mb']} MB, the limit in training/config/tts.json. It was thrown away.")
                with urllib.request.urlopen(model["url"], timeout=60) as source, open(partial, "wb") as target:
                    promised = source.headers.get("Content-Length")
                    promised = int(promised[:18]) if (promised or "").isdecimal() else None  # 18 digits is far past any limit
                    if promised and promised > most:
                        raise too_big
                    while block := source.read(1 << 20):
                        size += len(block)
                        if size > most:
                            raise too_big
                        digest.update(block)
                        target.write(block)
                if promised and size != promised:
                    raise UserError(f"{model['file']} stopped halfway: {size} of {promised} bytes. Run this again.")
                if model["sha256"] not in (None, digest.hexdigest()):
                    raise UserError(f"{model['url']} isn't the file named in training/config/tts.json. It was thrown away.")
                partial.replace(path)
            except (OSError, urllib.error.URLError) as problem:
                raise UserError(f"{model['file']} couldn't be downloaded: {problem}") from None
            finally:
                partial.unlink(missing_ok=True)
        got[model["file"]] = file_hash(path)
    return got


def default_providers(cfg: Config) -> list[Provider]:
    from .kokoro_provider import Kokoro
    from .piper_provider import Piper
    tts, folder = load_tts(cfg.repo), cfg.cache / "models"
    kinds = {"kokoro": Kokoro, "piper": Piper}
    return [kinds[name](tts["providers"][name], folder) for name in tts["order"]]
