---
description: Deploy the latest main to the live app on this laptop (after I merge the release PR)
---

Deploy what's on `main` to the live copy of the app on this laptop.

1. Check that the release PR is merged: `gh pr list --state merged --base main --limit 3`. If the latest work isn't merged, stop and tell me.
2. Run: `powershell -ExecutionPolicy Bypass -File scripts/deploy.ps1`
   The script checks CI on main, backs up if configured, updates the live folder, restarts the app and checks it loads. If the health check fails, it rolls back to the previous version on its own.
3. If the script stops before changing anything (CI still running, CI failed, live folder edited by hand), tell me why. Don't work around it.
   **It stops with steps for a new setting** (exit code 2): show me those steps word for word and wait. Never open, read, copy or edit a `.env`, never offer to, and never ask me for the value. When I say it's done, run the same command again with `-SettingsDone`. Never add `-SettingsDone` before I've said so.
4. On success:
   - Report the deployed commit, its message and the health check result in two lines.
   - Delete the local release branch with `git branch -d`. If it refuses, the branch has commits that aren't in `main`: stop and tell me instead of forcing it. GitHub deletes the remote branch if "auto-delete head branches" is on.
   - Switch back to `main` and pull, ready for the next `/start-session`.
5. If it's a phone app: follow the phone check rule in my global CLAUDE.md against the live URL. Write my test steps as Agent Hub's `guides/phone-apps.md` says (**Test steps for me**).
6. On failure: show the last 20 lines of output and what the rollback did. Then run the steps in `docs/recovery.md`. Don't retry the deploy in a loop.
