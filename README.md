# Build Ideas

The hub for my markdown, context and agent files: what I want to build, in what order, how I build it, and the agents that help me run it.
Claude reads these files from other repos and sessions, so names and paths here stay stable.

## Map

| Path | What it is |
|---|---|
| `priorities.md` | What I'm working on, in order. Wins over every other file on order. |
| `ideas.md` | The backlog of things to build later. |
| `weak-spots.md` | Old quiz misses and open lessons (learning log). |
| `agents/` | Rulebooks for the agents. One file per agent. |
| `agents/project-manager.md` | Daily project check and scrum master: what's open, where each project stands, one next task each. |
| `agents/solution-architect.md` | Turns my intents into user stories (Gherkin plus a test script) and marks them Ready to build. |
| `agents/release-manager.md` | Cuts the release branch, checks pull requests into it, writes release notes, flags what's ready for `main`. |
| `guides/` | How I build any app: `build-standards.md`, `design-taste.md`, `phone-apps.md`, `ai-features.md`, `learning.md`, and `playbook.md` (lessons from past builds). |
| `devops/` | My DevOps kit. `devops/README.md` explains it. |
| `devops/claude-global/` | Slash commands, the git-guard hook and the section for my global CLAUDE.md. |
| `devops/template/` | Files `/adopt-devops` copies into each app repo, including `DEVOPS.md`. |
| `.github/` | The daily project check: a workflow and its script. |
| `stories/` | Not created yet. The solution architect keeps story lists and `.feature` files here. |

## How the agents connect

- **Order:** `priorities.md` decides. The project manager reads it and never reorders it.
- **Intent to story:** the solution architect writes stories into `stories/<project>/` and lists them in `stories/<project>.md`. Ready to build stories show up in the project manager's morning post.
- **Story to code:** an approved story is built with `/start-feature` from `devops/claude-global/commands/`, following the repo's `DEVOPS.md`.
- **Code to release:** the release manager gathers the merged work on the release branch, writes the notes and tells me when it's ready for `main`.
- **Rules come from one place:** branches and releases follow the repo's `DEVOPS.md`; in this repo, the Branching section of `agents/project-manager.md`. Agents link to those rules instead of copying them.

## Conventions

- File names are lowercase with dashes. Exceptions: `README.md`, and files in `devops/template/` whose names app repos and GitHub expect (`DEVOPS.md`, `ARCHITECTURE.md`, `PULL_REQUEST_TEMPLATE.md`).
- Paths in every file are written from the repo root.
- Each agent file ends with **Lessons** (newest first) and a **Changelog**.
- Changes reach `main` only through a pull request I merge. Claude never merges and never pushes to `main`.
