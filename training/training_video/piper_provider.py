"""Piper, the backup voice. Runs on this computer."""
from __future__ import annotations

import wave
from importlib.metadata import PackageNotFoundError, version
from pathlib import Path

from .speech import check_models


class Piper:
    name = "piper"

    def __init__(self, settings: dict, folder: Path):
        self.settings, self.folder, self._engine = settings, folder, None

    def version(self) -> str:
        try:
            return version("piper-tts")
        except PackageNotFoundError:
            raise ImportError("piper-tts") from None

    def _load(self):
        if self._engine is None:
            from piper_tts import PiperVoice
            check_models(self.settings["models"], self.folder)
            self._engine = PiperVoice.load(self.folder / self.settings["models"][0]["file"])
        return self._engine

    def synthesize(self, text: str, voice: str, speed: float, out: Path) -> None:
        engine = self._load()
        from piper_tts import SynthesisConfig
        with wave.open(str(out), "wb") as file:
            engine.synthesize_wav(text, file, syn_config=SynthesisConfig(length_scale=1 / speed))
