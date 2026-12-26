import subprocess
import sys
import time
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

import pytest
from conftest import TRAINING

from training_video.config import UserError
from training_video.store import StorageError, Store, file_hash


@pytest.fixture
def store(cfg):
    with Store(cfg, "Tiny", "tiny-overview") as opened:
        yield opened


def write(folder, text="hello"):
    (folder / "out.txt").write_text(text, encoding="utf-8")
    return {"length": len(text)}


def run(store, inputs, tools=None, build=write):
    return store.stage("voice", inputs, tools or {"tool": "1"}, build)


def test_same_inputs_build_once(store):
    first = run(store, {"t": 1})
    again = run(store, {"t": 1}, build=None)
    assert (first.cached, again.cached) == (False, True)
    assert again.info == {"length": 5} and again.outputs == first.outputs
    assert again.outputs["out.txt"].read_text(encoding="utf-8") == "hello"


@pytest.mark.parametrize("inputs,tools", [({"t": 2}, {"tool": "1"}), ({"t": 1}, {"tool": "2"})])
def test_changed_input_or_tool_version_builds_again(store, inputs, tools):
    run(store, {"t": 1})
    assert run(store, inputs, tools).cached is False
    assert run(store, {"t": 1}).cached is True


@pytest.mark.parametrize("damage", [lambda p: p.write_text("edited"), lambda p: p.unlink(),
                                    lambda p: (p.parent / "manifest.json").write_text("{half")])
def test_damaged_output_builds_again(store, damage):
    damage(run(store, {"t": 1}).outputs["out.txt"])
    repaired = run(store, {"t": 1})
    assert repaired.cached is False
    assert repaired.outputs["out.txt"].read_text(encoding="utf-8") == "hello"


def interrupt_halfway(folder):
    write(folder, "half")
    raise KeyboardInterrupt


def test_interrupted_build_leaves_nothing_behind(store, cfg):
    with pytest.raises(KeyboardInterrupt):
        run(store, {}, build=interrupt_halfway)
    assert list(cfg.temp.iterdir()) == []
    assert run(store, {}).cached is False
    assert run(store, {}).cached is True


def test_a_step_that_makes_nothing_is_a_mistake(store):
    with pytest.raises(UserError, match="voice"):
        run(store, {}, build=lambda folder: {})


def test_manifest_says_what_went_in(store):
    result = run(store, {"t": 1})
    manifest = store.manifest(result)
    assert manifest["inputs"] == {"t": 1} and manifest["tools"] == {"tool": "1"} and manifest["stage"] == "voice"
    assert manifest["outputs"] == {"out.txt": file_hash(result.outputs["out.txt"])}
    assert manifest["started"] <= manifest["finished"]


def test_second_run_is_told_who_holds_the_lock(cfg, store):
    with pytest.raises(UserError, match="already running"):
        Store(cfg, "Tiny", "tiny-overview").__enter__()
    with Store(cfg, "Tiny", "another-video"):
        pass


def test_lock_of_a_dead_process_is_taken_over(cfg, tmp_path):
    script = ("import os, sys; from pathlib import Path; from training_video.config import load_config; "
              "from training_video.store import Store; "
              "Store(load_config(Path(sys.argv[1])), 'Tiny', 'tiny-overview').__enter__(); os._exit(1)")
    subprocess.run([sys.executable, "-c", script, str(cfg.repo)], cwd=TRAINING, check=False)
    assert list((cfg.workspace / "projects/Tiny").glob("*.lock"))
    with Store(cfg, "Tiny", "tiny-overview"):
        pass


def test_a_folder_that_is_busy_for_a_moment_is_waited_for(store, monkeypatch):
    real, tries = Path.rename, []

    def busy(self, target):
        tries.append(1)
        if len(tries) < 3:
            raise PermissionError("in use")
        return real(self, target)
    monkeypatch.setattr(Path, "rename", busy)
    monkeypatch.setattr("time.sleep", lambda _: None)
    assert run(store, {}).outputs["out.txt"].is_file() and len(tries) == 3


def test_a_folder_that_stays_busy_is_a_storage_problem(store, monkeypatch):
    monkeypatch.setattr(Path, "rename", lambda self, target: (_ for _ in ()).throw(PermissionError("in use")))
    monkeypatch.setattr("time.sleep", lambda _: None)
    with pytest.raises(StorageError, match="in use"):
        run(store, {})


def test_two_scenes_that_need_the_same_step_make_it_once(store):
    made = []

    def slow(folder):
        made.append(folder)
        time.sleep(0.2)
        return write(folder)
    with ThreadPoolExecutor(3) as pool:
        results = list(pool.map(lambda _: run(store, {"t": 1}, build=slow), range(3)))
    assert len(made) == 1 and sorted(r.cached for r in results) == [False, True, True]
    assert sorted(step["cached"] for step in store.used) == [False, True, True]
