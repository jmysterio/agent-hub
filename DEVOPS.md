# DEVOPS.md

How changes to Agent Hub reach `main`. Claude follows this file. Having it at the root also turns on the git-guard hook here, which blocks pushes to `main`, force-pushes and `--no-verify`.

## Same rules as every app

Branches, pull requests and merges follow `devops/template/DEVOPS.md` (sections **Branches** and **Releases and deploys**). In short:

- Release branches are cut to order by the release manager (`agents/release-manager.md`), from `main`, when work needs one and none is open. Only one is open at a time, and it can stay open for several days: new work, feature and story pull requests go into it, even while its release pull request waits for my review, until I merge that pull request into `main`. A second one on the same day, after the first merged into `main`, gets a letter: `release/YYYY-MM-DDb`, then `c`.
- Small fixes and tweaks go straight onto the release branch.
- A feature I discuss with Claude, and each parallel agent's work, gets its own `feature/<name>` branch off the release branch, with a pull request into it.
- The release gate (`.github/workflows/release-gate.yml`) checks each feature pull request into the release branch when it opens and after every push, and leaves one comment saying what stopped it or that it merged it. It labels a visual or sensitive pull request `needs-approval` plus its type label, which waits until I take `needs-approval` off (a commit pushed after that puts it back on, so my approval always covers the newest commit), and opens a `bug` issue for a red check. GitHub's auto-merge stays off (I won't pay for it), so the gate merges a feature pull request itself once every check passes, with a merge commit. The release pull request into `main` is always mine to review and merge.
- A bug already live on `main` is a hotfix (`/hotfix`): `hotfix/<name>` off `main`, with a pull request into `main` that's mine to review and merge, never the release manager's. After I merge it, `main` is merged into the open release branch with a merge commit (`.github/workflows/hotfix-merge-back.yml`), so the fix isn't lost at the next release.
- My priorities are the one exception (my call, 2026-12-28): I edit `priorities.md` on the `priorities` branch and open a pull request from it into `main`, which I merge. The branch stays open afterwards, and no agent deletes it or commits to it unless I ask. CI turns red if it changes any other file. It gets no version tag.
- Merge commits only. Never squash unless I say so for that pull request.
- Never push to `main`, force-push, or use `--no-verify`.

If this summary and the template disagree, the template wins; fix this summary.

## What's different here

- No app, so no `/deploy`, `ARCHITECTURE.md` or `scripts/`. A merge into `main` is the release.
- CI checks what Agent Hub does hold, once per ready pull request into a release branch or `main`, never on a draft (my call, 2026-12-18: fewer GitHub minutes): a feature runs the tests its changes touch, a pull request into `main` runs every test once, and `main` itself repeats none of them after the merge (my call, 2026-12-31). They are shellcheck on scripts and hooks, the git-guard tests and valid JSON (`.github/workflows/ci.yml`), and a gitleaks secret scan (`security.yml`, which also runs on `main`). Don't merge until it's green. The release gate (`.github/workflows/release-gate.yml`, script in `devops/template/.github/scripts/release-gate.sh`) looks at each feature pull request once it's marked ready (5 minutes after it opens at the earliest), and again after every push. A newer push cancels the older run.
- Agent Hub's own stories live in `docs/requirements/`, like every other repo (see `agents/solution-architect.md`). It keeps no other project's stories.
- Ask me before changing `.github/` (the daily project check) or this file, as the template's sensitive list says.
