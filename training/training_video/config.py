"""Settings: training/config/production.json, plus production.local.json for one computer."""
from __future__ import annotations

import json
from dataclasses import dataclass
from pathlib import Path

from jsonschema import Draft202012Validator

SCHEMAS = Path(__file__).resolve().parents[1] / "schemas"


class UserError(Exception):
    """Something the person can fix. The message says what to do next."""


@dataclass(frozen=True)
class Config:
    repo: Path
    library: Path
    workspace: Path
    temp: Path
    cache: Path
    logs: Path
    sources: dict[str, Path]
    github: dict[str, str]
    approver: str
    video: dict
    limits: dict

    def ensure_dirs(self) -> None:
        """Make the folders. The folder that holds each one must exist: if it doesn't, a drive is missing."""
        for folder in (self.library, self.workspace):
            if not folder.is_dir() and not folder.parent.is_dir():
                raise UserError(f"{folder.parent} doesn't exist, so {folder.name} can't be made there. Connect that drive, "
                                "or set another folder in training/config/production.local.json.")
        for folder in (self.library, self.workspace, self.temp, self.cache, self.logs):
            folder.mkdir(parents=True, exist_ok=True)


def read_json(path: Path) -> dict:
    try:
        return json.loads(Path(path).read_text(encoding="utf-8"))
    except FileNotFoundError:
        raise UserError(f"{path} is missing.") from None
    except (json.JSONDecodeError, UnicodeDecodeError, RecursionError) as error:
        raise UserError(f"{path} isn't valid JSON: {error}") from None


def check_schema(data: dict, schema: str, name: str) -> None:
    """Stop at the first thing the schema doesn't allow, and say where it is."""
    validator = Draft202012Validator(json.loads((SCHEMAS / f"{schema}.schema.json").read_text(encoding="utf-8")))
    try:
        errors = sorted(validator.iter_errors(data), key=lambda e: list(map(str, e.absolute_path)))
    except RecursionError:
        raise UserError(f"{name} is nested too deep to read.") from None
    for error in errors:
        where = "/".join(map(str, error.absolute_path)) or "the top level"
        raise UserError(f"{name}, at {where}: {error.message}")


def merge(base: dict, over: dict) -> dict:
    result = dict(base)
    for key, value in over.items():
        both = isinstance(value, dict) and isinstance(result.get(key), dict)
        result[key] = merge(result[key], value) if both else value
    return result


def load_config(repo: Path) -> Config:
    repo = Path(repo).resolve()
    folder = repo / "training" / "config"
    data = read_json(folder / "production.json")
    local = folder / "production.local.json"
    if local.exists():
        data = merge(data, read_json(local))
    check_schema(data, "production", "training/config/production.json")

    paths = {name: Path(value).expanduser() for name, value in data["paths"].items()}
    workspace = paths["workspace"]
    return Config(
        repo=repo,
        library=paths["library"],
        workspace=workspace,
        temp=workspace / paths["temp"],
        cache=workspace / paths["cache"],
        logs=workspace / paths["logs"],
        sources={name: (repo / Path(s["path"]).expanduser()).resolve() for name, s in data["sources"].items()},
        github={name: s["github"] for name, s in data["sources"].items()},
        approver=data["approver"],
        video=data["video"],
        limits=data["limits"],
    )
