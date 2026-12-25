import json
import shutil
import subprocess
from dataclasses import replace

import pytest
from conftest import TRAINING
from test_review_copy import READ

from training_video.captions import Cue, write_vtt
from training_video.qa import QaCheck, QaContext, QaReport, report_markdown, run_qa
from training_video.theme import load_theme

pytestmark = pytest.mark.skipif(not (shutil.which("ffmpeg") and shutil.which("ffprobe")), reason="checking video needs FFmpeg")

SECONDS = 8
VOICE = "sine=f=300:r=48000:d={d},volume=0.5,afade=t=out:st={out}:d=0.3"
CUES = [Cue(0.5, 3.5, ["Agent Hub holds one process."]), Cue(3.5, 7, ["Every repo follows it."])]


def make(path, picture="color=#050809:s=1920x1080:r=30,drawbox=x=100:y=100:w=300:h=40:color=white:t=fill", seconds=SECONDS,
         sound="default", codec="libx264", rate=30):
    if sound == "default":
        sound = VOICE.format(d=seconds, out=seconds - 0.5)
    args = ["ffmpeg", "-v", "error", "-y", "-f", "lavfi", "-t", str(seconds), "-i", picture]
    args += ["-f", "lavfi", "-t", str(seconds), "-i", sound, "-c:a", "aac", "-b:a", "192k"] if sound else []
    subprocess.run([*args, "-c:v", codec, "-preset", "ultrafast", "-pix_fmt", "yuv420p", "-r", str(rate), "-t", str(seconds), str(path)], check=True)
    return path


@pytest.fixture(scope="module")
def good(tmp_path_factory):
    folder = tmp_path_factory.mktemp("qa")
    return make(folder / "good.mp4"), make(folder / "quiet.mp4", sound=None)


@pytest.fixture
def check(cfg, tmp_path, good):
    context = QaContext("narrated", SECONDS, "Agent Hub holds one process. Every repo follows it.", cfg, load_theme(cfg.repo), [(0.5, 3.5), (3.5, 7)])

    def run(video=None, cues=CUES, mode="narrated", **changed):
        write_vtt(cues, tmp_path / "a.vtt")
        report = run_qa(video or good[mode == "text-led"], tmp_path / "a.vtt", replace(context, mode=mode, **changed))
        assert report.passed == (not failed(report))
        return report
    run.context = context
    return run


def failed(report):
    return [c.name for c in report.checks if not c.ok]


def test_good_videos_pass_and_a_dark_slide_is_not_black(check):
    assert failed(check()) == []
    assert failed(check(mode="text-led")) == []


@pytest.mark.parametrize("change,name", [
    ({"picture": "color=#101010:s=1280x720:r=30"}, "picture size"),
    ({"rate": 25}, "frame rate"),
    ({"codec": "mpeg4"}, "picture format"),
    ({"sound": None}, "sound"),
    ({"seconds": 6.5}, "length"),
    ({"sound": VOICE.format(d=8, out=7.5) + ",volume=0:enable='between(t,2,5)'"}, "silent stretches"),
    ({"sound": "sine=f=300:r=48000:d=8,volume=30,afade=t=out:st=7.5:d=0.3"}, "clipping"),
    ({"sound": "sine=f=300:r=48000:d=8,volume=0.5"}, "ending"),
    ({"picture": "color=#101010:s=1920x1080:r=30,drawbox=c=black:t=fill:enable='between(t,3,4)'"}, "black frames"),
], ids=lambda v: v if isinstance(v, str) else "")
def test_one_fault_fails_one_check(check, tmp_path, change, name):
    cues = [replace(CUES[0]), replace(CUES[1], end=6)] if name == "length" else CUES
    assert failed(check(make(tmp_path / "bad.mp4", **change), cues=cues)) == [name]


def test_sound_in_a_text_led_video_fails(check, good):
    assert failed(check(good[0], mode="text-led")) == ["sound"]


def test_truncated_file_fails(check, good, tmp_path):
    data = good[0].read_bytes()
    (tmp_path / "cut.mp4").write_bytes(data[:len(data) // 2])
    assert failed(check(tmp_path / "cut.mp4")) == ["opens and plays"]


@pytest.mark.parametrize("cues,name", [
    ([CUES[1], CUES[0]], "caption order"),
    ([CUES[0], replace(CUES[1], start=5, end=4)], "caption times"),
    ([CUES[0], replace(CUES[1], end=9)], "captions inside the video"),
    ([CUES[0], replace(CUES[1], end=4)], "caption reading speed"),
    ([CUES[0]], "every word is captioned"),
    ([replace(CUES[0], lines=["Agent Hub", "holds one", "process."]), CUES[1]], "caption size"),
], ids=lambda v: v if isinstance(v, str) else "")
def test_one_bad_caption_fails_one_check(check, cues, name):
    if name == "caption order":  # the words come out in the wrong order too
        assert failed(check(cues=cues)) == ["caption order", "every word is captioned"]
    else:
        assert failed(check(cues=cues)) == [name]


def test_broken_caption_file_fails(check, good, tmp_path):
    (tmp_path / "bad.vtt").write_text("not captions", encoding="utf-8")
    assert failed(run_qa(good[0], tmp_path / "bad.vtt", check.context)) == ["caption file"]


def test_report_does_not_claim_the_lesson_is_right(check):
    text = report_markdown(check(cues=[CUES[0]]))
    assert text.splitlines()[2] == "These checks are technical. They don't prove the lesson is right."
    assert "FAILED" in text and "every word is captioned" in text


@pytest.mark.skipif(not (shutil.which("node") and (TRAINING / "node_modules/markdown-it").is_dir()), reason="needs Node and npm ci in training/")
def test_caption_text_in_the_report_stays_text():
    words = "[seen](https://e.example/a.png) `` <img src=https://e.example/i.png>` `` | ![x](y) www.e.example\n<b>"
    page = report_markdown(QaReport([QaCheck("captions", "caption reading speed", False, words)]))
    read = json.loads(subprocess.run(["node", "--input-type=module", "-e", READ], input=page, cwd=TRAINING, capture_output=True, text=True, encoding="utf-8", check=True).stdout)
    assert not {"image", "html_inline", "html_block", "link_open", "code_inline"} & set(read["kinds"])
    assert words.replace("\n", " ") in read["lines"]


def test_sound_that_stops_early_fails(check, good, tmp_path):
    short = tmp_path / "short.mp4"
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", str(good[1]), "-f", "lavfi", "-t", "7.2", "-i", VOICE.format(d=7.2, out=6.7),
                    "-c:v", "copy", "-c:a", "aac", str(short)], check=True)
    assert failed(check(short)) == ["length"]


def test_a_file_without_a_picture_fails(check, tmp_path):
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "lavfi", "-t", "8", "-i", VOICE.format(d=8, out=7.5), str(tmp_path / "s.mp4")], check=True)
    assert failed(check(tmp_path / "s.mp4")) == ["opens and plays"]


def test_a_planned_pause_is_not_a_silent_stretch(check, tmp_path):
    video = make(tmp_path / "title.mp4", sound=VOICE.format(d=8, out=7.5) + ",volume=0:enable='lt(t,4)'")
    cues = [Cue(4, 5.5, ["Agent Hub holds one process."]), Cue(5.5, 7, ["Every repo follows it."])]
    assert failed(check(video, cues)) == ["silent stretches", "every sentence is heard"]
    assert failed(check(video, cues, speech=[(4, 5.5), (5.5, 7)])) == []


def test_a_sentence_that_is_not_heard_fails(check, tmp_path):
    video = make(tmp_path / "gap.mp4", sound=VOICE.format(d=8, out=7.5) + ",volume=0:enable='between(t,3.4,4.6)'")
    assert failed(check(video, speech=[(0.5, 3.4), (3.5, 4.5), (4.6, 7)])) == ["every sentence is heard"]


def test_a_whole_video_has_a_length_to_keep_to(check, cfg):
    cfg.limits["narrated_seconds"] = [300, 420]
    assert failed(check()) == []
    assert failed(check(whole=True)) == ["whole length"]


def test_text_led_captions_stay_up_longer(check):
    quick = [Cue(0.5, 2.2, ["Agent Hub holds one process."]), CUES[1]]  # 16 characters a second
    assert failed(check(cues=quick)) == []
    assert failed(check(cues=quick, mode="text-led")) == ["caption reading speed"]
