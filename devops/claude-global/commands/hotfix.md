---
description: Fix a bug in the live app fast, straight off main
argument-hint: what's broken
---

The live app has a problem: $ARGUMENTS

1. **Reproduce it** against the live URL or the live folder (see `scripts/deploy.config.ps1`). Check `<live folder>/.deploy/history.log` for the last deploy.
2. **Fastest fix first.** If the last deploy caused it, offer a rollback before anything else:
   `powershell -ExecutionPolicy Bypass -File scripts/deploy.ps1 -Rollback`
   Ask me before running it.
3. **Write one scenario** for the bug in `docs/requirements/features/` (add it to the feature's file if there is one):
   `Scenario: <bug> no longer happens` with a Given/When/Then I can check. Get my yes. Keep it quick.
4. **Branch** `hotfix/<short-name>` from `origin/main`.
5. **Fix it.** Add a test that fails before the fix and passes after. Run lint, tests and build.
6. **PR into `main`**, using the PR template. Run `/ponytail-review`, push its fixes, post a comment on the PR that starts `Ponytail review:` with what it found, what it fixed (each fix's commit linked), what it declined and why, and the full SHA of the commit it reviewed, then wait for CI. Use superpowers `verification-before-completion` before you fill in "Tests that actually ran".
7. Tell me: "Review and merge on GitHub, then run /deploy." Don't merge it yourself.
8. **After the deploy:** this step is the release manager's (Agent Hub's `agents/release-manager.md`, job 8). If a `release/...` branch is open, merge `origin/main` into it and push, so the fix isn't lost or undone at the next release.
