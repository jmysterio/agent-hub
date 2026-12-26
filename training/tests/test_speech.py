import errno
import hashlib
import io
import json
import wave

import pytest

from training_video.config import UserError, read_json
from training_video.speech import check_models, download_models, load_tts, narrate, spoken
from training_video.store import StorageError, Store


def write_wav(path, seconds=0.5, level=8000, rate=24000):
    with wave.open(str(path), "wb") as file:
        file.setnchannels(1)
        file.setsampwidth(2)
        file.setframerate(rate)
        file.writeframes(b"".join(((level if i // 50 % 2 else -level).to_bytes(2, "little", signed=True)) for i in range(int(rate * seconds))))


class Voice:
    """A stand-in for a real voice program. It fails as often as it's told to."""
    def __init__(self, name, fail=0, error=RuntimeError("boom"), write=write_wav):
        self.name, self.fail, self.error, self.write, self.said = name, fail, error, write, []

    def version(self): return "1"

    def synthesize(self, text, voice, speed, out):
        if self.fail:
            self.fail -= 1
            raise self.error
        self.said.append(text)
        self.write(out)


@pytest.fixture
def store(cfg):
    with Store(cfg, "Tiny", "tiny-overview") as opened:
        yield opened


def Broken(name): return Voice(name, fail=99)


def test_longest_term_wins_and_words_stay_whole():
    assert spoken("CI in CIRCLE", {"CI": "C I"}) == "C I in CIRCLE"
    assert spoken("NEON//OPS and NEON", {"NEON": "neen", "NEON//OPS": "Neon Ops"}) == "Neon Ops and neen"
    assert spoken("QA's PR", {"QA": "Q A", "PR": "P R", "A": "ay"}) == "Q A's P R"


def test_scene_override_beats_shared():
    assert spoken("CI", {"CI": "C I"}, {"CI": "see eye"}) == "see eye"


def settings(cfg):
    return load_tts(cfg.repo), read_json(cfg.repo / "training/config/pronunciation.json")


def test_names_are_said_right(video, cfg, store):
    voice = Voice("kokoro")
    video["scenes"][0]["segments"][0]["text"] = "Okufre writes, Hyma checks CI in NEON//OPS."
    narrate(video, *settings(cfg), store, [voice])
    assert voice.said[0] == "Oh koo frey writes, Hi-mah checks C I in Neon Ops."


def test_retry_then_success_stays_on_first_provider(video, cfg, store):
    n = narrate(video, *settings(cfg), store, [Voice("kokoro", fail=2), Voice("piper")])
    assert (n.mode, n.provider, n.voice, n.failures) == ("narrated", "kokoro", load_tts(cfg.repo)["providers"]["kokoro"]["voice"], [])
    assert set(n.segments) == {"intro/s1", "intro/s2", "flow/s1"}


def test_second_provider_does_the_whole_video(video, cfg, store):
    class FailsLate(Voice):
        def synthesize(self, text, voice, speed, out):
            if self.said:
                raise RuntimeError("out of breath")
            super().synthesize(text, voice, speed, out)
    second = Voice("piper")
    n = narrate(video, *settings(cfg), store, [FailsLate("kokoro"), second])
    assert n.provider == "piper" and len(second.said) == 3
    assert n.failures == [{"provider": "kokoro", "segment": "intro/s2", "why": "RuntimeError: out of breath"}]


def test_all_fail_gives_text_led_and_records_why(video, cfg, store):
    n = narrate(video, *settings(cfg), store, [Broken("kokoro"), Broken("piper")])
    assert n.mode == "text-led" and n.segments == {} and [f["provider"] for f in n.failures] == ["kokoro", "piper"]


@pytest.mark.parametrize("error,why", [(ModuleNotFoundError("No module named 'kokoro_onnx'"), "isn't installed"),
                                       (MemoryError(), "memory"), (UserError("kokoro-v1.0.onnx is missing."), "is missing")])
def test_the_reason_is_in_plain_words(video, cfg, store, error, why):
    assert why in narrate(video, *settings(cfg), store, [Voice("kokoro", fail=99, error=error)]).failures[0]["why"]


@pytest.mark.parametrize("write", [lambda p: write_wav(p, seconds=0), lambda p: write_wav(p, level=0), lambda p: p.write_bytes(b"no")])
def test_empty_or_silent_wav_counts_as_failure(video, cfg, store, write):
    assert narrate(video, *settings(cfg), store, [Voice("kokoro", write=write)]).mode == "text-led"


def test_only_the_changed_sentence_is_said_again(video, cfg, store):
    narrate(video, *settings(cfg), store, [Voice("kokoro")])
    video["scenes"][0]["segments"][1]["text"] = "Every repo follows it now."
    voice = Voice("kokoro")
    narrate(video, *settings(cfg), store, [voice])
    assert voice.said == ["Every repo follows it now."]


def model(cfg, sha256):
    return {"file": "m.onnx", "url": (cfg.workspace.parent / "source.onnx").as_uri(), "sha256": sha256, "max_mb": 400}


def test_wrong_model_hash_is_refused(cfg):
    folder = cfg.cache / "models"
    folder.mkdir(parents=True)
    with pytest.raises(UserError, match="download-voices"):
        check_models([model(cfg, "0" * 64)], folder)
    (folder / "m.onnx").write_bytes(b"model")
    with pytest.raises(UserError, match="isn't the file"):
        check_models([model(cfg, "0" * 64)], folder)
    with pytest.raises(UserError, match="fingerprint"):
        check_models([model(cfg, None)], folder)
    check_models([model(cfg, hashlib.sha256(b"model").hexdigest())], folder)


def test_a_download_that_does_not_match_is_not_kept(cfg):
    (cfg.workspace.parent / "source.onnx").write_bytes(b"swapped")
    folder = cfg.cache / "models"
    with pytest.raises(UserError, match="isn't the file"):
        download_models([model(cfg, "0" * 64)], folder)
    assert list(folder.iterdir()) == []
    good = hashlib.sha256(b"swapped").hexdigest()
    assert download_models([model(cfg, good)], folder) == {"m.onnx": good}
    assert (folder / "m.onnx").read_bytes() == b"swapped"


def test_settings_are_valid(cfg):
    tts = load_tts(cfg.repo)
    assert tts["order"] == ["kokoro", "piper"] and json.dumps(tts)


@pytest.mark.parametrize("problem", [StorageError("the cache is in use"), OSError(errno.ENOSPC, "No space left on device")])
def test_a_storage_problem_is_not_a_voice_problem(video, cfg, store, problem):
    with pytest.raises(StorageError):
        narrate(video, *settings(cfg), store, [Voice("kokoro", fail=99, error=problem), Voice("piper")])


def test_a_wrong_model_is_fetched_again(cfg):
    (cfg.workspace.parent / "source.onnx").write_bytes(b"right")
    folder = cfg.cache / "models"
    folder.mkdir(parents=True)
    (folder / "m.onnx").write_bytes(b"wrong")
    download_models([model(cfg, hashlib.sha256(b"right").hexdigest())], folder)
    assert (folder / "m.onnx").read_bytes() == b"right"


def test_half_a_download_is_not_kept(cfg, monkeypatch):
    class Half(io.BytesIO):
        headers = {"Content-Length": "1000"}
    monkeypatch.setattr("urllib.request.urlopen", lambda *a, **k: Half(b"x" * 300))
    with pytest.raises(UserError, match="300 of 1000"):
        download_models([model(cfg, None)], cfg.cache / "models")
    assert list((cfg.cache / "models").iterdir()) == []


def test_a_length_that_is_not_a_number_is_left_out(cfg, monkeypatch):
    class Odd(io.BytesIO):
        headers = {"Content-Length": "lots"}
    monkeypatch.setattr("urllib.request.urlopen", lambda *a, **k: Odd(b"x" * 300))
    download_models([model(cfg, None)], cfg.cache / "models")
    assert (cfg.cache / "models/m.onnx").stat().st_size == 300


def test_a_download_stops_at_its_size_limit(cfg, monkeypatch):
    class Endless(io.RawIOBase):
        headers, given = {}, 0

        def read(self, size=-1):
            Endless.given += size
            return b"x" * size
    monkeypatch.setattr("urllib.request.urlopen", lambda *a, **k: Endless())
    with pytest.raises(UserError, match="more than 2 MB"):
        download_models([model(cfg, None) | {"max_mb": 2}], cfg.cache / "models")
    assert Endless.given <= 4 << 20 and list((cfg.cache / "models").iterdir()) == []


@pytest.mark.parametrize("size", [str(600 << 20), "9" * 5000], ids=["600 MB", "a number with 5000 digits"])
def test_a_download_that_says_it_is_too_big_is_not_started(cfg, monkeypatch, size):
    class Big(io.RawIOBase):
        headers = {"Content-Length": size}

        def read(self, size=-1):
            pytest.fail("it was fetched")
    monkeypatch.setattr("urllib.request.urlopen", lambda *a, **k: Big())
    with pytest.raises(UserError, match="more than 2 MB"):
        download_models([model(cfg, None) | {"max_mb": 2}], cfg.cache / "models")
