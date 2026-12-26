"""The app's look, for slides and diagrams. theme.json holds every value; nothing here invents a color."""
from __future__ import annotations

import re
from pathlib import Path

from .config import check_schema, read_json
from .contract import Finding, error

FONT_WEIGHTS = {"mono": (400, 500, 600), "sans": (400, 500, 600)}


def load_theme(repo: Path) -> dict:
    path = Path(repo) / "training/config/theme.json"
    theme = read_json(path)
    check_schema(theme, "theme", str(path))
    return theme


def font_file(family: str, weight: int) -> str:
    """The file name the fontsource packages use."""
    return f"{family.lower().replace(' ', '-')}-latin-{weight}-normal.woff2"


def _font_faces(theme: dict, fonts_dir: Path) -> str:
    folder = Path(fonts_dir).absolute().as_uri()
    return "\n".join(
        f'@font-face {{ font-family: "{theme["type"][kind]}"; font-weight: {weight}; '
        f'src: url("{folder}/{font_file(theme["type"][kind], weight)}") format("woff2"); }}'
        for kind, weights in FONT_WEIGHTS.items() for weight in weights)


def marp_css(theme: dict, fonts_dir: Path) -> str:
    color, size, canvas, space = theme["colors"], theme["type"]["sizes"], theme["canvas"], theme["spacing"]
    grid, tick, border = theme["background"], theme["panel"]["tick_px"], theme["panel"]["border_px"]
    edge = theme["diagram"]["edge_px"]
    mono, sans = f'"{theme["type"]["mono"]}", monospace', f'"{theme["type"]["sans"]}", sans-serif'
    return f"""/* @theme {theme["name"]} */
{_font_faces(theme, fonts_dir)}

section {{
  width: {canvas["width"]}px; height: {canvas["height"]}px; box-sizing: border-box; position: relative;
  display: flex; flex-direction: column; justify-content: flex-start; gap: {space["gap_px"]}px;
  padding: {space["margin_px"] // 2}px {space["margin_px"]}px {theme["captions"]["band_px"]}px;
  background-color: {color["bg"]}; color: {color["text"]}; font: 400 {size["body"]}px/1.4 {sans};
  background-image: linear-gradient({grid["grid_color"]} 1px, transparent 1px),
                    linear-gradient(90deg, {grid["grid_color"]} 1px, transparent 1px);
  background-size: {grid["grid_px"]}px {grid["grid_px"]}px;
}}
section::after {{ content: ""; position: absolute; left: 0; right: 0; bottom: 0; height: {theme["captions"]["band_px"]}px; background: {color["bg"]}; border-top: {border}px solid {color["line"]}; box-sizing: border-box; }}
h1 {{ margin: 0; font: 600 {size["title"]}px/1.15 {mono}; letter-spacing: .03em; }}
h1 b {{ color: {color["teal"]}; font-weight: 600; }}
h2 {{ margin: 0; font: 600 {size["heading"]}px/1.2 {mono}; }}
.card {{ flex: 1; display: flex; flex-direction: column; justify-content: center; gap: 40px; }}
.card p {{ margin: 0; font-size: {size["lead"]}px; color: {color["muted"]}; }}
/* Mermaid calls its own text "label" too, so this one is named by its place. */
.top .label {{ font: 400 {size["label"]}px/1.4 {mono}; color: {color["muted"]}; }}

.panel {{ position: relative; min-height: 0; padding: {space["panel_padding_px"]}px; background: {color["surface"]}; border: {border}px solid {color["line"]}; }}
.panel::before, .panel::after {{ content: ""; position: absolute; width: {tick}px; height: {tick}px; border: 0 solid {color["teal"]}; }}
.panel::before {{ top: -1px; left: -1px; border-width: 2px 0 0 2px; }}
.panel::after {{ bottom: -1px; right: -1px; border-width: 0 2px 2px 0; }}
.plate {{ padding-bottom: 16px; border-bottom: {border}px solid {color["line"]}; font: 500 {size["label"]}px/1.2 {mono}; letter-spacing: .12em; text-transform: uppercase; }}

.lamp {{ display: inline-block; width: 24px; height: 24px; border-radius: 50%; }}
.lamp.ok {{ background: {color["teal"]}; }}
.lamp.wait {{ border: 4px solid {color["amber"]}; }}
.lamp.fail {{ background: {color["amber"]}; box-shadow: 0 0 20px {color["amber"]}; }}
.lamp.agent {{ background: {color["violet"]}; border-radius: 0; transform: rotate(45deg); width: 20px; height: 20px; }}
.lamp.unknown {{ border: 3px solid {color["muted"]}; border-radius: 0; }}

.chip {{ display: inline-block; padding: 8px 14px; border: {border}px solid {color["line_strong"]}; font: 400 {size["label"]}px/1 {mono}; color: {color["cyan"]}; background: {color["bg"]}; }}
.chip.amber {{ color: {color["amber"]}; border-color: {color["amber"]}; }}
.top {{ display: flex; justify-content: space-between; align-items: center; min-height: 46px; }}
.chips {{ display: flex; gap: 16px; }}

/* The camera moves inside this box. It reaches the sides of the slide, and its top and bottom fade out. */
.diagram, .picture {{ flex: 1; min-height: 0; margin: 0 -{space["margin_px"]}px; padding: {edge}px {space["margin_px"]}px; overflow: hidden;
  mask-image: linear-gradient(transparent, {color["bg"]} {edge}px, {color["bg"]} calc(100% - {edge}px), transparent); }}
.diagram svg {{ display: block; width: 100%; height: 100%; max-width: none !important; transform-origin: 0 0; text-rendering: geometricPrecision; }}
.diagram p {{ margin: 0; }}
.shot {{ display: block; margin: 0 auto; max-width: 100%; width: 100%; height: 100%; transform-origin: 0 0; }}

.body {{ margin: 0; padding: 0; list-style: none; display: flex; flex-direction: column; gap: 22px; }}
.body li {{ display: flex; gap: {space["gap_px"]}px; padding-left: 28px; border-left: 4px solid {color["teal"]}; }}
.body code {{ min-width: 520px; font: 500 {size["body"]}px/1.4 {mono}; color: {color["cyan"]}; background: none; padding: 0; }}
.diagram + .body, .picture + .body {{ gap: 12px; }}
.lead {{ flex: 1; justify-content: center; gap: 40px; font-size: {size["lead"]}px; }}
.lead li {{ padding-left: 40px; border-left-width: 6px; }}
.lead code {{ min-width: 720px; font-size: {size["lead"]}px; }}

.code {{ counter-reset: line; }}
.code div::before {{ counter-increment: line; content: counter(line); display: inline-block; width: 2ch; margin-right: 2ch; text-align: right; color: {color["muted"]}; }}
.code div {{ font: 400 {size["body"]}px/1.45 {mono}; white-space: pre; }}
.code .on {{ color: {color["text"]}; }}
.code .off {{ color: {color["muted"]}; }}
"""


def mermaid_config(theme: dict) -> dict:
    color, diagram = theme["colors"], theme["diagram"]
    return {
        "theme": "base",
        "look": "classic",
        "securityLevel": "strict",
        "themeVariables": {
            "darkMode": True,
            "background": color["bg"],
            "fontFamily": theme["type"]["mono"],
            "fontSize": f"{diagram['font_px']}px",
            "primaryColor": color["bg"],
            "primaryTextColor": color["text"],
            "primaryBorderColor": color["cyan"],
            "secondaryColor": color["bg"],
            "tertiaryColor": color["bg"],
            "lineColor": color["cyan"],
            "textColor": color["text"],
            "edgeLabelBackground": color["bg"],
            "clusterBkg": color["bg"],
            "clusterBorder": color["muted"],
            "useGradient": False,
            "nodeShadow": False,
            "dropShadow": "none",
        },
        "themeCSS": ".nodeLabel p { line-height: 1.2; }",
        "flowchart": {"curve": "linear", "nodeSpacing": diagram["node_spacing"], "rankSpacing": diagram["rank_spacing"],
                      "wrappingWidth": 1200, "padding": 10},
    }


def _plain(value: str) -> str:
    """One spelling for a CSS value: 0.045 and .045, with or without spaces."""
    return re.sub(r"(?<!\d)0\.", ".", re.sub(r"\s", "", value)).lower()


def token_drift(theme: dict, tokens_css: str) -> list[Finding]:
    """Where the theme and the app's own tokens.css no longer agree."""
    tokens = {name.replace("-", "_"): value for name, value in re.findall(r"--([\w-]+):\s*([^;]+);", tokens_css)}
    wanted = dict(theme["colors"]) | {kind: f'"{theme["type"][kind]}"' for kind in ("mono", "sans")}
    found = []
    for name, ours in wanted.items():
        theirs = tokens.get(name)
        same = theirs is not None and (_plain(theirs.split(",")[0]) if name in ("mono", "sans") else _plain(theirs)) == _plain(ours)
        if not same:
            found.append(error(f"theme/{name}", f"{name} is {ours} here and {theirs or 'gone'} in the app."))
    size, grid = theme["background"]["grid_px"], _plain(theme["background"]["grid_color"])
    if f"background-size: {size}px {size}px" not in tokens_css or grid not in _plain(tokens_css):
        found.append(error("theme/grid", "The background grid is no longer the app's."))
    return found
