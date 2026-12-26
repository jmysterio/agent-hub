"""What a person looks at after a render: one sheet with every picture, and a report scene by scene."""
from __future__ import annotations

import base64
import html
import shutil
from dataclasses import dataclass
from pathlib import Path

from .assemble import ffmpeg_version
from .config import Config
from .contract import clock, source_url
from .qa import DISCLAIMER, QaReport
from .run import run_tool
from .store import Store, file_hash

ACROSS = 5  # pictures in a row
SETTLED = 1.5  # seconds into a picture: its cross-fade is over, and the camera hasn't moved yet


@dataclass(frozen=True)
class Moment:
    """One picture of a scene, and when the whole video shows it."""
    scene: str
    number: int
    start: float
    end: float


@dataclass(frozen=True)
class Sheet:
    sheet: Path
    stills: list[Path]


def contact_sheet(video: Path, moments: list[Moment], fonts: Path, store: Store) -> Sheet:
    """One frame of the finished video for each picture, with its scene and time under it."""
    [font] = sorted(fonts.glob("*.ttf"))[:1]
    shots = [[f"{m.scene} {m.number}   {clock(m.start)}", round(m.start + min(SETTLED, (m.end - m.start) / 2), 3)] for m in moments]

    def build(folder: Path) -> dict:
        shutil.copy(font, folder / "font.ttf")
        for number, (label, when) in enumerate(shots, 1):
            (folder / "label.txt").write_text(label, encoding="utf-8")
            run_tool("ffmpeg", "-v", "error", "-ss", str(when), "-i", str(video), "-frames:v", "1", "-q:v", "3", "-vf", "scale=960:-2:out_range=full,format=yuvj420p",
                     f"{number:03d}.jpg", cwd=folder)
            run_tool("ffmpeg", "-v", "error", "-i", f"{number:03d}.jpg", "-frames:v", "1", "-vf",
                     "scale=480:270,pad=480:306:0:0:color=0x202020,drawtext=fontfile=font.ttf:textfile=label.txt:fontsize=20:fontcolor=white:x=8:y=278",
                     f"cell-{number:03d}.png", cwd=folder)
        across = min(ACROSS, len(shots))
        run_tool("ffmpeg", "-v", "error", "-i", "cell-%03d.png", "-frames:v", "1",
                 "-vf", f"tile={across}x{-(-len(shots) // across)}:padding=8:margin=8:color=0x202020", "sheet.png", cwd=folder)
        for left in [folder / "font.ttf", folder / "label.txt", *folder.glob("cell-*.png")]:
            left.unlink()
        return {}

    done = store.stage("contact-sheet", {"video": file_hash(video), "shots": shots, "font": file_hash(font)}, ffmpeg_version() | {"format": 1}, build)
    return Sheet(done.outputs["sheet.png"], [done.outputs[f"{number:03d}.jpg"] for number in range(1, len(shots) + 1)])


def review_report(script: dict, evidence: dict, moments: list[Moment], stills: list[Path], qa: QaReport, status: str, cfg: Config,
                  warnings: dict[str, list[str]] | None = None) -> str:
    """One page with everything in it, so it also opens on a phone: each scene's pictures, words, evidence, length and warnings."""
    claims, e = {claim["id"]: claim for claim in evidence["claims"]}, html.escape
    out = [f"<h1>{e(script['title'])}</h1>", f"<p><b>{e(status)}</b> QA {'passed' if qa.passed else 'FAILED'}. {e(DISCLAIMER)}</p>"]
    if wrong := [check for check in qa.checks if not check.ok]:
        out.append("<ul>" + "".join(f"<li class='bad'>{e(check.name)}: {e(check.detail)}</li>" for check in wrong) + "</ul>")
    for scene in script["scenes"]:
        mine = [(moment, still) for moment, still in zip(moments, stills, strict=True) if moment.scene == scene["id"]]
        begins, ends = mine[0][0].start, mine[-1][0].end
        out.append(f"<h2>{e(scene['title'])}</h2><p>From {clock(begins)}, {ends - begins:.0f} s, {e(scene['mode'])}</p>")
        out += [f"<li class='bad'>{e(warning)}</li>" for warning in (warnings or {}).get(scene["id"], [])]
        out.append("<div class='stills'>" + "".join(
            f"<figure><img alt='' src='data:image/jpeg;base64,{base64.b64encode(still.read_bytes()).decode()}'><figcaption>{clock(moment.start)}</figcaption></figure>"
            for moment, still in mine) + "</div>")
        for segment in scene["segments"]:
            proof = ", ".join(f"<a href='{e(source_url(claims[id], cfg))}'>{e(claims[id]['path'])}</a>" for id in segment["claims"] if id in claims)
            out.append(f"<p>{e(segment['text'])} <small>{proof or 'no evidence'}</small></p>")
    style = ("body{font:16px/1.5 system-ui,sans-serif;max-width:1000px;margin:0 auto;padding:16px;background:#050809;color:#F4F7F8}a{color:#00CFE8}small{color:#8FA3A8}"
             ".bad{color:#FF9F43}.stills{display:grid;grid-template-columns:repeat(auto-fill,minmax(280px,1fr));gap:12px}figure{margin:0}img{width:100%}")
    return (f"<!DOCTYPE html>\n<html lang='en'><head><meta charset='utf-8'><meta name='viewport' content='width=device-width'>"
            f"<title>{e(script['title'])}</title><style>{style}</style></head><body>\n" + "\n".join(out) + "\n</body></html>\n")
