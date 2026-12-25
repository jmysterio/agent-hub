import re

import pytest
from conftest import make_segment
from test_speech import write_wav

from training_video.captions import Cue, parse_vtt, scene_timeline, shift, write_ass, write_vtt
from training_video.speech import Narration
from training_video.theme import load_theme

FRAME = 1 / 30
TEXT_LED = Narration("text-led")
AWKWARD = ["NEON//OPS", '"hi"', "<repo>", "{b}", "A & B", r"C:\new", "&lt; {\\an8} x"]


@pytest.fixture
def theme(repo):
    return load_theme(repo)


def scene_of(*texts, **timing):
    return {"id": "intro", "segments": [make_segment(f"s{i}", t) for i, t in enumerate(texts, 1)],
            "states": [{"at_segment": "s1", "heading": "x", "body": []}],
            "timing": {"pad_before": 0.3, "pad_after": 0.5} | timing, "pronunciation": {}}


def test_narrated_segment_lasts_as_long_as_its_wav(cfg, theme, tmp_path):
    write_wav(tmp_path / "a.wav", 2.0)
    write_wav(tmp_path / "b.wav", 1.0)
    told = Narration("narrated", "kokoro", "x", {"intro/s1": tmp_path / "a.wav", "intro/s2": tmp_path / "b.wav"})
    line = scene_timeline(scene_of("First words.", "Second words."), told, cfg, theme)
    assert [s.end - s.start for s in line.segments] == [pytest.approx(2, abs=FRAME), pytest.approx(1, abs=FRAME)]
    assert line.segments[0].start == pytest.approx(0.3, abs=FRAME)
    assert line.segments[1].start > line.segments[0].end  # a breath between sentences
    assert line.duration == pytest.approx(line.segments[1].end + 0.5, abs=FRAME)


def test_text_led_segment_uses_reading_speed(cfg, theme):
    line = scene_timeline(scene_of(" ".join(["word"] * 30) + " z", "Hi."), TEXT_LED, cfg, theme)
    assert line.segments[0].end - line.segments[0].start == pytest.approx(151 / 15, abs=FRAME)
    assert line.segments[1].end - line.segments[1].start == pytest.approx(1.5, abs=FRAME)


def test_times_are_whole_frames(cfg, theme):
    line = scene_timeline(scene_of("Some words to read.", "And a few more of them."), TEXT_LED, cfg, theme)
    times = [t for s in (*line.segments, *line.states, *line.cues) for t in (s.start, s.end)] + [line.duration]
    assert all(abs(t * 30 - round(t * 30)) < 1e-6 for t in times)


def test_pictures_fill_the_whole_scene(cfg, theme):
    scene = scene_of("One.", "Two.", "Three.")
    scene["states"].append({"at_segment": "s3", "heading": "y", "body": []})
    line = scene_timeline(scene, TEXT_LED, cfg, theme)
    assert [(s.start, s.end) for s in line.states] == [(0, line.segments[2].start), (line.segments[2].start, line.duration)]


LONG = ("When Agent Hub gets a new version, it opens a pull request in each repository on that list. "
        "Only the version line changes, and the owner reviews and merges it, which is how a repository stays up to date.")


def test_cues_never_overlap_and_are_at_most_2_by_42(cfg, theme):
    line = scene_timeline(scene_of(LONG, "Short one."), TEXT_LED, cfg, theme)
    assert all(1 <= len(c.lines) <= 2 and max(map(len, c.lines)) <= 42 for c in line.cues)
    assert all(a.end <= b.start for a, b in zip(line.cues, line.cues[1:])) and all(c.start < c.end for c in line.cues)
    assert " ".join(" ".join(c.lines) for c in line.cues) == LONG + " Short one."


@pytest.mark.parametrize("before", range(1, 14))
def test_protected_term_is_not_split_across_lines(cfg, theme, before):
    text = " ".join(["word"] * before + ["Ready to build"] + ["word"] * 6)
    line = scene_timeline(scene_of(text), TEXT_LED, cfg, theme, terms=["Ready to build"])
    assert any("Ready to build" in row for cue in line.cues for row in cue.lines)


def test_a_word_too_long_for_a_line_stays_whole(cfg, theme):
    word = "x" * 60
    assert [c.lines for c in scene_timeline(scene_of(f"See {word} here."), TEXT_LED, cfg, theme).cues if word in c.lines]


@pytest.mark.parametrize("t", AWKWARD)
def test_awkward_text_survives_vtt_and_ass(cfg, theme, tmp_path, t):
    cues = [Cue(0, 1.5, [t, "second"]), Cue(3661.25, 3662, [t])]
    write_vtt(cues, tmp_path / "a.vtt")
    assert parse_vtt(tmp_path / "a.vtt") == cues
    write_ass(cues, theme, tmp_path / "a.ass")
    said = [row.split(",", 9)[9] for row in (tmp_path / "a.ass").read_text(encoding="utf-8").splitlines() if row.startswith("Dialogue")]
    assert len(said) == 2 and not any(re.search(r"(?<!\\)\{", s) for s in said)
    assert not re.search(r"\\[nNh]", said[1])


def test_shift_moves_every_cue():
    assert shift([Cue(0, 1, ["a"])], 5) == [Cue(5, 6, ["a"])]
