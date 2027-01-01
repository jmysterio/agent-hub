---
description: Start a feature with Gherkin acceptance criteria I approve before any code
argument-hint: what the feature should do
---

Feature request: $ARGUMENTS

Jesse (developer) runs these steps; in Agent Hub his rulebook is `agents/developer.md`.

## 0. Are we in a session?
You should be on a `release/...` branch. If not, run the `/start-session` steps first. If no release branch is open, cut `release/<today>` from `origin/main` and push it with `-u`.

## 0b. Is there an approved story?
Look in this repo's `docs/requirements/stories.md` on `main` for a story that matches. A story on `main` whose row doesn't say Backlog is ready (merging it was my approval), unless GitHub shows it's already built or being built: a pull request from `feature/<short-name>` that changes files outside `docs/requirements/` is merged or open, or that branch already has such work. Then it's Done, Review ready or In progress; say so and stop. Old rows that still say In progress, Building, Review ready or Done are Done. Never write a status into the row: GitHub keeps it.
- **Found:** it's already in `docs/requirements/features/`. Set its first line to `# Status: approved <date it merged into main>`, then skip to step 5. Pushing that to `feature/<short-name>` is what shows it In progress.
- **Found, but its row says Backlog:** ask me one yes/no question before you build it.
- **Not found:** carry on from step 0c.

## 0c. Did I hand over a finished plan?
A written plan (a file, or a long message that says what to build and in what order) skips steps 1 to 4. Okufre's rulebook has the same steps (Agent Hub's `agents/solution-architect.md`, **A finished plan**).

1. **Skip the interview.** Read the plan and the repo. Then ask only what the plan leaves open, all in one message, and nothing the plan already answers. If nothing is open, ask nothing.
2. **Save the plan** as I wrote it in `docs/requirements/plans/<short-name>.md`, on a `docs/<short-name>-stories` branch off the release branch. (Under `docs/requirements/` it never counts as build work.)
3. **Write all its stories in one go,** in the format of step 3, each `# Status: draft`, with a row each in `stories.md` in the plan's order. Four or more stories are one epic: every story names the same `# Branch: feature/<epic's short name>`. Mark every guess as Claude's.
4. **Open one pull request that holds only the stories and the plan** into the release branch. Two merges approve them, both mine: that pull request into the release branch, then the release into `main`. Say so in it. The release pull request names each story my merge will approve: check it, and add any that's missing.
5. **No build starts before both.** Until they're on `main` they wait for me, whatever their status line says. No script and no Claude approves a story.
6. **Then build** (step 0b, then 5) in the plan's order, with one pull request for the epic.

**If a release branch is open with unfinished work,** don't add the stories to it. Tell me the stories wait for that release, and name it. Open their pull request once it's on `main`. A branch that only holds an Agent Hub update isn't unfinished work: the stories join it.

## 1. Feature or small fix?
- **Small fix, tweak, copy or style change:** skip Gherkin. Just do it on the release branch and tell me in one line.
- **New behavior or a new screen:** it's a feature. Continue.
- Not sure? Ask me one yes/no question.

## 2. Interview first, then draft, then ask
**The interview, every time.** (Only a finished plan skips it: step 0c.) Before drafting, ask me Okufre's five questions (in Agent Hub, `agents/solution-architect.md`, **The interview**): who it's for, what problem it solves, what done looks like, what's in the first version and what can wait, and any limits (cost, my data or privacy, a deadline, a device). If it has a screen, then ask Marie's five (`agents/design.md`, **The interview**): phone, computer or both; how it should feel; apps or sites I like the look of; the one main thing on the screen; must-haves and no-gos. Use the [Vibe coding cheat sheet](https://ajtraveldiary.github.io/vibecodinghelper/) to help me find the words. Skip any question my request already answers, ask the rest one at a time, and keep my answers in the story as mine.

Then write the best draft you can from my answers, what I said and what's in the repo. Then ask only the questions that would change behavior, data or architecture. One at a time, three at most after the draft. When a question affects data or architecture, say why in one line. Beyond the interview, don't run a questionnaire.

## 3. Write the acceptance criteria
Save to `docs/requirements/features/<short-name>.feature` using the format in `docs/requirements/README.md`:
- First line: `# Status: draft`
- A `# Security: yes` or `# Security: no` line under it, from the list in Agent Hub's `guides/security.md` (**When a story is a security story**). Not sure means yes. `launch` instead when it first lets anyone but me use the app.
- One `Feature:` with a one-line "so that".
- Scenarios: the happy path, plus empty, error or edge cases only when they really apply. Usually 2–5 scenarios.
- Every `Then` is something I could see or check. No "works correctly." No made-up numbers. If a number matters (speed, size), ask me for it.

## 4. Get my approval
Show me the scenarios, your assumptions, and anything on the sensitive list in `DEVOPS.md` (schema, auth, secrets, CI, deploy, a new paid service). Wait for a clear yes. Silence or "hmm" is not approval.
After I approve, change the first line to `# Status: approved YYYY-MM-DD`.

## 5. Build
- Create `feature/<short-name>` from the release branch and work there. For parallel agents, give each its own branch and worktree (see `DEVOPS.md`).
- Follow the patterns already in the repo. No unrelated refactoring.
- **Test first.** For each scenario, write its test (named after the scenario) before the code. Run it and watch it fail for the right reason (the feature is missing, not a typo). A test that passes before the code exists tests nothing: fix the test. Then write the least code that makes it pass. If a scenario can't be tested automatically, say so.
- Tests check the real code, not a stand-in (a "mock"), unless there's no other way. Say why when there isn't.
- **Bugs and failed checks: find the cause before changing code.** Read the whole error, make it happen again on purpose, and look at what changed recently. Write a test that fails because of the bug, then make one fix at a time. Never stack a second guess on a fix that didn't work.
- **Fixes sent back** (by QA, design, the release gate or a review): read all of it first. Check each point against the code before changing anything. If a point is unclear, ask before fixing any of them. If one looks wrong for this code, say why in a comment on the pull request instead of applying it. Fix what blocks the merge first, and test each fix. After three failed fixes, stop (the retry cap) and say what you tried and what you think is wrong with the approach, not just the symptom.
- If building shows the spec is wrong or missing something, stop, explain it, and update the `.feature` only after I agree.
- Run lint, the whole test suite (not only your new tests) and build locally. Name every failure in the PR, even one you didn't cause. Review your own diff.
- Commit as `feat(<short-name>): <what it does>`, then push.
- Run `/ponytail-review` on the branch now, before the PR opens, and push its fixes. The release gate looks 5 minutes after the PR opens, so the review has to be done first.
- Use superpowers `verification-before-completion` before you write "Tests that actually ran": list only commands you ran in this session, with their results.
- The test-first, bug-hunting and sent-back-fix rules above come from superpowers `test-driven-development`, `systematic-debugging` and `receiving-code-review`. These lines are the rule; you don't need to load those skills to follow them.

## 6. Report
**Open it as a draft, and mark it ready when the work is finished** (my call, 2026-12-18: checks run once, when the work is finished, and I'm not a gate for that). Right after your first commit is pushed (for an epic, the first story's commit), open a **draft** PR from the story's branch (its `# Branch:` line) into the release branch, with every `.feature` file on the branch linked. A draft starts no paid checks, so I can watch it grow for free. Keep pushing each story's commit to it. When every story on the branch is built and Hyma passed each one, fill in the description from the repo's pull request template (`.github/PULL_REQUEST_TEMPLATE.md`): **What changes for you** first, a few plain-English bullets on what I'll notice; then **Stories**, one line per story with its spec linked, its commit, what to look at and its risk (low = words or docs only, medium = how an agent works or what a script does, high = CI, secrets, money, deleting anything or main; the highest sets the pull request's risk); and a real "Tests that actually ran", run the review below, then mark it ready for review yourself, with no question to me (`gh api -X POST repos/<owner>/<repo>/pulls/<n>/ccr/ready_for_review` in a cloud session). Marking it ready is what starts the checks, the release gate and, outside Agent Hub, Hyma's check of the pull request, so do it once, only when the last story is built and checked. A run nobody is watching (the noon check) does the same. Before you mark it ready, and after every push to a ready pull request, make sure it has no merge conflict (`gh pr view <n> --json mergeable`; in a cloud session `gh api repos/<owner>/<repo>/pulls/<n> --jq .mergeable`): while it has one, GitHub starts no checks, not even the release gate, so nobody is told. Solve it first, or tell me.

Before you mark it ready, post a comment on the PR that starts `Ponytail review:` with what it found, what it fixed (each fix's commit linked), what it declined and why, and the full SHA of the commit it reviewed. The release gate won't merge without both, and it looks as soon as the PR is marked ready. A session without Ponytail (a cloud session) runs Claude's `/code-review` instead and posts the same kind of comment, starting `Code review:` and naming the full SHA; say in the PR which review ran. Every comment you post starts with your agent's name in bold, for example `**Jesse (Developer)**`. The project manager shows the story as In progress while the PR is a draft, Review ready once it's marked ready, and Done once it merges. Then two or three lines: what's done, which scenarios have tests, which don't, anything I need to look at. On a `# Security: yes` story, Vera reviews it first (Agent Hub's `agents/security.md`), then Hyma. In Agent Hub, Hyma checks merged stories once a week in a Claude session, not on each feature (`.github/workflows/qa-check.yml` checks a release only when I ask), so don't start her for it: a build thread starts her only for local story checks, and for repos without the workflow. The release manager merges it once Hyma passed it (not needed in Agent Hub) and every check passes; don't merge it yourself unless I ask.
