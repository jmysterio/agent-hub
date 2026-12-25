#!/usr/bin/env bash
# Runs the training video skill's tests (training/tests/) in a throwaway Python environment.
# A test that needs a tool this computer lacks is listed as NOT VERIFIED, and the script exits 3.
# Usage, from the repo root: bash tests/training-video.sh
set -u
root="$(pwd)"
work="$(mktemp -d)"
trap 'rm -rf -- "$work"' EXIT
log="$work/pytest.log"

python="$(command -v python3 || command -v python)" || { echo "NOT VERIFIED: Python isn't installed"; exit 3; }
"$python" -c 'import sys; sys.exit(not (3, 10) <= sys.version_info[:2] <= (3, 13))' \
  || { echo "NOT VERIFIED: the training video tools need Python 3.10 to 3.13"; exit 3; }
"$python" -m venv "$work/venv" || { echo "NOT VERIFIED: Python can't make a venv here"; exit 3; }
if [ -d "$work/venv/Scripts" ]; then bin="$work/venv/Scripts"; else bin="$work/venv/bin"; fi

# Only the pinned packages are installed. The code itself runs from the repo, so nothing is built in it.
pins="$(sed -nE 's/^(dependencies|dev) = \[(.*)\]$/\2/p' "$root/training/pyproject.toml" | tr -d '",')"
# shellcheck disable=SC2086 # one word per package
if ! "$bin/python" -m pip install -q --disable-pip-version-check $pins >"$work/pip.log" 2>&1; then
  if "$bin/python" -c 'import urllib.request; urllib.request.urlopen("https://pypi.org/simple/pip/", timeout=10)' 2>/dev/null; then
    echo "FAIL: the pinned packages don't install"; cat "$work/pip.log"; exit 1
  fi
  echo "NOT VERIFIED: PyPI can't be reached, so the test packages can't be installed"; exit 3
fi

PYTHONPATH="$root/training" PYTHONDONTWRITEBYTECODE=1 "$bin/python" -m pytest "$root/training/tests" \
  -c "$root/training/pyproject.toml" -p no:cacheprovider -rA -q >"$log" 2>&1
code=$?
sed -nE 's/^PASSED .*::(.*)/PASS: \1/p' "$log"
if [ "$code" != 0 ]; then
  cat "$log"; echo "FAIL: the training video tests (exit $code)"; exit 1
fi
skipped="$(sed -nE 's/^SKIPPED (.*)/NOT VERIFIED: \1/p' "$log")"
[ -z "$skipped" ] || { echo "$skipped"; exit 3; }
