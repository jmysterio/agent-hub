import pytest
from test_speech import Voice

from training_video.benchmark import PASSAGE, benchmark, find_pauses, table
from training_video.speech import load_tts


def test_passage_holds_the_hard_words():
    assert 90 <= len(PASSAGE.split()) <= 110 and "?" in PASSAGE
    for word in ("Okufre", "Hyma", "NEON//OPS", "CI", "QA", "SQLite", "GitHub"):
        assert word in PASSAGE


def test_pauses_are_quiet_stretches():
    loud, quiet = [5000, -5000] * 500, [0] * 1000
    assert find_pauses(loud + quiet + loud, rate=1000) == [pytest.approx(1.0)]


def test_both_voices_are_measured_on_the_same_words(cfg, tmp_path):
    voices = [Voice("kokoro"), Voice("piper", fail=99)]
    rows = benchmark(voices, load_tts(cfg.repo), cfg, tmp_path / "out")
    assert len(voices[0].said) == 3 and len(set(voices[0].said)) == 1 and "Oh koo frey" in voices[0].said[0]
    assert (tmp_path / "out/kokoro-1.wav").is_file()
    text = table(rows)
    for words in ("| kokoro |", "Apache 2.0", "GPL-3.0", "boom", "owner's ear"):
        assert words in text
