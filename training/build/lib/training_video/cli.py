"""The training-video command: reads arguments and prints. The work is in the other modules."""
from __future__ import annotations

import argparse
import json
import re
import sys
from pathlib import Path

from . import doctor, pipeline
from .assets import check_assets
from .benchmark import benchmark, table
from .config import Config, UserError, load_config
from .contract import Finding, check_script, error, load_script, to_markdown
from .evidence import check_evidence, clone_of, default_branch, fetch_main, git, load_evidence
from .qa import DISCLAIMER, QaReport
from .refine import compare
from .speech import default_providers, download_models, load_tts
from .theme import load_theme, token_drift

HUB = Path(__file__).resolve().parents[2]


def run_doctor(cfg: Config, args: argparse.Namespace) -> int:
    if args.download_voices:
        cfg.ensure_dirs()
        for name, provider in load_tts(cfg.repo)["providers"].items():
            try:
                for file, digest in download_models(provider["models"], cfg.cache / "models").items():
                    print(f"{name}: {file}, fingerprint {digest}")
            except UserError as problem:
                print(f"{name}: {problem}")
        print()
    checks = doctor.run_checks(cfg)
    for check in checks:
        state = "OK     " if check.ok else "MISSING" if check.needed_for == "video" else "NO VOICE"
        print(f"{state} {check.name}: {check.found}")
        if not check.ok:
            print(f"        {check.fix}")
    blocked = [c.name for c in checks if not c.ok and c.needed_for == "video"]
    print(f"\nNot ready. Fix first: {', '.join(blocked)}." if blocked else "\nReady to make a video.")
    return 1 if blocked else 0


def run_benchmark(cfg: Config, args: argparse.Namespace) -> int:
    cfg.ensure_dirs()
    out = cfg.workspace / "voice-benchmark"
    print(table(benchmark(default_providers(cfg), load_tts(cfg.repo), cfg, out)))
    print(f"Listen to the recordings in {out}")
    return 0


def video_folder(cfg: Config, video_id: str, new: bool = False) -> Path:
    if not re.fullmatch(r"[a-z0-9]+(-[a-z0-9]+)*", video_id):
        raise UserError(f"{video_id!r} can't be a video's name. Use small letters, numbers and dashes, like agent-hub-overview.")
    videos = cfg.repo / "training/videos"
    if not new and not (videos / video_id / "script.json").is_file():
        known = sorted(p.parent.name for p in videos.glob("*/script.json"))
        raise UserError(f"There's no script for {video_id}. Videos with one: {', '.join(known) or 'none yet'}.")
    return videos / video_id


def write_json(path: Path, data: dict) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(data, indent=2, ensure_ascii=False) + "\n", encoding="utf-8", newline="\n")


def fetch_sources(cfg: Config) -> list[Finding]:
    """Get the newest main of each source, so old evidence is noticed. Offline, the last known one is used."""
    return [Finding("warning", f"repo {name}", "GitHub couldn't be reached, so this used the last version fetched.")
            for name in cfg.sources if not fetch_main(clone_of(name, cfg))]


def report(findings: list[Finding]) -> int:
    for finding in findings:
        print(f"{finding.level.upper()} {finding.where}: {finding.message}")
    errors = sum(f.level == "error" for f in findings)
    print(f"{errors} errors, {len(findings) - errors} warnings")
    return 1 if errors else 0


def run_validate(cfg: Config, args: argparse.Namespace) -> int:
    folder = video_folder(cfg, args.video)
    script, evidence = load_script(folder / "script.json"), load_evidence(folder / "evidence.json")
    findings = fetch_sources(cfg) + check_script(script, cfg) + check_assets(script, cfg)
    findings += check_evidence(script, evidence, cfg) + compare(load_script(folder / "script.technical.json"), script)
    readable = folder / "script.md"
    if not readable.is_file() or readable.read_text(encoding="utf-8") != to_markdown(script, evidence, cfg):
        findings.append(error("script.md", f"It doesn't match script.json. Run: training-video draft {args.video}"))
    print("The words on screen can't be checked against the evidence here. Read them in script.md.")
    return report(findings)


def blank_script(video_id: str) -> dict:
    title = video_id.replace("-", " ").capitalize()
    return {
        "video_id": video_id, "version": "1.0", "title": title, "description": "What the video is about.",
        "audience": "Who it's for.", "learning_objectives": ["What a viewer can do afterwards"],
        "library": {"project": "Project-Name", "slug": "-".join(word.capitalize() for word in video_id.split("-"))},
        "protected_terms": [], "diagrams": {},
        "scenes": [{
            "id": "intro", "title": "First scene", "mode": "presentation", "covers": [1],
            "segments": [{"id": "s1", "text": "One sentence that says what this is.", "kind": "transition", "claims": []}],
            "states": [{"at_segment": "s1", "heading": "First heading", "body": []}],
            "timing": {"pad_before": 0.3, "pad_after": 0.3}, "pronunciation": {},
        }],
        "assets": [], "required_subjects": [{"number": 1, "text": "The first thing it must cover"}],
        "production": {"created_by": "video skill", "tools": {}, "notes": ""},
    }


def run_draft(cfg: Config, args: argparse.Namespace) -> int:
    folder = video_folder(cfg, args.video, new=True)
    for name, data in (("script.technical.json", blank_script(args.video)), ("evidence.json", {"claims": []})):
        if not (folder / name).exists():
            write_json(folder / name, data)
            print(f"Started {folder / name}")
    if not (folder / "script.json").exists():
        print("Next: write the technical script and its evidence, then save the reworded copy as script.json.")
        return 0
    text = to_markdown(load_script(folder / "script.json"), load_evidence(folder / "evidence.json"), cfg)
    (folder / "script.md").write_text(text, encoding="utf-8", newline="\n")
    print(f"Wrote {folder / 'script.md'}")
    return 0


def run_audit(cfg: Config, args: argparse.Namespace) -> int:
    folder = video_folder(cfg, args.video)
    script = load_script(folder / "script.json")
    cfg.ensure_dirs()
    findings = fetch_sources(cfg)

    repos = {}
    for name in cfg.sources:
        clone = clone_of(name, cfg)
        branch = default_branch(clone)
        repos[name] = {"commit": (git(clone, "rev-parse", branch) or "").strip(), "branch": branch,
                       "files": (git(clone, "-c", "core.quotePath=false", "ls-tree", "-r", "--name-only", branch) or "").splitlines()}
    inventory = cfg.workspace / "projects" / script["library"]["project"] / "research" / f"{args.video}-inventory.json"
    write_json(inventory, {"repos": repos})
    print(f"Listed every file in {len(repos)} repos: {inventory}")

    findings += check_evidence(script, load_evidence(folder / "evidence.json"), cfg)
    theme = load_theme(cfg.repo)
    look = theme["source"]
    clone = clone_of(look["repo"], cfg)
    tokens = git(clone, "show", f"{default_branch(clone)}:{look['path']}")
    findings += token_drift(theme, tokens) if tokens is not None else [error("theme", f"{look['repo']} no longer has {look['path']}.")]
    return report(findings)


def print_qa(video: Path, qa: QaReport) -> None:
    print(f"\nQA {'passed' if qa.passed else 'FAILED'}: {video}")
    for check in qa.checks:
        if not check.ok:
            print(f"  {check.name}: {check.detail}")


def run_render(cfg: Config, args: argparse.Namespace) -> int:
    video_folder(cfg, args.video)
    made = pipeline.render(args.video, draft=args.draft, text_led=args.text_led, scene=args.scene, cfg=cfg)
    voice = json.loads(made.manifest.read_text(encoding="utf-8"))["voice"]
    for failure in voice["failures"]:
        print(f"{failure['provider']} didn't work: {failure['why']}")
    if voice["asked_for"] and not voice["provider"]:
        print("No voice worked, so this video is text-led.")
    print("This is a DRAFT. It isn't approved.")
    print_qa(made.video, made.qa)
    print(DISCLAIMER)
    return 0 if made.qa.passed else 1


def run_qa_again(cfg: Config, args: argparse.Namespace) -> int:
    video_folder(cfg, args.video)
    reports = pipeline.check_again(args.video, cfg)
    for video, qa in reports:
        print_qa(video, qa)
    print(DISCLAIMER)
    return 0 if all(qa.passed for _, qa in reports) else 1


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(prog="training-video", description="Makes checked, narrated training videos.")
    parser.add_argument("--repo", type=Path, default=HUB, help=argparse.SUPPRESS)
    commands = parser.add_subparsers(dest="command", required=True)
    add = commands.add_parser("doctor", help="Say what this computer still needs. Installs no programs.")
    add.add_argument("--download-voices", action="store_true", help="first fetch the voice models into the workspace")
    add.set_defaults(run=run_doctor)
    add = commands.add_parser("benchmark-voices")  # no help text, so the list of commands leaves it out
    add.set_defaults(run=run_benchmark)
    for name, run, text in (
        ("audit", run_audit, "Compare a video's evidence and look with the newest repos, and list what the repos hold."),
        ("draft", run_draft, "Start a new video's files, or rebuild script.md from script.json. Overwrites no script."),
        ("validate", run_validate, "Check a script: its shape, evidence, pictures, and that the rewording kept the facts."),
        ("render", run_render, "Make the video, or one scene of it. Only drafts so far. It carries on where a stopped run left off."),
        ("qa", run_qa_again, "Check the renders in the workspace again."),
    ):
        add = commands.add_parser(name, help=text, description=text)
        add.add_argument("video", help="the video's folder name in training/videos, like agent-hub-overview")
        if name == "render":
            add.add_argument("--draft", action="store_true", help="label every picture DRAFT, and skip the approval check")
            add.add_argument("--text-led", action="store_true", help="no voice: words on screen, timed for reading")
            add.add_argument("--scene", metavar="ID", help="only this scene, by its id in script.json")
        add.set_defaults(run=run)
    return parser


def main(argv: list[str] | None = None) -> int:
    for stream in (sys.stdout, sys.stderr):
        if hasattr(stream, "reconfigure"):
            stream.reconfigure(encoding="utf-8", errors="replace")
    args = build_parser().parse_args(argv)
    try:
        return args.run(load_config(args.repo), args)
    except UserError as error:
        print(f"Stopped: {error}", file=sys.stderr)
        return 2
    except OSError as problem:
        print(f"Stopped: this computer said no: {problem}", file=sys.stderr)
        return 2


if __name__ == "__main__":
    sys.exit(main())
