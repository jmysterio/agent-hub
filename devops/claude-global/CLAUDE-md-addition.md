## DevOps baseline (all coding projects)

- Every new repo starts from the DevOps template: run `/adopt-devops`. Ask me before adding it to an existing repo.
- If a repo has `DEVOPS.md`, follow it. For branches, CI, releases and deploys, it wins over this file.
- Never force-push. In a repo with `DEVOPS.md`, never push to `main`. A hook blocks these, and `--no-verify`. Don't work around the hook. If it blocks something you think is right, stop and tell me.
- In those repos, each work session runs on one `release/YYYY-MM-DD` branch. I approve and merge it into `main` on GitHub. Then you run `/deploy`.
- New features get short Gherkin acceptance criteria that I approve before you write code. Small fixes, tweaks and copy changes don't.
- Parallel agents only when I ask for them. They burn my plan limits.
- No separate ADR folder. `docs/decisions.md` stays the one decision log.
