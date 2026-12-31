# Make Agent Hub lighter: handoff prompt

Dec 31, 2026 · @Jordan

Paste everything below into a new Claude Code session opened on jmysterio/agent-hub.

## Your job

Trim Agent Hub (jmysterio/agent-hub). Its features are finished. Add nothing new, redesign nothing, and remove no security or QA check.

This is a finished plan, so follow /start-feature step 0c in devops/claude-global/commands/start-feature.md: skip the interview, save this plan, write the stories below as one epic, and open one pull request with only the plan and stories. My merges approve it. Then build on one branch, feature/lighter-agent-hub, with one commit per story. Read DEVOPS.md first. Only I merge into main.

Talk to me in short, plain sentences. Recommend one thing first. Say when you’re guessing.

## What’s true today

- Agent Hub costs $0 in GitHub compute. It’s public, and standard runners are free for public repos. The goal here is less noise, less waiting and less Claude usage, not a smaller bill.
- The free allowance is for private repos. It’s $12 a month, about 2,000 standard Linux minutes. December’s was used up around December 17, the day Agent Hub went public.
- agent-hub-metrics is the private repo that got blocked. Its weekly run takes about 2 minutes.
- A big trim already shipped on December 31: pull request #273, lean-checks.feature. Features run only related tests, releases run every test once, and Hyma’s GitHub check is off by default. Don’t redo it. The release that carried it still ran Hyma, because GitHub used the older copy on main.
- The full audit is in docs/audits/2026-12-31-hyma-vera-ci-audit.md. Its numbers are from before that trim.

## Baseline to beat

Agent Hub, December 30 to 11:36 AM Eastern on December 31, before the trim. Each job is rounded up to a full minute, the way GitHub bills private repos. The total was 1,046 minutes over 623 jobs, and only 609 of those minutes were real running time.

| Work | Jobs | Rounded minutes | What happens to it |
| --- | --- | --- | --- |
| Hyma in GitHub: timing, tests, review and marks | 178 | 292 | Off by default since #273 |
| Release gate | 84 | 204 | Leave alone |
| CI tests | 59 | 192 | Cut by #273; story 4 speeds up releases |
| Merge conflict check | 136 | 136 | Story 1 |
| Release gate restarted after a report | 32 | 84 | Leave alone; story 5 may reduce it |
| Secret scan | 59 | 59 | Leave alone |
| Rulebook check | 59 | 59 | Leave alone |
| Everything else | 16 | 20 | Story 2 removes 8 of these |

## Before you build: measure once

Count one normal feature and one release that ran after #273 reached main. Use the audit’s “How to count again” steps. If none exists yet, say so and use the next ones. Without this, we’d credit your work with savings #273 already made.

## Build in this order

### 1. Check for merge conflicts only when it matters

- Change: in .github/workflows/merge-conflict.yml, run on pushes to main and release/**, not every branch. Keep the manual start, which the release gate uses.
- Why: 97 of 139 runs on December 30 and 31 came from pushes to feature or Claude branches.
- Still covered: the release gate refuses a conflicting feature once it’s ready (release-gate.sh, “Merge conflict with”).
- What I lose: a conflict caused by a push to a draft may not be flagged until the next release push or until the draft is ready.

### 2. Retire the usage alerts

- Change: remove usage-alerts.yml, usage-check.sh, usage-alerts.json and their test. Update Dan’s item 8c in agents/project-manager.md. Close issue #164 with its final total.
- Check first: project-check.sh and tests/project-check.sh mention this feature. Keep the daily project check and its token working.
- Why: it runs four times a day, its token can’t read billing, so its alerts can’t fire, and its minutes log ends December 31.
- What I lose: the 50% and 75% warnings I asked for, which never worked. My GitHub settings show included-usage alerts are on. The usage-alerts story says GitHub sends those at 90% and 100%.

### 3. Send Agent Hub updates to other repos once a week

- Change: still tag every release, but stop version-tag.yml from starting agent-hub-update.yml. Run the update on Mondays, with the newest tag only, and do nothing when there’s no new tag. Remove its tag trigger. Keep the manual button for urgent security fixes.
- Why: 25 version tags in about two weeks, each able to open or update a pull request in five repos. In agent-hub-dashboard, those branches used 52 of 382 rounded minutes.
- What I lose: other repos can run up to a week behind, unless I press the button.
- Also update AGILE-PROCESS.md section 7 and tests/agent-hub-update.sh.

### 4. Split the slowest test

- Change: split devops/template/.github/scripts/test-release-gate.sh into two or more files that run side by side.
- Why: it took 194 of the 216 seconds in the latest release’s test job. An earlier run took 248, and a test is stopped at 300.
- Must hold: the same cases run before and after. List the case names from both and compare them. Five tests in tests/ reuse its output through GATE_TESTS_OUT, and so do qa-check.sh, tests-to-run.sh and CI. Update them together.
- Stop if it needs changes to release-gate.sh itself. Tell me instead.

### 5. Cut what Claude has to read and repeat

This part saves Claude usage, not GitHub compute. Token counts are estimates: bytes divided by 4. I have no measurement of actual Claude usage.

| File | Tokens now | Changelog inside it |
| --- | --- | --- |
| agents/project-manager.md | 10,237 | 30 (already moved) |
| AGILE-PROCESS.md | 10,076 | none |
| agents/solution-architect.md | 9,261 | 1,734 |
| agents/release-manager.md | 7,639 | 2,403 |
| agents/qa.md | 5,737 | 750 |
| agents/developer.md | 4,658 | 765 |

The agent files and AGILE-PROCESS.md grew from about 22,900 words on December 16 to 36,100 on December 31.

1. Follow guides/agent-files.md. Move the changelogs of the last four files in the table to guides/<role>/changelog.md, word for word. Keep each Changelog heading with a pointer, because the rulebook check needs it. That removes about 5,600 tokens.
2. Replace copied rules with links to their one home, in Dan’s file and AGILE-PROCESS.md first. Show me each rule you remove and where it still lives. If a rule has no other home, keep it.
3. Make a repeat code review cover only what changed since the last reviewed commit, and name both commits. Vera already works this way. Of the 30 latest merged features, 22 had two or more code review comments. I don’t know how many of those were full reviews.
4. Don’t touch the review requirement itself. The gate still needs a review that names the newest commit.

## Don’t touch

- The secret scan, on pull requests and on main.
- Vera’s reviews, the launch check, and her pass being required on security stories.
- The rule that a release into main runs every test.
- The release gate’s decisions, the sensitive-file list, the push guard and workflow permissions.
- Hyma’s weekly check and her manual GitHub button. I chose to keep the button on December 31.
- Test strength. If a test only checks old wording or a removed trigger, list it under # Test changes: in the story.

## Leave for later

These only save money if Agent Hub goes private. Don’t build them now.

- Rewriting the release gate so it doesn’t wait on a running machine. It’s the biggest remaining cost and the riskiest file to change.
- Moving short jobs to GitHub’s smaller runner, or joining the rulebook check and secret scan into other jobs.
- A self-hosted runner. It’s unsafe on a public repo, because a stranger’s pull request could run code on my PC.

Going private on the free plan would also drop main’s protection and break Hyma’s GitHub check, according to the audit.

## Done means

- [ ] A push to a feature branch starts no merge conflict run, and a push to a release branch still does.
- [ ] A test pull request with a conflict is still refused by the gate.
- [ ] No usage alert runs start, and the daily project check still passes.
- [ ] A new version tag opens no update pull requests by itself. The manual button still does.
- [ ] Every release gate test case still runs, and the release test job is faster than 216 seconds.
- [ ] The four changelogs moved word for word, and the rulebook check passes.
- [ ] The secret scan, Vera’s gate and the full release test run are unchanged. Show me the diff that proves it.
- [ ] A dated note in docs/audits/ compares one feature and one release, before and after, counted the same way.

Report what got lighter, what didn’t, and anything you couldn’t check. If a story saves less than expected, say so.
