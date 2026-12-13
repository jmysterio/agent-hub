---
description: Quick read-only report on branches, PRs, CI and what's live
---

Report where this repo stands. Read only: change nothing.

Check:
- Current branch and `git status`.
- Active `release/...` branch, and how many commits it is ahead of and behind `origin/main`.
- Other branches (`feature/`, `hotfix/`) and whether they're merged.
- Open PRs: `gh pr list`.
- Latest CI run on the current branch and on main: `gh run list --limit 3`.
- `.feature` files still marked `# Status: draft`.
- Live app: the last line of `<live folder>/.deploy/history.log` (folder in `scripts/deploy.config.ps1`). Is live behind `main`?

Answer in a short list, eight lines at most. Put problems first. If something needs action, name the command to run (`/start-session`, `/end-session`, `/deploy`, `/hotfix`).
