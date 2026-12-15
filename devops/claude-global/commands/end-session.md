---
description: Wrap up the session - checks, release PR into main, review. I merge.
---

End the current work session. You're on a `release/...` branch.

1. `git status`. If anything is uncommitted or half-finished, show me and ask: commit it, or leave it out? Never discard it.
2. If `origin/main` has commits this branch lacks, merge `origin/main` in.
3. Run the full local checks, the same ones CI runs: lint, type check, tests, build. Fix failures. Don't skip or delete tests to make them pass.
4. List every `.feature` file changed this session. Any still marked `draft` means code was built without approval: flag it.
5. Update the release PR from this branch into `main`. The release manager normally opened it when the first feature merged; if it doesn't exist yet, open it. Use `.github/PULL_REQUEST_TEMPLATE.md`:
   - Plain-English bullets of what changed, first.
   - Features, with links to their `.feature` files.
   - Tests that actually ran, and scenarios with no test. Never claim a test passed if it didn't run.
   - Sensitive changes, risks, and deploy notes (migrations, new config, new keys).
6. Run `/ponytail-review` on the PR. Commit its fixes to this branch and push. Then post a comment on the PR that starts `Ponytail review:` with what it found, what it fixed (each fix's commit linked), what it declined and why, and the full SHA of the commit it reviewed. Use superpowers `verification-before-completion` before you fill in "Tests that actually ran".
7. Wait for CI (`gh pr checks --watch`). If it fails, fix it and push again.
8. Tell me: the PR link, CI status, and anything I should look at before merging. End with: "Review and merge on GitHub, then run /deploy."

Don't merge the release PR. I do that on GitHub, with a merge commit.
