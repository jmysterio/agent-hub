---
description: Start a feature with Gherkin acceptance criteria I approve before any code
argument-hint: what the feature should do
---

Feature request: $ARGUMENTS

## 0. Are we in a session?
You should be on a `release/...` branch. If not, run the `/start-session` steps first. If no release branch is open, cut `release/<today>` from `origin/main` and push it with `-u`.

## 0b. Is there an approved story?
Look in this repo's `docs/requirements/stories.md` on `main` for a story that matches. A story on `main` whose row doesn't say Backlog, In progress (or the old Building) or Done is ready: merging it was my approval.
- **Found:** it's already in `docs/requirements/features/`. Set its first line to `# Status: approved <date it merged into main>` and its row to **In progress**, then skip to step 5.
- **Found, but its row says Backlog:** ask me one yes/no question before you build it.
- **Not found:** carry on from step 1.

## 1. Feature or small fix?
- **Small fix, tweak, copy or style change:** skip Gherkin. Just do it on the release branch and tell me in one line.
- **New behavior or a new screen:** it's a feature. Continue.
- Not sure? Ask me one yes/no question.

## 2. Draft first, then ask
Write the best draft you can from what I said and what's in the repo. Then ask only the questions that would change behavior, data or architecture. One at a time, three at most. When a question affects data or architecture, say why in one line. Don't run a questionnaire.

## 3. Write the acceptance criteria
Save to `docs/requirements/features/<short-name>.feature` using the format in `docs/requirements/README.md`:
- First line: `# Status: draft`
- One `Feature:` with a one-line "so that".
- Scenarios: the happy path, plus empty, error or edge cases only when they really apply. Usually 2–5 scenarios.
- Every `Then` is something I could see or check. No "works correctly." No made-up numbers. If a number matters (speed, size), ask me for it.

## 4. Get my approval
Show me the scenarios, your assumptions, and anything on the sensitive list in `DEVOPS.md` (schema, auth, secrets, CI, deploy, a new paid service). Wait for a clear yes. Silence or "hmm" is not approval.
After I approve, change the first line to `# Status: approved YYYY-MM-DD`.

## 5. Build
- Create `feature/<short-name>` from the release branch and work there. For parallel agents, give each its own branch and worktree (see `DEVOPS.md`).
- Follow the patterns already in the repo. No unrelated refactoring.
- Write tests named after the scenarios. If a scenario can't be tested automatically, say so.
- If building shows the spec is wrong or missing something, stop, explain it, and update the `.feature` only after I agree.
- Run lint, tests and build locally. Review your own diff.
- Commit as `feat(<short-name>): <what it does>`, then push.
- Run `/ponytail-review` on the branch now, before the PR opens, and push its fixes. The release gate looks 5 minutes after the PR opens, so the review has to be done first.
- Use superpowers `verification-before-completion` before you write "Tests that actually ran": list only commands you ran in this session, with their results.

## 6. Report
Open a PR from `feature/<short-name>` into the release branch, with the `.feature` file linked and a real "Tests that actually ran" section. Right after it opens, post a comment on the PR that starts `Ponytail review:` with what it found, what it fixed (each fix's commit linked), what it declined and why, and the full SHA of the commit it reviewed. The release gate won't merge without both. A session without Ponytail posts no `Ponytail review:` comment: say so in the PR, and the gate leaves the merge to me. Use the `.feature` file's name for `<short-name>`, so the project manager shows the story as Review ready. Then two or three lines: what's done, which scenarios have tests, which don't, anything I need to look at. The release gate merges it when every gate check passes; otherwise don't merge it unless I ask.
