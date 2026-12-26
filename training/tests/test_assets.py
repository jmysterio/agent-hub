import hashlib
import struct
import zlib
from dataclasses import replace

import pytest
from conftest import GitRepo, errors

from training_video import assets
from training_video.assets import check_assets, picture_size, read_asset
from training_video.config import UserError



def chunk(kind, data):
    return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))


def png(wide=8, high=6, interlaced=0, rows=None, idat=None, bits=8, color=0, packing=0, sieve=0, extra=b""):
    """A small grey picture, or a broken one."""
    rows = b"".join(b"\0" + b"\x80" * wide for _ in range(high)) if rows is None else rows
    return (b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", wide, high, bits, color, packing, sieve, interlaced)) + extra
            + chunk(b"IDAT", zlib.compress(rows) if idat is None else idat) + chunk(b"IEND", b""))


PNG = png()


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


@pytest.mark.parametrize("bad", [
    PNG[:8] + b"#!/bin/sh\necho not a picture\n" * 9,
    PNG[:-30],
    PNG[:8] + PNG[33:],
    png(rows=b"\0" * 5),
    png(idat=b"junk"),
    PNG[:45] + bytes([PNG[45] ^ 1]) + PNG[46:],
    PNG[:16] + b"\0\0\0\0" + PNG[20:],
], ids=["script behind a header", "cut short", "no size", "too few rows", "not compressed", "one changed byte", "no width"])
def test_a_file_that_only_starts_like_a_png_names_its_scene(video, world, from_git, bad):
    video["scenes"][0]["states"][0].update(screenshot="dash", demo_data=True)
    (world.sources["app"] / "dash.png").write_bytes(bad)
    repo = GitRepo.git
    app = type("R", (), {"path": world.sources["app"]})
    repo(app, "commit", "-q", "-am", "swapped")
    from_git.update(commit=repo(app, "rev-parse", "HEAD"), sha256=hashlib.sha256(bad).hexdigest())
    [found] = check_assets(video, world)
    assert found.where == "assets/dash" and "scene intro" in found.message


FLAT = b"\0" * 54  # 6 rows of 8 pixels, each with its filter byte


@pytest.mark.parametrize("bad", [
    png(rows=b"\0" * 6, bits=0), png(rows=FLAT, bits=3), png(rows=FLAT, color=3), png(rows=FLAT, color=3, extra=chunk(b"PLTE", b"")),
    png(rows=FLAT, color=3, extra=chunk(b"PLTE", b"\0" * 4)), png(rows=b"\0" * 45 + b"\7" + b"\0" * 8), png(packing=1), png(sieve=1),
    png(interlaced=2), png(rows=b"\0" * 102, bits=16, color=3, extra=chunk(b"PLTE", b"\0" * 3)), png(extra=chunk(b"ABCD", b"x")),
    png(extra=chunk(b"acTL", struct.pack(">II", 9, 0))), png(wide=1, high=1_000_001),
    png(idat=zlib.compress(FLAT)[:-4]), PNG[:33] + chunk(b"IDAT", b"") + chunk(b"tEXt", b"a") + PNG[33:],
], ids=["no bit depth", "odd bit depth", "no palette", "empty palette", "broken palette", "bad row filter", "bad packing", "bad filter method",
        "bad interlacing", "palette too deep", "unknown part", "animated", "far too long", "no checksum at the end", "pixels in pieces"])
def test_a_png_no_browser_can_draw_is_refused(bad):
    with pytest.raises(UserError, match="isn't a whole PNG|animated|by 1000001"):
        picture_size(bad, "x")


def test_a_palette_picture_is_a_picture():
    assert picture_size(png(rows=FLAT, color=3, extra=chunk(b"PLTE", b"\0" * 3)), "x") == (8, 6)


def test_interlaced_pictures_are_pictures_too():
    # 8 by 6 in seven passes, each row with its filter byte
    rows = b"".join((b"\0" + bytes(w)) * h for w, h in [(1, 1), (1, 1), (2, 1), (2, 2), (4, 1), (4, 3), (8, 3)])
    assert picture_size(png(interlaced=1, rows=rows), "x") == (8, 6)
    with pytest.raises(UserError):
        picture_size(png(interlaced=1, rows=rows[:-1]), "x")


@pytest.mark.parametrize("in_git", [True, False])
def test_a_huge_file_is_refused_before_it_is_read(video, world, from_git, monkeypatch, in_git):
    monkeypatch.setattr(assets, "MAX_BYTES", len(PNG) - 1)
    folder = world.workspace / "projects/Tiny/visuals/imported"
    folder.mkdir(parents=True)
    (folder / "dash.png").write_bytes(PNG)
    if not in_git:
        del from_git["repo"], from_git["commit"]
    monkeypatch.setattr(assets, "git_bytes", lambda *_: pytest.fail("it was read"))
    monkeypatch.setattr("pathlib.Path.read_bytes", lambda _: pytest.fail("it was read"))
    [found] = check_assets(video, world)
    assert found.where == "assets/dash" and "MB" in found.message


def test_a_small_file_that_unpacks_huge_is_refused():
    with pytest.raises(UserError, match="40000 by 40000"):
        picture_size(png(40000, 40000, rows=b"\0"), "x")
    with pytest.raises(UserError, match="isn't a whole PNG"):
        picture_size(png(rows=bytes(50_000_000)), "x")


@pytest.mark.parametrize("link", ["file", "folder"])
def test_a_link_cannot_lead_out_of_the_imported_folder(video, world, from_git, tmp_path, link):
    del from_git["repo"], from_git["commit"]
    folder = world.workspace / "projects/Tiny/visuals/imported"
    folder.mkdir(parents=True)
    (tmp_path / "private").mkdir()
    (tmp_path / "private/dash.png").write_bytes(PNG)
    if link == "file":
        (folder / "dash.png").symlink_to(tmp_path / "private/dash.png")
    else:
        (folder / "in").symlink_to(tmp_path / "private")
        from_git["path"] = "in/dash.png"
    assert read_asset(from_git, video, world) is None
    assert errors(check_assets(video, world)) == ["assets/dash"]
