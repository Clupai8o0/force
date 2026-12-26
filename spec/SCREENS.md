# Force screens: the contract

One screen does the work. The same list is the app and the takeover. System fonts, no image files,
no libraries.

| Colour (D19) | Hex | Used for |
|---|---|---|
| `bg` | `#101112` | ground |
| `bg2` | `#191B1D` | buttons, the text box |
| `ink` | `#EDEAE4` | text, a ticked mark |
| `ink2` | `#A8AEB3` | times, quiet buttons |
| `ink3` | `#7E858B` | a ticked habit's name, an open mark's ring |

`accent` is not used. Nothing turns red. A missed day looks like an empty ring and nothing else (D12),
but for one line the day after (D32).
No dividers: space separates things. Text is 17 or larger, times and counts 15 or larger, and all of
it follows the system text size (D17). Every target is at least 44 (iPhone), 48 (Android) or 36 (Mac)
high, and the whole row is the target.

## The list

- **Heading:** the weekday, large and semibold: `Friday`. Under it the date in `ink2`: `25 December`.
  At the right edge, level with the weekday: `3 of 16`, in `ink2` with fixed-width digits.
- **Other days:** `‹` and `›` at the right end of the date line, so a long weekday and `16 of 16`
  still fit on a small phone. `›` is hidden on today. Past days can be ticked.
  They go back no further than the first habit's first day. A day from before a habit's days were
  changed lists that habit only if it was ticked then (D35). Once it is listed it stays while that day is
  on screen, so a tick taken off by mistake can be put back.
- **The day after a miss (D32):** today only, one line under the date, 17 in `ink2`, in the app and the
  takeover. It names the habits `leftOpen` gives: `Gym was left open last time.`, `Gym and Floss were left
  open last time.`, `Gym, Floss and Read were left open last time.` With four or more, the first two and a
  count: `Gym, Floss and 2 more were left open last time.` It wraps, never cut. No line when there are none.
  It sits at the top of what scrolls. A tick does not change it there and then, so no row moves under a
  finger: a ticked habit is gone from it the next time the list comes up.
- **When Force can't cover the screen (D33):** phones, app only, under that line and scrolling with it. While a takeover switch is on
  (`first`, `every` or a set time) and the permission is off, one row, the whole of it the target: `Force can't
  cover the screen yet.` in `ink`, then `Turn it on` in `ink2`. It opens what the permission row in Settings
  opens. On the iPhone the words are `Force can't cover other apps yet.`
- **Row:** mark, name, time. The mark is a 22 circle: a 1.5 ring in `ink3` when open, filled `ink`
  with a `bg` tick when done. The name wraps, never cut. A done name goes `ink3`. Rows do not move
  when ticked. Time at the right edge, `ink2`, fixed-width digits, `07:00`.
  On the iPhone's largest text sizes the time goes under the name.
- **Gap:** 20 of space between habits with a time and habits without.
- **Ticking** shows at once, before the file is written. Phones give a light tap of haptics. The mark
  fades in over 120 ms or less. No other motion. If the write fails, the mark goes back and one line
  says `Couldn't save that tick.`
- **Last 7 days:** a button under the list. It swaps the time column for seven 8-wide marks, oldest
  first, ending on the day shown: filled `ink` = done, `ink3` ring = not done, blank = not on the list
  that day. If the ticks can't be read, all seven stay blank. Press again (`Show times`) to go back.
- Under the list, quiet text buttons: `Last 7 days`, `Edit list`, `Settings`. App only.
- No habits apply that day: `Nothing on the list for Friday.`
- The files can't be read: `Couldn't read your list. Nothing has been changed.` Never an empty list.

## The takeover

- Covers everything, `bg` edge to edge. The list sits in a column at most 560 wide.
- No `Last 7 days`, `Edit list`, `Settings`, `‹` or `›`. Today only.
- One button under the list, always visible, the full width of the column: `Not now`. One tap closes
  it. No question, no second tap (D7). Esc on the Mac and Back on Android do the same.
- Ticking the last habit closes it after half a second, so the last mark is seen.
- It never blocks a phone call, and it never stops you quitting Force. On Android a call on silent or
  vibrate is only noticed with the Phone permission (D34).
- It can come up right after the first list is saved, if something is due by then.
- Android: the phone's own Back, Home and Recents buttons stay uncovered and work.
- Mac: it covers every display. The list is on one, and keys go there wherever you click. Keys and
  clicks are dropped for the first 0.8 s, so typing meant for another app ticks nothing.
- VoiceOver says `Force, 3 left today` when it appears on the Mac.

### On the iPhone

No app can open itself there, so the cover is iOS's own screen over other apps. It allows one title,
one line and two buttons.

- Title `3 left today`, or `Your list is open` when the files can't be read. Line `Tick them off, or
  carry on.` Buttons `Open the list` and `Not now`.
- `Open the list` goes to Force, which shows the takeover above. Closing that lifts the cover.

## Notifications

Two switches, both on at first (D30). Phones ask for permission right after the first list is saved.

- **Reminder**, at a habit's own time while it is still open. The habit's name and nothing else, with one
  button, `Done`, which ticks it for that day. Tapping the rest opens Force. It goes once the habit is ticked.
- **The list, kept in sight.** Silent. Gone when nothing is left, back the next day.
  - Android: a lasting notification, `3 left today`. Opened out, it shows the first 4 open habits, and one tap
    ticks one. Under them `and 2 more` when there are more. Android 14 lets people swipe it away; it comes
    back at the next tick or unlock.
  - iPhone: a Live Activity on the Lock Screen with the first 3 open habits, one tap each. iOS takes it down
    after about 8 hours, and it starts again whenever Force is opened.
  - Mac: the number left, beside the mark in the menu bar.

## Edit list

- Title `Your list`. Under it: `One habit a line. Add a time or days after @.` The first
  time, it goes on: `Start with a few, each tied to something you already do.` (D29)
- One plain text box, 17, `bg2`. Empty, it shows an example in `ink3`:

  ```
  Vitamins after breakfast
  Gym @ mon-fri 18:00
  Floss after brushing @ 21:45
  ```
- `Save` and `Cancel`. With no habits yet, this is the first screen and there is no `Cancel`.
- If the file can't be written: `Couldn't save. Your list is unchanged.` and the text stays.
- After the first list is saved, the phones ask for their permission straight away.

## Settings

- Title `When it takes over`. Under it: `Only while something on today's list is still open.`
- Switch: `First time I use it each day`
- Switch: `Every time I start or unlock it` (not on iPhone, which can't tell apps when it is unlocked)
- `Set times`: a row per time (`21:00`), tap to change, with `Remove`. Then `Add a time`. At most 19
  on the iPhone, where iOS allows 20 schedules and the new day takes one. On the Mac and iPhone a
  change is saved after 2 seconds without another, or on `Done`.
- `Notifications`: switch `Remind me at each habit's time`, and switch `Keep the list in my notifications`
  (iPhone: `Keep the list on my Lock Screen`, Mac: `Show how many are left in the menu bar`). When they are
  blocked for Force, a row `Allow notifications` opens the system's page.
- Switch: `Say what I left open last time`, on at first (D36). Off, the line of D32 is not shown.
- `New day starts at`: `04:00`, tap to change. Whole hours, 00:00 to 11:00.
- Mac only (D42): `AI models`, and under it `For ./force engine. A name here wins over engine.env.`
  Then two boxes to type in: `Claude`, showing `claude-opus-5-6` while empty, and `GPT`, showing
  `gpt-6.3-astra`: the engine's own models, asked when neither the box nor `engine.env` names one. Saved
  like the times: after 2 seconds without a change, on `Done`, and when the window closes or Force
  quits. The box then shows what was saved, which is what was typed without spaces and other characters
  a name can't have.
- Permission row, by device:
  - Mac: switch `Open when I log in`
  - Android: `Let Force cover the screen`, `On` or `Off`, opens the phone's Accessibility settings.
    Before it opens, one screen, `Let Force cover the screen`, says what it is for: `Force uses
    Accessibility to open over other apps when you start your phone or at your set times. It can't read
    your screen, and it has no internet access.` Buttons `Continue`, `Not now`.
  - Android, under it (D34): `Step aside for calls on silent`, `On` or `Off`. Off, it opens one screen with
    that title: `On silent or vibrate, Android only tells Force that the phone is ringing if Force has the
    Phone permission. Force uses it to get out of the way of the call. It can't make calls or see who is
    calling.` Buttons `Continue`, which brings Android's own question, and `Not now`. When Android
    will not ask again, `Continue` opens Force's page in the phone's settings instead. On, the row opens that
    page.
  - iPhone: `Let Force cover other apps`, asks for Screen Time access.
- If a change can't be written: `Couldn't save that setting.` and the old value shows again.
