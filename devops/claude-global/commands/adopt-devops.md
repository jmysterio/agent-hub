---
description: Replaced by /adopt-agent-hub. Adds the old DevOps baseline (branches, CI, deploy script, Gherkin)
---

**Replaced by `/adopt-agent-hub`** (`adopt-agent-hub.md` next to this file). Use that for a new repo. Kept for reference until today's repos move onto the Agent Hub shim.

Add the DevOps baseline to this repo. Template: `~/Documents/Repositories/agent-hub/devops/template`. If it's not there, ask me where it is.

This is the repo's first PR under the new process. Follow these steps in order. Don't change any files before step 4.

## 1. Look before touching
- `git status`. If there's uncommitted work, stop and ask what to do with it. Never discard it.
- `git fetch --prune`. Make sure local `main` matches `origin/main`.
- Inspect the repo: stack, how the app starts, ports, database and where it lives, existing tests, lint and build scripts, existing `.github/workflows`, `CLAUDE.md`, `decisions.md`, README.
- Read `DEVOPS.md` in the template so you know what's being installed.

## 2. Short gap report
In plain words, in under 15 bullets:
- What already exists and will be kept.
- What's missing and will be added.
- Anything that conflicts with the template, and what you suggest.
- Risks. Always check these two:
  - Does the dev copy use the same database as the live app? If yes, recommend a separate dev database, so testing never touches real data.
  - Will the dev server and the live app fight over the same port? The live app keeps the port my phone already uses. Dev moves to another one.

## 3. Ask only what you can't find
One question at a time. Usually just:
- The exact command that starts the app, and the URL that proves it's up.
- Is this a phone app (used on my phone over Tailscale) or laptop only?
- Live folder location. Suggest `~/Apps/<repo>-live`.
Then show the plan and wait for my OK.

## 4. Install (after my OK)
1. Create `release/YYYY-MM-DD` (today) from `origin/main`.
2. Copy the template files in. Never overwrite an existing file. If one exists (e.g. `.gitattributes`, a workflow), merge by hand and show me the diff.
3. Fill in `ARCHITECTURE.md` from what you found. Keep it short. Leave `TODO` where you don't know.
4. Fill in `scripts/deploy.config.ps1` (repo URL, live folder, install, build, stop, start, health URL). Make the start command run the app in the background so the deploy script doesn't hang.
5. Trim `.github/workflows/ci.yml` to the checks this stack actually has. Make sure `lint`, `test` and `build` scripts exist and pass locally. If tests don't exist yet, add one smoke test, not a test suite.
6. Turn on the git hooks: `git config core.hooksPath .githooks`, then `git add --chmod=+x .githooks/pre-push .githooks/pre-commit` so they also run on Mac and Linux.
7. Add this to the repo's `CLAUDE.md` (create it if missing):
   `## Process` / `Follow DEVOPS.md for branches, features, releases and deploys. Architecture: ARCHITECTURE.md. Feature specs: docs/requirements/features/.`
8. Add an entry to `decisions.md`: "Adopted the DevOps baseline", with the date and the choices made in step 3.
9. Run `powershell -ExecutionPolicy Bypass -File scripts/deploy.ps1 -Check` and fix anything it flags.
10. Commit, push the release branch, and open a PR into `main` using the PR template. Plain-English bullets first.
11. Run `/ponytail-review` on the PR. Commit its fixes to the branch and push.

## 5. Free GitHub settings (ask first, then use `gh`)
- Turn on "Automatically delete head branches": `gh api -X PATCH repos/{owner}/{repo} -F delete_branch_on_merge=true`
- Turn on Dependabot alerts: `gh api -X PUT repos/{owner}/{repo}/vulnerability-alerts`
Skip anything that needs a paid plan, and tell me you skipped it.

## 6. Hand off
Tell me: the PR link, what CI says, and "Review and merge on GitHub, then run /deploy." The first `/deploy` creates the live folder. Don't merge the PR yourself.
