# Manual setup log

The steps I've done by hand (on GitHub, on my laptop, or in settings) to make Agent Hub work, so I don't have to remember them.
Dan (project manager) keeps this file current: `agents/project-manager.md`, section **Manual setup log**.

- **Hand fixes too.** A fix I made by hand in any repo Agent Hub runs in goes here once I say it's done, with the repo, so Dan's scorecard counts it (`agents/project-manager.md`, **Scorecard**).
- **Only steps I've done.** My open to-dos stay on my Tasks page, not in a repo. A step goes in here once I've said it's done.
- **GitHub settings are read back first.** One goes in as done only after Claude reads it back from GitHub. For a protected `main`, `gh api repos/<owner>/<repo>/branches/main --jq .protected` prints `true`. If it can't be read back, the entry says "not checked".
- **Never a secret's value.** A token or secret is logged by its name, where it lives, what it's for and when it expires. Nothing else.
- Newest first. Each entry: the date, what I did, where (repo or setting), and why.

## Log

### 2026-12-24: Protected main on Kaizen, for real this time
- **What:** added a classic branch protection rule for `main` on `jmysterio/kaizen`: pull requests required, the `build` check required, no bypassing.
- **Why:** so nothing lands on `main` without a pull request. The 2026-12-14 entry below said this was done, and it wasn't.
- **Read back:** my Kaizen install notes say GitHub showed `main` as protected on 2026-12-24.
- **Why by hand:** the one-command way hasn't been tested yet (`docs/requirements/features/adopt-agent-hub-one-run.feature`).

### 2026-12-15: Made the "Agent Hub stories" project board
- **What:** created a GitHub Projects board (a Kanban board) named **Agent Hub stories**, owned by `jmysterio`, on github.com.
- **Why:** one place to see every story and open pull request by status (Planning, Backlog, Ready to build, In progress, Review ready, Done), instead of holding the spoken morning brief in my head. Claude sessions can't create or edit GitHub Projects, so this one is mine.
- **Needed for:** the board sync (story `docs/requirements/features/project-board.feature`, story pull request #51), which moves the cards. Dan's rulebook, section **Project board**, says what it shows.

### 2026-12-15: Decided to keep GitHub's auto-merge off and leave the squash setting as is
- **What:** chose not to turn on GitHub's auto-merge or change the squash-merge setting, because both cost money on a private repo.
- **Why it matters:** Justin (release manager) merges checked feature pull requests himself, always with a merge commit, never a squash (`agents/release-manager.md`, job 7).

### 2026-12-14: Renamed Build Ideas to Agent Hub
- **What, on GitHub:** renamed the repo `jmysterio/build-ideas` to `jmysterio/agent-hub` first, then merged the rename pull requests (#25 here and #23 in `fieldnotes-ai`). GitHub sends old links to the new name.
- **What, on my laptop:** renamed the repo folder, pointed git at the new name (`git remote set-url`), copied the 7 DevOps commands from `devops/claude-global/commands/`, and updated my global CLAUDE.md.
- **Why:** the repo is now the hub for all my agent, context and markdown files, not just ideas.

### 2026-12-14: Turned on main branch protection on Kaizen and the portfolio site
- **What:** protected `main` on `jmysterio/kaizen` and `jmysterio/jmysterio.github.io` (both public, where it's free).
- **Why:** so nothing lands on `main` without a pull request. Private repos (this one, `fieldnotes-ai`, `fitness-tracker`) can't use it for free, so they rely on the git-guard hook instead (`devops/README.md`).
- **Note (2026-12-16):** when this log was written, GitHub's API showed `main` as unprotected in both repos. Worth a look on github.com.
- **Correction (2026-12-24):** Kaizen's was still off that day, and is on now (entry above). `jmysterio.github.io`: not checked.

### 2026-12-14: Checked the Claude GitHub app is on every repo
- **What:** confirmed the Claude GitHub app is installed on all my repos.
- **Why:** Claude sessions need it to read, branch and open pull requests in each repo.

### 2026-12-14: Made the PROJECT_CHECK_TOKEN secret
- **What:** made a fine-grained GitHub token named **Project Check** and saved it in this repo as the Actions secret `PROJECT_CHECK_TOKEN` (repo → Settings → Secrets and variables → Actions).
- **Expires:** 2027-03-14. Make a new one and save it under the same name before then.
- **Why:** the daily project check (`.github/workflows/daily-project-check.yml`) needs it to read my private repos. Without it, it can only read the public ones.

## Settings this repo depends on

What each one is for, so a missing or expired one is easy to trace. This is a reference, not a to-do list.

| Setting | Where | Needed for |
|---|---|---|
| `PROJECT_CHECK_TOKEN` secret | Agent Hub → Settings → Secrets and variables → Actions | The daily project check reading private repos. |
| `PROJECT_BOARD_TOKEN` secret (classic token, `project` scope) | Same place | The board sync editing the "Agent Hub stories" board. |
| `CLAUDE_CODE_OAUTH_TOKEN` secret (from `claude setup-token` on my PC) | Agent Hub → Settings → Environments → `claude` (steps: `devops/README.md`, "Hyma's secret"). A repo secret works too, but any pushed branch can ask for it. | Hyma's pull request check (`.github/workflows/qa-check.yml`). It uses my Claude subscription, not a paid API key. Without it, a Claude session has to run Hyma. |
| `RELEASE_GATE_ALERTS_TOKEN` secret (fine-grained, Dependabot alerts read-only) | Agent Hub → Settings → Secrets and variables → Actions | The release gate reading security alerts (`.github/workflows/release-gate.yml`). Without it, the gate never merges. |
| Allow GitHub Actions to create pull requests | Settings → Actions → General → Workflow permissions | The release gate opening the release pull request (`devops/README.md`). |
| Automatically delete head branches | Settings → General → Pull Requests | Cleaning up merged branches (`devops/claude-global/commands/deploy.md`). |
| "Agent Hub stories" board | github.com, my Projects | Story status in one place (Dan's **Project board** section). |
| Claude GitHub app | GitHub → Settings → Applications | Claude working in every repo. |
