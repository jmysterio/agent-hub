# Setting up the project board

How to set up the GitHub board that shows every story, and how to add another repo to it. Written 2026-12-27, after the first setup on the **Agent Hub stories** board.

The short version: to put another repo on the board, you only add one line (part 1). Part 2 is for building a new board from scratch.

## Part 1: add another repo to the board

You don't need a second board. One board, **Agent Hub stories**, shows the stories of every repo that Dan tracks.

1. Add the repo to the **Projects tracked** table in [`agents/project-manager.md`](../agents/project-manager.md#projects-tracked). That table is the only list: the daily check and the board sync both read it.
2. The repo needs a `docs/requirements/stories.md` with its stories. `/adopt-agent-hub` sets that up.
3. If the repo is private, check that `PROJECT_BOARD_TOKEN` can read it (part 2, step 7).

At the next sync (5:15 AM, or run it by hand as in part 3), the repo's stories show up as cards titled `<project>: <story>`.

## Part 2: a new board from scratch

### Your clicks on GitHub

Steps 1 to 5 could be done by code later (see **What can't be automated, and why**). Today they're clicks.

1. **Make the board.** On GitHub: your profile, **Projects**, **New project**, the **Board** layout. Its number is the last part of its address (`.../projects/1` is board 1).
2. **Status columns.** Board **Settings** (the ⋯ menu, top right), the **Status** field. Make its options exactly these six, in this order:
   - Planning
   - Backlog
   - Ready to build
   - In progress
   - Review ready
   - Done
3. **Flags.** In the board's own Settings, **+ New field**, name it `Flags`, type **Text**.
4. **Priority.** **+ New field**, name it `Priority`, type **Single select**, options `P1`, `P2`, `P3`, `P4`. What each means is in [`agents/solution-architect.md`](../agents/solution-architect.md), **Priority and size**.
5. **Size.** **+ New field**, name it `Size`, type **Single select**, options `Small`, `Medium`, `Large`, `Extra large`.
6. **The Prioritize view.** At the top of the board, **+ New view**, choose **Table**, name it `Prioritize`. In its filter box type `status:Planning,Backlog`. From the field menu, show the **Priority** and **Size** columns. Click **Save**.
7. **The token.** Make a classic personal access token with the `project` scope, and `repo` too so it can read private repos. Save it in this repo as the secret `PROJECT_BOARD_TOKEN` (repo **Settings**, **Secrets and variables**, **Actions**). The secret has no end date of its own, but the token does: GitHub emails you before it runs out.

### The code side (Claude does this)

- **Point the sync at the board:** `.github/project-board.json` holds the owner and the board number, like `{"owner": "jmysterio", "board_number": 1}`.
- **The sync:** `.github/workflows/project-board.yml` runs `.github/scripts/board-sync.py`. It's a plain script with no Claude, so it costs no Claude usage. Its tests are in `.github/scripts/test-board-sync.py`.
- **What the sync sets:** each card's **Status**, and **Flags** from the story's `# Labels:` line. It never deletes a card and never touches **Priority** or **Size**: those are yours.

## Part 3: running it

- **Every morning** at 5:15 AM Eastern in winter (6:15 AM in summer), before the morning check. The workflow file says how to keep that time when the clocks change.
- **By hand:** the **Actions** tab, **Board sync**, **Run workflow**. Or ask Claude to run it.
- **What happened:** each run keeps a short summary as the artifact `board-sync-summary` on its run page, with what's new, what moved, what waits on you, and anything missing.

## Gotchas from the first setup

- **Exact spelling counts.** The sync matches names letter for letter. `In Progress` (GitHub's default, with a capital P) doesn't match `In progress`, and neither does `Ready to Build`. A space at the end of a name also breaks the match.
- **Issue fields aren't board fields.** GitHub has two kinds of fields: the board's own, and "issue fields" that are shared across GitHub. The sync can't set an issue field. Our `Flags` came out as an issue field. Since 2026-12-27 the sync leaves an issue-field Flags empty and does everything else; its summary says so. If **Status** is ever an issue field, the setup check names it.
- **Read the summary first.** When the board looks empty or stuck, the newest run's summary says what's missing. A sync that "changed nothing" always says why.

## What can't be automated, and why

- **Making the board, its fields and their options (steps 1 to 5):** a script could do these through GitHub's API using `PROJECT_BOARD_TOKEN`. It isn't built yet; it would be a small story for Okufre.
- **The Prioritize view (step 6):** GitHub has no way for code to make or change a view. This one stays a click.
- **The token (step 7):** only you can make a token for your own account, and only you can save a secret.
