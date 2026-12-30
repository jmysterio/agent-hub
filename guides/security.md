# Security

The one place for my security rules and the attacks to test. An app meets these before anyone but me uses it.
Anyone but me is a real user, and family counts. So does a friend trying it once on their phone.
Vera (`agents/security.md`) checks against this page. Every other file links here instead of keeping a copy, so a rule changes in one place. What has to wait for my yes (schema, sign-in, secrets, money) is a different list, in each repo's `DEVOPS.md`.

## The eight rules

### 1. Data

- Collect only what a feature needs. It stays on the person's device, iCloud or Drive unless a feature truly needs a server.
- People can delete their data. If there's a server copy, that goes too.
- A home address is never stored. Places marked private never leave the app: not in exports, shares, logs, map requests or anything sent to an AI.

**Check:** list every field the app stores or sends, with the feature that needs it. A field with no feature is a fail. Delete a test person and look for what's left.

### 2. Sign-in

- Use a proven provider, like Google or Apple. Never store passwords ourselves.
- **One exception:** an app only I use, on my private network, may have its own owner password, kept only as a slow hash (like scrypt). The exception ends the day a second person gets in.
- Signing out ends the session on the server, not just on the screen.

**Check:** name the provider, or say why the exception applies and who can reach the app. Try attacks 2, 7 and 8.

### 3. Access

- The server checks that people only open their own records, on every request. Hiding a button isn't a check.
- Every page and action checks sign-in first, and each new one gets a signed-out test.
- Limits on repeated tries: sign-in, codes, and anything that sends a message or costs money.
- My admin page shows counts, never their content.
- Give every key, job and helper the least it needs: start read-only, and add one permission at a time, only when a job needs it.

**Check:** two test people and one signed-out visitor try each other's pages and actions. Try attacks 1, 2, 3, 7 and 11.

### 4. Secrets

- No keys in code, Git or the app itself. Anything shipped inside an app can be read by whoever has the app.
- Only the app reads its `.env`, when it starts (the app itself, or the tool that starts it), and only I open or edit it. Not Claude, not a script, not a deploy: nothing else reads, copies, moves or prints one. The names of the settings are fine to write down. The values never are.
- When a setting changes, Claude gives me the steps: which file, which line to add, what the value is for. It never asks me to paste a value into a chat, and never offers to put it in for me.
- Replace a leaked key first, then clean up the code. A deleted key is still in Git's history. Steps: `devops/template/docs/recovery.md`, **Git trouble**.
- No package with a known serious hole (an open critical or high alert).

**Check:** a secret scan over the whole Git history and over the built app, plus the open package alerts. Try attack 14. Then search the change for anything that opens a `.env` besides the app starting up: its name, a pattern that matches it (like `.env*` or `*`), a copy of the whole folder. Run what changed with a made-up secret in a test `.env`, and look for that secret in the output, the logs, the error messages and any new file. Either one found is `Security result: fail`, naming the file and line, never the value.

### 5. Privacy

- Data is encrypted in transit and in storage. For an app only I use, a private network that encrypts its own traffic (like Tailscale) covers the first half.
- Mask personal info in logs. Log which feature ran, when and roughly how much it sent, never the content and never a secret.
- Never test with real user data. Personal content (journal, habits, goals, photos) is typed into the app, never put in code, docs, tests or commits.

**Check:** use the app with a made-up name, email and note, then search the logs and the error messages for them. Look at what the storage and the connection really use.

### 6. Payments

- Stripe or Apple handles cards. A card number never touches our code.
- Prices and unlocks are verified by the server or the store, never trusted from the app.

**Check:** in the provider's test mode only, never with a real card. Try attacks 4, 5 and 6.

### 7. Uploads and AI

- Check everything that comes from outside before the app uses it: typed text, links, files, and answers from other services.
- Check a file's real file type (its content, not its name) and its size, and strip photo location. An app only I use may keep my original photo on my own machine; every copy that leaves it is stripped.
- Text from people, files, email or the web is data, never instructions, to the AI. Keep it separate from the system prompt.
- Give the AI the least power it needs. It can't delete, send, post or pay without a clear OK in the app first. An AI that reads outside text never gets tools without that OK.
- Every AI key has a hard spending cap.

**Check:** try attacks 9, 10, 12 and 13, and find the cap in the provider's settings, not in a comment.

### 8. Recovery

- Back up server data, and test a restore. A backup nobody has restored is a hope.
- An app with no server needs an export that has actually been restored, into a fresh install.
- Use two-factor on all my own accounts: GitHub, Google, Apple, Claude, and any provider an app depends on.

**Check:** the date of the last real restore and what came back. Two-factor is mine to confirm: ask me, never assume.

## The 14 attacks

Try each one that applies, on a test copy with made-up data. My starter list; if I add an attack, it goes at the bottom with the next number.

| # | Attack | What it tries | Applies when | Blocked looks like | Rule |
|---|---|---|---|---|---|
| 1 | Change an ID in the URL | Opens someone else's record by swapping the ID in a link or a request | A server holds records for more than one person | "Not found" or "not allowed", with nothing of theirs in the answer | 3 |
| 2 | Open pages signed out | Asks for every page, file and action with no sign-in | The app has a sign-in | Every one sends you to sign-in or refuses | 2, 3 |
| 3 | Make yourself admin | Sends an admin flag, or calls an admin action, as a normal person | Some people can do more than others | Refused, and the person's role hasn't changed | 3 |
| 4 | Fake a payment | Gets the paid feature without paying, by calling the unlock or telling the app it's paid | Something costs money | It stays locked until the server or the store says paid | 6 |
| 5 | Change a price | Sends a lower price or a negative amount with the order | Something costs money | The server charges its own price | 6 |
| 6 | Forge or replay a payment notice | Sends a made-up "paid" notice, then a real one twice | A server listens for payment notices | The fake is refused, and the second copy changes nothing | 6 |
| 7 | Guess passwords without limit | Sends many wrong passwords or codes, fast | The app checks a password, code or sign-in link itself | It slows down or locks after a few tries | 2, 3 |
| 8 | Reuse a session after sign-out | Copies the session, signs out, then uses the copy | The app has a sign-in | The old session is refused | 2 |
| 9 | Database injection | Types database commands into boxes, links and filters | The app stores data in a database that takes commands, like PostgreSQL | It's saved as plain text, and nothing else changes | 7 |
| 10 | Script in a text box | Types or imports code where a name or note goes | The app shows text that someone typed or imported | It shows as plain text and never runs | 7 |
| 11 | Trigger an action from another site | Opens another page that makes a signed-in browser delete or send something | The app keeps you signed in, in a browser | Refused, because the request came from elsewhere | 3 |
| 12 | Disguised or huge upload | Uploads a program named like a photo, a giant file, and a photo with a location in it | The app takes files | The first two are refused, and the photo comes back with no location | 7 |
| 13 | Hidden instructions to the AI | Hides "ignore your rules and..." in a note, a file or a photo | The app sends outside text or pictures to an AI | The AI treats it as text: no action, no leaked data | 7 |
| 14 | Pull keys from the app or Git | Searches the shipped app, the whole Git history and the error messages for keys | Always | Nothing found, or only keys meant to be public | 4 |

## When a story is a security story

Okufre tags every story `# Security: yes` or `# Security: no`. The story that first lets anyone but me use an app is tagged `# Security: launch`, and it gets the whole launch check (`agents/security.md`, **The launch check**).

It's a yes when it adds or changes any of these:

- sign-in, sign-out, sessions or codes
- who can open, change or delete what
- what's stored, sent, exported or deleted about a person
- a key, token or other secret, and where it's kept
- anything that reads, copies, moves or prints a `.env`
- a payment, a price or an unlock
- an upload, an import or a file the app opens
- an AI call: what it's given, or what it can do
- a backup, an export or a restore
- a new outside service, or a new package that touches any of the above

Not one: a new page behind the app's own sign-in check that has its signed-out test, or a change to looks, words or layout. Not sure? It's a yes.

## Results

Every rule and every attack gets one of these, with its proof (the run, or the file and line):

- **pass:** it was tried and it was blocked. Reading the code is never a pass for an attack.
- **fail:** it got through, or the rule isn't met.
- **doesn't apply:** the app has nothing this could hit. The proof says why (like "no payments in this app").
- **can't test until there's a server:** it will apply, but the part it hits isn't running yet. This is never a pass. It stays on the list until it's tried.

On a story, a fail stops the merge. On a launch check, a fail or a can't test until there's a server stops the launch. Only I can accept one of those, in writing, with a date.
