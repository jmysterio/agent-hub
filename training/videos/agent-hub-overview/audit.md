# Audit for the Agent Hub overview

Checked 2026-12-25 against Agent Hub and the dashboard, each on its newest `main`. The commit behind every claim is in `evidence.json`. Nothing was changed in either repo's docs.

## Where the docs disagree with what's there

| # | What a doc says | What's there | What the video does |
|---|---|---|---|
| 1 | `DEVOPS.md`, "What's different here": no `scripts/` | `scripts/` holds `launch-check.py` and `lessons-board.py` | Doesn't mention `scripts/` |
| 2 | Agent Hub's README, Map: `.github/` is "The daily project check: a workflow and its script" | 13 workflows, including the release gate, the board sync and QA | Doesn't describe `.github/` |
| 3 | Agent Hub's README, graphics 1 to 3: Justin merges a checked feature pull request | True in the other repos, where the release gate only reports. In Agent Hub itself the gate merges it (`DEVOPS.md`; `AGILE-PROCESS.md`, section 7) | Says the pull request is merged, not by whom |
| 4 | `priorities.md`: "Build the Agent Hub dashboard" is still to do | The dashboard exists, and its tests pass | Treats it as built |
| 5 | `AGILE-PROCESS.md`, section 3: "One home for status" on the board is planned | The sync workflow exists. Whether the board is live can't be seen from the repo | Says statuses come from GitHub, and doesn't mention the board |
| 6 | The dashboard's `docs/live-github.md`: 165 TypeScript tests | 204. I ran them: all pass. The README's 204 is right | Doesn't give a number |
| 7 | Agent Hub's README never mentions the dashboard or its name | The app calls itself NEON//OPS | Uses NEON//OPS and says it's the dashboard |

None of these makes a sentence in the script false. Fixing the docs is a separate job, if you want it.

## Simplified on purpose

- **The checks in scene 9** are more than Hyma's. Marie reviews visual changes and Vera reviews sensitive ones, and those pull requests also wait for your approval. Scene 9 leaves that out and follows an ordinary story.
- **Your merge into `main`** happens through a release, for stories as well as code. Scene 9 says "you merge the story into main" without the step in between.
- **"Waiting"** is what the amber ring means. In the attention panel it's waiting for you. On a pull request it can also mean that checks are still running, so the script says "something is waiting".

## Things that will go out of date

- Agent status reads Unknown, and Windows is untested. Both come from the dashboard's README. When either changes, `training-video validate` fails on that claim, and scene 10 needs new words.
- The screenshots show version v2026.12.19 in their made-up data. The dashboard's own code hasn't changed since they were taken into its `main`; only its Agent Hub version line has.

## Pictures and rights

- Three screenshots of your own app, all on made-up data, all from the Classic look.
- The Atmosphere look is left out. Its art is built from licensed Adobe Stock photos, and whether that licence covers a public video is an open question.
