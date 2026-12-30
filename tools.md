# Tools

What each tool in `~/Documents/Repositories` is for, when to reach for it, and how Claude Code finds it.

Claude Code never looks in the Repositories folder. A tool only loads on its own once it's installed in `~/.claude/skills`, installed as a plugin, or copied into a project's `.claude/skills`. Install steps: `devops/README.md`, step 7. The rules for when to use each one go in the global CLAUDE.md: `devops/claude-global/claude-md-addition.md`, section **Tools**.

**How it loads:**
- **Global:** installed once for every project. Claude uses it without being asked.
- **By name:** stays in the Repositories folder, not installed. Claude reads it from there only when I, or a project's CLAUDE.md, name it.
- **Reference:** a repo to read, not a skill.

Status says what's been checked on the laptop. "Not checked" means the name comes from my docs and still needs the laptop list (`devops/README.md`, step 7).

## Loads on its own

| Tool | What it does | Use when | How it loads | Status |
|---|---|---|---|---|
| **impeccable** | Design skill: builds, critiques, audits and polishes UI, and reads the project's `PRODUCT.md` and `DESIGN.md`. | Any screen work: a new screen, a redesign, polish, a design review. My one design tool. | Global | Installed as a plugin and on (checked 2026-12-14). Kaizen also has its own copy in `.claude/skills`. |
| **ponytail** | Coding style (smallest complete change) plus `/ponytail-review` and `/ponytail-audit`. | All coding. `/ponytail-review` on every pull request before I'm asked to merge, then a `Ponytail review:` comment naming the commit it reviewed (the release gate looks for it). `/ponytail-audit` at a phase end. | Global | Installed as a plugin and on (checked 2026-12-14) |
| **superpowers** | Process skills: planning, debugging, test-first, git worktrees for parallel agents. | Planning a feature, a bug hunt, parallel agents, and `verification-before-completion` before filling in "Tests that actually ran" on every PR. | Global (plugin) | Loads in Claude Code (checked 2026-12-14) |
| **llm-council** | Talks a decision through from several sides before I pick. | Real forks with tradeoffs only: database, AI provider, hosting, a v1 feature list. Not small calls. | Global | In `~/.claude/skills` (checked 2026-12-14) |
| **humanizer** | Tone pass that makes drafted text read like a person wrote it. | Story drafts and other writing that people will read. | Global | Installed as a plugin and on (checked 2026-12-14) |
| **phone-check** | Opens an app on my iPhone with a QR code and lists what to check. | Every visual change to an app that runs on my iPhone (`guides/phone-apps.md`). | Global | Kept in Agent Hub (`devops/claude-global/skills/phone-check/`) and linked into `~/.claude/skills`. Each app's `CLAUDE.md` names its own command and port. |
| **Claude-BugHunter** | Security testing playbooks. | Checking my own apps: logins, uploads, APIs, secrets and AI input. Vera's attack ideas (`agents/security.md`); my rules are `guides/security.md`. | Global (plugin) | Installed as a plugin and on (checked 2026-12-14) |
| **last30days** | Researches what people said about a topic in the last 30 days. | Checking current opinion on an idea or tool. | Global (plugin) | Installed as a plugin and on (checked 2026-12-14) |
| **training-video** | The video skill: turns checked facts from my repos into a narrated training video. It writes and checks the script, then makes the video. Copying it to the video library comes next. | I ask for a training or explainer video about a repo, app or tool. | Global | Kept in `devops/claude-global/skills/training-video`, tools in `training/`. Not linked on my PC yet (2026-12-24). |

## Only when named

| Tool | What it does | Use when | How it loads | Status |
|---|---|---|---|---|
| **hallmark** | Design skill that builds and audits web pages so they don't look AI-made. | Only when I name it. Overlaps with impeccable. | By name | Decided 2026-12-14: only when named. Still installed and on, so it can trigger on its own (checked 2026-12-14). |
| **ui-ux-pro-max** | Searchable design data (styles, colors, fonts, stacks) and a pre-delivery checklist. | Only when I name it or a project's CLAUDE.md does (Kaizen's does). | By name; Kaizen has its own copy | Decided 2026-12-14: only when named. Still installed and on, so it can trigger on its own (checked 2026-12-14). |
| **opcode** | Desktop app for running Claude Code sessions. | My GUI for sessions. | A program, not a skill | Install not checked |
| **OpenJarvis** | AI assistant framework that runs on my own machine. | Only when I name it. | By name | No `jarvis` command found (checked 2026-12-14) |
| **onyx** | Search and chat over your own documents. | Only when I name it. | By name | No `docker` command found, which it likely needs (checked 2026-12-14) |
| **rea** | Reverse engineering: how a piece of software works inside. | Suggest it when needed; it stays off. | By name (plugin) | Installed, switched off (checked 2026-12-14) |

## Reference

| Repo | What it is | Use when |
|---|---|---|
| **the-book-of-secret-knowledge** | Lists of security, ops and command-line know-how. | "Teach me" (`guides/learning.md`) and security or ops lessons. Cite it, or say it has nothing. |
| **Vibe coding cheat sheet** (website, [link](https://ajtraveldiary.github.io/vibecodinghelper/)) | Design terms with picture examples: component states, phone layouts, user flows, motion, keeping AI-built screens consistent. | Marie uses it to ask me what look I want and name it (`agents/design.md`). A link only, never cloned. |

## Skipped

Repos that aren't tools, so they aren't proposed again. My own projects go here.

- agent-hub
- band-songbook
- fieldnotes-ai
- fitness-tracker
- jmysterio.github.io
- kaizen
- portfolio-producer

## Changelog

- 2026-12-14: First version. Names from my docs and repos on GitHub; the laptop list still needs checking. Impeccable chosen as the one design tool.
- 2026-12-14: Checked on the laptop: filled in statuses and added Claude-BugHunter, last30days, opcode, OpenJarvis, onyx and rea.
- 2026-12-15: Removed rtk; I deleted it from the laptop.
- 2026-12-15: Added icraft, then removed it: it costs money for clean exports and diagrams have to be drawn by hand.
