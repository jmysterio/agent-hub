import json
import shutil
import subprocess
from pathlib import Path

import pytest

TRAINING = Path(__file__).resolve().parents[1]


class GitRepo:
    def __init__(self, path):
        self.path = path
        path.mkdir()
        self.git("init", "-q", "-b", "main")

    def git(self, *args):
        done = subprocess.run(["git", "-c", "user.name=t", "-c", "user.email=t@example.com", "-c", "commit.gpgsign=false",
                               "-C", str(self.path), *args], check=True, capture_output=True, text=True)
        return done.stdout.strip()

    def commit(self, name, text):
        (self.path / name).write_text(text, encoding="utf-8")
        self.git("add", name)
        self.git("commit", "-q", "-m", name)
        self.git("update-ref", "refs/remotes/origin/main", "HEAD")
        return self.git("rev-parse", "HEAD")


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
    write_json(repo / "training/config/production.local.json", {
        "paths": {"library": str(tmp_path / "my videos"), "workspace": str(tmp_path / "my workspace")},
        "limits": {"narrated_seconds": [1, 420], "text_led_seconds": [1, 540]},
    })
    return load_config(repo)


def make_segment(id, text, claims=("c1",)):
    return {"id": id, "text": text, "kind": "claim", "claims": list(claims)}


@pytest.fixture
def video():
    """A small script that passes every check."""
    return {
        "video_id": "tiny-overview", "version": "1.0", "title": "Tiny overview", "description": "Two scenes.",
        "audience": "Anyone", "learning_objectives": ["Say what the hub does"],
        "library": {"project": "Tiny", "slug": "Tiny-Overview"},
        "protected_terms": ["NEON//OPS", "Agent Hub"],
        "diagrams": {"flow": "flowchart LR\n  hub[Agent Hub] --> app[NEON//OPS]"},
        "scenes": [
            {"id": "intro", "title": "What it is", "mode": "presentation", "covers": [1],
             "segments": [make_segment("s1", "Agent Hub holds one process."), make_segment("s2", "Every repo follows it.")],
             "states": [{"at_segment": "s1", "heading": "One process", "body": ["Shared by every repo"]}],
             "timing": {"pad_before": 0.3, "pad_after": 0.3}, "pronunciation": {}},
            {"id": "flow", "title": "How it flows", "mode": "animated-explainer", "covers": [2],
             "segments": [make_segment("s1", "NEON//OPS reads GitHub and never writes.")],
             "states": [{"at_segment": "s1", "heading": "Read-only", "body": [], "diagram": "flow", "highlight": ["app"]}],
             "timing": {"pad_before": 0.3, "pad_after": 0.3}, "pronunciation": {}},
        ],
        "assets": [],
        "required_subjects": [{"number": 1, "text": "What it is"}, {"number": 2, "text": "How it flows"}],
        "production": {"created_by": "test", "tools": {}, "notes": ""},
    }


def errors(findings):
    return [f.where for f in findings if f.level == "error"]
