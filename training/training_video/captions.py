"""When each sentence, picture and caption shows, and the caption files."""
from __future__ import annotations

import html
import re
from dataclasses import dataclass, replace
from pathlib import Path

from .config import Config, UserError
from .contract import DEFAULT_PAD, MIN_SEGMENT_SECONDS
from .speech import Narration, wav_seconds

BREATH = 0.25  # seconds between two spoken sentences
SHORT_CUE = 25  # characters: a cue shorter than this joins its neighbour if both fit
NO_BREAK = "\u2060"  # word joiner: invisible, and stops ASS reading \n as a new line


@dataclass(frozen=True)
class Span:
    start: float
    end: float


@dataclass(frozen=True)
class Cue:
    start: float
    end: float
    lines: list[str]


@dataclass(frozen=True)
class SceneTimeline:
    duration: float
    segments: list[Span]
    states: list[Span]
    cues: list[Cue]


def _pieces(text: str, terms: list[str]) -> list[str]:
    """Words, with each protected term kept as one."""
    joined = "|".join(re.escape(t) for t in sorted(terms, key=len, reverse=True) if " " in t)
    if joined:
        text = re.sub(rf"(?<!\w)(?:{joined})(?!\w)", lambda m: m[0].replace(" ", "\0"), text)
    return [word.replace("\0", " ") for word in text.split()]


def _wrap(words: list[str], max_chars: int, max_lines: int) -> list[str] | None:
    """The words on as few lines as they need, evenly filled. None if they don't fit."""
    whole = " ".join(words)
    if len(whole) <= max_chars or len(words) == 1:  # a single word too long for a line can't be broken
        return [whole]
    if max_lines == 1:
        return None
    best = None
    for cut in range(1, len(words)):
        first, rest = " ".join(words[:cut]), _wrap(words[cut:], max_chars, max_lines - 1)
        if len(first) <= max_chars and rest:
            lines = [first, *rest]
            if best is None or max(map(len, lines)) < max(map(len, best)):
                best = lines
    return best


def _chunks(words: list[str], fits) -> list[list[str]]:
    """Split words into cues: at the end of a sentence, else a comma, else near the middle."""
    if fits(words):
        return [words]
    room = [n for n in range(1, len(words)) if fits(words[:n])] or [1]
    middle = min(len(words) / 2, room[-1])
    for ending in (r"[.!?][\"')]?$", r"[,;:]$", r""):
        cuts = [n for n in room if re.search(ending, words[n - 1])]
        if cuts:
            cut = min(cuts, key=lambda n: abs(n - middle))
            return [words[:cut], *_chunks(words[cut:], fits)]
    raise AssertionError("unreachable")


def caption_lines(text: str, terms: list[str], look: dict) -> list[list[str]]:
    """The text as caption cues, each a list of lines."""
    def wrap(words: list[str]) -> list[str] | None:
        return _wrap(words, look["max_chars"], look["max_lines"])

    joined: list[list[str]] = []
    for chunk in _chunks(_pieces(text, terms), wrap):
        short = joined and min(len(" ".join(joined[-1])), len(" ".join(chunk))) < SHORT_CUE
        if short and wrap(joined[-1] + chunk):
            joined[-1] = joined[-1] + chunk
        else:
            joined.append(chunk)
    return [wrap(chunk) or [" ".join(chunk)] for chunk in joined]


def scene_timeline(scene: dict, narration: Narration, cfg: Config, theme: dict, terms: list[str] = ()) -> SceneTimeline:
    """Seconds from the start of the scene, all on whole frames."""
    fps = cfg.video["fps"]

    def on_frame(seconds: float) -> float:
        return round(seconds * fps) / fps

    now, spans, cues = scene["timing"].get("pad_before", DEFAULT_PAD), [], []
    for segment in scene["segments"]:
        if narration.mode == "narrated":
            length, gap = wav_seconds(narration.segments[f"{scene['id']}/{segment['id']}"]), BREATH
        else:
            length, gap = max(MIN_SEGMENT_SECONDS, len(segment["text"]) / cfg.limits["text_led_cps"]), 0
        span = Span(on_frame(now), on_frame(now + length))
        spans.append(span)
        parts = caption_lines(segment["text"], list(terms), theme["captions"])
        sizes = [len(" ".join(lines)) for lines in parts]
        for number, lines in enumerate(parts):
            start, end = (span.start + (span.end - span.start) * sum(sizes[:n]) / sum(sizes) for n in (number, number + 1))
            cues.append(Cue(on_frame(start), on_frame(end), lines))
        now = span.end + gap
    duration = on_frame(spans[-1].end + scene["timing"].get("pad_after", DEFAULT_PAD))

    ids = [segment["id"] for segment in scene["segments"]]
    starts = [0.0] + [spans[ids.index(state["at_segment"])].start for state in scene["states"][1:]]
    states = [Span(start, end) for start, end in zip(starts, starts[1:] + [duration])]
    return SceneTimeline(duration, spans, states, cues)


def shift(cues: list[Cue], seconds: float) -> list[Cue]:
    return [replace(cue, start=cue.start + seconds, end=cue.end + seconds) for cue in cues]


def _clock(seconds: float, digits: int) -> str:
    units = round(seconds * 10 ** digits)
    whole, part = divmod(units, 10 ** digits)
    return f"{whole // 3600:02d}:{whole // 60 % 60:02d}:{whole % 60:02d}.{part:0{digits}d}"


def write_vtt(cues: list[Cue], path: Path) -> None:
    blocks = [f"{_clock(c.start, 3)} --> {_clock(c.end, 3)}\n" + "\n".join(html.escape(line, quote=False) for line in c.lines) for c in cues]
    Path(path).write_text("\n\n".join(["WEBVTT", *blocks]) + "\n", encoding="utf-8", newline="\n")


def parse_vtt(path: Path) -> list[Cue]:
    blocks = Path(path).read_text(encoding="utf-8").strip().split("\n\n")
    if blocks[0].split("\n")[0] != "WEBVTT":
        raise UserError(f"{path} isn't a WebVTT file.")
    cues = []
    for block in blocks[1:]:
        times, *lines = block.split("\n")
        match = re.fullmatch(r"(\d+):(\d\d):(\d\d\.\d{3}) --> (\d+):(\d\d):(\d\d\.\d{3})", times)
        if not match:
            raise UserError(f"{path} has a caption without times: {times}")
        h1, m1, s1, h2, m2, s2 = map(float, match.groups())
        cues.append(Cue(h1 * 3600 + m1 * 60 + s1, h2 * 3600 + m2 * 60 + s2, [html.unescape(line) for line in lines]))
    return cues


def _ass_text(line: str) -> str:
    return line.replace("\\", "\\" + NO_BREAK).replace("{", r"\{").replace("}", r"\}")


def _ass_color(value: str) -> str:
    red, green, blue = value[1:3], value[3:5], value[5:7]
    return f"&H00{blue}{green}{red}"


def write_ass(cues: list[Cue], theme: dict, path: Path) -> None:
    look, canvas, color = theme["captions"], theme["canvas"], theme["colors"]
    size = theme["type"]["sizes"]["caption"]
    margin = max(0, (look["band_px"] - size * look["max_lines"]) // 2)  # to FFmpeg a font size is the height of a whole line
    head = f"""[Script Info]
ScriptType: v4.00+
PlayResX: {canvas["width"]}
PlayResY: {canvas["height"]}
WrapStyle: 2
ScaledBorderAndShadow: yes

[V4+ Styles]
Format: Name, Fontname, Fontsize, PrimaryColour, OutlineColour, BackColour, Bold, BorderStyle, Outline, Shadow, Alignment, MarginL, MarginR, MarginV
Style: Caption,{theme["type"]["sans"]} SemiBold,{size},{_ass_color(color["text"])},{_ass_color(color["bg"])},{_ass_color(color["bg"])},0,1,{look["outline_px"]},0,2,40,40,{margin}

[Events]
Format: Layer, Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text
"""
    rows = [f"Dialogue: 0,{_clock(c.start, 2)[1:]},{_clock(c.end, 2)[1:]},Caption,,0,0,0,,"
            + r"\N".join(_ass_text(line) for line in c.lines) for c in cues]
    Path(path).write_text(head + "\n".join(rows) + "\n", encoding="utf-8", newline="\n")
