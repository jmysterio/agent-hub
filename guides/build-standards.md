# Build standards

Read this for any non-trivial build. These are defaults, not laws. If a design needs to break one, say why in one line and break it.

## Before building

- List everything the change touches: callers, tests, config, docs. That list is the scope. Anything else is extra.
- If something already exists (a system, config or data), look at it before designing. If you can't check it, say "not checked" instead of assuming it's missing. A collision or duplicate stops for my call.
- Think about what comes before and after. Reuse what's built. Don't block a likely next feature, and don't build it early.

## Architecture

- Keep the logic in code you can run and test by hand. Glue (schedulers, workflows, wrappers) only passes inputs in and outputs out.
- Put code at the lowest layer that solves the problem. If 2 or more things share it, it goes in a shared folder. If only one thing uses it, it lives next to that thing.
- Each unit finds its own files and config by relative path, so it works the same wherever it's called from.
- No hardcoded URLs, usernames, thresholds or IDs. They come in as config or inputs.
- Keep values in the form the platform gives you. No wrappers or options "for later".

## Safety

- Security rules (least access, outside input, secrets, privacy) are in [security.md](security.md). An app meets them before anyone but me uses it.
- Get my approval before anything destructive or outward-facing: deleting, deploying, posting, emailing. Automation proposes and I confirm.
- Keep any error handling that prevents data loss.
- Know the blast radius before changing something shared: what uses it, whether it stays backwards compatible, and how to roll back.
- To make B match A, compare against A's current state, not its change history.

## Testing

- Run the logic directly first. Syntax check and lint before pushing.
- New non-trivial logic (branches, loops, parsers, money, security) gets at least one small test.
- Try it on a safe copy before real data: a test file, a dry-run flag, a copy of the database.
- Check output against the real source. Don't trust it just because it looks right.
- After a deploy or write, check the result itself (does the thing exist, is the count right), not only the exit code.
- Break "done" into numbered criteria (C1, C2…). Mark each one as automated test, manual check (I ran it), partial or blocked. "Looks fine" is not evidence. Record what was run, when, and the result.
- Browser tests that share a database run one at a time, or each gets its own database.
- In a browser test, wait for the page or text you expect, never for a set time.
- Before a release, run the browser tests several times in a row on the laptop, so a random failure shows up there and not on GitHub.
- For a test that fails at random, slow the step down on purpose until it fails every time, then fix the cause.
- Mirror CI checks as local hooks (pre-commit, pre-push). Warn when advisory, and block only when it really matters.

## Rollout and rollback

- Know the rollback step before shipping. Prefer changes where nothing is destroyed.
- Try risky changes on one copy or one device before everything.
- A breaking change to inputs, outputs or stored data formats needs a migration plan and an export first.

## Documentation

- Docs ship in the same change as the code. If it's undocumented, it isn't done.
- Every project gets a README covering what it does, how to run it, one example, and how to troubleshoot.
- Write operational steps down (run, verify, roll back) so I don't have to remember them.
- Comments explain why, not what. Mark known shortcuts as `shortcut: <limit>, <when to upgrade>`.
- After something breaks, add a lessons entry to `agent-hub/guides/playbook.md`: its four lines are What happened, Root cause, Change and Shows it (the template is at the top of its Lessons). Newest goes on top.
- Write for someone who skims. Lead with the answer, then the reasoning. Never cut a warning, open question or flagged risk.

## Habits

- One branch per change.
- Before merging, look at the change through five lenses: architecture, blast radius, security, docs and testing.
- If you do something twice, offer to turn it into a skill. Keep the skill thin: a script makes the decision, and Claude explains and offers to run it. Answering a question must never silently change anything.
