import re
from dataclasses import replace
from pathlib import Path

import pytest
from conftest import write_json

from training_video.config import UserError, load_config, read_json
from training_video.contract import load_script

LOCAL = "training/config/production.local.json"


def test_default_paths_expand_home(repo, monkeypatch, tmp_path):
    monkeypatch.setenv("HOME", str(tmp_path))
    monkeypatch.setenv("USERPROFILE", str(tmp_path))
    cfg = load_config(repo)
    assert cfg.library == tmp_path / "Documents" / "agent hub videos"
    assert cfg.cache == tmp_path / "Documents" / "agent hub video workspace" / "cache"


def test_local_file_overrides_shared_config(repo):
    write_json(repo / LOCAL, {"paths": {"library": "/x/lib"}})
    cfg = load_config(repo)
    assert cfg.library == Path("/x/lib")
    assert cfg.video["width"] == 1920


def test_source_folders_are_beside_the_repo(repo):
    sources = load_config(repo).sources
    assert sources["agent-hub"] == repo.resolve()
    assert sources["agent-hub-dashboard"] == repo.resolve().parent / "agent-hub-dashboard"


def test_missing_parent_folder_is_a_stop(repo, tmp_path):
    cfg = replace(load_config(repo), library=Path("/no/such/place/videos"), workspace=tmp_path / "work")
    with pytest.raises(UserError, match=re.escape(str(Path("/no/such/place")))):
        cfg.ensure_dirs()
    assert not (tmp_path / "work").exists()


def test_folders_with_spaces_are_made(cfg):
    cfg.ensure_dirs()
    assert cfg.library.name == "my videos" and cfg.library.is_dir()
    assert cfg.temp.is_dir() and cfg.cache.is_dir() and cfg.logs.is_dir()


def test_bad_setting_names_the_setting(repo):
    write_json(repo / LOCAL, {"video": {"fps": "fast"}})
    with pytest.raises(UserError, match="video/fps"):
        load_config(repo)


def test_broken_json_names_the_file(repo):
    (repo / LOCAL).write_text("{oops", encoding="utf-8")
    with pytest.raises(UserError, match="production.local.json"):
        load_config(repo)


def test_a_file_nested_too_deep_is_not_json_we_can_read(tmp_path):
    (tmp_path / "deep.json").write_text("[" * 200_000, encoding="utf-8")
    with pytest.raises(UserError, match="deep.json"):
        read_json(tmp_path / "deep.json")
    (tmp_path / "deep.json").write_text('{"a":' * 900 + "1" + "}" * 900, encoding="utf-8")
    with pytest.raises(UserError, match="deep.json"):
        load_script(tmp_path / "deep.json")
