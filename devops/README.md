# DevOps baseline for vibe coding

A free, lightweight CI/CD process for every app built with Claude Code. Slimmed down from the full architecture spec: solo-sized, no paid GitHub features.

| Folder | What it is | Where it goes |
|---|---|---|
| `template/` | Files copied into each app repo by `/adopt-devops` | Stays here. It's the master copy. |
| `shim/` | The Agent Hub shim that `/adopt-agent-hub` adds to a repo: `AGENT-HUB.md` and a Process section for its `CLAUDE.md` | Stays here. It's the master copy. |
| `claude-global/commands/` | `/adopt-agent-hub` (replaces `/adopt-devops`), `/uninstall-agent-hub` (takes Agent Hub back out), `/start-session`, `/start-feature`, `/end-session`, `/deploy`, `/hotfix`, `/status` | `~/.claude/commands/` |
| `claude-global/hooks/` | `git-guard.sh`: blocks pushes to main, force pushes and `--no-verify` | `~/.claude/hooks/` + settings |
| `claude-global/claude-md-addition.md` | Two short sections for the global CLAUDE.md: DevOps baseline and Tools | Merged into `~/.claude/CLAUDE.md` |
| `claude-global/skills/` | Skills kept here as the master copy (`update-tools-list`, `training-video`, `phone-check`) | `~/.claude/skills/` |
| `../tools.md` | Which tools load on their own, and when to use each | Read by Claude from Agent Hub |

How the process works: `template/DEVOPS.md`.

## What changed from the original spec

| Spec | Here | Why |
|---|---|---|
| GitHub branch protection | `git-guard.sh` hook + `.githooks/pre-push` | Protection is paid on private repos. Soft enforcement, free. |
| GitHub secret scanning | gitleaks in CI + pre-commit | GitHub's version is paid on private repos |
| Feature branch per feature | Feature branches for features I discuss with Claude and for parallel agents. Small fixes go straight on the release branch | Features get their own review; small stuff stays quick |
| Gherkin for everything | Gherkin for features. Small fixes skip it | Keeps "just build" for small stuff |
| Claude merges routine PRs | The release manager (Claude) merges a feature PR into the release branch once every check passes, with a merge commit. GitHub's auto-merge stays off. Visual and sensitive changes wait for you. You always merge the release PR into main | You review every release |
| `deploy.yml` in GitHub Actions | `scripts/deploy.ps1`, run by `/deploy` on the laptop | The live app runs on the laptop, not in the cloud |
| `docs/decisions/` ADRs | `decisions.md` | Already in use. One log, not two. |
| Multi-agent by default | Only when asked | Plan limits |
| `/complete-feature`, `/release`, `/reconcile-session`, `/review-architecture` | Folded into the other commands, or covered by `/ponytail-review` and superpowers | Fewer commands to remember |

## Install (one time)

**1. Review it.** This folder arrives in agent-hub through a PR. Read it there and merge when happy.

**2. Run the update script** (PowerShell, in the agent-hub folder). Run it again after every Agent Hub release:
```powershell
powershell -ExecutionPolicy Bypass -File .\devops\claude-global\update-my-pc.ps1
```
It copies the commands and the git-guard hook into `~/.claude`, adds the hook to `~/.claude/settings.json` if it's missing, sets it to block the command if the guard itself crashes (see below), and brings the DevOps baseline and Tools sections of your global CLAUDE.md in step. It asks (y/n) before it replaces anything of yours and keeps the old file as `<name>.bak-<date>`. It never deletes a file, and leaves a file that's already the same alone. Then it runs the git-guard test (it should print `All git-guard tests passed.`) and reminds you to restart Claude Code. Skills aren't copied: step 7 links them.

**If the guard itself breaks,** it stops every Bash and PowerShell command Claude runs. That's on purpose, and needs Claude Code 2.1.295 or later (`claude --version`). To work until it's fixed, open `~/.claude/settings.json` yourself, take out the git-guard hook (the whole `Bash|PowerShell` entry that runs `git-guard.sh`), and restart Claude Code. Nothing guards your pushes on the laptop until you run the update script again, which puts the hook back.

**3. By hand, only if the script can't run.** Copy the global files (PowerShell). Check for name clashes first:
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

Wire up the hook and CLAUDE.md. In Claude Code, in agent-hub:
> Merge `devops/claude-global/hooks/settings-snippet.json` into my `~/.claude/settings.json` without removing any existing settings or hooks. Then add `devops/claude-global/claude-md-addition.md` to my global CLAUDE.md as its own section, without duplicating rules already there. Show me both diffs before saving.

**4. By hand: test the hook** (after step 3; Git Bash, in agent-hub). It should print `All git-guard tests passed.`:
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

## Release gate settings (once per repo, on GitHub)

The release gate (`template/.github/workflows/release-gate.yml`) merges feature PRs into the release branch with a merge commit. Four settings help it, and only you can change them:

1. **Merge commits only.** Repo → **Settings** → **General** → **Pull Requests**: keep **Allow merge commits** ticked, and untick **Allow squash merging** and **Allow rebase merging**. Then nobody, Claude or you, can squash by mistake.
2. **Let it open the release PR.** Repo → **Settings** → **Actions** → **General** → **Workflow permissions**: tick **Allow GitHub Actions to create and approve pull requests**. The gate only creates and edits the release PR into `main`. It never approves or merges it.
3. **Let it read security alerts** (only if the gate says it can't). Make a fine-grained token at GitHub → **Settings** → **Developer settings** → **Fine-grained tokens**, for this repo only, with **Dependabot alerts: Read-only** and nothing else. Save it as the repo secret `RELEASE_GATE_ALERTS_TOKEN` (repo → **Settings** → **Secrets and variables** → **Actions**). Without it, the gate never merges, because it can't rule out an open alert.
4. **Delete merged branches.** Repo → **Settings** → **General** → **Pull Requests**: tick **Automatically delete head branches**. It covers the pull requests you merge; the gate deletes the branch after its own merges. First protect any branch that stays open for good (in Agent Hub, `priorities`), or GitHub deletes it at its next merge.

## Hyma's secret (once, in Agent Hub, on GitHub)

`.github/workflows/qa-check.yml` runs Hyma with the secret `CLAUDE_CODE_OAUTH_TOKEN`. Saved as a repo secret, any pushed branch's workflow can ask for it. In an environment named `claude`, only `main` can. The workflow works with either, so do this after the release that adds the environment to it is on `main`:

1. On my PC, run `claude setup-token` and copy the token it prints. (GitHub never shows the old one again.)
2. Agent Hub → **Settings** → **Environments**. Open `claude`, or choose **New environment** and name it `claude`.
3. Under **Deployment branches and tags**, choose **Selected branches and tags**, then **Add deployment branch or tag rule**, and type `main`.
4. Under **Environment secrets**, add `CLAUDE_CODE_OAUTH_TOKEN` with the new token.
5. **Settings** → **Secrets and variables** → **Actions**: delete the old `CLAUDE_CODE_OAUTH_TOKEN` under **Repository secrets**. Until it's gone, nothing is locked.
6. On claude.ai, revoke the old token in my account's settings if it's listed there. Deleting a secret on GitHub doesn't switch its token off.
7. **Settings** → **Branches**: check that `main` still requires a pull request. The lock is only as good as that rule.
8. Ask Claude to read it back: the environment allows only `main`, and the repo secret is gone. The next release I mark ready shows that Hyma still reports.

What each job in the two workflows may do is listed in `tests/workflow-least-rights.sh`. A new right goes there too, or the test fails.

## Agent Hub versions

A repo follows Agent Hub through a two-file shim: `AGENT-HUB.md`, which names the Agent Hub version it uses, and a Process section in its `CLAUDE.md`. `/adopt-agent-hub` adds it in one run: a pull request in the repo, a second one here that puts it on the lists, and one list of steps for you at the end. `/uninstall-agent-hub` takes it back out the same way: a plan I OK, then a pull request in the repo and one in Agent Hub that takes the repo off its lists. Tags and old commits stay.

- **Version tags.** When a release or hotfix merges into `main`, `.github/workflows/version-tag.yml` tags it: `v2026.12.15`, then `v2026.12.15b` for a second one that day. Project repos can have the same workflow (`template/.github/workflows/version-tag.yml`).
- **Update pull requests.** When Agent Hub gets a new tag, `.github/workflows/agent-hub-update.yml` sends it to each repo listed in `.github/agent-hub-repos.json`, by itself: one pull request that changes the version line in its `AGENT-HUB.md`, and the Process section in its `CLAUDE.md` when that changed. Review and merge each one.
  - It goes into the repo's open release branch. If none is open, it makes `release/<today>` from `main` first.
  - If an update pull request is still open, the new version goes on it as one more commit. The branch keeps its first name; the title and description name the new version. It's never moved back to an older one.
  - If the one still open goes into `main` (the old way), or its release shipped without it, it moves to the open release branch.
  - A conflict in `AGENT-HUB.md` is settled by the script, with Agent Hub's newest copy. No Claude run. A conflict in any other file is named in the pull request for you.
  - If someone changed `AGENT-HUB.md` by hand in that repo, the edit stays, and the pull request and the run summary say so.
  - If someone changed the Process section by hand, `CLAUDE.md` stays as it is and the pull request says it needs a look. The rest of `CLAUDE.md` is never touched.
  - Release gate and CI files that differ from Agent Hub's copies are listed in the pull request, and never changed. `ci.yml` may differ on purpose. If a gate file is on the list, it links to [the gate's settings](#release-gate-settings-once-per-repo-on-github) too.
  - The run summary has one line per repo: the pull request, its branch, or why there's none.

To turn update pull requests on (once, on GitHub):
1. Make a fine-grained token at GitHub → **Settings** → **Developer settings** → **Fine-grained tokens**, for only the repos that use Agent Hub, with **Contents: Read and write** and **Pull requests: Read and write**, and nothing else.
2. Save it in Agent Hub as the repo secret `AGENT_HUB_UPDATE_TOKEN` (repo → **Settings** → **Secrets and variables** → **Actions**). Without it, the workflow changes nothing and says so in its run summary.
3. Add each repo, like `"jmysterio/kaizen"`, to `.github/agent-hub-repos.json` once its shim pull request has merged. Give the token access to it too.

## Paths
`/adopt-devops` looks for the template at `~/Documents/Repositories/agent-hub/devops/template`. If your Documents folder is under OneDrive, change that line in `~/.claude/commands/adopt-devops.md`.

## Updating the baseline
Change files here through a PR. Repos that already adopted it don't update on their own: ask Claude in that repo to "compare with the DevOps template and bring over the changes".
