import subprocess
from dataclasses import replace

import pytest
from conftest import errors

from training_video.config import UserError
from training_video.evidence import add_claim, check_evidence, fingerprint

README = """# Agent Hub

One process for every repo.

## Map

The agents live in agents/.

## Other

Nothing here.
"""
CODE = 'export const POLL_MS = 300000;\nexport function classify(x: number) {\n  return POLL_MS;\n}\n'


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


@pytest.fixture
def gitrepo(tmp_path):
    repo = GitRepo(tmp_path / "hub clone")
    repo.commit("code.ts", CODE)
    repo.commit("README.md", README)
    return repo


@pytest.fixture
def world(gitrepo, cfg):
    return replace(cfg, sources={"agent-hub": gitrepo.path})


@pytest.fixture
def claim(gitrepo):
    return {"id": "c1", "claim": "One process", "repo": "agent-hub", "path": "README.md",
            "anchor": {"type": "heading", "value": "Agent Hub"}, "commit": gitrepo.git("rev-parse", "HEAD"),
            "excerpt": "One process for every repo.", "fingerprint": fingerprint("One process for every repo.")}


@pytest.fixture
def check(video, world):
    return lambda claim, cfg=world: check_evidence(video, {"claims": [claim]}, cfg)


def assert_error(findings, text):
    assert [f.where for f in findings if f.level == "error"] == ["evidence/c1"], findings
    assert text in findings[0].message


def test_good_claim_passes(check, claim):
    assert check(claim) == []


def test_spacing_does_not_matter(check, claim):
    claim["excerpt"] = "One process\n  for every repo."
    assert check(claim) == []


def test_excerpt_not_in_file_is_an_error(check, claim):
    claim.update(excerpt="made up", fingerprint=fingerprint("made up"))
    assert_error(check(claim), "not in")


def test_edited_excerpt_no_longer_matches_its_fingerprint(check, claim):
    claim["excerpt"] = "One process for every"
    assert_error(check(claim), "fingerprint")


def test_missing_heading_is_an_error(check, claim):
    claim["anchor"]["value"] = "Nope"
    assert_error(check(claim), "Nope")


def test_excerpt_under_another_heading_is_an_error(check, claim):
    claim["anchor"]["value"] = "Map"
    assert_error(check(claim), "Map")


@pytest.mark.parametrize("anchor,excerpt,ok", [
    ({"type": "symbol", "value": "classify"}, "export function classify", True),
    ({"type": "symbol", "value": "missing"}, "export function classify", False),
    ({"type": "lines", "value": "1-1"}, "POLL_MS = 300000", True),
    ({"type": "lines", "value": "2-4"}, "POLL_MS = 300000", False),
    ({"type": "lines", "value": "x"}, "POLL_MS = 300000", False),
])
def test_code_anchors(check, claim, anchor, excerpt, ok):
    claim.update(path="code.ts", anchor=anchor, excerpt=excerpt, fingerprint=fingerprint(excerpt))
    assert (check(claim) == []) is ok


def test_json_key(gitrepo, check, claim):
    commit = gitrepo.commit("list.json", '{"repos": ["a/b"]}')
    claim.update(path="list.json", commit=commit, anchor={"type": "key", "value": "repos"},
                 excerpt='["a/b"]', fingerprint=fingerprint('["a/b"]'))
    assert check(claim) == []
    claim["anchor"]["value"] = "nope"
    assert_error(check(claim), "nope")


def test_uncommitted_edits_are_not_evidence(gitrepo, check, claim):
    (gitrepo.path / "README.md").write_text("gone", encoding="utf-8")
    assert check(claim) == []


def test_newer_commit_that_drops_the_excerpt_is_stale(gitrepo, check, claim):
    gitrepo.commit("README.md", "different")
    assert_error(check(claim), "changed since")


def test_newer_commit_that_keeps_the_excerpt_is_fine(gitrepo, check, claim):
    gitrepo.commit("README.md", README + "\nMore.\n")
    assert check(claim) == []


def test_deleted_file_is_stale(gitrepo, check, claim):
    gitrepo.git("rm", "-q", "README.md")
    gitrepo.git("commit", "-q", "-m", "gone")
    gitrepo.git("update-ref", "refs/remotes/origin/main", "HEAD")
    assert_error(check(claim), "changed since")


def test_script_naming_unknown_claim_is_an_error(video, world, claim):
    video["scenes"][1]["segments"][0]["claims"] = ["c99"]
    assert errors(check_evidence(video, {"claims": [claim]}, world)) == ["scenes/flow/segments/s1"]


def test_unused_claim_is_a_warning(video, world, claim):
    findings = check_evidence(video, {"claims": [claim, dict(claim, id="c2")]}, world)
    assert [(f.level, f.where) for f in findings] == [("warning", "evidence/c2")]


def test_two_claims_with_one_id_is_an_error(check, video, world, claim):
    assert errors(check_evidence(video, {"claims": [claim, claim]}, world)) == ["evidence/c1"]


def test_missing_clone_says_how_to_get_it(check, cfg, claim):
    claim["repo"] = "agent-hub-dashboard"
    with pytest.raises(UserError, match="git clone .*agent-hub-dashboard"):
        check(claim, cfg)


def test_repo_not_in_settings_is_an_error(check, claim):
    claim["repo"] = "elsewhere"
    assert_error(check(claim), "production.json")


def test_commit_not_fetched_says_fetch(check, claim):
    claim["commit"] = "0" * 40
    with pytest.raises(UserError, match="git .*fetch"):
        check(claim)


@pytest.mark.parametrize("path", ["../secret", "/etc/passwd", "docs/../../secret", r"..\secret", "C:/secret"])
def test_path_escaping_the_repo_is_refused(check, claim, path):
    claim["path"] = path
    assert_error(check(claim), "outside")


def test_add_claim_fills_in_commit_and_fingerprint(gitrepo, world, check):
    evidence = {"claims": []}
    add_claim(evidence, id="c1", claim="One process", repo="agent-hub", path="README.md",
              anchor={"type": "heading", "value": "Agent Hub"}, excerpt="One process for every repo.", cfg=world)
    assert evidence["claims"][0]["commit"] == gitrepo.git("rev-parse", "HEAD")
    assert check(evidence["claims"][0]) == []


def test_add_claim_refuses_what_it_cannot_find(world):
    evidence = {"claims": []}
    with pytest.raises(UserError, match="not in"):
        add_claim(evidence, id="c1", claim="x", repo="agent-hub", path="README.md",
                  anchor={"type": "heading", "value": "Agent Hub"}, excerpt="made up", cfg=world)
    assert evidence["claims"] == []
