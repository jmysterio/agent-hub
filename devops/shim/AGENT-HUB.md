# Agent Hub

This repo follows [Agent Hub](https://github.com/jmysterio/agent-hub), the shared process for all my repos.

Agent Hub version: [{{VERSION}}](https://github.com/jmysterio/agent-hub/tree/{{VERSION}})

- Branches, stories, releases and deploys follow Agent Hub at that version.
- Small tweaks for this repo only live in this repo's own files. Shared changes go into Agent Hub.
- When Agent Hub tags a new version, it opens a pull request here that changes the version line above, and the Process section in `CLAUDE.md` when Agent Hub's text for it changed and nobody edited it here. It also names the release gate and CI files that are out of date. I review it and merge it.
- Don't edit the version line by hand.
