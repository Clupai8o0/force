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

`accent` is not used. Nothing turns red. A missed day looks like an empty ring and nothing else (D12).
No dividers: space separates things. Text is 17 or larger, times and counts 15 or larger, and all of
it follows the system text size (D17). Every target is at least 44 (iPhone), 48 (Android) or 36 (Mac)
high, and the whole row is the target.

## The list

- **Heading:** the weekday, large and semibold: `Friday`. Under it the date in `ink2`: `25 December`.
  At the right edge, level with the weekday: `3 of 16`, in `ink2` with fixed-width digits.
- **Other days:** `‹` and `›` beside the heading. `›` is hidden on today. Past days can be ticked.
  They go back no further than the first habit's first day.
- **Row:** mark, name, time. The mark is a 22 circle: a 1.5 ring in `ink3` when open, filled `ink`
  with a `bg` tick when done. The name wraps, never cut. A done name goes `ink3`. Rows do not move
  when ticked. Time at the right edge, `ink2`, fixed-width digits, `07:00`.
- **Gap:** 20 of space between habits with a time and habits without.
- **Ticking** shows at once, before the file is written. Phones give a light tap of haptics. The mark
  fades in over 120 ms or less. No other motion. If the write fails, the mark goes back and one line
  says `Couldn't save that tick.`
- **Last 7 days:** a button under the list. It swaps the time column for seven 8-wide marks, oldest
  first, ending on the day shown: filled `ink` = done, `ink3` ring = not done, blank = not on the list
  that day. Press again (`Show times`) to go back.
- Under the list, quiet text buttons: `Last 7 days`, `Edit list`, `Settings`. App only.
- No habits apply that day: `Nothing on the list for Friday.`

## The takeover

- Covers everything, `bg` edge to edge. The list sits in a column at most 560 wide.
- No `Last 7 days`, `Edit list`, `Settings`, `‹` or `›`. Today only.
- One button under the list, always visible, the full width of the column: `Not now`. One tap closes
  it. No question, no second tap (D7). Esc on the Mac and Back on Android do the same.
- Ticking the last habit closes it after half a second, so the last mark is seen.
- It never blocks a phone call, and it never stops you quitting Force.

## Edit list

- Title `Your list`. One line under it: `One habit a line. Add a time or days after @.`
- One plain text box, 17, `bg2`. Empty, it shows an example in `ink3`:

  ```
  Weigh-in @ 7:00
  Gym @ mon-fri
  Brush and floss @ 21:45
  Water
  ```
- `Save` and `Cancel`. With no habits yet, this is the first screen and there is no `Cancel`.
- If the file can't be written: `Couldn't save. Your list is unchanged.` and the text stays.

## Settings

- Title `When it takes over`. Under it: `Only while something on today's list is still open.`
- Switch: `First time I use it each day`
- Switch: `Every time I start or unlock it` (not on iPhone, which can't tell apps when it is unlocked)
- `Set times`: a row per time (`21:00`), tap to change, with `Remove`. Then `Add a time`.
- `New day starts at`: `04:00`, tap to change. Whole hours, 00:00 to 11:00.
- Permission row, by device:
  - Mac: switch `Open when I log in`
  - Android: `Let Force cover the screen`, `On` or `Off`, opens the phone's Accessibility settings.
    Before it opens, one screen says what it is for: `Force uses Accessibility to open over other apps
    when you start your phone or at your set times. It can't read your screen, and it has no
    internet access.` Buttons `Continue`, `Not now`.
  - iPhone: `Let Force cover other apps`, asks for Screen Time access.
