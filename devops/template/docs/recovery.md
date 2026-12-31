# Recovery

What to do when something breaks. Claude follows these steps and asks before anything that can lose data.

## The live app broke after a deploy
1. `deploy.ps1` already rolls back on its own if the health check fails. Check `<live folder>/.deploy/history.log`.
2. If it passed the health check but is still broken:
   `powershell -ExecutionPolicy Bypass -File scripts/deploy.ps1 -Rollback`
   This puts the live folder back on the last good version.
3. Then fix forward with `/hotfix`. The next `/deploy` puts the live folder back on `main`.

## The app shows 502 or won't load
For an app that runs as a scheduled task (the example in `scripts/deploy.config.ps1`). Use the task's name for `your-app`.
1. **Check the task.** `State` should say Running:
   `Get-ScheduledTask -TaskName 'your-app' | Select-Object State; Get-ScheduledTaskInfo -TaskName 'your-app'`
2. **Start it** if it isn't running, then load the page again:
   `Start-ScheduledTask -TaskName 'your-app'`
3. **Read the log** if the page still won't load. The app's last lines say why it stopped:
   `Get-Content '<live folder>.log' -Tail 50`
4. If the page loads on the laptop (the health address in `scripts/deploy.config.ps1`) but not on the phone, the app is fine: check Tailscale on both.
   If it fails only while you're signed out of Windows, turn on Tailscale's unattended mode, in an administrator window:
   `tailscale set --unattended=true`

If there's no such task, the app was started in a window and went down with it. Set up the task from the example.

## Deploy stopped before doing anything
| Message | Meaning | Fix |
|---|---|---|
| CI still running | The merge commit is still being checked | Wait a minute, run `/deploy` again |
| CI failed on main | Main is broken | `/hotfix`, don't deploy |
| Live folder has local changes | Someone edited the live copy by hand | Look at `git -C <live folder> status`, save anything needed, then `git -C <live folder> checkout -- .` (ask first) |

## Changed a setting
Only you open a `.env`. Claude never opens one, and never needs the value.
1. Open VS Code, then **File > New Window**, so the file isn't open next to Claude.
2. **File > Open File**, and paste the path:
   - the dev copy: `<your repo folder>\.env`
   - the live app: `<live folder>\.env` (the live folder is `$LiveDir` in `scripts/deploy.config.ps1`)
3. Add or change the line, `NAME=your value`. **Save** with Ctrl+S and close the file.
4. Restart the app, because an app reads its settings only when it starts. Dev: stop it and start it again. Live, from the repo folder:
   `powershell -ExecutionPolicy Bypass -Command '. .\scripts\deploy.config.ps1; cd $LiveDir; & $Stop; & $Start'`
5. If a setting is missing, the app says so itself, by name.

## Database
- Before a schema change, take a backup (set `$PreDeploy` in `scripts/deploy.config.ps1` to do it on every deploy).
- Restore: stop the app, restore the latest backup from `Documents\Input Data`, start the app, run the health check. App-specific steps: TODO in `ARCHITECTURE.md`.
- Rolling back the code doesn't roll back the database. If a deploy ran a migration, check the old code still works with the new schema before rolling back. If not, restore the backup taken before the deploy.

## Git trouble
| Problem | Fix |
|---|---|
| Bad commit on the release branch, already pushed | `git revert <sha>`. Never force-push. |
| Bad commit, not pushed yet | `git reset --soft HEAD~1` keeps the changes, then fix and commit again |
| Committed a secret | Treat the key as leaked: revoke and replace it first. Then remove it from the code. Rewriting history isn't enough once it's pushed. |
| Working folder is a mess | `git stash -u` first, so nothing is lost. If still stuck, clone fresh next to it and copy over anything unpushed. Never delete the old folder until the new one is checked. |
| Old release or feature branches lying around | `/status` lists them. Ask before deleting any branch with unmerged commits. |

## CI failing
1. Read the failed step: `gh run view --log-failed`.
2. Reproduce locally with the same command.
3. Fix the cause. Don't skip or delete the check.
