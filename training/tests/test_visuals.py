"""These draw real slides, so they need Node, the packages in training/node_modules, and Chrome or Edge."""
import copy
import hashlib
import json
import re
import shutil
import socket
import struct
import subprocess
import threading
from http.server import BaseHTTPRequestHandler, HTTPServer

import pytest
from conftest import TRAINING
from test_assets import chunk, png
from test_captions import AWKWARD

from training_video import visuals
from training_video.config import UserError
from training_video.contract import check_script
from training_video.doctor import find_browser
from training_video.store import Store
from training_video.theme import load_theme
from training_video.visuals import _node, light_up, prepare_fonts, render_card, render_states

CAMERA = {"closer": [None], "sharpest": 2, "scale": 1, "most": 1, "text": 1, "font": 1, "frames": 1}
pytestmark = pytest.mark.skipif(
    not (shutil.which("node") and find_browser() and (TRAINING / "node_modules/@marp-team").is_dir()),
    reason="slides need Node, npm ci in training/, and Chrome or Edge")


@pytest.fixture
def drawn(cfg, video):
    for name in ("node_modules", "render", "package-lock.json"):
        (cfg.repo / "training" / name).symlink_to(TRAINING / name)
    theme = load_theme(cfg.repo)
    with Store(cfg, "Tiny", "tiny-overview") as store:
        def draw(scene=0, draft=False, **state):
            video["scenes"][scene]["states"][0].update(state)
            draw.shots = render_states(video["scenes"][scene], video, theme, cfg, store, draft)
            return [shot.still for shot in draw.shots]
        draw.store, draw.theme = store, theme
        yield draw


def shown(png):
    return json.loads((png.parent / "manifest.json").read_text(encoding="utf-8"))["info"]["text"][0]


def corner(png, x, y, wide, high):
    """The brightness of every pixel in a part of a picture."""
    return subprocess.run(["ffmpeg", "-v", "error", "-i", str(png), "-vf", f"crop={wide}:{high}:{x}:{y}", "-f", "rawvideo", "-pix_fmt", "gray", "-"],
                          capture_output=True, check=True).stdout


@pytest.mark.skipif(not shutil.which("ffmpeg"), reason="reads the pictures with FFmpeg")
def test_each_state_is_one_1080p_png(drawn, video):
    video["scenes"][0]["states"].append({"at_segment": "s2", "heading": "Second", "body": []})
    pngs = drawn()
    assert [p.name for p in pngs] == ["state-01.png", "state-02.png"]
    assert all(struct.unpack(">II", p.read_bytes()[16:24]) == (1920, 1080) for p in pngs)
    first, second = (corner(p, 80, 100, 900, 90) for p in pngs)
    assert max(first) > 200 < max(second) and first != second  # both headings are really there
    assert drawn()[0].stat().st_mtime_ns == pngs[0].stat().st_mtime_ns  # nothing changed, so nothing was drawn again


@pytest.mark.skipif(not shutil.which("ffmpeg"), reason="reads the pictures with FFmpeg")
def test_three_visual_styles(drawn, video, cfg):
    video["scenes"].append(copy.deepcopy(video["scenes"][0]) | {"id": "deep", "mode": "technical-deep-dive"})
    video["scenes"][2]["states"][0].update(body=[], code={"language": "json", "text": '{\n  "a": 1\n}', "lines": [2]})
    assert [s["mode"] for s in video["scenes"]] == ["presentation", "animated-explainer", "technical-deep-dive"]
    assert not [f for f in check_script(video, cfg) if f.where.endswith("/mode")]
    pictures = [drawn(scene=n)[0] for n in range(3)]
    slides = [re.search(r"<section.*?</section>", (p.parent / "deck.html").read_text(encoding="utf-8"), re.S)[0] for p in pictures]
    #        big words                       a diagram, one part lit          numbered lines, one lit
    marks = ['<ul class="body lead"', '<div class="diagram"', '<div class="on"']
    assert [[mark in slide for mark in marks] for slide in slides] == [[n == m for m in range(3)] for n in range(3)]
    colors, ours = drawn.theme["colors"], {drawn.theme["type"][kind] for kind in ("mono", "sans")}
    for picture in pictures:
        seen = subprocess.run(["ffmpeg", "-v", "error", "-i", str(picture), "-f", "rawvideo", "-pix_fmt", "rgb24", "-"], capture_output=True, check=True).stdout
        dots = {seen[i:i + 3] for i in range(0, len(seen), 3)}
        assert {bytes.fromhex(colors[name][1:]) for name in ("bg", "text")} <= dots
        css = (picture.parent / "theme.css").read_text(encoding="utf-8")
        assert set(re.findall(r'font-family: "([^"]+)"', css)) == ours  # and a slide in any other font is refused


def test_awkward_text_shows_literally(drawn):
    half = len(AWKWARD) // 2
    text = "".join(shown(drawn(heading="*not bold* # `x`", body=body)[0]) for body in (AWKWARD[:half], AWKWARD[half:]))
    text += shown(drawn(body=[], code={"language": "html", "text": "<b>\n\n---\n  {{x}}"})[0])
    for words in [*AWKWARD, "*not bold* # `x`", "<b>", "---", "  {{x}}"]:
        assert words in text


def test_overflowing_text_is_an_error(drawn):
    with pytest.raises(UserError, match="scenes/intro/states/1: .*below the slide"):
        drawn(body=["One more line of words"] * 60)


def test_a_line_that_runs_off_the_side_is_an_error(drawn):
    with pytest.raises(UserError, match="scenes/intro/states/1"):
        drawn(heading="x" * 80)


def test_content_in_the_caption_band_is_an_error(drawn):
    with pytest.raises(UserError, match="kept for captions"):
        drawn(body=["A line"] * 7)


def test_text_that_shrinks_too_far_is_an_error(drawn, video):
    names = "abcdefghij"
    video["diagrams"]["flow"] = "flowchart LR\n" + "\n".join(f'  {a}["Quite a long label"] --> {b}["Quite a long label"]' for a, b in zip(names, names[1:]))
    with pytest.raises(UserError, match="smallest allowed is 28"):
        drawn(scene=1, highlight=["a"])


def test_missing_screenshot_stops(drawn, video):
    video["assets"] = [{"id": "nope", "path": "nope.png", "source": "x", "licence": "x", "sha256": "0" * 64}]
    with pytest.raises(UserError, match="nope.png"):
        drawn(screenshot="nope", demo_data=True)


def test_draft_and_demo_data_are_labelled(drawn):
    assert "DRAFT" in shown(drawn(draft=True)[0]) and "DRAFT" not in shown(drawn()[0])
    assert "Demo data" in shown(drawn(demo_data=True)[0])


def test_a_picture_can_be_cropped_but_not_past_its_edge(drawn, video, cfg):
    png = drawn()[0].read_bytes()
    folder = cfg.workspace / "projects/Tiny/visuals/imported"
    folder.mkdir(parents=True)
    (folder / "own.png").write_bytes(png)
    video["assets"] = [{"id": "own", "path": "own.png", "source": "x", "licence": "x", "sha256": hashlib.sha256(png).hexdigest()}]
    slide = drawn(screenshot="own", demo_data=False, crop={"x": 100, "y": 50, "w": 800, "h": 300})[0]
    assert (slide.parent / "deck.html").read_text(encoding="utf-8").count('viewBox="100 50 800 300"') == 2  # shown, and cut off there
    with pytest.raises(UserError, match="outside the picture"):
        drawn(crop={"x": 1800, "y": 0, "w": 300, "h": 300})


def test_highlight_naming_no_node_is_an_error(drawn):
    assert "Agent Hub" in shown(drawn(scene=1)[0])
    with pytest.raises(UserError, match="nope"):
        drawn(scene=1, highlight=["nope"])


def test_a_broken_diagram_says_so(drawn, video):
    video["diagrams"]["flow"] = "flowchart LR\n  a[ --> "
    with pytest.raises(UserError, match="Parse error"):
        drawn(scene=1)


def test_only_unlit_parts_fade():
    svg = ('<svg id="tvdiagram"><path data-id="L_a_b_0"/><path data-id="L_b_c_0"/>'
           '<g id="tvdiagram-flowchart-a-0"/><g id="tvdiagram-flowchart-b-1"/><g id="tvdiagram-flowchart-c-2"/></svg>')
    rule = light_up(svg, ["a", "b"], 2, 0.35).split("<style>")[1]
    assert "flowchart-c-" in rule and "L_b_c_0" in rule and "0.35" in rule
    assert "flowchart-a-" not in rule and "flowchart-b-" not in rule and "L_a_b_0" not in rule
    assert "<style>" not in light_up(svg, [], 1, 0.35)


def test_caption_font_keeps_its_name(drawn, cfg):
    from fontTools.ttLib import TTFont
    font = TTFont(prepare_fonts(cfg, drawn.store, drawn.theme) / "ttf/caption.ttf")
    assert font["name"].getDebugName(1) == "IBM Plex Sans SemiBold"


def test_words_in_a_diagram_are_never_rewritten(drawn, video):
    video["diagrams"]["flow"] = 'flowchart LR\n  hub["Flow (diagram) & #diagram"] --> app["NEON//OPS {b}"]'
    text = shown(drawn(scene=1)[0])
    assert "Flow (diagram) & #diagram" in text and "NEON//OPS {b}" in text


def test_a_character_the_fonts_lack_is_an_error(drawn):
    with pytest.raises(UserError, match="日"):
        drawn(body=["日本"])


def test_new_limits_check_old_slides_again(drawn, cfg):
    drawn()
    cfg.limits["min_font_px"] = 200
    with pytest.raises(UserError, match="smallest allowed is 200"):
        drawn()


def test_a_picture_cannot_pass_for_a_slide(drawn, video, cfg):
    png = drawn()[0].read_bytes()
    folder = cfg.workspace / "projects/Tiny/visuals/imported"
    folder.mkdir(parents=True)
    (folder / "own.png").write_bytes(png)
    video["assets"] = [{"id": "state-00", "path": "own.png", "source": "x", "licence": "x", "sha256": hashlib.sha256(png).hexdigest()}]
    assert [p.name for p in drawn(screenshot="state-00", demo_data=False)] == ["state-01.png"]


def test_the_camera_starts_from_the_whole_picture(drawn, video):
    video["scenes"][1]["states"] = [{"at_segment": "s1", "heading": "One", "body": [], "diagram": "flow", "highlight": lit} for lit in (["hub"], ["app"])]
    drawn(scene=1)
    for shot in drawn.shots:
        assert len(shot.frames) == 31 and len({p.read_bytes() for p in shot.frames}) == 31
        assert shot.frames[0].read_bytes() == shot.still.read_bytes()


def own_picture(video, cfg, png):
    folder = cfg.workspace / "projects/Tiny/visuals/imported"
    folder.mkdir(parents=True)
    (folder / "own.png").write_bytes(png.read_bytes())
    video["assets"] = [{"id": "own", "path": "own.png", "source": "x", "licence": "x", "sha256": hashlib.sha256(png.read_bytes()).hexdigest()}]


def test_the_camera_moves_closer_to_part_of_a_screenshot(drawn, video, cfg):
    own_picture(video, cfg, drawn()[0])
    state = {"screenshot": "own", "demo_data": False, "crop": {"x": 0, "y": 0, "w": 1600, "h": 600}}
    drawn(**state)
    assert drawn.shots[0].frames == [drawn.shots[0].still]
    drawn(**state, zoom={"x": 80, "y": 60, "w": 800, "h": 200})
    assert drawn.shots[0].frames[0].read_bytes() == drawn.shots[0].still.read_bytes() != drawn.shots[0].frames[-1].read_bytes()


def test_a_small_screenshot_is_not_blown_up(drawn, video, cfg):
    own_picture(video, cfg, drawn()[0])
    slide = drawn(screenshot="own", demo_data=False, crop={"x": 0, "y": 50, "w": 300, "h": 100})[0]
    assert max(corner(slide, 0, 300, 600, 400)) < 40 and "max-width: 600px" in (slide.parent / "deck.html").read_text(encoding="utf-8")


def test_code_has_line_numbers(drawn):
    html = (drawn(code={"language": "ts", "text": "one\ntwo", "lines": [2]})[0].parent / "deck.html").read_text(encoding="utf-8")
    assert '<div class="off">one</div><div class="on">two</div>' in html and "counter(line)" in html


def test_the_title_card_says_only_the_title(drawn, video, cfg):
    video["title"] = "Tiny: how it works"
    card = render_card(video, drawn.theme, cfg, drawn.store, False)
    assert "".join(shown(card.still).split()) == "//TinyHowitworks"
    assert "DRAFT" in shown(render_card(video, drawn.theme, cfg, drawn.store, True).still)


def test_a_slide_without_a_diagram_keeps_still(drawn):
    drawn()
    assert drawn.shots[0].frames == [drawn.shots[0].still]


def test_a_long_diagram_runs_down_the_slide(drawn, video):
    video["diagrams"]["flow"] = "flowchart LR\n" + "".join(f'  {a}["Quite a long label"] --> {b}["Quite a long label"]\n' for a, b in ("ab", "bc", "cd")).replace("-->", "-->|then|")
    deck = (drawn(scene=1, highlight=["a"])[0].parent / "deck.html").read_text(encoding="utf-8")
    wide, high = re.search(r'id="tvdiagram1"[^>]*viewBox="\S+ \S+ (\S+) (\S+)"', deck).groups()
    assert float(high) > 400 and float(wide) < 600


@pytest.fixture
def listener():
    """A web server on this computer that writes down what was asked of it."""
    asked = []

    class Handler(BaseHTTPRequestHandler):
        def do_GET(self):
            asked.append(self.path)
            self.send_response(404)
            self.end_headers()

        def log_message(self, *_):
            pass
    server = HTTPServer(("127.0.0.1", 0), Handler)
    threading.Thread(target=server.serve_forever, daemon=True).start()
    yield f"http://127.0.0.1:{server.server_port}", asked
    server.shutdown()


def test_drawing_never_opens_a_web_address(drawn, video, listener):
    """The script check refuses this too. Here the browser is on its own."""
    url, asked = listener
    video["diagrams"]["flow"] = f'flowchart LR\n  app@{{ img: "{url}/x.png", label: "x", w: 60, h: 60 }} --> hub'
    with pytest.raises(UserError, match="asked for http"):
        drawn(scene=1, highlight=[])
    assert asked == []


def test_drawing_never_opens_other_files(drawn, video, cfg, tmp_path):
    (tmp_path / "private.svg").write_text("<svg/>", encoding="utf-8")
    video["diagrams"]["flow"] = f'flowchart LR\n  app@{{ img: "{(tmp_path / "private.svg").as_uri()}", label: "x", w: 60, h: 60 }} --> hub'
    with pytest.raises(UserError, match="asked for file"):
        drawn(scene=1, highlight=[])


def test_slides_never_open_a_web_address(drawn, cfg, tmp_path, listener):
    url, asked = listener
    (tmp_path / "deck.html").write_text(f'<section>x<img src="{url}/slide.png"></section>', encoding="utf-8")
    for script in ("measure.mjs", "camera.mjs"):
        with pytest.raises(UserError, match="asked for http"):
            _node(cfg, script, {"html": str(tmp_path / "deck.html"), "folder": str(tmp_path), "band": 200, "minFont": 1, "families": [], "fonts": [], **CAMERA}, tmp_path)
    assert asked == []


def test_a_long_chain_turns_onto_a_second_row(drawn, video):
    names = "abcdef"
    video["diagrams"]["flow"] = "flowchart LR\n" + "".join(f'  {a}["Short<br/>name"] --> {b}["Short<br/>name"]\n' for a, b in zip(names, names[1:]))
    deck = (drawn(scene=1, highlight=["c", "d"])[0].parent / "deck.html").read_text(encoding="utf-8")
    at = {n: tuple(map(float, xy)) for n, *xy in re.findall(r'id="tvdiagram1-flowchart-(\w)-\d+"[^>]*translate\(([\d.]+), ([\d.]+)\)', deck)}
    assert at["a"][1] == at["b"][1] == at["c"][1] < at["d"][1] == at["e"][1] == at["f"][1] and at["a"][0] == at["d"][0] < at["b"][0]
    points = [tuple(map(float, p.split(","))) for p in re.search(r'd="M([^"]+)"[^>]*data-id="L_c_d_0"', deck)[1].split("L")]
    assert points[0][0] == at["c"][0] and points[-1][0] == at["d"][0] and at["c"][1] < points[0][1] < points[-1][1] < at["d"][1]


@pytest.mark.parametrize("source", ["a --> b\n  a --> c\n  c --> d", "a -->|says| b --> c --> d --> e"], ids=["a fork", "a label on an arrow"])
def test_only_a_plain_chain_is_turned(drawn, video, source):
    video["diagrams"]["flow"] = f"flowchart LR\n  {source}"
    assert drawn(scene=1, highlight=["b"])


@pytest.mark.parametrize("source", [
    'flowchart RL\n  a["Short<br/>name"] --> b["Short<br/>name"] --> c["Short<br/>name"] --> d["Short<br/>name"] --> e["Short<br/>name"]',
    'flowchart LR\n  subgraph one\n  a["Short<br/>name"] --> b["Short<br/>name"] --> c["Short<br/>name"] --> d["Short<br/>name"] --> e["Short<br/>name"]\n  end',
], ids=["right to left", "inside a group"])
def test_a_chain_that_would_come_out_wrong_is_not_turned(drawn, video, monkeypatch, source):
    turned = []
    monkeypatch.setattr(visuals, "_two_rows", lambda svg, real=visuals._two_rows: turned.append(real(svg)) or turned[-1])
    video["diagrams"]["flow"] = source
    drawn(scene=1, highlight=["b"])
    assert turned and not any(turned)


def test_a_picture_that_changed_after_its_check_is_refused(drawn, video, monkeypatch):
    video["assets"] = [{"id": "dash", "path": "dash.png", "source": "x", "licence": "own work", "sha256": hashlib.sha256(png()).hexdigest()}]
    monkeypatch.setattr(visuals, "read_asset", lambda *_: png(high=5))
    with pytest.raises(UserError, match="dash.png.*changed"):
        drawn(screenshot="dash", demo_data=True)


def browse(tmp_path, page):
    """Open a page in the browser that draws the slides."""
    (tmp_path / "deck.html").write_text(page, encoding="utf-8")
    (tmp_path / "open.mjs").write_text(f"""
        import {{ pathToFileURL }} from "node:url";
        const {{ launch }} = await import(pathToFileURL({json.dumps(str(TRAINING / "render/browser.mjs"))}));
        const browser = await launch({json.dumps(str(find_browser()))}, [{json.dumps(str(tmp_path))}]);
        const page = await browser.newPage();
        await page.goto(pathToFileURL({json.dumps(str(tmp_path / "deck.html"))}));
        await new Promise((done) => setTimeout(done, 1500));
        await browser.close().catch(() => {{}});""", encoding="utf-8")
    subprocess.run(["node", str(tmp_path / "open.mjs")], check=True, timeout=60)


@pytest.mark.parametrize("page", [
    "<script>new WebSocket('ws://ADDRESS/socket')</script>", "<link rel='preconnect' href='http://ADDRESS'>",
    "<script>window.open('http://ADDRESS/popup')</script>", "<script>navigator.sendBeacon('http://ADDRESS/beacon')</script>",
], ids=["socket", "preconnect", "popup", "beacon"])
def test_nothing_on_a_slide_can_reach_the_network(cfg, tmp_path, page):
    """Not every way out is a request the browser asks us about, so this counts connections, not questions."""
    with socket.create_server(("127.0.0.1", 0)) as server:
        server.settimeout(0.2)
        browse(tmp_path, page.replace("ADDRESS", "127.0.0.1:%d" % server.getsockname()[1]))
        with pytest.raises(TimeoutError):
            server.accept()


def test_webrtc_cannot_reach_the_network_either(cfg, tmp_path):
    with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as ear:
        ear.bind(("127.0.0.1", 0))
        ear.settimeout(0.2)
        browse(tmp_path, f"""<script>const c = new RTCPeerConnection({{ iceServers: [{{ urls: "stun:127.0.0.1:{ear.getsockname()[1]}" }}] }});
            c.createDataChannel("x"); c.createOffer().then((o) => c.setLocalDescription(o));</script>""")
        with pytest.raises(TimeoutError):
            ear.recvfrom(100)


def test_a_picture_the_browser_cannot_draw_stops_the_render(drawn, video, monkeypatch):
    """Whatever our own check misses, the browser is the one that has to draw it."""
    broken = png(extra=chunk(b"acTL", struct.pack(">II", 2, 0)) + chunk(b"fcTL", b"junk"))
    monkeypatch.setattr(visuals, "picture_size", lambda *_: (8, 6))
    monkeypatch.setattr(visuals, "read_asset", lambda *_: broken)
    video["assets"] = [{"id": "dash", "path": "dash.png", "source": "x", "licence": "own work", "sha256": hashlib.sha256(broken).hexdigest()}]
    with pytest.raises(UserError, match="can't draw"):
        drawn(screenshot="dash", demo_data=True)
