# Handoff: Force 2, after D31 to D34 (25 Dec 2026)

Branch `mc/force-habit-tracker-core`, last code commit `317fe7a`. Committed, not pushed, not merged. The repo is public.

## Done
- Mac, iPhone and Android apps: list, takeover, set times, last 7 days, reminders, list kept in sight.
- Four owner decisions, built in `317fe7a` (record: `FORCE-V2.md` D31 to D34):

| | What | Where |
|---|---|---|
| D31 | `Gym @ 7 pm`, `7:30 PM`, `noon`, `midnight`, `tues`, `weds`, `thur`, `thurs` read as a schedule. Only digits `0` to `9` count | both cores |
| D32 | One line after a missed day: `Gym was left open last time.` It holds still at a tick and catches up when the list next comes up, so no row moves | list and takeover, all three |
| D33 | The list says when Force can't cover the screen, with `Turn it on` | Android and iPhone app |
| D34 | Android: `Step aside for calls on silent` in Settings asks for the Phone permission after an explanation | Android |

- `./force check` passes (29 Swift tests, Android tests, lint; 170 shared cases). Release builds pass on all three.
- Random rounds, Swift against Kotlin against a Python reference: 0 differences.
- Reviewed by Codex Luna (twice, the last on the final code: one point, not applicable) and Opus at high effort
  (six findings: five fixed, one under "Open" in `CLAUDE.md`). `reviews.py status` says reviewed.
- Who built it: Codex Luna the core rules, a Sonnet subagent the Android permission part, Claude the small Apple
  screens, the Android line and the review fixes. Sol, Astra, Gemini and the main Codex login were out of quota.
- The Mac and the iPhone carry `317fe7a`, installed over the old copy. **The Android phone still has `f0750e3`:** it
  was not connected.

## What was tried
| Where | What | Result |
|---|---|---|
| Android emulator (lite) | the line, tick, minute tick, reopen; D33 row on and off; D34 row, every way of refusing; a ringing call on vibrate with and without the permission; D31 through the edit screen; 2x text | right, 0 crashes after one fix |
| iPhone simulator | the line in app and takeover, tick then reopen, the D33 row, largest text | right, 0 crashes |
| Mac | pictures of the list and takeover | the line shows today only |

One crash found and fixed: a phone with no settings page for Force (`openPage` now catches it).

## Not tried
- A real call on a real phone on silent or vibrate.
- The iPhone Screen Time path (the simulator can't approve it), so the D33 row's `Turn it on` there.
- The takeover's own words on Android (the test tool can't see the overlay), and the settings page opening.
- Still from before: Mac reminders, menu bar number, sleep/wake.

## Left, in order
1. Android phone: connect it, then `./force android`. Before that, message the session working on the full
   Android emulator (it asked) and wait for its OK. Never uninstall.
2. Owner: allow the permissions on each device, turn on the calls row on Android, try one real call.
3. Owner decides:
   - **A habit whose days were edited** is judged on past days by its new days, so the D32 line can name a habit
     that was not missed. Recommended: record the date the days changed and skip earlier days. Needs a file change.
   - A switch to turn the D32 line off (none yet).
   - Android in Arabic, Persian or Nepali mixes local and Latin digits in the header (looks only).
4. Not fixed, hand-edited files only: Swift and Kotlin differ on CRLF in `settings.tsv`, non-ASCII digits in file
   fields, a repeated settings key, a tab in a name and composed against decomposed accents; a duplicate id in
   `habits.tsv` makes one tick count for both; a habit with days `0000000` reads back as daily.
5. Merge to `main` and push, when the owner says so.

## Known limits
- iPhone: iOS holds 64 reminders at most. With 5 timed habits a day that is about 12 days, refilled whenever
  Force is opened or a habit is ticked from outside it.
- Google Play allows `USE_EXACT_ALARM` only for alarm and calendar apps, and will ask why Force wants the Phone
  permission. Sort both before a Play release.
- At the very largest text size the list's scrolling part is small on the phones.
- The rest is under "Open" in `CLAUDE.md`.

## Careful
- Never uninstall Force from a phone: it wipes the list. Same for a different Android signing key (`~/.config/force`).
- Take turns: simulator (`queues.py` `sim:ios`, `stacks.py up ios`), iPhone installs (`iphone:sam`).
- `stacks.py down` powers a device off even when another session is using it without a lease (g126). Look at the
  queue first.
- Emulators: use `android-lite` and address it by serial. `emulator-5554` may be another session's.
- Test on made-up lists only: `-folder PATH` on the Mac, the emulator and the simulator. Never the real folders.
- Permission taps on the real devices are the owner's. Don't grant them through adb.
- Guardrails that apply: g82 (no bare `git stash`), g85 (no kill by name), g67 (`command ls`), g107 (read this file
  before writing it), g146 (simulator flows assert before tapping).
