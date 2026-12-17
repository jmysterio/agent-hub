---
description: Make this repo follow Agent Hub through a tiny shim (replaces /adopt-devops)
---

Make this repo follow Agent Hub. Agent Hub: `~/Documents/Repositories/agent-hub`. If it's not there, ask me where it is.

The shim is two things, and this command adds nothing else:
- `AGENT-HUB.md`: names the Agent Hub version this repo uses and links back to it.
- A `## Process` section in `CLAUDE.md` that points to Agent Hub (created if the repo has no `CLAUDE.md`).

An older repo (one set up by `/adopt-devops`, with its own `## Process` section and a full `DEVOPS.md`) is **moved** instead: `devops/shim/move.sh` adds the shim, keeps the repo's own rules (the **What's different here** section of its `DEVOPS.md`), turns the rest of `DEVOPS.md` into a pointer to Agent Hub, updates old story status words, and adds the version-tag files if they're missing.

Templates: `devops/shim/` in Agent Hub. Don't change any file before step 4.

## 1. Look before touching
- First, the hold: Agent Hub's `priorities.md` on `main` must have an `Other repos: ready` line. It's a line only I add. Without it, say Agent Hub isn't released to other repos yet, change nothing and stop.
- `git status`. If there's uncommitted work, stop and ask what to do with it. Never discard it.
- `git fetch --prune`. Make sure local `main` matches `origin/main`.
- In Agent Hub: `git fetch --tags`, so you see the newest version.
- If the repo already has `AGENT-HUB.md`, it already follows Agent Hub: say so and stop.
- If its `CLAUDE.md` already has a `## Process` section (a repo from `/adopt-devops`), it's a move: run `bash ~/Documents/Repositories/agent-hub/devops/shim/move.sh plan .` from the repo root. It changes nothing. If it refuses, tell me why and stop.

## 2. Show me the plan
A new repo, in three lines: the two files, the Agent Hub version (the newest `v...` tag in Agent Hub), and the branch.
A move: what `move.sh plan` printed (every file, the Process section it replaces, the `DEVOPS.md` sections that go), plus the branch.
Wait for my OK.

## 3. Branch
- The repo has an open release branch: make `feature/adopt-agent-hub` from it. The pull request goes into that release branch.
- It has none (a new repo): cut `release/<today>` from `origin/main`. The pull request goes into `main`.

## 4. Add the shim (after my OK)
1. Run `bash ~/Documents/Repositories/agent-hub/devops/shim/adopt.sh .` from the repo root (a move: `bash ~/Documents/Repositories/agent-hub/devops/shim/move.sh apply .`). It refuses if step 1 should have stopped you, or if Agent Hub has no version tag yet. Then tell me and stop.
2. `git status` must show only `AGENT-HUB.md` and `CLAUDE.md` (a move: only the files the plan named, at most `AGENT-HUB.md`, `CLAUDE.md`, `DEVOPS.md`, `docs/requirements/stories.md`, `.github/workflows/version-tag.yml` and `.github/scripts/next-version-tag.sh`). If anything else changed, stop and tell me.
3. Commit as `chore: follow Agent Hub <version>` (a move: `chore: move onto Agent Hub <version>`), push with `-u`, and open the pull request (step 3 says where). Plain-English bullets first: what the files do, and that a new Agent Hub version will open a one-line update pull request here.
4. Don't merge it. I review and merge it.

## 5. Hand off
Tell me the pull request link. Then ask me two yes/no questions, one at a time:
- **Update pull requests:** add this repo to `.github/agent-hub-repos.json` in Agent Hub (its own small change there, through Agent Hub's process)? Without it, new Agent Hub versions don't reach this repo.
- **Version tags** (skip for a move, which already added them): add `.github/workflows/version-tag.yml` and `.github/scripts/next-version-tag.sh` from Agent Hub's `devops/template/` to this repo, as a separate pull request after the shim merges? With them, every release or hotfix merged into `main` gets a dated tag.

Known gap, tell me if it applies: the git-guard hook and `/start-session` still look for `DEVOPS.md`. A repo with only the shim and no `DEVOPS.md` isn't covered by them yet. A moved repo keeps its short `DEVOPS.md` at the root, so they still cover it.
