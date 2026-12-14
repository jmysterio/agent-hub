# DEVOPS.md

How changes to Agent Hub reach `main`. Claude follows this file. Having it at the root also turns on the git-guard hook here, which blocks pushes to `main`, force-pushes and `--no-verify`.

## Same rules as every app

Branches, pull requests and merges follow `devops/template/DEVOPS.md` (sections **Branches** and **Releases and deploys**). In short:

- Release branches are cut to order by the release manager (`agents/release-manager.md`), from `main`, when work needs one.
- Small fixes and tweaks go straight onto the release branch.
- A feature I discuss with Claude, and each parallel agent's work, gets its own `feature/<name>` branch off the release branch, with a pull request into it.
- Claude merges a feature pull request into the release branch only when I ask. The release pull request into `main` is always mine to review and merge.
- Merge commits only. Never squash unless I say so for that pull request.
- Never push to `main`, force-push, or use `--no-verify`.

If this summary and the template disagree, the template wins; fix this summary.

## What's different here

- No app, so no `/deploy`, `ARCHITECTURE.md` or `scripts/`. A merge into `main` is the release.
- CI checks what Agent Hub does hold, on every pull request into a release branch or `main`: shellcheck on scripts and hooks, the git-guard tests and valid JSON (`.github/workflows/ci.yml`), and a gitleaks secret scan (`security.yml`). Don't merge until it's green.
- Agent Hub's own stories live in `docs/requirements/`, like every other repo (see `agents/solution-architect.md`). It keeps no other project's stories.
- Ask me before changing `.github/` (the daily project check) or this file, as the template's sensitive list says.
