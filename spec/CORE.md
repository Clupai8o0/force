# Force core: the contract

One set of rules, written twice: Swift (`apple/Sources/ForceCore`) for the Mac and iPhone, Kotlin
(`android/.../core`) for Android. [`vectors.json`](vectors.json) holds the cases. Both test suites
read that file, so a rule changed on one side only fails on the other.

No dependencies on either side. No JSON at runtime. Nothing here touches a screen.

## Days

- A **day** is the local calendar date, as `YYYY-MM-DD`, except that before `dayStart` (default
  04:00) it is still the day before (D8). Read the local date and time of the instant first, then
  compare. Do not subtract four hours: that is wrong on the two nights a year the clocks change.
- A **day minute** is minutes since `dayStart`: `(minuteOfClock - dayStart + 1440) % 1440`.
  With the default, 04:00 is 0, 21:00 is 1020, 01:30 is 1290.
- `Moment` = `{ day, dayMinute, epoch }` for one instant. `epoch` is whole seconds.

## Files

All in one folder. UTF-8, one record a line, fields split by a tab, every line ends in `\n`.
A line that does not parse is skipped, never fatal. Tabs, newlines and control characters in a name
become one space before writing.

| File | Line | Written |
|---|---|---|
| `habits.tsv` | `id  days  minute  created  ended  since  name` | whole file, atomically |
| `ticks-YYYY-MM.tsv` | `day  habitId  1 or 0  epoch` | appended |
| `settings.tsv` | `key  value` | whole file, atomically |
| `state.tsv` | `closed  epoch` and `woke  epoch` | whole file, atomically |

- `id`: 8 random lowercase hex characters. `days`: seven `0`/`1`, Monday first. `minute`: clock
  minute 0-1439, or `-`. `created`: day. `ended`: the first day it no longer applies, or `-`.
  `since`: the day its days were last changed, or `-` (D35).
- Force writes seven fields. A line with six was written before D35: it has no `since`. So the name
  starts at the seventh field when there is one and the sixth is a day or `-`, and at the sixth
  otherwise. A tab after that is part of the name.
- Two more kinds of line may stand in `habits.tsv` (D48): `goal  text`, and `why  habitId  text`. Force writes the
  goal first, then the habits, each with its why right after it. Both are left out when there is none. An older
  Force skips them, as lines that do not parse. Reading, the last goal counts, and the last why of a habit,
  wherever in the file they stand. One with no text is skipped, and so is a why whose habit is not in the file.
  A tab after the field before `text` is part of the text. Written, the text is tidied as a name is.
- Ticks are a log. For one day and habit the line with the highest epoch wins; on a tie, the later
  line. The month in the file name is the month of `day`. Only load the months being shown.
- A new tick is never older than the one it replaces: its epoch is now, or the old tick's epoch when
  that is later. Otherwise a clock that was once ahead would make every later tap lose.
- Before appending, if the file is not empty and does not end in `\n`, write `\n` first, so a torn
  last line can only lose itself.
- **A missing file is empty. A file that exists and cannot be read is an error**: show nothing as
  saved, and refuse to write over it. Swapping a file in needs no right to read the old one, so open
  the old one first and stop if that fails.

Settings: `first` (`1`), `every` (`0`), `times` (`1260`: clock minutes, comma separated, sorted, no
repeats; empty means none), `dayStart` (`240`), `remind` (`1`), `pin` (`1`), `nudge` (`1`). Unknown keys
are kept when saving. A bad value reads as the default.

The Mac also keeps `claude` and `gpt` there: the model names its Settings rows hold for the engine
(D42, [ENGINE.md](ENGINE.md)). They are no part of any rule here. To the file they are unknown keys,
kept as they are and written after the known ones, on the phones as well. A name is 1 to 64 of
`A-Z a-z 0-9 . _ : / -`. Saving one drops every other character, then cuts it at 64; with nothing
left, the key's lines are taken out. Reading, the last line with the key counts, and a value that is
not such a name reads as none.

A habit **applies** on day `d` when `created <= d`, and `ended` is `-` or `d < ended`, and its
weekday flag is on.

## Looking back

The file holds a habit's days as they are now. Before `since` nobody knows which days it had (D35).
So, seen from `today`, a habit **counts** on day `d`:

- when `since` is `-`, or `d >= since`, or `d >= today`: if it applies on `d`.
- otherwise: if `created <= d`, and `ended` is `-` or `d < ended`, and it is ticked on `d`.

Today and later always go by the days as written, so a clock that went back past `since` takes
nothing off today's list. Whatever shows or judges an earlier day asks whether the habit counts
there, not whether it applies: that day's list, the marks, and the line of D32.

`listed(habits, ticks, day, today, keep)`: the list of `day`, which is the habits that count on it,
in **order**. For today that is the habits that apply. Going back to a day before a habit's days were
changed shows the habit only if it was ticked then.

`keep` is the ids of the rows a screen already shows for that day, and none when left out. A habit in
it is listed as if it were ticked. So a tick taken off an earlier day by mistake leaves its row there
to be put back, until another day is shown. It adds nothing else: not a habit that had ended or was
not made yet, and not one whose days say no from `since` on. The marks and the line of D32 never use it.

`marks(habit, ticks, today, count, until)`: one character for each of the `count` days ending on
`until`, oldest first. `until` is the day shown, and today when none is given. `x` it counts and is
ticked, `o` it counts and is open, `-` it does not count. The list shows seven. A tick on a day the
habit does not count is not shown.

**Order:** habits with a time first, by day minute, then the ones without. File order breaks ties.

`record(habits, ticks, today, count)`: what Force hands the engine ([ENGINE.md](ENGINE.md), The record).
One row for each habit in the file, in **file order**, not the order above: `id`, `name`, its `marks` for the
`count` days ending today, `since` and `ended`, each left out when the file has `-`. A habit whose `ended` is
today or earlier and whose marks are all `-` is left out: there is no day to say anything about. Force asks
for 35 days, and `today` is the day by `daystart`. Nothing else goes in: no goal, no whys (D48), no times, no days of the week, no
settings. On the Mac the model names are put beside it (D42).

## The list as text

The habit list is edited as plain text, one habit a line.

```
Weigh-in @ 07:00
Gym @ mon-fri
Study block @ mon,wed,fri 18:30
Water, 3 litres
```

The text is cut at every line break Unicode names (`\n`, `\r`, `\r\n`, U+000B, U+000C, U+0085, U+2028, U+2029).

**The goal and the whys (D48).** After step 1's spaces are tidied and the line trimmed, and before any mark is
dropped, a line that starts with `>` is a why, and one that is `#` or starts with `# ` is the goal. What follows
the sign, trimmed, is its text; with no text the line is skipped. A why belongs to the nearest habit line above
it. Several under one habit are joined with a space, and so are several goals, so nothing typed is lost. A why
with no habit above it is joined to the goal, in line order. `#1 habit` is a habit.

Written, `# goal` comes first, and `> why` on the line after its habit.

Reading any other line:

1. Turn every whitespace and control character into a space, and runs of them into one. Trim. Drop
   one leading `- `, `* ` or `• `, then one leading `[ ] ` or `[x] ` (either case).
2. Split at the **last** `@`. The right side is the schedule only if there is a name on the left and
   every part on the right is understood. Otherwise the whole line is the name.
3. Schedule parts are split by spaces and commas. At most one time. Any number of day parts, added
   together. No day part means every day. At least one part is needed.
   - Time: `7:00`, `07:00`, `7am`, `7:30pm` (`12am` is 0, `12pm` is 720). Hours 0-23, or 1-12 with
     am/pm. A bare number is not a time. `noon` is 720 and `midnight` is 0. Only the digits `0` to `9`
     count: `٧:٣٠` is not a time.
   - An `am` or `pm` standing alone joins the part before it, so `7 pm` is `7pm` (D31). With no part
     before it, or one that does not make a time with it, the schedule is not understood.
   - Day: `mon tue wed thu fri sat sun`, the full names, `tues`, `weds`, `thur` and `thurs`, a range
     such as `mon-fri` (`fri-mon` wraps), `weekdays`, `weekends`, `daily`. Any case.
4. Collapse runs of whitespace in the name to one space. Skip a line with no name.

Writing a line: the name, then ` @ `, then days (left out when every day), then the time as `HH:MM`.
Days are written `mon-fri` when they are one run of three or more within Monday to Sunday, otherwise
comma separated: `mon,wed,fri`.

A written line reads back as the same habit. So two rare names are protected: when a habit is every
day with no time and the end of its name would be taken for a schedule (`Gym @ mon`), ` @ daily` is
added; and when a name starts with a mark or a box that reading would drop (`- stretch`), or would read as a why
or the goal (`> 5 km`, `# steps`), `[ ] ` goes in front. The first check looks at the name as it is, marks included: `* @ mon` is written
`[ ] * @ mon @ daily`.

**Saving an edit** matches the new lines to the habits that apply now or later (`ended` is `-`), so
the history stays with the habit. In four passes, each in line order, each habit used once:

1. same name, days and minute; 2. same name (any case) and same minute; 3. same name (any case);
4. shares a word of three or more letters or digits (any case).

A matched habit keeps its `id` and `created` and takes the new name, days and minute. When its days
are not the same as before, its `since` becomes today, unless it was created today or later: then
there is no earlier day to protect and `since` stays as it was. A new name or time alone leaves
`since` alone, and so does being taken off the list. An unmatched
line is a new habit, `created` today. An unmatched habit gets `ended` = today, or is dropped when it
was created today or later. A second line with the same name, days and minute as an earlier one is
ignored, and its why with it. The text holds every why and the goal, so each is what the text says: a
matched habit takes the why on its line, or none. A why has no part in matching and never moves `since`. An
ended habit keeps the why it had. The new file order is the line order, then the ended habits.

## When it takes over

`isDue(settings, now, closed, woke, open)`, where `open` is how many of today's habits are not
ticked, `closed` is the moment the takeover was last closed, and `woke` is the epoch of the last
start, wake or unlock. Nothing else goes in. In particular, no "already shown" flag (D8).

1. `open == 0`: no.
2. A `closed` or `woke` more than 60 seconds in the future came from a wrong clock. Ignore it.
   `woke` is written only while `every` is on. Saving it keeps the later of the old and the new, unless the old one is that far ahead.
3. `last` = nothing if `closed` is missing or on an earlier day; its day minute if today; `now`'s day
   minute if on a later day (the traveller who flew west).
4. Yes if any of these holds:
   - `first` is on and there is no `last`
   - some time `t` in `times`, as a day minute, is `<= now` and there is no `last` or `last < t`
   - `every` is on, `woke` is set, and `closed` is missing or `closed.epoch < woke`

Closing writes `closed` = now, whether it was closed by "Not now" or by ticking the last item. A lock
or a restart right after the last tick counts as closing too. If `closed` can't be saved, it closes
anyway and comes back at the next look (D7).

`minutesToNext(settings, nowDayMinute)`: minutes to the next `t` after now, or to the end of the day
(1440), whichever is sooner. This only decides when to look again. Looking again early, late or a
hundred times changes nothing.

## Reminders

`reminders(habits, ticks, settings, now, limit)`: what to be reminded of next, soonest first, at most `limit`.
Each is `{ day, date, minute, habit }`. Like the takeover, it is worked out from the files and the clock, so it
can be planned again after any change.

1. `remind` off: none.
2. Look at today and the 13 days after it. On each, take the habits that apply and have a time.
3. Leave out one that is ticked for that day, and one on today whose day minute is `<= now`.
4. Order by day, then day minute, then file order.
5. `minute` is the clock minute. `date` is the calendar date it falls on: the day after `day` when `minute` is
   before `dayStart`, otherwise `day`.

A reminder never closes, opens or delays the takeover.

## Left open

`leftOpen(habits, ticks, settings, today)`: the habits the line of D32 names, in list **order**. Like the
takeover, it comes from the files and the clock only. With `nudge` off it is empty (D36).

A habit is in it when both hold:

1. It applies today and is not ticked today.
2. Go back from yesterday, seven days at most, to the first day it **counted**. There is such a day, and the
   habit is not ticked on it.

So a habit made today is never in it, a habit for Fridays is asked about last Friday, and ticking the habit
today, or the missed day afterwards, takes it out. A day before the habit's days were changed counts only
when it was ticked, so it is never the reason for the line (D35).
