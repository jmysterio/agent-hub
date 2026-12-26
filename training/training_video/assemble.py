"""Turns pictures, captions and speech into video with FFmpeg.

Each step runs inside its own folder and uses plain file names there, so no folder name ever reaches a filter.
"""
from __future__ import annotations

import json
import re
import shutil
import wave
from pathlib import Path

from .captions import SceneTimeline
from .config import Config, UserError
from .run import run_tool
from .store import Store, file_hash

SILENCE = -70  # LUFS: a track measured at or below this has nothing to normalise


def ffmpeg_version() -> dict:
    return {"ffmpeg": run_tool("ffmpeg", "-version").stdout.splitlines()[0]}


def probe(path: Path) -> dict:
    return json.loads(run_tool("ffprobe", "-v", "error", "-show_streams", "-show_format", "-of", "json", str(path)).stdout)


def _check_font(log: str, family: str) -> None:
    """The caption filter quietly uses another font when it can't find ours, or when ours lacks a character."""
    used = re.findall(r"fontselect: \(.*?\) -> ([^,\s]+)", log)
    wanted = family.replace(" ", "").lower()
    if not used or any(wanted not in name.replace(" ", "").replace("-", "").lower() for name in used):
        raise UserError(f"The captions weren't drawn in {family}, but in: {', '.join(sorted(set(used))) or 'no font at all'}. "
                        "Either its file is missing, or a caption has a character it doesn't have.")


def camera_times(length: float, first: bool, zoom: dict, fps: int) -> tuple[float, float, float] | None:
    """How long a picture is seen whole, then close, then whole again. None if there's no time for the camera to move."""
    before, after = zoom["wide_first"] if first else zoom["wide_before"], zoom["wide_after"]
    away = min(length * (1 - zoom["wide_share"]), length - before - after)  # both moves, and the stay between them
    stay = away - 2 * (zoom["seconds"] + 1 / fps)
    if stay < zoom["shortest_stay"]:
        return None
    stay = int(stay * fps) / fps
    return round((length - stay - after) * fps) / fps - 2 * (round(zoom["seconds"] * fps) + 1) / fps, stay, after


def _filters(timeline: SceneTimeline, moving: list[bool], theme: dict, fps: int) -> str:
    """Pictures that cross-fade when their sentence starts, a fade at both ends, and captions on top."""
    cross, fade = theme["transitions"]["state_seconds"], theme["transitions"]["scene_seconds"]
    ground = theme["colors"]["bg"].replace("#", "0x")
    steps, last = [], len(timeline.states) - 1
    for number, state in enumerate(timeline.states):
        length = state.end - state.start + (cross if number < last else 0)
        steps.append(f"[{number}:v]scale=out_color_matrix=bt709:out_range=tv,format=yuv420p[s{number}]")
        if times := moving[number] and camera_times(state.end - state.start, number == 0, theme["zoom"], fps):
            before, stay, _ = times
            steps.append(f"[s{number}]split[there{number}][back{number}]")
            steps.append(f"[there{number}]tpad=start_mode=clone:start_duration={before:.6f}:stop_mode=clone:stop_duration={stay:.6f}[in{number}]")
            steps.append(f"[back{number}]reverse,tpad=stop_mode=clone:stop_duration={length:.6f}[out{number}]")
            steps.append(f"[in{number}][out{number}]concat=n=2:v=1,trim=duration={length:.6f},settb=1/{fps}[p{number}]")
        else:
            steps.append(f"[s{number}]trim=end_frame=1,tpad=stop_mode=clone:stop_duration={length:.6f},trim=duration={length:.6f}[p{number}]")
    shown = "p0"
    for number in range(1, len(timeline.states)):
        steps.append(f"[{shown}][p{number}]xfade=transition=fade:duration={cross}:offset={timeline.states[number].start:.6f}[x{number}]")
        shown = f"x{number}"
    steps.append(f"[{shown}]fade=t=in:st=0:d={fade}:color={ground},fade=t=out:st={timeline.duration - fade:.6f}:d={fade}:color={ground},"
                 "subtitles=captions.ass:fontsdir=fonts,format=yuv420p[out]")
    return ";".join(steps)


def render_scene(timeline: SceneTimeline, shots: list[list[Path]], ass: Path, fonts: Path, theme: dict, cfg: Config, store: Store) -> Path:
    """One scene, without sound. A state with several pictures has a camera that moves closer and back, one picture per frame."""
    video, frames = cfg.video, round(timeline.duration * cfg.video["fps"])
    filters = _filters(timeline, [len(pictures) > 1 for pictures in shots], theme, video["fps"])

    def build(folder: Path) -> dict:
        for number, pictures in enumerate(shots):
            for frame, png in enumerate(pictures):
                shutil.copy(png, folder / f"{number}-{frame:03d}.png")
        shutil.copy(ass, folder / "captions.ass")
        shutil.copytree(fonts, folder / "fonts")
        inputs = [part for number in range(len(shots)) for part in ("-framerate", str(video["fps"]), "-i", f"{number}-%03d.png")]
        done = run_tool("ffmpeg", "-hide_banner", "-nostats", "-v", "verbose", *inputs, "-filter_complex", filters, "-map", "[out]",
                        "-frames:v", str(frames), "-c:v", "libx264", "-preset", video["preset"], "-crf", str(video["crf"]),
                        "-r", str(video["fps"]), "-colorspace", "bt709", "-color_primaries", "bt709", "-color_trc", "bt709",
                        "-video_track_timescale", "30000", "scene.mp4", cwd=folder, timeout=3600)
        if timeline.cues:
            _check_font(done.stderr, theme["type"]["sans"])
        for left in folder.iterdir():
            if left.name != "scene.mp4":
                shutil.rmtree(left) if left.is_dir() else left.unlink()
        return {"seconds": timeline.duration}

    inputs = {"filters": filters, "frames": frames, "pictures": [[file_hash(p) for p in pictures] for pictures in shots], "captions": file_hash(ass),
              "fonts": [file_hash(p) for p in sorted(fonts.iterdir())], "video": video}
    return store.stage("scene", inputs, ffmpeg_version(), build).outputs["scene.mp4"]


def _lay_out(timelines: list[SceneTimeline], wavs: list[list[Path]], out: Path) -> None:
    """One recording with every sentence at its place and silence between them."""
    placed, start, rate = [], 0.0, None
    for timeline, scene in zip(timelines, wavs, strict=True):
        for span, path in zip(timeline.segments, scene, strict=True):
            with wave.open(str(path), "rb") as file:
                if rate not in (None, file.getframerate()):
                    raise UserError("The recordings have different sample rates, so they aren't all from one voice.")
                rate = file.getframerate()
                placed.append((start + span.start, file.readframes(file.getnframes())))
        start += timeline.duration
    track = bytearray(round(start * rate) * 2)
    for when, sound in placed:
        at = round(when * rate) * 2
        track[at:at + len(sound)] = sound
    with wave.open(str(out), "wb") as file:
        file.setnchannels(1)
        file.setsampwidth(2)
        file.setframerate(rate)
        file.writeframes(bytes(track))


def build_audio(timelines: list[SceneTimeline], wavs: list[list[Path]], cfg: Config, store: Store) -> Path | None:
    """The sound of the whole video at an even loudness, or None for a text-led one. `wavs` has each scene's sentences."""
    if not wavs:
        return None
    video = cfg.video
    goal = f"loudnorm=I={video['lufs']}:TP={video['true_peak']}:LRA=11"

    def build(folder: Path) -> dict:
        _lay_out(timelines, wavs, folder / "speech.wav")
        log = run_tool("ffmpeg", "-hide_banner", "-nostats", "-i", "speech.wav", "-af", f"{goal}:print_format=json", "-f", "null", "-", cwd=folder).stderr
        heard = json.loads(log[log.rindex("{"):log.rindex("}") + 1])
        if heard["input_i"] == "-inf" or float(heard["input_i"]) <= SILENCE:
            raise UserError("The narration is silent.")
        measured = (f":measured_I={heard['input_i']}:measured_TP={heard['input_tp']}:measured_LRA={heard['input_lra']}"
                    f":measured_thresh={heard['input_thresh']}:offset={heard['target_offset']}:linear=true")
        seconds = sum(t.duration for t in timelines)
        run_tool("ffmpeg", "-v", "error", "-i", "speech.wav", "-af", f"{goal}{measured},aresample={video['audio_rate']},apad,atrim=duration={seconds:.6f}",
                 "-ar", str(video["audio_rate"]), "-c:a", "pcm_s16le", "narration.wav", cwd=folder)
        (folder / "speech.wav").unlink()
        return {"seconds": seconds, "loudness_before": float(heard["input_i"])}

    places = [[t.duration, [s.start for s in t.segments]] for t in timelines]
    inputs = {"places": places, "speech": [[file_hash(p) for p in scene] for scene in wavs], "goal": goal, "rate": video["audio_rate"]}
    return store.stage("audio", inputs, ffmpeg_version(), build).outputs["narration.wav"]


def join(scenes: list[Path], audio: Path | None, cfg: Config, store: Store) -> Path:
    """The scenes one after another. The picture is copied as it is, so nothing is encoded twice."""
    def build(folder: Path) -> dict:
        for number, scene in enumerate(scenes):
            shutil.copy(scene, folder / f"{number}.mp4")
        (folder / "list.txt").write_text("".join(f"file '{n}.mp4'\n" for n in range(len(scenes))), encoding="utf-8", newline="\n")
        sound = ["-i", str(audio), "-map", "0:v", "-map", "1:a", "-c:a", "aac", "-b:a", f"{cfg.video['audio_kbps']}k"] if audio else ["-map", "0:v"]
        run_tool("ffmpeg", "-v", "error", "-f", "concat", "-i", "list.txt", *sound, "-c:v", "copy", "-movflags", "+faststart", "video.mp4", cwd=folder)
        for left in folder.iterdir():
            if left.name != "video.mp4":
                left.unlink()
        return {}

    inputs = {"scenes": [file_hash(p) for p in scenes], "audio": file_hash(audio) if audio else None, "kbps": cfg.video["audio_kbps"]}
    return store.stage("video", inputs, ffmpeg_version(), build).outputs["video.mp4"]
