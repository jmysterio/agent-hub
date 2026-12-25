import shutil
import subprocess

import pytest
from test_speech import write_wav

from training_video.assemble import build_audio, camera_times, join, probe, render_scene
from training_video.captions import scene_timeline, write_ass
from training_video.config import UserError
from training_video.speech import Narration
from training_video.store import Store
from training_video.theme import load_theme

pytestmark = pytest.mark.skipif(not (shutil.which("ffmpeg") and shutil.which("ffprobe")), reason="making video needs FFmpeg")
FRAME = 1 / 30


@pytest.fixture(scope="session")
def caption_font(tmp_path_factory):
    """A stand-in font with the theme's family name, so these tests don't need npm."""
    from fontTools.fontBuilder import FontBuilder
    from fontTools.pens.ttGlyphPen import TTGlyphPen
    pen = TTGlyphPen(None)
    pen.moveTo((50, 0)), pen.lineTo((50, 700)), pen.lineTo((450, 700)), pen.lineTo((450, 0)), pen.closePath()
    box, names = pen.glyph(), [".notdef", *(f"u{c}" for c in range(33, 127)), "space"]
    font = FontBuilder(1000)
    font.setupGlyphOrder(names)
    font.setupCharacterMap({32: "space"} | {c: f"u{c}" for c in range(33, 127)})
    font.setupGlyf({name: TTGlyphPen(None).glyph() if name == "space" else box for name in names})
    font.setupHorizontalMetrics({name: (500, 50) for name in names})
    font.setupHorizontalHeader(ascent=900, descent=-200)
    font.setupNameTable({"familyName": "IBM Plex Sans SemiBold", "styleName": "Regular", "fullName": "IBM Plex Sans SemiBold", "psName": "IBMPlexSans-SemiBold"})
    font.setupOS2(sTypoAscender=900, usWinAscent=900, usWinDescent=200)
    font.setupPost()
    folder = tmp_path_factory.mktemp("fonts")
    font.save(folder / "caption.ttf")
    return folder


@pytest.fixture
def studio(cfg, video, tmp_path, caption_font):
    """Makes scenes out of plain colors and tones."""
    cfg.video["preset"] = "ultrafast"
    theme = load_theme(cfg.repo)

    class Studio:
        fonts = caption_font

        def png(self, color):
            path = tmp_path / f"{color}.png"
            subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "lavfi", "-i", f"color={color}:s=1920x1080", "-frames:v", "1", str(path)], check=True)
            return path

        def narration(self, seconds=1.0):
            wavs = {}
            for scene in video["scenes"]:
                for segment in scene["segments"]:
                    wavs[f"{scene['id']}/{segment['id']}"] = tmp_path / f"{scene['id']}-{segment['id']}.wav"
                    write_wav(wavs[f"{scene['id']}/{segment['id']}"], seconds)
            return Narration("narrated", "kokoro", "x", wavs)

        def scene(self, number, told, colors=("teal",)):
            line = scene_timeline(video["scenes"][number], told, cfg, theme)
            ass = tmp_path / f"{number}.ass"
            write_ass(line.cues, theme, ass)
            return line, render_scene(line, [[self.png(c)] for c in colors], ass, self.fonts, theme, cfg, store)

    with Store(cfg, "Tiny", "tiny-overview") as store:
        made = Studio()
        made.store = store
        yield made


def streams(path):
    return [s["codec_type"] for s in probe(path)["streams"]]


def seconds(path, kind):
    return next(float(s["duration"]) for s in probe(path)["streams"] if s["codec_type"] == kind)


def test_scene_length_matches_timeline(studio, video):
    video["scenes"][0]["states"].append({"at_segment": "s2", "heading": "x", "body": []})
    line, path = studio.scene(0, Narration("text-led"), ("teal", "navy"))
    assert seconds(path, "video") == pytest.approx(line.duration, abs=FRAME)
    picture = probe(path)["streams"][0]
    assert (picture["codec_name"], picture["width"], picture["height"], picture["pix_fmt"], picture["r_frame_rate"]) == ("h264", 1920, 1080, "yuv420p", "30/1")


def color_at(path, when):
    done = subprocess.run(["ffmpeg", "-v", "error", "-ss", str(when), "-i", str(path), "-frames:v", "1", "-vf", "crop=100:100:900:200,scale=1:1",
                           "-f", "rawvideo", "-pix_fmt", "rgb24", "-"], capture_output=True, check=True)
    return tuple(done.stdout)


def test_each_picture_shows_when_its_sentence_starts(studio, video):
    video["scenes"][0]["states"].append({"at_segment": "s2", "heading": "x", "body": []})
    line, path = studio.scene(0, Narration("text-led"), ("red", "blue"))
    change = line.states[1].start
    before, after = color_at(path, change - 0.2), color_at(path, change + 0.4)
    assert before[0] > 200 > before[2] and after[2] > 200 > after[0]


def test_folder_with_spaces_and_apostrophe(studio, cfg, tmp_path):
    from dataclasses import replace
    home = tmp_path / "agent hub's videos"
    home.mkdir()
    with Store(replace(cfg, cache=home / "cache", temp=home / "temp"), "Tiny", "elsewhere") as store:
        studio.fonts = shutil.copytree(studio.fonts, home / "my fonts")
        line = scene_timeline({"id": "a", "segments": [{"id": "s1", "text": "Hi.", "claims": []}], "states": [{"at_segment": "s1"}], "timing": {}},
                              Narration("text-led"), cfg, load_theme(cfg.repo))
        write_ass(line.cues, load_theme(cfg.repo), home / "it's.ass")
        assert render_scene(line, [[studio.png("teal")]], home / "it's.ass", studio.fonts, load_theme(cfg.repo), cfg, store).is_file()


def test_wrong_caption_font_stops(studio, tmp_path):
    studio.fonts = tmp_path / "empty"
    studio.fonts.mkdir()
    with pytest.raises(UserError, match="IBM Plex Sans"):
        studio.scene(0, Narration("text-led"))


def test_text_led_has_no_audio_stream(studio, cfg):
    line, path = studio.scene(0, Narration("text-led"))
    assert build_audio([line], [], cfg, studio.store) is None
    assert streams(join([path], None, cfg, studio.store)) == ["video"]


def test_sound_and_picture_end_together(studio, video, cfg):
    told = studio.narration()
    made = [studio.scene(n, told) for n in (0, 1, 0)]
    lines = [line for line, _ in made]
    wavs = [[told.segments[f"{video['scenes'][n]['id']}/{s['id']}"] for s in video["scenes"][n]["segments"]] for n in (0, 1, 0)]
    audio = build_audio(lines, wavs, cfg, studio.store)
    final = join([path for _, path in made], audio, cfg, studio.store)
    assert streams(final) == ["video", "audio"]
    assert seconds(final, "video") == pytest.approx(sum(line.duration for line in lines), abs=FRAME)
    assert seconds(final, "audio") == pytest.approx(seconds(final, "video"), abs=0.05)


def test_speech_starts_when_its_caption_does(studio, video, cfg, tmp_path):
    told = studio.narration(seconds=1.0)
    line = scene_timeline(video["scenes"][0], told, cfg, load_theme(cfg.repo))
    audio = build_audio([line], [[told.segments["intro/s1"], told.segments["intro/s2"]]], cfg, studio.store)
    heard = subprocess.run(["ffmpeg", "-hide_banner", "-i", str(audio), "-af", "silencedetect=noise=-50dB:d=0.1", "-f", "null", "-"], capture_output=True, text=True).stderr
    ends = [float(row.split("silence_end: ")[1].split(" ")[0]) for row in heard.splitlines() if "silence_end" in row]
    assert ends[0] == pytest.approx(line.segments[0].start, abs=0.02) and ends[1] == pytest.approx(line.segments[1].start, abs=0.02)
    assert probe(audio)["streams"][0]["sample_rate"] == "48000"


def test_a_failed_program_says_why(studio, cfg, tmp_path):
    (tmp_path / "bad.png").write_bytes(b"no picture")
    studio.png = lambda color: tmp_path / "bad.png"
    with pytest.raises(UserError, match="ffmpeg failed"):
        studio.scene(0, Narration("text-led"))


def test_the_camera_goes_there_and_back(studio, video, cfg, tmp_path):
    video["scenes"][0]["segments"][0]["text"] = "Agent Hub holds one process that every repo of mine follows. " * 3
    line, theme = scene_timeline(video["scenes"][0], Narration("text-led"), cfg, load_theme(cfg.repo)), load_theme(cfg.repo)
    write_ass(line.cues, theme, tmp_path / "a.ass")
    path = render_scene(line, [[studio.png("red"), *[studio.png("green")] * 29, studio.png("blue")]], tmp_path / "a.ass", studio.fonts, theme, cfg, studio.store)
    before, stay, after = camera_times(line.duration, True, theme["zoom"], 30)
    there, back = before + 1.0, before + 1.0 + stay
    assert color_at(path, before - 0.2)[0] > 200 and color_at(path, before + 0.5)[1] > 100 and color_at(path, there + 0.3)[2] > 200
    assert color_at(path, back - 0.2)[2] > 200 and color_at(path, back + 0.5)[1] > 100 and color_at(path, line.duration - after + 0.1)[0] > 200
    assert seconds(path, "video") == pytest.approx(line.duration, abs=FRAME)


@pytest.mark.parametrize("first", [True, False])
@pytest.mark.parametrize("length", [5.0, 6.5, 7.9, 8.0, 10.0, 14.3, 30.0])
def test_a_picture_is_seen_whole_for_at_least_half_its_time(cfg, length, first):
    zoom = load_theme(cfg.repo)["zoom"]
    times = camera_times(length, first, zoom, 30)
    if times is None:
        assert length < 8
    else:
        before, stay, after = times
        assert before + after >= length / 2 - 0.1 and before >= (3 if first else 2) - 0.1 and after >= 1 and stay >= 1 - FRAME
        assert before + stay + after + 2 * (1 + FRAME) == pytest.approx(length, abs=0.05)


def test_a_picture_too_short_to_move_keeps_still(studio, video, cfg, tmp_path):
    line, theme = scene_timeline(video["scenes"][0], Narration("text-led"), cfg, load_theme(cfg.repo)), load_theme(cfg.repo)
    write_ass(line.cues, theme, tmp_path / "a.ass")
    path = render_scene(line, [[studio.png("red"), studio.png("blue")]], tmp_path / "a.ass", studio.fonts, theme, cfg, studio.store)
    assert line.duration < 5 and all(color_at(path, when)[0] > 200 for when in (1, 2, 3))


def test_still_and_moving_pictures_follow_each_other(studio, video, cfg, tmp_path):
    for segment in video["scenes"][0]["segments"]:
        segment["text"] = "Agent Hub holds one process that every repo of mine follows. " * 3
    video["scenes"][0]["states"].append({"at_segment": "s2", "heading": "x", "body": []})
    line, theme = scene_timeline(video["scenes"][0], Narration("text-led"), cfg, load_theme(cfg.repo)), load_theme(cfg.repo)
    write_ass(line.cues, theme, tmp_path / "a.ass")
    moving = [studio.png("red"), *[studio.png("green")] * 29, studio.png("blue")]
    for shots in ([[studio.png("yellow")], moving], [moving, [studio.png("yellow")]]):
        path = render_scene(line, shots, tmp_path / "a.ass", studio.fonts, theme, cfg, studio.store)
        first, second = (color_at(path, state.start + 1) for state in line.states)
        assert (first[1] > 200, second[1] > 200) == ((True, False) if len(shots[0]) == 1 else (False, True))
        assert seconds(path, "video") == pytest.approx(line.duration, abs=FRAME)
