#!/usr/bin/env bash
# Runs the training video skill's tests (training/tests/) in a throwaway Python environment.
# A test that needs a tool this computer lacks is listed as NOT VERIFIED, and the script exits 3.
# In Hyma's run on GitHub it first fetches FFmpeg and the slide tools, so the real renders are tested there too.
# CI stops a script after 3 minutes, so there it runs only the tests that need neither.
# Usage, from the repo root: bash tests/training-video.sh
set -u
root="$(pwd)"
work="$(mktemp -d)"
trap 'rm -rf -- "$work"' EXIT
log="$work/pytest.log"

# The first Python the tools support. GitHub's machines keep older ones in a folder of their own.
python=""
for try in python3 python python3.13 python3.12 python3.11 python3.10 "${RUNNER_TOOL_CACHE:-/none}"/Python/3.1[0-3].*/x64/bin/python3; do
  if "$try" -c 'import sys; sys.exit(not (3, 10) <= sys.version_info[:2] <= (3, 13))' >/dev/null 2>&1; then python="$try"; break; fi
done
[ -n "$python" ] || { echo "NOT VERIFIED: the training video tools need Python 3.10 to 3.13"; exit 3; }

if [ "${GITHUB_ACTIONS:-}" = true ] && [ "${GITHUB_WORKFLOW:-}" = "Hyma (QA) in GitHub" ]; then
  { command -v ffmpeg || { sudo apt-get update -q && sudo apt-get install -y -q --no-install-recommends ffmpeg; }; } >"$work/tools.log" 2>&1 \
    && (cd "$root/training" && PUPPETEER_SKIP_DOWNLOAD=1 npm ci --no-audit --no-fund) >>"$work/tools.log" 2>&1 \
    || { echo "FFmpeg or the slide tools couldn't be fetched, so what needs them isn't tested:"; tail -n 15 "$work/tools.log"; }
fi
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

# The three slow files each run beside the rest.
code=0; running=(); tests="$root/training/tests"; slow=(test_assemble test_pipeline test_visuals); rest=("$tests")
run() { PYTHONPATH="$root/training" PYTHONDONTWRITEBYTECODE=1 "$bin/python" -m pytest "${@:2}" \
  -c "$root/training/pyproject.toml" -p no:cacheprovider -rA -q >"$work/$1.log" 2>&1; }
for name in "${slow[@]}"; do
  rest+=("--ignore=$tests/$name.py")
  run "$name" "$tests/$name.py" & running+=($!)
done
run rest "${rest[@]}" & running+=($!)
for job in "${running[@]}"; do wait "$job" || code=$?; done
cat "$work"/test_*.log "$work/rest.log" >"$log"
sed -nE 's/^PASSED .*::(.*)/PASS: \1/p' "$log"
if [ "$code" != 0 ]; then
  cat "$log"; echo "FAIL: the training video tests (exit $code)"; exit 1
fi
skipped="$(sed -nE 's/^SKIPPED (.*)/NOT VERIFIED: \1/p' "$log")"
[ -z "$skipped" ] || { echo "$skipped"; exit 3; }
