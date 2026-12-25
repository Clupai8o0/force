# Force

A daily checklist that takes over your screen until you have dealt with it.

- Write your habits as plain text, one a line: `Gym @ mon-fri 18:00`
- Force opens over everything on first use of the day, at the times you set, or on every unlock
- Tick what you did, or press **Not now**. It closes, every time, with no comment
- A reminder at each habit's time, and the list kept on your Lock Screen or in your notifications. Both can be
  switched off
- The day after a miss, one line names what was left open. No red, no streaks
- When everything is ticked, it leaves you alone

Native on the Mac, iPhone and Android. No account, no network, no libraries.

| | Size | How it takes over | It asks for |
|---|---|---|---|
| Mac (15 or later) | 1.2 MB | a panel over every display, full-screen apps included | notifications |
| Android (12 or later) | 0.1 MB | an Accessibility overlay. It can't read your screen | Accessibility, notifications. Phone, if you want it to step aside for calls on silent |
| iPhone (iOS 26.5 or later) | 2.6 MB | iOS puts Force's screen in front of other apps | Screen Time, notifications |

Each device keeps its own list for now.

## Build it

```sh
./force check      # every test
./force mac        # build and install on this Mac
./force iphone     # build and install on the connected iPhone
./force android    # build and install on the connected Android phone
```

Needs Xcode 27, [xcodegen](https://github.com/yonaskolb/XcodeGen), Java 21 and the Android SDK. For your own
iPhone, change the team in `apple/project.yml`.

## How it is made

- [`spec/CORE.md`](spec/CORE.md): the rules, written once and tested on both sides from the same 244 cases
- [`spec/SCREENS.md`](spec/SCREENS.md): every screen and every word
- [`spec/ENGINE.md`](spec/ENGINE.md): the part that may say something about your record, and how its words
  are checked. It runs outside the apps, which have no network
- [`FORCE-V2.md`](FORCE-V2.md): every decision and why, including the ones that were dropped

Version 1 was used 145 times over 38 days and died in week seven, because it asked too often and one stuck
flag stopped it asking at all. So Force 2 asks at most twice a day unless you say otherwise, and whether it
is due is worked out from the clock and what is saved, never from memory.

An earlier, larger design for Force 2 (claims, voice, an AI to talk to) is parked:
[`docs/PARKED-README.md`](docs/PARKED-README.md).
