import copy
import json
from types import SimpleNamespace

import pytest
from conftest import GitRepo, write_json

from training_video.approval import ApprovalError, verify_approval
from training_video.config import read_json
from training_video.contract import content_hash, load_script

SCRIPT = "training/videos/tiny-overview/script.json"
SAID = "training/config/pronunciation.json"
OWNER = "training/config/production.json"


def save(repo, video):
    (repo.path / SCRIPT).parent.mkdir(parents=True, exist_ok=True)
    (repo.path / SCRIPT).write_text(json.dumps(video, indent=2), encoding="utf-8")  # a line each, as in the real ones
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
    write_json(repo.path / OWNER, {"approver": "owner", "sources": {"hub": {"path": ".", "github": "o/hub"}, "app": {"path": "../app", "github": "o/app"}}})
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
    said = world.repo.path / SAID
    return verify_approval(world.repo.path, SCRIPT, load_script(world.repo.path / SCRIPT), read_json(said) if said.is_file() else None, gh)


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


def merge_script(world, video, number, by="owner", start="main"):
    """The script reaches main through a pull request of its own, branched from `start`."""
    repo = world.repo
    repo.git("switch", "-q", "-c", f"script/{number}", start)
    head = save(repo, video)
    repo.git("switch", "-q", "main")
    repo.git("merge", "-q", "--no-ff", "-m", f"Merge pull request #{number}", f"script/{number}")
    repo.git("push", "-q", "origin", "main")
    world.others.append(dict(world.pull, number=number, merge_commit_sha=repo.git("rev-parse", "HEAD"), head={"sha": head}, merged_by={"login": by}))


def write(repo, path, data):
    (repo.path / path).parent.mkdir(parents=True, exist_ok=True)
    (repo.path / path).write_text(data if isinstance(data, str) else json.dumps(data, indent=2), encoding="utf-8")
    repo.git("add", "-A")


def propose(world, branch, number, by="owner"):
    """Commit what is waiting, then merge the branch as a pull request."""
    repo = world.repo
    if repo.git("status", "--porcelain"):
        repo.git("commit", "-q", "-m", "work")
    head = repo.git("rev-parse", branch)
    repo.git("switch", "-q", "main")
    repo.git("merge", "-q", "--no-ff", "-m", f"Merge pull request #{number}", branch)
    repo.git("push", "-q", "origin", "main")
    world.others.append(dict(world.pull, number=number, merge_commit_sha=repo.git("rev-parse", "HEAD"), head={"sha": head}, merged_by={"login": by}))


def push_script(world, video):
    save(world.repo, video)
    world.repo.git("push", "-q", "origin", "main")


def code_of(world):
    with pytest.raises(ApprovalError) as caught:
        verify(world)
    return caught.value.code


@pytest.mark.parametrize("how,code", [("push", "no-merged-pr"), ("stranger", "wrong-approver")])
def test_a_later_owner_merge_does_not_approve_someone_elses_line(world, how, code):
    """The owner's pull request only showed the owner its own line."""
    sneaky = copy.deepcopy(world.video)
    sneaky["scenes"][0]["segments"][0]["text"] = "Nobody read this."
    push_script(world, sneaky) if how == "push" else merge_script(world, sneaky, 20, by="stranger")
    merge_script(world, sneaky | {"audience": "The owner changed this line"}, 21)
    assert code_of(world) == code


@pytest.mark.parametrize("how,code", [("push", "no-merged-pr"), ("stranger", "wrong-approver")])
def test_a_later_owner_merge_does_not_approve_someone_elses_respelling(world, how, code):
    merge_respellings(world, {"CI": "C I"})
    if how == "push":
        write_json(world.repo.path / SAID, {"CI": "rude"})
        world.repo.git("commit", "-q", "-am", "sneaky")
        world.repo.git("push", "-q", "origin", "main")
    else:
        merge_respellings(world, {"CI": "rude"}, number=20, by="stranger")
    merge_respellings(world, {"CI": "rude", "PR": "P R"}, number=21)
    assert code_of(world) == code


def test_moving_the_file_does_not_hide_an_older_change(world):
    """GitHub shows a moved file as moved, with only the lines that changed."""
    old = world.repo.path / "training/videos/old/script.json"
    old.parent.mkdir(parents=True)
    world.repo.git("mv", SCRIPT, "training/videos/old/script.json")
    old.write_text(json.dumps(world.video | {"title": "Nobody read this"}, indent=2), encoding="utf-8")
    world.repo.git("commit", "-q", "-am", "sneaky")
    world.repo.git("push", "-q", "origin", "main")
    world.repo.git("switch", "-q", "-c", "move")
    (world.repo.path / SCRIPT).parent.mkdir(parents=True, exist_ok=True)
    world.repo.git("mv", "training/videos/old/script.json", SCRIPT)
    merge_script(world, world.video | {"title": "Nobody read this"}, 21, start="move")
    assert code_of(world) == "no-merged-pr"


def test_a_line_carried_into_a_moved_and_rewritten_file_is_not_approved(world):
    """The pull request moves the script and rewrites much of it. Meanwhile a push changes the old file, and Git carries that along."""
    repo, old = world.repo, "training/videos/old/script.json"
    first = world.video | {"learning_objectives": [f"Objective number {n} of the video." for n in range(200)]}
    repo.git("switch", "-q", "-c", "start")
    repo.git("rm", "-q", SCRIPT)
    write(repo, old, first)
    propose(world, "start", 14)
    repo.git("switch", "-q", "-c", "move")
    write(repo, SCRIPT, first | {"learning_objectives": [f"The owner wrote line {n} in quite another way." for n in range(85)] + first["learning_objectives"][85:]})
    repo.git("rm", "-q", old)
    repo.git("commit", "-q", "-m", "move")
    repo.git("switch", "-q", "main")
    lines = first["learning_objectives"]
    write(repo, old, first | {"learning_objectives": lines[:100] + lines[180:190] + ["Nobody read this."] + lines[191:]})
    propose(world, "move", 21)
    assert "Nobody read this." in (repo.path / SCRIPT).read_text(encoding="utf-8")
    assert code_of(world) in ("no-merged-pr", "head-mismatch")


def test_a_new_file_must_be_the_one_the_pull_request_showed(world):
    """The merge itself can carry other words than the pull request did."""
    repo = world.repo
    repo.git("rm", "-q", SCRIPT)
    repo.git("commit", "-q", "-m", "gone")
    merge_script(world, world.video, 21)
    save(repo, world.video | {"title": "Nobody read this"})
    repo.git("reset", "-q", "--soft", "HEAD^")
    repo.git("commit", "-q", "--amend", "--no-edit")
    repo.git("push", "-q", "--force", "origin", "main")
    world.others[-1]["merge_commit_sha"] = repo.git("rev-parse", "HEAD")
    assert code_of(world) == "head-mismatch"


def roll_back(world, to):
    """Push a merge that puts `to` back and makes it look like the main line."""
    tip = world.repo.git("rev-parse", "main")
    made = world.repo.git("commit-tree", f"{to}^{{tree}}", "-p", to, "-p", tip, "-m", "sync")
    world.repo.git("reset", "-q", "--hard", made)
    world.repo.git("push", "-q", "origin", "main")


@pytest.mark.parametrize("later", [False, True], ids=["alone", "before another merge"])
def test_a_push_cannot_put_an_older_script_back(world, later):
    old = world.merge
    merge_script(world, world.video | {"title": "Corrected"}, 20)
    roll_back(world, old)
    if later:
        merge_script(world, world.video | {"audience": "Another line"}, 21)
    assert code_of(world) == "undone-by-a-push"


def test_a_push_cannot_put_older_respellings_back(world):
    old = merge_respellings(world, {"CI": "wrong"})["merge_commit_sha"]
    merge_respellings(world, {"CI": "C I"}, number=20)
    roll_back(world, old)
    assert refused(world) == "undone-by-a-push"


def test_a_push_cannot_take_respellings_away(world):
    merge_respellings(world, {"CI": "C I"})
    roll_back(world, world.merge)
    assert refused(world) == "undone-by-a-push"


def test_a_branch_that_tried_something_and_took_it_back_is_no_trouble(world):
    repo = world.repo
    repo.git("switch", "-q", "-c", "try")
    save(repo, world.video | {"title": "An idea"})
    save(repo, world.video)
    write(repo, "README.md", "other work")
    propose(world, "try", 20)
    assert verify(world).pr_number == 12


def test_the_same_change_in_two_pull_requests_is_no_trouble(world):
    before, new = world.repo.git("rev-parse", "main"), world.video | {"title": "Better"}
    merge_script(world, new, 20)
    world.repo.git("switch", "-q", "-c", "twin", before)
    write(world.repo, "README.md", "other work")
    save(world.repo, new)
    propose(world, "twin", 21)
    assert verify(world).pr_number == 20


def test_who_may_approve_comes_from_main(world):
    """A file on this computer can't name another owner, or another repo to ask."""
    world.pull["merged_by"] = {"login": "stranger"}
    mine = {"approver": "stranger", "sources": {"hub": {"path": ".", "github": "stranger/hub"}}}
    write_json(world.repo.path / OWNER, mine)
    write_json(world.repo.path / "training/config/production.local.json", mine)
    assert code_of(world) == "wrong-approver"


@pytest.mark.parametrize("how,code", [("push", "no-merged-pr"), ("stranger", "wrong-approver")])
def test_someone_else_cannot_become_the_approver(world, how, code):
    repo = world.repo
    repo.git("switch", "-q", "-c", "coup")
    write(repo, OWNER, {"approver": "stranger", "sources": {"hub": {"path": ".", "github": "o/hub"}}})
    propose(world, "coup", 20, by="stranger")
    if how == "push":
        world.others.pop()
    assert code_of(world) == code


def test_a_file_the_owner_puts_back_whole_is_approved_again(world):
    """The way out after a bad change: take the file off main, then merge all of it."""
    push_script(world, world.video | {"title": "Nobody read this"})
    world.repo.git("rm", "-q", SCRIPT)
    world.repo.git("commit", "-q", "-m", "gone")
    merge_script(world, world.video, 21)
    assert verify(world).pr_number == 21


def test_two_honest_pull_requests_at_once_are_both_approved(world):
    """The second was opened before the first was merged, so its own copy lacks the first one's line."""
    before = world.repo.git("rev-parse", "main")
    merge_script(world, world.video | {"title": "A new title"}, 20)
    merge_script(world, world.video | {"required_subjects": [{"number": 1, "text": "Another"}]}, 21, start=before)
    assert verify(world).pr_number == 21


def test_a_clone_without_its_history_cannot_tell(world, tmp_path):
    push_script(world, world.video | {"title": "Nobody read this"})
    world.repo.commit("README.md", "newer")
    world.repo.git("push", "-q", "origin", "main")
    world.pull["merge_commit_sha"] = world.merge = world.repo.git("rev-parse", "HEAD")
    world.pull["head"] = {"sha": world.merge}
    world.repo.git("clone", "-q", "--depth", "1", (tmp_path / "origin").as_uri(), str(tmp_path / "short"))
    world.repo.path = tmp_path / "short"
    with pytest.raises(ApprovalError, match="unshallow"):
        verify(world)

