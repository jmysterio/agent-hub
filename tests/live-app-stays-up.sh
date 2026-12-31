#!/usr/bin/env bash
# Tests for the story docs/requirements/features/live-app-stays-up.feature (closing a window can't
# stop the live app). They read the scheduled task example in the deploy settings and the recovery
# guide. With PowerShell (pwsh) on the machine the example also runs against stand-in Windows
# commands, so a typo in it fails here and not on the owner's laptop.
# Run from the repo root: bash tests/live-app-stays-up.sh
set -u
failed=0
config=devops/template/scripts/deploy.config.ps1
recovery=devops/template/docs/recovery.md
pwsh="${PWSH:-$(command -v pwsh || true)}"
work="$(mktemp -d)"
trap 'rm -rf -- "${work:?}"' EXIT
result() { if [ "$2" -eq 0 ]; then echo "PASS: $1"; else echo "FAIL: $1"; failed=1; fi; }

# The example, without the "# " that keeps it from running.
sed -n '/^# --- Example: /,/^# --- End of the example/p' "$config" | sed -e '/^# ---/d' -e 's/^# \{0,1\}//' >"$work/example.ps1"
says() { grep -qE -- "$1" "$work/example.ps1" || { echo "    the example has no: $1"; return 1; }; }

# What the example really asks Windows for, from stand-ins that print what they were given.
if [ -n "$pwsh" ]; then
  cat >"$work/run.ps1" <<'PS'
param($Example)
$ErrorActionPreference = 'Stop'
$env:USERDOMAIN = 'PC'; $env:USERNAME = 'me'; $LiveDir = 'C:\Users\some one\Apps\app-live'
function New-ScheduledTaskAction($Execute, $Argument, $WorkingDirectory) {
  "action in $WorkingDirectory"
  $script:loop = [Text.Encoding]::Unicode.GetString([Convert]::FromBase64String(($Argument -split ' ')[-1]))
}
function New-ScheduledTaskPrincipal($UserId, $LogonType, $RunLevel) { $script:askedWho = "user=$UserId logon=$LogonType level=$RunLevel" }
function New-ScheduledTaskTrigger([switch]$AtStartup) { $script:askedWhen = "startup=$AtStartup" }
function New-ScheduledTaskSettingsSet($ExecutionTimeLimit, $RestartCount, $RestartInterval, [switch]$AllowStartIfOnBatteries, [switch]$DontStopIfGoingOnBatteries, [switch]$StartWhenAvailable) {
  $script:askedSet = "limit=$ExecutionTimeLimit restarts=$RestartCount every=$RestartInterval battery=$AllowStartIfOnBatteries/$DontStopIfGoingOnBatteries"
}
function Register-ScheduledTask($TaskName, $Action, $Principal, $Trigger, $Settings, [switch]$Force) { "registered $TaskName" }
. $Example
$askedWho; $askedWhen; $askedSet
$null = [scriptblock]::Create($loop)   # throws when the loop itself has a typo
"loop: $loop"
# Its stop step, as deploy.ps1 runs it: with errors set to stop everything. The app is on the port at
# the first look and gone by the time it's killed, as happens when stopping the task was enough.
$script:looks = 0
function Stop-ScheduledTask($TaskName) { }
function Get-NetTCPConnection($State, $LocalPort) { if ($script:looks++ -lt $script:busyFor) { [pscustomobject]@{ OwningProcess = 999999 } } }
function Start-Sleep($Seconds) { }
$script:busyFor = 2
try { & $Stop; 'stop step: went fine' } catch { "stop step: $_" }
$script:looks = 0; $script:busyFor = 1000
try { & $Stop; 'busy port: went on' } catch { "busy port: $_" }
PS
  "$pwsh" -NoProfile -File "$work/run.ps1" "$work/example.ps1" >"$work/ran.txt" 2>&1 || echo "it stopped with an error" >>"$work/ran.txt"
fi
asked() {
  [ -z "$pwsh" ] && return 0
  grep -qF -- "$1" "$work/ran.txt" || { echo "    run with stand-ins, the example didn't ask for: $1"; sed 's/^/      /' "$work/ran.txt"; return 1; }
}

the_example_runs_with_no_window() {
  local bad=0
  says 'LogonType S4U' || bad=1
  says 'AtStartup' || bad=1
  says 'Register-ScheduledTask' || bad=1
  if grep -qiE -- '-Password|Get-Credential' "$work/example.ps1"; then echo "    the example handles a password"; bad=1; fi
  says 'no password' || bad=1
  says "signed in or not" || bad=1
  # The step right above the lines that need it.
  says 'Step 1.*administrator window' || bad=1
  # Signed out, Tailscale drops the phone unless it runs unattended.
  says 'tailscale set --unattended=true' || bad=1
  asked 'user=PC\me logon=S4U' || bad=1
  asked 'registered your-app' || bad=1
  return "$bad"
}
the_example_keeps_the_app_up() {
  local bad=0
  says 'ExecutionTimeLimit \(\[TimeSpan\]::Zero\)' || bad=1
  says 'AllowStartIfOnBatteries' || bad=1
  says 'DontStopIfGoingOnBatteries' || bad=1
  says 'RestartCount [1-9]' || bad=1
  says 'while \(`?\$true\)' || bad=1
  asked 'limit=00:00:00 restarts=3 every=00:01:00 battery=True/True' || bad=1
  asked 'stop step: went fine' || bad=1
  asked 'busy port: Something still listens on port 3000' || bad=1
  # Windows only retries a task that couldn't start, so the task itself starts a crashed app again.
  asked 'loop: while ($true) { cmd /c '\''npm run start >> "C:\Users\some one\Apps\app-live.log" 2>&1'\''; Start-Sleep 10 }' || bad=1
  return "$bad"
}
recovery_covers_an_app_that_stopped() {
  local bad=0 text n last=0 word
  text="$(awk '/^## The app shows 502 or won.t load/ { on = 1; next } on && /^## / { exit } on' "$recovery")"
  [ -n "$text" ] || { echo "    $recovery has no section \"The app shows 502 or won't load\""; return 1; }
  # Check the task, start it, read the log: in that order, each with its command.
  for word in Get-ScheduledTaskInfo Start-ScheduledTask 'Get-Content .*\.log'; do
    n="$(grep -nE -- "$word" <<<"$text" | head -1 | cut -d: -f1)"
    if [ -z "$n" ]; then echo "    the section has no command: $word"; bad=1
    elif [ "$n" -le "$last" ]; then echo "    out of order: $word"; bad=1; fi
    last="${n:-$last}"
  done
  return "$bad"
}

the_example_runs_with_no_window; result "The example runs with no window" $?
the_example_keeps_the_app_up; result "The example keeps the app up" $?
recovery_covers_an_app_that_stopped; result "Recovery covers an app that stopped" $?
[ "$failed" = 0 ] || exit 1
[ -n "$pwsh" ] || { echo "NOT VERIFIED: no pwsh here, so the example was read but not run."; exit 3; }
