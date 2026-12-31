# Tests for the story docs/requirements/features/live-settings-check.feature (a deploy tells me which
# settings to add, and I add them). Each one runs the real deploy.ps1 on a throwaway repo and live
# folder, with a stand-in gh and a tiny web page as the app. Every value in here is made up.
# Run from the repo root: bash tests/live-settings-check.sh
$ErrorActionPreference = 'Stop'
$root = (Get-Location).Path
$template = Join-Path $root 'devops/template'
$work = (& mktemp -d)
$secret = 'made-up-secret-7Q2'
$script:failed = 0
$script:bad = @()
$pwsh = (Get-Process -Id $PID).Path

function Assert($What, [bool]$Ok) { if (-not $Ok) { $script:bad += $What } }
function Report($Name) {
  foreach ($b in $script:bad) { Write-Host "    not ok: $b" }
  if ($script:bad.Count) { Write-Host "FAIL: $Name"; $script:failed++; Write-Host ($script:out -replace '(?m)^', '      ') }
  else { Write-Host "PASS: $Name" }
  $script:bad = @()
}
function RunGit { $o = & git @args 2>&1; if ($LASTEXITCODE -ne 0) { throw "git $args : $o" }; return $o }

# The stand-in gh says CI passed. The page that answers the health check is up the whole time.
New-Item -ItemType Directory "$work/bin", "$work/page" | Out-Null
Set-Content "$work/bin/gh" "#!/bin/sh`necho '[{`"name`":`"CI`",`"status`":`"completed`",`"conclusion`":`"success`"}]'"
& chmod +x "$work/bin/gh"
$env:PATH = "$work/bin:$env:PATH"
$env:GIT_CONFIG_GLOBAL = "$work/gitconfig"
RunGit config --global user.name test; RunGit config --global user.email test@example.invalid; RunGit config --global init.defaultBranch main
$listener = [Net.Sockets.TcpListener]::new([Net.IPAddress]::Loopback, 0); $listener.Start(); $port = $listener.LocalEndpoint.Port; $listener.Stop()
$page = Start-Process python3 -ArgumentList '-m', 'http.server', $port, '--bind', '127.0.0.1', '--directory', "$work/page" -PassThru -RedirectStandardError "$work/page.log" -RedirectStandardOutput "$work/page.out"

# New-App <name>: an app's repo with the real deploy.ps1, and its settings. What it stops and starts is
# written down in app.log. Version 1 needs API_KEY.
function New-App($Name) {
  $script:app = "$work/$Name"; $script:live = "$work/$Name-live"; $script:log = "$work/$Name.log"
  New-Item -ItemType Directory "$app/scripts" | Out-Null
  New-Item -ItemType File $log | Out-Null
  RunGit init -q --bare "$app.git"; RunGit init -q $app
  Copy-Item "$template/scripts/deploy.ps1" "$app/scripts/"
  Set-Content "$app/scripts/deploy.config.ps1" @"
`$RepoUrl = '$app.git'
`$LiveDir = '$live'
`$HealthUrl = 'http://127.0.0.1:$port/'
`$HealthTries = 1
`$PreDeploy = { Add-Content '$log' 'backup' }
`$Install = `$null
`$Build = `$null
`$Stop = { Add-Content '$log' 'stop' }
`$Start = { Add-Content '$log' 'start' }
"@
  Set-Content "$app/.gitignore" '.env'
  Release 'one' "# what the app needs`n`nAPI_KEY: signs in to the weather service"
}
# Release <subject> <settings list>: a new version on main. No list means the file isn't there.
function Release($Subject, $List) {
  $file = "$app/scripts/required-settings.txt"
  if ($List) { Set-Content $file $List } elseif (Test-Path $file) { Remove-Item $file }
  Set-Content "$app/version.txt" $Subject
  RunGit -C $app add -A; RunGit -C $app commit -q -m $Subject; RunGit -C $app push -q "$app.git" HEAD:main
}
# Deploy <options>: runs the real script. What it printed goes to $out, its exit code to $code.
function Deploy {
  $script:out = (& timeout 60 $pwsh -NoProfile -File "$app/scripts/deploy.ps1" @args 2>&1 | ForEach-Object { "$_" }) -join "`n"
  $script:code = $LASTEXITCODE
}
# DeployAsOwner: the deploy stops, the owner follows the steps, and it runs again.
function DeployAsOwner { Deploy; Deploy -SettingsDone }
function AppLog { return ((Get-Content $log) -join ' ') }
function LiveVersion { return (Get-Content "$live/version.txt") }
# Watch-Env: the live .env becomes a pipe that a stand-in keeps a made-up secret ready in. Whoever opens
# it to read gets the secret, and leaves the file "opened" behind. It works as root too.
function Watch-Env {
  if (Test-Path "$live/.env") { Remove-Item "$live/.env" }
  & mkfifo "$live/.env"
  $script:watch = Start-Process bash -ArgumentList '-c', "`"echo API_KEY=$secret > '$live/.env'; touch '$app.opened'`"" -PassThru
}
function Env-Opened { Start-Sleep -Milliseconds 200; return (Test-Path "$app.opened") }

try {
  # ------------------------------------------------------------------
  New-App 'new-setting'; DeployAsOwner
  Assert "version one is live: $code" ($code -eq 0 -and (LiveVersion) -eq 'one')
  Release 'two' "API_KEY: signs in to the weather service`nPHOTO_DIR: the folder the photos are saved in"
  foreach ($options in @(@(), @('-Check'))) {
    Set-Content $log ''
    Deploy @options
    $how = "deploy $options"
    Assert "$how stops (exit 2, got $code)" ($code -eq 2)
    Assert "$how left the running app alone: $(AppLog)" ((AppLog).Trim() -eq '' -and (LiveVersion) -eq 'one')
    Assert "$how names the setting and what it's for" ($out -match 'PHOTO_DIR.*the folder the photos are saved in')
    Assert "$how doesn't ask for one that's already live" ($out -notmatch 'API_KEY')
    $at = -1
    foreach ($step in 'VS Code', 'File > Open File', (Join-Path $live '.env'), 'PHOTO_DIR=<', 'Save', 'Tell Claude') {
      $next = $out.IndexOf($step, $at + 1)
      Assert "$how has the step, in order: $step" ($next -gt $at)
      if ($next -gt $at) { $at = $next }
    }
    Assert "$how numbers its steps" ($out -match '1\. ' -and $out -match '4\. ')
  }
  Report 'A new setting stops the deploy with steps'

  # ------------------------------------------------------------------
  Set-Content $log ''
  Deploy -SettingsDone
  Assert "it deploys (exit $code)" ($code -eq 0 -and (LiveVersion) -eq 'two')
  Assert "the app was restarted: $(AppLog)" ((AppLog).Trim() -eq 'backup stop start')
  Release 'three' "API_KEY: signs in to the weather service`nPHOTO_DIR: the folder the photos are saved in"
  Deploy
  Assert "with no new names it doesn't ask (exit $code)" ($code -eq 0 -and (LiveVersion) -eq 'three' -and $out -notmatch 'VS Code')
  Release 'four' $null
  Deploy
  Assert "an app with no list is never asked (exit $code)" ($code -eq 0 -and (LiveVersion) -eq 'four')
  # Main gained one more name after I was shown the steps: "done" doesn't cover a name I never saw.
  Release 'five' 'MAP_KEY: draws the map'; Deploy
  Release 'six' "MAP_KEY: draws the map`nHOME_WORD: the word that opens the app"
  Deploy -SettingsDone
  Assert "a name I wasn't shown stops it again ($code)" ($code -eq 2 -and (LiveVersion) -eq 'four' -and $out -match 'HOME_WORD' -and $out -notmatch 'MAP_KEY')
  Deploy -SettingsDone
  Assert "and then it deploys ($code)" ($code -eq 0 -and (LiveVersion) -eq 'six')
  Report "I say it's done and the deploy carries on"

  # ------------------------------------------------------------------
  New-App 'never-opened'; DeployAsOwner
  Watch-Env
  $all = ''
  Release 'two' "API_KEY: signs in`nPHOTO_DIR: photos"
  Deploy -Check;        $all += $out; Assert "the check stops ($code)" ($code -eq 2)
  Deploy;               $all += $out; Assert "the deploy stops ($code)" ($code -eq 2)
  Deploy -SettingsDone; $all += $out; Assert "the full deploy works ($code)" ($code -eq 0)
  Deploy -Rollback;     $all += $out; Assert "the rollback works ($code)" ($code -eq 0 -and (LiveVersion) -eq 'one')
  Assert 'nothing opened the .env' (-not (Env-Opened))
  $logs = (Get-ChildItem "$live/.deploy", $log -Recurse -File | Get-Content) -join "`n"
  Assert 'the secret is in no output and no log' (-not ($all + $logs).Contains($secret))
  # The trap itself works: reading the file does set it off.
  $read = & timeout 5 cat "$live/.env"
  Assert 'the test would notice a read' ($read -match $secret -and (Env-Opened))
  # A list saved with the invisible mark some Windows editors put first is still read.
  Release 'marked' "`u{FEFF}NEW_KEY: something new"
  Deploy -Check
  Assert "a list with a byte order mark is read ($code)" ($code -eq 2 -and $out -match 'NEW_KEY')
  # A value typed into the list by mistake isn't repeated either.
  Release 'three' "API_KEY=$secret"
  Deploy
  Assert "a value in the list stops the deploy ($code)" ($code -ne 0 -and $out -match 'required-settings.txt')
  Assert 'and is not printed' (-not $out.Contains($secret))
  Report 'Nothing opens the .env'

  # ------------------------------------------------------------------
  New-App 'first'
  Release 'one again' "API_KEY: signs in`nPHOTO_DIR: photos"
  Deploy -Check
  Assert "the check shows the steps and makes no folder ($code)" ($code -eq 2 -and $out -match 'API_KEY' -and $out -match 'PHOTO_DIR' -and -not (Test-Path $live))
  # Twice: asking again before I've said it's done must not slip through as "already live".
  foreach ($n in 1, 2) {
    Deploy
    Assert "deploy $n stops ($code)" ($code -eq 2)
    Assert "deploy $n made the folder" (Test-Path "$live/version.txt")
    Assert "deploy $n shows every name" ($out -match 'API_KEY' -and $out -match 'PHOTO_DIR')
    Assert "deploy $n didn't start the app: $(AppLog)" ((AppLog) -eq '')
  }
  # Main moved on before I got to it: still every name, not only the newest.
  Release 'two' "API_KEY: signs in`nPHOTO_DIR: photos`nHOME_WORD: the word that opens the app"
  Deploy
  Assert "after a newer version it still shows every name ($code)" ($code -eq 2 -and $out -match 'API_KEY' -and $out -match 'HOME_WORD')
  # A first deploy that fails its health check still leaves nothing live, so it's all asked again.
  Add-Content "$app/scripts/deploy.config.ps1" "`$HealthUrl = 'http://127.0.0.1:9/'"
  Deploy -SettingsDone
  Assert "a failed first deploy says so ($code)" ($code -eq 1 -and $out -match 'No previous version')
  Add-Content "$app/scripts/deploy.config.ps1" "`$HealthUrl = 'http://127.0.0.1:$port/'"
  Deploy -Check
  Assert "and every name is shown again ($code)" ($code -eq 2 -and $out -match 'API_KEY' -and $out -match 'PHOTO_DIR')
  Deploy -SettingsDone
  Assert "then it starts ($code): $(AppLog)" ($code -eq 0 -and (AppLog) -match 'start')
  Report 'The first deploy'

  # ------------------------------------------------------------------
  New-App 'rollback'; DeployAsOwner
  Release 'two' "API_KEY: signs in`nPHOTO_DIR: photos"; DeployAsOwner
  Deploy -Rollback
  Assert "it rolls back ($code)" ($code -eq 0 -and (LiveVersion) -eq 'one')
  Assert "it asks nothing" ($out -notmatch 'VS Code|PHOTO_DIR')
  # The other way round: the older version needed a name the live one dropped.
  New-App 'rollback-dropped'; DeployAsOwner
  Release 'two' $null; Deploy; Deploy -Rollback
  Assert "nor when the older version needs a name the live one doesn't ($code)" ($code -eq 0 -and $out -notmatch 'VS Code')
  # A live folder someone made by hand, with no deploy log yet, still has a version to go back to.
  New-App 'by-hand'; RunGit clone -q "$app.git" $live
  Release 'two' "API_KEY: signs in`nPHOTO_DIR: photos"; Deploy
  Assert "a hand-made live folder is asked only for the new name ($code)" ($code -eq 2 -and $out -match 'PHOTO_DIR' -and $out -notmatch 'API_KEY')
  Add-Content "$app/scripts/deploy.config.ps1" "`$HealthUrl = 'http://127.0.0.1:9/'"
  Deploy -SettingsDone
  Assert "and a failed deploy goes back to it ($code)" ($code -eq 1 -and (LiveVersion) -eq 'one')
  Report 'A rollback is never held up'

  # ------------------------------------------------------------------
  $out = ''
  $pr = Get-Content "$template/.github/PULL_REQUEST_TEMPLATE.md" -Raw
  $line = ($pr -split "`n" | Where-Object { $_ -match 'New settings' }) -join ' '
  foreach ($w in 'name', "what it's for", 'required', "how the app says it's missing") { Assert "the New settings line asks for: $w" ($line.Contains($w)) }
  $guide = Get-Content "$template/docs/recovery.md" -Raw
  $section = [regex]::Match($guide, '(?ms)^## Changed a setting\r?\n(.*?)(?=^## |\z)').Groups[1].Value
  foreach ($w in 'VS Code', 'File > Open File', '<your repo folder>\.env', '<live folder>\.env', 'Save', '& $Stop', '& $Start', 'only when it starts', 'Claude never opens') { Assert "Changed a setting says: $w" ($section.Contains($w)) }
  Assert 'the template has the list, with no names in it' ((Test-Path "$template/scripts/required-settings.txt") -and -not (Get-Content "$template/scripts/required-settings.txt" | Where-Object { $_ -and $_ -notmatch '^#' }))
  $command = Get-Content "$root/devops/claude-global/commands/deploy.md" -Raw
  foreach ($w in '-SettingsDone', 'word for word', 'Never open') { Assert "/deploy says: $w" ($command.Contains($w)) }
  Report 'A new setting is announced in its pull request'
} finally {
  foreach ($p in $page, $script:watch) { if ($p -and -not $p.HasExited) { $p.Kill() } }
  if ($work -and $work.StartsWith('/tmp/')) { Remove-Item -Recurse -Force $work }
}
if ($script:failed) { exit 1 }
Write-Host 'All live settings tests passed.'
