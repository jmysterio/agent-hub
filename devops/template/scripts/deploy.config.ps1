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
# $Stop = { Stop-ScheduledTask -TaskName 'your-app' -ErrorAction SilentlyContinue }

# Start the app IN THE BACKGROUND, so this script doesn't hang waiting on it.
# A Windows scheduled task is the easiest to stop and start again. Start-Process works,
# but then $Stop has to find the process to kill it.
$Start = $null
# $Start = { Start-ScheduledTask -TaskName 'your-app' }
