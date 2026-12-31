# Build playbook

Lessons from Kaizen (built 2026-11-23 to 2026-12-05), written for any app.
Read it when starting a new app and at the end of each phase. A project's own CLAUDE.md and design file win if they disagree.

## Docs from day one

- `README.md` says what the app is and why it exists, nothing else. It is the portfolio page. Light and dark art can be swapped with `<picture>` and `prefers-color-scheme`.
- `DEVELOPMENT.md` holds status, install and how to develop.
- `docs/decisions.md` is newest first. Each entry separates **Decided (owner)** from **Assumed (change if wrong)**, and lists what was left out.
- `ARCHITECTURE.md` and the design file stay current with each phase.

## Scope

- Run the v1 feature list past `llm-council`. Keep v1 small; everything else is backlog until real use asks for it.
- Build one phase at a time and stop after each for a real-phone check.
- Prove the riskiest assumption first, with a step that changes no data (Kaizen: "can the phone reach the laptop?" before sending anything).

## Data

- Every record has an id, `createdAt`, `updatedAt` and a soft-delete field (`deletedAt`). Recovery now, sync later.
- Define all tables in the first schema version, so later features need no migration.
- Each schema version gets a sample data file and a migration test. Never edit a published version.
- Backup and restore: validate the file and import in one transaction. Testing the restore is a security rule ([rule 8](security.md#8-recovery)).
- Merge restores need a rule for records with no timestamps (settings, device keys). Kaizen's merge overwrote the device's settings until a test pinned it.
- Personal content never goes in the repo ([rule 5](security.md#5-privacy)).

## Time and dates

- One helper makes local `YYYY-MM-DD` keys. Never `toISOString()`, which is UTC.
- One day boundary for the whole app. Kaizen had midnight in some places and 4 AM in others, and it confused both the code and the owner.
- Pages read "today" when they open, so re-read it when the app returns to the front (`visibilitychange`). Otherwise yesterday's ticks show the next morning.
- Test with a fake clock at the edges: 23:59, 00:30, and the start of each part of the day.

## iPhone web apps (PWA)

- iOS may not persist storage ("Storage persisted: No"). Plan an off-device copy from the start.
- `crypto.randomUUID` exists only on https or localhost. Testing over Wi-Fi with plain http breaks it, so keep a fallback.
- The installed Home Screen app and a browser tab have separate storage. Test in the installed app.
- No Web Inspector without a Mac: build a Diagnostics page in Settings (storage, versions, recent errors).
- Hash routing on GitHub Pages, so deep links and offline reloads work without server rewrites.

## Resilience

- An error boundary (a component that catches a crash) around each page, with a way to Settings and Reload. One broken page must not blank the app.
- Unhandled failures (a refused save) show a visible notice, not silence.
- A text box edits its own local copy while focused. Binding it to the stored copy jumps the cursor and drops fast typing.

## Design

- Named color roles (`bg-canvas`, `text-ink`, `bg-primary`) in components, never raw hex. Themes set the values. This made Kaizen's full restyle a small change.
- Check every theme at 393 px wide.
- Over a picture, text sits on a frosted panel. Typing areas stay solid.
- Generated art: make it locally, check for fake signatures and stray text, record the source in a credits file, and keep the generation scripts outside the repo.

## Process

- Every change goes through a PR, then `/ponytail-review`, then the owner's iPhone check, then merge with the owner's OK.
- `/ponytail-audit` at each phase end. Kaizen's two audits each found two real bugs the tests missed.
- Side sessions open the PR and report back. Claude merges a feature PR into a release branch only when the owner asks. A release PR into `main` is always the owner's to merge.
- Merging two PRs back to back cancels the first deploy run. Check that the last run passed.
- **Workaround first:** before handing the owner a manual step (a setting, a secret, a script to run, a click on GitHub), look for a way to automate it or avoid it. Only steps that truly need the owner reach them, each with one line on why it can't be automated (`AGILE-PROCESS.md`, section 12).

## Lessons (newest first)

Jesse, Hyma and Marie write their lessons here until they have their own rulebooks, starting the title with their name (`AGILE-PROCESS.md`, section 10). A pull request that only adds or edits lessons gets the `lessons` label (`AGILE-PROCESS.md`, section 9).

A new lesson copies these four lines:

### YYYY-MM-DD: Name: short title (project)
- **What happened:**
- **Root cause:** (not sure? "not found for certain" and what was ruled out, never a guess)
- **Change:**
- **Shows it:** (link the pull request, check run or issue; nothing to link? where it came from and the date, like "your voice, 2026-12-17")

### 2026-12-24: Dan: his rulebook got so big that every job read far more than it needed (Agent Hub)
- **What happened:** Dan's rulebook had grown to about 12,300 tokens. A fifth of it was changelog, and the noon check read all of it to do one small job. An old rule hid in there too: it still said two retries after the cap became three.
- **Root cause:** every change added words to one file, and nothing said when to stop or where history goes.
- **Fix:** his changelog moved out, which cut the file by a fifth, and the retry cap was corrected. A full split by job was drafted and measured, but it saved the morning check little more, so it waits.
- **Takeaway:** new agents and growing rulebooks follow `guides/agent-files.md`. Move history out first, and split by job only when the numbers say it helps.

### 2026-12-17: Jesse: a test printed PASS for a scenario it only marked MANUAL (Agent Hub)
- **What happened:** Hyma failed the agent-hub-first build (PR #108). Two of its four scenarios only printed a MANUAL line, and the script still printed PASS for one of them, so a scenario looked checked when nothing ran.
- **Root cause:** the story's test plan called both scenarios manual, and I copied that into the script instead of finding a check a run could make.
- **Fix:** the date scenario now compares the "Updated:" line with the date of the last commit that changed priorities.md, and the morning-post scenario checks the rules that make Dan's post lead with item 1. Only the real post stays a MANUAL look for the owner. Retry 1 of 2.
- **Takeaway:** a scenario that only prints MANUAL is "not verified", never PASS. Before calling a scenario manual, look for the rule or file a script can check.

### 2026-12-17: Jesse: the gate stopped a pull request over its description headings (Agent Hub)
- **What happened:** the release gate said "not merged" on PR #110 because its "Tests that actually ran" section was empty. The tests were listed, but under a heading I wrote myself ("Tests that ran"), so the gate couldn't find them.
- **Fix:** rewrote the description with the template's headings (What changed, Tests that actually ran, Scenarios with no automated test, Review) and re-ran the PR's own gate run, which then said "would merge".
- **Takeaway:** write every pull request description from the template's headings, word for word; the gate reads them by name.

### 2026-12-12: The phone kept reloading during a check (XR Fieldbook)
- **What happened:** during the owner's iPhone check, the login page reloaded halfway through typing the password, and the Next.js "N" badge kept blinking "Compiling" and "1 issue". The dev server printed "Compiled in 1ms" after every page load and reloaded every open page about 4 times a second.
- **Root cause:** not found for certain. The log file, the branch's code and a build-then-dev sequence were each tested and ruled out. The likely cause is a bad state in the dev server's on-disk cache, which cleared when a branch switch changed the source files. The "1 issue" was a separate, harmless warning about Chrome's autofill attributes.
- **Fix:** the owner's phone checks now run on the production build (`npm run build`, then `next start`), and each app's `CLAUDE.md` names the command the phone-check skill runs.
- **Takeaway:** the owner reviews the production build, never a dev server, because dev tooling can break the page in ways the real app never will.
