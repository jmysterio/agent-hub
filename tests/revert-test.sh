#!/usr/bin/env bash
# TEST ONLY: test for docs/requirements/features/revert-test.feature (the revert test).
# Justin's revert takes this file away again. Run from the repo root: bash tests/revert-test.sh
set -u

if grep -q "TEST ONLY" docs/revert-test.md 2>/dev/null; then
  echo "PASS: The test note is on the release branch after the merge"
else
  echo "FAIL: The test note is on the release branch after the merge"
  exit 1
fi
