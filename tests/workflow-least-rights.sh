#!/usr/bin/env bash
# Tests for the story docs/requirements/features/workflow-least-rights.feature: each job in the two
# workflows below has only the rights and secrets its own steps use. A new right or secret has to be
# added to the list here too, so nobody gives one by accident.
# Run from the repo root: bash tests/workflow-least-rights.sh
# By hand: a throwaway pull request with a conflict -> the conflict comment. A release marked ready -> Hyma's report.
set -u
failed=0
result() { if [ "$2" -eq 0 ]; then echo "PASS: $1"; else echo "FAIL: $1"; failed=1; fi; }

# audit <rights|secrets> <folder with the workflows>: says what's wrong, and fails if anything is.
audit() {
  python3 - "$1" "$2" <<'PY'
import re, sys, yaml

what, folder = sys.argv[1:]
RIGHTS = {
    "merge-conflict.yml": {"check": {"contents": "read", "pull-requests": "write"}},
    "qa-check.yml": {
        "decide": {"contents": "read", "checks": "read", "pull-requests": "write", "statuses": "write"},
        "tests": {"contents": "read"},
        "hyma": {"contents": "read", "checks": "read", "actions": "read", "pull-requests": "write", "id-token": "write"},
    },
}
# The one step that gets the secret, and the one that only learns whether it's there.
TOKEN = "${{ secrets.CLAUDE_CODE_OAUTH_TOKEN }}"
IS_SET = "${{ secrets.CLAUDE_CODE_OAUTH_TOKEN != '' }}"
SECRETS = {("qa-check.yml", "decide", "Ready, checks done, and not checked yet?", IS_SET),
           ("qa-check.yml", "hyma", "Hyma checks it", TOKEN)}
MAIN = "${{ github.event.repository.default_branch }}"
bad = []

def strings(node):
    if isinstance(node, dict):
        for v in node.values(): yield from strings(v)
    elif isinstance(node, list):
        for v in node: yield from strings(v)
    else: yield str(node)

def has_secret(text): return re.search(r"\$\{\{[^}]*\bsecrets\b", text, re.I)

for name, jobs in RIGHTS.items():
    text = open(f"{folder}/{name}").read()
    flow = yaml.safe_load(text)
    if what == "rights":
        if flow.get("permissions") != {}: bad.append(f"{name} doesn't start with no rights")
        for job in flow["jobs"].keys() | jobs.keys():
            got = flow["jobs"].get(job, {}).get("permissions")
            if not isinstance(got, dict): bad.append(f"{name}, job {job}: it doesn't list its own rights"); continue
            want = jobs.get(job, {})
            for right in got.keys() | want.keys():
                if got.get(right) != want.get(right):
                    bad.append(f"{name}, job {job}: {right} is {got.get(right, 'not given')}, the list says {want.get(right, 'none')}")
        for line in text.splitlines():
            if re.match(r"\s+[a-z-]+: write\b", line) and not re.search(r"# .*\bstep\b", line):
                bad.append(f"{name}: no comment says which step needs \"{line.strip()}\"")
        continue
    seen = set()
    for job, body in flow["jobs"].items():
        if "secrets" in body: bad.append(f"{name}, job {job}: it passes secrets on")
        for part, value in body.items():
            if part != "steps" and any(has_secret(s) for s in strings(value)): bad.append(f"{name}, job {job}: every step gets a secret, from its {part}")
        for step in body.get("steps", []):
            for s in strings(step):
                if has_secret(s): seen.add((name, job, step.get("name"), s))
        holds = any(x[1] == job for x in seen)
        if holds and body.get("environment") != "claude": bad.append(f"{name}, job {job}: it uses a secret outside the \"claude\" environment")
        # A job that can write, or has a secret, runs only main's copy of the scripts.
        if holds or "write" in (body.get("permissions") or {}).values():
            for step in body["steps"]:
                uses = str(step.get("uses", ""))
                if uses.startswith("./"): bad.append(f"{name}, job {job}: it runs an action from the checked out branch")
                if uses.startswith("actions/checkout@") and step.get("with", {}).get("ref") != MAIN:
                    bad.append(f"{name}, job {job}: it doesn't check out main's copy")
    if any(has_secret(s) for k, v in flow.items() if k != "jobs" for s in strings(v)): bad.append(f"{name}: every job gets a secret")
    want = {x for x in SECRETS if x[0] == name}
    for x in sorted(seen ^ want): bad.append(f"{name}, job {x[1]}, step \"{x[2]}\": " + ("a secret that isn't on the list" if x in seen else "the secret on the list is gone"))
for b in bad: print("    " + b)
sys.exit(bool(bad))
PY
}

each_job_lists_its_own_rights() { audit rights .github/workflows; }

secrets_reach_only_the_step_that_uses_them() {
  local bad=0
  audit secrets .github/workflows || bad=1
  # Which branches can use the secret is a GitHub setting, so the owner's steps are written down.
  grep -qF 'environment named `claude`' devops/README.md || { echo "    devops/README.md doesn't say how to set up the claude environment"; bad=1; }
  return "$bad"
}

# caught <rights|secrets> <file> <text to find> <its replacement> <words the complaint has to hold>...
caught() {
  local kind="$1" file="$2" from="$3" to="$4" out w; shift 4
  rm -rf -- "$copy/workflows"; cp -R .github/workflows "$copy/workflows"
  python3 - "$copy/workflows/$file" "$from" "$to" <<'PY' || { echo "    nothing to change: $from"; return 1; }
import sys
path, old, new = sys.argv[1:]
text = open(path).read()
if old not in text: sys.exit(1)
open(path, "w").write(text.replace(old, new, 1))
PY
  if out="$(audit "$kind" "$copy/workflows")"; then echo "    not caught in $file: $to"; return 1; fi
  for w in "$@"; do grep -qF -- "$w" <<<"$out" || { echo "    the complaint doesn't say \"$w\": $out"; return 1; }; done
}

too_many_rights_fails_a_check() {
  local bad=0 copy
  copy="$(mktemp -d)" || return 1
  caught rights merge-conflict.yml '      contents: read' $'      contents: read\n      issues: write # a step' "job check" "issues is write" || bad=1
  caught rights qa-check.yml '      contents: read' '      contents: write # a step' "job decide" "contents is write" || bad=1
  caught rights qa-check.yml 'permissions: {}' 'permissions: write-all' "doesn't start with no rights" || bad=1
  caught rights qa-check.yml $'    permissions:\n      contents: read\n    concurrency' '    concurrency' "job tests" "doesn't list its own rights" || bad=1
  caught secrets qa-check.yml '          FIX: ' $'          X: ${{ secrets.CLAUDE_CODE_OAUTH_TOKEN }}\n          FIX: ' "job tests" "isn't on the list" || bad=1
  caught secrets qa-check.yml '      SHA: ' $'      X: ${{ secrets[\'CLAUDE_CODE_OAUTH_TOKEN\'] }}\n      SHA: ' "job hyma" "every step gets a secret" || bad=1
  caught secrets merge-conflict.yml '          ref: ${{ github.event.repository.default_branch }}' '          ref: ${{ github.ref }}' "job check" "main's copy" || bad=1
  caught secrets qa-check.yml $'\n  hyma:\n' $'\n  other:\n    uses: ./.github/workflows/ci.yml\n    secrets: inherit\n  hyma:\n' "job other" "passes secrets on" || bad=1
  caught secrets qa-check.yml '          FIX: ' $'          X: ${{ SECRETS.CLAUDE_CODE_OAUTH_TOKEN }}\n          FIX: ' "job tests" "isn't on the list" || bad=1
  rm -rf -- "${copy:?}"
  return "$bad"
}

each_job_lists_its_own_rights; result "Each job lists its own rights" $?
secrets_reach_only_the_step_that_uses_them; result "Secrets reach only the step that uses them" $?
too_many_rights_fails_a_check; result "Too many rights fails a check" $?
exit "$failed"
