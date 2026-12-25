"""The contact sheet and the report people read. The pictures come out of a real video."""
import shutil
import struct

import pytest
from test_assemble import caption_font  # noqa: F401  (a fixture)
from test_qa import make

from training_video.qa import QaCheck, QaReport
from training_video.review import Moment, contact_sheet, review_report
from training_video.store import Store

pytestmark = pytest.mark.skipif(not shutil.which("ffmpeg"), reason="reads pictures out of a video with FFmpeg")


@pytest.fixture
def sheet(cfg, tmp_path, caption_font):  # noqa: F811
    video = make(tmp_path / "v.mp4", picture="testsrc=s=1920x1080:r=30")
    (tmp_path / "fonts").mkdir()
    shutil.copy(caption_font / "caption.ttf", tmp_path / "fonts/caption.ttf")
    moments = [Moment("intro", 1, 0.0, 3.0), Moment("intro", 2, 3.0, 5.0), Moment("flow", 1, 5.0, 8.0)]
    with Store(cfg, "Tiny", "tiny-overview") as store:
        yield moments, contact_sheet(video, moments, tmp_path / "fonts", store)


def test_contact_sheet_has_one_cell_for_each_picture(sheet):
    moments, made = sheet
    assert len(made.stills) == 3 and len({p.read_bytes() for p in made.stills}) == 3
    wide, high = struct.unpack(">II", made.sheet.read_bytes()[16:24])
    assert wide > 3 * 480 and 270 < high < 2 * 270  # three in one row


def test_report_shows_every_scene(sheet, video, cfg):
    moments, made = sheet
    video["scenes"][0]["segments"][0]["text"] = "Use <repo> here."
    claim = {"id": "c1", "claim": "The hub holds one process", "repo": "agent-hub", "path": "README.md",
             "anchor": {"type": "heading", "value": "Agent Hub"}, "commit": "a" * 40, "excerpt": "one process", "fingerprint": "f" * 64}
    page = review_report(video, {"claims": [claim]}, moments, made.stills, QaReport([QaCheck("audio", "clipping", False, "too loud")]), "DRAFT", cfg)
    assert page.count("<img") == 3 and page.count("data:image/jpeg;base64,") == 3
    assert "Use &lt;repo&gt; here." in page and "NEON//OPS reads GitHub and never writes." in page
    assert f"https://github.com/jmysterio/agent-hub/blob/{'a' * 40}/README.md" in page
    assert "DRAFT" in page and "too loud" in page and "0:05" in page and "don't prove the lesson is right" in page.replace("&#x27;", "'")
    assert "http" not in page.replace("https://github.com/", "")
