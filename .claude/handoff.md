# Handoff, 27 Dec 2026, evening: paying is built (D53)

Branch `mc/continue-app-testing-phones-server`, merged into `main` and pushed on 27 Dec 2026, the owner's word. That word covered
this push only: the repo is public, so ask again before the next. Nothing is deployed, no build has a server's address, and both numbers of asks are `0`, so
nothing is sold.

**Done**
- A month and packs, sold on the iPhone, used on both phones (`spec/SERVER.md`, `ENGINE.md` Buying asks, `SCREENS.md`). The server
  asks Apple about each purchase. `./force server --pay` plays it here with a made-up Apple.
- **iPhone simulator, by hand, with Xcode's made-up shop:** a pack, a month, a renewal, closing Apple's sheet, a parent's yes later, the
  server silent as it was bought and then `Try again`, Restore with nothing and closed, Manage subscription, Settings, delete and
  sign in again, the largest text.
- **Android emulator:** signing in with no asks, a pack and a month bought elsewhere, the delete words. The server silent was not waited
  out on screen there (60 seconds); a test covers it.
- Found by that and fixed: a purchase the server missed was not told again for a while, as the App Store's own list left it out.
- Checks: `./force check`, Android 655 tests with and without an address, the server broken on purpose in 30 ways and each noticed,
  6,000 random histories with no mismatch.
- Reviews: GPT-6.3 Astra at high effort, on every round, and an Opus agent on the server. Built by GPT-6.1 Sol; Claude the
  rules, the joining, the screens and the fixes.

**Looked at and left as it is**
- With two subscriptions on one account only the last one told is asked about at its end (in `SERVER.md`).
- One ask can go from a pack and not the month, or not come back, when a month ends or a second one lands in that very moment.
- Delete words on one phone can be older than a pack bought on another in the same minute.
- **Once anyone has paid, never lower `MONTH_ASKS` or `PACK_ASKS` without thinking:** a purchase made before and counted after brings
  the new number, not the one the person saw.
- A phone that goes away in the middle of an ask can lose that one ask, if the model then fails after more than 30 seconds:
  Cloudflare stops the work by then.
- In `./force server --pay` a renewal looks like a second subscription, so its asks add up. With the real Apple it is one.

**Never tried:** a real server, a real email, a real model's answer, a real phone signed in, the real App Store.

**Left, in order**
1. Owner: the steps on the checklist, the same as in `plans/engine-server.md` and `plans/engine-paying.md`. First Apple's yes to Screen Time and
   a server with the owner's address alone, to read real answers and see what one costs. Then the price and the numbers.
2. A privacy page, terms of use, and how Apple's reviewer gets in. Not written.

Traps for whoever goes on: the two about buying in `CLAUDE.md`. Guardrails: g127 (whose process is it), g146 (shared simulator).

---

# Earlier handoff, 27 Dec 2026, afternoon: each person pays (D52)

Branch `mc/continue-app-testing-phones-server`. Everything up to `571e026` is on `main`, pushed (27 Dec 2026, the owner's
word). The commit with this handoff is not: it is the decision and a plan, no code. The repo is public, so ask first.

**Done**
- The server and signing in (D49 to D51) merged into `main` and pushed.
- Force Engine from `571e026` installed over the old copy on the owner's iPhone: the keyboard fix is on it, and no server's
  address. Installed, not opened. The Android phone was left alone: the bug was the iPhone's.
- D52 written down: each person pays from the start, so the server is the owner's alone until then. The pick and what the
  stores allow are in `plans/engine-paying.md`. **No billing is built.**

**Left, in order**
1. Owner: how people pay. It decides what is built.
2. Then the rules, the cases, the server and both phones, as `plans/engine-paying.md` says under In order.
3. Owner: the steps on the checklist, the same as in the two plans. There is no key on this Mac (`engine.env` is not
   there), so no real answer has been read yet, and what an ask costs is a guess.

---

# Earlier handoff, 27 Dec 2026: Force Engine's server and signing in to it (D49 to D51)

Branch `mc/continue-app-testing-phones-server`, on `main` since 27 Dec 2026 (`571e026`). Nothing is deployed, no
account was made, and no real build has a server's address.

**Done**
- The server (`server/`, rules in `spec/SERVER.md`): a code by email, sessions, one ask of one model at a time, 15 asks a
  person and 50 in all a day. `./force server` runs it here with made-up models. It costs nothing.
- Sign-in on both phones: the words to agree to, the address, the code, `Signed in`, `Sign out`, `Delete account`. A build
  with no address shows none of it.
- A real iPhone bug that is on `main` now: Today was stuck under the keyboard. Fixed in `83a2940`.
- A long talk leaves out its oldest words past 16,000 characters, in all three engines (cases: the group `long`).

**Checks on `b06e045`:** `./force check` exit 0. Server and engine 521, Swift 110 + 53, Android engine 626 with and without an
address, 0 failed. About 20 rules were broken on purpose in a copy and a test caught each.

**Seen working, against `./force server`:** Android emulator (sign in, line, talks up to the limit, sign out) on `82d6a99`; iPhone
simulator (sign in, line, talk, sign out) on `e5cc8ce`, and before that delete, no server, and very large text. Both were put
back as they were. **Not tried:** a real server, a real email, a real model, a real phone signed in.

**Reviews:** Astra at high effort on every round, an Opus agent at high effort on the server, and the leading session.
The last two rounds were folded in: `e5cc8ce`, `b06e045`, and two lines of the spec after it.
Looked at and left as it is: someone who knows a listed address can use up its five codes a day; a review tapped while its
list is being read goes by the settings it finds; a second try over 20,000 characters after a very long first reply; midnight
inside the counting statement; `What is sent` showing old words of a very long talk that may not be sent.

**Who built it:** GPT-6.1 Sol the server and both phones, from the spec. Claude the spec, the words, the joining and the
review fixes. Cursor and Grok were paused, Antigravity had nothing left.

**Left:** see the handoff above.

---

# Earlier handoff, 27 Dec 2026: both phones looked at, the 04:00 fix, a plan for the key server

Branch `mc/ec1cd744`, on `main` since 27 Dec 2026 (`bca7e6c`).

**Done**
- Real phones, opened and looked at: Force and Force Engine on both. Both lists are empty, so neither app has more
  than its first screen to show. Android: no crash, no key saved. iPhone Settings was not opened.
- Fixed: with no record in hand Force Engine's Today used the calendar date, so from midnight to 04:00 it was a day
  ahead of Force. Spec (`spec/SCREENS.md`, Today), both phones, one Android test. The iPhone has no test for it; it was
  installed on the owner's iPhone and read `Saturday 26 December` at 01:13 on the 27th.
- D48 on Android seen in pictures for the first time (the full Android 15 emulator): edit, list, takeover at normal and
  1.8 text size, a tick on the why, Back. All as the spec. The emulator's own list and settings were put back.
- `plans/engine-server.md`: what D47 leaves to decide, with a pick for each. **Nothing of a server is built.**
- `./force check` exit 0, both engine builds. Codex at high effort: "No defects found." Astra: five points on the plan,
  four taken, one turned down (that "no account, a code per phone" leaves the account undefined: it is the pick to decide).

**Left, in order**
1. ~~Android phone: install Force Engine with the fix.~~ Done 27 Dec, 01:25 (`install -r`): `Saturday 26 December`, no crash.
2. ~~iPhone simulator.~~ Done 27 Dec, 02:00: the goal and why on Force's list; in Force Engine a talk with no key, and a
   made-up key saved, refused (`Claude: the key was refused.`, with `Ask again`, on the line and in a talk) and removed. The
   simulator's own list was put back. For Maestro: wait for the app to settle before tapping `Settings`, and tap the key box by
   place, since its label has the same words. The iPhone's cover with a goal is still unseen: only a real phone shows it.
3. Owner: the four decisions in `plans/engine-server.md`; merge and push; a real list on each phone.

---

# Earlier handoff: Force 2, with goals and whys (D48), and Force Engine on the phones (D43 to D47), 26 Dec 2026

Branch `mc/force-habit-tracker-core`, the same as `main`. **D48 (`ee52de8` the rules, `7500b06` and `adf8399` the code) is on
`main`, pushed, and installed on the owner's Mac, iPhone and Android phone** (26 Dec 2026). The repo is public: see
"Merge and push" below before publishing anything more.

## Done
| | What | Where |
|---|---|---|
| D48 | An optional goal over the list (`# goal`) and an optional why under a habit (`> why`), typed in the list itself, shown in the app and the takeover; the goal is also the iPhone cover's line. With neither, every screen is what it was. The engine gets neither | `ee52de8`, `7500b06`, `spec/CORE.md`, `spec/SCREENS.md`, `vectors.json` groups `wordFiles` and `wordEdits` |
| D48 installed | Mac: `/Applications/Force.app` replaced and reopened behind other windows; no list saved there yet. Android phone: `install -r`, first install date kept, the installed file matches the build, no crash logged; not opened, and Force's Accessibility permission is off. iPhone: installed over the old copy, not opened | 26 Dec 2026, release builds of `026ce7e` |
| D44 | On Android an ask under way is held once the app has left: a short foreground service (`Hold.kt`) from the moment it leaves until the last answer lands, the app is back, or three minutes are up. It asks nobody. `Desk.busy` and `Desk.onRest` say when | `2692a8d`, `3504a24`, `spec/ENGINE.md` (Held on Android), `spec/SCREENS.md` (The notice) |
| D45 | A second try goes on after the app has left. No code change | `03672b9` |
| D46 | On Android 13 and later, opening Force Engine has Android ask to send notifications, unless they are allowed or the person said No before. No flag of ours: Android's memory of a No is read (`asksToNotify` in `Hold.kt`, called from `MainActivity.onStart`) | `62c623c`, `spec/ENGINE.md` (Asking to send notifications) |
| D47 | The person's own key now, a server later. A record only: nothing of a server is built | `62c623c` |
| Android phone | Force Engine 2.0 is installed on the owner's phone (Android 17) with `install -r`, beside Force. It was opened by the install command, so Android's notification question was left on screen for the owner. No key typed | 26 Dec 2026 |
| iPhone | Force Engine 2.0 (1) is installed on the owner's iPhone, beside Force. Not opened, no key typed | 26 Dec 2026 |
| D43 | The engine runs on the phones as its own app, **Force Engine** (`com.clupai.force.engine`): today's line, a review of 7 or 28 days, a talk, on the person's own Claude or GPT key. Force itself still has no network | `FORCE-V2.md`, `spec/ENGINE.md` (On the phones), `spec/SCREENS.md` (Force Engine) |
| iPhone | `apple/Engine` (the app), `apple/Sources/ForceEngine` (the engine in Swift, and `Desk`, which decides when a model is asked). Reads `<app group>/Force` through `Store.shared()` | scheme `ForceEngineApp` |
| Android | `android/engine` (the app, the engine in Kotlin under `core/`, `Desk.kt`). Force hands its record over through `RecordProvider`, guarded by a signature permission | module `:engine` |
| Review fixes | Every tap reads the list first. A review is the one tapped. A model that fails after the app left the front is the last one asked. `Ask again` drops only the answer it stands under. "No key" is never the last word. A saved key is never lost to a fault that may pass | `888c65b`, `59a1732`, `ed1326e`, `c109029`, `192749b`, `ae2b805`, `e4d7edd` |

- **D48, checks on `adf8399`:** `./force check` exit 0 (Swift 80 + 53, Android app 45 and engine 530 tests, lint, Node). The Mac
  and iPhone apps compile, and the Android release build is made. Mac pictures looked at: takeover, small takeover,
  week, edit, first run, and the plain list with neither.
- **D48, reviews:** Astra: seven findings, three fixed (two on odd characters, one on what Android's screen reader reads),
  four turned down (Force alone writes the file, with `\n`; one store a process; matching by Unicode normal form is
  older than this change). Codex at high effort on the fixes: one finding, fixed, then "No defects found."
  The whole change again after the Android fix below: "No defects found." `reviews.py status` exits 0 on `adf8399`.
  The Opus subagent was refused for low memory: the leading Claude session read the diff instead.
- **D48, tried on the Android 14 emulator** on a made-up list, with the release build: a goal and a why typed in Edit list and
  saved, the habit's history kept; the list at normal and double text size; the takeover after an unlock, a tick on the
  name and on the why, Back. Found there and fixed in `adf8399`: the ring and the time sat in the middle of the name and its
  why. The list, permission and text size were put back. That emulator draws no pictures, so positions were read from
  the layout, not seen. **Not tried:** the iPhone app on screen, and its cover, which only a real phone shows.
- **D48, who built it:** GPT-6.1 Sol both sides from the spec and its cases. Claude the decision, the spec, the cases and the fixes.
- **D44, checks on `3504a24`:** `./force check` exit 0 (Swift 80 + 49, Android engine 526 and app 41 tests, lint,
  Node); Gradle `:engine:testDebugUnitTest :engine:lintRelease :engine:assembleRelease :app:testDebugUnitTest
  :app:lintRelease` exit 0. Each of the five new Desk rules was taken out once and a test failed.
- **D44, tried on the Android 14 emulator**, twice (the first build, then the fixed one), with a made-up key and
  the app's network cut so an ask hangs for 60 seconds (how: the `force-build` skill): Home during the ask
  starts the service (`types=00000800`, foreground); it is gone when the answer lands (`Claude: took too long.`)
  and when the app comes back; leaving again starts it again; leaving with nothing under way starts none; with
  notifications turned on the notice `Asking…` shows after about 10 seconds and goes with the answer. No crash
  in the log. The made-up key, the network block and the permission were taken off again.
- **D44, reviews:** the first build by an Opus subagent at high effort (it stands in for Codex, since Codex's
  Sol wrote it) and by Astra. Opus found one thing, fixed in `3504a24`: a screen that is closing can get its
  `onStop` after the next one has started, which counted as the app leaving. Astra: "No defects found". The
  whole change with the fix by Codex at high effort: "No defects found". `reviews.py status` exits 0 on `3504a24`.
- **D44, who built it:** GPT-6.1 Sol from a written contract (`Hold`, `EngineApp`, `Desk.busy`/`onRest`, six
  tests). Claude the decision, the spec, the limit on Android 12 and 13, and the fixes after review.
- Earlier checks, on `e4d7edd`, each with a real exit code: `./force check` exit 0 (Swift 80 + 49 tests, Gradle tests and lint,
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

## Merge and push
The owner's word, 26 Dec 2026: "Merge to main and push." `main` was fast-forwarded from `5bca239` to the tip of
`mc/force-habit-tracker-core` and pushed to `origin` (github.com, public) the same day: 46 commits, no merge
commit. Before it, everything to be published was searched for keys, key files, device ids, home paths and email
addresses: nothing but the Apple team id in `apple/project.yml`, which every signed app carries anyway. That
word covered this one push. Ask again before the next.

`62c623c` (D46, D47) and this handoff came after it. The owner's word for those, 26 Dec 2026: "Merge and push:
two commits go to the public repo". `main` was fast-forwarded again and pushed, after the same search (no
hits). That word covered that push only. Ask again before the next.

D48 and this handoff: the owner's word, 26 Dec 2026, "Merge and push: five commits go to the public repo", with "Install on
all three: Mac, iPhone and Android; your lists stay". Same search first, no hits, and `main` was fast-forwarded. That word
covered that push only. Ask again before the next.

**D46, checks and review:** `./force check` exit 0 (Android engine 530 tests), then the Gradle set again after
the fix, exit 0. Codex at high effort found one thing (asked only when a screen was made, so a question sent
to the back unanswered never came again); fixed by asking in `onStart`. Codex on the fixed tree: "No defects
found." Tried on the Android 14 emulator: asked on opening, asked again after it was closed unanswered, not
asked after a No (also after a fresh start), no service while the question was up, no crash. Opus wrote it:
one function and a ten-line call, too small to hand off.

## Left, in order
0. D48, on the real devices: look at the iPhone's cover with a goal, and at the Android list with a goal and a why. Both need
   the owner's list and permissions first (Accessibility on Android, Screen Time on the iPhone).
1. Owner: on the Android phone, answer Android's notification question for Force Engine (left on screen).
2. Owner: type a key in Force Engine's Settings on each phone and read the first real answers (each ask costs
   money). On Android, press Home during one and look for `Asking…`: the hold has only run on the emulator.
3. Owner decides (also under "Open" in `CLAUDE.md`): for the server of D47, before
   any of it is built: what the account is, where the key is kept, who pays for each ask; the name; whether opening it asks for the line; what anyone but the owner is told.
4. **iPhone simulator, the two things not tried** (queue `sim:ios`): a talk with no key, and a made-up key
   (should say `Claude: the key was refused.`). Build with signing left on, or the app cannot read the list:
   `xcodebuild -scheme ForceEngineApp -destination 'platform=iOS Simulator,id=<UDID>' -derivedDataPath /tmp/force-dd-engine build`.
5. Still from before: paste habits on the Mac, keys in `~/.config/force/engine.env`, permissions on each device,
   one real call on silent.

## Known limits
- The check proves each number, day and time is in the facts, not that the sentence is true.
- Android's hold (`Hold`, `EngineApp.left`/`came`) has no automated test: no library to run Android classes in.
  It was tried by hand on the Android 14 emulator only. The limit kept on Android 12 and 13 was read, not run.
- The hold promises no answer: a phone short of memory can still end the app, and nothing is saved (D8).
- A model whose reply fails the check is asked once more even after the app has left: one more paid call (D45,
  the owner's choice).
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
- Lease the emulator before a try (`stacks.py up android-lite "why"`). Unleased, it was switched off in the
  middle of one, with a made-up key still saved.
- `stacks.py down` powers a device off even when another session is using it (g126). Leave both stacks up.
- Guardrails that apply: g82 (no bare `git stash`), g85 (no kill by name), g67 (`command ls`), g107 (read this file
  before writing it), g146 (simulator flows assert before tapping), g148 (iPhone installs queue).
