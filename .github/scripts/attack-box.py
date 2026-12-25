#!/usr/bin/env python3
"""Vera's attack box: a throwaway container where she runs a pull request's code.

The job that starts Claude holds my Claude secret, so nothing from a pull request may run there.
She gets two tools and no shell: "run", whose command runs inside the container, and "report", which hands
over her report for a later job to post. The container gets no secret, no GitHub token, no folder from the
runner and no Docker socket.

    attack-box.py start <repo url> <commit>   start the container, with the code at /work/repo
    attack-box.py serve <commit> <file>       the tools, for claude --mcp-config (MCP over stdin and stdout)

Used by .github/workflows/security-check.yml. Rules: agents/security.md.
Story: docs/requirements/features/vera-in-github.feature. Tests: test-security-check.sh.
"""
import json
import pathlib
import re
import shlex
import subprocess
import sys
import threading

BOX = "vera-box"
# Playwright 1.66.1 on Ubuntu 24.04 (Node and the browsers), pinned by its digest.
IMAGE = "mcr.microsoft.com/playwright@sha256:6e51ecafc37cbc4a35e851b5610767561f89e7f0de7d2e91032b74a24f854199"
GITLEAKS = "8.30.1"  # the same version and checksum as .github/workflows/security.yml
GITLEAKS_SHA256 = "551f6fc83ea457d62a0d98237cbad105af8d557003051f41f3e7ca7b3f2470eb"
MAX_OUTPUT = 30_000
MAX_SECONDS = 600
MAX_REPORT = 30_000  # GitHub takes 65,536 characters in a comment

SETUP = """set -euo pipefail
export DEBIAN_FRONTEND=noninteractive
apt-get update -qq
apt-get install -qq -y python3 python3-venv python3-pip jq ffmpeg shellcheck >/dev/null
curl -sSfL -o /tmp/gitleaks.tgz "https://github.com/gitleaks/gitleaks/releases/download/v{version}/gitleaks_{version}_linux_x64.tar.gz"
echo "{checksum}  /tmp/gitleaks.tgz" | sha256sum -c - >/dev/null
tar xzf /tmp/gitleaks.tgz -C /usr/local/bin gitleaks
mkdir -p /work/scratch
git clone -q {url} /work/repo
cd /work/repo
git checkout -q --detach {commit}
git remote remove origin
"""

RUN = {
    "name": "run",
    "description": "Run one bash command inside your attack box and get its output and exit code. The pull request's "
                   "code is at /work/repo. Your own files go in /work/scratch. Files stay between calls, a folder "
                   "change doesn't. A background process has to send its output to a file.",
    "inputSchema": {
        "type": "object",
        "properties": {
            "command": {"type": "string", "description": "The bash command"},
            "seconds": {"type": "integer", "description": f"Stop it after this long. 120 if left out, {MAX_SECONDS} at most."},
        },
        "required": ["command"],
    },
}
REPORT = {
    "name": "report",
    "description": "Hand over your whole report, in Markdown, once your review is done. It's posted on the pull "
                   "request when you finish. Calling it again drops the earlier one, even when the new one is refused.",
    "inputSchema": {"type": "object", "properties": {"text": {"type": "string"}}, "required": ["text"]},
}


def start(url, commit):
    if not re.fullmatch(r"[0-9a-f]{40}", commit):
        sys.exit(f"Not a full commit: {commit}")
    subprocess.run(["docker", "run", "-d", "--name", BOX, "--security-opt", "no-new-privileges", "--memory", "8g",
                    "--pids-limit", "4096", IMAGE, "sleep", "infinity"],
                   check=True, stdout=subprocess.DEVNULL)
    setup = SETUP.format(version=GITLEAKS, checksum=GITLEAKS_SHA256, url=shlex.quote(url), commit=commit)
    subprocess.run(["docker", "exec", BOX, "bash", "-c", setup], check=True)
    print(f"The box is ready, with {commit} in it.")


def run(command, seconds=120):
    seconds = max(1, min(int(seconds), MAX_SECONDS))
    # "timeout" stops it inside the box. The timer is for a docker that hangs.
    box = subprocess.Popen(["docker", "exec", "-w", "/work/repo", BOX, "timeout", "-k", "5", str(seconds), "bash", "-c", command],
                           stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
    timer = threading.Timer(seconds + 30, box.kill)
    timer.start()
    # Only the start and the end are kept, so a command that prints without stopping can't fill the runner's memory.
    half = MAX_OUTPUT // 2
    first, last, size = b"", b"", 0
    try:
        while chunk := box.stdout.read1(65536):
            size += len(chunk)
            room = half - len(first)
            first += chunk[:room]
            last = (last + chunk[room:])[-half:]
        code = box.wait()
    finally:
        timer.cancel()
    left_out = size - len(first) - len(last)
    middle = f"\n... {left_out} bytes left out ...\n".encode() if left_out else b""
    note = f" (stopped after {seconds} seconds)" if code in (124, 137, -9) else ""
    return f"{(first + middle + last).decode('utf-8', 'replace')}\nexit code {code}{note}"


def report(text, commit, file):
    lines = text.splitlines()
    if lines[:1] != ["**Vera (Security)**"] or lines[1:2] not in (["Security result: pass"], ["Security result: fail"]) \
            or lines[2:3] != [f"Commit checked: {commit}"]:
        raise ValueError(f"the first three lines must be exactly '**Vera (Security)**', 'Security result: pass' "
                         f"(or fail) and 'Commit checked: {commit}'")
    if len(text) > MAX_REPORT:
        raise ValueError(f"it's {len(text)} characters, and {MAX_REPORT} is the most")
    with open(file, "w", encoding="utf-8", newline="\n") as out:
        out.write("\n".join(lines) + "\n")
    return "Your report is handed over."


def answer(method, params, commit, file):
    if method == "initialize":
        return {"protocolVersion": params.get("protocolVersion", "2025-06-18"), "capabilities": {"tools": {}},
                "serverInfo": {"name": "attack-box", "version": "1"}}
    if method == "ping":
        return {}
    if method == "tools/list":
        return {"tools": [RUN, REPORT]}
    if method == "tools/call" and params.get("name") in ("run", "report"):
        try:
            if params["name"] == "report":
                # An earlier report never outlives a newer one that was refused.
                pathlib.Path(file).unlink(missing_ok=True)
            args = params["arguments"]
            if params["name"] == "run":
                text = run(str(args["command"]), args.get("seconds") or 120)
            else:
                text = report(str(args["text"]), commit, file)
            bad = False
        except (KeyError, TypeError, ValueError, OSError) as err:
            text, bad = f"That didn't work: {err!r}", True
        return {"content": [{"type": "text", "text": text}], "isError": bad}
    return None


def serve(commit, file):
    for line in sys.stdin:
        if not line.strip():
            continue
        message = json.loads(line)
        if "id" not in message:  # a notification wants no answer
            continue
        result = answer(message.get("method"), message.get("params") or {}, commit, file)
        reply = {"jsonrpc": "2.0", "id": message["id"]}
        if result is None:
            reply["error"] = {"code": -32601, "message": "No such method"}
        else:
            reply["result"] = result
        print(json.dumps(reply), flush=True)


if __name__ == "__main__":
    if sys.argv[1:2] == ["start"] and len(sys.argv) == 4:
        start(*sys.argv[2:])
    elif sys.argv[1:2] == ["serve"] and len(sys.argv) == 4:
        serve(*sys.argv[2:])
    else:
        sys.exit(__doc__)
