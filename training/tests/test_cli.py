import copy
import hashlib
import json

import pytest
from conftest import GitRepo, write_json

from training_video import cli
from training_video.evidence import add_claim


@pytest.fixture
def hub(repo, tmp_path, video):
    """The stand-in hub as a git repo, with one valid video whose evidence is in it."""
    write_json(repo / "training/config/production.local.json", {
        "paths": {"library": str(tmp_path / "my videos"), "workspace": str(tmp_path / "my workspace")},
        "limits": {"narrated_seconds": [1, 420], "text_led_seconds": [1, 540]},
        "sources": {"agent-hub-dashboard": {"path": str(tmp_path / "app")}},
    })
    repo.joinpath("README.md").write_text("# Agent Hub\n\nOne process for every repo.\n", encoding="utf-8")
    git = GitRepo.__new__(GitRepo)
    git.path = repo
    git.git("init", "-q", "-b", "main")
    git.git("remote", "add", "origin", str(repo))
    git.git("add", "-A")
    git.git("commit", "-q", "-m", "start")
    app = GitRepo(tmp_path / "app")
    app.git("remote", "add", "origin", str(app.path))
    tokens = (cli.HUB / "training/tests/data/tokens.css").read_text(encoding="utf-8")
    (app.path / "src/ui").mkdir(parents=True)
    app.commit("src/ui/tokens.css", tokens)
    git.git("fetch", "-q", "origin")

    folder = repo / "training/videos/tiny-overview"
    write_json(folder / "script.json", video)
    write_json(folder / "script.technical.json", video)
    evidence = {"claims": []}
    add_claim(evidence, id="c1", claim="One process", repo="agent-hub", path="README.md",
              anchor={"type": "heading", "value": "Agent Hub"}, excerpt="One process for every repo.",
              cfg=cli.load_config(repo))
    write_json(folder / "evidence.json", evidence)
    assert run(repo, "draft", "tiny-overview") == 0
    return repo


def run(repo, *args):
    return cli.main(["--repo", str(repo), *args])


def edit(hub, name, change):
    path = hub / "training/videos/tiny-overview" / name
    data = json.loads(path.read_text(encoding="utf-8"))
    change(data)
    write_json(path, data)


def test_validate_passes_a_good_script(hub, capsys):
    assert run(hub, "validate", "tiny-overview") == 0
    assert "0 errors" in capsys.readouterr().out


def test_validate_names_the_scene_and_sentence(hub, capsys):
    for name in ("script.json", "script.technical.json"):
        edit(hub, name, lambda s: s["scenes"][0]["segments"][0].update(claims=[]))
    assert run(hub, "validate", "tiny-overview") == 1
    out = capsys.readouterr().out
    assert "scenes/intro/segments/s1" in out and "Agent Hub holds one process." in out


def test_validate_compares_with_the_technical_script(hub, capsys):
    edit(hub, "script.json", lambda s: s["scenes"][1]["segments"][0].update(text="NEON//OPS reads GitHub and writes."))
    assert run(hub, "validate", "tiny-overview") == 1
    assert "never" in capsys.readouterr().out


def test_validate_notices_an_old_script_md(hub, capsys):
    (hub / "training/videos/tiny-overview/script.md").write_text("old", encoding="utf-8")
    assert run(hub, "validate", "tiny-overview") == 1
    assert "training-video draft" in capsys.readouterr().out


def test_validate_checks_the_pictures(hub, capsys):
    asset = {"id": "dash", "path": "assets/dash.png", "source": "x", "licence": "own", "sha256": hashlib.sha256(b"x").hexdigest()}
    for name in ("script.json", "script.technical.json"):
        edit(hub, name, lambda s: s["assets"].append(asset))
    assert run(hub, "draft", "tiny-overview") == 0
    assert run(hub, "validate", "tiny-overview") == 1
    assert "assets/dash" in capsys.readouterr().out


def test_draft_scaffolds_a_new_video_and_never_overwrites(hub, capsys):
    folder = hub / "training/videos/next-one"
    assert run(hub, "draft", "next-one") == 0
    made = json.loads((folder / "script.technical.json").read_text(encoding="utf-8"))
    assert made["video_id"] == "next-one"
    assert not (folder / "script.json").exists()
    made["title"] = "Mine"
    write_json(folder / "script.technical.json", made)
    write_json(folder / "script.json", made)
    before = copy.deepcopy(made)
    assert run(hub, "draft", "next-one") == 0
    assert json.loads((folder / "script.technical.json").read_text(encoding="utf-8")) == before
    assert json.loads((folder / "script.json").read_text(encoding="utf-8")) == before
    assert "# Mine" in (folder / "script.md").read_text(encoding="utf-8")


@pytest.mark.parametrize("name", ["../up", "Has Space", ""])
def test_video_names_cannot_leave_the_folder(hub, capsys, name):
    assert run(hub, "draft", name) == 2
    assert "small letters" in capsys.readouterr().err


def test_unknown_video_lists_the_ones_there_are(hub, capsys):
    assert run(hub, "validate", "nope") == 2
    assert "tiny-overview" in capsys.readouterr().err


def test_audit_writes_an_inventory_and_checks_the_look(hub, tmp_path, capsys):
    assert run(hub, "audit", "tiny-overview") == 0
    found = list((tmp_path / "my workspace/projects/Tiny/research").glob("*.json"))
    data = json.loads(found[0].read_text(encoding="utf-8"))
    assert "README.md" in data["repos"]["agent-hub"]["files"]
    assert len(data["repos"]["agent-hub"]["commit"]) == 40


def test_audit_reports_a_changed_app_color(hub, tmp_path, capsys):
    app = GitRepo.__new__(GitRepo)
    app.path = tmp_path / "app"
    css = (app.path / "src/ui/tokens.css").read_text(encoding="utf-8")
    app.commit("src/ui/tokens.css", css.replace("#00DFA5", "#00DFA6"))
    assert run(hub, "audit", "tiny-overview") == 1
    assert "theme/teal" in capsys.readouterr().out


def test_validate_sees_a_changed_source_whatever_the_clone_follows(hub, tmp_path, capsys):
    newer = GitRepo.__new__(GitRepo)
    newer.path = tmp_path / "newer"
    app = GitRepo.__new__(GitRepo)
    app.path = hub
    app.git("clone", "-q", str(hub), str(newer.path))
    newer.commit("README.md", "# Agent Hub\n\nTwo processes now.\n")
    app.git("remote", "set-url", "origin", str(newer.path))
    app.git("config", "remote.origin.fetch", "+refs/heads/other:refs/remotes/origin/other")
    newer.git("branch", "other")
    assert run(hub, "validate", "tiny-overview") == 1
    assert "The source changed" in capsys.readouterr().out


def test_a_full_disk_has_no_traceback(hub, capsys, monkeypatch):
    monkeypatch.setattr(cli, "write_json", lambda *_: (_ for _ in ()).throw(OSError(28, "No space left on device")))
    assert run(hub, "draft", "next-one") == 2
    assert "No space left" in capsys.readouterr().err
