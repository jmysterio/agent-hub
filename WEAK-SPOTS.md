# Weak spots and open lessons

Newest first. Claude retests these in quizzes. Mark an item done once the owner can explain it.

## Dropped (2026-12-02: no more lessons on Kaizen; learning moves to XR Fieldbook)
- Kaizen PRs 4, 5 and 6 (laptop copies) were never explained back. Kept for the record.

## To retest
- **Where Kaizen's data lives:** IndexedDB on the phone; the JSON backup is a copy (PR 2 Q2).
- **When a record gets its id,** and why changing the generator doesn't change existing records (PR 2 Q2).
- **Reading a test:** what it sets up or takes away, what it runs, what it checks (PR 2 Q3).
- **Secure pages:** what https or localhost gives an app that plain http doesn't (PR 2 Q2).

## 2026-11-30 — Kaizen PR 2: saving over Wi-Fi (1 right, 2 partly, one hint used on each)
https://github.com/jmysterio/kaizen/pull/2, merged 2026-11-29 before the explain-back.

**Q1. What changed? Where did Kaizen get its IDs before, and where does it get them now?**
- **Owner:** "It was getting the unique id's from crypto.randomuuid. It now gets them from newID in the id.ts file."
- **Verdict:** ✅
- **Answer:** Correct. `newId()` still uses `crypto.randomUUID()` where the browser offers it (https or localhost) and builds the same kind of id from `crypto.getRandomValues()` where it doesn't.

**Q2. What could break? Why can't this change affect entries that already exist?**
- **Owner, first try:** "We are still using http offline mode. The entries I already have are stored in the json file that I exported as a back up."
- **Owner, after a hint:** "If bad id's were created then all existing records could be negatively affected. So we need to make sure that unique id's are actually unique?"
- **Verdict:** 🟡 uniqueness is the right risk; existing records aren't the ones at risk
- **Answer:** A record gets its id once, when it's created, and keeps it. `newId()` only runs for new records, and the schema didn't change. A duplicate id couldn't overwrite an old entry, because `table.add()` refuses an id that already exists, so the new save would fail instead. What could break is saving new records.

**Q3. Which test proves it, and how do we know that test is real?**
- **Owner, first try:** "Crypto.randomuuid is the test and it failed before the fix, now it works after."
- **Owner, after a hint:** "Im looking at the test...I really dont know what it takes away. I see await remove e.id?"
- **Verdict:** 🟡 knew that "failed before, passes after" makes it real; couldn't find what the test does
- **Answer:** "creates records with valid unique ids when randomUUID is missing (http over Wi-Fi)" in `src/data/data.test.ts`. `vi.stubGlobal('crypto', …)` swaps in a fake `crypto` without `randomUUID`, then the test saves two entries and checks that the ids have the right shape and differ. The `remove(e.id)` line belongs to the test above it, which checks soft delete.
