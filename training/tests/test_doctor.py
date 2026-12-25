import shutil

import pytest

from training_video import cli, doctor
from training_video.doctor import Check, run_checks


def named(checks, name):
    return next(c for c in checks if c.name == name)


def test_doctor_names_the_fix(monkeypatch, cfg):
    monkeypatch.setattr(shutil, "which", lambda *_: None)
    ffmpeg = named(run_checks(cfg), "ffmpeg")
    assert not ffmpeg.ok and "winget install" in ffmpeg.fix


def test_missing_clone_says_how_to_get_it(cfg):
    check = named(run_checks(cfg), "repo agent-hub-dashboard")
    assert not check.ok and "git clone" in check.fix


@pytest.mark.parametrize("version,ok", [("v22.13.0", True), ("v22.12.9", False), ("v24.1.0", True), ("junk", False)])
def test_node_version(version, ok):
    assert doctor.node_is_new_enough(version) is ok


@pytest.mark.parametrize("needed_for,code", [("video", 1), ("voice", 0)])
def test_only_voice_may_be_missing(monkeypatch, cfg, capsys, needed_for, code):
    monkeypatch.setattr(doctor, "run_checks", lambda _: [Check("thing", False, "missing", "get it", needed_for)])
    assert cli.main(["--repo", str(cfg.repo), "doctor"]) == code
    out = capsys.readouterr().out
    assert "thing" in out and "get it" in out


def test_user_errors_have_no_traceback(repo, capsys):
    (repo / "training/config/production.json").unlink()
    assert cli.main(["--repo", str(repo), "doctor"]) == 2
    err = capsys.readouterr().err
    assert "production.json" in err and "Traceback" not in err


def test_voices_need_their_files_and_fingerprints(cfg):
    def voices():
        return next(c for c in run_checks(cfg) if c.name == "voice models")
    assert not voices().ok and "--download-voices" in voices().fix
    models = cfg.cache / "models"
    models.mkdir(parents=True)
    (models / "kokoro-v1.0.onnx").write_bytes(b"not the model")
    (models / "voices-v1.0.bin").write_bytes(b"not the voices")
    assert not voices().ok
