# Agent Hub

Renamed from Build Ideas (`jmysterio/build-ideas`) on 2026-12-14. GitHub sends old links here.

The hub for my markdown, context and agent files: what I want to build, in what order, how I build it, and the agents that help me run it.
Claude reads these files from other repos and sessions, so names and paths here stay stable.

## Graphics

How the agile build process looks at a glance. AGILE-PROCESS.md has the words; where a graphic and that file disagree, the file wins. ⏸ marks a stop that waits for me.

### 1. Agile workflow

The whole flow, from an idea or an issue to `main`.

```mermaid
flowchart LR
  I["💡 Intent<br/>(my idea)"] --> OK["Okufre · solution architect<br/>writes the story"]
  OK --> AP["⏸ I merge it<br/>(approval)"]
  IS["🐞 Issue with<br/>no decision needed"] --> FX["Okufre writes<br/>a fix story"]
  FX --> AP
  AP --> D["Order from priorities.md<br/>(Dan · project manager reports it)"]
  AP -. "urgent: first in line" .-> J
  D --> J["Jesse · developer builds"]
  J --> PR["Jesse opens a pull request<br/>into the release branch"]
  PR --> M["Marie · designer reviews<br/>(visual only)"]
  M --> V["Vera · security attacks a test copy<br/>(security stories only)"]
  V --> H["Hyma · QA checks<br/>(fresh session, real test runs;<br/>in Agent Hub: once a week, after the merge)"]
  PR -. "not visual" .-> V
  M -. "not security" .-> H
  PR -. "neither" .-> H
  H --> G["Release gate green:<br/>Justin merges it<br/>(merge commit)"]
  G --> RP["Justin · release manager<br/>opens the release pull request"]
  RP --> MN["⏸ I merge<br/>into main"]
  MN --> DN(["✅ Done"])
  H -. "fail: back to Jesse" .-> J
  V -. "fail: back to Jesse" .-> J

  classDef me fill:#fde68a,stroke:#b45309,color:#111
  classDef done fill:#bbf7d0,stroke:#15803d,color:#111
  class AP,MN me
  class DN done
```

### 2. Branch map

Where work lives, who merges it, and where I review.

```mermaid
flowchart TB
  MAIN[("main")]
  REL["release/YYYY-MM-DD<br/>(cut from main to order by Justin)"]
  FEAT["feature/story-name<br/>(one per story; Jesse builds it<br/>and opens the pull request)"]
  HOT["hotfix/name<br/>(off main)"]
  REV["Revert pull request<br/>(Justin suggests a rollback,<br/>with a summary)"]

  MAIN -- "Justin cuts" --> REL
  REL -- "branch off" --> FEAT
  FEAT -- "Release gate green, and Hyma's pass outside Agent Hub:<br/>Justin merges (merge commit)" --> REL
  FEAT -- "needs-approval<br/>(visual-change / sensitive-change)" --> WAIT["⏸ waits for my approval<br/>(I take the label off)"]
  WAIT --> REL
  REL -- "⏸ release pull request:<br/>I review and merge" --> MAIN
  MAIN -- "urgent bug already live" --> HOT
  REL -. "merge conflict on a pull request:<br/>I'm tagged, and ask Claude to solve it" .-> FEAT
  HOT -- "⏸ pull request: I review and merge" --> MAIN
  MAIN -. "merged back after a hotfix" .-> REL
  REV -- "⏸ I merge" --> MAIN

  classDef me fill:#fde68a,stroke:#b45309,color:#111
  classDef main fill:#bfdbfe,stroke:#1d4ed8,color:#111
  class WAIT me
  class MAIN main
```

Merge commits only, never squash unless I say so. Nothing is ever pushed to `main` directly.

### 3. Story lifecycle

One story from intent or issue to Done, with its board status, labels and the stops that wait for me.

```mermaid
flowchart TD
  A["💡 Intent from me"] --> O["Okufre · solution architect writes the story<br/><b>Planning</b>"]
  B["🐞 GitHub issue<br/>label: bug · process · design"] --> R{"Okufre reviews it in the next morning check:<br/>needs a decision?"}
  R -- "yes" --> ND["label: needs-decision<br/>⏸ waits for me"]
  ND -- "I decide" --> O
  R -- "no" --> FX["Okufre writes a fix story<br/>in a needs-approval pull request<br/><b>Planning</b>"]
  O --> AP["⏸ I merge the story into main<br/>(my approval)"]
  AP --> RB["<b>Ready to build</b>"]
  AP -. "I park it" .-> BL["<b>Backlog</b>"]
  BL -. "I bring it back" .-> RB
  RB --> D["Order from priorities.md<br/>(Dan · project manager reports it)"]
  FX --> AP
  D --> J["Jesse · developer builds on feature/story-name<br/><b>In progress</b>"]
  J --> PR["Jesse opens a pull request<br/>into the release branch<br/><b>Review ready</b>"]
  PR --> V{"Visual story?"}
  V -- "yes" --> M["Marie · designer reviews with Impeccable<br/>and owns the saved screenshots"]
  V -- "no" --> S{"Security story?"}
  M --> S
  S -- "no" --> H["Hyma · QA checks every scenario from real test runs,<br/>in a fresh session, plus the GitHub checks<br/>(in Agent Hub: once a week, after the merge)"]
  S -- "yes" --> VE["Vera · security attacks a test copy:<br/>what applies of the 8 rules and 14 attacks"]
  S -- "launch: first person<br/>but me gets in" --> LC["Vera's launch check on the whole app:<br/>all 8 rules, all 14 attacks, on Opus"]
  VE -- "pass" --> H
  VE -- "fail" --> J
  LC -- "ready" --> H
  LC -- "not ready" --> J
  LC -- "a risk only I can take" --> RISK["⏸ I accept the risk in writing,<br/>or it goes back to Jesse"]
  RISK -- "accepted" --> LC
  M -- "findings" --> J
  H -- "fail" --> J
  H -- "pass" --> G{"Release gate checks"}
  G -- "fail: the gate opens a labeled issue" --> J
  G -- "pass" --> L{"label: needs-approval?<br/>(visual-change / sensitive-change)"}
  L -- "no" --> JM["Justin merges it into the release branch<br/>(merge commit)"]
  L -- "yes" --> MA["⏸ waits for my approval<br/>(I take the label off)"]
  MA --> JM
  JM --> DONE(["✅ <b>Done</b><br/>(its pull request merged)"])
  DONE --> REL["⏸ I merge the release pull request into main"]
  J -. "after 3 failed fixes" .-> CAP["⏸ comes to me<br/>and becomes a bug issue"]
  PR -. "⏸ I reject it, with a reason" .-> O

  classDef me fill:#fde68a,stroke:#b45309,color:#111
  classDef done fill:#bbf7d0,stroke:#15803d,color:#111
  class ND,AP,MA,REL,CAP,RISK me
  class DONE done
```

Board statuses in order: Planning, Backlog, Ready to build, In progress, Review ready, Done. There is no "In review". In progress, Review ready and Done come from GitHub (the story's branch and pull request), so nobody writes them by hand. A rejected pull request goes back to Okufre, who updates the story.

### 4. Agent map

Who owns what, who hands work to whom, and which model each agent runs on. No agent ever uses Fable.

Open [docs/agent-map.html](docs/agent-map.html) in a browser for the one-page version (from your laptop copy; GitHub shows the file's code, not the page).

```mermaid
flowchart TB
  ME(["👤 Me · product owner<br/>approve stories · set the order · merge into main · make decisions"])
  PRI[("priorities.md<br/>the order of work")]

  OK["🧭 Okufre · solution architect<br/><i>Opus</i><br/>stories, issue review by the next morning, merge order"]
  PM["📋 Dan · project manager<br/><i>Sonnet or higher</i><br/>reports the order from priorities.md, morning brief"]
  JE["🛠️ Jesse · developer<br/><i>Sonnet, Opus on hard stories</i><br/>builds one story at a time, opens its pull request"]
  MA["🎨 Marie · designer<br/><i>Sonnet</i><br/>reviews visual stories, owns saved screenshots"]
  VE["🔒 Vera · security<br/><i>Sonnet, Opus for launch checks</i><br/>attacks security stories on a test copy,<br/>launch check before anyone but me uses an app"]
  HY["🧪 Hyma · QA<br/><i>Sonnet</i><br/>checks every scenario from real test runs, fresh session"]
  JU["🚀 Justin · release manager<br/><i>Haiku, Sonnet for rollback summaries</i><br/>release branches, merges checked features, release pull request,<br/>release notes, tags me on merge conflicts, rollbacks"]
  GATE{{"⚙️ Release gate<br/>says when every check is green"}}

  ME -- "intents" --> OK
  OK -- "stories for approval" --> ME
  ME -- "sets the order" --> PRI
  PRI -- "order of work" --> JE
  PRI -. "reads" .-> PM
  OK -- "approved stories" --> JE
  PM -- "morning brief" --> ME
  JE -- "visual work" --> MA
  MA -- "findings" --> JE
  JE -- "security work" --> VE
  VE -- "holes" --> JE
  VE -- "security pass" --> HY
  VE -- "security pass" --> GATE
  VE -- "risks only I accept" --> ME
  JE -- "pull request to check" --> HY
  HY -- "failures" --> JE
  HY -- "screenshot check red on a screen<br/>meant to change" --> MA
  HY -- "QA pass" --> GATE
  GATE -- "ready to merge" --> JU
  JU -- "release pull request" --> ME
  GATE -- "passes, fails, merges" --> PM
  HY & VE & JE & MA & JU & GATE -. "GitHub issues" .-> OK

  classDef me fill:#fde68a,stroke:#b45309,color:#111
  class ME me
```

### 5. Lessons board

How a miss becomes a lesson, and a lesson becomes a rule.

```mermaid
flowchart TD
  W["⚠️ Something goes wrong<br/>(a check fails, a retry, a rejected pull request, a process miss)"] --> L["✍️ The agent writes a lesson<br/>(dated, in its rulebook or the playbook)"]
  L --> D["☀️ Dan reads it in the morning post<br/>(and flags repeats)"]
  D --> R["🗓️ Saturday review<br/>trims the lessons, lasting ones become rules"]
  R -. "fewer repeats" .-> W

  classDef me fill:#fde68a,stroke:#b45309,color:#111
  class R me
```

See [the lessons board](docs/lessons-board.md) for each agent's lessons and repeats.

## Map

| Path | What it is |
|---|---|
| `AGILE-PROCESS.md` | The whole agile build process in one file: the agents, story flow, loops, limits and rhythm. Start here. The graphics above draw it. |
| `DEVOPS.md` | How changes to this repo reach `main`: branches, pull requests, merges. |
| `priorities.md` | What I'm working on, in order. Wins over every other file on order. |
| `ideas.md` | The backlog of things to build later. |
| `manual-setup-log.md` | Every step I did by hand to make Agent Hub work (tokens, secrets, settings, the project board, laptop setup) and the settings the repo depends on. Dan keeps it current. |
| `tools.md` | My tools: what each does, when to use it, and whether it loads on its own. |
| `weak-spots.md` | Old quiz misses and open lessons (learning log). |
| `agents/` | Rulebooks for the agents. One file per agent. |
| `agents/project-manager.md` | Dan. Daily project check and scrum master: what's open, where each project stands, one next task each, plus backlog and completed work. |
| `agents/solution-architect.md` | Okufre. Turns my intents into user stories (Gherkin plus a test script). Merging a story into `main` makes it Ready to build. |
| `agents/design.md` | Marie. Reviews every visual story with Impeccable against the project's design file before QA, designs design-first stories, and owns the saved screenshots. |
| `agents/developer.md` | Jesse. Builds one approved story at a time on its own feature branch, following `/start-feature`'s build steps, and opens its pull request into the release branch. |
| `agents/release-manager.md` | Justin. Cuts release branches to order, checks pull requests into them, merges checked feature pull requests, tags me on merge conflicts, opens the release pull request with its notes, flags what's ready for `main`. A story is Done when its build pull request merges; nobody marks it. |
| `agents/security.md` | Vera. Attacks every security story on a test copy before QA, runs the launch check before anyone but me uses an app, and sends every hole back to Jesse. |
| `agents/qa.md` | Hyma. Checks what Jesse builds against its story, from real test runs in a fresh session, plus its GitHub checks, and sends failures back to Jesse. In Agent Hub she checks merged stories once a week, not each pull request. |
| `guides/` | How I build any app: `build-standards.md`, `design-taste.md`, `phone-apps.md`, `ai-features.md`, `learning.md`, and `playbook.md` (lessons from past builds). |
| `guides/agent-files.md` | How an agent's files are laid out, and what to do when they get too big. Read it before adding an agent. |
| `guides/project-manager/` | Dan's changelog, kept out of his rulebook so his daily checks don't read it. |
| `guides/security.md` | The one page of security rules: eight rules, 14 attacks, the four result words, and what makes a story a security story. Every other file links to it. |
| `scripts/launch-check.py` | Reads an app's `docs/security-check.md` and says ready to launch or not ready, with why. `--new` starts a blank one. |
| `scripts/lessons-board.py` | Builds `docs/lessons-board.md`: each agent's lessons and repeats, and the learning loop. Justin runs it at release close-out. |
| `devops/` | My DevOps kit. `devops/README.md` explains it. |
| `devops/claude-global/` | Slash commands, skills, the git-guard hook and the sections for my global CLAUDE.md, plus `update-my-pc.ps1`, which copies them onto my PC. |
| `devops/template/` | Files `/adopt-devops` copies into each app repo, including `DEVOPS.md`. |
| `devops/shim/` | The Agent Hub shim. `adopt.sh` adds it to a repo (`/adopt-agent-hub`); `uninstall.sh` takes it back out (`/uninstall-agent-hub`), as pull requests I merge. |
| `training/` | The training video tools: settings, checks, and one folder per video with its script and evidence. The skill that uses them is `devops/claude-global/skills/training-video/SKILL.md`. |
| `.github/` | The daily project check: a workflow and its script. |
| `docs/audits/` | Audits kept with their numbers, so a later one can be compared: what the checks cost and how long they took, 2026-12-31. |
| `docs/requirements/` | Agent Hub's own user stories and their list. Every other project keeps its stories in the same folder in its own repo. |

## How the agents connect

- **Order:** `priorities.md` decides. The project manager reads it and never reorders it.
- **Intent to story:** the solution architect writes stories into the project's own repo (`docs/requirements/features/`) and lists them in its `docs/requirements/stories.md`. Merging a story into `main` makes it Ready to build. The morning post lists each project's stories by status (Review ready, Ready to build, Planning), with a backlog count.
- **Story to code:** `/start-feature` (in `devops/claude-global/commands/`) finds a merged story in the project's list and builds it on `feature/<story-name>` (GitHub shows it In progress) with a PR into the release branch.
- **Security:** a story tagged `# Security: yes` goes to Vera before Hyma, and the release gate holds it until she passed its newest commit. Before anyone but me uses an app, she tries every rule and attack in `guides/security.md` on the whole app. Only I can accept a risk, in writing.
- **Code to release:** the release manager cuts the release branch when work needs one, opens the release pull request once the first feature merges, keeps its notes, and tells me when it's ready for `main`. Each story is Done once its build pull request merges, read from GitHub.
- **Tools:** `tools.md` says which tools load on their own. The global CLAUDE.md's Tools section (from `devops/claude-global/claude-md-addition.md`) says when to use each.
- **Rules come from one place:** branches and releases follow each repo's `DEVOPS.md` (this repo's is at the root; the app template is `devops/template/DEVOPS.md`). Agents link to those rules instead of copying them.

## Conventions

- File names are lowercase with dashes. Exceptions: `README.md`, and files in `devops/template/` whose names app repos and GitHub expect (`DEVOPS.md`, `ARCHITECTURE.md`, `PULL_REQUEST_TEMPLATE.md`).
- Paths in every file are written from the repo root.
- Each agent file starts with front matter that sets its model by family name (`model:`, plus a `model_note:` on when another is allowed); a CI check holds it to `.github/models.json` and fails on Fable.
- Each agent file ends with **Lessons** (newest first, at most 10, pruned at the every-other-Saturday agent review) and a **Changelog** (Dan's is in `guides/project-manager/changelog.md`).
- A new agent, or a rulebook that has grown too big, follows `guides/agent-files.md`.
- Story status has one home: the "Agent Hub stories" GitHub board, once it and the board sync exist. Until then it's each repo's `docs/requirements/stories.md`.
- Changes reach `main` only through a release pull request I merge. Claude never pushes to `main`. Justin (release manager) merges a feature pull request into the release branch once Hyma's pass (not in Agent Hub, where she checks merged stories once a week), Vera's on a security story, every required check and the release gate all name its newest commit. GitHub's auto-merge stays off. Visual and sensitive changes still wait for my approval.
