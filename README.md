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
  I["💡 Intent<br/>(my idea)"] --> OK["Solution architect<br/>writes the story"]
  OK --> AP["⏸ I merge it<br/>(approval)"]
  IS["🐞 Issue with<br/>no decision needed"] --> FX["Solution architect<br/>writes a fix story"]
  AP --> D["Order from priorities.md<br/>(project manager reports it)"]
  FX --> D
  D --> J["Developer builds"]
  J --> PR["Developer opens a pull request<br/>into the release branch"]
  PR --> M["Designer reviews<br/>(visual only)"]
  M --> H["QA checks"]
  PR -. "not visual" .-> H
  H --> G["Release gate green:<br/>GitHub auto-merges it<br/>(merge commit)"]
  G --> RP["Release manager's<br/>release pull request"]
  RP --> MN["⏸ I merge<br/>into main"]
  MN --> DN(["✅ Done"])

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
  REL["release/YYYY-MM-DD<br/>(cut from main to order by the release manager)"]
  FEAT["feature/story-name<br/>(one per story; developer builds it<br/>and opens the pull request)"]
  HOT["hotfix/name<br/>(off main)"]
  REV["Revert pull request<br/>(release manager suggests a rollback,<br/>with a summary)"]

  MAIN -- "Release manager cuts" --> REL
  REL -- "branch off" --> FEAT
  FEAT -- "QA pass and release gate green:<br/>GitHub auto-merges (merge commit)" --> REL
  FEAT -- "needs-approval<br/>(visual-change / sensitive-change)" --> WAIT["⏸ waits for my approval<br/>(I take the label off)"]
  WAIT --> REL
  REL -- "⏸ release pull request:<br/>I review and merge" --> MAIN
  MAIN -- "urgent bug already live" --> HOT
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
  A["💡 Intent from me"] --> O["Solution architect writes the story<br/><b>Planning</b>"]
  B["🐞 GitHub issue<br/>label: bug · process · design"] --> R{"Solution architect reviews it:<br/>needs a decision?"}
  R -- "yes" --> ND["label: needs-decision<br/>⏸ waits for me"]
  ND -- "I decide" --> O
  R -- "no" --> FX["Solution architect writes a fix story<br/><b>Ready to build</b>"]
  O --> AP["⏸ I merge the story into main<br/>(my approval)"]
  AP --> RB["<b>Ready to build</b>"]
  AP -. "I park it" .-> BL["<b>Backlog</b>"]
  BL -. "I bring it back" .-> RB
  RB --> D["Order from priorities.md<br/>(project manager reports it)"]
  FX --> D
  D --> J["Developer builds on feature/story-name<br/><b>In progress</b>"]
  J --> PR["Developer opens a pull request<br/>into the release branch<br/><b>In review</b>"]
  PR --> V{"Visual story?"}
  V -- "yes" --> M["Designer reviews with Impeccable"]
  V -- "no" --> H["QA checks every scenario<br/>and the GitHub checks"]
  M --> H
  M -- "findings" --> J
  H -- "fail" --> J
  H -- "pass" --> G{"Release gate checks"}
  G -- "fail: the gate opens a labeled issue" --> J
  G -- "pass" --> L{"label: needs-approval?<br/>(visual-change / sensitive-change)"}
  L -- "no" --> JM["GitHub auto-merges into the release branch<br/>(merge commit)"]
  L -- "yes" --> MA["⏸ waits for my approval<br/>(I take the label off)"]
  MA --> JM
  JM --> REL["⏸ I merge the release pull request into main"]
  REL --> DONE(["✅ <b>Done</b>"])
  J -. "after 2 failed fixes" .-> CAP["⏸ comes to me<br/>and becomes a bug issue"]

  classDef me fill:#fde68a,stroke:#b45309,color:#111
  classDef done fill:#bbf7d0,stroke:#15803d,color:#111
  class ND,AP,MA,REL,CAP me
  class DONE done
```

Board statuses in order: Planning, Backlog, Ready to build, In progress, In review, Done.

### 4. Agent map

Who owns what, who hands work to whom, and which model each agent runs on. No agent ever uses Fable.

```mermaid
flowchart TB
  ME(["👤 Me · product owner<br/>approve stories · set the order · merge into main · make decisions"])
  PRI[("priorities.md<br/>the order of work")]

  OK["🧭 Solution architect<br/><i>Opus</i><br/>stories, issue review, merge order"]
  PM["📋 Project manager<br/><i>Sonnet or higher</i><br/>reports the order from priorities.md, morning brief"]
  JE["🛠️ Developer (planned)<br/><i>Sonnet, Opus on hard stories</i><br/>builds one story at a time, opens its pull request"]
  MA["🎨 Designer (planned)<br/><i>Sonnet</i><br/>reviews visual stories"]
  HY["🧪 QA (planned)<br/><i>Sonnet</i><br/>checks every scenario"]
  JO["🚀 Release manager<br/><i>Haiku, Sonnet for rollback summaries</i><br/>release branches, release pull request, release notes, rollbacks"]
  GATE{{"⚙️ Release gate + GitHub auto-merge<br/>merges a feature once every check is green"}}

  ME -- "intents" --> OK
  OK -- "stories for approval" --> ME
  ME -- "sets the order" --> PRI
  PRI -- "order of work" --> JE
  PRI -. "reads" .-> PM
  OK -- "approved stories" --> JE
  PM -- "morning brief" --> ME
  JE -- "visual work" --> MA
  MA -- "findings" --> JE
  JE -- "pull request to check" --> HY
  HY -- "failures" --> JE
  HY -- "QA pass" --> GATE
  GATE -- "features merged" --> JO
  JO -- "release pull request" --> ME
  GATE -- "passes, fails, merges" --> PM
  HY & JE & MA & GATE -. "GitHub issues" .-> OK

  classDef me fill:#fde68a,stroke:#b45309,color:#111
  classDef planned stroke-dasharray: 5 5
  class ME me
  class JE,MA,HY planned
```

Dashed boxes are agents not built yet.

## Map

| Path | What it is |
|---|---|
| `AGILE-PROCESS.md` | The whole agile build process in one file: the agents, story flow, loops, limits and rhythm. Start here. The graphics above draw it. |
| `DEVOPS.md` | How changes to this repo reach `main`: branches, pull requests, merges. |
| `priorities.md` | What I'm working on, in order. Wins over every other file on order. |
| `ideas.md` | The backlog of things to build later. |
| `tools.md` | My tools: what each does, when to use it, and whether it loads on its own. |
| `weak-spots.md` | Old quiz misses and open lessons (learning log). |
| `agents/` | Rulebooks for the agents. One file per agent. |
| `agents/project-manager.md` | Daily project check and scrum master: what's open, where each project stands, one next task each, plus backlog and completed work. |
| `agents/solution-architect.md` | Turns my intents into user stories (Gherkin plus a test script). Merging a story into `main` makes it Ready to build. |
| `agents/release-manager.md` | Cuts release branches to order, checks pull requests into them, opens the release pull request with its notes, flags what's ready for `main`, marks stories Done. |
| `guides/` | How I build any app: `build-standards.md`, `design-taste.md`, `phone-apps.md`, `ai-features.md`, `learning.md`, and `playbook.md` (lessons from past builds). |
| `devops/` | My DevOps kit. `devops/README.md` explains it. |
| `devops/claude-global/` | Slash commands, skills, the git-guard hook and the sections for my global CLAUDE.md. |
| `devops/template/` | Files `/adopt-devops` copies into each app repo, including `DEVOPS.md`. |
| `.github/` | The daily project check: a workflow and its script. |
| `docs/requirements/` | Agent Hub's own user stories and their list. Every other project keeps its stories in the same folder in its own repo. |

## How the agents connect

- **Order:** `priorities.md` decides. The project manager reads it and never reorders it.
- **Intent to story:** the solution architect writes stories into the project's own repo (`docs/requirements/features/`) and lists them in its `docs/requirements/stories.md`. Merging a story into `main` makes it Ready to build. The morning post lists each project's stories by status (Review ready, Ready to build, Planning), with a backlog count.
- **Story to code:** `/start-feature` (in `devops/claude-global/commands/`) finds a merged story in the project's list, marks it In progress, and builds it on a feature branch with a PR into the release branch.
- **Code to release:** the release manager cuts the release branch when work needs one, opens the release pull request once the first feature merges, keeps its notes, tells me when it's ready for `main`, and marks the stories Done after I merge.
- **Tools:** `tools.md` says which tools load on their own. The global CLAUDE.md's Tools section (from `devops/claude-global/claude-md-addition.md`) says when to use each.
- **Rules come from one place:** branches and releases follow each repo's `DEVOPS.md` (this repo's is at the root; the app template is `devops/template/DEVOPS.md`). Agents link to those rules instead of copying them.

## Conventions

- File names are lowercase with dashes. Exceptions: `README.md`, and files in `devops/template/` whose names app repos and GitHub expect (`DEVOPS.md`, `ARCHITECTURE.md`, `PULL_REQUEST_TEMPLATE.md`).
- Paths in every file are written from the repo root.
- Each agent file ends with **Lessons** (newest first, at most 10, pruned at the every-other-Saturday agent review) and a **Changelog**.
- Story status has one home: the "Agent Hub stories" GitHub board, once it and the board sync exist. Until then it's each repo's `docs/requirements/stories.md`.
- Changes reach `main` only through a release pull request I merge. Claude never pushes to `main`. GitHub's auto-merge merges a feature pull request into the release branch once every required check is green; visual and sensitive changes still wait for my approval.
