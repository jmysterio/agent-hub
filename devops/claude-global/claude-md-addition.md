## DevOps baseline (all coding projects)

- Every new repo starts from the DevOps template: run `/adopt-devops`. Ask me before adding it to an existing repo.
- If a repo has `DEVOPS.md`, follow it. For branches, CI, releases and deploys, it wins over this file.
- Never force-push. In a repo with `DEVOPS.md`, never push to `main`. A hook blocks these, and `--no-verify`. Don't work around the hook. If it blocks something you think is right, stop and tell me.
- In those repos, work runs on a `release/YYYY-MM-DD` branch, cut when work needs one. Small fixes go straight on it. Features I discuss with you, and parallel agents, each get a `feature/<name>` branch with a PR into it. Merge a feature PR into the release branch only when I ask. I always review and merge the release PR into `main` on GitHub, with a merge commit, never a squash unless I say so. Then you run `/deploy`.
- New features get short Gherkin acceptance criteria that I approve before you write code. Small fixes, tweaks and copy changes don't.
- Parallel agents only when I ask for them. They burn my plan limits.
- No separate ADR folder. `docs/decisions.md` stays the one decision log.
