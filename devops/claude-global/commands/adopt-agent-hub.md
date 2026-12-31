---
description: Make this repo follow Agent Hub through a tiny shim (replaces /adopt-devops)
---

Make this repo follow Agent Hub. Agent Hub: `~/Documents/Repositories/agent-hub`. If it's not there, ask me where it is.

One run does all of it: one question at most, one OK from me, two pull requests, and one list of steps for me at the end. This repo gets these, and nothing else:
- `AGENT-HUB.md`: names the Agent Hub version this repo uses and links back to it.
- A `## Process` section in `CLAUDE.md` that points to Agent Hub (created if the repo has no `CLAUDE.md`).
- The version-tag workflow, `.github/workflows/version-tag.yml`, and its script `.github/scripts/next-version-tag.sh`: every release or hotfix merged into `main` gets a dated tag.

An older repo (one set up by `/adopt-devops`, with its own `## Process` section and a full `DEVOPS.md`) is **moved** instead: `devops/shim/move.sh` adds the shim, keeps the repo's own rules (the **What's different here** section of its `DEVOPS.md`), turns the rest of `DEVOPS.md` into a pointer to Agent Hub, updates old story status words, and adds the version-tag files if they're missing.

Templates: `devops/shim/` in Agent Hub. Don't change any file before step 4.

## 1. Look before touching
- First, the hold: Agent Hub's `priorities.md` on `main` must have a line that says `Other repositories: READY` (`Other repos: ready` counts too, in capitals or not, with nothing after it). It's a line only I add. Without it, say Agent Hub isn't released to other repos yet, change nothing and stop.
- `git status`. If there's uncommitted work, stop and ask what to do with it. Never discard it.
- `git fetch --prune`. Make sure local `main` matches `origin/main`.
- In Agent Hub: `git fetch --tags`, so you see the newest version.
- If the repo already has `AGENT-HUB.md`, it already follows Agent Hub: say so and stop.
- If its `CLAUDE.md` already has a `## Process` section (a repo from `/adopt-devops`), it's a move: run `bash ~/Documents/Repositories/agent-hub/devops/shim/move.sh plan .` from the repo root. It changes nothing. If it refuses, tell me why and stop.
- **Clashing rules.** Read the repo's whole `CLAUDE.md`, and any `DEVOPS.md` or `CONTRIBUTING.md`, for its own branch, merge or release rules, under any heading, not only **Process**. Compare each one with Agent Hub's `devops/template/DEVOPS.md`. Write down the exact words of each one that says something else.

## 2. Show me the plan
A new repo, in a few lines: the files, the Agent Hub version (the newest `v...` tag in Agent Hub), the branch, and the second pull request in Agent Hub.
A move: what `move.sh plan` printed (every file, the Process section it replaces, the `DEVOPS.md` sections that go), plus the branch and the second pull request.

If step 1 found clashing rules, quote each one word for word, next to what Agent Hub says instead. Then ask one question for all of them: **Agent Hub's way, or keep the app's way as a written exception?** No clashes, no question.
Wait for my OK. My answer to the question counts as the OK when I give both at once.

## 3. Branch
- The repo has an open release branch: make `feature/adopt-agent-hub` from it. The pull request goes into that release branch.
- It has none (a new repo): cut `release/<today>` from `origin/main`. The pull request goes into `main`.

## 4. This repo's pull request (after my OK)
1. From the repo root, for a new repo:
   ```bash
   hub=~/Documents/Repositories/agent-hub
   bash "$hub/devops/shim/adopt.sh" . &&
     mkdir -p .github/workflows .github/scripts &&
     cp -n "$hub/devops/template/.github/workflows/version-tag.yml" .github/workflows/ &&
     cp -n "$hub/devops/template/.github/scripts/next-version-tag.sh" .github/scripts/
   ```
   A move: `bash ~/Documents/Repositories/agent-hub/devops/shim/move.sh apply .`, which adds the version-tag files itself. Either script refuses if step 1 should have stopped you, or if Agent Hub has no version tag yet. Then tell me and stop.
2. My answer on clashing rules goes in here too:
   - **Agent Hub's way:** take those rules out of the file they're in, and nothing else around them.
   - **Keep the app's way:** move them under a `## This repo's exceptions` heading right after the Process section, starting with "These win over Agent Hub here (my call, <date>):". Take them out of where they were, so there's one set of rules.
3. `git status` must show only `AGENT-HUB.md`, `CLAUDE.md`, `.github/workflows/version-tag.yml` and `.github/scripts/next-version-tag.sh` and any other file a clashing rule came out of (a move: only the files the plan named, at most those plus `DEVOPS.md` and `docs/requirements/stories.md`). If anything else changed, stop and tell me.
4. Commit as `chore: follow Agent Hub <version>` (a move: `chore: move onto Agent Hub <version>`), push with `-u`, and open the pull request (step 3 says where). Plain-English bullets first: what the files do, that a new Agent Hub version will open an update pull request here, and what happened to each clashing rule. Say **merge this one first**.
5. Don't merge it. I review and merge it.

## 5. Agent Hub's pull request
In the same run, without asking again. My OK in step 2 covered it.
1. Work in a new git worktree of Agent Hub, so its folder stays as it is: `feature/adopt-<repo>` from its open release branch, or cut one if none is open.
2. Add the repo to the update list, with the version and today's date:
   ```bash
   repo=<owner>/<repo> version=<version> today=<YYYY-MM-DD>
   jq --arg r "$repo" --arg v "$version" --arg d "$today" '.repos |= (if index($r) then . else . + [$r] end) | .joined[$r] = {version: $v, date: $d}' .github/agent-hub-repos.json >list.tmp && mv list.tmp .github/agent-hub-repos.json
   ```
3. Add a row for it to Dan's project list: the table under **Projects tracked** in `agents/project-manager.md`. The daily check and the board read that table. If the goal or deadline isn't written in the repo, put "owner to say", don't guess and don't ask.
4. Commit as `chore: add <repo> to the update list`, push, and open the pull request. Its first line says **Merge this second, after** and links this repo's pull request: before that one is in, the repo has no `AGENT-HUB.md` to update. It touches `.github/`, so it waits for me.

## 6. Is main protected?
Read it, don't change it. Claude never touches this setting.
```bash
gh api repos/<owner>/<repo> --jq .private
gh api repos/<owner>/<repo>/branches/main/protection --jq '{pull_request: (.required_pull_request_reviews != null), approvals: (.required_pull_request_reviews.required_approving_review_count // 0), no_bypassing: .enforce_admins.enabled, force_pushes: .allow_force_pushes.enabled}'
```
`main` is protected only when the second one says `pull_request: true`, `approvals: 0`, `no_bypassing: true` and `force_pushes: false`. "Branch not protected" (404) means no rule. Any other error means you couldn't read it: say that, never "protected".
- **Private:** skip it, and say in one line: "GitHub charges for protection on private repos. The push guard covers this one."
- **Already protected:** skip it, and say in one line that `main` is already protected.
- **Public, with a rule that says something else:** the link is `https://github.com/<owner>/<repo>/settings/branches`, **Edit** next to `main`, and only the boxes to change.
- **Public and not protected:** these steps go into my list in step 7, with the real link:
  1. Open `https://github.com/<owner>/<repo>/settings/branch_protection_rules/new`.
  2. **Branch name pattern:** type `main`.
  3. Tick **Require a pull request before merging**.
  4. Untick **Require approvals**, right under it.
  5. Tick **Do not allow bypassing the above settings**. Without it GitHub lets my own account skip the rule, and every agent works from my account.
  6. Leave every other box unticked. Click **Create**. It worked when the page lists a rule for `main`.

  Warning, in one line: leave **Require approvals** ticked and you're locked out, because GitHub won't let you approve your own pull request.

When I say it's done, read it back with the same command and say in plain words whether `main` is protected. If it isn't, say which box to change.

**Merged branches.** They should delete themselves (Justin's job 10 in `agents/release-manager.md`). Read it, don't change it:
```bash
gh api repos/<owner>/<repo> --jq '.delete_branch_on_merge'
```
- **`true`:** skip it, and say in one line that it's on.
- **`false`:** these steps go into my list in step 7:
  1. Only if the repo has a branch besides `main` that stays open for good (its `DEVOPS.md` or `CLAUDE.md` says so): protect that branch first, at the same link as `main`, with its own name as the pattern and **Allow deletions** unticked. GitHub deletes it at its next merge otherwise. A private repo on the free plan can't protect it, so leave the setting off there and say so.
  2. Open `https://github.com/<owner>/<repo>/settings`, scroll to **Pull Requests**, and tick **Automatically delete head branches**. It saves by itself.
- **Anything else:** you couldn't read it. Say that, never "it's on".

## 7. Hand off: my steps, once
Do everything you can yourself first. Then give me one numbered list, and nothing for me to do outside it. Each step has a link, the exact values and how to tell it worked:
1. Merge this repo's pull request. It worked when it says **Merged**.
2. Merge Agent Hub's pull request, second.
3. Merge the release pull request in each repo whose change went into a release branch (this repo's, then Agent Hub's), when you're ready to release. New versions reach this repo once both are on `main`.
4. Give the update token access to this repo: <https://github.com/settings/personal-access-tokens> → the token saved as `AGENT_HUB_UPDATE_TOKEN` → **Edit** → **Repository access** → add the repo → **Update**. It worked when the repo is on the token's list. Claude can't read this one back, so it goes by my word.
5. Protect `main`: the steps from step 6, only when they apply.
6. Turn on deleting merged branches: the steps from step 6, only when they apply.

## 8. Is it finished?
Call it done only when you've read all of this back from GitHub just now, not from memory:
- This repo's `main` has `AGENT-HUB.md`: `gh api "repos/<owner>/<repo>/contents/AGENT-HUB.md?ref=main" --jq .name`
- The repo is on the update list on Agent Hub's `main`: `gh api "repos/jmysterio/agent-hub/contents/.github/agent-hub-repos.json?ref=main" --jq '.content | @base64d | fromjson | .repos[]'`
- `main` is protected, read back as in step 6, or the repo is private.
- Merged branches delete themselves: `delete_branch_on_merge` reads `true`, or it's off on purpose for a branch that can't be protected.
- I said the token has access.

Until then, say it isn't finished and name what's missing. An open pull request isn't done, and neither is one merged only into a release branch.

The git-guard hook and `/start-session` work in a repo with only the shim: `AGENT-HUB.md` switches them on, as `DEVOPS.md` does.
