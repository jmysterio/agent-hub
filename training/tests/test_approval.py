import copy
from types import SimpleNamespace

import pytest
from conftest import GitRepo, write_json

from training_video.approval import ApprovalError, verify_approval
from training_video.contract import content_hash

SCRIPT = "training/videos/tiny-overview/script.json"


def save(repo, video):
    write_json(repo.path / SCRIPT, video)
    repo.git("add", "-A")
    repo.git("commit", "-q", "-m", "script")
    return repo.git("rev-parse", "HEAD")


@pytest.fixture
def world(tmp_path, video):
    """A repo whose script reached main through pull request 12, merged by the owner."""
    origin = GitRepo(tmp_path / "origin")
    origin.git("config", "receive.denyCurrentBranch", "ignore")
    repo = GitRepo(tmp_path / "hub")
    repo.git("remote", "add", "origin", str(origin.path))
    repo.commit("README.md", "hub")
    repo.git("switch", "-q", "-c", "release/1")
    head = save(repo, video)
    repo.git("switch", "-q", "main")
    repo.git("merge", "-q", "--no-ff", "-m", "Merge pull request #12", "release/1")
    merge = repo.git("rev-parse", "HEAD")
    repo.git("push", "-q", "origin", "main")
    pull = {"number": 12, "html_url": "https://github.com/o/hub/pull/12", "merge_commit_sha": merge, "merged_at": "2026-12-26T00:00:00Z",
            "base": {"ref": "main"}, "head": {"sha": head}, "merged_by": {"login": "owner"}}
    return SimpleNamespace(repo=repo, video=copy.deepcopy(video), merge=merge, pull=pull, others=[], online=True)


def verify(world):
    def gh(path):
        if not world.online:
            raise OSError("no network")
        pulls = [world.pull, *world.others]
        if path.startswith("repos/o/hub/pulls/"):
            return next(pull for pull in pulls if path.endswith(f"/{pull['number']}"))
        sha = path.removeprefix("repos/o/hub/commits/").removesuffix("/pulls")
        # the list leaves out who merged it, as GitHub does
        return [{k: v for k, v in pull.items() if k != "merged_by"} for pull in pulls if pull["merge_commit_sha"] == sha]
    return verify_approval(world.repo.path, SCRIPT, "owner", gh, "o/hub")


def test_merged_script_is_approved(world):
    approval = verify(world)
    assert (approval.pr_number, approval.merged_by, approval.merge_sha) == (12, "owner", world.merge)
    assert approval.head_sha == world.pull["head"]["sha"]
    assert approval.content_hash == content_hash(world.video)


def not_on_main(w):
    w.repo.git("rm", "-q", SCRIPT)
    w.repo.git("commit", "-q", "-m", "gone")
    w.repo.git("push", "-q", "origin", "main")
    write_json(w.repo.path / SCRIPT, w.video)


def edit_one_word_locally(w):
    w.video["scenes"][0]["segments"][0]["text"] += " Always."
    write_json(w.repo.path / SCRIPT, w.video)


def pushed_without_pr(w):
    w.video["title"] = "Pushed straight to main"
    save(w.repo, w.video)
    w.repo.git("push", "-q", "origin", "main")


def merged_by_someone_else(w): w.pull["merged_by"] = {"login": "stranger"}
def merged_into_another_branch(w): w.pull["base"]["ref"] = "release/1"
def gh_offline(w): w.online = False
def github_unreachable(w): w.repo.git("remote", "set-url", "origin", "/no/such/repo")


def head_has_other_words(w):
    w.repo.git("switch", "-q", "release/1")
    w.pull["head"]["sha"] = save(w.repo, dict(w.video, title="Before a late edit"))
    w.repo.git("switch", "-q", "main")


@pytest.mark.parametrize("change,code", [
    (not_on_main, "not-on-main"), (edit_one_word_locally, "changed-since-approval"),
    (pushed_without_pr, "no-merged-pr"), (merged_into_another_branch, "no-merged-pr"),
    (merged_by_someone_else, "wrong-approver"), (head_has_other_words, "head-mismatch"),
    (gh_offline, "cannot-verify"), (github_unreachable, "cannot-verify"),
], ids=lambda v: getattr(v, "__name__", v))
def test_not_approved(world, change, code):
    change(world)
    with pytest.raises(ApprovalError) as caught:
        verify(world)
    assert caught.value.code == code


def test_timing_change_keeps_approval(world):
    world.video["scenes"][0]["timing"]["pad_after"] = 1.0
    write_json(world.repo.path / SCRIPT, world.video)
    assert verify(world).pr_number == 12


def test_later_merges_that_leave_the_script_alone_keep_approval(world):
    world.repo.commit("README.md", "newer")
    world.repo.git("push", "-q", "origin", "main")
    assert verify(world).pr_number == 12


def test_broken_script_on_main_is_not_approved(world):
    (world.repo.path / SCRIPT).write_text("{oops", encoding="utf-8")
    world.repo.git("commit", "-qam", "broken")
    world.repo.git("push", "-q", "origin", "main")
    write_json(world.repo.path / SCRIPT, world.video)
    with pytest.raises(ApprovalError) as caught:
        verify(world)
    assert caught.value.code == "changed-since-approval"


def test_a_clone_that_follows_another_branch_still_sees_the_newest_main(world, tmp_path):
    world.repo.git("config", "remote.origin.fetch", "+refs/heads/other:refs/remotes/origin/other")
    world.repo.git("push", "-q", "origin", "main:other")
    second = GitRepo.__new__(GitRepo)
    second.path = tmp_path / "second"
    world.repo.git("clone", "-q", str(tmp_path / "origin"), str(second.path))
    save(second, dict(world.video, title="Changed on GitHub"))
    second.git("push", "-q", "origin", "HEAD:main")
    with pytest.raises(ApprovalError) as caught:
        verify(world)
    assert caught.value.code == "changed-since-approval"


SAID = "training/config/pronunciation.json"


def test_a_respelling_nobody_merged_is_not_approved(world):
    """It changes what the voice says, so it's part of the words."""
    world.video["scenes"][0]["pronunciation"] = {"Agent Hub": "Something else entirely"}
    write_json(world.repo.path / SCRIPT, world.video)
    with pytest.raises(ApprovalError) as caught:
        verify(world)
    assert caught.value.code == "changed-since-approval"


def merge_respellings(world, said, number=13, by="owner"):
    """The shared list reaches main through a pull request of its own."""
    repo = world.repo
    repo.git("switch", "-q", "-c", f"say/{number}")
    write_json(repo.path / SAID, said)
    repo.git("add", "-A")
    repo.git("commit", "-q", "-m", "how to say it")
    head = repo.git("rev-parse", "HEAD")
    repo.git("switch", "-q", "main")
    repo.git("merge", "-q", "--no-ff", "-m", f"Merge pull request #{number}", f"say/{number}")
    repo.git("push", "-q", "origin", "main")
    world.others.append(dict(world.pull, number=number, merge_commit_sha=repo.git("rev-parse", "HEAD"), head={"sha": head}, merged_by={"login": by}))
    return world.others[-1]


def refused(world):
    with pytest.raises(ApprovalError) as caught:
        verify(world)
    assert SAID in str(caught.value)
    return caught.value.code


def test_the_shared_respellings_must_be_the_merged_ones(world):
    write_json(world.repo.path / SAID, {"CI": "C I"})
    assert refused(world) == "pronunciation-not-merged"
    (world.repo.path / SAID).unlink()
    merge_respellings(world, {"CI": "C I"})
    approval = verify(world)
    assert (approval.pr_number, approval.merge_sha) == (12, world.merge)


def test_only_the_owners_merge_changes_how_a_name_is_said(world):
    merge_respellings(world, {"CI": "C I"}, by="stranger")
    assert refused(world) == "wrong-approver"
    merge_respellings(world, {"CI": "see eye"}, number=14)
    assert verify(world).pr_number == 12


def test_respellings_pushed_straight_to_main_are_not_approved(world):
    write_json(world.repo.path / SAID, {"CI": "C I"})
    world.repo.git("add", "-A")
    world.repo.git("commit", "-q", "-m", "how to say it")
    world.repo.git("push", "-q", "origin", "main")
    assert refused(world) == "no-merged-pr"


def test_respellings_taken_off_main_by_a_push_are_not_approved(world):
    merge_respellings(world, {"CI": "C I"})
    world.repo.git("rm", "-q", SAID)
    world.repo.git("commit", "-q", "-m", "gone")
    world.repo.git("push", "-q", "origin", "main")
    assert refused(world) == "no-merged-pr"


def test_the_pull_request_showed_the_same_respellings(world):
    pull = merge_respellings(world, {"CI": "C I"})
    pull["head"] = world.pull["head"]
    assert refused(world) == "head-mismatch"
