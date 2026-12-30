# Phone apps

Only for apps whose CLAUDE.md says they run on my iPhone.

## What the app's CLAUDE.md says

The `phone-check` skill names no app and no port. It reads these two lines, and asks me when the second is missing:

```
Runs on my iPhone: yes
Phone check: `<command>` on port <port>, then open `<address or path>`
```

Pick a port the live app never uses, so a check can't take it down.

## Every visual change

1. Right after the change, open it yourself in the Claude browser at iPhone width (393 px), so I don't have to click anything.
2. Review it against `design-taste.md`, fix what you find, and tell me what you fixed.
3. Run the `phone-check` skill.
4. Give me a QR code that opens the running app on my phone. Never make me type a URL.

## Test steps for me

- Write each step from a scenario in the story's `.feature` file, not from memory.
- Say what must exist first, like a saved ride report, and whether the step is for the phone or the computer.
- Run every step yourself at iPhone width before you send it. If you can't do a step, I can't either: fix the step or tell me.

## Connecting phone and laptop: Tailscale by default

- Use Tailscale for moving data and reaching the app between my phone and laptop. It worked well for Kaizen. This stays the default until my homelab server exists.
- Point the QR code at the laptop's Tailscale address. That works off home Wi-Fi too. When a feature needs https (location, camera, install to home screen, offline storage), serve the app over Tailscale's https address.
- If an app's requirements don't fit Tailscale, say why during planning and propose an alternative. I pick.
- Without Tailscale, a QR link only works on the same Wi-Fi, needs the dev server listening on the laptop's network address (not only `localhost`), and isn't https.

## Testing on the real iPhone

You can't touch my phone, so:

- Before building on a risky phone assumption (storage, install, network, https-only features), give me a short test checklist: the steps, what I should see, and what counts as a failure.
- Wait for my report before building on it.
- In the end-of-build report, list anything that hasn't been checked on the real iPhone yet.
