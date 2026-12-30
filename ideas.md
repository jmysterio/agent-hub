# Agent Hub Backlog

**Everything in this file is Backlog.** Nothing here gets built until I move it into a project as a story myself.

Ideas to build later. Captured 2026-11-24.

> Numbering kept from the source list. **#1 (Creator Studio) is missing.** #6 below says it should fold into #1, so add #1 here when you have it.

---

## 2. AI DevOps Release Intelligence Platform
**Status: Backlog**

**Best career alignment.** Personal usefulness: High · Portfolio value: Extremely high · Learning: Very high

An AI release manager that looks at repos, PRs, deployments, risks and release readiness. Draws on 8 years of Salesforce DevOps experience.

**What it would do**
- Connect to GitHub repositories.
- Analyze PRs and flag potential conflicts.
- Summarize changes between releases.
- Find missing tests, dependencies and deployment risks.
- Generate release notes.
- Evaluate release readiness.
- Find deployment bottlenecks.
- Create executive-level release reports.
- Recommend improvements from historical deployment data.

**Example prompt:** "Are we ready to deploy Project Falcon 2.3 this Friday? Identify anything that could prevent a successful release." The agent checks open PRs, CI results, branch status, dependencies, test coverage and outstanding approvals, then gives an evidence-based assessment.

**Reference:** [Launch Control (Devpost)](https://devpost.com/software/launch-control-bgp8az)

**AI concepts:** agentic workflows, MCP, GitHub API, structured outputs, multi-agent collaboration, RAG, audit trails, permissions, automated evaluation, enterprise governance.

**Audience:** employers hiring AI engineers, AI solutions architects, DevOps architects, technical consultants.

---

## 3. AI Guitar Coach and Practice Studio
**Status: Backlog**

Personal usefulness: Very high · Portfolio value: High · Learning: Very high

An interactive guitar-learning app that listens to you play, tracks progress and builds personalized practice routines.

**What it would do**
- Track songs, chords, scales and techniques you're learning.
- Create personalized practice plans.
- Listen through the microphone.
- Detect timing and pitch inaccuracies.
- Give feedback on chord transitions.
- Generate quizzes and music theory exercises.
- Track improvement over time.
- Explain difficult musical concepts with AI.

**Similar products:** Museli, Guitar Pro.

**AI concepts:** audio processing, speech/audio models, multimodal AI, local inference, real-time interaction, personalized memory, recommendation systems.

**Note:** Good way to explore Ollama and local AI, but judging guitar performance needs real audio/pitch analysis, not just a language model.

---

## 4. AI Photography Portfolio and Asset Manager
**Status: Backlog**

Personal usefulness: Very high · Portfolio value: High · Learning: Medium–high

A photography website combined with an intelligent digital asset manager.

**What it would do**
- Auto-categorize photographs.
- Generate descriptions and metadata.
- Find similar photos.
- Search the collection in natural language.
- Generate SEO-friendly portfolio pages.
- Suggest collections and galleries.
- Create social media captions.
- Keep a searchable photo archive.

**Example prompt:** "Show me all the industrial architecture photographs I took around Cleveland in the fall."

**AI concepts:** embeddings, vector search, computer vision, image metadata, RAG.

---

## 5. Personal AI Chief of Staff
**Status: Backlog**

Personal usefulness: Extremely high · Portfolio value: Very high · Learning: Extremely high

An assistant that connects Google Calendar, documents, notes, projects and personal workflows.

**What it would do**
- Summarize your day and upcoming commitments.
- Turn notes into tasks.
- Track goals and projects.
- Research topics and organize findings.
- Keep project-specific knowledge.
- Generate weekly reviews.
- Coordinate workflows through agents.

**Note:** Could later complement Kaizen 2027. Keep the two apps separate at first and explore an integration later.

---

## 6. Multi-Platform Social Media Publishing Engine
**Status: Backlog**

Personal usefulness: Extremely high · Portfolio value: High · Learning: High

Manage Instagram, TikTok, YouTube and other channels from one place.

**What it would do**
- Import and organize media.
- Assign captions to photos.
- Generate platform-specific variations.
- Schedule posts.
- Require approval before publishing.
- Track publishing history and engagement.
- Show analytics across accounts.

**Note:** Overlaps with the creator studio idea (#1). Build it as a major module of #1, not a separate competing app. Also pairs naturally with #4 (photo captions).

---

## 7. VHS Tracker (a gift for my brother-in-law)
**Status: Backlog**

Personal usefulness: Low (it's a gift) · Portfolio value: Low–medium · Learning: Medium

A very simple phone app for my brother-in-law to track the VHS movies he owns and the VHS movies he wants to find or buy. It doesn't have to look fancy.

**What it would do**
- Keep two lists: movies he owns, and movies he wants to find or buy.
- About two pages, one per list.
- A very easy screen to add a movie: title, year, and maybe a few other simple details.
- Keep all the data on his phone.
- Export the data so he can move it to a new phone.
- Be extremely simple for him to receive, install and use.

### Solution architect write-up (added 2026-12-15)

Run through `agents/solution-architect.md`. Every story below is **Backlog**: none of them is Ready to build. When this becomes a real project, the stories move into its own repo (`docs/requirements/`), and they still wait for my yes.

**Size:** a new project, so one small v1 epic of three stories, built in this order:

1. **Add a movie:** title, year and which list it goes on.
2. **See the two lists:** an Owned page and a Want page.
3. **Move my list to a new phone:** export the data as one file, then load that file on the new phone.

**Out of scope for v1:** sign-in, accounts, syncing between phones, sharing, cover pictures and prices.

**Sensitive (DevOps list):** a new on-phone database. No sign-in, no paid services. Export is the only way data leaves the phone, and only when he chooses.

**Open questions for me (they change how it's built):**
1. Does he have an iPhone or an Android phone? That decides how he gets and installs it.
2. Besides title and year, which other details should he type in?
3. How should the export reach his new phone: emailed to himself, or saved to his cloud storage?

**Draft stories**

```gherkin
# Status: Backlog
# Epic: VHS Tracker v1
# Out of scope: sign-in, syncing, sharing, cover pictures, prices
# Sensitive (DEVOPS.md list): new on-phone database
# Branch: feature/add-a-movie off the open release branch (project DEVOPS.md)
# Definition of done: see "Definition of done" in agents/solution-architect.md

Feature: Add a movie
  As my brother-in-law
  I want to add a VHS movie with its title and year
  So that I can keep track of what I own and what I want

  Scenario: Add a movie I own
    Given I am on the add screen
    When I type the title and year and choose "I own it"
    Then the movie shows on my Owned page

  Scenario: Add a movie I want
    Given I am on the add screen
    When I type the title and year and choose "I want it"
    Then the movie shows on my Want page

  Scenario: Title left empty
    Given I am on the add screen
    When I try to save without a title
    Then I see a message asking for the title and nothing is saved

# Test script
# 1. Add a movie I own: automated test of that name. Phone check: add one -> expect it on Owned.
# 2. Add a movie I want: automated test of that name. Phone check: add one -> expect it on Want.
# 3. Title left empty: automated test of that name.
```

```gherkin
# Status: Backlog
# Epic: VHS Tracker v1
# Out of scope: sorting and search (not asked for yet)
# Sensitive (DEVOPS.md list): none (reads the movies already saved)
# Branch: feature/two-lists off the open release branch (project DEVOPS.md)
# Definition of done: see "Definition of done" in agents/solution-architect.md

Feature: See the two lists
  As my brother-in-law
  I want one page for movies I own and one for movies I want
  So that I can check my collection or my shopping list quickly

  Scenario: Switch between the lists
    Given I have movies on both lists
    When I tap "Want"
    Then I see only the movies I want, each with its title and year

  Scenario: Empty list
    Given I haven't added any movies I want
    When I open the Want page
    Then I see a short note and a button to add a movie

  Scenario: Movies stay after closing the app
    Given I added a movie
    When I close the app and open it again
    Then the movie is still on its list

# Test script
# 1. Switch between the lists: automated test of that name.
# 2. Empty list: automated test of that name.
# 3. Movies stay after closing the app: automated test of that name. Phone check: close and reopen -> expect the movie still there.
```

```gherkin
# Status: Backlog
# Epic: VHS Tracker v1
# Out of scope: automatic backups, syncing
# Sensitive (DEVOPS.md list): data leaves the phone (only when he exports it)
# Branch: feature/export-import off the open release branch (project DEVOPS.md)
# Definition of done: see "Definition of done" in agents/solution-architect.md

Feature: Move my list to a new phone
  As my brother-in-law
  I want to export my movies and load them on a new phone
  So that I don't lose my list when I change phones

  Scenario: Export the list
    Given I have movies on my lists
    When I tap "Export"
    Then I get one file holding every movie on both lists

  Scenario: Import on a new phone
    Given I have an exported file on my new phone
    When I tap "Import" and pick the file
    Then every movie shows on the same list it was on before

  Scenario: Wrong file
    Given I pick a file that isn't an export from this app
    When I tap "Import"
    Then I see a message saying the file can't be used and my lists don't change

# Test script
# 1. Export the list: automated test of that name.
# 2. Import on a new phone: automated test of that name. Phone check: export, delete the app, reinstall, import -> expect both lists back.
# 3. Wrong file: automated test of that name.
```

**Not written as a story yet:** how he receives and installs it. That waits on open question 1.

---

## 8. A better way to change my priorities
**Status: Decided and set up 2026-12-28. The two loose ends below are now one story, `priorities-read-right`.**

**My decision (2026-12-28):** I edit `priorities.md` myself on the `priorities` branch, which stays open, and open a pull request into `main` when I want it live. Git keeps the history. Priorities may change weekly or daily, so no test may pin what the list says or what order it's in.

**Done:**
- Removed `tests/agent-hub-first.sh`, which failed any change that moved Agent Hub off item 1.
- CI lets `priorities` into `main`, for `priorities.md` only (`DEVOPS.md`).
- Not `release/priorities`: it sorts after every dated release branch, so the release gate, the hotfix merge-back and the board sync would have taken it for the newest release.

**Fixed by `priorities-read-right`, 2026-12-30** (what was wrong):
1. **The "Other repos: ready" line.** `devops/shim/move.sh` needs a line that says exactly that. The 2026-12-28 rewrite says "Other repositories: READY", so moving old repos onto Agent Hub stops.
2. **Project order.** The board sync and the daily check only read lines that start `1. `, and look for a project's name before the first colon. Headings like `### 1.` are ignored.

**The options weighed earlier (2026-12-25):**

**The problem:** agents read the order from `priorities.md` on `main`. Changing it goes through a release, so a new order can wait for days.

**Already ruled out:** the draft plan's `hotfix/priorities` branch. My words: "I dont like using the hotfix release method for something that is not an emergency."

| Option | How a reorder works | Good | Bad |
|---|---|---|---|
| **A. I edit the file on GitHub** | I open `priorities.md` on GitHub, change the order and the `Updated:` date, and save to `main` | Live at once. No Claude, no release, no version tag. Every script keeps reading the same file | Needs a written exception to "only releases and hotfixes go into `main`". A typo goes straight in |
| **B. One pinned GitHub issue** | I edit the issue's text | Live at once, and nothing touches `main` | The board sync, the daily check, `devops/shim/move.sh`, several rulebooks and their tests all read the file today, so they all change |
| **C. Keep the release, use my word until then** | I tell Claude the new order; the file follows in the next release | Nothing to build: "my word overrides it" is already the rule | The order lives in a chat until the release, so another session can miss it |

**Claude's recommendation (not my decision):** A. It's the smallest change, and the only person who can use it is the one who owns the order. Agents still never push to `main`.

**Questions for me:**
1. Am I happy to make the edit myself, or do I want to say it and have Claude do it? If Claude must do it, A is out.
2. May this one file skip the release?

**Test before choosing A:** make one small edit from my phone and see that it saves to `main`, the checks stay green and no version tag appears.

---

## 9. Make Vera and Hyma faster and cheaper
**Status: Backlog. Needs my decision.**

**The problem:** both are slow and use a lot of Claude. What the pull requests show (counted 2026-12-25, reports posted on #192, #194, #195 and #196):

- **Vera:** 16 reports, all fails. Seven of them are on #195 alone. Every new commit needs a new report, so each fix buys another full round.
- **Hyma:** 7 reports on #194, #195 and #196: 4 fails, then a pass on each. She checks a story twice by design: once where it's built, and again on the pull request.

**Timing matters:** #195 makes Vera start by herself on each new commit of a ready security pull request. Once it's on `main`, this cost runs without anyone asking.

| Option | What changes | Good | Bad |
|---|---|---|---|
| **A. Shift left** (mine) | Vera becomes a planning skill: Okufre runs her rules over a story before it's built | Cheapest. Holes get designed out | A plan can't be attacked. Nobody tests the real code |
| **B. Release branches only** (mine) | One real Vera run on the finished release, none per feature | Real attacks, once per release | A hole shows up late, when everything else is waiting on it |
| **C. Both, with a cap** | A short checklist at story time, then one real run per release and one recheck of the fixes | Catches the design mistakes early and still attacks real code | Two things to set up instead of one |

**Claude's recommendation (not my decision):** C. Rare findings after the recheck go to the backlog, which I already decided on 2026-12-25. The launch check stays as it is.

**Hyma's part:** drop one of her two checks. Claude would keep the one on the pull request, because the release gate relies on it. Her job itself stays: she runs the tests for real.

**Measure first, from the last 10 pull requests:** runs per pull request, minutes per run, Claude usage per run, and how many findings were real holes a stranger could use.

**Questions for me:**
1. Is it all right for a security hole to be found at release time instead of on the feature?
2. How many Vera runs may one release cost: one, two or no limit?
3. Should Vera's automatic start stay on until this is decided?

**If #195 comes back:** its two follow-up issues, [#198](https://github.com/jmysterio/agent-hub/issues/198) and [#199](https://github.com/jmysterio/agent-hub/issues/199), were closed on 2026-12-28 because #195 never merged. Reopen them with it.

**Hyma's part is decided (2026-12-28):** `hyma-on-release` moves her pull request check to the release and is built first.

**Would touch:** `agents/security.md`, `agents/qa.md`, `agents/solution-architect.md`, `AGILE-PROCESS.md`, the release gate and both check workflows. All of the workflow parts need my okay.

---

## 10. Second brain in Obsidian
**Status: Backlog. Needs a plan I've approved. Do not build (my call, 2026-12-25).**

**The idea:** see and search what the agents know as a map, plus a private place for my own notes.

**Where it stands:** two drafts exist, neither is approved, and they disagree:

| | Draft 1: build spec | Draft 2: combined plan |
|---|---|---|
| **Where it lives** | Its own `agent-hub-vault` repo, public, as a portfolio piece | A read-only copy of Agent Hub, plus a separate private vault |
| **What's in it** | Folders: inbox, projects, decisions, patterns, postmortems | Pages a script builds from the rulebooks and stories |
| **Lessons** | Good ones get copied into the vault | They stay in the rulebooks; the vault only shows them |
| **Who writes** | Me and the agents | Scripts, and me in the private one |

**Questions for me, in this order:**
1. What do I want to do with it in week one that I can't do today? If there's no answer, it waits.
2. Which draft is the base, or which parts of each?
3. Is any of it public? A portfolio and a private notebook can't be the same vault.
4. May agents write in it, or only read?
5. Where do quick ideas go: GitHub issues, or an inbox note?
6. How is the private part backed up?

**Claude's recommendation (not my decision):** start with draft 2's read-only copy and try it for two weeks. It's the least to build and to undo.

**Already agreed in both drafts:** plain Markdown, no add-ons at first, and nothing private in a public repo.

---

## 11. Lessons loop (part of the second brain, #10)
**Status: Backlog. Needs my decision, together with #10.**

**The idea:** agents read their lessons before each job, and a lesson that keeps coming back turns into a story.

**Decided 2026-12-28:** build only `lesson-root-cause-link`. The other three stay in Backlog.

**Don't write new stories for it yet.** These four cover most of it:
- `lesson-root-cause-link`: every lesson says why it happened and links the proof
- `lesson-helped-count`: each lesson counts how often it helped
- `repeat-lessons-become-checks`: a repeat becomes an automatic check
- `missed-lessons`: Dan finds the lessons nobody logged

**What the draft plan adds:** a `Seen:` count in place of "(repeat)" in the title, a link from a lesson to its story, a "read your lessons first" line, and a `Lessons applied:` line on every pull request.

**One clash to settle:** `repeat-lessons-become-checks` acts when a lesson shows up twice. The draft waits for three.

**Worth knowing:** the lessons board shows one repeat in total, and none for Hyma or Vera, who have no lessons yet. That's thin evidence that a bigger system is needed.

**Questions for me:**
1. Do the four stories fold into one epic, or do I keep them and add only what's missing?
2. Two times or three?
3. Do I want a small trial first: the lesson format and "read your lessons first", then a look after four weeks?

**Claude's recommendation (not my decision):** the small trial. Build the rest only if it cuts repeats.
