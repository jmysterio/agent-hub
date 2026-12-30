#!/usr/bin/env bash
# Runs tests/live-settings-check.ps1, the tests of docs/requirements/features/live-settings-check.feature
# (a deploy tells me which settings to add). This wrapper is what CI and Hyma's test run pick up: they
# run the .sh and .py files in tests/.
# Run from the repo root: bash tests/live-settings-check.sh
# pwsh is PowerShell 7. Set PWSH=/path/to/pwsh if it isn't on the PATH.
set -u
pwsh="${PWSH:-$(command -v pwsh || true)}"
[ -n "$pwsh" ] || { echo "NOT VERIFIED: no pwsh here, so the deploy script couldn't run."; exit 3; }
export POWERSHELL_TELEMETRY_OPTOUT=1 POWERSHELL_UPDATECHECK=Off # nothing here goes online
exec "$pwsh" -NoProfile -File tests/live-settings-check.ps1
