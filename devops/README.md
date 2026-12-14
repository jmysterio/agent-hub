# DevOps baseline for vibe coding

A free, lightweight CI/CD process for every app built with Claude Code. Slimmed down from the full architecture spec: solo-sized, no paid GitHub features.

| Folder | What it is | Where it goes |
|---|---|---|
| `template/` | Files copied into each app repo by `/adopt-devops` | Stays here. It's the master copy. |
| `claude-global/commands/` | `/adopt-devops`, `/start-session`, `/start-feature`, `/end-session`, `/deploy`, `/hotfix`, `/status` | `~/.claude/commands/` |
| `claude-global/hooks/` | `git-guard.sh`: blocks pushes to main, force pushes and `--no-verify` | `~/.claude/hooks/` + settings |
| `claude-global/claude-md-addition.md` | Two short sections for the global CLAUDE.md: DevOps baseline and Tools | Merged into `~/.claude/CLAUDE.md` |
| `claude-global/skills/` | Skills kept here as the master copy (`update-tools-list`) | `~/.claude/skills/` |
| `../tools.md` | Which tools load on their own, and when to use each | Read by Claude from Agent Hub |

How the process works: `template/DEVOPS.md`.

## What changed from the original spec

| Spec | Here | Why |
|---|---|---|
| GitHub branch protection | `git-guard.sh` hook + `.githooks/pre-push` | Protection is paid on private repos. Soft enforcement, free. |
| GitHub secret scanning | gitleaks in CI + pre-commit | GitHub's version is paid on private repos |
| Feature branch per feature | Feature branches for features I discuss with Claude and for parallel agents. Small fixes go straight on the release branch | Features get their own review; small stuff stays quick |
| Gherkin for everything | Gherkin for features. Small fixes skip it | Keeps "just build" for small stuff |
| Claude merges routine PRs | Claude merges a feature PR into the release branch only when you ask. You always merge the release PR into main | You review every release |
| `deploy.yml` in GitHub Actions | `scripts/deploy.ps1`, run by `/deploy` on the laptop | The live app runs on the laptop, not in the cloud |
| `docs/decisions/` ADRs | `decisions.md` | Already in use. One log, not two. |
| Multi-agent by default | Only when asked | Plan limits |
| `/complete-feature`, `/release`, `/reconcile-session`, `/review-architecture` | Folded into the other commands, or covered by `/ponytail-review` and superpowers | Fewer commands to remember |

## Install (one time)

**1. Review it.** This folder arrives in agent-hub through a PR. Read it there and merge when happy.

**2. Copy the global files** (PowerShell). Check for name clashes first:
```powershell
$kit = "$HOME\Documents\Repositories\agent-hub\devops\claude-global"
Get-ChildItem "$kit\commands" | Where-Object { Test-Path "$HOME\.claude\commands\$($_.Name)" }
```
If that prints anything, you already have a command with that name: rename one first. Then:
```powershell
New-Item -ItemType Directory -Force "$HOME\.claude\commands", "$HOME\.claude\hooks" | Out-Null
Copy-Item "$kit\commands\*.md" "$HOME\.claude\commands\"
Copy-Item "$kit\hooks\git-guard.sh" "$HOME\.claude\hooks\"
```

**3. Wire up the hook and CLAUDE.md.** In Claude Code, in agent-hub:
> Merge `devops/claude-global/hooks/settings-snippet.json` into my `~/.claude/settings.json` without removing any existing settings or hooks. Then add `devops/claude-global/claude-md-addition.md` to my global CLAUDE.md as its own section, without duplicating rules already there. Show me both diffs before saving.

**4. Test the hook** (Git Bash, in agent-hub). It should print `All git-guard tests passed.`:
```bash
bash devops/claude-global/hooks/test-git-guard.sh ~/.claude/hooks/git-guard.sh
```
Then restart Claude Code so it loads the hook.

**5. Optional, free:** install gitleaks for local secret scanning (`winget search gitleaks`, then install it). CI scans either way. Check `gh --version` works: `/deploy` uses it to check CI.

**6. First project.** Open fieldnotes-ai in Claude Code and run `/adopt-devops`.

**7. Install the tools** (once, and again when `tools.md` gets a new Global tool). Claude Code never looks in the Repositories folder, so a tool there doesn't load until it's installed.

First, a read-only check. In Claude Code on the laptop:
> List every folder in `C:\Users\jorda\Documents\Repositories`. For each, say whether it has SKILL.md files, a `.claude-plugin` folder or a `commands` folder. Then list what's in `~/.claude/skills`, `~/.claude/commands` and my installed plugins. Change nothing.

Then, in Claude Code in agent-hub:
> Install every tool that `tools.md` marks Global and isn't installed yet. If the repo ships a plugin, use `/plugin marketplace add` with its folder, then `/plugin install`. Otherwise link the folder that holds its `SKILL.md` into `~/.claude/skills/<name>` with a directory junction (`New-Item -ItemType Junction`), so a `git pull` in the repo updates it. Copy `devops/claude-global/skills/*` the same way. Show me the plan before changing anything, then update the Status column in `tools.md` on a branch.

Then restart Claude Code and ask it which skills it has. Kaizen keeps its own pinned copies of impeccable and ui-ux-pro-max in `.claude/skills`; leave them.

## Paths
`/adopt-devops` looks for the template at `~/Documents/Repositories/agent-hub/devops/template`. If your Documents folder is under OneDrive, change that line in `~/.claude/commands/adopt-devops.md`.

## Updating the baseline
Change files here through a PR. Repos that already adopted it don't update on their own: ask Claude in that repo to "compare with the DevOps template and bring over the changes".
