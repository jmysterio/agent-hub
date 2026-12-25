"""The script contract: what a script must hold, its fingerprint for approval, and a copy people can read."""
from __future__ import annotations

import hashlib
import json
import re
import unicodedata
from collections import Counter
from dataclasses import dataclass
from pathlib import Path
from urllib.parse import quote

from .config import Config, check_schema, read_json

MAX_SEGMENT_WORDS = 40
INTRO_OUTRO_SECONDS = 10
MIN_SEGMENT_SECONDS = 1.5
DEFAULT_PAD = 0.3
MAY_CHANGE_AFTER_APPROVAL = ("timing",)  # on a scene; `production` too, on the script


@dataclass(frozen=True)
class Finding:
    level: str  # "error" or "warning"
    where: str
    message: str


def error(where: str, message: str) -> Finding:
    return Finding("error", where, message)


def load_script(path: Path) -> dict:
    script = read_json(path)
    check_schema(script, "script", str(path))
    return script


def content_hash(script: dict) -> str:
    """The fingerprint the owner's approval covers: every word, how names are said, and every picture. Not the pacing."""
    content = {key: value for key, value in script.items() if key != "production"}
    content["scenes"] = [{k: v for k, v in scene.items() if k not in MAY_CHANGE_AFTER_APPROVAL} for scene in script["scenes"]]
    text = json.dumps(content, sort_keys=True, separators=(",", ":"), ensure_ascii=False)
    return hashlib.sha256(text.encode("utf-8")).hexdigest()


def scene_seconds(scene: dict, mode: str, cfg: Config) -> float:
    timing = scene["timing"]
    pads = timing.get("pad_before", DEFAULT_PAD) + timing.get("pad_after", DEFAULT_PAD)
    texts = [segment["text"] for segment in scene["segments"]]
    if mode == "narrated":
        return pads + sum(len(t.split()) for t in texts) * 60 / cfg.limits["words_per_minute"]
    return pads + sum(max(MIN_SEGMENT_SECONDS, len(t) / cfg.limits["text_led_cps"]) for t in texts)


def estimate_seconds(script: dict, mode: str, cfg: Config) -> float:
    """Length of the scenes, without the intro and outro."""
    return sum(scene_seconds(scene, mode, cfg) for scene in script["scenes"])


def _duplicates(ids: list[str]) -> list[str]:
    return [id for id, count in Counter(ids).items() if count > 1]


def _node_ids(diagram: str) -> set[str]:
    """Words in a Mermaid source that aren't inside a label."""
    bare = re.sub(r'"[^"]*"|\[[^\]]*\]|\([^)]*\)|\{[^}]*\}|\|[^|]*\|', " ", diagram)
    return set(re.findall(r"\w+", bare))


def _check_diagram(id: str, source: str) -> list[Finding]:
    """Mermaid reads some text as code, and would show other words than the ones approved."""
    found = []
    if odd := re.search(r"<(?!br ?/?>|-)[^\n>]*>?|\\\w?|[&#]\w+;", source):
        found.append(error(f"diagrams/{id}", f"Mermaid wouldn't show {odd[0]} as written. Say it another way. Only <br/> is allowed."))
    if re.match(r"\s*---", source) or "%%{" in source:
        found.append(error(f"diagrams/{id}", "A diagram can't have settings of its own. The look comes from theme.json."))
    if odd := re.search(r"@\s*\{|!\[|\burl\s*\(|^\s*(?:click|style|classDef|linkStyle)\s", source, re.MULTILINE):
        found.append(error(f"diagrams/{id}", f"A diagram can't use {odd[0].strip()}. Pictures belong in assets, and the look comes from theme.json."))
    return found


def _check_state(state: dict, where: str, script: dict, asset_ids: set[str]) -> list[Finding]:
    found = []
    if "screenshot" in state and "demo_data" not in state:
        found.append(error(where, "Say whether the screenshot shows made-up data: demo_data true or false."))
    for field in ("screenshot", "asset"):
        if field in state and state[field] not in asset_ids:
            found.append(error(where, f"{field} {state[field]} isn't in assets."))
    if "diagram" in state and state["diagram"] not in script["diagrams"]:
        found.append(error(where, f"diagram {state['diagram']} isn't in diagrams."))
    if "zoom" in state and "crop" not in state:
        found.append(error(where, "zoom needs a crop, the wider part to start from."))
    elif "zoom" in state:
        wide, near = state["crop"], state["zoom"]
        if near["x"] < wide["x"] or near["y"] < wide["y"] or near["x"] + near["w"] > wide["x"] + wide["w"] or near["y"] + near["h"] > wide["y"] + wide["h"]:
            found.append(error(where, "zoom reaches outside the crop."))
    if state.get("highlight") and state.get("diagram") in {None, *script["diagrams"]}:
        nodes = _node_ids(script["diagrams"][state["diagram"]]) if "diagram" in state else set()
        found += [error(where, f"highlight {node} is no part of the diagram.") for node in state["highlight"] if node not in nodes]
    return found


def _check_scene(scene: dict, script: dict, asset_ids: set[str]) -> list[Finding]:
    top = f"scenes/{scene['id']}"
    ids = [segment["id"] for segment in scene["segments"]]
    found = [error(f"{top}/segments/{id}", "Two segments have this id.") for id in _duplicates(ids)]
    for segment in scene["segments"]:
        where, words = f"{top}/segments/{segment['id']}", len(segment["text"].split())
        if segment["kind"] == "claim" and not segment["claims"]:
            found.append(error(where, f"No evidence behind: {segment['text']}"))
        elif not segment["claims"]:
            found.append(Finding("warning", where, f"No evidence, so it may not state a fact: {segment['text']}"))
        if words > MAX_SEGMENT_WORDS:
            found.append(error(where, f"{words} words. The most is {MAX_SEGMENT_WORDS}: split it."))

    found += [error(f"{top}/pronunciation", f"{word} is an ordinary word. Only protected terms and capitals like CI may be respelled.")
              for word in scene["pronunciation"] if word not in script["protected_terms"] and not re.fullmatch(r"[A-Z0-9]{2,}", word)]

    lit = any("diagram" in state and state.get("highlight") for state in scene["states"])
    if scene["mode"] == "animated-explainer" and not lit:
        found.append(error(f"{top}/mode", "An animated explainer needs a diagram with a part lit up."))
    elif scene["mode"] == "technical-deep-dive" and not lit and not any({"code", "zoom", "crop"} & state.keys() for state in scene["states"]):
        found.append(error(f"{top}/mode", "A technical deep dive needs code, a close-up, or a diagram with a part lit up."))

    last = -1
    for number, state in enumerate(scene["states"], 1):
        where = f"{top}/states/{number}"
        found += _check_state(state, where, script, asset_ids)
        if state["at_segment"] not in ids:
            found.append(error(where, f"It starts at segment {state['at_segment']}, which isn't in this scene."))
            continue
        start = ids.index(state["at_segment"])
        if number == 1 and start != 0:
            found.append(error(where, f"The first picture must start at the first segment, {ids[0]}."))
        elif start <= last:
            found.append(error(where, "Pictures must follow the order of the segments, one per segment at most."))
        last = max(last, start)
    return found


def check_script(script: dict, cfg: Config) -> list[Finding]:
    """What the schema can't see. Evidence is checked in evidence.py."""
    found = [error(f"scenes/{id}", "Two scenes have this id.") for id in _duplicates([s["id"] for s in script["scenes"]])]
    found += [error(f"assets/{id}", "Two assets have this id.") for id in _duplicates([a["id"] for a in script["assets"]])]
    found += [error(f"assets/{a['id']}", "It has no licence, so it can't be used.") for a in script["assets"] if "licence" not in a]
    asset_ids = {asset["id"] for asset in script["assets"]}
    for id, source in script["diagrams"].items():
        found += _check_diagram(id, source)
    for scene in script["scenes"]:
        found += _check_scene(scene, script, asset_ids)

    covered = {number for scene in script["scenes"] for number in scene["covers"]}
    found += [error(f"required_subjects/{s['number']}", f"No scene covers: {s['text']}")
              for s in script["required_subjects"] if s["number"] not in covered]

    for mode, limit in (("narrated", "narrated_seconds"), ("text-led", "text_led_seconds")):
        seconds = estimate_seconds(script, mode, cfg) + INTRO_OUTRO_SECONDS
        low, high = cfg.limits[limit]
        if not low <= round(seconds) <= high:
            found.append(error(f"length/{mode}", f"About {seconds:.0f} s with the intro and outro. It must be {low} to {high} s."))
    return found


def _seen(text: str) -> str:
    """Text with marks nobody can see spelled out. Some of them turn the words after them around."""
    return "".join(f"(U+{ord(c):04X})" if unicodedata.category(c) in ("Cc", "Cf") and c != "\t" else c for c in text)


def _line(text: str) -> str:
    return _seen(" ".join(text.split()))


def as_markdown(text: str) -> str:
    """Text that shows as it is, so nothing in a script can hide or restyle what comes after it."""
    text = re.sub(r"([\\`*_\[\]<>|#~&$])", r"\\\1", _line(text))
    # GitHub turns a bare web address into a link, and reads the marks after it as part of the link. So it mustn't see one.
    text = re.sub(r"(:)(?=//)|(?<=www)(\.)", r"\\\g<0>", text, flags=re.IGNORECASE)
    return re.sub(r"^(\d*)([-+=.)])", r"\1\\\2", text)  # what starts a list, a rule or a heading


def _code(text: str) -> str:
    """The same, for a path. A backtick at either end needs a space, or it joins the ones around it."""
    text, ticks = _line(text), _fence(text, 1)
    room = " " if text.startswith("`") or text.endswith("`") else ""
    return f"{ticks}{room}{text}{room}{ticks}"


def _fence(text: str, shortest: int) -> str:
    """Enough backticks that the text can't close them."""
    return "`" * max(shortest, *(len(run) + 1 for run in re.findall("`+", text)), 0)


def clock(seconds: float) -> str:
    return f"{int(round(seconds)) // 60}:{int(round(seconds)) % 60:02d}"


def _state_line(state: dict) -> str:
    parts = [f"**{as_markdown(state['heading'])}**"] + [as_markdown(line) for line in state["body"]]
    if "diagram" in state:
        lit = f", lit up: {', '.join(map(as_markdown, state['highlight']))}" if state.get("highlight") else ""
        parts.append(f"diagram {state['diagram']}{lit}")
    if "screenshot" in state:
        parts.append(f"screenshot {state['screenshot']}{', labelled Demo data' if state.get('demo_data') else ''}")
    if "crop" in state:
        parts.append("the part {w} by {h} at {x}, {y}".format(**state["crop"]))
    if "zoom" in state:
        parts.append("then closer on {w} by {h} at {x}, {y}".format(**state["zoom"]))
    if "asset" in state:
        parts.append(f"picture {state['asset']}")
    if "code" in state:
        lines = state["code"].get("lines", [])
        lit = f", lit up: line {', '.join(map(str, lines))}" if lines else ""
        parts.append(f"{as_markdown(state['code']['language'])} code{lit}")
        parts[-1] += "\n\n" + "\n".join(f"      {_seen(line)}" for line in state["code"]["text"].splitlines()) + "\n"
    return f"- From {state['at_segment']}: " + "; ".join(parts)


def source_url(claim: dict, cfg: Config) -> str:
    return f"https://github.com/{quote(cfg.github.get(claim['repo'], claim['repo']))}/blob/{claim['commit']}/{quote(claim['path'])}"


def to_markdown(script: dict, evidence: dict, cfg: Config) -> str:
    claims = {claim["id"]: claim for claim in evidence["claims"]}
    words = sum(len(s["text"].split()) for scene in script["scenes"] for s in scene["segments"])
    length = {mode: clock(estimate_seconds(script, mode, cfg) + INTRO_OUTRO_SECONDS) for mode in ("narrated", "text-led")}
    out = [
        f"# {as_markdown(script['title'])}", "",
        "Made from `script.json` by `training-video draft`. Change that file, not this one.", "",
        as_markdown(script["description"]), "",
        f"- Version: {script['version']}",
        f"- For: {as_markdown(script['audience'])}",
        f"- Length: about {length['narrated']} with a voice, {length['text-led']} without ({words} words)",
        f"- Fingerprint: `{content_hash(script)[:12]}`", "",
        "## After this video you can", "",
        *[f"- {as_markdown(goal)}" for goal in script["learning_objectives"]], "",
        "## Scenes",
    ]
    for number, scene in enumerate(script["scenes"], 1):
        out += ["", f"### {number}. {as_markdown(scene['title'])}", "", f"{scene['mode']}, about {scene_seconds(scene, 'narrated', cfg):.0f} s", ""]
        for segment in scene["segments"]:
            proof = f" ({', '.join(segment['claims'])})" if segment["claims"] else " (no evidence)"
            out += [f"> {as_markdown(segment['text'])}{proof}", ">"]
        out[-1] = ""
        out += ["On screen:", "", *[_state_line(state) for state in scene["states"]]]
        if scene["pronunciation"]:
            out += ["", "Said as: " + "; ".join(f"{as_markdown(word)} = {as_markdown(said)}" for word, said in scene["pronunciation"].items())]
    if script["diagrams"]:
        out += ["", "## Diagrams"]
        for id, source in script["diagrams"].items():
            out += ["", f"**{id}**", "", f"{_fence(source, 3)}mermaid", *map(_seen, source.splitlines()), _fence(source, 3)]
    if script["assets"]:
        out += ["", "## Pictures", ""]
        out += [f"- {a['id']}: {_code(a['path'])}, from {as_markdown(a['source'])}. {as_markdown(a.get('licence', 'No licence'))}." for a in script["assets"]]
    out += ["", "## Evidence", ""]
    for id, claim in claims.items():
        out.append(f"- **{id}**: {as_markdown(claim['claim'])} [{as_markdown(claim['repo'])}, {as_markdown(claim['path'])}, {as_markdown(claim['anchor']['value'])}]({source_url(claim, cfg)})")
    return "\n".join(out) + "\n"
