# Handoff: Force 2, after D30 (25 Dec 2026)

Branch `mc/force-habit-tracker-core`. Committed, not pushed, not merged. The repo is public.

## Done
- Mac, iPhone and Android apps: list, takeover, set times, last 7 days, reminders, list kept in sight.
- `./force check` passes (28 Swift tests, 26 Android tests, lint). Release builds pass on all three.
- Tried: Android emulator (all of it), iPhone simulator (all but the Screen Time cover).
- Reviewed by Codex Luna and Opus. The last Luna pass was on the committed code.

## Left, in order
1. Paste the habits and allow the permissions on each device (owner). All three have Force since 25 Dec 2026.
   To update: `./force mac`, `./force android`, and `./force iphone` with a turn on `queues.py` `iphone:sam` first.
2. Try for real: the Mac takeover, Mac reminders and menu bar number, the iPhone Screen Time cover.
3. Owner decides: the phone permission for silent calls on Android, and a nudge after a missed day or none.
4. Merge to `main` and push, when the owner says so.

## Known limits
- iPhone: iOS holds 64 reminders at most. With 5 timed habits a day that is about 12 days, refilled whenever
  Force is opened or a habit is ticked from outside it.
- Google Play allows `USE_EXACT_ALARM` only for alarm and calendar apps. Change it before a Play release.
- The rest is under "Open" in `CLAUDE.md`.

## Careful
- Never uninstall Force from a phone: it wipes the list. Same for a different Android signing key (`~/.config/force`).
- Take turns on the simulator (`queues.py` `sim:ios`, `stacks.py up ios`).
