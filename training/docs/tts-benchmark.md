# Voice comparison

Kokoro is first and Piper is the backup. This is provisional: Piper hasn't been measured yet, and nobody has listened to the two side by side.

The owner heard Kokoro's `af_heart` on 2026-12-25: "The voice is ok. But if there are options, I think a deeper male voice would be preferred." So the voice is now `am_onyx`, the lowest of Kokoro's thirteen male voices that we tried, at a median pitch of about 86 Hz. The next lowest is `bm_lewis` (British, 98 Hz). To change it, edit `voice` in `training/config/tts.json`. A changed voice doesn't need a new script approval.

`training-video benchmark-voices` has each voice read the same 100 words three times. It writes the recordings to `voice-benchmark` in the workspace and prints this table. The words include the hard ones: Okufre, Hyma, NEON//OPS, CI, QA and SQLite.

## Measured on a cloud Linux machine, without a graphics card, 2026-12-25

| Voice | Audio | First run | Later runs | Words a minute | Spread between runs | Pauses | Licence | Needs | How it sounds |
|---|---|---|---|---|---|---|---|---|---|
| Kokoro, `af_heart` | 36.6 s | 10.2 s | 9.6 s | 162 | 0.01 s | 16, longest 0.68 s | Apache 2.0 (its phonemizer is GPL-3.0) | Python package, about 340 MB of models | owner's ear |
| Piper, `en_US-ljspeech-high` | not run: its voice is on huggingface.co, which this machine can't reach | | | | | | GPL-3.0 (voice trained on public domain recordings) | Python package, about 110 MB of models | owner's ear |

## Still to do on the owner's PC

1. `training-video doctor --download-voices`. It prints a fingerprint for both Piper files. Compare each with the SHA-256 shown on that file's page on huggingface.co. If they match, put them in `training/config/tts.json`: until then Piper is never used. The Piper download addresses haven't been tried yet either.
2. `training-video benchmark-voices`, then replace the table above with that one.
3. Play a recording of each voice, pick one, and write why here. To change the first voice, swap `order` in `tts.json`.
