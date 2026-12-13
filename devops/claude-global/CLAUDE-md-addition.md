## DevOps baseline (all coding projects)

- Every new repo starts from the DevOps template: run `/adopt-devops`. Ask me before adding it to an existing repo.
- If a repo has `DEVOPS.md`, follow it. For branches, CI, releases and deploys, it wins over this file.
- Never push to `main`. Never force-push. Never use `--no-verify`. A hook blocks these. Don't work around the hook. If it blocks something you think is right, stop and tell me.
- Each work session runs on one `release/YYYY-MM-DD` branch. I approve and merge it into `main` on GitHub. Then you run `/deploy`.
- New features get short Gherkin acceptance criteria that I approve before you write code. Small fixes, tweaks and copy changes don't. This is the one exception to "just build."
- Parallel agents only when I ask for them. They burn my plan limits.
- `decisions.md` stays the one decision log. No separate ADR folder.
- Nothing in the DevOps setup may cost money. If a step needs a paid GitHub feature or service, stop and tell me.
