"""Compares a script before and after humanizer. It counts facts that must survive; it can't judge meaning."""
from __future__ import annotations

import re
from collections import Counter

from .contract import Finding, error

NUMBER_WORDS = {word: str(n) for n, word in enumerate(
    "zero one two three four five six seven eight nine ten eleven twelve thirteen fourteen fifteen "
    "sixteen seventeen eighteen nineteen twenty".split()) if word != "one"}  # "one" is mostly not a count
NUMBER_WORDS |= {"thirty": "30", "forty": "40", "fifty": "50", "sixty": "60", "seventy": "70", "eighty": "80", "ninety": "90",
                 "hundred": "100", "thousand": "1000", "million": "1000000"}
NEGATIONS = {"no", "not", "never", "only", "without", "except", "until", "unless", "none", "nothing", "nobody"}


def _facts(text: str, terms: list[str]) -> Counter:
    """Every fact in the text that a rewrite has to keep, with how often it's there."""
    facts: Counter = Counter()
    for term in sorted(terms, key=len, reverse=True):
        text, count = re.subn(rf"(?<!\w){re.escape(term)}(?!\w)", " ", text)
        facts[f"the name {term}"] += count
    text = text.replace("\u2019", "'").lower()
    text = re.sub(r"\bcan't\b|\bcannot\b|n't\b", " not ", text)
    for word in re.findall(r"\d+(?:[.,:]\d+)*%?|[a-z]+", text):
        word = NUMBER_WORDS.get(word, word)
        if word[0].isdigit():
            facts[f"the number {word}"] += 1
        elif word in NEGATIONS:
            facts[f'the word "{word}"'] += 1
    return +facts


def _names(text: str) -> set[str]:
    """Capitalised words that don't start a sentence."""
    return set(re.findall(r"(?<![.!?:]\s)(?<=\s)[\"'(]?([A-Z]\w+)", text.strip()))


def _words(text: str) -> set[str]:
    return set(re.findall(r"\w+", text))


def _narration(scene: dict) -> str:
    return " ".join(segment["text"] for segment in scene["segments"])


def _fixed(scene: dict) -> dict:
    """The parts humanizer has no business changing. A state may move, because sentences merge and split."""
    kept = {k: v for k, v in scene.items() if k not in ("segments", "timing", "pronunciation")}
    return kept | {"states": [{k: v for k, v in state.items() if k != "at_segment"} for state in scene["states"]]}


def _compare_scene(before: dict, after: dict, terms: list[str]) -> list[str]:
    old, new = _narration(before), _narration(after)
    had, has = _facts(old, terms), _facts(new, terms)
    problems = [f"{fact} was there {had[fact]} times, now {has[fact]}." for fact in sorted(had | has) if had[fact] != has[fact]]
    problems += [f"The name {name} is gone." for name in sorted(_names(old) - _words(new))]
    problems += [f"The name {name} is new." for name in sorted(_names(new) - _words(old))]

    cited, cites = ({id for s in scene["segments"] for id in s["claims"]} for scene in (before, after))
    problems += [f"It no longer cites {id}." for id in sorted(cited - cites)]
    problems += [f"It cites {id}, which the technical script doesn't." for id in sorted(cites - cited)]
    bare, now_bare = (sum(not s["claims"] for s in scene["segments"]) for scene in (before, after))
    if now_bare > bare:
        problems.append(f"{now_bare} sentences have no evidence. The technical script has {bare}.")
    if _fixed(before) != _fixed(after):
        problems.append("More than the narration changed.")
    return problems


def compare(technical: dict, refined: dict) -> list[Finding]:
    found = [error(key, "Only the narration may differ from the technical script.")
             for key in technical if key not in ("scenes", "production") and technical[key] != refined.get(key)]
    if [s["id"] for s in technical["scenes"]] != [s["id"] for s in refined["scenes"]]:
        return found + [error("scenes", "The two scripts don't have the same scenes in the same order.")]
    for before, after in zip(technical["scenes"], refined["scenes"]):
        found += [error(f"scenes/{before['id']}", problem) for problem in _compare_scene(before, after, technical["protected_terms"])]
    return found
