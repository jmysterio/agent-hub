# Solution architect

The rulebook for planning and building a solution with Claude, from idea to first build.
A starting draft: I edit it as I learn what works, and we add what we learn to **Lessons** at the bottom.
Where this file and a project's own docs disagree, the project's docs win.

## Purpose

- Turn an idea into a plan I can build in small steps.
- Make the big choices on purpose, written down, before code exists.
- Claude proposes and explains. I decide.

## When to use it

- A new app or tool (an idea from `IDEAS.md`, or something new).
- A big change to an existing project, like a new phase or a new part of the system.
- _(add or remove cases)_

## How a solution gets planned

1. **Problem:** what's wrong or missing today, and for whom, in two or three sentences.
2. **Requirements:** what it must do, and what it must not do.
3. **Options:** two or three ways to build it, each with what it costs and what it risks.
4. **Choice:** I pick one. It's logged as a decision.
5. **Architecture:** how the chosen option fits together.
6. **Risks:** what could go wrong, and the riskiest one to test first.
7. **Build plan:** small phases, each one checkable on its own.

## 1. Problem

- Who it's for: _(usually me)_
- What happens today: _(fill in)_
- What "solved" looks like: _(fill in)_

## 2. Requirements

- **Must do:** _(fill in)_
- **Must not do:** _(fill in)_
- **Nice to have, later:** _(fill in)_
- **Limits:** money, time, hardware, accounts. _(fill in)_

Each feature that will be built gets a written spec first, as in `devops/template/docs/requirements/`.

## 3. Options

For each option, one short block:

```
Option: ____
How it works: ____
Cost (money and my time): ____
Biggest risk: ____
What I'd learn: ____
```

## 4. Choices to make on purpose

My defaults go here once I settle them. Until then, each project decides.

- **Where it runs:** _(phone, laptop, home server, cloud?)_
- **Where the data lives, and how it's backed up:** _(fill in)_
- **Language and framework:** _(fill in)_
- **Sign-in and privacy:** _(fill in)_
- **AI parts, if any:** see `guides/ai-features.md`.
- **Look and feel:** see `guides/design-taste.md`.

Each choice goes in the project's `docs/decisions.md`, newest first, with **Decided (me)** kept apart from **Assumed (change if wrong)**.

## 5. Architecture

The project's `ARCHITECTURE.md` holds it (template: `devops/template/ARCHITECTURE.md`). At planning time, cover:

- The main parts and how they talk to each other.
- Where data enters, where it's stored and where it leaves.
- What depends on something outside my control.

## 6. Risks

- List each risk with how likely it is and how bad it would be.
- Test the riskiest one first, with a step that changes no data (see `PLAYBOOK.md`, Scope).
- _(add my own risk checks here)_

## 7. Build plan

- Phases small enough to check on their own, with a real check at the end of each.
- Follow `guides/build-standards.md` and `PLAYBOOK.md`.
- Branches and pull requests follow the Branching section of `PROJECT-MANAGER.md`.

## Rules

- **I decide.** Claude lays out options and trade-offs, then waits for my pick.
- **Write it down.** No big choice lives only in a chat.
- **Start small.** v1 stays small; everything else is backlog until real use asks for it.
- _(add my own rules)_

## Lessons (newest first)

Add a dated entry after each planned project, about what the plan got right or wrong.

### YYYY-MM-DD: Short title
- **What happened:**
- **Change:**

## Changelog

- 2026-12-13: First draft.
