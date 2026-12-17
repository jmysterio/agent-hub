---
description: Take Agent Hub back out of this repo (the reverse of /adopt-agent-hub)
---

Take Agent Hub out of this repo. Agent Hub: `~/Documents/Repositories/agent-hub`. If it's not there, ask me where it is.

This removes only what the Agent Hub setup added, and nothing else:
- `AGENT-HUB.md`.
- The `## Process` section in `CLAUDE.md`, and `CLAUDE.md` itself only when nothing else is left in it.
- `.github/workflows/version-tag.yml` and `.github/scripts/next-version-tag.sh`, when they still match Agent Hub's copies.

A file I changed by hand is listed, not removed, and I decide. Version tags and old commits stay: this is a new commit that removes files, not a rewrite of history, so Agent Hub can always go back in with `/adopt-agent-hub`. The script is `devops/shim/uninstall.sh` in Agent Hub. Don't change any file before step 4.

The hold on other repos ("Other repos: ready" in Agent Hub's `priorities.md`) doesn't stop this command, because it only takes Agent Hub out.

## 1. Look before touching
- `git status`. If there's uncommitted work, stop and ask me what to do with it. Never discard it, stash it or commit it for me.
- `git fetch --prune`. Make sure local `main` matches `origin/main`.
- Run `bash ~/Documents/Repositories/agent-hub/devops/shim/uninstall.sh plan .` from the repo root. It changes nothing. If it stops (no `AGENT-HUB.md`, set up the old way with `/adopt-devops`, or uncommitted work), tell me what it said and stop.

## 2. Show me the plan
Show me the script's plan as it printed it, plus the two pull requests this makes (one here, one in Agent Hub) and the branch (step 3). For each `ASK:` line, ask me one yes/no question, one at a time: remove it anyway, or keep it? A yes becomes `--also <path>` in step 4. Wait for my OK on the whole plan. Silence or "hmm" is not an OK.

## 3. Branch
- The repo has an open release branch: make `feature/uninstall-agent-hub` from it. The pull request goes into that release branch.
- It has none: cut `release/<today>` from `origin/main` and push it with `-u`, then make `feature/uninstall-agent-hub` from it. The pull request goes into `release/<today>`.

## 4. Take it out (after my OK)
1. On the new branch, run the `plan` again. If it says anything different from the plan I said OK to (the release branch can differ from where step 1 ran), show me the new plan and wait for my OK again.
2. Run `bash ~/Documents/Repositories/agent-hub/devops/shim/uninstall.sh apply .` from the repo root, with `--also <path>` for each `ASK:` item I said yes to.
3. `git status` must show only the files from the plan. If anything else changed, stop and tell me.
4. Commit as `chore: take Agent Hub out`, push with `-u`, and open the pull request with `gh pr create` into the release branch from section 3. Plain-English bullets first: what came out, what stayed (and why, for anything changed by hand), and that version tags and old commits are still there.
5. Don't merge it. I review and merge it, with a merge commit, never a squash.

## 5. Take the repo off Agent Hub's lists
In Agent Hub, through its own process (its `DEVOPS.md`): a `feature/unlist-<repo>` branch off its open release branch (Justin cuts one to order if none is open).
1. Run `bash devops/shim/uninstall.sh unlist . <owner>/<repo>` from Agent Hub's root. It needs `jq` (on Windows: `winget install jqlang.jq`) and stops, changing nothing, without it. It takes the repo off `.github/agent-hub-repos.json` (the update list), the `REPOS` list in `.github/scripts/project-check.sh` and Dan's project table in `agents/project-manager.md`. If it says the repo isn't on any of them, say so and skip the rest of this step.
2. `git status` must show only those files. Commit as `chore: take <repo> off Agent Hub's lists`, push with `-u`, and open the pull request with `gh pr create` into Agent Hub's release branch. It changes `.github/`, so it's on the sensitive list: label it `needs-approval` and `sensitive-change`, so Justin waits for me.
3. Don't merge it. I merge it.

## 6. Hand off
Tell me both pull request links, and that nothing merges until I merge it. Never push to `main`, never force-push and never use `--no-verify`.
