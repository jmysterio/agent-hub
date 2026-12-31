# update-my-pc.ps1: copies Agent Hub's global Claude Code files onto this PC.
#
# Run it from the agent-hub folder after each Agent Hub release:
#   powershell -ExecutionPolicy Bypass -File .\devops\claude-global\update-my-pc.ps1
#
# What it does, in order:
#   1. Copies every command in devops\claude-global\commands into ~\.claude\commands.
#   2. Copies the git-guard hook into ~\.claude\hooks.
#   3. Adds the git-guard hook to ~\.claude\settings.json if it isn't there yet, and sets it to
#      block the command if the guard itself crashes.
#   4. Brings the "DevOps baseline" and "Tools" sections of ~\.claude\CLAUDE.md in step.
#   5. Runs the git-guard test and reminds you to restart Claude Code.
#
# Safe by design:
#   - It only writes inside ~\.claude, and never deletes a file.
#   - A file that's already the same is left alone.
#   - Before it replaces your own text, it asks (y/n) and keeps the old file as <name>.bak-<date>.
#   - Skills aren't copied here: devops\README.md step 7 links them instead.
#
# Works in Windows PowerShell 5.1 and PowerShell 7.

param(
  # Your Claude Code folder. Tests point this at a throwaway folder.
  [string]$ClaudeHome = (Join-Path $HOME '.claude'),
  # Where Git Bash is, if it isn't found on its own.
  [string]$BashPath = ''
)

$ErrorActionPreference = 'Stop'

# The Agent Hub files sit next to this script.
$kit = $PSScriptRoot
$today = Get-Date -Format 'yyyy-MM-dd'
$utf8 = New-Object System.Text.UTF8Encoding $false   # UTF-8 without the invisible BOM mark
$changed = New-Object System.Collections.ArrayList   # what this run changed, for the summary

# --- Small helpers --------------------------------------------------------------------------

# Ask a yes/no question. Anything but y or yes counts as no.
function Ask-YesNo([string]$question) {
  $answer = Read-Host "$question (y/n)"
  return ($answer -match '^\s*y(es)?\s*$')
}

# The name for a backup copy: <file>.bak-<date>, or <file>.bak-<date>-2 if that's taken.
function Get-BackupPath([string]$path) {
  $base = "$path.bak-$today"
  $candidate = $base
  $n = 2
  while (Test-Path -LiteralPath $candidate) {
    $candidate = "$base-$n"
    $n++
  }
  return $candidate
}

# Keep a copy of a file before changing it. Prints where the copy went.
function Save-Backup([string]$path) {
  $backup = Get-BackupPath $path
  Copy-Item -LiteralPath $path -Destination $backup
  Write-Host "  Kept the old one as $(Split-Path -Leaf $backup)"
}

# Save text to a file as UTF-8 without a BOM (the same in PowerShell 5.1 and 7).
function Save-Text([string]$path, [string]$text) {
  [System.IO.File]::WriteAllText($path, $text, $utf8)
}

# True when two files hold exactly the same bytes.
function Test-SameFile([string]$a, [string]$b) {
  return (Get-FileHash -LiteralPath $a).Hash -eq (Get-FileHash -LiteralPath $b).Hash
}

# Copy one Agent Hub file into a folder under ~\.claude.
#   Not there yet -> copy it.
#   Already the same -> leave it alone.
#   Different -> name the clash, ask, keep a backup, then replace.
function Copy-KitFile([string]$source, [string]$folder) {
  $name = Split-Path -Leaf $source
  $label = "$folder/$name"
  $targetDir = Join-Path $ClaudeHome $folder
  $target = Join-Path $targetDir $name

  if (-not (Test-Path -LiteralPath $targetDir)) {
    New-Item -ItemType Directory -Path $targetDir | Out-Null
  }

  if (-not (Test-Path -LiteralPath $target)) {
    Copy-Item -LiteralPath $source -Destination $target
    Write-Host "Copied: $label"
    [void]$changed.Add("copied $label")
    return
  }

  if (Test-SameFile $source $target) {
    return
  }

  Write-Host "Clash: $label on this PC is different from Agent Hub's copy."
  if (Ask-YesNo "Replace $label with Agent Hub's copy? The old one is kept as $name.bak-$today") {
    Save-Backup $target
    Copy-Item -LiteralPath $source -Destination $target
    Write-Host "Replaced: $label"
    [void]$changed.Add("replaced $label")
  } else {
    Write-Host "Kept your $label (not replaced)."
  }
}

# --- 1 and 2: commands and the hook ---------------------------------------------------------

Write-Host "Updating $ClaudeHome from $kit"
Write-Host ""

if (-not (Test-Path -LiteralPath $ClaudeHome)) {
  New-Item -ItemType Directory -Path $ClaudeHome | Out-Null
}

foreach ($file in Get-ChildItem -LiteralPath (Join-Path $kit 'commands') -File) {
  Copy-KitFile $file.FullName 'commands'
}
Copy-KitFile (Join-Path $kit 'hooks/git-guard.sh') 'hooks'
Write-Host "Skills aren't copied: devops/README.md step 7 links them into ~/.claude/skills."

# --- 3: the hook in settings.json -----------------------------------------------------------

# Write settings.json, keeping a copy of the old one.
function Save-Settings([string]$path, $settings, [bool]$exists) {
  # Windows PowerShell 5.1 can write a list as {"value": [...], "Count": n}. This turns that quirk
  # off for this run only (it changes nothing on disk).
  if ($PSVersionTable.PSVersion.Major -lt 6) { Remove-TypeData System.Array -ErrorAction SilentlyContinue }
  if ($exists) { Save-Backup $path }
  Save-Text $path (($settings | ConvertTo-Json -Depth 100) + "`n")
}

# Adds the git-guard entry from settings-snippet.json only if no hook already runs git-guard.sh.
# If one does, it only gets "onFailure": without it, Claude Code runs the command when the guard
# crashes. A value the owner set is left alone ("continue" turns the blocking off).
# Every other setting is read in and written back as it was.
function Update-Settings {
  $settingsPath = Join-Path $ClaudeHome 'settings.json'
  $snippet = [System.IO.File]::ReadAllText((Join-Path $kit 'hooks/settings-snippet.json')) | ConvertFrom-Json
  $guardEntry = $snippet.hooks.PreToolUse[0]

  $exists = Test-Path -LiteralPath $settingsPath
  $text = ''
  if ($exists) { $text = [System.IO.File]::ReadAllText($settingsPath) }

  if ($text.Trim() -eq '') {
    $settings = New-Object PSObject
  } else {
    try {
      $settings = $text | ConvertFrom-Json
    } catch {
      Write-Host "settings.json isn't valid JSON, so it was left alone. Add the hook by hand (devops/README.md step 3)."
      return
    }
  }

  # Is git-guard.sh already in any PreToolUse hook?
  $preToolUse = @()
  if ($settings.PSObject.Properties['hooks'] -and $settings.hooks.PSObject.Properties['PreToolUse']) {
    $preToolUse = @($settings.hooks.PreToolUse | Where-Object { $null -ne $_ })
  }
  $found = $false
  $added = $false
  foreach ($entry in $preToolUse) {
    foreach ($hook in @($entry.hooks)) {
      if ($hook.command -like '*git-guard.sh*') {
        $found = $true
        if (-not $hook.PSObject.Properties['onFailure']) {
          $hook | Add-Member -NotePropertyName 'onFailure' -NotePropertyValue $guardEntry.hooks[0].onFailure
          $added = $true
        }
      }
    }
  }
  if ($found) {
    if ($added) {
      Save-Settings $settingsPath $settings $exists
      Write-Host "The git-guard hook in settings.json now blocks if it crashes (your other settings are kept)."
      [void]$changed.Add('set the hook to block if it crashes, in settings.json')
    }
    return
  }

  # Not there: add it, keeping everything else.
  if (-not $settings.PSObject.Properties['hooks']) {
    $settings | Add-Member -NotePropertyName 'hooks' -NotePropertyValue (New-Object PSObject)
  }
  $newList = @($preToolUse) + @($guardEntry)
  if ($settings.hooks.PSObject.Properties['PreToolUse']) {
    $settings.hooks.PreToolUse = $newList
  } else {
    $settings.hooks | Add-Member -NotePropertyName 'PreToolUse' -NotePropertyValue $newList
  }

  Save-Settings $settingsPath $settings $exists
  Write-Host "Added the git-guard hook to settings.json (your other settings are kept)."
  [void]$changed.Add('added the hook to settings.json')
}
Update-Settings

# --- 4: the two CLAUDE.md sections ----------------------------------------------------------

# Split text into lines, whatever line endings it uses.
function Split-Lines([string]$text) {
  return ,([regex]::Split($text, "\r?\n"))
}

# The pattern for a section heading: "## <title>", the whole heading, with or without a note in
# brackets after it, like "## Tools (all coding projects)". A longer heading that only starts
# with the title, like "## Tools and skills", is someone else's section and never matches.
# Only a level-2 heading ("##") counts: a "### Tools" subheading under a section of mine is mine.
function Get-HeadingPattern([string]$title) {
  return '^(##)\s+' + [regex]::Escape($title) + '(\s*\([^)]*\))?\s*$'
}

# True for a line that opens or closes a code block (``` or ~~~). Lines inside a code block
# aren't headings, even when they start with "#".
function Test-Fence([string]$line) {
  return ($line -match '^\s{0,3}(```|~~~)')
}

# Find a section in a list of lines.
# Returns @(start, end): the heading's line number and the line after the section ends
# (the next heading at the same level or higher, or the end). Returns $null if it isn't there.
function Find-Section($lines, [string]$title) {
  $pattern = Get-HeadingPattern $title
  $inCode = $false
  for ($i = 0; $i -lt $lines.Count; $i++) {
    if (Test-Fence $lines[$i]) { $inCode = -not $inCode; continue }
    if ((-not $inCode) -and $lines[$i] -match $pattern) {
      $level = $Matches[1].Length
      $end = $i + 1
      $inCode = $false
      while ($end -lt $lines.Count) {
        if (Test-Fence $lines[$end]) { $inCode = -not $inCode }
        elseif ((-not $inCode) -and $lines[$end] -match ('^#{1,' + $level + '}\s')) { break }
        $end++
      }
      return @($i, $end)
    }
  }
  return $null
}

# The lines of a section, without blank lines at its end.
function Get-SectionLines($lines, $where) {
  $last = $where[1] - 1
  while ($last -gt $where[0] -and $lines[$last].Trim() -eq '') { $last-- }
  return ,@($lines[$where[0]..$last])
}

# How many times a section's heading appears (outside code blocks).
function Count-Section($lines, [string]$title) {
  $pattern = Get-HeadingPattern $title
  $inCode = $false
  $count = 0
  foreach ($l in $lines) {
    if (Test-Fence $l) { $inCode = -not $inCode; continue }
    if ((-not $inCode) -and $l -match $pattern) { $count++ }
  }
  return $count
}

function Update-ClaudeMd {
  $mdPath = Join-Path $ClaudeHome 'CLAUDE.md'
  $addition = Split-Lines ([System.IO.File]::ReadAllText((Join-Path $kit 'claude-md-addition.md')))

  $exists = Test-Path -LiteralPath $mdPath
  $text = ''
  if ($exists) { $text = [System.IO.File]::ReadAllText($mdPath) }
  # Keep the file's own line endings.
  $newline = "`n"
  if ($text.Contains("`r`n")) { $newline = "`r`n" }
  $lines = New-Object System.Collections.ArrayList
  if ($text -ne '') { $lines.AddRange((Split-Lines $text)) }

  $anyChange = $false
  $preview = New-Object System.Collections.ArrayList

  foreach ($title in @('DevOps baseline', 'Tools')) {
    $newSection = Get-SectionLines $addition (Find-Section $addition $title)
    $where = Find-Section $lines $title

    if ($null -eq $where) {
      # Missing: add it at the end, after one blank line.
      $oldSection = @()
      while ($lines.Count -gt 0 -and $lines[$lines.Count - 1].Trim() -eq '') { $lines.RemoveAt($lines.Count - 1) }
      if ($lines.Count -gt 0) { [void]$lines.Add('') }
      foreach ($l in $newSection) { [void]$lines.Add($l) }
      [void]$lines.Add('')
    } else {
      $oldSection = Get-SectionLines $lines $where
      # Same text (ignoring spaces at line ends)? Then nothing to do.
      if ((($oldSection | ForEach-Object { $_.TrimEnd() }) -join "`n") -eq (($newSection | ForEach-Object { $_.TrimEnd() }) -join "`n")) {
        continue
      }
      if ((Count-Section $lines $title) -gt 1) {
        Write-Host "Note: CLAUDE.md has more than one '$title' section. Only the first is updated; remove the other by hand."
      }
      # Swap the old section's lines for the new ones. The blank lines after it stay.
      $lines.RemoveRange($where[0], $oldSection.Count)
      $lines.InsertRange($where[0], [string[]]$newSection)
    }

    $anyChange = $true
    [void]$preview.Add("--- Before: $title ---")
    if ($oldSection.Count -eq 0) { [void]$preview.Add('(not in CLAUDE.md yet: it goes at the end)') }
    foreach ($l in $oldSection) { [void]$preview.Add($l) }
    [void]$preview.Add("--- After: $title ---")
    foreach ($l in $newSection) { [void]$preview.Add($l) }
    [void]$preview.Add('')
  }

  if (-not $anyChange) { return }

  Write-Host ""
  Write-Host "CLAUDE.md: these sections differ from Agent Hub's (the rest of the file stays as it is):"
  foreach ($l in $preview) { Write-Host $l }
  if (-not (Ask-YesNo 'Save these changes to CLAUDE.md?')) {
    Write-Host "CLAUDE.md left as it was."
    return
  }
  # Keep the file's ending: one line break at the end.
  while ($lines.Count -gt 0 -and $lines[$lines.Count - 1].Trim() -eq '') { $lines.RemoveAt($lines.Count - 1) }
  if ($exists) { Save-Backup $mdPath }
  Save-Text $mdPath ((($lines.ToArray()) -join $newline) + $newline)
  Write-Host "Saved CLAUDE.md."
  [void]$changed.Add('updated CLAUDE.md')
}
Update-ClaudeMd

# --- 5: test the hook, then the summary -----------------------------------------------------

# Find Git Bash. Skips Windows' own bash.exe (that one is WSL, which can't read these paths).
function Find-Bash {
  if ($BashPath -ne '') {
    if (Test-Path -LiteralPath $BashPath) { return $BashPath }
    return $null
  }
  $places = @()
  if ($env:ProgramFiles) { $places += Join-Path $env:ProgramFiles 'Git\bin\bash.exe' }
  if (${env:ProgramFiles(x86)}) { $places += Join-Path ${env:ProgramFiles(x86)} 'Git\bin\bash.exe' }
  if ($env:LOCALAPPDATA) { $places += Join-Path $env:LOCALAPPDATA 'Programs\Git\bin\bash.exe' }
  $git = Get-Command git -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
  if ($git) { $places += Join-Path (Split-Path (Split-Path $git.Source)) 'bin\bash.exe' }
  foreach ($place in $places) {
    if (Test-Path -LiteralPath $place) { return $place }
  }
  foreach ($cmd in @(Get-Command bash -CommandType Application -ErrorAction SilentlyContinue)) {
    if ($cmd.Source -notlike '*\System32\*') { return $cmd.Source }
  }
  return $null
}

Write-Host ""
if ($changed.Count -eq 0) {
  Write-Host "Everything is up to date. Nothing was changed."
} else {
  Write-Host "Changed this run:"
  foreach ($item in $changed) { Write-Host "  - $item" }
}

Write-Host ""
Write-Host "Testing the git-guard hook..."
$bash = Find-Bash
$hookTest = (Join-Path $kit 'hooks/test-git-guard.sh') -replace '\\', '/'
$installedHook = (Join-Path $ClaudeHome 'hooks/git-guard.sh') -replace '\\', '/'
if ($null -eq $bash) {
  Write-Host "Git Bash not found, so the hook wasn't tested. In Git Bash, in the agent-hub folder, run:"
  Write-Host "  bash devops/claude-global/hooks/test-git-guard.sh ~/.claude/hooks/git-guard.sh"
  Write-Host "It should print: All git-guard tests passed."
} else {
  & $bash $hookTest $installedHook
  if ($LASTEXITCODE -ne 0) {
    Write-Host "The git-guard test failed (see above). Ask Claude in agent-hub to look at it."
  }
}

if ($changed.Count -gt 0) {
  Write-Host ""
  Write-Host "Restart Claude Code so it loads the new files."
}
