# Handoff: Force 2, after D35 to D37 (26 Dec 2026)

Branch `mc/force-habit-tracker-core`, last code commit `397918d`. Committed, not pushed, not merged. The repo is public.

## Done
| | What | Where |
|---|---|---|
| D35 | `habits.tsv` has a 7th field: the day a habit's days were last changed. Before it, a habit counts only on days it was ticked, so old days are never judged by new days. A row on an earlier day stays until another day is shown | both cores, list screens |
| D36 | Settings switch `Say what I left open last time` | Mac, iPhone, Android |
| D37 | The AI engine: `./force engine line`, `review 7`, `review 28`, `talk "…"`, `facts line`, `record`. Asks Claude, then GPT. A model's words are shown only if every number, day and time in them is in the facts; if not, the record's own sentence | `engine/` (Node, no packages), `apple/Sources/force-record`, `spec/ENGINE.md` |

- `./force check` passes: 40 Swift tests, Android tests and lint, 414 engine tests, 244 shared cases, 233 check cases.
- Random rounds against a Python reference (core and engine check): 0 differences.
- Reviewed five times by Codex Luna on the second login, with Opus at high effort beside it up to the fourth.
  Every finding was fixed but one, left on purpose (the dropped habit, under "Left"). The last Codex pass found
  nothing, on the final code. `reviews.py status` says reviewed.
- Who built it: Codex Luna the core rules, the engine's rules and its tests. Claude the prompt, the command, the
  record tool and the `force` script (the glue), the specs, and every fix after review, which grew into most of
  `engine/check.js`. Sol, Astra, Gemini and the main Codex login were out of quota; Cursor and Grok are paused.
- The Mac and the iPhone carry `397918d`, installed over the old copy.
- **The Android phone still has `f0750e3`.** See "Left".

## What was tried
| Where | What | Result |
|---|---|---|
| Android emulator (lite) | edited days, earlier day's count, untick on an earlier day (row stays, goes after a day change), the line | right, 0 crashes |
| iPhone simulator | the same flow | right, 0 crashes |
| Engine | made-up lists and made-up model answers only | right |

## Not tried
- **The engine with a real model.** No key was used. The first real answers need a person to read them.
- The Settings switch and the edited-days rule on the real devices.
- Still from before: a real call on silent, the iPhone Screen Time path, Mac reminders, menu bar number, sleep/wake.

## Left, in order
1. Android phone: it is attached. Take the turn on queue `phone:owner-android`, then `./force android`. Never uninstall.
2. Owner: paste habits on the Mac (it has no list yet, and the engine reads the Mac's list), then put
   `ANTHROPIC_API_KEY=…` and `OPENAI_API_KEY=…` in `~/.config/force/engine.env`, run `./force engine line --json`
   and `./force engine review 7`, and read the answers.
3. Owner decides:
   - Where the engine's words show in the apps, and whether the phones get them through a server (who pays).
   - Whether real habit names may go to Anthropic and OpenAI. Nothing else is sent.
   - Claude's default model `claude-opus-5-6` needs 30-day data retention on the account. GPT's is `gpt-6.3-astra`.
   - A review leaves out a habit taken off the list. Recommended: keep that.
   - Theirs to change: the record's own sentences, how strict the check is, `since its days were changed on …`,
     and the Settings wording.
4. Not fixed, hand-edited files only (from before): CRLF in `settings.tsv`, non-ASCII digits in file fields, a
   repeated settings key, a tab in a name, composed against decomposed accents, a duplicate id, days `0000000`.
5. Merge to `main` and push, when the owner says so.

## Known limits
- The check proves each number, day and time is in the facts, not that the sentence is true. Its word lists are
  never whole (`spec/ENGINE.md` says so).
- The engine is a command on the Mac. No app shows its words yet.
- The rest is in the last handoff's limits (64 reminders on iPhone, Play's alarm and Phone rules) and under "Open"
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
