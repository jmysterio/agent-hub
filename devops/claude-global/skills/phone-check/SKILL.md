---
name: phone-check
description: Open an app on my iPhone with a QR code and list what to check. Only for apps whose CLAUDE.md says they run on my iPhone. Use when I want to test, try or see one of them on my phone, ask for a link or QR code to one, say "phone check", or when a visual change to one is finished.
---

# Phone check

I review visual changes on a real iPhone, and I don't want to type addresses or restart servers. Give me one QR code and a short list of what to look at.

A live app of mine may be running on this laptop. A phone check never takes it down.

## 1. Is this app for the phone?

Read the app's `CLAUDE.md`. Go on only if it says it runs on my iPhone. If it doesn't, no phone check runs, even when I ask for one: say why in one line and stop. (If I say the app does belong on my phone, offer to add the line to its `CLAUDE.md`.)

If it's unclear which app I mean, use the one this conversation is about.

## 2. Which code, which command

- Say which branch the folder is on. The phone shows whatever is checked out, so the wrong branch tests the wrong code. Don't switch branches with uncommitted changes: ask.
- Use the phone check command that app's `CLAUDE.md` names, exactly as written, with the port and address it gives.
- If it names none, ask me for the command and the port, and offer to save them in that app's `CLAUDE.md`. Never pick a command or a port yourself, not even the framework's usual one: my live app may be on it.

## 3. Look at the port before you start anything

`<port>` is the one the app's `CLAUDE.md` names.

```powershell
Get-NetTCPConnection -State Listen | Where-Object LocalPort -eq <port> | ForEach-Object { $p = Get-CimInstance Win32_Process -Filter "ProcessId=$($_.OwningProcess)"; "id $($p.ProcessId) started $($p.CreationDate) $($p.CommandLine)" }
```

- **Nothing there:** go to step 4.
- **A live-reloading server from this same folder:** use it as it is, and skip starting one.
- **Anything else:** leave it running and tell me what it is, whichever app it is. Then wait for me. That holds when it looks old, stuck or unused, and when it's this same app. A production server shows an old build, so say that a page that loads there proves nothing about the new change.

## 4. Start it and find the address

1. Start the command in the background from the app's folder. Then run step 3's lookup again and note the id and start time of the process that now holds the port. That's the server you started.
2. If the command makes a production build, a later change means: stop your own server, build, start again. Building while it runs can fail on locked files.
3. If the app's `CLAUDE.md` gives the address to open, use that. Otherwise find the laptop's address every time, because it changes:

   ```powershell
   Get-NetIPConfiguration | Where-Object { $_.IPv4DefaultGateway -and $_.NetAdapter.Status -eq 'Up' } | ForEach-Object { '{0} | {1} | {2}' -f $_.InterfaceAlias, $_.IPv4Address.IPAddress, (Get-NetConnectionProfile -InterfaceIndex $_.InterfaceIndex).NetworkCategory }
   ```

   Use the Wi-Fi or Ethernet row, not a VPN. If the network is `Public`, stop and say so: the laptop's firewall blocks the phone there. Never change that setting or a firewall rule.
4. Load the page at that address, not `localhost`. Show the code only after the page answers.

## 5. Show the QR code

Show it as a picture in the chat (`mcp__visualize__show_widget`, its `read_me` first, or whatever this session has for showing a page), and give the address as text too:

```html
<h2 class="sr-only">QR code that opens the app on the phone</h2>
<div style="background:#fff;padding:16px;display:inline-block"><div id="qr"></div></div>
<script src="https://cdnjs.cloudflare.com/ajax/libs/qrcodejs/1.0.0/qrcode.min.js"></script>
<script>new QRCode(document.getElementById('qr'), { text: 'ADDRESS_HERE', width: 220, height: 220 });</script>
```

Keep the white box: without it, the camera can't read the code in dark mode. Never put a token or password in the address.

## 6. Say what to check

Give three to six things from the actual change (compare the branch with the one it will merge into), each one action and what to expect. Then add the ones of these the change touches. They're my recurring notes:

- Nothing runs off the side of the screen, date fields included.
- Saving visibly confirms.
- Add buttons are at the top, and long lists collapse.
- Related records link both ways.
- No clutter that one person doesn't need.

I type passwords on the phone; never ask me for one. If the app uses real data, tell me to use throwaway records. Ask for my notes in one batch.

If the page won't load on the phone: same Wi-Fi (not guest or cellular), VPN off on both, network still Private, then refresh.

## 7. When I'm done

Leave the server running while I test. Stop only a server you started in this check: look at the port again, and stop that one process by its id only if its id and start time are the ones you noted in step 4. If you used a server that was already there, or you aren't sure, leave it running and say so.
