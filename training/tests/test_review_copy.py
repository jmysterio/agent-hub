"""What the owner reads before a merge, put through a real Markdown reader. It comes with Marp's packages, so this needs Node."""
import json
import re
import shutil
import subprocess
from pathlib import Path

import pytest

from training_video.contract import to_markdown

TRAINING = Path(__file__).resolve().parents[1]
pytestmark = pytest.mark.skipif(not (shutil.which("node") and (TRAINING / "node_modules/markdown-it").is_dir()),
                                reason="needs Node and npm ci in training/")

READ = """
import MarkdownIt from "markdown-it";
let page = "";
for await (const part of process.stdin) page += part;
const all = new MarkdownIt({ html: true, linkify: true }).parse(page, {}).flatMap((token) => [token, ...(token.children ?? [])]);
const words = (token) => token.children.map((c) => (/break$/.test(c.type) ? " " : /^(text|code_inline|html_inline)$/.test(c.type) ? c.content : "")).join("");
console.log(JSON.stringify({ kinds: all.map((token) => token.type), lines: all.filter((token) => token.type === "inline").map(words) }));
"""

TRICKS = ["~~~mermaid", "~~~", "```", "`a", "a`", "`a`", "``", "---", "===", "- x", "+ x", "* x", "1. x", "2) x", "# x", "x #", "> x", "    x",
          "<details>", "</details>", "<!--", "&lt;b&gt;", "a &amp; b", "![x](y)", "[x]: http://e", "*a* _b_ ~~c~~", "| a |", "x\\", "\\`x", "$$x$$",
          "x\n\n~~~\ny", "x\r~~~", "`<details>`", "``<details>",
          "https://e.com<details>x", "www.e.com<s>x</s>", "HTTP://e.com/<!--", "WWW.e.com<details>", "ftp://e.com<s>", "https://e.com/`<s>", "a@e.com<s>x"]

COUNTED = re.compile(r"Length: |Fingerprint: |\w+, about \d+ s$")  # these follow from the words


def read(page):
    done = subprocess.run(["node", "--input-type=module", "-e", READ], input=page, capture_output=True, text=True, encoding="utf-8", cwd=TRAINING, check=True)
    return json.loads(done.stdout)


def everywhere(video, text):
    """The same words in every place a script or its evidence can put them."""
    video.update(title=text, description=text, audience=text, learning_objectives=[text])
    scene = video["scenes"][0]
    scene.update(title=text, pronunciation={text: text})
    scene["segments"][0]["text"] = text
    scene["states"][0].update(heading=text, body=[text])
    video["assets"] = [{"id": "dash", "path": text, "source": text, "licence": text, "sha256": "0" * 64}]
    return {"claims": [{"id": "c1", "claim": text, "repo": text, "path": text, "anchor": {"type": "heading", "value": text},
                        "commit": "a" * 40, "excerpt": "x", "fingerprint": "f" * 64}]}


@pytest.mark.parametrize("trick", TRICKS)
def test_every_word_shows_as_it_was_written(video, cfg, trick):
    plain = read(to_markdown(video, everywhere(video, "ORDINARY"), cfg))
    page = read(to_markdown(video, everywhere(video, trick), cfg))
    plain["lines"], page["lines"] = ([line for line in each["lines"] if not COUNTED.match(line)] for each in (plain, page))
    assert page["kinds"].count("fence") == len(video["diagrams"]) and not {"html_block", "html_inline"} & set(page["kinds"])
    # GitHub makes a bare address a link that swallows the marks after it, which this reader doesn't. So there may be none, outside code and our own links.
    bare = re.sub(r"\]\(https://github\.com/[^)]*\)|(?m:^- dash: .*?, from )", "", to_markdown(video, everywhere(video, trick), cfg))
    assert not re.search(r"(?<!\\)://|www\.", bare, re.IGNORECASE)
    shown = " ".join(trick.split())
    assert page["lines"] == [line.replace("ORDINARY", shown) for line in plain["lines"]]


def test_marks_nobody_can_see_are_named(video, cfg):
    page = to_markdown(video, everywhere(video, "say \u202eon\u200b"), cfg)
    assert "\u202e" not in page and "\u200b" not in page
    assert "say (U+202E)on(U+200B)" in page


def test_marks_nobody_can_see_are_named_in_code_and_diagrams_too(video, cfg):
    video["scenes"][0]["states"][0]["code"] = {"language": "python", "text": "if x:\n\tsay = 'a\u202eb'"}
    video["diagrams"]["flow"] += "\n  x[a\u202eb]"
    page = to_markdown(video, {"claims": []}, cfg)
    assert "\u202e" not in page and page.count("a(U+202E)b") == 2 and "\tsay" in page


def test_a_highlight_shows_its_underscores(video, cfg):
    video["scenes"][1]["states"][0].update(diagram="flow", highlight=["__hub__"])
    assert any("lit up: __hub__" in line for line in read(to_markdown(video, {"claims": []}, cfg))["lines"])
