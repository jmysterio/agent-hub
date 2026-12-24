# DEVOPS.md

How work moves from an idea to the live app in this repo. Claude follows this file. It wins over the global CLAUDE.md for branches, CI, releases and deploys.

Everything here is free. GitHub branch protection costs money on private repos, so the rules are enforced by a Claude Code hook (`~/.claude/hooks/git-guard.sh`) and a git hook (`.githooks/pre-push`) instead. That is soft enforcement: the hooks stop accidents, not a determined human.

## The flow

```
/start-session  ->  find the open release branch, or cut release/YYYY-MM-DD from main when work needs one
/start-feature  ->  Gherkin spec -> my approval -> feature/<name> off the release branch -> PR into the release branch
   (repeat; small fixes go straight on the release branch)
release manager ->  opens the release PR into main after the first feature merges, keeps its notes current
/end-session    ->  checks -> release PR up to date -> /ponytail-review -> CI
I merge the release PR on GitHub
/deploy         ->  scripts/deploy.ps1 -> live app updated, health checked, auto-rollback on failure
```

Bug in the live app: `/hotfix`. Where things stand: `/status`.

## Branches

| Branch | Comes from | Merges into | Who merges |
|---|---|---|---|
| `main` | - | - | Live code. Changes only through a PR I merge. |
| `release/YYYY-MM-DD` | `main` | `main` | Me, on GitHub. Never Claude. |
| `feature/<name>` | release branch | release branch | The release manager (Claude) once the release gate says it would merge, or me |
| `hotfix/<name>` | `main` | `main` | Me, on GitHub |

- Release branches are cut to order: when a feature or fix needs building and no release branch is open. The release manager cuts it from `main`, named for the day it was cut. If that day's branch already merged into `main`, the next one gets a letter: `release/YYYY-MM-DDb`, then `c`. Don't cut one on a schedule, and resume an open unmerged one instead of making a new one because the date changed.
- More than one unmerged release branch: ask me which one is active.
- Small fixes, tweaks and copy changes go straight onto the release branch as small commits.
- A new feature I discuss with Claude, and each parallel agent's work, gets its own `feature/<name>` branch off the release branch, with a PR into it.
- The release gate (`.github/workflows/release-gate.yml`) checks each feature PR into the release branch when it opens and after every push, and leaves one comment saying what stopped it or that it would merge. GitHub's auto-merge stays off, so the release manager (Claude) merges a feature PR once the gate says it would merge, with a merge commit. A release PR into `main` is always mine to review and merge.
- A repo with no CI gets no release gate: no checks means nothing is merged for me, so I merge its feature PRs by hand. The gate also refuses to merge when `.github/release-gate.json` lists no required checks, or a commit shows no checks at all.
- A hotfix PR (`/hotfix`) into `main` is mine to review and merge, never the release manager's. After I merge it and `/deploy` puts it live, the release manager merges `main` into the open release branch with a merge commit, so the fix isn't lost or undone at the next release.
- Never push to `main`, force-push, or use `--no-verify`. The hooks block these. Never work around a hook.

## Features need approved acceptance criteria

New behavior gets a Gherkin spec in `docs/requirements/features/<name>.feature` before any code. Format and examples: `docs/requirements/README.md`. The solution architect (Agent Hub `agents/solution-architect.md`) writes stories straight into this folder and lists them in `docs/requirements/stories.md`; `/start-feature` builds an approved one from there instead of writing it again.

- For a new feature, story or app, Claude first asks the interview questions (`/start-feature` step 2), skipping any my request answers. Then it drafts, and after that asks only questions that change behavior, data or architecture. One at a time, three at most.
- Scenarios are observable and testable. No invented numbers: ask me.
- Status line at the top: `# Status: draft`, then `# Status: approved YYYY-MM-DD` after my clear yes. Silence is not approval.
- Approved specs don't change silently. If building shows a gap, stop, explain, and update the spec after I agree.
- Small fixes, tweaks, copy and style changes skip Gherkin.

## Stop and ask first (sensitive changes)

Even mid-session, Claude explains what, why and the risk, then waits for my OK before:
- Database schema changes, migrations, or deleting data.
- Login, auth, or permission changes.
- Secrets, API keys, `.env` files, or anything that would put a key in the repo.
- CI workflows, git hooks, `scripts/deploy*`, or this file.
- Adding a paid service, or anything that could cost money.
- Adding a big new dependency. Small ones are fine: list them in the PR.

A story tagged `# Security: yes` also needs a pass from Vera (Agent Hub `agents/security.md`), who checks it against Agent Hub's `guides/security.md`. The gate holds it until then, and her pass never replaces my OK.

The release gate never merges a PR that touches this list (by the paths under `sensitive_paths` in `.github/release-gate.json`), links no approved `.feature` file, or meets an open critical or high Dependabot alert. Those wait for me. A PR that touches this list or the visual list (`visual_paths`) gets the labels `needs-approval` plus `sensitive-change` or `visual-change` from the gate; I approve it by taking `needs-approval` off, or by merging it myself. A new dependency can't be spotted by path, so the gate leaves that one to the PR's Sensitive changes section.

## Checks

Run locally before every push, and in CI (`.github/workflows/`):

| Check | Where | Blocks deploy? |
|---|---|---|
| Lint, type check, tests, build | `ci.yml` | Yes |
| Secret scan (gitleaks) | `security.yml` + pre-commit if installed | Yes |
| Dependency audit | `security.yml` | No, advisory: shows in the PR |
| Dependabot alerts | GitHub settings (free) | No |

- GitHub can't block merging a red PR on a free private repo. Don't merge until CI is green. If one slips through, `deploy.ps1` refuses to deploy it.
- Never claim a test passed if it didn't run. List untested scenarios in the PR.
- Don't delete or skip tests to get green.
- Checks grow with the app. Add end-to-end, accessibility or performance tests only when the app needs them, and log the decision in `decisions.md`.
- CI stays light to fit GitHub's free monthly minutes: it runs once a pull request is marked ready (never on a draft, never on a push to a release or hotfix branch), a newer push cancels the older run, a docs-only pull request into a release branch finishes at once, and the slow "Full checks (release)" job (the build, plus any end-to-end or screenshot check you add there) runs only on pull requests into `main` and on `main` itself.

## Releases and deploys

- The release manager opens the PR from the release branch into `main` as soon as the first feature merges into it, and keeps its notes current. `/end-session` brings it up to date, runs `/ponytail-review`, and waits for CI. Claude never merges it.
- Merge with "Create a merge commit" on GitHub. Never squash unless I say so for that PR: the full history stays, so specs trace to code.
- After I merge, `/deploy` runs `scripts/deploy.ps1`. It refuses to deploy a commit whose CI failed or is still running.
- The live app runs from its own folder (a separate clone that only ever checks out `main` commits). Dev work never touches it. Settings: `scripts/deploy.config.ps1`.
- Every deploy and rollback is logged in `<live folder>/.deploy/history.log`.
- A failed health check rolls back to the previous version on its own. Manual rollback: `deploy.ps1 -Rollback`. Recovery steps: `docs/recovery.md`.

## Parallel agents (only when I ask)

They burn plan limits, so they're never the default.
1. Each agent gets its own `feature/<name>` branch in its own git worktree, branched from the release branch (superpowers: using-git-worktrees).
2. Before starting, list the files each agent expects to touch. If two agents need the same shared file (schema, routing, global styles, package files, config, CI), do that shared part first, alone, then start the others on top of it.
3. Merge feature branches into the release branch one at a time: the release gate does it when every gate check passes, and otherwise only when I ask. Update each branch from the release branch and re-run the tests before merging. Passing alone doesn't mean passing together.
4. Merge conflicts: never pick a side blindly. Simple conflicts: keep both intents, re-run the tests, explain it in the commit. Conflicts about behavior, data, or security: stop, explain the options, and ask me.

## Records

- `ARCHITECTURE.md`: what the app is and how it's built. Update it when the architecture changes.
- `decisions.md`: the one decision log. Add an entry for anything I'd forget or didn't see coming.
- `docs/requirements/features/`: the stories (specs), linked from the PRs that build them. Their status list: `docs/requirements/stories.md`.
