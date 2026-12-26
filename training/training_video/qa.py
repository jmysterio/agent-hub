"""Technical checks on a finished video. None of them can tell whether the lesson is right."""
from __future__ import annotations

import re
from dataclasses import dataclass, field
from pathlib import Path

from .assemble import probe
from .captions import parse_vtt
from .config import Config, UserError
from .contract import as_markdown
from .run import run_tool

DISCLAIMER = "These checks are technical. They don't prove the lesson is right."
SYNC = 0.1  # seconds the length may be off
ENDING_DB = -35
LONGEST_SILENCE = 2  # seconds, while something is being said
UNHEARD = 0.9  # a sentence that is silent for this share of its time


@dataclass(frozen=True)
class QaCheck:
    group: str
    name: str
    ok: bool
    detail: str


@dataclass(frozen=True)
class QaReport:
    checks: list[QaCheck]

    @property
    def passed(self) -> bool:
        return all(check.ok for check in self.checks)


@dataclass(frozen=True)
class QaContext:
    mode: str
    seconds: float  # how long it should be
    words: str  # everything that should be captioned
    cfg: Config
    theme: dict
    speech: list[tuple[float, float]] = field(default_factory=list)  # when each sentence is spoken
    whole: bool = False  # the complete video, not one scene


def _listen(video: Path, filters: str) -> str:
    return run_tool("ffmpeg", "-hide_banner", "-nostats", "-i", str(video), "-vn", "-af", filters, "-f", "null", "-", timeout=1800).stderr


def _loudest(log: str) -> float:
    match = re.search(r"max_volume: (-?[\d.]+|-inf) dB", log)
    return float(match[1]) if match else float("-inf")


def _picture_checks(video: Path, info: dict, context: QaContext) -> list[QaCheck]:
    want, kinds = context.cfg.video, [s["codec_type"] for s in info["streams"]]
    picture = next(s for s in info["streams"] if s["codec_type"] == "video")
    top, bottom = map(int, picture["r_frame_rate"].split("/"))
    lengths = {s["codec_type"]: float(s["duration"]) for s in info["streams"]}
    wanted = ["video", "audio"] if context.mode == "narrated" else ["video"]
    log = run_tool("ffmpeg", "-hide_banner", "-nostats", "-i", str(video), "-an", "-vf", "blackdetect=d=0.5:pix_th=0.02", "-f", "null", "-", timeout=1800).stderr
    black = re.findall(r"black_start:([\d.]+)", log)
    low, high = context.cfg.limits["narrated_seconds" if context.mode == "narrated" else "text_led_seconds"]
    kept = [QaCheck("technical", "whole length", low <= lengths["video"] <= high, f"{lengths['video']:.0f} s; it must be {low} to {high} s")] if context.whole else []
    return [
        *kept,
        QaCheck("technical", "picture format", (picture["codec_name"], picture["pix_fmt"]) == ("h264", "yuv420p"), f"{picture['codec_name']}, {picture['pix_fmt']}"),
        QaCheck("technical", "picture size", (picture["width"], picture["height"]) == (want["width"], want["height"]), f"{picture['width']}x{picture['height']}"),
        QaCheck("technical", "frame rate", top == want["fps"] * bottom, f"{top / bottom:g} a second"),
        QaCheck("technical", "length", all(abs(length - context.seconds) <= SYNC for length in lengths.values()),
                f"{', '.join(f'{kind} {length:.2f} s' for kind, length in lengths.items())}; planned {context.seconds:.2f} s"),
        QaCheck("audio", "sound", sorted(kinds) == sorted(wanted), f"has {', '.join(kinds)}; a {context.mode} video needs {', '.join(wanted)}"),
        QaCheck("visual", "black frames", not black, f"black at {', '.join(black)} s" if black else "none"),
    ]


def _sound_checks(video: Path, info: dict, speech: list[tuple[float, float]]) -> list[QaCheck]:
    """Quiet between sentences is planned. Quiet while something is said means the voice dropped out."""
    length = float(next(s for s in info["streams"] if s["codec_type"] == "audio")["duration"])
    log = _listen(video, "silencedetect=noise=-50dB:d=0.1,volumedetect")
    starts, ends = (list(map(float, re.findall(rf"silence_{edge}: (-?[\d.]+)", log))) for edge in ("start", "end"))
    quiet, peak = list(zip(starts, ends + [length])), _loudest(log)

    def shared(a: tuple[float, float], b: tuple[float, float]) -> float:
        return max(0.0, min(a[1], b[1]) - max(a[0], b[0]))

    silent = [f"{gap[0]:.2f}" for gap in quiet if sum(shared(gap, said) for said in speech) > LONGEST_SILENCE]
    unheard = [f"{said[0]:.2f}" for said in speech if sum(shared(gap, said) for gap in quiet) >= UNHEARD * (said[1] - said[0])]
    end = _loudest(_listen(video, f"atrim=start={max(0.0, length - 0.02):.4f},volumedetect"))
    return [
        QaCheck("audio", "silent stretches", not silent, f"over {LONGEST_SILENCE} s of a sentence, from {', '.join(silent)} s" if silent else f"none over {LONGEST_SILENCE} s where something is said"),
        QaCheck("audio", "every sentence is heard", not unheard, f"nothing at {', '.join(unheard)} s" if unheard else f"{len(speech)} sentences"),
        QaCheck("audio", "clipping", peak < 0, f"loudest point {peak:g} dB"),
        QaCheck("audio", "ending", end <= ENDING_DB, f"the last moment is at {end:g} dB" + ("" if end <= ENDING_DB else ", so speech may be cut off")),
    ]


def _caption_checks(vtt: Path, length: float, context: QaContext) -> list[QaCheck]:
    try:
        cues = parse_vtt(vtt)
    except (UserError, OSError, UnicodeDecodeError) as problem:
        return [QaCheck("captions", "caption file", False, str(problem))]
    look, fastest = context.theme["captions"], context.cfg.limits["caption_max_cps" if context.mode == "narrated" else "text_led_cps"]

    def check(name: str, wrong: list, good: str) -> QaCheck:
        shown = "; ".join(f"{cue.start:.2f} s: {' '.join(cue.lines)}" for cue in wrong[:3])
        return QaCheck("captions", name, not wrong, f"{len(wrong)} wrong, like {shown}" if wrong else good)

    def fits(cue) -> bool:
        return len(cue.lines) <= look["max_lines"] and all(len(line) <= look["max_chars"] or " " not in line for line in cue.lines)

    frame = 1 / context.cfg.video["fps"]  # captions start and end on whole frames
    timed = [cue for cue in cues if cue.end > cue.start]
    said = " ".join(" ".join(cue.lines) for cue in cues)
    return [
        QaCheck("captions", "caption file", bool(cues), f"{len(cues)} captions"),
        check("caption times", [c for c in cues if c.end <= c.start], "each ends after it starts"),
        check("caption order", [b for a, b in zip(cues, cues[1:]) if b.start < max(a.start, a.end) - 1e-6], "in order, none overlap"),
        check("captions inside the video", [c for c in cues if c.end > length + SYNC], "all inside"),
        check("caption reading speed", [c for c in timed if sum(map(len, c.lines)) / (c.end - c.start + frame) > fastest], f"at most {fastest} characters a second"),
        check("caption size", [c for c in cues if not fits(c)], f"at most {look['max_lines']} lines of {look['max_chars']}"),
        QaCheck("captions", "every word is captioned", said.split() == context.words.split(), f"{len(said.split())} words, script has {len(context.words.split())}"),
    ]


def run_qa(video: Path, vtt: Path, context: QaContext) -> QaReport:
    try:
        info = probe(video)
        run_tool("ffmpeg", "-v", "error", "-xerror", "-i", str(video), "-f", "null", "-", timeout=1800)
        if not any(s["codec_type"] == "video" for s in info["streams"]):
            raise UserError("There's no picture in it.")
    except UserError as problem:
        return QaReport([QaCheck("technical", "opens and plays", False, str(problem))])
    checks = [QaCheck("technical", "opens and plays", True, "every frame decodes"), *_picture_checks(video, info, context)]
    if context.mode == "narrated" and any(s["codec_type"] == "audio" for s in info["streams"]):
        checks += _sound_checks(video, info, context.speech)
    return QaReport(checks + _caption_checks(vtt, float(info["format"]["duration"]), context))


def report_markdown(report: QaReport) -> str:
    rows = [f"| {'ok' if c.ok else 'FAILED'} | {c.group} | {c.name} | {as_markdown(c.detail)} |" for c in report.checks]
    return "\n".join([f"# QA {'passed' if report.passed else 'FAILED'}", "", DISCLAIMER, "", "| Result | Kind | Check | Found |", "|---|---|---|---|", *rows]) + "\n"
