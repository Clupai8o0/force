# Force: project instructions

Force is a daily checklist that takes over the screen: on first use of the day, at set times, or on every
unlock, for as long as something is still open. Native apps for the Mac, iPhone and Android. It has to stay
**extremely small and fast**, and do only this (D25). What the AI engine says about the days is a second app
on the phones, **Force Engine** (D43), and a command on the Mac. Force itself never calls out.

## What wins

1. [`FORCE-V2.md`](FORCE-V2.md): the decision record. Section 0b (D25 to D53) is what Force is now. New
   decisions go there, numbered, with the reasoning.
2. [`spec/CORE.md`](spec/CORE.md) and [`spec/SCREENS.md`](spec/SCREENS.md): the rules, files, screens and every
   word on them. [`spec/vectors.json`](spec/vectors.json) is the shared test cases.
   [`spec/ENGINE.md`](spec/ENGINE.md) is the engine's rules, with its cases in `engine/cases.json`.
   [`spec/SERVER.md`](spec/SERVER.md) is the rules of Force Engine's server.
3. The code.

Not decided? Ask, or write it under "Open" below. Don't build it quietly.

## Layout

| Path | What |
|---|---|
| `spec/` | the contract both sides follow |
| `apple/Sources/ForceCore` | the rules in Swift |
| `apple/UI` | screens shared by the Mac and iPhone |
| `apple/Mac` | menu bar app and the takeover panel |
| `apple/Phone`, `Shared`, `Monitor`, `Shield`, `ShieldAction` | iPhone app and its three Screen Time extensions |
| `apple/Live`, `LiveScreen` | the list on the iPhone's Lock Screen, and the extension that draws it |
| `apple/Shots` | draws the Mac screens to PNG. Never shipped |
| `apple/project.yml` | makes `Force.xcodeproj`, which is not in git |
| `android/app` | the Android app: plain Views, no libraries |
| `android/shared` | the colours, the theme and the plain views, built into both Android apps |
| `engine/` | the AI engine (D37): plain JavaScript on Node, no packages. Never part of Force |
| `server/` | Force Engine's server (D49): plain JavaScript for Cloudflare Workers, no packages. Not deployed |
| `apple/Sources/force-record` | prints the record the engine reads. Never shipped |
| `apple/Sources/ForceEngine` | the engine again in Swift (D43), with what Force Engine asks and when |
| `apple/Engine` | Force Engine for the iPhone |
| `android/engine` | Force Engine for Android. The engine again in Kotlin is under `core/` |
| `docs/`, `design/`, `plans/`, `spikes/` | the parked design. `docs/PARKED-RULES.md` says what it was |
| `force-old/` | v1. Reference only |

## Commands

```sh
./force check      # every test, and Android lint
./force mac        # build and install on this Mac
./force iphone     # build and install on the connected iPhone
./force android    # build and install on the connected Android phone
./force iphone engine    # the same for Force Engine (also: android engine). Force goes on first
./force shots DIR  # Mac screens as pictures, without touching the display
./force engine line   # what the engine would say (also: review 7, talk "…", facts line, record)
./force server        # Force Engine's server on this Mac, with made-up models. It costs nothing
```

- Needs Xcode 27, `xcodegen`, Java 21, the Android SDK and Node 22. Warnings are errors on both sides.
- Try the Mac app on another list with `-folder PATH`. The real list is in
  `~/Library/Application Support/com.clupai.force`. `~/Library/Application Support/Force` is v1's: leave it.
- The Android signing key is in `~/.config/force`. Another key means reinstalling, which wipes the list.
- Never uninstall Force from a phone to "fix" an install. That wipes the list too.

## Rules that fail review

- **One rule, two places.** Change a rule in `spec/` first, add a case to `vectors.json`, then both sides.
  The engine's rules are in three: `engine/` and its two copies for the phones. Change `spec/ENGINE.md`
  first, add a case to `engine/cases.json`, then all three. Each runs every case.
- **D8, the law that killed v1:** whether the takeover is due comes only from the files and the clock. No
  "already shown" flag, ever. One function decides, and running it a hundred times equals once.
- **D7:** "Not now", Esc and Back always close it: one tap, no question, no comment. If the close can't be
  saved it closes anyway and comes back at the next look. Never lock the device.
- **D12:** a missed day is an empty ring. No red, no streak lost, no words, but for the one line of D32 the
  day after, which names what was left open and goes when it is ticked.
- **D17:** text people read is 15 px or more, 4.5:1 contrast, and follows the system text size.
- **D19:** Ash colours only (`Ash.swift`, `Ash.kt`). `accent` is unused for now.
- **No libraries, no network, no analytics.** Android says "it has no internet access". Keep that true.
  The engine is the one part that calls out, and it is never built into Force (D37): on the phones it is
  its own app (D43). Force's manifest never gains `INTERNET`, and Force Engine never writes to Force's files.
- **The engine shows nothing it can't check.** Every number and day in a model's words has to be in the
  record, or the record's own sentence is used. It keeps no memory of what it said (D8). Its keys stay in
  `~/.config/force/engine.env`, never in the repo and never printed; on a phone the person types their own,
  kept in the Keychain or locked by the Android Keystore, and never shown again. A model is sent habit
  names, their days and what was said in a talk, and nothing else (D38).
- **The server keeps nothing that was asked** (D49, `spec/SERVER.md`): no message, answer, habit name, address,
  code, token or key in its tables or its log. It asks one model once, counts before it asks, and is shut when a
  setting is wrong. Everything else is decided on the phone.
- **Only the server says who has paid, and only by asking Apple** (D53). A phone sends the number of a purchase,
  never a claim about it. The iPhone ends a purchase with Apple only once the server has counted it, so money is
  never taken for asks that did not arrive. Android sells nothing and has no link to where it is sold. `SECRET`
  never changes once anyone has paid: what they bought is filed under it.
- **Force Engine asks a model only when the rules say so** (`spec/ENGINE.md`, On the phones): never without
  a key, never when nothing is earned, never twice for the same message while its answer is in hand. Each
  ask spends the person's money. `Desk` decides, and it is tested on both phones. The Android service that
  holds an ask once the app has left (D44) starts none.
- Words on screen: short and plain. No dividers where space does the job.
- A failed read is never shown as an empty list, and never written over.

## Traps already paid for

- **iPhone:** no app can open itself. The cover is iOS's own screen (Screen Time), which allows one title, one
  line and two buttons. iOS never says when the phone is unlocked, so there is no "every unlock" there.
- **Android 13+:** Back only reaches the overlay with `enableOnBackInvokedCallback="true"` in the manifest.
- **Android:** force-stopping Force turns its Accessibility permission off. Updating it doesn't.
- **Android:** `fitInsetsTypes` doesn't keep an overlay off the Back, Home and Recents buttons. Size the window from
  `currentWindowMetrics`, with `FLAG_NOT_TOUCH_MODAL`, or the buttons show but do nothing.
- **Android 11** can't say that a call has started, so the minimum is 12.
- **iPhone:** a tick from a reminder or the Lock Screen can wake Force with files it read hours ago. Read them again
  first, or an old "Not now" is missed and the cover goes back up.
- **iPhone tests:** Maestro finds a Lock Screen row by name but taps the wrong place. Tap by position.
- **Mac:** `NSHostingView` makes the window as tall as its text box unless `sizingOptions = []`.
- **Mac:** the takeover must be an `NSPanel` with `.nonactivatingPanel` at `.screenSaver` level. An ordinary
  window can't cover another app's full-screen space.
- **Android:** Force hands its list only to an app signed with the same key, and both apps name one
  permission, so a Force Engine signed with another key does not even install. Build both the same way.
- **Android builds:** a folder of Kotlin outside the module goes in `kotlin.srcDir`. `java.srcDir` is not compiled.
- **iPhone:** Force keeps its list in the folder `Force` inside the app group, not at the group's top. Whatever
  reads it goes through `Store.shared()`. Tests with a made-up folder pass either way; only a phone shows it.
- **iPhone simulator:** a build made with `CODE_SIGNING_ALLOWED=NO` has no app group, so Force Engine says
  `Couldn't read your list.` Use that only to check it compiles. Build with signing left on before installing.
- **Force Engine on Android, the hold:** a service started with `startForegroundService` must show its notice
  before it stops, or Android ends the app. So `Hold` shows it first, then looks whether it is still wanted,
  and nothing stops it from outside. Asking for it again while it stands opens the same trap: one at a time.
- **Android:** a screen that is closing can get its `onStop` after the next one has started. That is not the
  app leaving. `MainActivity` tells by whether it is still the one listening to `Desk`.
- **iPhone:** `.scrollBounceBehavior(.basedOnSize)` stops a page scrolling when it only runs over because the
  keyboard is up, so what is under the keyboard can't be reached. Force Engine's pages leave it out.
- **Force Engine:** a review's screen never asks by being shown. Only the tap does, and `Desk` keeps the list
  that tap read. A screen that asks on appear pays again each time the phone brings it back.
- **iPhone, buying in tests:** the made-up shop (`EngineTests/Force.storekit`) has to be on the scheme in `project.yml`.
  Without it a test's purchase goes to Apple and waits for ever on a box to sign in.
- **iPhone, buying:** `Transaction.unfinished` can be empty for some time after a purchase. So `Till` keeps what the server
  has not counted in hand as well. Tests with a made-up store never show this; only the simulator or a phone does.

## Open

- **Sync.** Each device keeps its own list and ticks. Section 1b of the record says state lives on a server.
- **App stores.** Apple has to approve Screen Time for a release build; Google reviews Accessibility use, and
  allows `USE_EXACT_ALARM` only for alarm and calendar apps. The other way asks the person for exact alarms.
  Force Engine would be a second listing. People can only pay once both are listed (D52). Not written yet: a
  privacy page, terms of use, and how Apple's reviewer signs in without the code in the email (D53).
- **Android, a call on silent or vibrate:** only noticed with the Phone permission (D34), which is asked for in
  Settings. Try it once on a real phone with a real call.
- **Android, installed from a browser:** Android 13+ blocks Accessibility for such an app until "Allow restricted
  settings" is chosen in App info. Force doesn't say so yet. Installing with `./force android` should avoid it.
- **Android, calls inside other apps** (WhatsApp and the like): Force steps aside once the phone says it is
  ringing or in a call. Whether those apps always say so needs a try on a real phone.
- **The engine's words in Force itself.** On the Mac it stays a command until the owner has read real
  answers (D39). On the phones it has its own app (D43), built before that reading. Whether Force's own
  screens ever show the line is not decided.
- **Force Engine, taken as the plain choice and not asked (D43):** its name, and that opening it asks for the
  line.
- **Force Engine's server (D49 to D53) is built and not deployed.** It is for the owner alone until people can
  pay. No build has its address, so no phone shows Sign in. What it needs first is in `plans/engine-server.md`.
  Taken as the plain choice and not asked: a code by email, Cloudflare, a list of who can sign in, the size of the
  two limits, and the words of the first screen.
- **Paying (D53) is built and has never met Apple.** Tried with a made-up Apple only. Not decided: the price,
  and how many asks a month and a pack bring. Both are `0` until then, so nothing is sold. A pack that Apple
  gives the money back for keeps its asks. What selling needs first is in `plans/engine-paying.md`.
- **The engine for anyone but the owner, on their own key.** The server asks for a yes first (D49). A saved key
  is taken as one, and a store may not agree.
- **The engine with a real model.** Tested with made-up answers only, on the Mac and on the phones. The
  first run on real keys should be read by a person: `./force engine line --json`, and the first line on
  each phone.
- Which parked parts come back, if any.
