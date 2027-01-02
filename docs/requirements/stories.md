# Stories: agent-hub

The solution architect (`agents/solution-architect.md`) adds a row for each story.

| Story | Epic | File | Status | Updated |
|---|---|---|---|---|
| Vera lists every attack up front | none | docs/requirements/features/vera-lists-attacks-first.feature | Backlog | 2027-01-02 |
| A check that never ran says "didn't start" | none | docs/requirements/features/empty-checks-didnt-start.feature | Backlog | 2027-01-02 |
| Trim the lessons every run reads | none | docs/requirements/features/trim-lessons.feature | Backlog | 2027-01-02 |
| Check for merge conflicts only when it matters | lighter-agent-hub | docs/requirements/features/conflict-check-when-it-counts.feature | Ready to build | 2026-12-31 |
| Retire the usage alerts | lighter-agent-hub | docs/requirements/features/retire-usage-alerts.feature | Ready to build | 2026-12-31 |
| Send Agent Hub updates to other repos once a week | lighter-agent-hub | docs/requirements/features/weekly-hub-updates.feature | Ready to build | 2026-12-31 |
| Split the slowest test | lighter-agent-hub | docs/requirements/features/split-gate-tests.feature | Ready to build | 2026-12-31 |
| Cut what Claude has to read and repeat | lighter-agent-hub | docs/requirements/features/lighter-reading.feature | Ready to build | 2026-12-31 |
| Each test runs once, where it counts | none | docs/requirements/features/lean-checks.feature | Ready to build | 2026-12-31 |
| Merged branches get deleted, and Justin makes sure of it | none | docs/requirements/features/merged-branches-delete.feature | Ready to build | 2026-12-31 |
| The push guard and the release gate miss less | none | docs/requirements/features/guard-and-gate-gaps.feature | Ready to build | 2026-12-30 |
| Hyma checks the release once, feature pull requests get a quick check | none | docs/requirements/features/hyma-on-release.feature | Ready to build | 2026-12-28 |
| Push guard knows Agent Hub repos | Agent Hub in every repo | docs/requirements/features/push-guard-shim.feature | Ready to build | 2026-12-28 |
| A merge conflict tags me and starts no Claude run | none | docs/requirements/features/remove-conflict-robot.feature | Ready to build | 2026-12-28 |
| The phone check never touches the live app | none | docs/requirements/features/phone-check-skill.feature | Ready to build | 2026-12-28 |
| Closing a window can't stop the live app | none | docs/requirements/features/live-app-stays-up.feature | Ready to build | 2026-12-28 |
| Workflows get only the rights they need | none | docs/requirements/features/workflow-least-rights.feature | Ready to build | 2026-12-28 |
| The board and the move script read my priorities file as I write it | none | docs/requirements/features/priorities-read-right.feature | Ready to build | 2026-12-28 |
| The release pull request keeps up when I merge by hand | none | docs/requirements/features/release-pr-on-hand-merge.feature | Ready to build | 2026-12-28 |
| Only I open a .env file | none | docs/requirements/features/env-files-are-mine.feature | Ready to build | 2026-12-28 |
| A finished plan goes straight to stories | none | docs/requirements/features/plan-to-stories.feature | Ready to build | 2026-12-28 |
| Hyma matches every scenario to what the build does, and says why a failure happened | Agile build process | docs/requirements/features/hyma-scenario-match.feature | Ready to build | 2026-12-28 |
| A short list to read before you start | none | docs/requirements/features/before-you-start.feature | Ready to build | 2026-12-28 |
| The gate lets requested reverts and lessons-only pull requests through | none | docs/requirements/features/gate-exceptions.feature | Ready to build | 2026-12-28 |
| A deploy tells me which settings to add, and I add them | none | docs/requirements/features/live-settings-check.feature | Ready to build | 2026-12-24 |
| The gate's automatic merge works on real pull requests | Release gate | docs/requirements/features/github-auto-merge.feature | Ready to build | 2026-12-28 |
| Agent Hub updates go into the release branch, one pull request per repo | none | docs/requirements/features/updates-into-release-branch.feature | Ready to build | 2026-12-28 |
| Update pull requests carry what changed | none | docs/requirements/features/updates-carry-more.feature | Ready to build | 2026-12-24 |
| Set up Agent Hub in one run | Agent Hub in every repo | docs/requirements/features/adopt-agent-hub-one-run.feature | Ready to build | 2026-12-28 |
| Tests can't be quietly loosened | Release gate | docs/requirements/features/protect-tests.feature | Ready to build | 2026-12-28 |
| Repo design rules win, and Marie flags every clash | none | docs/requirements/features/marie-design-rule-clashes.feature | Ready to build | 2026-12-28 |
| Every lesson says why it happened and links the proof | none | docs/requirements/features/lesson-root-cause-link.feature | Ready to build | 2026-12-28 |
| Release manager merges feature PRs on its own | Release gate | docs/requirements/features/auto-merge-rule.feature | Done | 2026-12-16 |
| CI runs on feature PRs before the merge | Release gate | docs/requirements/features/ci-on-feature-prs.feature | Done | 2026-12-16 |
| No CI, no auto-merge | Release gate | docs/requirements/features/no-ci-no-auto-merge.feature | Done | 2026-12-16 |
| Practice stories rerun when a rulebook changes | none | docs/requirements/features/practice-stories.feature | Backlog | 2026-12-17 |
| Proof of reviews | Release gate | docs/requirements/features/proof-of-reviews.feature | Done | 2026-12-16 |
| Screenshot checks on visual PRs | Release gate | docs/requirements/features/screenshot-checks.feature | Done | 2026-12-16 |
| Each lesson counts how often it helped | none | docs/requirements/features/lesson-helped-count.feature | Backlog | 2026-12-17 |
| Current with the release branch | Release gate | docs/requirements/features/current-with-release.feature | Done | 2026-12-16 |
| Sensitive changes always wait for me | Release gate | docs/requirements/features/sensitive-changes-wait.feature | Done | 2026-12-16 |
| Dan finds the lessons nobody logged | none | docs/requirements/features/missed-lessons.feature | Backlog | 2026-12-17 |
| Merge commits only | Release gate | docs/requirements/features/merge-commits-only.feature | Done | 2026-12-16 |
| Release notes after the merge | Release gate | docs/requirements/features/release-notes-after-merge.feature | Done | 2026-12-16 |
| A monthly fire drill with a planted failure | none | docs/requirements/features/fire-drill.feature | Backlog | 2026-12-17 |
| Developer agent (Jesse) | Agile build process | docs/requirements/features/developer-agent.feature | Review ready | 2026-12-16 |
| The agent name line is the rule | Agile build process | docs/requirements/features/agent-name-line.feature | Done | 2026-12-17 |
| QA agent (Hyma) | Agile build process | docs/requirements/features/qa-agent.feature | Review ready | 2026-12-16 |
| Design agent (Marie) | Agile build process | docs/requirements/features/design-agent.feature | Review ready | 2026-12-16 |
| Build loops, retry cap and hotfixes | Agile build process | docs/requirements/features/build-loops.feature | Review ready | 2026-12-16 |
| Process diagram in the README | Agile build process | docs/requirements/features/process-diagram.feature | Done | 2026-12-15 |
| Agent Hub first in my priorities | none | docs/requirements/features/agent-hub-first.feature | Done | 2026-12-17 |
| Adopt Agent Hub, with versions | Agile build process | docs/requirements/features/adopt-agent-hub.feature | Review ready | 2026-12-16 |
| Agents file labeled GitHub issues, Okufre turns them into stories | Agile build process | docs/requirements/features/agent-issues.feature | Review ready | 2026-12-16 |
| Okufre and Marie interview me first, Marie uses the Vibe coding cheat sheet | Agile build process | docs/requirements/features/interview-first.feature | Review ready | 2026-12-16 |
| Lessons board: see how the agents learn from their misses | none | docs/requirements/features/lessons-board.feature | Done | 2026-12-17 |
| Repeat lessons become automatic checks | none | docs/requirements/features/repeat-lessons-become-checks.feature | Backlog | 2026-12-17 |
| Process guardrails | Agile build process | docs/requirements/features/process-guardrails.feature | Review ready | 2026-12-16 |
| Merge checks before a feature reaches the release branch | Agile build process | docs/requirements/features/merge-checks.feature | Review ready | 2026-12-16 |
| Project board kept current by Dan | Agile build process | docs/requirements/features/project-board.feature | Review ready | 2026-12-16 |
| Re-run the gate on the pull request itself | Release gate | docs/requirements/features/gate-rerun.feature | Done | 2026-12-17 |
| Update my PC from Agent Hub | Agile build process | docs/requirements/features/update-my-pc.feature | Review ready | 2026-12-16 |
| Test stories say whether to keep or throw away their changes | none | docs/requirements/features/test-keep-throwaway.feature | Backlog | 2026-12-17 |
| Hyma says when a failure was planted on purpose | none | docs/requirements/features/hyma-planted-failure.feature | Backlog | 2026-12-17 |
| One-page visual map of Agent Hub | none | docs/requirements/features/agent-map.feature | Done | 2026-12-17 |
| A short video for each agent | none | docs/requirements/features/agent-videos.feature | Backlog | 2026-12-25 |
| Move older repos onto Agent Hub | Agent Hub in every repo | docs/requirements/features/move-older-repos.feature | Backlog | 2026-12-16 |
| Shared checks from Agent Hub | Agent Hub in every repo | docs/requirements/features/shared-checks.feature | Backlog | 2026-12-16 |
| Take Agent Hub back out of a repo | Agent Hub in every repo | docs/requirements/features/uninstall-agent-hub.feature | Ready to build | 2026-12-17 |
| Hyma's pass shows as a GitHub check | Agile build process | docs/requirements/features/hyma-pass-check.feature | Ready to build | 2026-12-17 |
| Marie's style library | none | docs/requirements/features/marie-style-library.feature | Ready to build | 2026-12-18 |
| One branch per epic, one commit per story | Fewer GitHub minutes | docs/requirements/features/epic-one-branch.feature | Ready to build | 2026-12-18 |
| Draft until the work is finished | Fewer GitHub minutes | docs/requirements/features/draft-until-ready.feature | Ready to build | 2026-12-18 |
| Hyma checks each story where it's built | Fewer GitHub minutes | docs/requirements/features/hyma-local-checks.feature | Ready to build | 2026-12-18 |
| Pull request descriptions I can digest | Fewer GitHub minutes | docs/requirements/features/readable-pr-descriptions.feature | Ready to build | 2026-12-18 |
| Checks run only when they count | Fewer GitHub minutes | docs/requirements/features/checks-only-when-they-count.feature | Ready to build | 2026-12-18 |
| Warn me before the GitHub minutes run out | Fewer GitHub minutes | docs/requirements/features/usage-alerts.feature | Ready to build | 2026-12-18 |
| Tell me when a pull request is ready to merge | Fewer GitHub minutes | docs/requirements/features/merge-ready-alert.feature | Ready to build | 2026-12-18 |
| Release pull requests stay drafts until I'm done adding | Fewer GitHub minutes | docs/requirements/features/draft-release-prs.feature | Ready to build | 2026-12-18 |
| Justin's release jobs run as GitHub Actions | none | docs/requirements/features/justin-to-actions.feature | Ready to build | 2026-12-23 |
| Hyma checks pull requests inside GitHub on Sonnet | none | docs/requirements/features/hyma-in-github.feature | Ready to build | 2026-12-23 |
| One page of security rules | Security agent | docs/requirements/features/security-policy.feature | Ready to build | 2026-12-23 |
| Vera, the security agent | Security agent | docs/requirements/features/security-agent.feature | Ready to build | 2026-12-23 |
| No merge without Vera's pass | Security agent | docs/requirements/features/security-gate.feature | Ready to build | 2026-12-23 |
| The launch check | Security agent | docs/requirements/features/security-launch-check.feature | Ready to build | 2026-12-23 |
| Vera in the README and its graphics | Security agent | docs/requirements/features/security-graphics.feature | Ready to build | 2026-12-23 |
| The release gate reads results, files and order right | Ponytail audit fixes | docs/requirements/features/gate-reads-it-right.feature | Ready to build | 2026-12-24 |
| The push guard reads commands the way git does | Ponytail audit fixes | docs/requirements/features/push-guard-reads-commands.feature | Ready to build | 2026-12-24 |
| Only releases and hotfixes go into main | Ponytail audit fixes | docs/requirements/features/releases-only-into-main.feature | Ready to build | 2026-12-24 |
| The daily check and the board agree on every story | Ponytail audit fixes | docs/requirements/features/daily-check-shares-status.feature | Ready to build | 2026-12-24 |
| Every test runs on every ready pull request | Ponytail audit fixes | docs/requirements/features/every-test-runs.feature | Ready to build | 2026-12-24 |
| A checked script for the overview video | none | docs/requirements/features/training-video-script.feature | Ready to build | 2026-12-24 |
| One finished scene, with a voice and without | none | docs/requirements/features/training-video-scene.feature | Ready to build | 2026-12-24 |
| The complete Agent Hub overview video | none | docs/requirements/features/training-video-overview.feature | Ready to build | 2026-12-24 |
| Delivery to my video folder | none | docs/requirements/features/training-video-delivery.feature | Backlog | 2026-12-25 |
| The video approval holds against rarer tricks | none | docs/requirements/features/training-video-approval-hardening.feature | Backlog | 2026-12-25 |
| Agent files stay small | none | docs/requirements/features/slim-agent-files.feature | Ready to build | 2026-12-24 |
| The board sync works with GitHub issue fields | none | docs/requirements/features/board-sync-issue-fields.feature | Ready to build | 2026-12-27 |
| What each priority and size means | none | docs/requirements/features/priority-and-size.feature | Done | 2026-12-28 |
