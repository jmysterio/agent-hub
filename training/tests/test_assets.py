import hashlib
from dataclasses import replace

import pytest
from conftest import GitRepo, errors

from training_video.assets import check_assets, read_asset
from training_video.config import UserError

PNG = b"\x89PNG\r\n\x1a\n not really \xff"


@pytest.fixture
def world(tmp_path, cfg):
    app = GitRepo(tmp_path / "app")
    (app.path / "dash.png").write_bytes(PNG)
    app.git("add", "-A")
    app.git("commit", "-q", "-m", "screenshot")
    return replace(cfg, sources={"app": app.path}, github={"app": "o/app"})


@pytest.fixture
def from_git(video, world):
    asset = {"id": "dash", "repo": "app", "commit": GitRepo.git(type("R", (), {"path": world.sources["app"]}), "rev-parse", "HEAD"),
             "path": "dash.png", "source": "the app", "licence": "own work", "sha256": hashlib.sha256(PNG).hexdigest()}
    video["assets"] = [asset]
    return asset


def test_picture_comes_from_the_repo_at_its_commit(video, world, from_git):
    (world.sources["app"] / "dash.png").write_bytes(b"newer")
    assert check_assets(video, world) == []
    assert read_asset(from_git, video, world) == PNG


@pytest.mark.parametrize("change", [{"path": "nope.png"}, {"sha256": "0" * 64}, {"repo": "elsewhere"}, {"path": "../dash.png"}],
                         ids=lambda c: next(iter(c)))
def test_missing_or_changed_picture_is_an_error(video, world, from_git, change):
    from_git.update(change)
    assert errors(check_assets(video, world)) == ["assets/dash"]


def test_commit_that_is_not_here_says_fetch(video, world, from_git):
    from_git["commit"] = "0" * 40
    with pytest.raises(UserError, match="fetch"):
        check_assets(video, world)


def test_outside_artwork_comes_from_the_workspace(video, world, from_git):
    del from_git["repo"], from_git["commit"]
    assert errors(check_assets(video, world)) == ["assets/dash"]
    folder = world.workspace / "projects/Tiny/visuals/imported"
    folder.mkdir(parents=True)
    (folder / "dash.png").write_bytes(PNG)
    assert check_assets(video, world) == []


def test_outside_artwork_cannot_come_from_elsewhere(video, world, from_git):
    del from_git["repo"], from_git["commit"]
    folder = world.workspace / "projects/Tiny/visuals"
    folder.mkdir(parents=True)
    (folder / "secret.png").write_bytes(PNG)
    from_git["path"] = "../secret.png"
    assert errors(check_assets(video, world)) == ["assets/dash"]
