"""The order of the work: voice, timing, captions, pictures, scenes, sound, one file, checks."""
from __future__ import annotations

import json
import shutil
from dataclasses import dataclass
from datetime import datetime, timezone
from pathlib import Path

from .assemble import build_audio, join, render_scene
from .assets import check_assets
from .captions import Cue, scene_timeline, shift, write_ass, write_vtt
from .config import Config, UserError
from .contract import check_script, content_hash, load_script
from .qa import QaCheck, QaContext, QaReport, report_markdown, run_qa
from .speech import Narration, Provider, default_providers, narrate
from .store import Store, file_hash
from .theme import load_theme
from .visuals import prepare_fonts, render_states


@dataclass(frozen=True)
class RenderResult:
    video: Path
    vtt: Path
    manifest: Path
    qa: QaReport


def _pick(script: dict, scene: str | None) -> dict:
    if scene is None:
        return script
    chosen = [s for s in script["scenes"] if s["id"] == scene]
    if not chosen:
        raise UserError(f"There's no scene {scene}. Scenes: {', '.join(s['id'] for s in script['scenes'])}.")
    return script | {"scenes": chosen}


def _refuse_errors(script: dict, cfg: Config) -> None:
    if wrong := [f for f in check_script(script, cfg) + check_assets(script, cfg) if f.level == "error"]:
        raise UserError("The script has errors:\n" + "\n".join(f"  {f.where}: {f.message}" for f in wrong))


def _captions(cues: list[Cue], theme: dict, store: Store) -> Path:
    def build(folder: Path) -> dict:
        write_ass(cues, theme, folder / "captions.ass")
        return {}
    said = [[cue.start, cue.end, cue.lines] for cue in cues]
    look = {key: theme[key] for key in ("captions", "canvas", "colors", "type")}
    return store.stage("captions", {"cues": said, "look": look}, {"format": 3}, build).outputs["captions.ass"]


def _publish(files: dict[Path, Path | str], last: list[Path]) -> None:
    """Put finished files in the renders folder, in place of an older draft of the same name.

    The files in `last` say that the others are good. They go first and come back last, so they never describe other files.
    """
    parts = {target: target.with_name(f"{target.name}.part") for target in files}
    try:
        for target, source in files.items():
            parts[target].write_text(source, encoding="utf-8", newline="\n") if isinstance(source, str) else shutil.copy(source, parts[target])
        for target in last:
            target.unlink(missing_ok=True)
        for target in sorted(files, key=lambda path: path in last):
            parts[target].replace(target)
    except PermissionError as problem:
        raise UserError(f"{problem.filename2 or problem.filename or 'A finished file'} is open in another program. "
                        "Close it and run this again. Nothing has to be made twice.") from None
    finally:
        for part in parts.values():
            part.unlink(missing_ok=True)


def render(video_id: str, *, draft: bool, text_led: bool, scene: str | None, cfg: Config, providers: list[Provider] | None = None) -> RenderResult:
    if not draft:
        raise UserError("Only drafts can be made so far: add --draft. The finished video comes with the next story, once the script is approved.")
    whole = load_script(cfg.repo / "training/videos" / video_id / "script.json")
    _refuse_errors(whole, cfg)
    script, theme = _pick(whole, scene), load_theme(cfg.repo)
    started = datetime.now(timezone.utc).isoformat(timespec="seconds")

    with Store(cfg, script["library"]["project"], video_id) as store:
        if text_led:
            told = Narration("text-led")
        else:
            told = narrate(script, cfg, store, default_providers(cfg) if providers is None else providers)
        fonts = prepare_fonts(cfg, store, theme) / "ttf"
        lines, films, cues, begins = [], [], [], 0.0
        for part in script["scenes"]:
            line = scene_timeline(part, told, cfg, theme, script["protected_terms"])
            shots = render_states(part, script, theme, cfg, store, draft)
            films.append(render_scene(line, [shot.frames for shot in shots], _captions(line.cues, theme, store), fonts, theme, cfg, store))
            cues += shift(line.cues, begins)
            lines.append(line)
            begins += line.duration
        wavs = [[told.segments[f"{part['id']}/{s['id']}"] for s in part["segments"]] for part in script["scenes"]] if told.segments else []
        film = join(films, build_audio(lines, wavs, cfg, store), cfg, store)

        folder = store.folder / "renders"
        folder.mkdir(exist_ok=True)
        name = "-".join(filter(None, [f"{script['library']['slug']}-v{script['version']}", scene, "text-led" if told.mode == "text-led" else None, "DRAFT"]))
        video, vtt, manifest = (folder / f"{name}{ending}" for ending in (".mp4", ".vtt", ".json"))
        captions = store.stage("vtt", {"cues": [[c.start, c.end, c.lines] for c in cues]}, {"format": 1},
                               lambda work: write_vtt(cues, work / "captions.vtt")).outputs["captions.vtt"]
        words = " ".join(s["text"] for part in script["scenes"] for s in part["segments"])
        qa = run_qa(film, captions, QaContext(told.mode, begins, words, cfg, theme))
        record = {
            "video_id": video_id, "version": script["version"], "draft": draft, "mode": told.mode, "scenes": [s["id"] for s in script["scenes"]],
            "script": content_hash(whole), "approval": None,
            "voice": {"asked_for": not text_led, "provider": told.provider, "voice": told.voice, "failures": told.failures},
            "seconds": round(begins, 3), "words": words, "tools": store.tools, "steps": store.used,
            "files": {video.name: file_hash(film), vtt.name: file_hash(captions)},
            "qa": {"passed": qa.passed, "checks": {c.name: c.ok for c in qa.checks}}, "started": started,
        }
        report = folder / f"{name}-qa.md"
        _publish({video: film, vtt: captions, report: report_markdown(qa),
                  manifest: json.dumps(record, indent=2, ensure_ascii=False) + "\n"}, last=[report, manifest])
    return RenderResult(video, vtt, manifest, qa)


def check_again(video_id: str, cfg: Config) -> list[tuple[Path, QaReport]]:
    """Run the checks on every render of this video that's still in the workspace."""
    script, done, theme = load_script(cfg.repo / "training/videos" / video_id / "script.json"), [], load_theme(cfg.repo)
    with Store(cfg, script["library"]["project"], video_id) as store:
        for path in sorted((store.folder / "renders").glob("*.json")):
            record = json.loads(path.read_text(encoding="utf-8"))
            if record["video_id"] != video_id:
                continue
            video, vtt = path.with_suffix(".mp4"), path.with_suffix(".vtt")
            other = [p.name for p in (video, vtt) if not p.is_file() or file_hash(p) != record["files"][p.name]]
            same = QaCheck("technical", "same files as recorded", not other, f"changed or missing: {', '.join(other)}" if other else "unchanged since the render")
            report = QaReport([same, *run_qa(video, vtt, QaContext(record["mode"], record["seconds"], record["words"], cfg, theme)).checks])
            notes = path.with_name(f"{path.stem}-qa.md")
            _publish({notes: report_markdown(report)}, last=[notes])
            done.append((video, report))
    if not done:
        raise UserError(f"There's no render of {video_id} yet. Run: training-video render {video_id} --draft")
    return done
