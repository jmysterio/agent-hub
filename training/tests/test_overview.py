"""The real overview script. Its evidence is checked only where both repos are cloned."""
import pytest
from conftest import TRAINING

from training_video.assets import check_assets
from training_video.cli import HUB
from training_video.config import load_config
from training_video.contract import check_script, estimate_seconds, load_script, to_markdown
from training_video.evidence import check_evidence, load_evidence
from training_video.refine import compare

FOLDER = TRAINING / "videos/agent-hub-overview"


@pytest.fixture(scope="module")
def script():
    return load_script(FOLDER / "script.json")


@pytest.fixture(scope="module")
def evidence():
    return load_evidence(FOLDER / "evidence.json")


def test_overview_meets_the_contract(script):
    assert [f for f in check_script(script, load_config(HUB)) if f.level == "error"] == []


def test_overview_covers_the_ten_subjects_in_5_to_7_minutes(script):
    assert [s["number"] for s in script["required_subjects"]] == list(range(1, 11))
    assert 290 <= estimate_seconds(script, "narrated", load_config(HUB)) <= 410


def test_overview_keeps_the_technical_facts(script):
    assert compare(load_script(FOLDER / "script.technical.json"), script) == []


def test_overview_markdown_is_current(script, evidence):
    assert (FOLDER / "script.md").read_text(encoding="utf-8") == to_markdown(script, evidence, load_config(HUB))


def test_overview_evidence_and_pictures_are_in_the_repos(script, evidence):
    cfg = load_config(HUB)
    missing = [name for name, path in cfg.sources.items() if not (path / ".git").exists()]
    if missing:
        pytest.skip(f"no clone of {', '.join(missing)} here, so the overview's evidence and pictures aren't checked")
    assert check_assets(script, cfg) == []
    assert [f for f in check_evidence(script, evidence, cfg) if f.level == "error"] == []
