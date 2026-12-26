# Handoff: Force 2, after D38 to D42 (26 Dec 2026)

Branch `mc/force-habit-tracker-core`, last code commit `0216628`. Committed, not pushed, not merged. The repo is public.

## Done
| | What | Where |
|---|---|---|
| D38 | Habit names may go to the models. A model is sent names, their days and what was said in a talk | decision only |
| D39 | The engine stays a command on the Mac until the owner has read real answers | decision only |
| D40 | A review counts a habit taken off the list, on the days it was on it. It earns no `line` and is never in a talk's `Today so far`. The model is told not to push for it back. A reply may use only the habit names its facts hold | `spec/ENGINE.md`, `engine/`, `apple/Sources/force-record` |
| D41 | The engine's model is a setting, changed by hand: `FORCE_ENGINE_CLAUDE=…` or `FORCE_ENGINE_GPT=…` in `~/.config/force/engine.env`. Opus 5.6 stays the default (the owner is fine with 30-day retention). No engine code changed: it already read these | decision, `spec/ENGINE.md`, two tests (`e210ba8`) |
| D42 | The Mac's Settings has `AI models`: a box for `Claude` and one for `GPT`. The app saves the names in `settings.tsv` (as unknown keys, so the shared rules and the phones don't change), the record tool passes them on as `models`, and the engine asks them: environment, then Settings, then `engine.env`, then its own. The app asks no model | `spec/`, `apple/UI`, `apple/Mac`, `ForceCore`, `force-record`, `engine/` (`0216628`) |
| D35 to D37 | Days-changed date, the left-open switch, the engine itself (`397918d`) | see `FORCE-V2.md` |

- `./force check` passes: 48 Swift tests, Android tests and lint, 454 engine tests, 244 shared cases.
- Random rounds against the Python reference, with habits taken off the list: 0 differences.
- Reviewed by Codex Luna on the second login (twice, and once more for D41) and Opus at high effort (once).
  Every finding was fixed. The last Codex pass found nothing, on the final code. `reviews.py status` says reviewed.
- Who built it: Codex Luna `engine/record.js`, the first change to `engine/findings.js` and the record tool.
  Claude the spec, the decisions, the reference and cases, the prompt line, the `force` check, the tests and the
  fixes after review. The main Codex login, Sol and Gemini were out; Cursor and Grok are paused.
- D42 was built by GPT-6.1 Sol (core, record tool, engine, their tests) and Claude (spec, decision, the screen,
  the `force` check). Reviewed by Codex Luna twice and Opus at high effort once. Fixed after review: names typed
  just before the window closed or Force quit were lost; the screen said an empty box asks the model shown,
  untrue when `engine.env` names one; the label wrapped in the narrowest window. Left on purpose: a save that
  fails puts the saved name back in the box, as the times do.
- The Mac carries `0216628`. The iPhone and the Android phone still carry `397918d`: nothing changed for them.

## Not tried
- **The engine with a real model.** No key was used. The first real answers need a person to read them.
- Typing in the new boxes in the real app. The saving was tried through the app's own code on a made-up list,
  and the screen was drawn to pictures at the normal and the narrowest width.
- The Settings switch and the edited-days rule on the real devices.
- Still from before: a real call on silent, the iPhone Screen Time path, Mac reminders, menu bar number, sleep/wake.

## Left, in order
1. Owner: paste habits on the Mac (it has no list yet, and the engine reads the Mac's list), then put
   `ANTHROPIC_API_KEY=…` and `OPENAI_API_KEY=…` in `~/.config/force/engine.env`, run `./force engine line --json`
   and `./force engine review 7`, and read the answers.
2. Owner: allow the permissions on each device, turn on the calls row on Android, try one real call.
3. Owner decides:
   - After real answers are read (D39): where the engine's line goes in the apps, and whether the phones get it
     through a server (who pays).
   - What anyone but the owner is told and asked before their habit names go to the models (D38 covers the owner).
   - Theirs to change: the record's own sentences, how strict the check is, `since its days were changed on …`,
     `taken off the list on …`, and the Settings wording.
4. Not fixed, hand-edited files only (from before): CRLF in `settings.tsv`, non-ASCII digits in file fields, a
   repeated settings key, a tab in a name, composed against decomposed accents, a duplicate id, days `0000000`.
5. Merge to `main` and push, when the owner says so.

## Known limits
- The check proves each number, day and time is in the facts, not that the sentence is true. Its word lists are
  never whole (`spec/ENGINE.md` says so).
- A habit taken off the list on the day its days were changed gets no review line (the spec and a case say so).
- The record tool now reads the tick files of habits taken off the list, so one it can't read stops it (status 2).
- The rest is in the earlier limits (64 reminders on iPhone, Play's alarm and Phone rules) and under "Open"
  in `CLAUDE.md`.

## Careful
- Never uninstall Force from a phone: it wipes the list. Same for a different Android signing key (`~/.config/force`).
- Keys stay in `~/.config/force/engine.env`. Never in the repo, never printed. Tests never read that file.
- Every run on a real model costs the owner money: wait for their keys and go-ahead.
- `./force engine` without `-folder` reads the real list (read-only). Use `-folder PATH` for tries.
- Take turns: simulator (`queues.py` `sim:ios`, `stacks.py up ios`), iPhone (`iphone:sam`), Android phone
  (`phone:owner-android`).
- `stacks.py down` powers a device off even when another session is using it without a lease (g126). Look first.
- Emulators: use `android-lite`, by serial. It holds the release-signed build, so install the release APK.
- Guardrails that apply: g82 (no bare `git stash`), g85 (no kill by name), g67 (`command ls`), g107 (read this file
  before writing it), g146 (simulator flows assert before tapping), g148 (iPhone installs queue).
