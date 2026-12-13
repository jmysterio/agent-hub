# ARCHITECTURE.md

What this app is and how it's built. Keep it short. Update it when the architecture changes, and log why in `decisions.md`.

## What it is
TODO: one or two sentences. Who uses it, for what.

## How it runs
- Where: TODO (laptop only / laptop + phone over Tailscale / homelab)
- Live folder: TODO (from `scripts/deploy.config.ps1`)
- Live URL: TODO (what the phone or browser opens)
- Dev URL: TODO (a different port from live)

## Stack
- Language and framework: TODO
- Database: TODO (engine, live database name, dev database name)
- Key libraries: TODO

## Folders
```
TODO: top-level folders and what lives in each
```

## Data
- What's stored: TODO
- Backups: TODO (e.g. nightly copy to Documents\Input Data)
- Restore steps: see `docs/recovery.md`

## Outside services and keys
Names only, never values. Keys live in `.env` (git-ignored).
- TODO: e.g. Google Maps embed API key (GOOGLE_MAPS_KEY)

## Tests
- How to run: TODO
- What's covered: TODO

## Constraints
- TODO: things that must stay true (e.g. must work on iPhone Safari, must run without internet)
