import hashlib
import json
import shutil
from pathlib import Path

import pytest
from conftest import TRAINING, write_json
from test_assets import chunk, png
from test_speech import Voice as AnyVoice
from test_speech import write_wav

from training_video import cli, pipeline
from training_video.captions import parse_vtt
from training_video.config import UserError
from training_video.doctor import find_browser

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
    assert record["mode"] == "text-led" and [f["provider"] for f in record["voice"]["failures"]] == ["kokoro", "piper"]


def test_asking_for_text_led_never_starts_a_voice(hub):
    voice = Voice("kokoro")
    assert render(hub, [voice], text_led=True).qa.passed and voice.said == []


def test_the_second_time_nothing_is_made_again(hub, monkeypatch):
    first = render(hub, [Voice("kokoro")])
    monkeypatch.setattr(pipeline.Store, "_saved", lambda self, folder, key, real=pipeline.Store._saved: real(self, folder, key) or pytest.fail(f"{folder} was made again"))
    assert render(hub, [Voice("kokoro")]).video == first.video


def test_only_drafts_for_now(hub):
    with pytest.raises(UserError, match="--draft"):
        render(hub, [], draft=False)


def test_unknown_scene_lists_the_ones_there_are(hub):
    with pytest.raises(UserError, match="intro, flow"):
        render(hub, [], scene="nope")


def test_a_broken_script_is_not_rendered(hub, video):
    video["scenes"][0]["segments"][0]["claims"] = []
    write_json(hub.repo / "training/videos/tiny-overview/script.json", video)
    with pytest.raises(UserError, match="No evidence behind"):
        render(hub, [])


def test_commands_say_where_the_draft_is(hub, capsys, monkeypatch):
    monkeypatch.setattr(pipeline, "default_providers", lambda cfg: [])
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
