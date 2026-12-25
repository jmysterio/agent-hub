"""The training-video command: reads arguments and prints. The work is in the other modules."""
from __future__ import annotations

import argparse
import sys
from pathlib import Path

from . import doctor
from .config import Config, UserError, load_config

HUB = Path(__file__).resolve().parents[2]


def run_doctor(cfg: Config, args: argparse.Namespace) -> int:
    checks = doctor.run_checks(cfg)
    for check in checks:
        state = "OK     " if check.ok else "MISSING" if check.needed_for == "video" else "NO VOICE"
        print(f"{state} {check.name}: {check.found}")
        if not check.ok:
            print(f"        {check.fix}")
    blocked = [c.name for c in checks if not c.ok and c.needed_for == "video"]
    print(f"\nNot ready. Fix first: {', '.join(blocked)}." if blocked else "\nReady to make a video.")
    return 1 if blocked else 0


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(prog="training-video", description="Makes checked, narrated training videos.")
    parser.add_argument("--repo", type=Path, default=HUB, help=argparse.SUPPRESS)
    commands = parser.add_subparsers(dest="command", required=True)
    add = commands.add_parser("doctor", help="Say what this computer still needs. Installs nothing.")
    add.set_defaults(run=run_doctor)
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


if __name__ == "__main__":
    sys.exit(main())
