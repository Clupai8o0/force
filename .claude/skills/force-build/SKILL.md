---
name: force-build
description: Build, run, test, screenshot or measure the Force app on the Mac, iPhone or Android. Use whenever a task touches `./force`, `swift test`, Xcode, xcodegen, Gradle, the Android emulator, the iOS simulator, installing on a phone, capturing a screenshot of the app, or measuring cold start or memory.
---

# Building and running Force

Native apps: Swift for the Mac and iPhone, Kotlin for Android (`FORCE-V2.md` D26).

```sh
./force check      # Swift tests, Android tests, Android lint
./force mac        # build, put in /Applications, open
./force iphone     # build, install on the connected iPhone
./force android    # build, install on the connected Android phone
./force shots DIR  # Mac screens as PNG, drawn without touching the display
```

Needs Xcode 27, `xcodegen`, Java 21 and the Android SDK. The script sets `JAVA_HOME` and `ANDROID_HOME`.

## One part at a time

```sh
(cd apple && swift test)
(cd android && ./gradlew testDebugUnitTest)        # needs JAVA_HOME, see ./force
xcodegen generate --spec apple/project.yml          # Force.xcodeproj is not in git
xcodebuild -project apple/Force.xcodeproj -scheme ForcePhone -destination 'generic/platform=iOS Simulator' build
```

## Trying it without harming the real list

- **Mac:** `Force.app/Contents/MacOS/Force -folder /tmp/some-folder`. The real list is in
  `~/Library/Application Support/com.clupai.force`. The takeover covers every display, so don't start it while
  someone is using the Mac. `./force shots` is enough for layout.
- **Android:** use the emulator. `adb install -r`, never `adb uninstall` on a phone: it wipes the list.
- **iPhone:** the simulator shows the screens. Screen Time covers only work on a real phone.

## Android emulator

- Turn the takeover on without tapping through Settings:
  `adb shell settings put secure enabled_accessibility_services com.clupai.force/.TakeoverService`
- `uiautomator dump` can't see the takeover. Tap it by position: `adb shell input tap X Y`.
- `adb shell am force-stop` turns the Accessibility permission off. `install -r` doesn't.
- Pictures: `adb exec-out screencap -p > shot.png`.
- Put the clock, font size, density and navigation mode back after changing them.
- Lease it first (`stacks.py up android-lite "why"`). Unleased, it is switched off in the middle of a try.
- **Force Engine, an ask that hangs** (to try the hold, D44): on the test image `adb shell` is root, so cut only
  the app's network: `iptables -I OUTPUT -m owner --uid-owner UID -j DROP`, the same with `ip6tables`
  (`pm list packages -U com.clupai.force.engine` gives the UID). With a made-up key the line then says
  `Asking…` for 60 seconds. Press Home and look in `dumpsys activity services com.clupai.force.engine`. A
  restart of the emulator clears the rule. Remove the made-up key after.

## Measuring

- **Cold start, Android:** `adb shell am force-stop com.clupai.force`, then
  `adb shell am start -W com.clupai.force/.MainActivity`. Use the release build. Read `TotalTime`.
- **Memory:** `adb shell dumpsys meminfo com.clupai.force` (total PSS), or `footprint PID` on the Mac.
- **Mac screenshots:** with several displays, `screencapture out.png` often gets the wrong one. Use `-D 1`, `-D 2`,
  or `-l WINDOW_ID`.
