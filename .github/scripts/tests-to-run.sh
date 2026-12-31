#!/usr/bin/env bash
# Which tests a feature pull request needs (docs/requirements/features/lean-checks.feature). CI runs these on a
# pull request into a release branch, and every test on a release. Fixed rules, no AI guessing.
#
# Usage: tests-to-run.sh <before> <after> <file listing every test>
# Prints one test per line: each one that is changed itself, sits beside a changed script, is named after a changed
# story, or reads a changed file by its name or its folder. A script that uses a changed script counts as changed too.
# Prints every test when CI or this script changes, or when a changed script has no test that reads it.
# A slow test names the only files it's worth running for on a "# Slow, runs for:" line. When it isn't picked, the
# tests that read its result (they name GATE_TESTS_OUT) wait for the release too, or each would run it again.
# Change one of those tests, and both run.
set -euo pipefail
before="$1" after="$2" all="$3"
everything() { echo "Every test runs: $1" >&2; cat "$all"; exit 0; }
is_script() { case "$1" in *.sh | *.py | *.yml | *.ps1 | *.mjs | */.githooks/*) return 0 ;; *) return 1 ;; esac; }

work="$(mktemp -d)"
trap 'rm -rf -- "$work"' EXIT
git -c core.quotePath=false diff --name-only --no-renames "$before" "$after" >"$work/changed"
if grep -qxE '\.github/workflows/ci\.yml|\.github/scripts/tests-to-run\.sh' "$work/changed"; then everything "how CI picks tests has changed."; fi

# Scripts that name a changed script use it, so their tests run too.
while IFS= read -r file; do
  if is_script "$file" && ! grep -qxF -- "$file" "$all"; then
    git -c core.quotePath=false grep -lF -- "${file##*/}" "$after" -- '*.sh' '*.py' '*.yml' '*.ps1' '*.mjs' | sed 's/^[^:]*://' |
      grep -vxFf "$all" || true
  fi
done <"$work/changed" >"$work/users"
sort -u "$work/changed" "$work/users" >"$work/touched"

: >"$work/run"
while IFS= read -r file; do
  name="${file##*/}" folder="${file%/*}" found="$work/found"
  : >"$found"
  if grep -qxF -- "$file" "$all"; then echo "$file" >>"$found"; fi
  case "$file" in docs/requirements/features/*.feature) grep -xF -- "tests/${name%.feature}.sh" "$all" >>"$found" || true ;; esac
  grep -xE -- "$(sed 's/[].[*^$+?(){}|\\]/\\&/g' <<<"$folder/test-${name%.*}")\.(sh|py)" "$all" >>"$found" || true
  tr '\n' '\0' <"$all" | xargs -0 -r grep -lF -- "$name" >>"$found" 2>/dev/null || true
  # A test that goes through the folder: agents/*.md, or .github/workflows/$f.
  tr '\n' '\0' <"$all" | xargs -0 -r grep -lE -- "$(sed 's/[].[*^$+?(){}|\\]/\\&/g' <<<"$folder")/([*\$\"' ]|\$)" >>"$found" 2>/dev/null || true
  if [ ! -s "$found" ] && is_script "$file"; then everything "no test reads $file."; fi
  cat "$found" >>"$work/run"
done <"$work/touched"

tr '\n' '\0' <"$all" | xargs -0 -r grep -l GATE_TESTS_OUT >"$work/readers" || true
while IFS= read -r slow; do
  { sed -n 's/^# Slow, runs for: //p' "$slow" | tr ' ' '\n'; echo "$slow"; cat "$work/readers"; } | grep . >"$work/for"
  if grep -qxFf "$work/for" "$work/changed"; then echo "$slow" >>"$work/run"
  else { echo "$slow"; cat "$work/readers"; } >>"$work/wait"; fi
done < <(tr '\n' '\0' <"$all" | xargs -0 -r grep -l '^# Slow, runs for: ' || true)
touch "$work/wait"
sort -u "$work/run" | grep -vxFf "$work/wait" || true
