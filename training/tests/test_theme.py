import re

import pytest
from conftest import TRAINING, write_json

from training_video.config import UserError, read_json
from training_video.theme import load_theme, marp_css, mermaid_config, token_drift


@pytest.fixture
def theme(repo):
    return load_theme(repo)


@pytest.fixture
def tokens_css():
    return (TRAINING / "tests/data/tokens.css").read_text(encoding="utf-8")


def colors_in(text):
    return {re.sub(r"\s", "", c).lower() for c in re.findall(r"#[0-9a-fA-F]{3,8}\b|rgba?\([^)]*\)", text)}


def test_theme_matches_the_app(theme, tokens_css):
    assert token_drift(theme, tokens_css) == []


@pytest.mark.parametrize("old,new,name", [
    ("#00DFA5", "#00DFA6", "teal"),
    ("--line-strong: rgba(0, 207, 232, 0.5)", "--line-strong: rgba(0, 207, 232, 0.6)", "line_strong"),
    ('--mono: "IBM Plex Mono"', '--mono: "Courier"', "mono"),
    ("background-size: 32px 32px", "background-size: 40px 40px", "grid"),
    ("  --violet: #A78BFA;", "", "violet"),
])
def test_changed_app_look_is_reported(theme, tokens_css, old, new, name):
    assert old in tokens_css
    found = token_drift(theme, tokens_css.replace(old, new))
    assert [f.where for f in found] == [f"theme/{name}"]
    assert name in found[0].message


def test_css_has_no_color_that_is_not_in_the_theme(repo, theme, tmp_path):
    allowed = colors_in((repo / "training/config/theme.json").read_text(encoding="utf-8"))
    used = colors_in(marp_css(theme, tmp_path))
    assert used and used <= allowed


def test_mermaid_uses_only_theme_colors(repo, theme):
    allowed = colors_in((repo / "training/config/theme.json").read_text(encoding="utf-8"))
    used = colors_in(str(mermaid_config(theme)))
    assert used and used <= allowed


def test_no_font_below_minimum(theme, cfg):
    assert min(theme["type"]["sizes"].values()) >= cfg.limits["min_font_px"]
    assert int(mermaid_config(theme)["themeVariables"]["fontSize"].removesuffix("px")) >= cfg.limits["min_font_px"]


def test_css_names_the_marp_theme_and_the_font_files(theme, tmp_path):
    folder = tmp_path / "my fonts"
    css = marp_css(theme, folder)
    assert css.startswith("/* @theme training-video */")
    assert folder.as_uri() + "/" in css
    assert "width: 1920px" in css and "height: 1080px" in css


def test_no_style_catches_a_diagrams_own_names(theme, tmp_path):
    css = marp_css(theme, tmp_path)
    assert not re.search(r"^\.(label|node|edge|cluster|root|flowchart|marker)\b", css, re.M)


def test_theme_change_reaches_the_css(theme, tmp_path):
    theme["colors"]["teal"] = "#123456"
    assert "#123456" in marp_css(theme, tmp_path)


def test_bad_theme_names_the_place(repo):
    path = repo / "training/config/theme.json"
    data = read_json(path)
    data["colors"]["teal"] = "greenish"
    write_json(path, data)
    with pytest.raises(UserError, match="colors/teal"):
        load_theme(repo)
