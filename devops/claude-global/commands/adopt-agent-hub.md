---
description: Make this repo follow Agent Hub through a tiny shim (replaces /adopt-devops)
---

Make this repo follow Agent Hub. Agent Hub: `~/Documents/Repositories/agent-hub`. If it's not there, ask me where it is.

The shim is two things, and this command adds nothing else:
- `AGENT-HUB.md`: names the Agent Hub version this repo uses and links back to it.
- A `## Process` section in `CLAUDE.md` that points to Agent Hub (created if the repo has no `CLAUDE.md`).

Templates: `devops/shim/` in Agent Hub. Don't change any file before step 4.

## 1. Look before touching
- `git status`. If there's uncommitted work, stop and ask what to do with it. Never discard it.
- `git fetch --prune`. Make sure local `main` matches `origin/main`.
- In Agent Hub: `git fetch --tags`, so you see the newest version.
- If the repo already has `AGENT-HUB.md`, it already follows Agent Hub: say so and stop.
- If its `CLAUDE.md` already has a `## Process` section (a repo from `/adopt-devops`), moving it onto the shim is a story of its own: say so and stop.

## 2. Show me the plan
In three lines: the two files, the Agent Hub version (the newest `v...` tag in Agent Hub), and the branch. Wait for my OK.

## 3. Branch
- The repo has an open release branch: make `feature/adopt-agent-hub` from it. The pull request goes into that release branch.
- It has none (a new repo): cut `release/<today>` from `origin/main`. The pull request goes into `main`.

## 4. Add the shim (after my OK)
1. Run `bash ~/Documents/Repositories/agent-hub/devops/shim/adopt.sh .` from the repo root. It refuses if step 1 should have stopped you, or if Agent Hub has no version tag yet. Then tell me and stop.
2. `git status` must show only `AGENT-HUB.md` and `CLAUDE.md`. If anything else changed, stop and tell me.
3. Commit as `chore: follow Agent Hub <version>`, push with `-u`, and open the pull request (step 3 says where). Plain-English bullets first: what the two files do, and that a new Agent Hub version will open a one-line update pull request here.
4. Don't merge it. I review and merge it.

## 5. Hand off
Tell me the pull request link. Then ask me two yes/no questions, one at a time:
- **Update pull requests:** add this repo to `.github/agent-hub-repos.json` in Agent Hub (its own small change there, through Agent Hub's process)? Without it, new Agent Hub versions don't reach this repo.
- **Version tags:** add `.github/workflows/version-tag.yml` and `.github/scripts/next-version-tag.sh` from Agent Hub's `devops/template/` to this repo, as a separate pull request after the shim merges? With them, every release or hotfix merged into `main` gets a dated tag.

Known gap, tell me if it applies: the git-guard hook and `/start-session` still look for `DEVOPS.md`. A repo with only the shim and no `DEVOPS.md` isn't covered by them yet.
