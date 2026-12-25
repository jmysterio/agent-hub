"""Every picture in a video: one HTML slide for each state of a scene, drawn by Marp in the browser."""
from __future__ import annotations

import hashlib
import html
import json
import re
import shutil
from dataclasses import dataclass
from pathlib import Path

from .assets import picture_size, read_asset
from .config import Config, UserError
from .contract import Finding, error
from .doctor import find_browser
from .run import run_tool
from .store import Store, file_hash
from .theme import FONT_WEIGHTS, font_file, marp_css, mermaid_config

SHOWN = 3
ROW_GAP = 84  # between two rows of a diagram, with an arrow in it
ARROW = 4  # an arrow stops this far from its box, as Mermaid's do
SHARPEST = 2  # a screenshot drawn larger than twice its size looks blurry
FFMPEG_FONTS = (("sans", 600, "caption"), ("mono", 400, "mono"))  # the captions, and a second font to check characters against


@dataclass(frozen=True)
class Shot:
    still: Path  # the whole slide, before the camera moves
    frames: list[Path]  # the camera moving closer, one picture per frame. Only the still if it doesn't move.


DRAWN_AS = "tvdiagram"  # the drawing's id. It's renamed for each slide, so it must be a word no label would hold


def _tools(cfg: Config) -> dict:
    """What draws the slides: the packages really installed, our own scripts, and the browser."""
    training = cfg.repo / "training"
    installed, browser = training / "node_modules/.package-lock.json", find_browser()
    if not installed.is_file() or browser is None:
        raise UserError("The slide tools aren't ready. Run: training-video doctor")
    seen = browser.stat()
    return {"node packages": file_hash(installed), "browser": [str(browser), seen.st_size, int(seen.st_mtime)],
            "scripts": {path.name: file_hash(path) for path in sorted((training / "render").glob("*.mjs"))}}


def _node(cfg: Config, script: str, job: dict, folder: Path) -> str:
    browser = find_browser()
    if browser is None:
        raise UserError("There's no Chrome or Edge to draw the slides with. Run: training-video doctor")
    path = folder / "job.json"
    path.write_text(json.dumps(job | {"browser": str(browser)}), encoding="utf-8")
    try:
        return run_tool("node", str(cfg.repo / "training/render" / script), str(path)).stdout
    finally:
        path.unlink()


def prepare_fonts(cfg: Config, store: Store, theme: dict) -> Path:
    """A folder with the theme's fonts for the browser, and in ttf/ the caption font for FFmpeg."""
    def source(kind: str, weight: int, ending: str) -> Path:
        family = theme["type"][kind]
        name = Path(font_file(family, weight)).with_suffix(ending).name
        path = cfg.repo / "training/node_modules/@fontsource" / family.lower().replace(" ", "-") / "files" / name
        if not path.is_file():
            raise UserError(f"The font {family} {weight} isn't installed. In the training folder, run: npm ci")
        return path

    def build(folder: Path) -> dict:
        from fontTools.ttLib import TTFont
        rules = []
        for kind, weights in FONT_WEIGHTS.items():
            for weight in weights:
                shutil.copy(source(kind, weight, ".woff2"), folder)
                rules.append(f'@font-face {{ font-family: "{theme["type"][kind]}"; font-weight: {weight}; '
                             f'src: url("./{font_file(theme["type"][kind], weight)}") format("woff2"); }}')
        (folder / "fonts.css").write_text("\n".join(rules), encoding="utf-8")
        (folder / "ttf").mkdir()
        for kind, weight, name in FFMPEG_FONTS:
            font = TTFont(source(kind, weight, ".woff"))
            font.flavor = None
            font.save(folder / f"ttf/{name}.ttf")
        return {}

    families = {kind: theme["type"][kind] for kind in FONT_WEIGHTS}
    return store.stage("fonts", families | {"weights": FONT_WEIGHTS, "ttf": FFMPEG_FONTS}, _tools(cfg), build).folder


def _two_rows(svg: str) -> str | None:
    """A chain that runs across the slide, with its second half on a row below. None if the diagram isn't a plain chain."""
    nodes = [(id, *map(float, numbers)) for id, *numbers in re.findall(
        r'<g class="node[^"]*" id="([^"]+)"[^>]*transform="translate\(([-\d.]+), ([-\d.]+)\)"><rect[^>]* x="-[\d.]+" y="-[\d.]+" width="([\d.]+)" height="([\d.]+)"', svg)]
    arrows = re.findall(r'<path d="M([-\d.]+),([-\d.]+)L([-\d.]+),([-\d.]+)" id="[^"]+-L_', svg)
    forward = all(float(begins) < float(ends) for begins, _, ends, _ in arrows)
    lines, frame = len(re.findall(r'data-edge="true"', svg)), re.search(r'viewBox="(\S+) (\S+) \S+ (\S+)"', svg)
    level = len({y for _, _, y, _, _ in nodes} | {float(y) for arrow in arrows for y in arrow[1::2]}) == 1
    if len(nodes) < 4 or not level or not forward or not len(arrows) == lines == len(nodes) - 1 or "<text" in svg or re.search(r'class="cluster[ "]', svg) or re.search(r'class="edgeLabel[ "]', svg):
        return None
    nodes.sort(key=lambda node: node[1])
    left, right = (lambda n: nodes[n][1] - nodes[n][3] / 2), (lambda n: nodes[n][1] + nodes[n][3] / 2)
    cut = min(range(1, len(nodes)), key=lambda n: max(right(n - 1) - left(0), right(len(nodes) - 1) - left(n)))
    (_, end, y, _, high), start = nodes[cut - 1], nodes[cut][1]
    back, down = left(cut) - left(0), high + ROW_GAP
    for id, x, *_ in nodes[cut:]:
        svg = re.sub(rf'(id="{re.escape(id)}"[^>]*translate\()[-\d.]+, [-\d.]+', rf"\g<1>{x - back:g}, {y + down:g}", svg)

    def redraw(match: re.Match) -> str:
        begins, ends = float(match[1]), float(match[2])
        if begins > start:
            points = [(begins - back, y + down), (ends - back, y + down)]
        elif begins > end:  # the arrow between the rows: down, back to the start, and down again
            middle = y + high / 2 + ROW_GAP / 2
            points = [(end, y + high / 2), (end, middle), (start - back, middle), (start - back, y + down - high / 2 - ARROW)]
        else:
            return match[0]
        return f'<path d="M{"L".join(f"{px:g},{py:g}" for px, py in points)}" id="'
    svg = re.sub(r'<path d="M([-\d.]+),[-\d.]+L([-\d.]+),[-\d.]+" id="(?=[^"]+-L_)', redraw, svg)
    x, top, tall = map(float, frame.groups())
    wide = max(right(cut - 1), right(len(nodes) - 1) - back) + left(0) - 2 * x
    return svg.replace(frame[0], f'viewBox="{x:g} {top:g} {wide:g} {tall + down:g}"')


def _draw_diagram(source: str, theme: dict, fonts: Path, cfg: Config, store: Store) -> str:
    """The diagram running across, down, or across in two rows: whichever makes its words biggest."""
    ways = {f"{way}.svg": re.sub(r"^(\s*(?:flowchart|graph)\s+)(?:LR|TB|TD)\b", rf"\g<1>{way}", source) for way in ("LR", "TB")}

    def build(folder: Path) -> dict:
        _node(cfg, "diagram.mjs", {"fonts": str(fonts / "fonts.css"), "config": mermaid_config(theme), "id": DRAWN_AS,
                                   "diagrams": {str(folder / name): text for name, text in ways.items()}}, folder)
        return {}
    drawn = store.stage("diagram", {"sources": ways, "config": mermaid_config(theme)}, _tools(cfg), build)
    size, edge = theme["type"]["sizes"], theme["diagram"]["edge_px"]
    room = (theme["canvas"]["width"] - 2 * theme["spacing"]["margin_px"],
            theme["canvas"]["height"] - theme["captions"]["band_px"] - 2 * (size["label"] + size["heading"] + edge))

    def scale(svg: str) -> float:
        wide, high = map(float, re.search(r'viewBox="\S+ \S+ (\S+) (\S+)"', svg).groups())
        return min(room[0] / wide, room[1] / high)
    across, down = (drawn.outputs[name].read_text(encoding="utf-8") for name in ways)
    return max(filter(None, (across, down, _two_rows(across))), key=scale)


def light_up(svg: str, nodes: list[str], number: int, dim: float) -> str:
    """Fade every node that isn't named, and every arrow that doesn't join two named ones."""
    name = f"{DRAWN_AS}{number}"  # several slides hold the same diagram, and ids must differ within a page
    svg = svg.replace(DRAWN_AS, name)
    if not nodes:
        return svg
    known = set(re.findall(rf'id="{name}-flowchart-(\w+)-\d+"', svg))
    if unknown := [node for node in nodes if node not in known]:
        raise UserError(f"The diagram has no {', '.join(unknown)} to light up. It has: {', '.join(sorted(known))}.")
    edges = re.findall(r'data-id="(L_(\w+)_\d+)"', svg)
    lit = {f"{a}_{b}" for a in nodes for b in nodes}
    faded = [f'#{name} [id^="{name}-flowchart-{node}-"]' for node in sorted(known - set(nodes))]
    faded += [f'#{name} [data-id="{id}"]' for id, ends in dict(edges).items() if ends not in lit]
    rule = f"<style>{', '.join(faded)} {{ opacity: {dim}; }}</style>" if faded else ""
    return svg.replace("</svg>", f"{rule}</svg>") if rule else svg


def _text(value: str) -> str:
    """Script text as HTML that shows exactly the same characters. Entities also hide it from Markdown."""
    return re.sub(r"[^\w .,;]", lambda match: f"&#{ord(match[0])};", value)


def _row(line: str) -> str:
    """A line of body text. Two spaces make two columns, like a name and what it's for."""
    name, gap, rest = line.partition("  ")
    return f"<li><code>{_text(name)}</code> <span>{_text(rest)}</span></li>" if gap else f"<li><span>{_text(line)}</span></li>"


def _code(code: dict) -> str:
    lit = code.get("lines")
    rows = [f'<div class="{"on" if lit is None or number in lit else "off"}">{_text(line) or "&nbsp;"}</div>'
            for number, line in enumerate(code["text"].splitlines(), 1)]
    return f'<div class="panel code">{"".join(rows)}</div>'


def _picture(name: str, file: str, data: bytes, crop: dict | None) -> str:
    width, height = picture_size(data, name)
    crop = crop or {"x": 0, "y": 0, "w": width, "h": height}
    if crop["x"] + crop["w"] > width or crop["y"] + crop["h"] > height:
        raise UserError(f"The part of {name} to show is outside the picture, which is {width} by {height}.")
    return (f'<div class="picture"><svg class="shot" viewBox="{crop["x"]} {crop["y"]} {crop["w"]} {crop["h"]}" '
            f'style="max-width: {crop["w"] * SHARPEST}px">'
            # The inner svg cuts the picture off at the crop. Without it, the empty space beside the crop shows the rest.
            f'<svg x="{crop["x"]}" y="{crop["y"]}" width="{crop["w"]}" height="{crop["h"]}" viewBox="{crop["x"]} {crop["y"]} {crop["w"]} {crop["h"]}">'
            f'<image href="{file}" width="{width}" height="{height}"/></svg></svg></div>')


def _card(script: dict, draft: bool) -> str:
    """The first and last picture of a video. It holds the video's own title and nothing else."""
    name, _, rest = script["title"].partition(": ")
    draft_chip = '<div class="top"><span></span><span class="chips"><span class="chip amber">DRAFT</span></span></div>' if draft else ""
    line = f"<p>{_text(rest[:1].upper() + rest[1:])}</p>" if rest else ""
    return f'{draft_chip}<div class="card"><div><h1><b>//</b> {_text(name)}</h1></div>{line}</div>'


def _slide(scene: dict, state: dict, diagram: str | None, pictures: dict[str, bytes], draft: bool) -> str:
    chips = ['<span class="chip amber">Demo data</span>'] if state.get("demo_data") else []
    chips += ['<span class="chip amber">DRAFT</span>'] if draft else []
    parts = [f'<div class="top"><span class="label">{_text(scene["title"])}</span><span class="chips">{"".join(chips)}</span></div>',
             f"<h2>{_text(state['heading'])}</h2>"]
    if diagram:
        parts.append(f'<div class="diagram">{diagram}</div>')
    for field in ("screenshot", "asset"):
        if field in state:
            parts.append(_picture(state[field], f"asset-{state[field]}.png", pictures[state[field]], state.get("crop")))
    if "code" in state:
        parts.append(_code(state["code"]))
    if state["body"]:
        alone = not {"diagram", "screenshot", "asset", "code"} & state.keys()
        parts.append(f'<ul class="body{" lead" if alone else ""}">{"".join(map(_row, state["body"]))}</ul>')
    return re.sub(r"\s*\n\s*", " ", "".join(f"<div>{p}</div>" if p.startswith("<h2") else p for p in parts))


def _limits(theme: dict, cfg: Config) -> dict:
    return {"band": theme["captions"]["band_px"], "minFont": cfg.limits["min_font_px"], "families": [theme["type"]["mono"], theme["type"]["sans"]]}


def _check_characters(scene: str, slides: list[dict], fonts: Path) -> list[Finding]:
    """The browser quietly borrows another font for a character ours don't have."""
    from fontTools.ttLib import TTFont
    ours = set.intersection(*(set(TTFont(path).getBestCmap()) for path in sorted((fonts / "ttf").glob("*.ttf"))))
    found = []
    for number, slide in enumerate(slides, 1):
        if odd := sorted({c for c in slide["text"] if not c.isspace() and ord(c) not in ours}):
            found.append(error(f"{scene}/states/{number}", f"The app's fonts don't have {' '.join(odd)}"))
    return found


def problems(scene: str, slides: list[dict]) -> list[Finding]:
    """The first few things wrong on each slide. One bad diagram makes a message for each of its labels."""
    found = []
    for number, slide in enumerate(slides, 1):
        where, wrong = f"{scene}/states/{number}", slide["problems"]
        found += [error(where, problem) for problem in wrong[:SHOWN]]
        if len(wrong) > SHOWN:
            found.append(error(where, f"and {len(wrong) - SHOWN} more like these"))
    return found


def _photograph(where: str, slides: list[str], closer: list[dict | None], pictures: dict[str, tuple[str, bytes]],
                theme: dict, cfg: Config, store: Store) -> list[Shot]:
    """Draw slides, check them, and take their pictures. `pictures` has each file's hash and bytes."""
    fonts = prepare_fonts(cfg, store, theme)
    css, zoom = marp_css(theme, fonts), theme["zoom"]
    deck = f"---\nmarp: true\ntheme: {theme['name']}\n---\n\n" + "\n\n---\n\n".join(slides) + "\n"
    camera = {"scale": zoom["scale"], "most": zoom["max_scale"], "text": zoom["text_px"], "font": theme["diagram"]["font_px"], "sharpest": SHARPEST,
              "frames": round(zoom["seconds"] * cfg.video["fps"]), "closer": closer}

    def build(folder: Path) -> dict:
        (folder / "deck.md").write_text(deck, encoding="utf-8", newline="\n")
        (folder / "theme.css").write_text(css, encoding="utf-8", newline="\n")
        for name, (_, data) in pictures.items():
            (folder / f"asset-{name}.png").write_bytes(data)
        browser = find_browser()
        run_tool("node", str(cfg.repo / "training/node_modules/@marp-team/marp-cli/marp-cli.js"), "--no-stdin", "--html", "--allow-local-files",
                 "--theme-set", "theme.css", "--template", "bare", *(["--browser-path", str(browser)] if browser else []),
                 "deck.md", "-o", "deck.html", cwd=folder)
        seen = json.loads(_node(cfg, "measure.mjs", {"html": str(folder / "deck.html"), "fonts": [str(fonts)]} | _limits(theme, cfg), folder))
        if found := problems(where, seen["slides"]) + _check_characters(where, seen["slides"], fonts):
            raise UserError("Slides that need fixing:\n" + "\n".join(f"  {f.where}: {f.message}" for f in found))
        _node(cfg, "camera.mjs", {"html": str(folder / "deck.html"), "folder": str(folder), "fonts": [str(fonts)]} | camera, folder)
        return {"browser": seen["browser"], "text": [slide["text"] for slide in seen["slides"]]}

    inputs = {"deck": deck, "css": css, "limits": _limits(theme, cfg), "camera": camera, "pictures": {name: digest for name, (digest, _) in pictures.items()}}
    done = store.stage("slides", inputs, _tools(cfg), build)
    shots = []
    for number in range(1, len(slides) + 1):
        still = done.outputs[f"state-{number:02d}.png"]
        shots.append(Shot(still, [done.outputs[name] for name in sorted(done.outputs) if name.startswith(f"move-{number:02d}-")] or [still]))
    return shots


def render_states(scene: dict, script: dict, theme: dict, cfg: Config, store: Store, draft: bool) -> list[Shot]:
    """The 1920x1080 pictures of each state. Stops if anything on a slide doesn't fit or can't be read."""
    fonts = prepare_fonts(cfg, store, theme)
    assets = {asset["id"]: asset for asset in script["assets"]}
    pictures: dict[str, bytes] = {}
    for state in scene["states"]:
        for name in filter(None, (state.get("screenshot"), state.get("asset"))):
            data = read_asset(assets[name], script, cfg) if name in assets else None
            if data is None:
                raise UserError(f"Scene {scene['id']} needs {assets[name]['path'] if name in assets else name}, which isn't there.")
            if hashlib.sha256(data).hexdigest() != assets[name]["sha256"]:  # it was checked before, and a render takes minutes
                raise UserError(f"Scene {scene['id']}: {assets[name]['path']} changed, so it isn't the picture the script was written for.")
            pictures[name] = data

    slides, closer = [], []
    for number, state in enumerate(scene["states"], 1):
        svg = None
        if "diagram" in state:
            svg = _draw_diagram(script["diagrams"][state["diagram"]], theme, fonts, cfg, store)
            svg = light_up(svg, state.get("highlight", []), number, theme["diagram"]["unlit_opacity"])
        slides.append(_slide(scene, state, svg, pictures, draft))
        closer.append({"nodes": state["highlight"]} if state.get("highlight") else {"part": state["zoom"]} if "zoom" in state else None)
    return _photograph(f"scenes/{scene['id']}", slides, closer, {name: (assets[name]["sha256"], data) for name, data in pictures.items()}, theme, cfg, store)


def render_card(script: dict, theme: dict, cfg: Config, store: Store, draft: bool) -> Shot:
    """The title card, for the start and the end."""
    return _photograph("title card", [_card(script, draft)], [None], {}, theme, cfg, store)[0]
