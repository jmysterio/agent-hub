import hashlib

import pytest
from conftest import errors, make_segment, write_json

from training_video.config import UserError
from training_video.contract import (check_files, check_script, content_hash, estimate_seconds, load_script,
                                     to_markdown)


def set_words(video, words, pads):
    for scene in video["scenes"]:
        scene["timing"] = {"pad_before": pads, "pad_after": pads}
        scene["segments"] = scene["segments"][:1]
        scene["segments"][0]["text"] = " ".join(["word"] * (words // len(video["scenes"])))


def test_fixture_is_valid(video, cfg, tmp_path):
    write_json(tmp_path / "script.json", video)
    assert load_script(tmp_path / "script.json") == video
    assert check_script(video, cfg) == []


def test_schema_error_names_the_place(video, tmp_path):
    video["scenes"][1]["mode"] = "hologram"
    write_json(tmp_path / "script.json", video)
    with pytest.raises(UserError, match="scenes/1/mode"):
        load_script(tmp_path / "script.json")


def test_unknown_field_is_refused(video, tmp_path):
    video["scenes"][0]["sparkle"] = True
    write_json(tmp_path / "script.json", video)
    with pytest.raises(UserError, match="sparkle"):
        load_script(tmp_path / "script.json")


def test_claim_without_evidence_is_an_error(video, cfg):
    video["scenes"][0]["segments"][0]["claims"] = []
    assert errors(check_script(video, cfg)) == ["scenes/intro/segments/s1"]


def test_transition_may_have_no_claims(video, cfg):
    video["scenes"][0]["segments"][0].update(kind="transition", claims=[])
    assert not errors(check_script(video, cfg))


def test_hash_changes_with_words_not_with_timing(video):
    before = content_hash(video)
    video["scenes"][0]["timing"]["pad_after"] = 2.0
    video["scenes"][0]["pronunciation"] = {"CI": "C I"}
    video["production"]["notes"] = "again"
    assert content_hash(video) == before
    video["scenes"][0]["segments"][0]["text"] += " Always."
    assert content_hash(video) != before


def test_hash_covers_what_is_on_screen(video):
    before = content_hash(video)
    video["diagrams"]["flow"] += "\n  app --> you"
    assert content_hash(video) != before


def test_uncovered_subject_is_an_error(video, cfg):
    video["required_subjects"].append({"number": 9, "text": "x"})
    assert "required_subjects/9" in errors(check_script(video, cfg))


def test_150_words_is_a_minute(video, cfg):
    set_words(video, 150, pads=0)
    assert estimate_seconds(video, "narrated", cfg) == pytest.approx(60)


def test_text_led_uses_reading_speed_with_a_floor(video, cfg):
    set_words(video, 2, pads=0)
    video["scenes"][0]["segments"][0]["text"] = "x" * 150
    video["scenes"][1]["segments"][0]["text"] = "Hi."
    assert estimate_seconds(video, "text-led", cfg) == pytest.approx(10 + 1.5)


def shot(video, **state):
    video["assets"] = [{"id": "dash", "path": "assets/dash.png", "source": "demo", "licence": "own work", "sha256": "0" * 64}]
    video["scenes"][0]["states"][0].update(screenshot="dash", **state)


def duplicate_scene(v): v["scenes"][1]["id"] = "intro"
def duplicate_segment(v): v["scenes"][0]["segments"][1]["id"] = "s1"
def state_at_unknown_segment(v): v["scenes"][0]["states"].append({"at_segment": "s9", "heading": "x", "body": []})
def late_first_state(v): v["scenes"][0]["states"][0]["at_segment"] = "s2"
def long_segment(v): v["scenes"][0]["segments"][0] = make_segment("s1", " ".join(["word"] * 41))
def screenshot_without_demo_answer(v): shot(v)
def unknown_screenshot(v): v["scenes"][0]["states"][0].update(screenshot="nope", demo_data=True)
def unknown_diagram(v): v["scenes"][1]["states"][0]["diagram"] = "nope"
def highlight_naming_no_node(v): v["scenes"][1]["states"][0]["highlight"] = ["nope"]


def states_out_of_order(v):
    v["scenes"][0]["segments"].append(make_segment("s3", "Third."))
    first = v["scenes"][0]["states"][0]
    v["scenes"][0]["states"] = [first, dict(first, at_segment="s3"), dict(first, at_segment="s2")]


def asset_without_licence(v):
    shot(v, demo_data=True)
    del v["assets"][0]["licence"]


@pytest.mark.parametrize("breakage,where", [
    (duplicate_scene, "scenes/intro"),
    (duplicate_segment, "scenes/intro/segments/s1"),
    (state_at_unknown_segment, "scenes/intro/states/2"),
    (late_first_state, "scenes/intro/states/1"),
    (states_out_of_order, "scenes/intro/states/3"),
    (long_segment, "scenes/intro/segments/s1"),
    (screenshot_without_demo_answer, "scenes/intro/states/1"),
    (unknown_screenshot, "scenes/intro/states/1"),
    (unknown_diagram, "scenes/flow/states/1"),
    (highlight_naming_no_node, "scenes/flow/states/1"),
    (asset_without_licence, "assets/dash"),
], ids=lambda v: getattr(v, "__name__", ""))
def test_one_mistake_is_one_error(video, cfg, breakage, where):
    breakage(video)
    assert errors(check_script(video, cfg)) == [where]


def test_too_long_or_short_is_an_error(video, cfg):
    cfg.limits["narrated_seconds"] = [300, 420]
    assert errors(check_script(video, cfg)) == ["length/narrated"]


def test_intro_and_outro_count_towards_the_length(video, cfg):
    set_words(video, 50, pads=0)  # 20 s, and 10 s of intro and outro
    cfg.limits["narrated_seconds"] = [30, 31]
    assert "length/narrated" not in errors(check_script(video, cfg))


def test_changed_or_missing_picture_is_an_error(video, tmp_path):
    shot(video, demo_data=True)
    assert errors(check_files(video, tmp_path)) == ["assets/dash"]
    picture = tmp_path / "assets/dash.png"
    picture.parent.mkdir()
    picture.write_bytes(b"png")
    assert errors(check_files(video, tmp_path)) == ["assets/dash"]
    video["assets"][0]["sha256"] = hashlib.sha256(b"png").hexdigest()
    assert check_files(video, tmp_path) == []


def test_picture_outside_the_video_folder_is_refused(video, tmp_path):
    (tmp_path / "secret.png").write_bytes(b"png")
    shot(video, demo_data=True)
    video["assets"][0].update(path="../secret.png", sha256=hashlib.sha256(b"png").hexdigest())
    (tmp_path / "video").mkdir()
    assert errors(check_files(video, tmp_path / "video")) == ["assets/dash"]


def test_markdown_is_readable_and_complete(video, cfg):
    video["scenes"][0]["segments"][0]["text"] = "Use <repo> here."
    claim = {"id": "c1", "claim": "The hub holds one process", "repo": "agent-hub", "path": "README.md",
             "anchor": {"type": "heading", "value": "Agent Hub"}, "commit": "a" * 40,
             "excerpt": "one process", "fingerprint": "f" * 64}
    text = to_markdown(video, {"claims": [claim]}, cfg)
    assert r"Use \<repo\> here." in text
    assert "NEON//OPS reads GitHub and never writes." in text
    assert "Say what the hub does" in text
    assert f"https://github.com/jmysterio/agent-hub/blob/{'a' * 40}/README.md" in text
    assert content_hash(video)[:12] in text
