import json
import shutil
from pathlib import Path

import pytest

TRAINING = Path(__file__).resolve().parents[1]


def write_json(path, data):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(data), encoding="utf-8")


@pytest.fixture
def repo(tmp_path):
    """A stand-in Agent Hub that holds only the shared settings."""
    root = tmp_path / "repo"
    shutil.copytree(TRAINING / "config", root / "training/config",
                    ignore=shutil.ignore_patterns("*.local.json"))
    return root


@pytest.fixture
def cfg(repo, tmp_path):
    from training_video.config import load_config
    write_json(repo / "training/config/production.local.json",
               {"paths": {"library": str(tmp_path / "my videos"), "workspace": str(tmp_path / "my workspace")}})
    return load_config(repo)
