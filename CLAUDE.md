# Force: project instructions

Force is a daily checklist that takes over the screen: on first use of the day, at set times, or on every
unlock, for as long as something is still open. Native apps for the Mac, iPhone and Android. It has to stay
**extremely small and fast**, and do only this (D25).

## What wins

1. [`FORCE-V2.md`](FORCE-V2.md): the decision record. Section 0b (D25 to D34) is what Force is now. New
   decisions go there, numbered, with the reasoning.
2. [`spec/CORE.md`](spec/CORE.md) and [`spec/SCREENS.md`](spec/SCREENS.md): the rules, files, screens and every
   word on them. [`spec/vectors.json`](spec/vectors.json) is the shared test cases.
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
| `android/` | the Android app: plain Views, no libraries |
| `docs/`, `design/`, `plans/`, `spikes/` | the parked design. `docs/PARKED-RULES.md` says what it was |
| `force-old/` | v1. Reference only |

## Commands

```sh
./force check      # every test, and Android lint
./force mac        # build and install on this Mac
./force iphone     # build and install on the connected iPhone
./force android    # build and install on the connected Android phone
./force shots DIR  # Mac screens as pictures, without touching the display
```

- Needs Xcode 27, `xcodegen`, Java 21 and the Android SDK. Warnings are errors on both sides.
- Try the Mac app on another list with `-folder PATH`. The real list is in
  `~/Library/Application Support/com.clupai.force`. `~/Library/Application Support/Force` is v1's: leave it.
- The Android signing key is in `~/.config/force`. Another key means reinstalling, which wipes the list.
- Never uninstall Force from a phone to "fix" an install. That wipes the list too.

## Rules that fail review

- **One rule, two places.** Change a rule in `spec/` first, add a case to `vectors.json`, then both sides.
- **D8, the law that killed v1:** whether the takeover is due comes only from the files and the clock. No
  "already shown" flag, ever. One function decides, and running it a hundred times equals once.
- **D7:** "Not now", Esc and Back always close it: one tap, no question, no comment. If the close can't be
  saved it closes anyway and comes back at the next look. Never lock the device.
- **D12:** a missed day is an empty ring. No red, no streak lost, no words, but for the one line of D32 the
  day after, which names what was left open and goes when it is ticked.
- **D17:** text people read is 15 px or more, 4.5:1 contrast, and follows the system text size.
- **D19:** Ash colours only (`Ash.swift`, `Ash.kt`). `accent` is unused for now.
- **No libraries, no network, no analytics.** Android says "it has no internet access". Keep that true.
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

## Open

- **Sync.** Each device keeps its own list and ticks. Section 1b of the record says state lives on a server.
- **App stores.** Apple has to approve Screen Time for a release build; Google reviews Accessibility use, and
  allows `USE_EXACT_ALARM` only for alarm and calendar apps. The other way asks the person for exact alarms.
- **Android, a call on silent or vibrate:** only noticed with the Phone permission (D34), which is asked for in
  Settings. Try it once on a real phone with a real call.
- **Android, installed from a browser:** Android 13+ blocks Accessibility for such an app until "Allow restricted
  settings" is chosen in App info. Force doesn't say so yet. Installing with `./force android` should avoid it.
- **Android, calls inside other apps** (WhatsApp and the like): Force steps aside once the phone says it is
  ringing or in a call. Whether those apps always say so needs a try on a real phone.
- **A habit whose days were changed:** past days are judged by the new days. `Gym @ fri` changed to every day
  can read as left open yesterday in the line of D32, and shows as empty rings. Nothing records when the days
  changed.
- Which parked parts come back, if any.
