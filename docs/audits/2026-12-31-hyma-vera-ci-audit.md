# Hyma and Vera: CI audit and plan

December 31, 2026. Written by Claude for Jordan. A snapshot: the numbers and setup below are from before `docs/requirements/features/lean-checks.feature`, so later numbers have something to be compared with.

> **What was decided, December 31, 2026:** no GitHub Pro, because this is a hobby project. Instead, Hyma's check moves out of GitHub into a weekly Claude session, a feature runs only the tests its changes touch, and a release runs every test once. So where the plan below says "buy Pro", that part was turned down. Claude's advice, not settled yet: switch Agent Hub to private last, once the lean version works. Kaizen can't go private on the free plan without losing its website (GitHub Pages).

Agent Hub can be private and keep its full QA and security. Fix the waste first, move to GitHub Pro, then switch it to private. Agent Hub is public today, so its Actions minutes currently cost nothing; the 2,058 minutes in issue #164 are what it would have used if private.

## What Hyma and Vera do

**Hyma is the inspector.** She compares what was built with what the story promised, line by line, and says pass or fail. In GitHub she checks only a release or hotfix on its way into `main`. On feature branches she works inside a Claude session, which uses no Actions minutes.

**Vera is the burglar you hired.** She tries to break into a test copy of an app when a story touches security. She does not run in GitHub Actions at all. She works in a Claude session and posts her report on the pull request.

**Most of what runs on feature branches is neither of them.** It is plain automation: the test suite, a secret scan, a rulebook check, a merge conflict check, and Justin's release gate, which decides whether a feature can merge.

A branch called `feature/vera-in-github` would move Vera into Actions. It is not merged, and it would add minutes.

## How a change moves through the checks

```mermaid
flowchart TD
  A[Push to any branch] --> B[Merge conflict check]
  C[Feature PR marked ready] --> D[CI: 56 test scripts, shellcheck, JSON]
  C --> E[Rulebook check]
  C --> F[Secret scan: gitleaks]
  C --> G[Release gate: waits for the others]
  V[Vera, in a Claude session: security stories only] -->|report comment| G
  D --> G
  E --> G
  F --> G
  G -->|all green| H[Merged into the release branch]
  G -->|problem| J[Back to Jesse]
  H --> K[Release PR into main marked ready]
  K --> L[CI, rulebook and secret scan again]
  L --> M[Hyma 1: is it time?]
  M --> N[Hyma 2: runs every test again]
  N --> O[Hyma 3: Claude Sonnet checks each story]
  O -->|pass| P[You merge into main]
  O -->|fail| J
  P --> Q[CI and secret scan again, then version tag]
```

Draft pull requests skip these checks, apart from the merge conflict check, which runs on every push to every branch. Scheduled jobs also run: usage alerts every six hours, and the board sync and project check daily.

## Every check and what it costs

Every job runs on standard Linux (`ubuntu-latest`), the cheapest full-size machine. There are no Windows or macOS jobs. Average minutes are billed minutes per run, Dec 28–31, where GitHub rounds each job up to a whole minute.

| Check | Agent | Trigger | Runner | Avg minutes | Value | Could be cheaper? |
| --- | --- | --- | --- | --- | --- | --- |
| Test suite, shellcheck, JSON (unit and script tests, linting) | None (CI) | Ready PR; push to main | Linux | 3.0 | High | Yes: one script takes most of the time |
| Full test suite again | Hyma | Release or hotfix PR | Linux | 10.4 | Medium: repeats CI | Yes: largest single waste |
| Story review by Claude Sonnet | Hyma | After her test run | Linux | 1.4 | High | No |
| "Is it time?" | Hyma | After CI, after Security, and on report comments | Linux | 1.2 | Low | Yes: usually 5 seconds, billed as 60 |
| Yellow "waiting" mark | Hyma | Release PR | Linux | 1.0 | Low | Yes: small runner |
| Green or red mark | Hyma | Her report comment | Linux | 1.0 | High | Yes: small runner |
| Attack review (14 attacks, 8 rules) | Vera | Security stories | Claude session | 0 | High | Already free of minutes |
| Secret scan, full history (gitleaks) | None (Security) | Ready PR; push to main | Linux | 1.0 | High | Yes: small runner |
| Rulebook and model check | None (CI) | Ready PR; push to main | Linux | 1.0 | Medium | Yes: combine with another job |
| Release gate | Justin | Feature PR, each push | Linux | 2.4 | High | Yes: it is billed while it waits |
| Look again after a report | Justin | Vera, Marie or code review comment | Linux | 2.4 | Medium | Yes: same waiting problem |
| Merge conflict check | Justin | Every push, every branch | Linux | 1.0 | Medium | Yes: 20 of its 27 seconds are a pause |
| Usage alerts, board sync, daily check | Dan | Schedule | Linux | 1.0–1.7 | Low to medium | Yes: small runner |

What this means for coverage:

- **Static code analysis (SAST):** none beyond shellcheck.
- **Dependency scanning:** none in Agent Hub's workflows. The app template has an advisory audit.
- **AI calls:** only Hyma's story review. It uses your Claude plan, not a pay-per-use key. The Claude step itself typically takes about 30 seconds and has taken up to 4 minutes.
- **Parallel jobs:** yes. CI runs eight scripts at once; Hyma's run does four.
- **Canceling old runs:** yes, for CI, the secret scan, the gate and Hyma.
- **Caching:** none in Agent Hub, and little to gain, because checkout and setup take about 2 seconds.

## Where the minutes go

| Workflow | Minutes, December 18-30 | Share |
| --- | --- | --- |
| CI (tests, rulebook) | 502 | 24% |
| Hyma in GitHub | 469 | 23% |
| Release gate | 364 | 18% |
| Merge conflict check | 277 | 13% |
| Secret scan | 165 | 8% |
| Hyma status and result | 152 | 7% |
| Scheduled jobs | 88 | 4% |
| Releases and other | 41 | 2% |

A fresh count from GitHub's raw job records gives 2,058 minutes, the same as issue #164. Only about 1,013 of those were real running time. The rest is rounding: 1,064 of 1,460 jobs finished within 30 seconds, and each was billed as a full minute.

| Branch type | Minutes | Share |
| --- | --- | --- |
| Feature branches | 1,015 | 49% |
| Hyma, started by other checks finishing | 427 | 21% |
| Release branches | 198 | 10% |
| `main` | 125 | 6% |
| Other branches | 111 | 5% |
| Started by report comments | 104 | 5% |
| Scheduled | 78 | 4% |

GitHub files Hyma's follow-on runs under `main`, so they cannot be split cleanly by branch. Before December 30 she also checked feature pull requests, so her share there is now lower.

The pace swings a lot. Quiet days cost 5 to 7 minutes. December 15–17 alone cost 1,971, and the repo's own notes say the free allowance ran out on December 17.

## Why it is slow

1. **One test script sets the pace.** `test-release-gate.sh` took 248 seconds in a recent run. The next slowest took 84. Everything else finishes and then waits for it. Only 12 of the last 49 merged features changed the script it tests.
2. **Hyma runs that slow script five times.** CI saves its result and shares it with four other scripts. Hyma's run lacks that shortcut, so each of the four runs it again. Her test run typically takes about 9 minutes and reached 20 before being canceled.
3. **The same tests run up to four times.** Feature pull request, release pull request, Hyma, then `main` after the merge.
4. **The gate is billed for waiting.** It checks every 30 seconds until the other jobs finish, typically for just over 2 minutes.
5. **It is getting slower.** The typical CI test job went from 112 seconds on December 28 to 188 on December 31.

For you, that means about 3 to 5 minutes of checks per feature push, and 7 to 21 minutes for Hyma on a release.

## Gaps found along the way

- **The usage alarm is unplugged.** The daily check says its token cannot read billing, so the 50%, 75% and 90% alerts cannot fire. It needs the read-only "Plan" permission.
- **Dependencies are not audited here.** The security workflow says the repo has none, but `training/` now has npm and Python packages.
- **Three workflow steps are not pinned to an exact version.** Two use `actions/checkout@v4`; Hyma's uses `claude-code-action@v1`, in the job that holds your Claude secret.

## Private with strong checks is possible

It is not impossible, and it is not expensive. At the recent pace, with nothing fixed, Agent Hub would use about $28 of compute a month. GitHub Free covers $12 of that and Pro covers $18.

GitHub now sets the allowance in dollars, not minutes. That matters because a small runner costs a third as much, so the same allowance lasts three times longer.

|  | Free | Pro |
| --- | --- | --- |
| Included each month, all private repos combined | [$12](https://docs.github.com/en/billing/reference/product-usage-included) | [$18](https://docs.github.com/en/billing/reference/product-usage-included) |
| Standard Linux minutes ([$0.006](https://docs.github.com/en/billing/reference/actions-runner-pricing) each) | 2,000 | 3,000 |
| Small Linux minutes ([$0.002](https://docs.github.com/en/billing/reference/actions-runner-pricing) each) | 6,000 | 9,000 |
| Protected `main` in a private repo | No | [Yes](https://docs.github.com/en/get-started/learning-about-github/githubs-plans) |
| Environment secrets in a private repo | No | [Yes](https://docs.github.com/en/actions/how-tos/deploy/configure-and-manage-deployments/manage-environments) |

Public repos and self-hosted runners remain free of Actions charges. Past the allowance, GitHub bills the extra unless a budget is set to stop usage.

**Switching to private on the Free plan would break Hyma.** Her Claude secret lives in a protected environment. GitHub ignores those in private repos on Free, so she could not run. `main` would lose its protection too. That is the real reason to buy Pro, more than the extra $6 of compute.

**The slowest test may not finish on a private machine.** On December 31 it was cut off at its 5-minute limit on a 2-processor machine that ran the whole suite. Alone it took about 3.5 minutes. Split it or speed it up before going private.

**Private also means a slower machine.** The same runner has [4 processors in a public repo and 2 in a private one](https://docs.github.com/en/actions/reference/runners/github-hosted-runners). Fix the slow tests before switching.

**Private is not a time machine.** Anything already copied while the repo was public stays copied.

## Nine strategies compared

Savings are estimates against the current setup.

| Strategy | Pros | Cons | Savings | Security and QA risk | Effort | Works in other repos | Verdict |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 1. Tune the current setup | Faster and cheaper; keeps every check | Touches the gate, so it needs careful tests | About 65% of cost, 37% of minutes | Low | Small to medium | Yes, through the template | **Do first** |
| 2. Tiered checks | Quick on features, full on releases | A bug can surface later, at release | Mostly time: about 2 minutes per feature push | Low if releases stay full | Small; mostly built | Yes; the template already splits them | **Do, finish it** |
| 3. Self-hosted runner | No GitHub charge | You maintain a machine; it must be on; never use it for public repos | Up to 100% of the bill | Medium to high: PR code runs on your hardware | Medium, then ongoing | Added repo by repo on a personal account | Skip for now |
| 4. Pay GitHub | No work; Pro restores protections | Larger runners need a Team plan and never use the allowance | None; covers $18 | None | Tiny | Yes, one shared allowance | **Pro yes, larger runners no** |
| 5. Local runs and hooks | Instant feedback | Hooks can be skipped; your PC is Windows and slower on these scripts | Few minutes, fewer failed pushes | High alone, none as an extra | Small | Yes | Keep as an extra |
| 6. Outside CI | CircleCI's free plan has [30,000 credits](https://circleci.com/pricing/), about 3,000 medium Linux minutes | Second system; the gate, Hyma and secrets are built on Actions | Up to 100% of heavy tests | Medium: another company holds access | Large | Poorly | Skip |
| 7. GitHub's security tools | Dependabot alerts are included in all plans | In private repos, secret scanning costs [$19](https://github.blog/changelog/2025-04-01-github-advanced-security-is-here-for-github-team-organizations) and code scanning $30 per committer a month, on Team or higher | None | Low | Small | Yes | **Dependabot yes, rest no** |
| 8. Shared workflow | Fix once, every repo gets it | A private Agent Hub can only share with private repos | None directly; stops waste being copied | Low if pinned to a version | Medium | Best of all | **Do second** |
| 9. Test only what changed | Very fast features | An AI choosing tests can choose wrong | Included in 1 and 2 | Medium with AI, low with fixed rules | Small with fixed rules | Yes | **Fixed rules only** |

Vera does not overlap with GitHub's scanners. They look for known patterns; she tries real attacks. Gitleaks already covers secret scanning for free.

## Recommendation: fix, then Pro, then private

**This week: quick wins, no check removed**

1. Give Hyma's test run the same shortcut CI has, and run eight scripts at once. Target: about 9 minutes down to 4.
2. Run the slow gate test on a feature only when the gate's code changed. Always run it on releases. Target: feature CI near 90 seconds.
3. Move short jobs that do not wait to the small runner (`ubuntu-slim`), after a trial run confirms the tools they need are there.
4. Run the merge conflict check on pushes to `main` and release branches only. The gate already checks each feature for conflicts.
5. Reconnect the usage alarm and count in dollars.

**Next two to four weeks**

1. Have GitHub wake the gate and Hyma when checks finish, instead of paying them to wait. Then move them to the small runner, which stops any job at 15 minutes.
2. Combine the rulebook check and secret scan into one job.
3. Pin the three loose workflow steps and add a dependency audit for `training/`.
4. Buy Pro, set a budget that stops overspending, then switch to private.
5. Hold `feature/vera-in-github` until the first item is done, so it does not copy the waiting pattern.

**Expected use per 30 days, if private**

| Pace | Today | After this week | After next steps |
| --- | --- | --- | --- |
| Typical (Dec 18–30) | 4,735 min, $28 | 4,059 min, $18 | 2,988 min, $9 |
| Busy (Dec 15–31) | 8,056 min, $48 | 7,065 min, $31 | 4,827 min, $16 |
| Busy, tests 60% slower on the private machine | 8,764 min, $53 | 7,506 min, $34 | 5,268 min, $19 |

The typical pace ends up inside even the Free allowance. A busy month lands around Pro's $18.

**Other repos**

1. Prove the changes in Agent Hub for a week.
2. Turn CI, the secret scan and the gate into shared workflows. The backlog already has this story: `shared-checks.feature`.
3. Move one repo at a time to a short file that calls Agent Hub's version: `agent-hub-dashboard`, then `fieldnotes-ai`, then `kaizen`. Fitness Tracker has no code checks to move yet.
4. Switch the apps and Agent Hub to private together. A private Agent Hub cannot share workflows with public repos.

All private repos share one allowance, so measure the app repos before switching them.

## Decisions for you

- Does Agent Hub need to be private, or only the apps? A public Agent Hub costs nothing and can serve both, but anyone can read its rulebooks, stories and daily reports.
- Approve building this week's quick wins? They change the gate and CI, which your rules say wait for you.

## How to count again

So a later count compares like with like:

1. List every Actions run for the days you want: `repos/jmysterio/agent-hub/actions/runs?created=<day>`.
2. For each run, list its jobs with `filter=all`, so re-runs count too.
3. A job's time is `completed_at` minus `started_at`, rounded up to a whole minute. Leave out skipped jobs. That's how GitHub bills a private repo.
4. Add them up by workflow, by job and by branch type. `.github/scripts/usage-check.sh` counted a day's total the same way; it was removed on 2026-12-31 (`retire-usage-alerts.feature`), and git history keeps it.

**The numbers to beat**

| What | Before, December 2026 |
| --- | --- |
| Minutes, December 18-30 | 2,058 (158 a day) |
| Minutes, December 15-17, the busiest days | 1,971 |
| CI test job on a feature, typical | 112 seconds on December 28, 188 on December 31 |
| Hyma's check of a release, start to finish | 7 to 21 minutes |
| Hyma's reports in GitHub | 17: 4 passes, 13 fails |
| Why those 13 failed | 7 no story linked, 5 setup or paperwork, 1 failing test |
| Vera's reports | 47: 27 passes, 20 fails |
| CI runs that finished | 559: 531 green, 28 red |

## Verified and inferred

**Verified in the code, run history or GitHub's settings**

- Agent Hub, Kaizen, Fieldnotes, Fitness Tracker and the dashboard are all public today.
- All triggers, checks, runner types and time limits above, read from `main` on December 31.
- All past minutes and run times, from 3,781 runs.
- Hyma's test run repeats the slow script, and Vera has no workflow on `main`.

**Inferred or estimated**

- Every "after" number. They replay real December jobs with the changes applied. They assume Hyma's test run drops 55%, the slow part of feature CI drops 55%, and waiting jobs shrink to 1 minute.
- The 60% slowdown on a private machine is a guess. It needs one trial run.
- High, medium and low value ratings are judgment.

**Not checked**

- Your actual GitHub bill and plan. No token here can read billing.
- Minutes used by the other repos.
- The current price of Pro for a personal account. Confirm it on GitHub's billing page before buying.
- Whether `ubuntu-slim` has every tool these jobs use.

## Sources

- [Issue #164: Agent Hub minutes log](https://github.com/jmysterio/agent-hub/issues/164)
- [GitHub's plans](https://docs.github.com/en/get-started/learning-about-github/githubs-plans)
- [Usage included with each plan](https://docs.github.com/en/billing/reference/product-usage-included)
- [Actions runner pricing](https://docs.github.com/en/billing/reference/actions-runner-pricing)
- [GitHub-hosted runners](https://docs.github.com/en/actions/reference/runners/github-hosted-runners)
- [Managing environments](https://docs.github.com/en/actions/how-tos/deploy/configure-and-manage-deployments/manage-environments)
- [Sharing workflows from a private repo](https://docs.github.com/en/actions/how-tos/reuse-automations/share-across-private-repositories)
- [GitHub security product pricing](https://github.blog/changelog/2025-04-01-github-advanced-security-is-here-for-github-team-organizations)
- [CircleCI pricing](https://circleci.com/pricing/)

GitHub's plans page was read directly. The other GitHub and CircleCI pages were read as search extracts on December 31, 2026.
