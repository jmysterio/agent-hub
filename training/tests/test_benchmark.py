import wave
from array import array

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


def with_a_pause(seconds, pause):
    """A recording that lasts `seconds`, with one quiet stretch in it."""
    def write(path, rate=1000):
        loud, quiet = [8000, -8000] * int((seconds - pause) * rate / 4), [0] * int(pause * rate)
        with wave.open(str(path), "wb") as file:
            file.setnchannels(1)
            file.setsampwidth(2)
            file.setframerate(rate)
            file.writeframes(array("h", loud + quiet + loud).tobytes())
    return write


def test_two_voices_are_compared_on_the_same_words(cfg, tmp_path):
    """Stand-ins, because the real Piper can't run in the cloud: huggingface.co, where its voice comes from, is blocked there,
    and its fingerprints in tts.json wait for the owner's PC. Comparing the real two is the story's manual step."""
    voices = [Voice("kokoro", write=with_a_pause(40, 0.5)), Voice("piper", write=with_a_pause(30, 0.2))]
    text = table(benchmark(voices, load_tts(cfg.repo), cfg, tmp_path / "out"))
    assert voices[0].said == voices[1].said and len(voices[0].said) == 3 and len(set(voices[0].said)) == 1
    for voice, seconds in (("kokoro", 40), ("piper", 30)):
        for run in (1, 2, 3):
            with wave.open(str(tmp_path / f"out/{voice}-{run}.wav"), "rb") as file:
                assert file.getnframes() / file.getframerate() == seconds
    head, _, *rows = [[cell.strip() for cell in line.strip("|").split("|")] for line in text.splitlines()]
    kokoro, piper = (dict(zip(head, row)) for row in rows)
    words = len(PASSAGE.split())
    for row, name, seconds, pause, size, licence in ((kokoro, "kokoro", 40, "0.50", "340 MB", "Apache 2.0"), (piper, "piper", 30, "0.20", "110 MB", "GPL-3.0")):
        assert (row["Voice"], row["Audio"], row["Words a minute"]) == (name, f"{seconds:.1f} s", f"{words * 60 / seconds:.0f}")
        assert row["First run"].endswith(" s") and row["Later runs"].endswith(" s")
        assert row["Pauses"] == f"1, longest {pause} s" and size in row["Needs"] and row["Licence"].startswith(licence)


def test_a_voice_that_fails_does_not_hide_the_other(cfg, tmp_path):
    voices = [Voice("kokoro"), Voice("piper", fail=99)]
    rows = benchmark(voices, load_tts(cfg.repo), cfg, tmp_path / "out")
    assert len(voices[0].said) == 3 and len(set(voices[0].said)) == 1 and "Oh koo frey" in voices[0].said[0]
    assert (tmp_path / "out/kokoro-1.wav").is_file()
    text = table(rows)
    for words in ("| kokoro |", "Apache 2.0", "GPL-3.0", "boom", "owner's ear"):
        assert words in text
