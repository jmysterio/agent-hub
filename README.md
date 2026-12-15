# Agent Hub

Renamed from Build Ideas (`jmysterio/build-ideas`) on 2026-12-14. GitHub sends old links here.

The hub for my markdown, context and agent files: what I want to build, in what order, how I build it, and the agents that help me run it.
Claude reads these files from other repos and sessions, so names and paths here stay stable.

## Map

| Path | What it is |
|---|---|
| `AGILE-PROCESS.md` | The whole agile build process in one file: the agents, story flow, loops, limits and rhythm. Start here. |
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
