## DevOps baseline (all coding projects)

- Every new repo starts from the DevOps template: run `/adopt-devops`. Ask me before adding it to an existing repo.
- If a repo has `DEVOPS.md`, follow it. For branches, CI, releases and deploys, it wins over this file.
- Never force-push. In a repo with `DEVOPS.md`, never push to `main`. A hook blocks these, and `--no-verify`. Don't work around the hook. If it blocks something you think is right, stop and tell me.
- In those repos, work runs on a `release/YYYY-MM-DD` branch, cut when work needs one. Small fixes go straight on it. Features I discuss with you, and parallel agents, each get a `feature/<name>` branch with a PR into it. When you open a feature PR, switch on GitHub auto-merge with a merge commit; GitHub merges it into the release branch once every required check is green. Visual and sensitive changes wait for me. I always review and merge the release PR into `main` on GitHub, with a merge commit, never a squash unless I say so. Then you run `/deploy`.
- New features get short Gherkin acceptance criteria that I approve before you write code. Small fixes, tweaks and copy changes don't.
- Parallel agents only when I ask for them. They burn my plan limits.
- No separate ADR folder. `docs/decisions.md` stays the one decision log.

## Tools (all coding projects)

- My tools and when to use each: `~/Documents/Repositories/agent-hub/tools.md`. Read it when a build session starts. A project's own CLAUDE.md wins if it disagrees.
- Screen work (a new screen, a redesign, polish, a design review): use the `impeccable` skill without asking. The project's design file still wins on the look.
- Coding: follow `ponytail` (smallest complete change). Run `/ponytail-review` on every pull request and push its fixes before you ask me to merge. Run `/ponytail-audit` at a phase end.
- Parallel agents: superpowers `using-git-worktrees`. A real fork with tradeoffs (database, AI provider, hosting): `llm-council`. Not for small calls.
- "Teach me": search `~/Documents/Repositories/the-book-of-secret-knowledge/README.md` first.
- Use `hallmark`, `ui-ux-pro-max` or `rtk` only when I name them or the project's CLAUDE.md does.
- If a tool that `tools.md` marks Global isn't installed, tell me in one line. Don't skip it quietly.
