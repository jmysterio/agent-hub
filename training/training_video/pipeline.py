"""The order of the work: voice, timing, captions, pictures, scenes, sound, one file, checks."""
from __future__ import annotations

import json
import shutil
from concurrent.futures import ThreadPoolExecutor
from dataclasses import asdict, dataclass
from datetime import datetime, timezone
from pathlib import Path
from typing import Callable

from .approval import PRONUNCIATION, Approval, ask_github, verify_approval
from .assemble import build_audio, join, render_scene
from .assets import check_assets
from .captions import Cue, SceneTimeline, Span, scene_timeline, shift, write_ass, write_vtt
from .config import Config, UserError, read_json
from .contract import Finding, check_script, content_hash, load_script
from .evidence import app_drift, check_evidence, fetch_sources, git, load_evidence
from .qa import QaCheck, QaContext, QaReport, report_markdown, run_qa
from .review import Moment, contact_sheet, review_report
from .speech import Narration, Provider, default_providers, load_tts, narrate
from .store import Store, file_hash, text_hash
from .theme import load_theme
from .visuals import prepare_fonts, render_card, render_states

AT_ONCE = 3  # scenes
RECORDED = ("video_id", "version", "content_hash", "evidence_hash", "config_hashes", "tools", "stages", "outputs", "git_commit", "created")


@dataclass(frozen=True)
class RenderResult:
    video: Path
    vtt: Path
    manifest: Path
    qa: QaReport
    sheet: Path
    report: Path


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
    If nothing could be replaced, the old ones come back.
    """
    old, replaced = {target: target.with_name(f"{target.name}.old") for target in last}, False
    parts = {target: target.with_name(f"{target.name}.part") for target in files}
    try:
        for target, source in files.items():
            parts[target].write_text(source, encoding="utf-8", newline="\n") if isinstance(source, str) else shutil.copy(source, parts[target])
        for target in last:
            if target.exists():
                target.replace(old[target])
        for target in sorted(files, key=lambda path: path in last):
            parts[target].replace(target)
            replaced = True
    except PermissionError as problem:
        raise UserError(f"{problem.filename2 or problem.filename or 'A finished file'} is open in another program. "
                        "Close it and run this again. Nothing has to be made twice.") from None
    finally:
        for target, kept in old.items():
            if kept.exists() and not replaced:
                kept.replace(target)
        for part in [*parts.values(), *old.values()]:
            part.unlink(missing_ok=True)


def _card(name: str, seconds: float) -> tuple[SceneTimeline, str]:
    return SceneTimeline(seconds, [], [Span(0.0, seconds)], []), name


@dataclass(frozen=True)
class Settings:
    """What shapes a video besides its script. A render reads each file once, so what was approved is what it uses."""
    theme: dict
    tts: dict
    pronunciation: dict
    prints: dict[str, str]


def _settings(cfg: Config) -> Settings:
    read = {"theme": load_theme(cfg.repo), "tts": load_tts(cfg.repo), "pronunciation": read_json(cfg.repo / PRONUNCIATION)}
    return Settings(**read, prints={name: text_hash(json.dumps(data, sort_keys=True)) for name, data in (read | {"production": [cfg.video, cfg.limits]}).items()})


def _refuse_changes(video_id: str, script: dict, settings: Settings, cfg: Config) -> None:
    """What was checked and approved must be what the video is made with, and saving a file takes one second of a long render."""
    now, path = _settings(cfg).prints, f"training/videos/{video_id}/script.json"
    changed = [f"training/config/{name}.json" for name in now if now[name] != settings.prints[name]]
    if content_hash(load_script(cfg.repo / path)) != content_hash(script):
        changed.append(path)
    if changed:
        raise UserError(f"{' and '.join(changed)} changed while the video was being made, so nothing was saved. Run this again.")


def _errors(findings: list[Finding]) -> str:
    return "\n".join(f"  {f.where}: {f.message}" for f in findings if f.level == "error")


def _approve(video_id: str, script: dict, evidence: dict, settings: Settings, cfg: Config) -> Approval:
    """What only a finished video needs. A draft skips it, says so, and is never delivered."""
    if unreachable := fetch_sources(cfg):
        raise UserError("The evidence can't be checked against the newest repos:\n" + "\n".join(f"  {f.where}: {f.message}" for f in unreachable))
    if wrong := _errors(check_evidence(script, evidence, cfg)):
        raise UserError(f"The evidence doesn't hold any more:\n{wrong}")
    if wrong := _errors(app_drift(settings.theme, cfg)):
        raise UserError(f"The app looks different now, so training/config/theme.json has to follow first:\n{wrong}")
    return verify_approval(cfg.repo, f"training/videos/{video_id}/script.json", script, settings.pronunciation, ask_github)


def _record_checks(record: dict, script: dict, settings: Settings) -> list[QaCheck]:
    """Does the record tell the whole story, and is it still true?"""
    now, words = settings.prints, content_hash(script)
    changed = sorted(name for name in now if record.get("config_hashes", {}).get(name) != now[name])
    needed = {stage["name"] for stage in record.get("stages", [])} | ({"voice"} if record["mode"] == "narrated" else set())
    missing = sorted(name for name in needed if not record.get("tools", {}).get(name)) + [name for name in RECORDED if name not in record]
    missing += ["models"] if record["mode"] == "narrated" and not record.get("models") else []
    missing += ["approval"] if not record["draft"] and not record.get("approval") else []
    checks = [
        QaCheck("integrity", "same script", record.get("content_hash") == words, f"the script is {words[:12]}, this video was made from {str(record.get('content_hash'))[:12]}"),
        QaCheck("integrity", "same settings", not changed, f"changed since: {', '.join(changed)}" if changed else "unchanged since the render"),
        QaCheck("integrity", "complete record", not missing, f"missing: {', '.join(missing)}" if missing else "every tool, version and setting is there"),
    ]
    if not record["draft"] and record.get("approval"):
        given = record["approval"]
        checks.append(QaCheck("integrity", "approved words", given["content_hash"] == record["content_hash"], f"pull request {given['pr_number']}, merged by {given['merged_by']}"))
    return checks


def _stages(store: Store) -> list[dict]:
    """Each step once, in a steady order. It counts as saved only if it was never made in this run."""
    once: dict[tuple, bool] = {}
    for step in store.used:
        name = (step["name"], step["key"])
        once[name] = once.get(name, True) and step["cached"]
    return [{"name": name, "key": key, "cached": cached} for (name, key), cached in sorted(once.items())]


def render(video_id: str, *, draft: bool, text_led: bool, scene: str | None, cfg: Config, providers: list[Provider] | None = None,
           say: Callable[[str], None] = lambda line: None) -> RenderResult:
    if scene and not draft:
        raise UserError("One scene is never a finished video. Add --draft to look at it.")
    source = cfg.repo / "training/videos" / video_id
    whole, settings = load_script(source / "script.json"), _settings(cfg)
    proof = source / "evidence.json"
    evidence = load_evidence(proof) if proof.is_file() or not draft else {"claims": []}
    _refuse_errors(whole, cfg)
    approval = None if draft else _approve(video_id, whole, evidence, settings, cfg)
    if approval:
        _refuse_changes(video_id, whole, settings, cfg)
        say(f"Approved: pull request {approval.pr_number}, merged by {approval.merged_by}.")
    script, theme = _pick(whole, scene), settings.theme
    created = datetime.now(timezone.utc).isoformat(timespec="seconds")

    with Store(cfg, script["library"]["project"], video_id) as store:
        if text_led:
            told = Narration("text-led")
        else:
            say("Making the voice")
            told = narrate(script, settings.tts, settings.pronunciation, store, default_providers(settings.tts, cfg) if providers is None else providers)
        fonts = prepare_fonts(cfg, store, theme) / "ttf"
        parts = [(scene_timeline(part, told, cfg, theme, script["protected_terms"]), part) for part in script["scenes"]]
        if scene is None:
            parts = [_card("title", theme["intro"]["seconds"]), *parts, _card("closing", theme["outro"]["seconds"])]

        def film(numbered: tuple[int, tuple[SceneTimeline, dict | str]]) -> Path:
            number, (line, part) = numbered
            shots = [render_card(script, theme, cfg, store, draft)] if isinstance(part, str) else render_states(part, script, theme, cfg, store, draft)
            made = render_scene(line, [shot.frames for shot in shots], _captions(line.cues, theme, store), fonts, theme, cfg, store)
            say(f"Scene {number} of {len(parts)} is ready: {part if isinstance(part, str) else part['id']}")
            return made

        pool = ThreadPoolExecutor(AT_ONCE)
        try:
            films = list(pool.map(film, enumerate(parts, 1)))
        finally:
            pool.shutdown(cancel_futures=True)  # after a failure, scenes that haven't started are left for the next run

        lines, cues, speech, moments, begins = [line for line, _ in parts], [], [], [], 0.0
        for line, part in parts:
            cues += shift(line.cues, begins)
            speech += [(round(begins + span.start, 3), round(begins + span.end, 3)) for span in line.segments]
            name = part if isinstance(part, str) else part["id"]
            moments += [Moment(name, number, begins + state.start, begins + state.end) for number, state in enumerate(line.states, 1)]
            begins += line.duration
        wavs = [[] if isinstance(part, str) else [told.segments[f"{part['id']}/{s['id']}"] for s in part["segments"]] for _, part in parts] if told.segments else []
        say("Joining the scenes and checking the result")
        joined = join(films, build_audio(lines, wavs, cfg, store), cfg, store)

        folder = store.folder / "renders"
        folder.mkdir(exist_ok=True)
        name = "-".join(filter(None, [f"{script['library']['slug']}-v{script['version']}", scene, "text-led" if told.mode == "text-led" else None, "DRAFT" if draft else None]))
        video, vtt, manifest, report, page, sheet = (folder / f"{name}{ending}" for ending in (".mp4", ".vtt", ".json", "-qa.md", "-review.html", "-contact-sheet.png"))
        captions = store.stage("vtt", {"cues": [[c.start, c.end, c.lines] for c in cues]}, {"format": 1},
                               lambda work: write_vtt(cues, work / "captions.vtt")).outputs["captions.vtt"]
        pictures = contact_sheet(joined, moments, fonts, store)
        words = " ".join(s["text"] for part in script["scenes"] for s in part["segments"])
        record = {
            "video_id": video_id, "version": script["version"], "draft": draft, "mode": told.mode, "scenes": [s["id"] for s in script["scenes"]],
            "approval": asdict(approval) if approval else None,
            "content_hash": content_hash(whole), "evidence_hash": text_hash(json.dumps(evidence, sort_keys=True, ensure_ascii=False)), "config_hashes": settings.prints,
            "tools": dict(sorted(store.tools.items())), "models": settings.tts["providers"][told.provider]["models"] if told.provider else [],
            "voice": {"asked_for": not text_led, "provider": told.provider, "voice": told.voice}, "fallback": told.failures,
            "stages": _stages(store), "outputs": {video.name: file_hash(joined), vtt.name: file_hash(captions), sheet.name: file_hash(pictures.sheet)},
            "seconds": round(begins, 3), "words": words, "speech": speech, "git_commit": _commit(cfg.repo), "created": created,
        }
        qa = QaReport(run_qa(joined, captions, _context(record, cfg, theme)).checks + _record_checks(record, whole, settings))
        record["qa"] = {"passed": qa.passed, "checks": {c.name: c.ok for c in qa.checks}}
        warnings = {part["id"]: [f.message for f in check_script(whole, cfg) if f.where.startswith(f"scenes/{part['id']}/")] for part in script["scenes"]}
        status = "DRAFT. Not approved." if draft else f"Approved in pull request {approval.pr_number}."
        _refuse_changes(video_id, whole, settings, cfg)
        _publish({video: joined, vtt: captions, sheet: pictures.sheet, report: report_markdown(qa),
                  page: review_report(script, evidence, moments, pictures.stills, qa, status, cfg, warnings),
                  manifest: json.dumps(record, indent=2, ensure_ascii=False) + "\n"}, last=[report, page, manifest])
    return RenderResult(video, vtt, manifest, qa, sheet, page)


def _context(record: dict, cfg: Config, theme: dict) -> QaContext:
    return QaContext(record["mode"], record["seconds"], record["words"], cfg, theme, [tuple(span) for span in record["speech"]], len(record["scenes"]) > 1)


def _commit(repo: Path) -> str | None:
    """The tools' own version, and whether anything in it was changed since."""
    head = git(repo, "rev-parse", "HEAD")
    return head and head.strip() + (" with changes" if git(repo, "status", "--porcelain", "--", "training") else "")


def check_again(video_id: str, cfg: Config) -> list[tuple[Path, QaReport]]:
    """Run the checks on every render of this video that's still in the workspace."""
    script, done, settings = load_script(cfg.repo / "training/videos" / video_id / "script.json"), [], _settings(cfg)
    with Store(cfg, script["library"]["project"], video_id) as store:
        for path in sorted((store.folder / "renders").glob("*.json")):
            record = json.loads(path.read_text(encoding="utf-8"))
            if record["video_id"] != video_id:
                continue
            if "outputs" not in record:
                raise UserError(f"{path.name} was made by an older version of these tools. Render it again.")
            video, vtt = path.with_suffix(".mp4"), path.with_suffix(".vtt")
            other = [name for name, digest in record["outputs"].items() if not (path.parent / name).is_file() or file_hash(path.parent / name) != digest]
            same = QaCheck("technical", "same files as recorded", not other, f"changed or missing: {', '.join(other)}" if other else "unchanged since the render")
            checks = [same, *run_qa(video, vtt, _context(record, cfg, settings.theme)).checks, *_record_checks(record, script, settings)]
            if not record["draft"]:
                stale = _errors(check_evidence(script, load_evidence(cfg.repo / "training/videos" / video_id / "evidence.json"), cfg) + app_drift(settings.theme, cfg))
                checks.append(QaCheck("integrity", "facts and look are current", not stale, stale.strip() or "the evidence and the app's look still hold"))
            notes = path.with_name(f"{path.stem}-qa.md")
            _publish({notes: report_markdown(QaReport(checks))}, last=[notes])
            done.append((video, QaReport(checks)))
    if not done:
        raise UserError(f"There's no render of {video_id} yet. Run: training-video render {video_id} --draft")
    return done
