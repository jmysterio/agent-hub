# Deploy settings for this app. Read by scripts/deploy.ps1.
# /adopt-devops fills these in. Changing this file is a sensitive change (see DEVOPS.md).

# GitHub repo to clone into the live folder.
$RepoUrl = ''   # e.g. 'https://github.com/you/your-app.git'

# Separate folder the live app runs from. Only ever holds main commits. Dev work never touches it.
$LiveDir = Join-Path $env:USERPROFILE 'Apps\your-app-live'

# Page that loads when the app is up. Use http://localhost, not the Tailscale https name.
$HealthUrl   = 'http://localhost:3000/'
$HealthTries = 20   # checks, 3 seconds apart (about 1 minute)

# Each step runs inside the live folder. Set a step to $null to skip it.
# The script stops if a command fails (non-zero exit code).

# Optional: runs before anything changes, e.g. a database backup into Documents\Input Data.
$PreDeploy = $null
# $PreDeploy = { & "$LiveDir\scripts\backup-db.ps1" }

$Install = $null
# $Install = { npm ci }

$Build = $null
# $Build = { npm run build }

# Stop the running app. It's fine if the app isn't running.
$Stop = $null

# Start the app IN THE BACKGROUND, so this script doesn't hang waiting on it. Never start a live app
# in a window: closing the window takes the app down. A Windows scheduled task has no window and comes
# back after a restart. The example below sets one up and fills in both $Stop and $Start.
$Start = $null

# --- Example: run the live app as a scheduled task named 'your-app' ---
# # It runs whether you're signed in or not, with no window and no password stored.
# # (With no password stored, the app can't use mapped network drives or passwords Windows saved for you.)
#
# # Step 1, once per laptop, in an administrator window (right-click PowerShell > Run as administrator).
# # First set $LiveDir to the same path as above.
# # Reached over Tailscale? In the same window, run this once too. Without it Tailscale disconnects
# # when you sign out of Windows, and your phone loses the app:
# #   tailscale set --unattended=true
# $loop = "while (`$true) { cmd /c 'npm run start >> `"$LiveDir.log`" 2>&1'; Start-Sleep 10 }"
# $code = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($loop))
# $action = New-ScheduledTaskAction -Execute 'powershell.exe' -WorkingDirectory $LiveDir -Argument "-NoProfile -EncodedCommand $code"
# $who = New-ScheduledTaskPrincipal -UserId "$env:USERDOMAIN\$env:USERNAME" -LogonType S4U -RunLevel Limited
# $when = New-ScheduledTaskTrigger -AtStartup
# # No time limit: without that line Windows stops the task after three days.
# # The restarts are for a task that can't start. An app that crashes is started again by the loop.
# $settings = New-ScheduledTaskSettingsSet -ExecutionTimeLimit ([TimeSpan]::Zero) -RestartCount 3 -RestartInterval (New-TimeSpan -Minutes 1) -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -StartWhenAvailable
# Register-ScheduledTask -TaskName 'your-app' -Action $action -Principal $who -Trigger $when -Settings $settings -Force
#
# # Step 2, in this file. Use the live app's own port. No administrator window needed.
# $Stop = {
#   Stop-ScheduledTask -TaskName 'your-app' -ErrorAction SilentlyContinue
#   # Stopping the task can leave the app itself running, so stop what still listens on its port.
#   $listening = { Get-NetTCPConnection -State Listen -LocalPort 3000 -ErrorAction SilentlyContinue }
#   & $listening | Select-Object -ExpandProperty OwningProcess -Unique |
#     ForEach-Object { Stop-Process -Id $_ -Force -ErrorAction SilentlyContinue }
#   for ($i = 0; $i -lt 10 -and (& $listening); $i++) { Start-Sleep -Seconds 1 }
#   if (& $listening) { throw 'Something still listens on port 3000.' }
# }
# $Start = { Start-ScheduledTask -TaskName 'your-app' }
# --- End of the example ---
