import hashlib
import json
import shutil
from collections import Counter
from dataclasses import replace
from pathlib import Path

import pytest
from conftest import TRAINING, write_json
from test_assets import chunk, png
from test_speech import Voice as AnyVoice
from test_speech import write_wav

from training_video import cli, pipeline
from training_video.approval import Approval, ApprovalError
from training_video.captions import parse_vtt
from training_video.config import UserError
from training_video.contract import content_hash, error, load_script
from training_video.doctor import find_browser
from training_video.store import text_hash

pytestmark = pytest.mark.skipif(
    not (shutil.which("ffmpeg") and shutil.which("node") and find_browser() and (TRAINING / "node_modules/@marp-team").is_dir()),
    reason="a whole scene needs FFmpeg, Node, npm ci in training/, and Chrome or Edge")


@pytest.fixture
def hub(cfg, video):
    for name in ("node_modules", "render", "package-lock.json"):
        (cfg.repo / "training" / name).symlink_to(TRAINING / name)
    write_json(cfg.repo / "training/videos/tiny-overview/script.json", video)
    cfg.video["preset"] = "ultrafast"
    return cfg


def Voice(name, fail=0):
    return AnyVoice(name, fail, write=lambda path: write_wav(path, seconds=2))


def render(cfg, voices, **options):
    return pipeline.render("tiny-overview", cfg=cfg, providers=voices, **{"draft": True, "text_led": False, "scene": "intro"} | options)


def test_one_scene_with_a_voice(hub):
    made = render(hub, [Voice("kokoro")])
    assert made.qa.passed, [c for c in made.qa.checks if not c.ok]
    assert made.video.name == "Tiny-Overview-v1.0-intro-DRAFT.mp4" and hub.workspace in made.video.parents
    record = json.loads(made.manifest.read_text(encoding="utf-8"))
    assert (record["mode"], record["draft"], record["voice"]["provider"], record["approval"]) == ("narrated", True, "kokoro", None)
    assert "DRAFT" not in made.vtt.read_text(encoding="utf-8")
    assert [" ".join(c.lines) for c in parse_vtt(made.vtt)] == ["Agent Hub holds one process.", "Every repo follows it."]


def test_no_voice_still_makes_a_video(hub):
    made = render(hub, [Voice("kokoro", fail=99), Voice("piper", fail=99)])
    assert made.qa.passed and "text-led" in made.video.name
    record = json.loads(made.manifest.read_text(encoding="utf-8"))
    assert record["mode"] == "text-led" and [f["provider"] for f in record["fallback"]] == ["kokoro", "piper"]


def test_asking_for_text_led_never_starts_a_voice(hub):
    voice = Voice("kokoro")
    assert render(hub, [voice], text_led=True).qa.passed and voice.said == []


def test_the_second_time_nothing_is_made_again(hub, monkeypatch):
    first = render(hub, [Voice("kokoro")])
    monkeypatch.setattr(pipeline.Store, "_saved", lambda self, folder, key, real=pipeline.Store._saved: real(self, folder, key) or pytest.fail(f"{folder} was made again"))
    assert render(hub, [Voice("kokoro")]).video == first.video


YES = Approval(12, "https://github.com/o/hub/pull/12", "a" * 40, "b" * 40, "", "owner")


@pytest.fixture
def approved(hub, video, monkeypatch):
    """The owner merged this script, the evidence holds, and the look is the app's."""
    write_json(hub.repo / "training/videos/tiny-overview/evidence.json", {"claims": []})
    monkeypatch.setattr(pipeline, "fetch_sources", lambda cfg: [])
    monkeypatch.setattr(pipeline, "check_evidence", lambda script, evidence, cfg: [])
    monkeypatch.setattr(pipeline, "app_drift", lambda theme, cfg: [])
    monkeypatch.setattr(pipeline, "verify_approval", lambda repo, path, script, said, gh: replace(YES, content_hash=content_hash(script)))
    return hub


def whole(cfg, voices=None, **options):
    made = render(cfg, [Voice("kokoro")] if voices is None else voices, **{"scene": None} | options)
    return made, json.loads(made.manifest.read_text(encoding="utf-8"))


def fresh(record):
    """How many times each step was really done."""
    return Counter(stage["name"] for stage in record["stages"] if not stage["cached"])


def test_unapproved_script_does_not_render(approved, monkeypatch):
    def no(*_):
        raise ApprovalError("not-on-main", "It isn't on main.")
    monkeypatch.setattr(pipeline, "verify_approval", no)
    with pytest.raises(UserError, match="not-on-main"):
        whole(approved, draft=False)
    assert not list(approved.workspace.rglob("*.mp4")) and not list(approved.workspace.rglob("speech.wav"))


@pytest.mark.parametrize("check", ["check_evidence", "app_drift"])
def test_stale_facts_or_looks_stop_the_finished_video(approved, monkeypatch, check):
    monkeypatch.setattr(pipeline, check, lambda *_: [error("evidence/c1", "It moved.")])
    with pytest.raises(UserError, match="It moved"):
        whole(approved, draft=False)


def test_one_scene_is_never_a_finished_video(approved):
    with pytest.raises(UserError, match="--draft"):
        render(approved, [], draft=False)


def test_the_finished_video(approved):
    made, record = whole(approved, draft=False)
    assert made.qa.passed, [c for c in made.qa.checks if not c.ok]
    assert made.video.name == "Tiny-Overview-v1.0.mp4"
    assert [c.detail for c in made.qa.checks if c.name == "picture size"] == ["1920x1080"]
    beside = {f.name for f in made.video.parent.iterdir()}
    assert {"Tiny-Overview-v1.0-contact-sheet.png", "Tiny-Overview-v1.0-review.html"} <= beside
    assert record["draft"] is False and record["approval"]["pr_number"] == 12 and record["approval"]["merged_by"] == "owner"
    assert {"video_id", "version", "mode", "content_hash", "evidence_hash", "config_hashes", "tools", "models", "fallback", "stages",
            "outputs", "qa", "git_commit", "created"} <= record.keys()
    assert record["seconds"] == pytest.approx(10 + 4 * 0.3 + 3 * 2 + 0.25, abs=0.1)  # intro, outro, pauses, three sentences
    assert {"fonts", "slides", "diagram", "captions", "voice", "scene", "audio", "video"} <= {s["name"] for s in record["stages"]}
    assert set(record["outputs"]) == {made.video.name, made.vtt.name, "Tiny-Overview-v1.0-contact-sheet.png"}
    assert parse_vtt(made.vtt)[0].start == pytest.approx(4.3, abs=0.05)  # after the title
    [(_, again)] = pipeline.check_again("tiny-overview", approved)
    assert again.passed, [c for c in again.checks if not c.ok]
    assert fresh(whole(approved, draft=False)[1]) == {}


def test_draft_renders_and_says_so_everywhere(hub):
    made, record = whole(hub)
    assert made.qa.passed and "DRAFT" in made.video.name and record["draft"] and record["approval"] is None
    slides = [json.loads(p.read_text(encoding="utf-8")) for p in hub.cache.glob("slides/*/manifest.json")]
    texts = [text for stage in slides for text in stage["info"]["text"]]
    assert len(texts) == 3 and all("DRAFT" in text for text in texts)  # the card and two scenes
    assert "DRAFT" in made.report.read_text(encoding="utf-8")


def test_theme_change_keeps_voice_and_redoes_slides(hub):
    whole(hub)
    path = hub.repo / "training/config/theme.json"
    path.write_text(path.read_text(encoding="utf-8").replace("#F4F7F8", "#F4F7F9"), encoding="utf-8")
    redone = fresh(whole(hub)[1])
    assert redone["slides"] == 3 and redone["scene"] == 4 and "voice" not in redone and "audio" not in redone


def test_voice_change_redoes_audio_captions_scenes_not_slides(hub):
    whole(hub)
    path = hub.repo / "training/config/tts.json"
    path.write_text(path.read_text(encoding="utf-8").replace("am_onyx", "am_puck"), encoding="utf-8")
    redone = fresh(whole(hub, [AnyVoice("kokoro", write=lambda path: write_wav(path, seconds=3))])[1])
    assert redone["voice"] == 3 and redone["audio"] == 1 and redone["captions"] == 2 and redone["scene"] == 2 and "slides" not in redone


def test_editing_one_scene_redoes_only_that_scene_and_the_join(hub, video):
    whole(hub)
    video["scenes"][1]["segments"][0]["text"] = "NEON//OPS reads GitHub and it never writes."
    write_json(hub.repo / "training/videos/tiny-overview/script.json", video)
    # The test voice says everything the same way, so the sound track is the same too.
    assert fresh(whole(hub)[1]) == {"voice": 1, "captions": 1, "scene": 1, "video": 1, "vtt": 1, "contact-sheet": 1}


def test_failed_scene_resumes_from_there(hub, monkeypatch):
    real = pipeline.render_scene

    def broken(line, *rest):
        if len(line.segments) == 1:
            raise UserError("The disk fell over.")
        return real(line, *rest)
    monkeypatch.setattr(pipeline, "render_scene", broken)
    with pytest.raises(UserError, match="fell over"):
        whole(hub)
    monkeypatch.setattr(pipeline, "render_scene", real)
    made, record = whole(hub)
    assert made.qa.passed and fresh(record)["voice"] == 0 and fresh(record)["scene"] < 4


def test_fallback_is_in_the_manifest(hub):
    _, record = whole(hub, [Voice("kokoro", fail=99), Voice("piper")])
    assert [f["provider"] for f in record["fallback"]] == ["kokoro"] and record["voice"]["provider"] == "piper" and record["models"]


def test_a_script_edited_since_the_render_fails_the_checks(hub, video):
    render(hub, [], text_led=True)
    video["scenes"][0]["states"][0]["heading"] = "Another heading"
    write_json(hub.repo / "training/videos/tiny-overview/script.json", video)
    [(_, again)] = pipeline.check_again("tiny-overview", hub)
    assert [c.name for c in again.checks if not c.ok] == ["same script"]


def test_settings_changed_since_the_render_fail_the_checks(hub):
    render(hub, [], text_led=True)
    path = hub.repo / "training/config/theme.json"
    path.write_text(path.read_text(encoding="utf-8").replace("#00DFA5", "#00DFA6"), encoding="utf-8")
    [(_, again)] = pipeline.check_again("tiny-overview", hub)
    assert [c.name for c in again.checks if not c.ok] == ["same settings"]


def test_a_record_that_lacks_a_version_fails_the_checks(hub):
    made = render(hub, [], text_led=True)
    record = json.loads(made.manifest.read_text(encoding="utf-8"))
    record["tools"].pop("scene")
    write_json(made.manifest, record)
    [(_, again)] = pipeline.check_again("tiny-overview", hub)
    assert [c.name for c in again.checks if not c.ok] == ["complete record"]


def test_unknown_scene_lists_the_ones_there_are(hub):
    with pytest.raises(UserError, match="intro, flow"):
        render(hub, [], scene="nope")


def test_a_broken_script_is_not_rendered(hub, video):
    video["scenes"][0]["segments"][0]["claims"] = []
    write_json(hub.repo / "training/videos/tiny-overview/script.json", video)
    with pytest.raises(UserError, match="No evidence behind"):
        render(hub, [])


def test_commands_say_where_the_draft_is(hub, capsys, monkeypatch):
    monkeypatch.setattr(pipeline, "default_providers", lambda tts, cfg: [])
    local = json.loads((hub.repo / "training/config/production.local.json").read_text(encoding="utf-8"))
    write_json(hub.repo / "training/config/production.local.json", local | {"video": {"preset": "ultrafast"}})
    assert cli.main(["--repo", str(hub.repo), "render", "tiny-overview", "--draft", "--scene", "intro"]) == 0
    out = capsys.readouterr().out
    assert "DRAFT.mp4" in out and "QA passed" in out
    assert cli.main(["--repo", str(hub.repo), "qa", "tiny-overview"]) == 0
    next((hub.workspace / "projects/Tiny/renders").glob("*.vtt")).write_text("broken", encoding="utf-8")
    assert cli.main(["--repo", str(hub.repo), "qa", "tiny-overview"]) == 1


def test_a_file_that_is_open_elsewhere_leaves_no_old_pass_behind(hub, monkeypatch):
    made = render(hub, [], text_led=True)
    real = Path.replace

    def busy(self, target):
        if str(target).endswith(".vtt"):
            raise PermissionError("in use")
        return real(self, target)
    monkeypatch.setattr(Path, "replace", busy)
    with pytest.raises(UserError, match="open in another program"):
        render(hub, [], text_led=True)
    assert not made.manifest.exists() and not list(made.video.parent.glob("*-qa.md")) and not list(made.video.parent.glob("*.part"))


def test_qa_notices_a_swapped_file(hub):
    made = render(hub, [], text_led=True)
    made.vtt.write_text(made.vtt.read_text(encoding="utf-8") + "\n", encoding="utf-8")
    [(_, again)] = pipeline.check_again("tiny-overview", hub)
    assert [c.name for c in again.checks if not c.ok] == ["same files as recorded"]


def test_what_a_picture_file_says_about_itself_stays_out_of_the_video(hub, video):
    """A photo can hold the place it was taken."""
    place = b"GPSLatitude 41.40338 N"
    data = png(1200, 600)
    data = data[:33] + chunk(b"tEXt", b"Comment\0" + place) + chunk(b"eXIf", b"II*\0" + place) + data[33:]
    folder = hub.workspace / "projects/Tiny/visuals/imported"
    folder.mkdir(parents=True)
    (folder / "photo.png").write_bytes(data)
    video["assets"] = [{"id": "photo", "path": "photo.png", "source": "x", "licence": "own work", "sha256": hashlib.sha256(data).hexdigest()}]
    video["scenes"][0]["states"][0].update(screenshot="photo", demo_data=True)
    write_json(hub.repo / "training/videos/tiny-overview/script.json", video)
    render(hub, [], text_led=True)
    made = [p for p in (hub.workspace / "projects/Tiny/renders").iterdir() if p.is_file()]
    assert made and all(place not in p.read_bytes() for p in made)


def test_settings_that_change_while_it_renders_stop_it(approved, monkeypatch):
    """Whatever was checked and approved is what the video has to be made with."""
    said = approved.repo / "training/config/pronunciation.json"

    def verify(repo, path, script, said_now, gh):
        write_json(said, {"NEON//OPS": "something else"})  # saved while GitHub is being asked
        return replace(YES, content_hash=content_hash(script))
    monkeypatch.setattr(pipeline, "verify_approval", verify)
    with pytest.raises(UserError, match="pronunciation.*changed while"):
        whole(approved, draft=False)
    assert not list(approved.workspace.rglob("renders/*"))


def test_only_what_was_approved_reaches_the_video(approved):
    """Files changed after the approval, and put back before the end, are never looked at."""
    config, folder = approved.repo / "training/config", approved.repo / "training/videos/tiny-overview"
    files = [config / "pronunciation.json", config / "tts.json", config / "theme.json", folder / "evidence.json", folder / "script.json"]
    kept, voice = {file: file.read_bytes() for file in files}, Voice("kokoro")

    def swap(line):
        if line.startswith("Approved"):
            write_json(files[0], {"Agent Hub": "words nobody approved"})
            write_json(files[3], {"claims": [{"id": "c1", "claim": "Nobody checked this", "repo": "agent-hub", "path": "../x", "commit": "a" * 40, "anchor": {"value": "x"}}]})
            for file in (files[1], files[2], files[4]):
                file.write_text("{}", encoding="utf-8")
        elif line.startswith("Joining"):
            for file, data in kept.items():
                file.write_bytes(data)
    made = render(approved, [voice], draft=False, scene=None, say=swap)
    assert made.qa.passed and "words nobody approved" not in " ".join(voice.said)
    assert "Nobody checked this" not in made.report.read_text(encoding="utf-8")
    assert json.loads(made.manifest.read_text(encoding="utf-8"))["evidence_hash"] == text_hash(json.dumps({"claims": []}))


def test_the_approval_is_asked_for_what_will_be_said(approved, monkeypatch):
    asked = []
    monkeypatch.setattr(pipeline, "verify_approval", lambda repo, path, script, said, gh: asked.append((script, said)) or replace(YES, content_hash=content_hash(script)))
    whole(approved, draft=False, text_led=True)
    folder = approved.repo / "training"
    assert asked == [(load_script(folder / "videos/tiny-overview/script.json"), json.loads((folder / "config/pronunciation.json").read_text(encoding="utf-8")))]


def test_the_script_that_was_approved_is_the_one_that_renders(approved, monkeypatch):
    path = approved.repo / "training/videos/tiny-overview/script.json"
    good = json.loads(path.read_text(encoding="utf-8"))
    write_json(path, good | {"title": "Nobody approved this"})
    monkeypatch.setattr(pipeline, "fetch_sources", lambda cfg: write_json(path, good) or [])
    with pytest.raises(UserError, match="script.*changed while"):
        whole(approved, draft=False)
    assert not list(approved.workspace.rglob("renders/*"))


def test_a_video_that_is_open_keeps_its_record(tmp_path, monkeypatch):
    video, sheet, record = (tmp_path / name for name in ("a.mp4", "a.png", "a.json"))
    for file in (video, sheet, record):
        file.write_text("old", encoding="utf-8")
    swap = Path.replace

    def busy(self, target):
        if Path(target) == video:
            raise PermissionError(13, "in use", str(self), None, str(target))
        return swap(self, target)
    monkeypatch.setattr(Path, "replace", busy)
    with pytest.raises(UserError, match="a.mp4 is open"):
        pipeline._publish({video: "new", sheet: "new", record: "new"}, last=[record])
    assert {file.name: file.read_text(encoding="utf-8") for file in tmp_path.iterdir()} == {"a.mp4": "old", "a.png": "old", "a.json": "old"}
