# Handoff: Force 2, Force Engine on the phones (D43), 26 Dec 2026

Branch `mc/force-habit-tracker-core`, last code commit `e4d7edd`. Committed, not pushed, not merged. The repo is public.

## Done
| | What | Where |
|---|---|---|
| D43 | The engine runs on the phones as its own app, **Force Engine** (`com.clupai.force.engine`): today's line, a review of 7 or 28 days, a talk, on the person's own Claude or GPT key. Force itself still has no network | `FORCE-V2.md`, `spec/ENGINE.md` (On the phones), `spec/SCREENS.md` (Force Engine) |
| iPhone | `apple/Engine` (the app), `apple/Sources/ForceEngine` (the engine in Swift, and `Desk`, which decides when a model is asked). Reads `<app group>/Force` through `Store.shared()` | scheme `ForceEngineApp` |
| Android | `android/engine` (the app, the engine in Kotlin under `core/`, `Desk.kt`). Force hands its record over through `RecordProvider`, guarded by a signature permission | module `:engine` |
| Review fixes | Every tap reads the list first. A review is the one tapped. A model that fails after the app left the front is the last one asked. `Ask again` drops only the answer it stands under. "No key" is never the last word. A saved key is never lost to a fault that may pass | `888c65b`, `59a1732`, `ed1326e`, `c109029`, `192749b`, `ae2b805`, `e4d7edd` |

- Checks on `e4d7edd`, each with a real exit code: `./force check` exit 0 (Swift 80 + 49 tests, Gradle tests and lint,
  Node 456); Gradle `:engine:testDebugUnitTest :engine:lintRelease :engine:assembleRelease :app:testDebugUnitTest
  :app:lintRelease` exit 0 (517 engine tests); `ForceEngineApp` builds for the simulator.
- Each new test was run once with its fix taken out, and failed. One is weaker than it looks: see Known limits.
- Tried on the Android emulator with the build of `192749b`, on a made-up list: Today, the 7-day review, What is sent,
  Settings, a talk with no key (`No answer. No key yet. Add one in Settings.`), and a made-up key, which was saved,
  refused (`From your record. Claude: the key was refused.` with `Ask again`) and removed again. The two commits
  after it only narrow when the Keystore lock is made again, which unit tests cover.
- Tried on the iPhone simulator with the final build, on a made-up list: Today, the 7-day review, What is sent and
  Settings, walked with Maestro (`/tmp/force-maestro/engine.yaml`), all steps passed. Not tried there: a talk, and a
  made-up key.
- Reviews, in order: the whole of D43 by Codex and Opus at high effort (`888c65b`, `59a1732` fix what they found). The
  fixes by Codex at high effort: two Android findings (`ed1326e`), then clean. The fixes again by an Opus subagent at
  high effort: four findings (`c109029`). That commit by Codex at high effort: one finding (`192749b`), then
  "No defects found". Astra on the whole round: one finding on replacing a key (`ae2b805`) and one on the rule's
  wording (`e4d7edd`); Codex at high effort clean on both. `reviews.py status` exits 0 on `e4d7edd`.
- Astra sent an empty answer twice before that. It answered once the brief ended with "If you find nothing wrong,
  answer with the one sentence: No defects found." Opus on Antigravity was out of quota. Cursor and Grok are
  paused until 28 Dec.
- Who built it: GPT-6.1 Sol the two engine ports, the first Desk, and the Kotlin key, web and list fixes with their
  tests (`888c65b`). Claude the decision, the spec, the screens, the Desk rewrite on both phones and its tests, and
  the fixes after review (they cross both Desks and the spec, so they were written in one hand).

## Left, in order
1. **iPhone simulator, the two things not tried** (queue `sim:ios`): a talk with no key, and a made-up key
   (should say `Claude: the key was refused.`). Build with signing left on, or the app cannot read the list:
   `xcodebuild -scheme ForceEngineApp -destination 'platform=iOS Simulator,id=<UDID>' -derivedDataPath /tmp/force-dd-engine build`.
2. **Real phones.** Force first, then Force Engine: `./force android engine`, `./force iphone engine`. The Android
   phone was not plugged in. On the iPhone it is a new bundle id: the install guardrail asks the owner first.
3. Owner: type a key in Force Engine's Settings on each phone and read the first real answers (each ask costs money).
4. Owner decides (also under "Open" in `CLAUDE.md`): its own app or inside Force; own key or a server; the name;
   whether opening it asks for the line; what anyone but the owner is told first; whether Android should hold on to
   an ask after the app leaves the front; whether the engine's second try should stop once the app has left.
5. Still from before: paste habits on the Mac, keys in `~/.config/force/engine.env`, permissions on each device,
   one real call on silent, then merge to `main` and push when the owner says so.

## Known limits
- The check proves each number, day and time is in the facts, not that the sentence is true.
- Android gives no time to finish an ask once the app leaves the front. The answer is then the record's own words.
- A model whose reply fails the check is asked once more even after the app has left: one more paid call.
- A saved key the phone cannot open right now reads as `No key yet`. The next ask tries it again.
- Android, a Keystore key that will not lock while a key is saved: a new key cannot be saved until every saved
  key is removed. Settings says `Couldn't save that key.`, and not why.
- `WebTest.anAskThatWasCalledOffSendsNothing` only fails when both guards in `Models.timedRequest` are gone
  (the check at the top and the cancel at the end). Either one alone keeps the request from going out.
- iPhone Settings: leaving with the two-finger scrub while a model name is half typed can pay for one line twice.
- Android: a review tapped with no list to read shows its screen for an instant before going back to Today.
- No real model has answered yet, on the Mac or on a phone.

## Careful
- Never uninstall Force from a phone: it wipes the list. Same for a different Android signing key (`~/.config/force`).
  Force Engine signed with another key does not install at all.
- Keys: never in the repo, never printed. Tests use made-up keys and never read `~/.config/force/engine.env`.
- Every run on a real model costs the owner money: wait for their keys and go-ahead.
- Gradle needs `JAVA_HOME=/opt/homebrew/opt/openjdk@21/libexec/openjdk.jdk/Contents/Home` and
  `ANDROID_HOME=$HOME/Library/Android/sdk`, run from `android/`.
- Take turns: simulator (`queues.py` `sim:ios`), emulator (`sim:android`; other sessions use it too, so act only
  when your own app is in front), iPhone (`iphone:sam`), Android phone (`phone:owner-android`).
- `stacks.py down` powers a device off even when another session is using it (g126). Leave both stacks up.
- Guardrails that apply: g82 (no bare `git stash`), g85 (no kill by name), g67 (`command ls`), g107 (read this file
  before writing it), g146 (simulator flows assert before tapping), g148 (iPhone installs queue).
