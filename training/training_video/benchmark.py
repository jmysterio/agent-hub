"""Compares the voices on the same words. It measures speed and pacing. How they sound is for a person's ear."""
from __future__ import annotations

import statistics
import time
import wave
from array import array
from pathlib import Path

from .config import Config, read_json
from .speech import Provider, _why, spoken

PASSAGE = (
    "What needs you right now? NEON//OPS answers that question first. It reads the facts from GitHub, turns them into "
    "stories and pull requests, and saves them in a SQLite database on your computer. Okufre, the solution architect, "
    "turns an idea into a written story. Jesse builds it on its own branch. Then Hyma, the QA agent, checks every "
    "scenario, and CI runs the tests. If something fails, you see an amber lamp, and the attention panel says why. "
    "If nothing changed, GitHub answers: not modified. When every check passes, the work is merged, and the release "
    "waits for you."
)
RUNS = 3
PAUSE = 0.15  # seconds
NOTES = {"kokoro": ("Apache 2.0 (its phonemizer is GPL-3.0)", "Python package, about 340 MB of models"),
         "piper": ("GPL-3.0 (voice trained on public domain recordings)", "Python package, about 110 MB of models")}


def find_pauses(samples: list[int], rate: int) -> list[float]:
    """Lengths of the quiet stretches between words, in seconds."""
    step = max(1, rate // 100)
    loud = [max(map(abs, samples[i:i + step])) > 300 for i in range(0, len(samples), step)]
    pauses, quiet, started = [], 0, False
    for is_loud in loud:
        if is_loud:
            if started and quiet * step / rate >= PAUSE:
                pauses.append(quiet * step / rate)
            quiet, started = 0, True
        else:
            quiet += 1
    return pauses


def benchmark(providers: list[Provider], tts: dict, cfg: Config, out: Path) -> list[dict]:
    out.mkdir(parents=True, exist_ok=True)
    text = spoken(PASSAGE, read_json(cfg.repo / "training/config/pronunciation.json"))
    rows = []
    for provider in providers:
        settings, lengths, times, pauses = tts["providers"][provider.name], [], [], []
        row = {"provider": provider.name, "voice": settings["voice"]}
        try:
            for run in range(1, RUNS + 1):
                wav = out / f"{provider.name}-{run}.wav"
                started = time.perf_counter()
                provider.synthesize(text, settings["voice"], settings["speed"], wav)
                times.append(time.perf_counter() - started)
                with wave.open(str(wav), "rb") as file:
                    samples, rate = array("h", file.readframes(file.getnframes())), file.getframerate()
                lengths.append(len(samples) / rate)
                pauses = find_pauses(samples.tolist(), rate)
            row |= {"seconds": statistics.mean(lengths), "spread": max(lengths) - min(lengths), "first": times[0],
                    "make": statistics.mean(times[1:]), "wpm": len(PASSAGE.split()) * 60 / statistics.mean(lengths),
                    "pauses": len(pauses), "longest_pause": max(pauses, default=0)}
        except Exception as problem:  # one broken voice shouldn't hide the other's numbers
            row["failed"] = _why(problem)
        rows.append(row)
    return rows


def table(rows: list[dict]) -> str:
    lines = ["| Voice | Audio | First run | Later runs | Words a minute | Spread between runs | Pauses | Licence | Needs | How it sounds |",
             "|---|---|---|---|---|---|---|---|---|---|"]
    for row in rows:
        licence, needs = NOTES[row["provider"]]
        numbers = (f"didn't run: {row['failed']}" + " | " * 5 if "failed" in row else
                   f"{row['seconds']:.1f} s | {row['first']:.1f} s | {row['make']:.1f} s | {row['wpm']:.0f} | {row['spread']:.2f} s | "
                   f"{row['pauses']}, longest {row['longest_pause']:.2f} s")
        lines.append(f"| {row['provider']} | {numbers} | {licence} | {needs} | owner's ear |")
    return "\n".join(lines) + "\n"
