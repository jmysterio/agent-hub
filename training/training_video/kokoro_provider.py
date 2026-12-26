"""Kokoro, the first voice. Runs on this computer."""
from __future__ import annotations

import wave
from importlib.metadata import PackageNotFoundError, version
from pathlib import Path

from .speech import check_models


class Kokoro:
    name = "kokoro"

    def __init__(self, settings: dict, folder: Path):
        self.settings, self.folder, self._engine = settings, folder, None

    def version(self) -> str:
        try:
            return version("kokoro-onnx")
        except PackageNotFoundError:
            raise ImportError("kokoro-onnx") from None

    def _load(self):
        if self._engine is None:
            from kokoro_onnx import Kokoro as Engine
            check_models(self.settings["models"], self.folder)
            self._engine = Engine(*(str(self.folder / model["file"]) for model in self.settings["models"]))
        return self._engine

    def synthesize(self, text: str, voice: str, speed: float, out: Path) -> None:
        samples, rate = self._load().create(text, voice=voice, speed=speed, lang=self.settings["lang"])
        with wave.open(str(out), "wb") as file:
            file.setnchannels(1)
            file.setsampwidth(2)
            file.setframerate(rate)
            file.writeframes((samples.clip(-1, 1) * 32767).astype("<i2").tobytes())
