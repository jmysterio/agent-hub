---
description: Start or resume a work session on the release/YYYY-MM-DD branch
---

Start a work session in this repo. If the repo has neither `AGENT-HUB.md` nor `DEVOPS.md`, say so, suggest `/adopt-agent-hub`, and stop.

This command is safe to run twice. Check the real repo state every time. Don't assume.

1. `git status`. If there's uncommitted work, show it and ask what to do. Never discard it.
2. `git fetch --prune`. If the repo has a `.githooks` folder and `git config core.hooksPath` isn't `.githooks`, set it.
3. Find release branches, local and remote: `git branch -a --list '*release/*'`. A branch counts as done if it's in `origin/main` (`git branch -a --merged origin/main`) or its PR is merged (`gh pr list --state merged --head <branch>`). Look for open PRs: `gh pr list --state open`. Delete done local branches with `git branch -D` only after confirming the PR is merged.
4. Pick the session branch:
   - **One unmerged release branch:** resume it, even if its date is old. A session is a body of work, not a calendar day.
   - **More than one:** list them, with what's in each, and ask me which one is active.
   - **None:** don't cut one yet. Release branches are cut to order: when a feature or fix needs building, cut `release/<today>` from `origin/main` and push it with `-u` (the release manager's job, `agents/release-manager.md` in Agent Hub).
5. If `origin/main` has commits the session branch doesn't (a hotfix, say), merge `origin/main` into it, run the tests, and push.
6. Report in five lines or fewer: the branch, the commits it has beyond main, open PRs, whether the live app is behind main (check the last line of `<live folder>/.deploy/history.log`; the folder is in `scripts/deploy.config.ps1`), and anything odd.

Then wait for me to say what to work on.
