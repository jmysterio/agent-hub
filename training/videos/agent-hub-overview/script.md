# Agent Hub: how it all fits together

Made from `script.json` by `training-video draft`. Change that file, not this one.

What Agent Hub is, how its repositories are organized, and how their work shows up in the NEON//OPS dashboard.

- Version: 1.0
- For: Someone new to Agent Hub who knows roughly what GitHub is
- Length: about 6:39 with a voice, 6:09 without (953 words)
- Fingerprint: `3358d92a02db`

## After this video you can

- Say what Agent Hub does
- Name its four main parts
- Say what the Agent Hub repository is for
- Explain how a repository's facts reach the app
- Read a repository's status in the dashboard
- Follow one story from idea to release

## Scenes

### 1. What Agent Hub is

presentation, about 32 s

> Agent Hub is one home for how software gets built. It holds the process, the order of work, and the rulebooks for the agents that help. (hub-purpose, map-agents)
>
> It lives in a repository on GitHub. Other projects share its process, and Claude reads its files while it works on them. (shared-process, hub-read-elsewhere)
>
> The team is one person and seven AI agents. The person says what they want, approves the work and makes the decisions. (team, owner-decides)
>
> Here is how the parts fit together. (no evidence)

On screen:

- From s1: **Agent Hub**; One home for how software gets built; The process, the order of work, and the agents
- From s3: **One person, seven AI agents**; The person decides and approves; The agents help do the work

### 2. The big picture

animated-explainer, about 40 s

> The system has four parts. Agent Hub comes first, because it holds the process. (shared-process)
>
> Then come your project repositories. They follow that process, and each one keeps its own stories. A story describes one piece of work, along with the tests that show it's finished. (shared-process, stories-in-repos, story-meaning)
>
> GitHub holds the facts: the branches, the pull requests, and how their checks went. A pull request is a proposed change that's waiting to be merged. (app-reads)
>
> The last part is NEON//OPS, the dashboard. It reads those facts to answer one question first: what needs me right now? It never changes anything on GitHub. (app-purpose, app-only-reads)

On screen:

- From s1: **It starts with Agent Hub**; diagram big-picture, lit up: hub
- From s2: **Repositories follow it**; diagram big-picture, lit up: hub, repos
- From s3: **GitHub holds the facts**; diagram big-picture, lit up: hub, repos, github
- From s4: **NEON//OPS shows what needs you**; diagram big-picture, lit up: hub, repos, github, app

### 3. Inside the repository

presentation, about 34 s

> Inside the Agent Hub repository, each folder has a job. The agents folder holds the rulebooks, one file for each agent. (map-agents)
>
> The guides folder says how to build any app, from design and phone apps to AI features and security. (map-guides, map-security)
>
> The DevOps folder is a kit for other repositories. It also holds what connects a repository to Agent Hub. (map-devops, map-template, map-shim)
>
> Stories live under docs, in the requirements folder. The priorities file sets the order of work. It wins over every other file on that. (map-stories, map-priorities)

On screen:

- From s1: **What is where**; agents/  one rulebook per agent
- From s2: **What is where**; agents/  one rulebook per agent; guides/  how to build any app
- From s3: **What is where**; agents/  one rulebook per agent; guides/  how to build any app; devops/  the kit other repositories get
- From s4: **What is where**; agents/  one rulebook per agent; guides/  how to build any app; devops/  the kit other repositories get; docs/requirements/  the stories; priorities.md  the order of work

### 4. How a repository joins

animated-explainer, about 53 s

> A repository joins Agent Hub with a small file called AGENT-HUB.md, plus a short section in its CLAUDE.md. AGENT-HUB.md names the version of the process it follows. (shim-parts, shim-version)
>
> Agent Hub keeps a list of the repositories that use it. Once that change is merged, you add the repository to the list by hand. (hub-list, hub-list-by-hand)
>
> When Agent Hub gets a new version, it opens a pull request in each repository on that list. Only the version line changes, and the owner reviews and merges it. (version-pr, hub-list)
>
> The dashboard has a separate list. You add each repository to NEON//OPS yourself, by picking it from a list or typing the owner and the name. (app-own-list, app-add-repo)
>
> So a repository can be on one list and missing from the other. The dashboard shows whether each one has adopted Agent Hub. (hub-list, app-own-list, app-adoption)

On screen:

- From s1: **What connects a repository**; diagram joining, lit up: file
- From s2: **Agent Hub's list**; diagram joining, lit up: file, hublist
- From s3: **New versions arrive as pull requests**; diagram joining, lit up: file, hublist, update
- From s4: **The dashboard has its own list**; diagram joining, lit up: you, applist
- From s5: **Two separate lists**; diagram joining, lit up: hublist, applist

Said as: AGENT-HUB.md = agent hub dot M D; CLAUDE.md = claude dot M D

### 5. How facts reach the app

technical-deep-dive, about 43 s

> To see live data, you use the desktop app and give it a GitHub token with read-only access. (live-desktop, live-token)
>
> The core of the app is written in TypeScript. It turns what GitHub sends back into stories and pull requests, and saves them in a SQLite database on your computer. (flow, core-parts, local-sqlite)
>
> React draws the screen from that saved data. It never calls GitHub, and it never decides a story's status. (flow, react-limits)
>
> When nothing has changed, GitHub answers: not modified. Those answers don't count against the hourly limit. (not-modified)
>
> Your token stays in a part of the app written in Rust. The page asks for a path, and never sees the token. (token-in-rust)

On screen:

- From s1: **Ask GitHub, read-only**; diagram data-path, lit up: github, rust
- From s2: **Work out the facts and save them**; diagram data-path, lit up: core, sqlite
- From s3: **Draw the screen**; diagram data-path, lit up: sqlite, react
- From s4: **Unchanged answers are free**; GitHub answers: not modified; It doesn't count against the hourly limit; diagram data-path, lit up: github, rust
- From s5: **The token stays in Rust**; diagram data-path, lit up: rust

### 6. The dashboard

presentation, about 31 s

> This is the dashboard, with demo data in it. The attention panel lists everything that's waiting for a human. (shots-are-demo, panel-attention)
>
> The pull requests panel shows each open one, the branch it will go into, and whether its checks passed. (panel-pulls, panel-pull-checks)
>
> The repositories panel shows how healthy each repository is. It counts the open pull requests, the active stories, and the items that need you. (panel-repos, panel-repo-health)
>
> The story lifecycle board puts the stories in columns, one for each status. (panel-board, six-statuses)

On screen:

- From s1: **Attention required**; screenshot dashboard, labelled Demo data; the part 2077 by 1122 at 764, 148; then closer on 1138 by 690 at 764, 148
- From s2: **Pull requests**; screenshot dashboard, labelled Demo data; the part 2077 by 1122 at 764, 148; then closer on 906 by 704 at 1935, 148
- From s3: **Repositories**; screenshot dashboard, labelled Demo data; the part 2801 by 678 at 40, 1122; then closer on 694 by 650 at 40, 1122
- From s4: **Story lifecycle**; screenshot dashboard, labelled Demo data; the part 2801 by 678 at 40, 1122; then closer on 2077 by 398 at 764, 1402

### 7. Reading status

technical-deep-dive, about 47 s

> A story has one of six statuses: Planning, Backlog, Ready to build, In progress, Review ready, or Done. (six-statuses)
>
> Backlog is the only one a person writes by hand. The others come from GitHub: where the story file is, and what its branch and pull request are doing. (by-hand, from-github, planning-place)
>
> The lamps use shape as well as color. A solid teal circle means healthy. An amber ring means something is waiting. A solid amber circle means something failed. (lamp-shape, lamp-ok, lamp-wait, lamp-fail)
>
> A violet diamond is about an agent. An empty square means there is no evidence. (lamp-agent, lamp-unknown)
>
> If the app can't place a story, it doesn't guess. The story goes into a tray called Unclassified, with a list of the evidence that's missing. (unclassified)

On screen:

- From s1: **Six statuses**; typescript code

      export const STATUSES = [
        'Planning',
        'Backlog',
        'Ready to build',
        'In progress',
        'Review ready',
        'Done',
      ] as const;

- From s2: **Only Backlog is written by hand**; typescript code, lit up: line 3

      export const STATUSES = [
        'Planning',
        'Backlog',
        'Ready to build',
        'In progress',
        'Review ready',
        'Done',
      ] as const;

- From s3: **What the lamps mean**; Solid teal circle: healthy; Amber ring: waiting; Solid amber circle: failed
- From s4: **What the lamps mean**; Solid teal circle: healthy; Amber ring: waiting; Solid amber circle: failed; Violet diamond: an agent; Empty square: no evidence
- From s5: **No guessing**; screenshot unclassified, labelled Demo data; the part 2076 by 860 at 0, 0; then closer on 1460 by 600 at 0, 250

### 8. What needs you

presentation, about 39 s

> When you're deciding what to do next, start with the attention panel. (app-purpose, panel-attention)
>
> Some items wait for your decision. A release needs your review, a story needs your approval, or an issue asks something only you can answer. (att-release, att-story, att-decision)
>
> Others are problems. Checks are failing, QA failed a pull request, or a build stopped after repeated failures. (att-ci, att-qa, att-retry)
>
> Each item says why it needs you. If it has a page on GitHub, it links there. (att-reason, att-link)
>
> By default, the app syncs every five minutes. If a sync fails, the app tells you, and keeps showing the last good data. (poll, last-good)

On screen:

- From s1: **What needs me right now?**; screenshot dashboard, labelled Demo data; the part 2077 by 1122 at 764, 148; then closer on 1138 by 690 at 764, 148
- From s2: **Waiting for your decision**; A release to review; A story to approve; An issue to decide
- From s3: **Something went wrong**; Checks failed; QA failed; A build hit its retry limit
- From s4: **Every item says why**; screenshot dashboard, labelled Demo data; the part 2077 by 1122 at 764, 148; then closer on 1138 by 690 at 764, 148
- From s5: **Every five minutes**; A failed sync keeps the last good data; screenshot sync-failed, labelled Demo data; the part 1440 by 88 at 0, 0; then closer on 985 by 38 at 445, 44

### 9. One story, start to finish

animated-explainer, about 46 s

> Now follow one story. Okufre, the solution architect agent, turns an idea into a written story. Until it reaches main, its status is Planning. (okufre, planning-place)
>
> You merge the story into main, and that merge is your approval. Now it's Ready to build. (approval, ready)
>
> Jesse, the developer agent, builds it on its own branch, so the story is In progress. Once the pull request is open and marked ready, it's Review ready. (jesse, in-progress, review-ready)
>
> Hyma, the QA agent, checks every scenario in the story. When every check passes, the pull request is merged into the release branch, and the story is Done. (hyma, merge-when-checked, done)
>
> Last, you review the release and merge it into main. That step is always yours. (release-mine)

On screen:

- From s1: **An idea becomes a story**; diagram one-story, lit up: plan
- From s2: **You approve it**; diagram one-story, lit up: plan, ready
- From s3: **Jesse builds it**; diagram one-story, lit up: plan, ready, build, review
- From s4: **Hyma checks it**; diagram one-story, lit up: plan, ready, build, review, done
- From s5: **You release it**; diagram one-story, lit up: plan, ready, build, review, done, main

### 10. Recap and what's next

presentation, about 25 s

> To recap: Agent Hub holds the process, and your repositories follow it. GitHub keeps the facts, and NEON//OPS shows what needs you. (shared-process, app-reads, app-purpose)
>
> Two limits to know about. Agent status always reads Unknown, because the agents don't report events yet. And the Windows version has not been tested. (agents-unknown, windows)
>
> Later videos can go deeper into the repository system, syncing, and the dashboard. (no evidence)

On screen:

- From s1: **The whole system**; diagram big-picture, lit up: hub, repos, github, app
- From s2: **Two limits today**; Agent status always reads Unknown; The Windows version hasn't been tested
- From s3: **Next videos**; The repository system; Syncing; The dashboard, panel by panel

## Diagrams

**big-picture**

```mermaid
flowchart LR
  hub["Agent Hub<br/>the process"] --> repos["Your repositories<br/>stories and code"]
  repos --> github["GitHub<br/>branches, pull requests, checks"]
  github --> app["NEON//OPS<br/>what needs you"]
```

**joining**

```mermaid
flowchart LR
  file["AGENT-HUB.md<br/>and a CLAUDE.md section"] --> hublist["Agent Hub's list<br/>added by hand after the merge"]
  hublist --> update["Version pull request<br/>you merge it"]
  you["You add<br/>owner/name"] --> applist["NEON//OPS list<br/>repositories it watches"]
```

**data-path**

```mermaid
flowchart LR
  github["GitHub"] --> rust["Rust<br/>holds the token"]
  rust --> core["TypeScript core<br/>works out the facts"]
  core --> sqlite["SQLite<br/>saves them"]
  sqlite --> react["React<br/>draws the screen"]
```

**one-story**

```mermaid
flowchart LR
  plan["Planning<br/>Okufre"] --> ready["Ready to build<br/>you merge"]
  ready --> build["In progress<br/>Jesse"]
  build --> review["Review ready<br/>Hyma"]
  review --> done["Done<br/>release branch"]
  done --> main["main<br/>you merge"]
```

## Pictures

- dashboard: `docs/screenshots/dashboard-dusk.png`, from agent-hub-dashboard, commit 649472f. The owner's own app, showing made-up data.
- unclassified: `docs/screenshots/kanban-evidence.png`, from agent-hub-dashboard, commit 649472f. The owner's own app, showing made-up data.
- sync-failed: `docs/screenshots/stale-and-failed-sync.png`, from agent-hub-dashboard, commit 649472f. The owner's own app, showing made-up data.

## Evidence

- **hub-purpose**: Agent Hub holds how the owner builds software and the agents that help [agent-hub, README.md, Agent Hub](https://github.com/jmysterio/agent-hub/blob/78ce02ba0e565c85c2e0624790b74cb476b3cbe1/README.md)
- **hub-read-elsewhere**: Claude reads these files from other repositories [agent-hub, README.md, Agent Hub](https://github.com/jmysterio/agent-hub/blob/78ce02ba0e565c85c2e0624790b74cb476b3cbe1/README.md)
- **shared-process**: It is the shared process for all the owner's repositories [agent-hub, devops/shim/AGENT-HUB.md, Agent Hub](https://github.com/jmysterio/agent-hub/blob/78ce02ba0e565c85c2e0624790b74cb476b3cbe1/devops/shim/AGENT-HUB.md)
- **team**: One person and seven AI agents [agent-hub, AGILE-PROCESS.md, 1. The team](https://github.com/jmysterio/agent-hub/blob/78ce02ba0e565c85c2e0624790b74cb476b3cbe1/AGILE-PROCESS.md)
- **owner-decides**: The person says what is wanted, approves stories and decides [agent-hub, AGILE-PROCESS.md, 1. The team](https://github.com/jmysterio/agent-hub/blob/78ce02ba0e565c85c2e0624790b74cb476b3cbe1/AGILE-PROCESS.md)
- **stories-in-repos**: Every other project keeps its stories in its own repository [agent-hub, README.md, Map](https://github.com/jmysterio/agent-hub/blob/78ce02ba0e565c85c2e0624790b74cb476b3cbe1/README.md)
- **story-meaning**: A story says what is wanted, with acceptance criteria and a test script [agent-hub, AGILE-PROCESS.md, 2. Words](https://github.com/jmysterio/agent-hub/blob/78ce02ba0e565c85c2e0624790b74cb476b3cbe1/AGILE-PROCESS.md)
- **app-reads**: The app reads branches, pull requests and check runs [agent-hub-dashboard, docs/live-github.md, What it reads](https://github.com/jmysterio/agent-hub-dashboard/blob/649472ff467953621ea4cda41bab4e3c5a873aa0/docs/live-github.md)
- **app-purpose**: NEON//OPS is a read-only console for Agent Hub that answers what needs you [agent-hub-dashboard, README.md, NEON//OPS](https://github.com/jmysterio/agent-hub-dashboard/blob/649472ff467953621ea4cda41bab4e3c5a873aa0/README.md)
- **app-only-reads**: The app only ever reads [agent-hub-dashboard, docs/live-github.md, Live GitHub](https://github.com/jmysterio/agent-hub-dashboard/blob/649472ff467953621ea4cda41bab4e3c5a873aa0/docs/live-github.md)
- **map-agents**: agents/ holds one rulebook per agent [agent-hub, README.md, Map](https://github.com/jmysterio/agent-hub/blob/78ce02ba0e565c85c2e0624790b74cb476b3cbe1/README.md)
- **map-guides**: guides/ says how any app is built [agent-hub, README.md, Map](https://github.com/jmysterio/agent-hub/blob/78ce02ba0e565c85c2e0624790b74cb476b3cbe1/README.md)
- **map-security**: guides/ also holds the security rules [agent-hub, README.md, Map](https://github.com/jmysterio/agent-hub/blob/78ce02ba0e565c85c2e0624790b74cb476b3cbe1/README.md)
- **map-devops**: devops/ holds the shared DevOps kit [agent-hub, README.md, Map](https://github.com/jmysterio/agent-hub/blob/78ce02ba0e565c85c2e0624790b74cb476b3cbe1/README.md)
- **map-template**: The template is copied into each app repository [agent-hub, README.md, Map](https://github.com/jmysterio/agent-hub/blob/78ce02ba0e565c85c2e0624790b74cb476b3cbe1/README.md)
- **map-shim**: The shim connects a repository to Agent Hub [agent-hub, README.md, Map](https://github.com/jmysterio/agent-hub/blob/78ce02ba0e565c85c2e0624790b74cb476b3cbe1/README.md)
- **map-stories**: Stories live in docs/requirements/ [agent-hub, README.md, Map](https://github.com/jmysterio/agent-hub/blob/78ce02ba0e565c85c2e0624790b74cb476b3cbe1/README.md)
- **map-priorities**: priorities.md sets the order and wins over every other file on it [agent-hub, README.md, Map](https://github.com/jmysterio/agent-hub/blob/78ce02ba0e565c85c2e0624790b74cb476b3cbe1/README.md)
- **shim-parts**: A repository follows Agent Hub through AGENT-HUB.md and a Process section in its CLAUDE.md [agent-hub, AGILE-PROCESS.md, 7. Release and versioning](https://github.com/jmysterio/agent-hub/blob/78ce02ba0e565c85c2e0624790b74cb476b3cbe1/AGILE-PROCESS.md)
- **hub-list-by-hand**: A repository is added to the list once the pull request that connects it has merged [agent-hub, .github/agent-hub-repos.json, repos](https://github.com/jmysterio/agent-hub/blob/78ce02ba0e565c85c2e0624790b74cb476b3cbe1/.github/agent-hub-repos.json)
- **shim-version**: AGENT-HUB.md names the version a repository follows [agent-hub, devops/shim/AGENT-HUB.md, Agent Hub](https://github.com/jmysterio/agent-hub/blob/78ce02ba0e565c85c2e0624790b74cb476b3cbe1/devops/shim/AGENT-HUB.md)
- **hub-list**: Agent Hub keeps a list of the repositories that use it [agent-hub, .github/agent-hub-repos.json, repos](https://github.com/jmysterio/agent-hub/blob/78ce02ba0e565c85c2e0624790b74cb476b3cbe1/.github/agent-hub-repos.json)
- **version-pr**: A new version opens a pull request that changes only the version line, and the owner merges it [agent-hub, devops/shim/AGENT-HUB.md, Agent Hub](https://github.com/jmysterio/agent-hub/blob/78ce02ba0e565c85c2e0624790b74cb476b3cbe1/devops/shim/AGENT-HUB.md)
- **app-add-repo**: You add repositories to the app yourself, from a list or as owner/name [agent-hub-dashboard, docs/live-github.md, Turn it on](https://github.com/jmysterio/agent-hub-dashboard/blob/649472ff467953621ea4cda41bab4e3c5a873aa0/docs/live-github.md)
- **app-own-list**: The app keeps its own list of repositories in its database [agent-hub-dashboard, src/core/sync/store.ts, registerRepository](https://github.com/jmysterio/agent-hub-dashboard/blob/649472ff467953621ea4cda41bab4e3c5a873aa0/src/core/sync/store.ts)
- **app-adoption**: The app shows whether a repository has adopted Agent Hub [agent-hub-dashboard, src/ui/ReposPanel.tsx, agentHubLine](https://github.com/jmysterio/agent-hub-dashboard/blob/649472ff467953621ea4cda41bab4e3c5a873aa0/src/ui/ReposPanel.tsx)
- **live-desktop**: Live data needs the desktop app [agent-hub-dashboard, docs/live-github.md, Turn it on](https://github.com/jmysterio/agent-hub-dashboard/blob/649472ff467953621ea4cda41bab4e3c5a873aa0/docs/live-github.md)
- **live-token**: The token needs read-only access [agent-hub-dashboard, docs/live-github.md, Turn it on](https://github.com/jmysterio/agent-hub-dashboard/blob/649472ff467953621ea4cda41bab4e3c5a873aa0/docs/live-github.md)
- **flow**: GitHub to TypeScript core to SQLite to React [agent-hub-dashboard, README.md, How it is put together](https://github.com/jmysterio/agent-hub-dashboard/blob/649472ff467953621ea4cda41bab4e3c5a873aa0/README.md)
- **core-parts**: The core holds the client, parsers, lifecycle engine and sync [agent-hub-dashboard, README.md, How it is put together](https://github.com/jmysterio/agent-hub-dashboard/blob/649472ff467953621ea4cda41bab4e3c5a873aa0/README.md)
- **local-sqlite**: Everything is stored in a local SQLite file [agent-hub-dashboard, README.md, Status, in plain words](https://github.com/jmysterio/agent-hub-dashboard/blob/649472ff467953621ea4cda41bab4e3c5a873aa0/README.md)
- **react-limits**: React never calls GitHub and never decides a status [agent-hub-dashboard, README.md, How it is put together](https://github.com/jmysterio/agent-hub-dashboard/blob/649472ff467953621ea4cda41bab4e3c5a873aa0/README.md)
- **not-modified**: Unchanged answers don't count against the hourly limit [agent-hub-dashboard, docs/live-github.md, What it costs](https://github.com/jmysterio/agent-hub-dashboard/blob/649472ff467953621ea4cda41bab4e3c5a873aa0/docs/live-github.md)
- **token-in-rust**: Rust attaches the token; the page never sees it [agent-hub-dashboard, README.md, How it is put together](https://github.com/jmysterio/agent-hub-dashboard/blob/649472ff467953621ea4cda41bab4e3c5a873aa0/README.md)
- **shots-are-demo**: The screenshots show made-up data [agent-hub-dashboard, README.md, More screenshots](https://github.com/jmysterio/agent-hub-dashboard/blob/649472ff467953621ea4cda41bab4e3c5a873aa0/README.md)
- **panel-attention**: The attention panel lists what needs you [agent-hub-dashboard, src/ui/AttentionPanel.tsx, AttentionPanel](https://github.com/jmysterio/agent-hub-dashboard/blob/649472ff467953621ea4cda41bab4e3c5a873aa0/src/ui/AttentionPanel.tsx)
- **panel-pulls**: The pull request panel shows open ones and the branch each goes into [agent-hub-dashboard, src/ui/PullsPanel.tsx, PullsPanel](https://github.com/jmysterio/agent-hub-dashboard/blob/649472ff467953621ea4cda41bab4e3c5a873aa0/src/ui/PullsPanel.tsx)
- **panel-pull-checks**: Each pull request shows its check result [agent-hub-dashboard, src/ui/PullsPanel.tsx, CI](https://github.com/jmysterio/agent-hub-dashboard/blob/649472ff467953621ea4cda41bab4e3c5a873aa0/src/ui/PullsPanel.tsx)
- **panel-repos**: Each repository shows open pull requests, active stories and what needs you [agent-hub-dashboard, src/ui/ReposPanel.tsx, ReposPanel](https://github.com/jmysterio/agent-hub-dashboard/blob/649472ff467953621ea4cda41bab4e3c5a873aa0/src/ui/ReposPanel.tsx)
- **panel-repo-health**: Each repository shows its health [agent-hub-dashboard, src/ui/ReposPanel.tsx, HEALTH](https://github.com/jmysterio/agent-hub-dashboard/blob/649472ff467953621ea4cda41bab4e3c5a873aa0/src/ui/ReposPanel.tsx)
- **panel-board**: The board has a column per status [agent-hub-dashboard, src/ui/KanbanPanel.tsx, KanbanPanel](https://github.com/jmysterio/agent-hub-dashboard/blob/649472ff467953621ea4cda41bab4e3c5a873aa0/src/ui/KanbanPanel.tsx)
- **six-statuses**: There are exactly six statuses [agent-hub-dashboard, src/core/lifecycle/types.ts, STATUSES](https://github.com/jmysterio/agent-hub-dashboard/blob/649472ff467953621ea4cda41bab4e3c5a873aa0/src/core/lifecycle/types.ts)
- **by-hand**: Backlog is the only status written by hand [agent-hub, AGILE-PROCESS.md, 3. Story flow and status](https://github.com/jmysterio/agent-hub/blob/78ce02ba0e565c85c2e0624790b74cb476b3cbe1/AGILE-PROCESS.md)
- **from-github**: The later statuses come from GitHub [agent-hub, AGILE-PROCESS.md, 3. Story flow and status](https://github.com/jmysterio/agent-hub/blob/78ce02ba0e565c85c2e0624790b74cb476b3cbe1/AGILE-PROCESS.md)
- **planning-place**: Planning comes from where the story file is [agent-hub, AGILE-PROCESS.md, 3. Story flow and status](https://github.com/jmysterio/agent-hub/blob/78ce02ba0e565c85c2e0624790b74cb476b3cbe1/AGILE-PROCESS.md)
- **lamp-shape**: Lamps differ by shape and fill, not only color [agent-hub-dashboard, src/ui/Lamp.tsx, Lamp](https://github.com/jmysterio/agent-hub-dashboard/blob/649472ff467953621ea4cda41bab4e3c5a873aa0/src/ui/Lamp.tsx)
- **lamp-ok**: The healthy lamp is solid teal [agent-hub-dashboard, src/ui/tokens.css, 44-44](https://github.com/jmysterio/agent-hub-dashboard/blob/649472ff467953621ea4cda41bab4e3c5a873aa0/src/ui/tokens.css)
- **lamp-wait**: The waiting lamp is an amber ring [agent-hub-dashboard, src/ui/tokens.css, 45-45](https://github.com/jmysterio/agent-hub-dashboard/blob/649472ff467953621ea4cda41bab4e3c5a873aa0/src/ui/tokens.css)
- **lamp-fail**: The failed lamp is solid amber [agent-hub-dashboard, src/ui/tokens.css, 46-46](https://github.com/jmysterio/agent-hub-dashboard/blob/649472ff467953621ea4cda41bab4e3c5a873aa0/src/ui/tokens.css)
- **lamp-agent**: The agent lamp is a violet diamond [agent-hub-dashboard, src/ui/tokens.css, 47-47](https://github.com/jmysterio/agent-hub-dashboard/blob/649472ff467953621ea4cda41bab4e3c5a873aa0/src/ui/tokens.css)
- **lamp-unknown**: The no-evidence lamp is a hollow square [agent-hub-dashboard, src/ui/tokens.css, 48-48](https://github.com/jmysterio/agent-hub-dashboard/blob/649472ff467953621ea4cda41bab4e3c5a873aa0/src/ui/tokens.css)
- **unclassified**: A story it can't place goes to the Unclassified tray with the missing evidence [agent-hub-dashboard, README.md, How it is put together](https://github.com/jmysterio/agent-hub-dashboard/blob/649472ff467953621ea4cda41bab4e3c5a873aa0/README.md)
- **att-release**: A release waiting for review is an item [agent-hub-dashboard, src/core/attention.ts, deriveAttention](https://github.com/jmysterio/agent-hub-dashboard/blob/649472ff467953621ea4cda41bab4e3c5a873aa0/src/core/attention.ts)
- **att-story**: A story waiting for approval is an item [agent-hub-dashboard, src/core/attention.ts, deriveAttention](https://github.com/jmysterio/agent-hub-dashboard/blob/649472ff467953621ea4cda41bab4e3c5a873aa0/src/core/attention.ts)
- **att-decision**: An issue that needs your decision is an item [agent-hub-dashboard, src/core/attention.ts, deriveAttention](https://github.com/jmysterio/agent-hub-dashboard/blob/649472ff467953621ea4cda41bab4e3c5a873aa0/src/core/attention.ts)
- **att-ci**: Failing checks are an item [agent-hub-dashboard, src/core/attention.ts, deriveAttention](https://github.com/jmysterio/agent-hub-dashboard/blob/649472ff467953621ea4cda41bab4e3c5a873aa0/src/core/attention.ts)
- **att-qa**: A failed QA result is an item [agent-hub-dashboard, src/core/attention.ts, deriveAttention](https://github.com/jmysterio/agent-hub-dashboard/blob/649472ff467953621ea4cda41bab4e3c5a873aa0/src/core/attention.ts)
- **att-retry**: A build at its retry cap is an item [agent-hub-dashboard, src/core/attention.ts, deriveAttention](https://github.com/jmysterio/agent-hub-dashboard/blob/649472ff467953621ea4cda41bab4e3c5a873aa0/src/core/attention.ts)
- **att-reason**: Each item shows why it needs you [agent-hub-dashboard, src/ui/AttentionPanel.tsx, AttentionRow](https://github.com/jmysterio/agent-hub-dashboard/blob/649472ff467953621ea4cda41bab4e3c5a873aa0/src/ui/AttentionPanel.tsx)
- **att-link**: Items link to GitHub when they have a page there [agent-hub-dashboard, src/ui/AttentionPanel.tsx, AttentionRow](https://github.com/jmysterio/agent-hub-dashboard/blob/649472ff467953621ea4cda41bab4e3c5a873aa0/src/ui/AttentionPanel.tsx)
- **poll**: The default time between syncs is five minutes [agent-hub-dashboard, src/core/dashboard.ts, DEFAULT\_POLL\_MS](https://github.com/jmysterio/agent-hub-dashboard/blob/649472ff467953621ea4cda41bab4e3c5a873aa0/src/core/dashboard.ts)
- **last-good**: Stale and failed syncs keep showing the last good data [agent-hub-dashboard, README.md, Status, in plain words](https://github.com/jmysterio/agent-hub-dashboard/blob/649472ff467953621ea4cda41bab4e3c5a873aa0/README.md)
- **okufre**: Okufre turns ideas into user stories [agent-hub, AGILE-PROCESS.md, 1. The team](https://github.com/jmysterio/agent-hub/blob/78ce02ba0e565c85c2e0624790b74cb476b3cbe1/AGILE-PROCESS.md)
- **ready**: A story merged into main is Ready to build [agent-hub, AGILE-PROCESS.md, 3. Story flow and status](https://github.com/jmysterio/agent-hub/blob/78ce02ba0e565c85c2e0624790b74cb476b3cbe1/AGILE-PROCESS.md)
- **approval**: The owner's merge into main is the approval [agent-hub, AGILE-PROCESS.md, 4. Writing stories (Okufre)](https://github.com/jmysterio/agent-hub/blob/78ce02ba0e565c85c2e0624790b74cb476b3cbe1/AGILE-PROCESS.md)
- **jesse**: Jesse builds one story at a time on its own branch [agent-hub, AGILE-PROCESS.md, 1. The team](https://github.com/jmysterio/agent-hub/blob/78ce02ba0e565c85c2e0624790b74cb476b3cbe1/AGILE-PROCESS.md)
- **in-progress**: A story being built on its branch is In progress [agent-hub, AGILE-PROCESS.md, 3. Story flow and status](https://github.com/jmysterio/agent-hub/blob/78ce02ba0e565c85c2e0624790b74cb476b3cbe1/AGILE-PROCESS.md)
- **review-ready**: A story whose build pull request is open and ready is Review ready [agent-hub, AGILE-PROCESS.md, 3. Story flow and status](https://github.com/jmysterio/agent-hub/blob/78ce02ba0e565c85c2e0624790b74cb476b3cbe1/AGILE-PROCESS.md)
- **hyma**: Hyma checks every scenario of a story on its pull request [agent-hub, AGILE-PROCESS.md, 1. The team](https://github.com/jmysterio/agent-hub/blob/78ce02ba0e565c85c2e0624790b74cb476b3cbe1/AGILE-PROCESS.md)
- **merge-when-checked**: A feature pull request is merged into the release branch once every check passes [agent-hub, AGILE-PROCESS.md, 5. Building (Jesse, Marie, Vera, Hyma)](https://github.com/jmysterio/agent-hub/blob/78ce02ba0e565c85c2e0624790b74cb476b3cbe1/AGILE-PROCESS.md)
- **done**: A story is Done when its build merges into a release branch or main [agent-hub, AGILE-PROCESS.md, 3. Story flow and status](https://github.com/jmysterio/agent-hub/blob/78ce02ba0e565c85c2e0624790b74cb476b3cbe1/AGILE-PROCESS.md)
- **release-mine**: The owner always reviews and merges the release into main [agent-hub, DEVOPS.md, Same rules as every app](https://github.com/jmysterio/agent-hub/blob/78ce02ba0e565c85c2e0624790b74cb476b3cbe1/DEVOPS.md)
- **agents-unknown**: Agent status always reads Unknown [agent-hub-dashboard, README.md, Status, in plain words](https://github.com/jmysterio/agent-hub-dashboard/blob/649472ff467953621ea4cda41bab4e3c5a873aa0/README.md)
- **windows**: Windows hasn't been tested [agent-hub-dashboard, README.md, Status, in plain words](https://github.com/jmysterio/agent-hub-dashboard/blob/649472ff467953621ea4cda41bab4e3c5a873aa0/README.md)
