# Handoff: Force 2, after the scenario tests (25 Dec 2026)

Branch `mc/force-habit-tracker-core`, last code commit `f0750e3`. Committed, not pushed, not merged. The repo is public.

## Done
- Mac, iPhone and Android apps: list, takeover, set times, last 7 days, reminders, list kept in sight.
- Scenario tests with made-up lists (4 to 300 habits, 3 years of ticks, broken and unreadable files, odd names).
  No crash anywhere. Two bugs found and fixed in `f0750e3`:
  1. iPhone: the edit screen broke with a list longer than the text box, and the cursor opened after the first letter.
  2. A habit line could read back as a different habit (`Gym @ mon`, names starting with `-`, `*` or a box).
- `./force check` passes (28 Swift tests, Android tests, lint; 134 shared cases). Release builds pass on all three.
- Reviewed by Codex Luna (twice, "no defects", the last on the final code) and Opus at high effort (its three
  findings are fixed). Claude wrote these two small fixes itself: the outside builders were out of quota.
- All three devices carry `f0750e3`, installed over the old copy.

## What was tried
| Where | What | Result |
|---|---|---|
| Rules | 54,000 random cases plus 420,000 line cases, Swift against Kotlin against a Python reference | agree |
| Mac, real app on a trial folder | takeover up when due, absent when all done or closed | right |
| Android emulator | 12 lists, tick, Back, "Not now", relock, clock, day start, time zone, reboot, unreadable files, 4 languages | right |
| iPhone simulator | 8 lists, edit with 0 to 48 lines, largest text, Lock Screen list | right after fix 1 |

## Left, in order
1. Paste the habits and allow the permissions on each device (owner).
   To update: `./force mac`, `./force android`, and `./force iphone` with a turn on `queues.py` `iphone:sam` first.
2. Try for real: Mac reminders, menu bar number and sleep/wake; the iPhone Screen Time cover. Android pictures were
   not taken in this round (the full emulator was in use).
3. Owner decides:
   - the phone permission for silent calls on Android, and a nudge after a missed day or none;
   - whether `Gym @ 7 pm`, `tues`, `thurs`, `noon` and non-Latin digits should be read as a schedule (a spec change;
     today they stay part of the name);
   - whether to say on the Android list screen that Accessibility is off (today only Settings says so);
   - Android in Arabic, Persian or Nepali mixes local and Latin digits in the header (looks only).
4. Not fixed, hand-edited files only: Swift and Kotlin differ on CRLF in `settings.tsv`, non-ASCII digits, a
   repeated settings key, a tab in a name and composed against decomposed accents; a duplicate id in `habits.tsv`
   makes one tick count for both; a habit with days `0000000` reads back as daily.
5. Merge to `main` and push, when the owner says so.

## Known limits
- iPhone: iOS holds 64 reminders at most. With 5 timed habits a day that is about 12 days, refilled whenever
  Force is opened or a habit is ticked from outside it.
- Google Play allows `USE_EXACT_ALARM` only for alarm and calendar apps. Change it before a Play release.
- The rest is under "Open" in `CLAUDE.md`.

## Careful
- Never uninstall Force from a phone: it wipes the list. Same for a different Android signing key (`~/.config/force`).
- Take turns on the simulator (`queues.py` `sim:ios`, `stacks.py up ios`).
- Test on made-up lists only: `-folder PATH` on the Mac, the emulator and the simulator. Never the real folders.
