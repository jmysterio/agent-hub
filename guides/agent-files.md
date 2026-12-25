# Agent files

How an agent's files are laid out, and what to do when they get too big. Read it when you add an agent, or when a rulebook grows.
The ideas come from ICM (Interpretable Context Methodology, the [icm-architect](https://github.com/rindig/icm-architect) skill), fitted to how Agent Hub works. Agent Hub's own rules win if the two disagree.

## Every agent

- **One small main file,** `agents/<role>.md`: who the agent is, its rules, its lessons, and where the rest lives.
- **Read only what the job needs.** A job's rules say what to read, and what to leave alone when an agent would wrongly pull it in.
- **Every job says four things:** what it reads, what it does, what it leaves behind, and the one check that ends it.
- **One home per fact.** Link to a rule instead of copying it. A copy goes stale: Dan's noon check still said two retries a week after the cap became three.
- **Rules and history live apart.** No job should have to read a changelog.
- **Start small.** Don't make files for jobs that don't exist yet.

## When it's too big

The guide is about 8,000 tokens for everything one job reads from the agent's own files. Estimate it as bytes divided by 4 (`wc -c`). It's a reason to look, not a failed check: the number is ICM's, and its authors haven't tested it against other sizes.

Take these in order, and stop as soon as it's small enough:

1. **Move the history out.** The changelog goes to `guides/<role>/changelog.md`. Keep the **Changelog** heading in the main file with a pointer, because the rulebook check needs it.
2. **Cut copies.** Replace a rule that lives somewhere else with a link to it.
3. **Split by job,** only when its jobs need different parts. Each job gets one card in `guides/<role>/`, and the main file gets a table saying which card to read for which job. If one job reads nearly everything, a split saves little.

Before a split, measure what each job reads now and would read after. Move the words as they are, so no rule changes by accident. Look for tests, scripts and `.github/rulebook.json` lines that expect the old place. The split is a draft for my yes, like any rulebook change.

## What we don't take from ICM

- **One agent for everything.** Hyma and Vera keep their fresh sessions, so nobody checks their own work.
- **Status in folders.** A story's status comes from GitHub.
- **Its file names.** Agent Hub keeps its own (`agents/<role>.md`, not `AGENTS.md` and `CONTEXT.md`).
