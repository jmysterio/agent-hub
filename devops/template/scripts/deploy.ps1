<#
.SYNOPSIS
  Deploys the latest main to the live folder on this laptop, or rolls back.

.DESCRIPTION
  1. Refuses to deploy a commit whose CI failed or is still running.
  2. Stops with steps for the owner (exit code 2) when the new version needs a setting the live one
     didn't. It reads names from scripts\required-settings.txt and never opens a .env.
  3. Runs the optional pre-deploy step (e.g. a database backup).
  4. Stops the app, checks out the commit, installs, builds, starts the app.
  5. Checks the health URL. If it fails, rolls back to the previous version on its own.
  6. Logs every deploy and rollback to <live folder>\.deploy\history.log.
  Settings live in scripts\deploy.config.ps1.

.EXAMPLE
  powershell -ExecutionPolicy Bypass -File scripts\deploy.ps1
.EXAMPLE
  powershell -ExecutionPolicy Bypass -File scripts\deploy.ps1 -Rollback
.EXAMPLE
  powershell -ExecutionPolicy Bypass -File scripts\deploy.ps1 -Check
#>
param(
  [switch]$Rollback,     # go back to the last good version
  [switch]$Check,        # check settings and tools, change nothing
  [switch]$SettingsDone, # the owner says the new settings are in the live .env
  [switch]$SkipCiCheck,  # deploy even if CI status can't be confirmed (use rarely)
  [switch]$Force         # deploy a version that was rolled back before (use rarely)
)

$ErrorActionPreference = 'Stop'

# ---------------------------------------------------------------- settings
$configPath = Join-Path $PSScriptRoot 'deploy.config.ps1'
if (-not (Test-Path $configPath)) { throw "Missing $configPath" }
. $configPath

$logDir  = Join-Path $LiveDir '.deploy'
$logFile = Join-Path $logDir 'history.log'
# There from the moment the folder is made until a version runs in it. The first deploy can
# stop for settings in between, and the next run must not take that folder for a running app.
$notLive = Join-Path $logDir 'not-live-yet'
# The names of the new settings the owner has been shown and that aren't live yet.
$shownFile = Join-Path $logDir 'settings-shown'

# ---------------------------------------------------------------- helpers
function Say([string]$Text) { Write-Host "[deploy] $Text" }

# Runs a native command and returns its output as one string.
# Windows PowerShell 5.1 turns stderr lines into errors when 'Stop' is set and 2>&1 is used,
# so this relaxes that inside the function only and checks the exit code instead.
function Invoke-Native([string]$Exe, [string[]]$Arguments) {
  $ErrorActionPreference = 'Continue'
  $out = (& $Exe @Arguments 2>&1) | ForEach-Object { "$_" }
  $code = $LASTEXITCODE
  $text = ($out -join "`n").Trim()
  if ($code -ne 0) { throw "$Exe $($Arguments -join ' ') failed: $text" }
  return $text
}

function Invoke-Git {
  return (Invoke-Native 'git' (@('-C', $LiveDir) + $args))
}

function Invoke-Step([string]$Name, $Block) {
  if ($null -eq $Block) { return }
  Say $Name
  Push-Location $LiveDir
  try {
    $global:LASTEXITCODE = 0
    & $Block | Out-Host   # Out-Host keeps command output out of function return values
    if ($LASTEXITCODE -ne 0) { throw "$Name failed (exit code $LASTEXITCODE)" }
  } finally {
    Pop-Location
  }
}

function Test-Health {
  for ($i = 1; $i -le $HealthTries; $i++) {
    try {
      $r = Invoke-WebRequest -Uri $HealthUrl -UseBasicParsing -TimeoutSec 5
      if ($r.StatusCode -ge 200 -and $r.StatusCode -lt 400) { return $true }
    } catch {
      # not up yet
    }
    Start-Sleep -Seconds 3
  }
  return $false
}

function Write-Log([string]$Action, [string]$Sha, [string]$Result) {
  if (-not (Test-Path $logDir)) { New-Item -ItemType Directory -Path $logDir | Out-Null }
  $line = '{0} | {1} | {2} | {3}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm'), $Action, $Sha, $Result
  Add-Content -Path $logFile -Value $line
  if ($Result -eq 'ok') { foreach ($f in $notLive, $shownFile) { if (Test-Path $f) { Remove-Item $f } } }
}

# Replays the log as a stack: a good deploy pushes its commit, a good rollback pops one.
# Returns the version a rollback should go to, plus the commits that were rolled back from.
function Read-History {
  $stack = New-Object System.Collections.ArrayList
  $rolledBack = @()
  if (Test-Path $logFile) {
    foreach ($l in @(Get-Content $logFile)) {
      $p = $l -split ' \| '
      if ($p.Count -lt 4 -or $p[3] -ne 'ok') { continue }
      if ($p[1] -eq 'deploy') { [void]$stack.Add($p[2]) }
      elseif ($p[1] -eq 'rollback' -and $stack.Count -gt 0) {
        $rolledBack += $stack[$stack.Count - 1]
        $stack.RemoveAt($stack.Count - 1)
      }
    }
  }
  $previous = $null
  if ($stack.Count -ge 2) { $previous = $stack[$stack.Count - 2] }
  return @{ Previous = $previous; RolledBack = $rolledBack }
}

function Assert-CiPassed([string]$Sha) {
  if ($SkipCiCheck) { Say 'Skipping CI check (-SkipCiCheck).'; return }
  if (-not (Get-Command gh -ErrorAction SilentlyContinue)) {
    throw "GitHub CLI (gh) not found, so CI can't be checked. Install it, or rerun with -SkipCiCheck."
  }
  Push-Location $LiveDir
  try {
    $json = Invoke-Native 'gh' @('run', 'list', '--commit', $Sha, '--json', 'name,status,conclusion')
  } finally {
    Pop-Location
  }
  # Windows PowerShell 5.1 returns a JSON array as one object, so unpack it by hand.
  $parsed = $json | ConvertFrom-Json
  $runs = @()
  foreach ($x in $parsed) { $runs += $x }
  if ($runs.Count -eq 0) {
    throw "No CI runs found for $Sha yet. Wait a minute and try again, or rerun with -SkipCiCheck."
  }
  foreach ($r in $runs) {
    if ($r.status -ne 'completed') { throw "CI '$($r.name)' is still running for $Sha. Try again when it finishes." }
    if (@('success', 'skipped', 'neutral') -notcontains $r.conclusion) {
      throw "CI '$($r.name)' ended '$($r.conclusion)' for $Sha. Not deploying. Fix it with /hotfix."
    }
  }
  Say "CI passed for $Sha."
}

# Reads scripts/required-settings.txt: one "NAME: what it's for" per line. Names only, never values,
# so a line that looks like it holds a value stops here without being repeated.
function Read-Settings([string[]]$Lines) {
  $n = 0
  foreach ($l in $Lines) {
    $n++
    $t = "$l".Trim().TrimStart([char]0xFEFF)   # Notepad may save the file with a hidden mark in front
    if (-not $t -or $t.StartsWith('#')) { continue }
    if ($t -notmatch '^([A-Za-z_][A-Za-z0-9_]*)\s*:\s*(\S.*)$') {
      throw "Line $n of scripts/required-settings.txt isn't 'NAME: what it is for'. Names only, never a value. Fix the list first."
    }
    [pscustomobject]@{ Name = $Matches[1]; For = $Matches[2] }
  }
}

# The settings list in one version of the app. No list there means the app needs none.
function Get-Settings([string]$Sha) {
  $path = 'scripts/required-settings.txt'
  if (-not (Invoke-Git ls-tree --name-only $Sha -- $path)) { return }
  Read-Settings ((Invoke-Git show "${Sha}:$path") -split "`n")
}

# The settings $Sha needs that the live version doesn't. An empty $LiveSha means nothing is live yet.
function Get-NewSettings([string]$Sha, [string]$LiveSha) {
  $wanted = @(Get-Settings $Sha)
  $have = @()
  # A bad line in the version that's already live can't be fixed any more, so it holds nothing up.
  if ($LiveSha) { try { $have = @(Get-Settings $LiveSha | ForEach-Object { $_.Name }) } catch { $have = @() } }
  return @($wanted | Where-Object { $have -notcontains $_.Name })
}

# The ones to stop for: all of them, or with -SettingsDone only those the owner was never shown
# (main can get another one while they follow the steps).
function Get-UnseenSettings($Settings) {
  if (-not $SettingsDone) { return $Settings }
  $shown = @()
  if (Test-Path $shownFile) { $shown = @(Get-Content $shownFile) }
  return @($Settings | Where-Object { $shown -notcontains $_.Name })
}

# Steps for the owner. Only the owner opens a .env, so this script names the file and never looks at it.
function Show-SettingsSteps($Settings) {
  $envFile = Join-Path $LiveDir '.env'
  Say 'Stopped: this version needs settings the live app may not have. The running app was not touched.'
  foreach ($s in $Settings) { Write-Host "  - $($s.Name): $($s.For)" }
  Write-Host ''
  Write-Host 'Steps for you. Nobody else opens this file, Claude included:'
  Write-Host '  1. Open VS Code, then File > New Window, so the file is not open next to Claude.'
  Write-Host '  2. In the new window: File > Open File, paste this path, and press Enter:'
  Write-Host "       $envFile"
  Write-Host '     If it says there is no such file: File > New Text File, then File > Save As with the same path.'
  Write-Host '  3. Add each line below, with your own value after the = sign. If the name is already there, leave that line.'
  foreach ($s in $Settings) { Write-Host "       $($s.Name)=<your value>" }
  Write-Host '  4. Save with Ctrl+S and close the file.'
  Write-Host "  5. Tell Claude it's done. Don't paste the value in the chat."
  Write-Host ''
  Write-Host 'Then the deploy runs again with -SettingsDone.'
  if (Test-Path $LiveDir) {
    if (-not (Test-Path $logDir)) { New-Item -ItemType Directory -Path $logDir | Out-Null }
    Add-Content -Path $shownFile -Value @($Settings | ForEach-Object { $_.Name })
  }
}

function Install-Version([string]$Sha) {
  Invoke-Step 'Stopping app' $Stop
  Say "Checking out $Sha"
  Invoke-Git checkout -q --detach $Sha | Out-Null
  Invoke-Step 'Installing' $Install
  Invoke-Step 'Building' $Build
  Invoke-Step 'Starting app' $Start
  Say "Health check: $HealthUrl"
  return (Test-Health)
}

# ---------------------------------------------------------------- check mode
if ($Check) {
  $problems = @()
  if (-not $RepoUrl)   { $problems += 'RepoUrl is empty in deploy.config.ps1' }
  if (-not $HealthUrl) { $problems += 'HealthUrl is empty' }
  if ($null -eq $Start) { $problems += 'Start is not set, so the app would never start' }
  if (-not (Get-Command git -ErrorAction SilentlyContinue)) { $problems += 'git not found' }
  if (-not (Get-Command gh  -ErrorAction SilentlyContinue)) { $problems += 'gh (GitHub CLI) not found: the CI check needs it' }
  if (Test-Path $LiveDir) { Say "Live folder exists: $LiveDir" } else { Say "Live folder will be created on first deploy: $LiveDir" }
  $new = @()
  try {
    if (Test-Path (Join-Path $LiveDir '.git')) {
      Invoke-Git fetch -q origin main | Out-Null   # reads GitHub; the live files stay as they are
      $live = Invoke-Git rev-parse HEAD
      if (Test-Path $notLive) { $live = '' }
      $new = @(Get-NewSettings (Invoke-Git rev-parse origin/main) $live)
    } else {
      $list = Join-Path $PSScriptRoot 'required-settings.txt'
      if (Test-Path $list) { $new = @(Read-Settings (Get-Content $list)) }
    }
  } catch {
    $problems += "$($_.Exception.Message)"
  }
  if ($problems.Count -gt 0) {
    $problems | ForEach-Object { Write-Host "  - $_" }
    exit 1
  }
  $new = @(Get-UnseenSettings $new)
  if ($new.Count -gt 0) { Show-SettingsSteps $new; exit 2 }
  Say 'Check passed. Nothing was changed.'
  exit 0
}

# ---------------------------------------------------------------- main
if (-not $RepoUrl) { throw 'RepoUrl is empty in deploy.config.ps1. Run with -Check.' }
if ($null -eq $Start) { throw 'Start is not set in deploy.config.ps1. Run with -Check.' }

if (-not (Test-Path (Join-Path $LiveDir '.git'))) {
  Say "Creating live folder: $LiveDir"
  Invoke-Native 'git' @('clone', '-q', $RepoUrl, $LiveDir) | Out-Null
  Add-Content -Path (Join-Path $LiveDir '.git\info\exclude') -Value '.deploy/'
  New-Item -ItemType File -Path $notLive -Force | Out-Null
}

# Only tracked files count: build output and installed packages are fine.
$dirty = Invoke-Git status --porcelain --untracked-files=no
if ($dirty) {
  throw "The live folder has local changes. Someone edited it by hand. See docs/recovery.md.`n$dirty"
}

$current = Invoke-Git rev-parse HEAD
if (Test-Path $notLive) { $current = '' }
$history = Read-History

if ($Rollback) {
  $target = $history.Previous
  if (-not $target) { throw 'No earlier good version in the deploy log to roll back to.' }
  $action = 'rollback'
} else {
  Invoke-Git fetch -q origin main | Out-Null
  $target = Invoke-Git rev-parse origin/main
  $action = 'deploy'
  if ($target -eq $current -and (Test-Health)) {
    Say "Already live and healthy at $target. Nothing to do."
    exit 0
  }
  if (($history.RolledBack -contains $target) -and -not $Force) {
    throw "$target was rolled back before. Fix it first (/hotfix), or rerun with -Force."
  }
  Assert-CiPassed $target
  # Before anything touches the running app. A rollback never gets here.
  $new = @(Get-UnseenSettings @(Get-NewSettings $target $current))
  if ($new.Count -gt 0) { Show-SettingsSteps $new; exit 2 }
}

$subject = Invoke-Git log -1 --format=%s $target
Say "$action -> $target ($subject)"

Invoke-Step 'Pre-deploy step' $PreDeploy

$ok = $false
try {
  $ok = Install-Version $target
} catch {
  Say "Failed: $($_.Exception.Message)"
}

if ($ok) {
  Write-Log $action $target 'ok'
  Say "Done. Live is $target ($subject)."
  exit 0
}

Write-Log $action $target 'failed'
Say 'Health check failed.'

if (-not $current) {
  Say 'No previous version to roll back to (first deploy). Fix forward. See docs/recovery.md.'
  exit 1
}

Say "Rolling back to $current"
$back = $false
try {
  $back = Install-Version $current
} catch {
  Say "Rollback failed: $($_.Exception.Message)"
}
if ($back) {
  Write-Log 'auto-rollback' $current 'ok'
  Say "Rolled back. Live is $current again. Deploy of $target failed."
} else {
  Write-Log 'auto-rollback' $current 'failed'
  Say 'Rollback also failed. The app may be down. See docs/recovery.md.'
}
exit 1
