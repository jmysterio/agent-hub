import re

import pytest
from conftest import errors, make_segment, write_json

from training_video.config import UserError
from training_video.contract import check_script, content_hash, estimate_seconds, load_script, to_markdown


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


@pytest.mark.parametrize(("mode", "state", "ok"), [
    ("presentation", {}, True),
    ("animated-explainer", {}, False),
    ("animated-explainer", {"diagram": "flow"}, False),
    ("animated-explainer", {"diagram": "flow", "highlight": ["app"]}, True),
    ("technical-deep-dive", {}, False),
    ("technical-deep-dive", {"diagram": "flow"}, False),
    ("technical-deep-dive", {"diagram": "flow", "highlight": ["app"]}, True),
    ("technical-deep-dive", {"code": {"language": "json", "text": "{}"}}, True),
])
def test_a_scene_looks_like_the_style_it_is_marked_as(video, cfg, mode, state, ok):
    video["scenes"][0]["mode"] = mode
    video["scenes"][0]["states"][0].update(state)
    assert errors(check_script(video, cfg)) == ([] if ok else ["scenes/intro/mode"])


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


PART = {"x": 100, "y": 50, "w": 800, "h": 300}


def zoom_without_a_crop(v): shot(v, demo_data=True, zoom=PART)
def zoom_outside_the_crop(v): shot(v, demo_data=True, crop=PART, zoom=PART | {"x": 101})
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
    (zoom_without_a_crop, "scenes/intro/states/1"),
    (zoom_outside_the_crop, "scenes/intro/states/1"),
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


def test_a_sentence_without_evidence_is_pointed_out(video, cfg):
    video["scenes"][0]["segments"][1].update(kind="transition", claims=[])
    found = check_script(video, cfg)
    assert [(f.level, f.where) for f in found] == [("warning", "scenes/intro/segments/s2")]
    assert "Every repo follows it." in found[0].message
    assert "Every repo follows it. (no evidence)" in to_markdown(video, {"claims": []}, cfg)


@pytest.mark.parametrize("word,ok", [("NEON//OPS", True), ("CI", True), ("never", False), ("reads GitHub", False)])
def test_pronunciation_is_for_names_only(video, cfg, word, ok):
    video["scenes"][1]["pronunciation"] = {word: "something else"}
    assert errors(check_script(video, cfg)) == ([] if ok else ["scenes/flow/pronunciation"])
    assert "something else" in to_markdown(video, {"claims": []}, cfg)


def test_markdown_shows_the_code_and_the_crop(video, cfg):
    shot(video, demo_data=True, crop={"x": 1, "y": 2, "w": 30, "h": 40}, zoom={"x": 3, "y": 4, "w": 5, "h": 6}, code={"language": "python", "text": "print('hi')", "lines": [1]})
    text = to_markdown(video, {"claims": []}, cfg)
    assert "print('hi')" in text and "line 1" in text
    assert "the part 30 by 40 at 1, 2; then closer on 5 by 6 at 3, 4" in text


@pytest.mark.parametrize("label", ["clone <repo> now", "<b>bold</b>", r"C:\new", "a &lt; b", "a #35; b"])
def test_a_diagram_label_mermaid_would_change_is_refused(video, cfg, label):
    video["diagrams"]["flow"] = f'flowchart LR\n  hub["{label}"] <--> app["one<br/>two & three"]'
    assert errors(check_script(video, cfg)) == ["diagrams/flow"]


@pytest.mark.parametrize("source", ['%%{init: {"themeCSS": "text {display: none}"}}%%\nflowchart LR\n  hub --> app', "---\ntitle: x\n---\nflowchart LR\n  hub --> app"])
def test_a_diagram_cannot_bring_its_own_look(video, cfg, source):
    video["diagrams"]["flow"] = source
    assert errors(check_script(video, cfg)) == ["diagrams/flow"]


@pytest.mark.parametrize("line", ['app@{ img: "http://127.0.0.1/x.png", label: "x" }', 'app @{ icon: "fa:x" }', 'app["`![x](http://127.0.0.1/x.png)`"]',
                                  "style app fill:url(http://127.0.0.1/x)", "classDef a fill:red", 'click app "https://example.com"', "linkStyle 0 stroke:red"])
def test_a_diagram_cannot_bring_pictures_links_or_styles(video, cfg, line):
    video["diagrams"]["flow"] += f"\n  {line}"
    assert errors(check_script(video, cfg)) == ["diagrams/flow"]


def test_hash_covers_how_a_name_is_said(video):
    before = content_hash(video)
    video["scenes"][0]["pronunciation"] = {"Agent Hub": "Something else entirely"}
    assert content_hash(video) != before


CLOSES = "\n```\n<!--"


def in_a_diagram(v, c): v["diagrams"]["flow"] += CLOSES
def in_a_picture_path(v, c): v["assets"] = [{"id": "dash", "path": f"a`{CLOSES}", "source": "x", "licence": "x", "sha256": "0" * 64}]
def in_a_description(v, c): v["description"] = "x\n\n<!--"
def in_an_objective(v, c): v["learning_objectives"] = [f"x{CLOSES}"]
def in_a_segment(v, c): v["scenes"][0]["segments"][0]["text"] += CLOSES
def in_code(v, c): v["scenes"][0]["states"][0]["code"] = {"language": f"x{CLOSES}", "text": f"x{CLOSES}\r# y\x0b# z"}
def in_a_claim(v, c): c.update(claim=f"x{CLOSES}", path=f"a)\n\n{CLOSES}.md", repo=f"x{CLOSES}", anchor={"type": "heading", "value": CLOSES})


@pytest.mark.parametrize("hide", [in_a_diagram, in_a_picture_path, in_a_description, in_an_objective, in_a_segment, in_code, in_a_claim], ids=lambda f: f.__name__)
def test_nothing_in_a_script_can_hide_the_rest_of_the_page(video, cfg, hide):
    """What the owner reads before a merge has to show everything, the evidence most of all."""
    claim = {"id": "c1", "claim": "The hub holds one process", "repo": "agent-hub", "path": "README.md",
             "anchor": {"type": "heading", "value": "Agent Hub"}, "commit": "a" * 40, "excerpt": "one process", "fingerprint": "f" * 64}
    plain = to_markdown(video, {"claims": [dict(claim)]}, cfg)
    hide(video, claim)
    page, fence = to_markdown(video, {"claims": [claim]}, cfg), None
    shown = []
    for line in page.splitlines():
        ticks = re.match(r"`{3,}", line)
        if fence is None and ticks:
            fence = ticks[0]
        elif fence and line.strip() == fence:
            fence = None
        elif fence is None and not line.startswith("      "):
            shown.append(line)
    assert fence is None and not any(re.search(r"(?<!\\)<!--", re.sub(r"(`+).*?\1", "", line)) for line in shown)
    headings = [line for line in plain.splitlines() if line.startswith("## ")]
    assert [line for line in shown if line.startswith("## ") and line != "## Pictures"] == headings
    assert any(line.startswith("- **c1**") for line in shown)
