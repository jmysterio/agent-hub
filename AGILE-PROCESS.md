# Agile build process

How an idea becomes working software in my projects: who does what, in what order, and what stops the work.
This file stands alone. It is written for me (the product owner) and for the AI agents that do the work, and can be shared for review.

**Status:** this is the target process. The agents and rules marked _(planned)_ are written as user stories and not built yet.
Branch and release mechanics are summarised here; each repo's `DEVOPS.md` holds the exact rules and wins if the two disagree.

## 1. The team

One person (me) and seven AI agents. Each agent has a rulebook file named after its role, so a name can change without renaming files.

| Agent | Role | What it does | Model |
|---|---|---|---|
| **Okufre** | Solution architect | Turns my rough ideas and every new GitHub issue into user stories with a solution. Tags each story visual or not, marks hard stories, sets merge order when stories overlap. | Opus |
| **Jesse** | Developer | Builds one approved story at a time on its own branch (from Marie's design when the story has one) and opens its pull request into the release branch. Fixes what QA, design or checks send back. Never makes or updates saved screenshots. Rulebook: [`agents/developer.md`](agents/developer.md). | Sonnet; Opus only on a story Okufre marked hard |
| **Hyma** | [QA](agents/qa.md) | Checks every scenario of a story on Jesse's pull request, plus its GitHub checks; her report goes on the pull request (section 5). Starts each check in a fresh session with only the story, its scenarios, the code diff and the check results. Never opens a pull request it checks. Confirms the screenshot check passes on visual pull requests. Sends failures back to Jesse. | Sonnet |
| **[Marie](agents/design.md)** | Design | Designs a `# Design first` story on its branch before Jesse builds it, never touching code. Reviews visual stories with the Impeccable design tool against the project's design file and sends fixes to Jesse instead of editing his files. Owns the saved (baseline) screenshots: makes them for a new screen's screenshot test and updates them when a story is meant to change a screen. | Sonnet |
| **[Vera](agents/security.md)** | Security | Attacks a test copy of every security story after Jesse builds it and before Hyma checks it. Tries what applies of my eight rules and 14 attacks (`guides/security.md`) and sends every hole back to Jesse. Never edits code, and never touches a live app or real people's data. | Sonnet; Opus only for a launch check |
| **Justin** | Release manager | Cuts release branches, opens the release pull request into `main` after the first feature merges, writes release notes, tells me when a release is ready, suggests rollbacks with a summary. Merges each checked feature pull request into the release branch with a merge commit (section 5). Gets merge conflicts on open pull requests fixed by Claude (section 7). Never merges into `main`. More jobs may come later. | Haiku; Sonnet only to write a rollback summary |
| **Dan** | Project manager | Writes my morning brief: the order from `priorities.md`, story status, backlog, issues. Never sets the order, makes branches or decides for me. | Sonnet or higher |

No agent ever uses the Fable model (cost). Each agent's model is set by family name, with no version number, in the front matter at the top of its rulebook, and a CI check that runs with the Rulebook check (`.github/scripts/model-check.py`, expected models in `.github/models.json`) fails on a wrong or missing model or on Fable.

**Me (product owner):** I say what I want and why, approve stories by merging them, own the order in `priorities.md` (my word overrides it), review every release into `main`, and make the decisions agents flag for me.

## 2. Words

- **Intent:** my rough idea, in any form (a voice note, a few bullets).
- **User story:** an intent made precise: "As a … I want … so that …", acceptance criteria in Gherkin (Given / When / Then), and a test script with one line per scenario.
- **Release branch:** `release/YYYY-MM-DD`, cut from `main` when work needs one and none is open. Only one is open at a time, and it can stay open for several days: all feature work merges into it first, even while its release pull request waits for my review, until I merge that pull request into `main`. A second one cut the same day, after the first already merged into `main`, gets a letter: `release/YYYY-MM-DDb`, then `c`.
- **Feature branch:** off the release branch. A story on its own (`# Epic: none`) gets `feature/<story-name>`. An epic gets one branch, `feature/<epic's short name>`, for all its stories, and each story is one commit on it (my call, 2026-12-18, so an epic starts one round of GitHub checks, not one per story). Every story's `# Branch:` line names its branch.

## 3. Story flow and status

```
Intent → Okufre writes story ─────────────────────┬→ I merge it (approval) → ordered by priorities.md (Dan reports it)
Issue (no decision needed) → Okufre writes fix story ─┘
→ Marie designs first (design-first stories only) → Jesse builds and opens a pull request into the release branch
→ Marie reviews (visual only) → Vera reviews (security only) → Hyma checks it
→ release gate checks, then Justin merges it (now Done) → Justin's release pull request → I merge into main
```

**One home for status** _(planned)_: once the board is live (the "Agent Hub stories" board exists and Dan's board sync, `.github/workflows/project-board.yml`, has my token and board link; the sync itself is built), the board's Status field is the only place a story's status is kept. Dan's sync works out each status (from the table below) and writes it to the board; the morning brief, the README and every rulebook read status from the board and keep no copy. Each repo's `docs/requirements/stories.md` then lists stories and their files only, and its Status column is dropped (a manual follow-up I approve, once the board is live). A story file's `# Status: draft` / `approved` line is not a story status: it only says whether I've approved the spec, and stays. A story on `main` is approved even if that line still says draft; Jesse sets it to `approved <date it reached main>` when he starts building (`/start-feature`, step 0b).

Until then, the row in each repo's `docs/requirements/stories.md` holds only the early words (Backlog, or Ready to build on a new row). Everything after Ready to build comes from GitHub, so nobody writes it and nothing changes on a release branch to mark a story Done (my yes, 2026-12-17):

| Status | Meaning | Where it comes from |
|---|---|---|
| Planning | Story written, not yet on `main` (waiting for my approval). | Where the file is |
| Backlog | Approved but parked by me. | Me (the only word written by hand) |
| Ready to build | Approved (merged into `main`), not started. | The merge |
| In progress | Being built right now on its branch (its `# Branch:` line); no pull request yet, or only a draft, so not ready for my review. An epic's stories share its branch, so they move together. | GitHub: the branch has build work on it |
| Review ready | Built and waiting for my review: its build pull request is open and marked ready. | GitHub: the open pull request (not a draft) |
| Done | Its build pull request merged into a release branch or `main`. | GitHub: the merge |

A build pull request changes something outside `docs/requirements/`; one that only writes the story never counts. Old rows that still say In progress, Building, Review ready or Done count as Done. Dan never hands a Done story to Jesse again. The full rule is under **Story status** in `agents/project-manager.md`.

These six are the only statuses. There is no "In review".

## 4. Writing stories (Okufre)

1. Take the intent as it comes. Size it: a small fix needs no story; a feature is up to three small stories; a feature that needs four or more stories is an epic (my call, 2026-12-15), with a short name on every story's `# Epic:` line, its stories in build order, and the same `# Branch: feature/<epic's short name>` line on every one of them. **Small slices** (my call, 2026-12-15): every story can be built, tested and merged on its own and leaves the app working; bigger work becomes several small stories in build order, never one big story.
2. Interview first: Okufre's five questions, then Marie's five when it has a screen (`agents/solution-architect.md` and `agents/design.md`, **The interview**), skipping any my request already answers. Then draft, then ask at most three questions per story, and only ones that change behavior, data or architecture. Never invent numbers.
3. Each story file has header lines: status, epic, out of scope, anything on the sensitive list (database, sign-in, secrets, CI, deploy, paid services, big dependencies), branch, and:
   - `# Visual: yes/no`: yes when building it changes a file on the repo's visual list (the same list the release gate uses).
   - `# Security: yes/no`: yes when it touches anything on the list in `guides/security.md`, **When a story is a security story**, so Vera reviews it (section 5, item 4).
   - `# Labels: needs-approval, visual-change`: on any visual story; `sensitive-change` instead (or as well) when it names something on the sensitive list.
   - `# Design first: yes` _(planned)_: the story needs a new look (a new screen, layout or colors), so Marie goes first (section 5, item 2).
   - `# Hard: yes`: lets Jesse use Opus.
   - `# Files:`: files the story expects to touch; a fourth open story on the same file gives all four a `# Merge after:` line (section 10).
   - `# From:` and `# Why:`: where it came from and why it's needed, one line each, which Dan reads in the brief.
   - `# From issue: #<n>`: when written from a GitHub issue, right under the `# Status:` line (`agents/solution-architect.md`, **From an issue to a story**).
4. Okufre opens a pull request with the story. **My merge into `main` is my approval.** That includes fix stories written from GitHub issues (my call, 2026-12-15): Okufre opens them in the morning check, Dan reads them to me, I merge them, and they're Ready to build once they reach `main`.

## 5. Building (Jesse, Marie, Vera, Hyma)

1. **Who starts Jesse:** the morning check, after the brief, hands him each story that became Ready to build since the last check (`agents/project-manager.md`, **Handing stories to Jesse**), or I say "build it" in the chat to start him at once. At about 12:13 PM Eastern the noon check hands him every story that became Ready to build since the morning, with no approval from me (`agents/project-manager.md`, **Noon story check**; my call, 2026-12-17). Starting him doesn't run Claude inside GitHub Actions.
   Jesse picks the next approved story in the order `priorities.md` gives (projects in its order, then the stories it names, then each project's `stories.md` rows top to bottom; my word overrides it; an `urgent` story always comes first, see section 8), builds it on the branch its `# Branch:` line names, off the release branch (that branch is how its status is found), with tests named after the scenarios. **An epic is built on one branch:** every story in build order, one commit per story, its message starting with the story's file name, and one pull request for the whole epic.
2. **Marie and Jesse take turns, never side by side** (my call, 2026-12-15), so a story that needs both never gets a merge conflict. One story, one branch, one of them on it at a time:
   - **Okufre flags it:** a story that needs a new look gets `# Design first: yes`, which says Marie goes first.
   - **Marie designs first:** on the story's `feature/<story-name>` branch, before Jesse starts, she adds the design to the story file as a `# Design:` block (layout, colors, a sketch), plus any sketch image under `docs/design/`. She never touches code. Her commit message says the branch is Jesse's now.
   - **Jesse builds from it** on that same branch, after Marie's commit, and nobody else works there meanwhile.
   - **Marie checks after:** visual stories go to Marie, who reviews the screens with Impeccable against her design and the project's design file. She sends her findings to Jesse as fixes to make; she never edits his files. Non-visual stories skip her.
   **Saved screenshots are Marie's.** When a story is meant to change a screen, or adds a screenshot test for a new screen, Marie makes or updates its saved (baseline) screenshot on the same branch after her review. Jesse never touches them, so a screen that broke by accident can't be hidden by overwriting its screenshot. A pull request with new or updated saved screenshots is a visual change and still waits for my approval.
3. **Jesse opens the pull request as a draft** into the release branch right after his first commit, with the `.feature` files linked, and keeps pushing to it. A draft starts no paid checks. **Draft until the work is finished** (my call, 2026-12-18): I can watch the draft grow, and when every story on the branch is built and Hyma passed each one, Jesse marks it ready himself, with no question to me. That starts the checks once: Vera's review on a security story, Hyma's pull request check and the release gate. Justin never merges a draft. The author is always Jesse, so no agent checks its own pull request.
4. **Vera reviews security stories** (my ask, 2026-12-23): when the pull request is ready, and after Marie on a visual one, Vera reviews it before Hyma does if any story on it says `# Security: yes`. In a fresh session she attacks a test copy with made-up data, using what applies from `guides/security.md`. A story tagged `# Security: no` skips her. Her report goes on the pull request word for word: `**Vera (Security)**`, then `Security result: pass` or `Security result: fail`, then the full SHA (`agents/security.md`, **Her report**). A fail goes back to Jesse. Only I can accept a risk, in writing.
5. **Hyma checks each story where it's built** (my call, 2026-12-18): after each story's commit, before Jesse starts the next one, Hyma checks that commit where Jesse's session runs, never in GitHub Actions, in a fresh session with real runs, as below. A local fail goes back to Jesse on the same branch and counts toward the retry cap. Her local reports go into the pull request's description when it's marked ready. So GitHub's paid checks run once per pull request, and a local pass never replaces her pull request check: Justin still merges only on her `QA result: pass` on the pull request's newest commit (`agents/qa.md`, **When she checks**).
   **Hyma starts fresh.** Jesse and Hyma use the same model, so they share blind spots. Hyma checks each pull request in a new session and is given only the story file, its scenarios, the code diff and the GitHub check results. She never sees Jesse's session, reasoning or notes, and the pull request description's claims are not evidence.
   **Hyma runs real tests.** A scenario passes only from a run: Hyma's own run of its test, or the GitHub check that runs it. Reading the code never counts. A scenario with no test she can run is marked "not verified" and goes back to Jesse to add one.
   **Hyma's checks:** every scenario passes from a run, and the repo's automated GitHub checks on the pull request are green, the screenshot check included on visual pull requests and the rulebook check on Agent Hub pull requests. Any failure sends the work back to Jesse.
   **Hyma's report:** Hyma has no GitHub account, so the session that started her posts her report on the pull request word for word. It starts with `**Hyma (QA)**`, then a line `QA result: pass` or `QA result: fail`, the full SHA of the commit she checked, and one line per scenario with the run that proves it. A report for an older commit doesn't count. A workflow then turns the "Hyma (QA)" check on that commit green or red, as `agents/qa.md` says ("Her report").
   **Docs stories need a run too:** a story that only changes docs (words or diagrams) is tested by a script, for example one that draws each Mermaid diagram with `mmdc` and checks it names what the scenarios say. Reading the file doesn't count.
6. **The release gate's checks:** the pull request targets the open release branch (never `main`); Vera passed its newest commit when a story on it is a security story (its `# Security:` line says anything but no, on `main` or on the branch); Hyma passed it; GitHub checks are green; no merge conflicts and the branch is up to date with the release branch; merge commit, never squash; an approved story; a code review comment naming the newest commit (`Ponytail review:`, or `Code review:` from a session without Ponytail) and listed tests; no open critical Dependabot alerts; within the three-per-file limit (a story's `# Merge after:` line waits until what it names has merged; without one, a fourth open pull request on a file in its `# Files:` line fails); in Agent Hub, the **Rulebook check** is green. The agents run on these markdown files, so a mangled one stops them: the check fails on a broken link, a named file that's gone (like `agents/<name>.md` in backticks), or a missing section an agent needs (each agent file needs Rules, Lessons and Changelog, and the sections listed in `.github/rulebook.json`). It's a plain script in the free GitHub checks, with no Claude. Changing the list of required sections is a `.github/` change, so it waits for me. Any failure: nothing merges, and the work goes back through the loops; a red required check also gets a `bug` issue from the gate, naming the check (one per check and pull request).
7. **Merge, by Justin:** GitHub's auto-merge stays off (I won't pay for it). Justin merges a feature pull request into the release branch, with a merge commit and never a squash, once all of these name its newest commit: Hyma's `QA result: pass`, every required CI check green (the rulebook check included), and the release gate's newest comment saying it would merge (or merged it). He merges that exact commit, so nothing pushed after the checks slips in. Nothing waits for me.
   - **Ready-to-merge alert** (my call, 2026-12-18): when a pull request has passed every gate check on its newest commit and only a merge is left (Justin's, or mine on a `needs-approval` pull request), the release gate opens one issue, `Ready to merge: <title> (#<n>)`, labeled `ready-to-merge`, and GitHub emails it to me. So it merges before new pushes run its checks again. Never two for one pull request. The gate closes it when it merges the pull request; Justin closes it when he does.
   - **Except `needs-approval`:** visual and sensitive changes go through all the same checks, then wait for my approval. Every such change carries two kinds of label: `needs-approval`, plus a type label, `visual-change` or `sensitive-change` (both if it's both). One exception: a story pull request from an issue holds only a story, so it carries `needs-approval` and `user story`, with no type label (Okufre puts both on the pull request; `user story` never goes on a story's `# Labels:` line). For every other story, Okufre puts its labels on the story's `# Labels:` line; the release gate puts the same GitHub labels on its pull request, and on any pull request whose changed files touch the visual or sensitive list even if the story didn't say so.
   - **How Justin can't skip my approval:** Justin never merges a pull request labeled `needs-approval`, and the gate's comment says it waits for me. I approve by taking the label off myself (or telling Claude to); the gate looks again and Justin merges it. Or I merge it myself. No agent takes the label off on its own.
8. **Dan** is told every time Vera, Hyma or the release gate passes or fails a story and every time a feature merges, and lists them in the morning brief with every open `needs-approval` story and pull request and its type label.
9. Phone apps still get my own phone check on visual changes.

## 6. The two loops and the retry cap

- **Loop 1, failed check:** a failure from Vera, Hyma, Marie or the release gate goes back to Jesse, who fixes it on the same branch and pull request (`agents/developer.md`, **When a check fails**). The one exception: a red screenshot check on a screen the story is meant to change goes to Marie, who updates the saved screenshot.
- **Retry cap:** Jesse gets three fixes and counts them on the pull request (my call, 2026-12-17; it was two). If the check fails a fourth time, the work stops and comes to me with what failed each time. The story becomes a `bug` issue.
- **Loop 2, I reject:** if I close a pull request with a comment on GitHub, or tell Claude by voice (Claude posts my reason as a comment, word for word), the reason goes to Okufre, who updates the story (`agents/solution-architect.md`, **When I reject a pull request**). If I give no reason, Claude asks me why first.

## 7. Release and versioning

- **Release gate:** the checks in section 5, run on each feature pull request into the release branch as a GitHub check. It comments what stopped it when it fails. For now it only reports, and Justin merges once its newest comment says it would. `needs-approval` pull requests wait for me.
- **Release pull request:** Justin opens it from the release branch into `main` once the first feature merges, **as a draft** (my call, 2026-12-18), keeps the notes current, and tells me when every feature is in. It stays a draft while I'm still adding to the release, so merging features into it runs no checks on it. When I'm done adding, I mark it ready, which runs its checks once (the full ones too), then I merge it. In Agent Hub its description starts with a short **In plain English** summary in vibe-coder words: which stories went in, which agents' rules changed, and anything rolled back. Justin updates it each time another feature merges. **Only I merge into `main`.** Claude never pushes to `main`.
- **Merge conflicts:** when an open pull request gets a merge conflict (for example after I merge things in the wrong order), Justin's merge conflict check comments on it tagging @claude, and Claude merges the base branch into that pull request's branch with a merge commit and pushes. No rebase, squash or force-push, never `main`. After two tries in a row, it tags me instead. Needs the `CLAUDE_CODE_OAUTH_TOKEN` secret in the repo (`agents/release-manager.md`, job 6).
- **Merge commits only;** no squash unless I say so for that pull request.
- **Versions:** every release or hotfix merged into `main` gets a dated version tag (for example `v2026.12.15`, then `v2026.12.15b`), by `.github/workflows/version-tag.yml`. Project repos get the same workflow from `devops/template/`.
- **Shared process:** each project repo follows Agent Hub through a two-file shim (`devops/shim/`, added by `/adopt-agent-hub`): `AGENT-HUB.md`, which names the Agent Hub version it uses, and a Process section in its `CLAUDE.md`. When Agent Hub tags a new version, `.github/workflows/agent-hub-update.yml` opens a one-line update pull request for me to review in each repo listed in `.github/agent-hub-repos.json`. Small per-project tweaks live in that project; shared changes go into Agent Hub. No long-running branches.

## 8. Hotfixes and rollbacks

- **Urgent fixes are on the board too.** An urgent bug becomes a story like any other, labeled `bug` and `urgent`, so it shows on the board and in the brief. Nothing is fixed off the board.
- **The fast lane:** an `urgent` story jumps the `priorities.md` order (Jesse builds it next; `agents/developer.md`, **Urgent bugs**). Nothing else is skipped: Jesse opens the pull request, Hyma checks it in a fresh context with real test runs, and the release gate's checks must be green. Dan lists every open `urgent` story first in the morning brief, with where it stands.
- **Bug not live yet** (only on the open release branch): fixed on `feature/<name>` off the release branch, and Justin merges it when every check passes, like any feature.
- **Hotfix, bug already live on `main`:** fixed on `hotfix/<name>` off `main`, with a pull request into `main` that I review and merge. Justin never merges it and Claude never pushes to `main`. After it merges, Justin merges `main` into the open release branch so the fix isn't lost (`agents/release-manager.md`, job 8).
- **Rollback**: Justin can suggest one as a revert pull request into `main` that I merge. Its description says what happened, what broke, why the rollback is needed and what it will do (`agents/release-manager.md`, job 9). A feature that's only on the open release branch is taken back by a revert pull request into that branch, which I ask Justin for; one that's still an open pull request I just close.

## 9. Issues

### Filing an issue

Vera (security), Hyma (QA), Jesse (developer), Marie (design) and Justin (release manager) open a GitHub issue for any bug, gap or loose end that won't be fixed in the current work. Their rulebooks link here instead of copying these steps.

1. **One label:** `bug` (a defect, or a story that never got resolved), `process` (a gap in how the agents work) or `design` (a design finding left for later).
2. **A signed body:** the body starts with the agent's name and role in bold, for example `**Hyma (QA)**`, says in a sentence or two what's wrong, and links where it was found: the story's `.feature` file, the pull request or the check run.
3. **In the repo where it was found:** `gh issue create --repo <owner>/<repo> --label <label> --title "<short title>" --body-file <file>`, with the body written to a file first, so quotes and line breaks in it come through as written.
4. **No label in that repo yet:** `gh` refuses. Open the issue without it, put `Label needed: <label>` on the line under the signature, and tell me, so I make the labels in that repo. Agents never make a label.
5. **When Justin closes out a release:** a story that came back to me after the three-fix cap, or a rejected pull request that was never reworked, gets a `bug` issue linking the story's `.feature` file (`agents/release-manager.md`, job 5).

### Signing, labels and what happens next

- **Every agent signs its words.** All agents post on GitHub from my account. That's my choice (2026-12-16): no agent gets a GitHub account or app, because there could be dozens of agents. So the bold name line is how I tell an agent's words from mine: each comment, issue and pull request description an agent writes starts with its name, then its role from the team table (section 1) in parentheses, all in bold, the role in title case, for example `**Hyma (QA)**`. The seven: `**Dan (Project Manager)**`, `**Okufre (Solution Architect)**`, `**Jesse (Developer)**`, `**Hyma (QA)**`, `**Marie (Design)**`, `**Vera (Security)**`, `**Justin (Release Manager)**`. A name line is a label, not proof: GitHub can't tell an agent's comment from mine.
- Issue labels: `bug` (defects, and stories stuck past the retry cap), `process` (gaps in how the agents work), `design` (design findings left for later), `needs-decision` (waits on me).
- Pull request and story labels: `needs-approval` (waits for my approval), plus `visual-change` or `sensitive-change` for what kind of change it is (both if it's both; see section 5).
- `user story` (my call, 2026-12-15): on every pull request that holds only a user story or docs, no code. Okufre adds it to each story pull request he opens; any agent who opens a story-only or docs-only pull request (Marie, Jesse, Justin) adds it too. It goes on the pull request only, never on a story's `# Labels:` line.
- `lessons` (my call, 2026-12-17): on every pull request that only adds or edits lessons, nothing else. Any agent who opens one adds it, instead of `user story`.
- `urgent` (on an issue, story and pull request): a bug that takes the fast lane (section 8). Okufre adds it when he writes the fix story, or I do. It goes with `bug`.
- Okufre reviews every new issue by the next morning check: either writes a fix story with a proposed solution, links it on the issue and opens it for my review, or labels it `needs-decision` with the question and options and brings it to me. He does this each morning as the first step of the daily check, before Dan's brief: the story only, no code, on its own `feature/issue-<n>-<short-name>` branch with a pull request into the open release branch, so it's in the brief (`agents/project-manager.md`, **Okufre's issue step**). Only issues opened by my account, with no daily cap (my call, 2026-12-15): he keeps going until the Claude usage limit stops him, and the next morning check picks up the issues he didn't reach. The story pull request is labeled `needs-approval` and `user story`; Dan reads its story and every scenario to me in the brief, I merge it, and it's Ready to build once it reaches `main`. This step doesn't run Claude inside GitHub Actions.
- The release pull request that ships the fix says `Closes #<n>`, so the issue closes when the fix reaches `main`.
- **Reported daily, not on Saturday:** every `bug` and `process` issue opened since the last brief is in the next morning brief, with what Okufre did about it (a fix story, or `needs-decision` with its question). Nothing waits for the Saturday review to be reported; that review only looks back over them to improve the agents.

## 10. Limits

- **Work in progress:** up to three open stories may touch the same file (their `# Files:` lines). From the fourth, Okufre gives each of them a `# Merge after:` line, so they merge one after another in a set order.
- **No daily cap on stories started** (my call, 2026-12-15): Jesse keeps building Ready to build stories, in order, until the Claude usage limit stops him. He pushes small commits as he goes, each saying what's done and what's next, so a stop partway through leaves the branch pushed, the story In progress, and a note of where he stopped. The next run finishes that story first.
- **Retry cap:** three failed fixes, then it comes to me (section 6).
- **Waiting on me:** nothing is ever approved for me because I didn't answer. Anything that waits on me (a `needs-approval` pull request, a release pull request into `main`, a `needs-decision` issue, a story to approve, work past the retry cap) is flagged again in the brief after one day. After three days with no word from me, the brief lists its story under Backlog and its pull request stays open but out of the build line; I bring it back whenever I like. Nobody edits the story's row for this: the `Backlog` word in `stories.md` is still only set when I ask.
- **Lessons** (my ask, 2026-12-16: "I just want to make sure we're capturing our daily lessons", so the agents keep improving themselves): an agent writes a lesson the same day, without waiting to be asked, whenever a check fails, a retry happens, I reject a pull request, or a process miss turns up. It's a dated entry in the **Lessons** section of its own rulebook in `agents/`, with one line for what happened and one for the change. Each rulebook keeps at most 10 lessons. They're pruned at the agent review (section 11). Lessons sit beside decisions: a decision is what I chose, a lesson is what went wrong or what we learned. A pull request that only adds or edits lessons gets the `lessons` label (section 9).

## 11. Rhythm

- **Morning brief (daily, Dan):** any open `urgent` story first, with where it stands; new `bug` and `process` issues since the last brief, each with what Okufre did about it; the stories Okufre wrote from issues that morning, every one read in full, word for word (story and scenarios); open pull requests; Vera's, Hyma's and the release gate's passes and fails and the features merged since the last brief; open `needs-approval` stories and pull requests, each with its type label (visual-change, sensitive-change or both); stories by status; the order from `priorities.md` with one line per story on where it came from and why it's needed (work follows that order, so it never waits on my reply; any change Dan would make is only a suggestion, and any override I gave is noted until the file matches); one next task per project; backlog and issue counts; anything waiting on me for a day or more, with how long; what finished; and one metrics line for the last 7 days: stories finished, retries, failed checks, the average time from Ready to build to Done, and step-ins against stories shipped (cost can come later). It stays short enough to listen to in under ten minutes, though the story read-out can run it longer on a busy morning; the full write-up lives in each story file.
- **Agent review (every other Saturday, the first on 2026-12-19):** looks back over the last two weeks (everything in it was already reported in the daily briefs): issues opened by label, the two-week metrics (stories finished, retries, failed checks and the average time from Ready to build to Done, next to the two weeks before) reviewed with me, what the agents got wrong, Dan's scorecard (for each repo Agent Hub runs in, how many times I had to step in against how many stories shipped to `main`, with Hyma's fails beside it; `agents/project-manager.md`, **Scorecard**), and changes to their rulebooks. It also prunes each rulebook's Lessons: duplicates merged, stale ones dropped, a lesson that became a rule moved into the rules, and no more than 10 left. There are no sprints.
  - **Issues it pulls:** every issue labeled `bug`, `process` or `design` opened in the last two weeks, open or closed, in every repo in **Projects tracked** (`agents/project-manager.md`), with `gh issue list --repo <owner>/<repo> --limit 500 --state all --label <label> --search "created:>=<date two weeks ago>"`, once per label. Each is listed with its repo, its label and the agent that opened it (the name in bold at the start of its body; me if it has none). They were already in the daily briefs; here they're read together to suggest changes to the agents' rulebooks, for example a rule that would have stopped the same `process` gap from coming back.
- **Release:** whenever a release branch is ready, Justin tells me and I review it.

## 12. What always needs me

- Approving stories, both from my own ideas and fix stories written from issues (my call, 2026-12-15).
- Merging anything into `main`: releases, hotfixes, rollbacks, version updates.
- Work that failed three fixes.
- The reason when I reject a pull request.
- Issues marked `needs-decision`.
- Visual and sensitive changes into the release branch (labeled `needs-approval` plus `visual-change` or `sensitive-change`), after they pass every check.
- Accepting a security risk Vera found, in writing (`guides/security.md`).
- Anything that spends money.

Nothing on this list is ever approved for me by waiting: after three days it goes back to Backlog (section 10).

**Workaround first** (my ask, 2026-12-17, voice: "I might not know that it's possible to work around"): before any agent hands me a manual step (a setting, a secret, a script to run on my PC, a click on GitHub), it first looks for a way to automate the step or avoid it, and uses that instead. Only steps that truly need me reach me, like saving a secret or merging a release into `main`, and each one comes with one line on why it can't be automated. I don't have to know a workaround exists to get it.

What doesn't wait for me: Justin's merges of checked feature pull requests into the release branch, the build order from `priorities.md`, and handing Ready to build stories to Jesse, in the morning and at the noon check. If I don't want something Jesse built, I close its pull request or ask Justin for a revert.
