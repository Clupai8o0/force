# Force v2 — Design Decisions

**Status:** Force is a native habit tracker since 25 Dec 2026 (D25 to D30, section 0b). The older
design (claims, voice, the Counsel) is parked, not deleted.
**Started:** 2026-08-04
**Supersedes:** `force-old/` (Acknowledgement Force v0.3.0)

This file is the running record of the design conversation. Every locked decision
carries the reasoning that produced it, so future-us can tell the difference
between a considered choice and an accident.

---

## 0. Why v2 — the evidence

Pulled from `~/Library/Application Support/Force/acknowledgements.log` (the real
usage record, not memory):

```
2026-05-21 → 2026-07-10   145 acknowledgements across 38 days
Week 1–2:   6–9 opens/day, 14/14 days          ← engaged
Jun 4–5:    first 2-day gap                     ← inflection point
Jun 6–26:   1–3 opens/day, gaps widening
Jun 26 → Jul 4:  8-day gap
Jul 10:     final acknowledgement
Aug 4:      25 days dead; app no longer installed anywhere
```

Two facts do all the work:

1. **Death at week 7.** `docs/research-affirmations-habits-ai-mentor-v2.md` (already
   in the repo) states weeks 1–5 predict long-term adherence, and names
   "never miss twice" as the core mechanic. The two-day gap on Jun 4–5 is where the
   curve broke. The research was right; v1 didn't implement it.
2. **145 acknowledgements contain zero bits of information.** The log stores a
   timestamp and nothing else. The app could not distinguish the best day from the
   worst. Compliance and non-compliance were indistinguishable to it.

**User's own account of why it died:** the contract was too long; no emotional
connection; couldn't visualise it; nothing was tracked; it wasn't rewarding; it
became a reflex — scroll, tick, close.

---

## 0b. What Force is now (25 Dec 2026)

Nineteen decisions that change the ones below. Where they disagree with an older decision, these win.

### D25 — Force is a habit tracker: one daily checklist
The owner's call, in their words: *"Make force the habit tracker. Focusing on just the core feature
of startup accessibility access taking over screen checklist tracking let's work on just that and
making the app extremely lightweight and fast for Mac android and ios."*

You write a list, one habit a line. Each day starts with nothing ticked. You tick what you did.

**Reopens D2, D3 and D4.** The unit is now a habit, the evidence is a tick, and there is no limit on
how many. D3 argued that a tick can be made with your mind elsewhere. That is still true. What
this buys is an app in daily use. Nearly five months of design had shipped nothing, and the lesson
from Glow Up, the health tracker whose goal came here, was the same: screens came before use.

What stays: D7 (always escapable), D8 (the lifecycle law), D12 (a miss changes nothing on screen but
an empty ring), D17 (minimum text sizes) and D19 (Ash).

Parked, not deleted: identity claims, spoken testimony, the AI, the Counsel, the reviews, the
illustrations and the web dashboard (D2 to D4, D6, D9, D11, D14, D16, D22, D24).

### D26 — Native apps: Swift for the Mac and iPhone, Kotlin for Android
**Supersedes D13 (Flutter).** The brief is now *"extremely lightweight and fast"*, and the feature is
the takeover, which D18 found is all platform code anyway. A checklist leaves Flutter little to
share. No libraries on any platform.

| | Flutter spike (Aug) | Native (25 Dec) |
|---|---|---|
| Android app file | 39 MB | 0.1 MB |
| Mac app | not kept | 1.0 MB |
| iPhone app | not built | 1.9 MB |

The cost is the rules written twice. [`spec/CORE.md`](spec/CORE.md) is the one description and
[`spec/vectors.json`](spec/vectors.json) holds 111 cases that both test suites run, so a rule changed
on one side only fails on the other.

### D27 — You choose when it takes over
**Amends D5 (one gate a day).** The owner asked for it to be *flexible*. Three switches, any mix:

- first use of the day (on)
- set times (21:00)
- every start or unlock (off; the Mac and Android only, because an iPhone app is never told)

The defaults keep D5's point: v1 asked 6 to 9 times a day and was scrolled past, so out of the box
this asks twice at most. It only appears while something on today's list is open. "Not now" is one
tap and says nothing back (D7).

### D28 — All three platforms at once
**Amends D22 (the Mac alone for 28 days).** The owner asked for the Mac, Android and iPhone together.
Each device takes over in the way it allows:

| | How | Permission | Limit |
|---|---|---|---|
| Mac | a panel over every display, full-screen apps included | none; it opens at login | Force Quit always wins |
| Android | an Accessibility overlay | Accessibility, once | steps aside for calls |
| iPhone | iOS puts Force's screen in front of every other app (Screen Time) | Screen Time, once | iOS draws the cover, with one line and two buttons; no "every unlock" |

D18 said iPhone could only send notifications. The Screen Time permission that failed then now
signs for development on the owner's Apple team. A store release still needs Apple's approval.

**Each device keeps its own list for now.** Section 1b says state lives on a server. That is still
the plan and is the next thing to build; a tick on the Mac does not reach the phone yet.

### D29 — What habit research says, and what Force does with it
The owner asked for a *"research backed answer for maximum result for habit building"* (25 Dec 2026). Read from
abstracts and summaries, not full papers, so treat the sizes as rough.

| Finding | In Force |
|---|---|
| Recording progress helps people reach goals (138 trials, d = 0.40), more so when written down. [Harkin 2016](https://eprints.whiterose.ac.uk/id/eprint/87431/) | The tick stays the core. The takeover is there to get the day recorded |
| Leaning on reminders kept people repeating but slowed the habit itself; tying it to an event helped (one 4-week study). [Stawarz 2015](https://discovery.ucl.ac.uk/id/eprint/1468224/) | Few takeovers by default, "every unlock" off. The first screen says to tie each habit to something you already do |
| Planning around a routine or a clock time worked equally well (192 adults). [Keller 2021](https://pubmed.ncbi.nlm.nih.gov/33405284/) | Both are fine: `Vitamins after breakfast` or `Gym @ 18:00` |
| Detailed plans help with one goal, and mostly stop helping with several. [Dalton and Spiller 2012](https://ideas.repec.org/a/oup/jconrs/doi10.1086-664500.html) | The first screen says "Start with a few". No limit is enforced |
| One missed day did little harm; being very inconsistent did. [Lally 2010](https://www.ucl.ac.uk/news/2009/aug/how-long-does-it-take-form-habit) | D12 stands: a miss is an empty ring |
| Showing a broken streak lowers the wish to go on. [Silverman and Barasch 2023](https://www.insead.edu/faculty-research/publications/journal-articles/or-track-how-broken-streaks-affect-consumer) | No streaks. The last 7 days stay behind a button |
| Medians of 59 to 66 days, and anything from 4 to 335. [Singh 2024](https://pubmed.ncbi.nlm.nih.gov/39685110/) | Force promises no number of days |

**A nudge the day after a miss** was left to the owner, who chose it: see D32. In a gym study of 61,293 people a
small bonus for coming back after a miss did best ([Milkman 2021](https://authors.library.caltech.edu/records/mys88-cc756)).
That was a reward, not a message.

### D30 — Reminders, and the list kept in sight
The owner asked for *"notification reminders and a constant notification checklist"* (25 Dec 2026). Two switches,
both on at first:

- **A reminder at each habit's own time**, only while it is open, with a `Done` button.
- **The list kept in sight**, silent, with one tap to tick: a lasting notification on Android, a Live Activity on
  the iPhone, a number in the menu bar on the Mac.

They pull in different directions. The list in sight makes recording easy, which D29 found helps. Reminders keep
people repeating but may slow the habit itself (Stawarz 2015), so they have their own switch, and a habit with no
time is never announced. Neither touches the takeover, and neither says anything about a miss (D12).

### D31 — More ways to write a time or a day
Found by testing with made-up lists, and chosen by the owner (25 Dec 2026): *"people type these; today they stay
part of the name."* The list is typed by hand, so the schedule after `@` now also reads:

- `7 pm` and `7:30 PM`, with a space before `am` or `pm`, the narrow space iOS puts there included
- `noon` and `midnight`
- `tues`, `weds`, `thur` and `thurs`

Force still writes a time as `19:00` and a day as `tue`, so nothing already saved changes. Digits from other
scripts (`٧`) are still not read. Nobody asked for them, and the two sides would have to agree on every script.

### D32 — The day after a miss, one line names what was left open
**Amends D12 and D29.** The owner's call (25 Dec 2026), taken against the recommendation to say nothing: *"A nudge."*

One line on today's list, in the app and in the takeover: `Gym was left open last time.` It names a habit that is
open today and was not ticked the last time it was on the list, looking back a week. Tick it and its name is gone
the next time the list comes up. Not at the tick itself: the line would change length and move the rows under the
finger, and rows never move on a tick.

Why this shape:

- The best result in the gym study was for coming back after a miss (Milkman 2021), and one miss does little harm
  while a run of them does (Lally 2010). So the line is about today, and it leaves once today is ticked.
- It says only what the ticks prove, and it names the habit, which a general "you missed a day" could not.
- It does not grade. No red, no count of misses, no streak, no "again". `Not now` still closes with one tap (D7).
- It is worked out from the files and the clock, like the takeover (D8). There is nothing to dismiss or remember.

What stays of D12: the ring for a missed day is still just empty, and nothing is said in a notification, on the
iPhone's cover or in the menu bar. The line has a switch since D36.

### D33 — Android says when it can't cover the screen
The owner's call (25 Dec 2026). With Accessibility off for Force the takeover never comes, and only Settings said
so. Force-stopping the app turns it off without a word, so this can happen long after the first day. While a
takeover switch is on and Accessibility is off, the list shows one line with a way to turn it on. The iPhone does
the same for Screen Time.

### D34 — Android asks for the Phone permission, to step aside for calls on silent
The owner's call (25 Dec 2026), against the recommendation to leave it. Android tells an app that the phone is
ringing only through the sound mode, which does not change on silent or vibrate, so the takeover stayed over the
call until `Not now`. With the Phone permission (`READ_PHONE_STATE`) Android reports the ring itself.

It is asked for only from a row in Settings, after one screen that says what it is for, because Android's own
question reads "make and manage phone calls". Force declares nothing that could place a call, and Android gives
it no number. Without the permission Force works as before.

### D35 — A habit remembers the day its days were changed
The owner's call (25 Dec 2026): *"Record the date the days changed and skip earlier days."*

The file holds a habit's days as they are now. So `Gym @ fri`, changed to every day, was judged on every earlier
day as if it had always been daily: a week of empty rings, and the line of D32 the next morning for a day it
was never due.

Each habit now keeps `since`, the day its days were last changed. Before that day it counts only where it was
ticked. A tick proves it was on the list that day, and nothing else about those days is known. So an old tick
still shows, an old gap shows as a day off, and the line of D32 never comes from a day before the change.

- One more field in `habits.tsv`. A file from before still reads, and gets the field at the next save.
- A new name or time changes nothing. A habit made today has no earlier days to protect.
- Today and later always go by the days as written, so a clock set back takes nothing off today's list (D8).
- Looking back at an earlier day works the same way: its list shows a changed habit only if it was ticked that
  day. The day is judged from the real today, never from the day on screen.
- A row on screen stays until another day is shown. Untick such a habit by mistake and its row is still there
  to tick again. Only the screen knows this; the rings and the line of D32 never do (D8).
- A month of ticks that can't be read shows as a blank week, not as a week left open.
- Not kept: every set of days it ever had. One date answers what was asked, and a second change moves it.

### D36 — The line of D32 has a switch
The owner's call (25 Dec 2026): *"Add one: one more row in Settings on all three."*

Settings has `Say what I left open last time`, on at first. Off, the line is not shown, in the app or in the
takeover. The rings, the reminders and the takeover stay as they are. It is saved like the other settings, so
each device has its own.

### D37 — The AI comes back as an engine, outside the apps
The owner's call (25 Dec 2026): *"Also the AI we wanted to build, make the engine now ill connect you to api
via claude and gpt."* **Brings back part of what D25 parked:** D3, D11 and the second and third miss of D12,
fitted to habits and ticks. The rules are in [`spec/ENGINE.md`](spec/ENGINE.md), the code in `engine/`.

It reads which days each habit was ticked and can be asked three things:

| Ask | What comes back |
|---|---|
| `line` | One sentence, only when the record earns it: a habit open today that was left open on its last 2 days, its last 3, or the last 3 of today's weekday |
| `review` | A longer read of the 7 or 28 days before today |
| `talk` | An answer to something the person wrote, from the record. This is the Counsel |

Why this shape:

- **The apps stay as they are.** No network, no key and no library in any of them (D25), and Android's "it has
  no internet access" stays true. The engine is a command on the Mac. No screen shows its words yet.
- **Nothing is remembered** (D8). Whether a line is earned comes from the ticks and today's date. Open on its
  last 2 days: it says so. Open on its last 3: it asks `Is the habit wrong, or is this week wrong?` A fourth:
  nothing. That is D3's "push once, then drop it", with no "already said" flag to get stuck.
- **A first miss still gets nothing from the engine** (D12). The line of D32 is the app's own, and has its
  switch (D36).
- **It can say only what the record proves** (Principle 3, D11). The model is given a few lines of facts and
  nothing else. Its reply is checked before anyone sees it: every number, weekday, month and time of day has to
  be in the facts, and praise, comfort, grades, streaks, guessed feelings and advice are refused. A reply that
  fails is asked for once more, then dropped.
- **A habit's name lends nothing to the check.** Names are taken out of the reply and the facts first, so the
  `20` in `Read 20 pages` or the `Monday` in `Monday yoga` can't stand in for a number or a day of the record.
- **The check proves less than it sounds.** It proves every number and day in the reply is in the facts. It
  does not prove the sentence is true: `ticked 2, left open 5` passes when the facts say the reverse. So the
  rules ask for the facts' own words, and the first runs on a real model are read by a person.
- **A review counts a habit from the day its days were changed** (D35), and says so: `Gym, since its days were
  changed on Wednesday 23 December`. Before that day the record can't say what was due.
- **It works with no model** (D11). No key, no network, a refusal or a failed check all end the same way: a
  plain sentence built from the record, or silence.
- **Claude first, GPT second**, on the owner's keys, which are kept outside the repo. Plain web requests with
  no SDK, because the project has no libraries and each call is one request.
- **Only habit names and which days were ticked leave the Mac**, plus what the person wrote in a talk, and
  only when the command is run. `./force engine facts line` prints the message a model would get, and sends
  nothing. The fixed rules that go with every message are in `engine/prompt.js`.

Not built, because not decided: the words on a screen, a server so the phones can ask (the parked plan, that
every model call goes through a server and no key ships in an app, still stands), and proposals that quote the
person (D9), since there is no testimony to quote now.

### D38 — Habit names may go to the models
The owner's call (26 Dec 2026): *"Fine, send names: the sentence needs the habit's name."*

When the engine is run, a model at Anthropic or OpenAI is sent the habit names and the days each was ticked
or left open, and in a talk what was said so far, by the person and by Force. Nothing else goes: not who they
are, no device, no times of day.

- **Without the name there is nothing to picture** (D23). `Your second habit was left open on Wednesday` is a
  sentence nobody reads. `Floss` is what makes it theirs.
- **A name can be private.** `Take the pills` says something about a person. The owner took that cost for their
  own list. `./force engine facts line` prints the message first and sends nothing.
- **What the two companies keep is theirs to say.** The request to OpenAI asks it not to store the exchange,
  and Claude Opus 5.6 only runs on an account with 30-day retention. Either may keep what it is sent for a
  time under its own rules. Force can't promise more than that.
- **This covers the owner's list on the owner's keys.** What anyone else would be told, and asked, before
  their habit names leave their device is not decided. It has to be before a server is built (D39).
  **Decided by D49.**

### D39 — The engine stays a command until real answers have been read
The owner's call (26 Dec 2026): *"Keep it a command until you have read real answers."*

No app shows the engine's words. It stays `./force engine` on the Mac until the owner has run it on real keys
and read what comes back.

- **The check can't judge a sentence.** It proves every number and day is in the record, not that the words
  are true or worth reading (D37). Only a person reading them can.
- **So far it has run on made-up answers only.** Nobody has seen what Claude or GPT write for a real list.
- **A bad sentence costs more on the takeover than in a terminal.** v1 died of words people stopped reading.
  The engine gets one first try at being read.

Still open after that: where the line goes in each app, and the server the phones would need.

### D40 — A review keeps a habit that was taken off the list
The owner's call (26 Dec 2026): *"Include its past days."* Until now a habit taken off the list was left out of
the record, so no review could name it.

A habit taken off the list stays in the record, with the day it went. A review counts the days it was on the
list and says when it was taken off: `Floss, taken off the list on Wednesday 23 December: on the list 5 days,
ticked 3, left open 2: Sunday 20 December and Tuesday 22 December.`

- **A review reads the days as they were.** A week with Floss on the list for five days and then gone is not
  the week of someone who never had Floss. Leaving it out made the week look tidier than it was.
- **It earns no `line`, and it is not in a talk's `Today so far`.** Those are about today's list, and the
  person took it off. Taking a habit off is never argued with, the way "Not now" isn't (D7).
- **The model is told not to push for it back.** It may say what happened on those days. Whether to start
  again is the person's to bring up.
- **Only the days before it went are counted.** From the day it was taken off, nothing is, whatever the marks
  say.
- **Put back under the same name, it is a new habit** ([CORE.md](spec/CORE.md), Saving an edit). Once the new
  one has a day before today, the review has two lines with that name, and one says it was taken off. Until
  then it has only that one, since a review ends yesterday.
- **A habit whose name the facts don't hold lends it to nothing.** The check lets a reply use only the names
  in its facts, so an old habit called `Monday` can't let a Monday into a review.
- **The apps don't change.** The list file already kept these habits. One made and taken off on the same day
  is not kept, so it is in no review.

### D41 — The engine's model is a setting, changed by hand
The owner's call (26 Dec 2026), told that Claude's default model needs the account to keep data for 30 days:
*"it's honestly okay but we can let users change it manually in settings."*

The engine asks `claude-opus-5-6` first, then `gpt-6.3-astra`. Each name is one line in the engine's settings
file, `~/.config/force/engine.env`: `FORCE_ENGINE_CLAUDE=claude-opus-5-5` asks Opus 5.5 from the next run.

- **Opus 5.6 stays the default.** It needs the Anthropic account to keep what it is sent for 30 days. The
  owner is fine with that.
- **Someone who isn't changes one line.** Opus 5.5 runs on an account that keeps nothing.
- **The line is in the engine's file, not in an app's Settings.** No app runs the engine (D37) or shows its
  words (D39), so a row there would change nothing that app does. Where the choice goes once the engine
  reaches the apps is open with the rest of D39.
- **The name is sent as typed.** There is no list of allowed names to fall out of date. One the account can't
  use is not guessed around: the answer's `why` says `claude: bad`, GPT is asked next, and with no model the
  record's own sentence is used.

### D42 — The Mac's Settings has a row for each model
The owner's call (26 Dec 2026), offered the row now or once the engine reaches the apps: *"Add a Settings row
to the Mac app now: the app saves the choice and the engine command reads it."* This changes D41's third
point: the choice is in the app as well as in the file.

Settings on the Mac gains `AI models`, with a box for `Claude` and one for `GPT`. An empty box shows the
engine's own model. The app saves the names in `settings.tsv`, and `./force engine`
reads them with the list.

- **The app still asks no model.** It saves two names and nothing more: no key, no network, no engine code
  (D37). Its words are still on no screen (D39).
- **Mac only.** The engine reads the Mac's list. A row on a phone would change nothing.
- **A box to type in, not a list to pick from.** A list of models goes out of date with every release, and
  the name is sent as typed (D41).
- **A name typed in Settings wins over a line in `engine.env`,** and the screen says so. The environment still
  wins over both, for one run.
- **An empty box leaves it to `engine.env`, then to the engine's own model.** The app never opens that file:
  the keys are in it (D37). So the empty box shows the engine's own model, not what the file may name.
- **The phones' rules don't change.** To the list's rules these are unknown keys, which every device already
  keeps.

### D43 — The engine gets its own app on the phones
The owner's call (26 Dec 2026), told the engine had only ever run as a command on the Mac: *"Make it run on
the phones too"*, then *"A dedicated android and iOS app."* **Changes D37 and D39.**

A second app, **Force Engine**, on the iPhone and on Android. It reads the list Force keeps on that phone and
can be asked what the command can: the line, a review of the last 7 or 28 days, and a talk. Its screens are in
[`spec/SCREENS.md`](spec/SCREENS.md), its rules in [`spec/ENGINE.md`](spec/ENGINE.md), On the phones.

- **Force does not change what it is.** No network, no key and no engine code in it, and none of the engine's
  words on its screens or on the takeover. Android's "it has no internet access" stays true of Force. Where D37
  says the engine is outside the apps, read: outside Force.
- **D39 is set aside for this one app, by the owner.** The engine's words are now on a screen before anyone has
  read a real answer. It is a screen the person opened to read them, which is where length and a first try
  cost least (D23). D39 still holds for Force's own screens: nothing of the engine's goes on the list or the
  takeover until real answers have been read.
- **The rules are written out again in Swift and in Kotlin.** A phone has no Node. Running the JavaScript
  there means a web view, which is slow to start and is a second way for things to go wrong. So the engine is
  ported, and all three run the same cases, `engine/cases.json`. The JavaScript stays the one to follow where
  the words of the spec run out, and stays the Mac's command. One rule, three places: `spec/ENGINE.md` first,
  then a case, then each of them.
- **No server, and no key in the app.** D37 kept the parked plan that every model call goes through a server.
  A server needs accounts, somewhere to run and someone to pay for the calls, and none of that is decided.
  Instead the person types their own Anthropic or OpenAI key into Force Engine. It is kept in the phone's own
  key store (the Keychain, the Android Keystore), is never shown again, never backed up, and is in no build
  and not in the repo. The phone asks the two companies directly.
- **That fits the owner and nobody else.** Getting a key from a developer console is not something to ask of
  a person who wants a habit list. So this app is not how the engine reaches other people. That is still the
  server, and still open.
- **How it gets the list.** On the iPhone the two apps share one folder (an app group), and Force Engine only
  reads it. On Android, Force hands over the record, which is habit names and a mark a day, to an app signed
  with the same key as Force and to no other app. That door is the one thing Force gains.
- **Nothing is remembered** (D8). No answer is saved to the phone. Opening the app asks for the line when the
  record earns one, and the same record on the same day earns the same line. A talk lasts while the app is
  open.
- **What leaves the phone is what D38 allowed:** habit names, their days, and what is written in a talk.
  Only from this app, only with a key saved, and only when the app is opened on a day that earns a line or
  the person asks. `What is sent` shows the exact words and sends nothing. With no key, nothing is sent and
  the record's own sentence is shown.
- **The models are two boxes in its Settings** (D41, D42): Claude first, then GPT, each name sent as typed.

Taken as the plain choice, not asked: the name `Force Engine`; that opening the app asks for the line (a
model is called at most once each time the app is started on a day that earns one); and the person's own key
in place of a server. Each is under Open in `CLAUDE.md`.

Asked later the same day, the owner kept it a separate app: *"Its own app, Force Engine (recommended): Force
keeps no internet access."* On the key the owner ticked both choices, the person's own key and a server. The
own key stays as built, and which was meant is asked again. The name, and that opening the app asks for the
line, are still not asked.

### D44 — On Android, an ask under way is held until it lands
The owner's call (26 Dec 2026), told that Android gives an app no time once it leaves the front, so a call
cut then ends as the record's own words and `Ask again` has to be tapped: *"Keep it running: needs a
background service and a notification."*

When Force Engine leaves the front on Android with an ask under way, a foreground service keeps the app
running until the answer lands. The iPhone already gives the app that time. The rule is in
[`spec/ENGINE.md`](spec/ENGINE.md), Held on Android.

- **It asks nobody.** It holds what is already under way and starts nothing. When a model is asked does not
  change, and neither does what leaves the phone (D38).
- **It is there only while there is something to hold.** It starts as the app leaves, and stops when the last
  answer has landed or the app is opened again. With nothing under way it never starts.
- **Android's short kind of service.** It may run for about three minutes and needs no permission beyond the
  plain one for such a service. An ask is by then at most one model asked twice, 60 seconds each, so the time
  is enough. If Android ends it first, the ask goes on as it did before this decision. Android 12 and 13 have
  no such kind and no limit, so there Force Engine ends it itself after the same three minutes: a service
  that could stay for good is the thing this kind exists to rule out.
- **The notice says `Asking…` and nothing else.** Android requires one for such a service. It promises no
  answer: a phone short of memory can still end the app, and nothing is saved (D8).
- **Force Engine does not ask to send notifications.** Taken as the plain choice, not asked. Android 13 and
  later start an app with them off, and the hold works the same without them: Android lists the app as
  running. A question on first opening, for a notice a quick answer never shows, costs more than it gives.
  Under Open in `CLAUDE.md`.
- **Force is not touched.** The service is Force Engine's, which already has the network. Force gains no
  permission and no service.

### D45 — A second try goes on after the app has left
The owner's call (26 Dec 2026), told that a model whose reply fails the check is asked once more even when
the app has left the front by then, one more paid call for an answer nobody is looking at: *"Let it finish
(recommended): the first call is already paid for."*

- **The ask under way goes on, its second try included.** Stopping would throw the first call away. The
  answer is in hand when the app is opened again.
- **The limit stays where it was.** A model that fails once the app has left is the last one asked: no second
  model is paid for an answer nobody is looking at.
- **On Android, D44 holds the app through both tries.**

### D46 — On Android, Force Engine asks once to send notifications
The owner's call (26 Dec 2026), asked whether Force Engine should ask so that `Asking…` shows: *"Yes, ask
once: one system prompt on first open, so Asking… shows."* This replaces the bullet of D44 that said it
does not ask. The rest of D44 stands.

- **Android's own question, on opening the app.** No screen of Force Engine's comes before it and none
  after. Android 13 and later only: Android 12 starts an app with notifications on.
- **Once.** After a No it is never asked again. Force Engine keeps no note that it asked (D8): Android
  remembers the answer, and that is what is read. A question closed without an answer is no answer, so it
  comes again at the next opening.
- **A No changes nothing else.** The ask is held just the same (D44), with no notice. Settings on the phone
  can still turn it on.
- **Force is not touched,** and the iPhone has no such notice to ask for.

### D47 — The person's own key now, a server later
> **Carried on by D49 to D51 (27 Dec 2026):** who the server is for, where it runs and who pays.

The owner's call (26 Dec 2026), asked again after both choices were ticked under D43: *"Own key now, a
server later: I record it as planned and build nothing yet."*

- **Now: the person's own key,** typed in Settings and kept on the phone, as built (D43). No account and no
  server.
- **Later: a server that holds the key,** so a person need not bring their own. It is planned and nothing of
  it is built. It needs an account, somewhere to keep the key, and an answer to who pays for each ask. Those
  are decided before any of it is built, each with its own number here.
- **Force stays off the network either way** (D37). A server would be Force Engine's.

### D48 — A goal over the list, and a why under a habit, both optional
The owner's call (26 Dec 2026), asked whether the takeover should also show goals and motivations. They
ticked all three choices: *"Add one "why" line per habit"*, *"Add one main goal at the top: a single sentence
above the whole list"* and *"Use it for a week first: keep the plain checklist, then decide."*

- **Read as: build both, and leave both empty at first.** That reading is ours. With neither written, every
  screen is what it was, so the week on the plain checklist is still there to be had.
- **The person writes them.** Force never suggests, changes or judges one, and says nothing when there is none.
- **Written in the list itself,** no new screen: a line starting with `#` is the goal, and one starting with `>`
  is the why of the habit above it.
- **Shown wherever the list is,** the takeover included. On the iPhone, where iOS allows the cover one line,
  that line is the goal.
- **They stay on the device.** The engine is not handed them and no model is sent them: D38 names what is sent,
  and these are not in it.

### D49 — Other people may use the engine, once they have signed in and agreed
The owner's call (27 Dec 2026), asked who the server of D47 is for: *"Other people too: needs sign-in and a
consent screen first."* **Settles what D38 left open for everyone but the owner,** and carries D47 on.

Force Engine gains a second way to ask. A person signs in, and a server with the owner's keys asks Claude or
GPT for them. The rules are in [`spec/SERVER.md`](spec/SERVER.md), the words in
[`spec/SCREENS.md`](spec/SCREENS.md), Signing in.

- **Agreeing comes first.** The first screen says what is sent, to whom, and what is kept. No address is asked
  for before `I agree`, and no habit name leaves the phone before the sign-in that follows it.
- **The server holds the person to it, not only the app.** It keeps which wording was agreed to. New wording
  signs everybody out, and signing in again starts with the new words.
- **An account is a sign-in and nothing more.** The server keeps a scrambled copy of the address, the phones
  signed in, and a day's count of asks. There is no name, no profile, and no list. Signing out or deleting the
  account takes the sign-ins away.
- **It never keeps what was asked.** Not the message, not the answer, not a habit name, in its store or its log.
- **What is sent does not change** (D38): the same message `What is sent` shows.
- **The person's own key stays** (D47), and wins. A phone with a key saved asks the two companies directly and
  never the server.
- **Force is not touched** (D37). It has no account and no network, and nothing in it mentions either.

Taken as the plain choice, not asked:

- **Signing in is a code sent by email.** It is the same on both phones and needs no library. Google's sign-in
  needs one on Android, and Apple's has no app for Android.
- **The owner lists who can sign in,** by address, until the owner opens it to anyone. The app's code is public,
  so its server can be found, and every ask spends the owner's money.
- **The words of the first screen.** Read them before anyone else is let in.

### D50 — The server is a small hosted service
The owner's call (27 Dec 2026): *"A small hosted service: works anywhere."* The other choice was a machine at
home, which has to be on.

- **The keys are kept there, as the host's own secrets.** They are in no app, no file of the repo and no log.
- **It runs the engine's own code.** The requests to the two models and the fixed rules are `engine/models.js`
  and `engine/prompt.js`, imported and not copied, so there is no fourth copy of either. No packages.
- **It asks once and hands the words back.** When to ask, the second try, the next model, the check and the
  record's own sentence all stay on the phone, by the rules they have now (D44, D45).
- **The server picks the models.** The boxes in Settings (D41) go with the person's own key. A person who could
  name any model could name the dearest one, on the owner's money.

Taken as the plain choice, not asked: **Cloudflare**, which runs plain JavaScript, has a small database, and
sends email, so there is one account to open and not three.

### D51 — The owner pays, up to a limit each day. Paying for yourself comes later
> **Changed by D52 (27 Dec 2026):** each person pays from the start. The two limits stay.

The owner's call (27 Dec 2026), asked who pays for each ask. They ticked both: *"I pay, with a daily limit: a
leaked code can't spend freely"* and *"Each person pays: needs accounts and billing."*

- **Read as: the owner pays now, up to a limit, and paying for yourself is a later step.** That reading is ours.
  The sign-in and the limit are the same under either, so nothing built now is thrown away.
- **Two limits, both counted by the server:** one for each person, one for everybody together. The second is
  the one that caps what a day can cost. Both are the server's settings, and `0` turns asking off.
- **An ask is counted before it is made, and never given back.** A second try counts too: it is paid for too.
- **At the limit the record's own sentence is shown,** with a note that there are no more asks for now.
- **Not built: billing.** What it costs a person, and how they pay, is not decided. In the stores it would most
  likely have to go through Apple and Google, so it comes with the listings.

### D52 — Each person pays from the start
The owner's call (27 Dec 2026), asked what the two ticks under D51 meant: *"Each person pays from the start: billing
has to be built before anyone else joins."* **Changes D51's reading,** which was ours: the owner does not pay for others.

- **Until people can pay, the server is for the owner alone.** `GUESTS` holds the owner's address and no other. It can
  go online like that, to be tried.
- **What is built stays.** Signing in, the first screen and both limits are needed either way. The limits now guard
  against a fault or a leak, not against people using what they paid for.
- **A key of your own stays free** (D47), and still wins over the server (D49).
- **Force is not touched** (D37). Nothing in it sells or mentions paying.
- **Not decided: how people pay, and the price.** What the stores allow, what an ask may cost and a pick are in
  [`plans/engine-paying.md`](plans/engine-paying.md). Nothing of it is built. **How they pay is decided in D53.**

### D53 — Asks are sold in the App Store: by the month, and in packs
The owner's call (27 Dec 2026), asked where to sell first: *"iPhone first: it also works on Android with the same
sign-in, but Android-only people need their own key for now."* Asked how people pay, they ticked two of the choices:
*"Monthly subscription in the store: one price, a set number of asks a month"* and *"Packs of asks in the store: these
run down on their own, because opening the app uses one."* **Carries D52 on.**

- **Read as: sell both, side by side.** That reading is ours. Someone who never wants a subscription buys a pack.
  Someone whose month has run out early adds one.
- **Only Force Engine on the iPhone sells.** Android shows what is left and says where more is sold. It has no way to pay,
  so it needs no library of Google's.
- **What was bought belongs to the sign-in,** not to the phone. The same address on an Android phone has the same asks.
- **The server decides who has paid, by asking Apple.** The phone passes on the purchase's number and shows what the server
  answers. It is never believed on its own.
- **The owner is let in free,** by a list in the server's settings. Everyone else needs asks.
- **Force never asks anyone to pay.** Selling is one screen, opened by a tap in Force Engine's Settings. With no asks left
  the record's own sentence is shown, with a note, as at a limit.

Taken as the plain choice, not asked:

- **The month's asks are used first, then the pack's.** Asks left when a month ends are gone. A pack's never run out by date:
  Apple allows no end date on them.
- **A model that couldn't be reached costs nothing.** The ask is given back. It still counts toward the day's limit (D51).
- **The day's limit for one person holds for people who pay too.** The one for everybody counts free asks only, so a
  stranger's use can't shut out someone who has paid.
- **Deleting the account ends what is left of a pack,** and does not stop the subscription, which only Apple can. Both are
  said before the tap that does it.
- **The words of the paying screen.** Read them before anything is sold.

Not decided: the price, and how many asks a month and a pack bring. The first is set in the store and the others are
settings of the server, so none of them holds up the building. All are `0` until then, and with `0` nothing is offered.

---

## 1. Locked decisions

### D1 — The diagnosis we're fixing
**No feedback loop.** Habituation is its symptom, not its cause: you habituate fast to
a stimulus that carries no information. The gate said the same thing on day 1 and
day 40 regardless of anything you'd done. That's not accountability, it's a
screensaver with a checkbox.

Secondary, both real and both cheap to fix: the artifact was too large to internalise
(160 lines, 9 rules, 8 daily non-negotiables, 6 priority areas), and it was never
emotionally owned.

*Rejected as primary:* "wrong surface / not on my phone." Ubiquity is a multiplier.
It multiplies whatever the loop is worth. Shipping a broken loop to a second platform
breaks it in two places.

### D2 — The atomic unit is the **identity claim**
> **Changed by D25 (25 Dec 2026):** the unit is a habit on a daily checklist. Claims are parked.

Habits are not chores; they are **evidence for or against a claim you have made about
yourself.** The contract becomes a small set of claims, not a document.

**What makes a claim good: it names its own evidence, and it can be false.**

- ❌ *"I am someone who takes care of their body"* — unfalsifiable. Any day can absorb
  it. A claim that can't be broken can't be kept.
- ❌ *"I train four times a week"* — a habit in an identity costume. Snaps the first
  week you get sick.
- ✅ *"I am someone who trains when I don't feel like it"* — today either contained a
  moment where you didn't want to and went anyway, or it didn't. You know which. So
  does the app.

*Rejected:* sharding the contract into lines (v1 with extra steps); a straight habit
tracker (every app on the store); promise/settle as the base unit (too transactional
to carry identity — but we steal **kept/broken** from it as the day's verdict).

### D3 — Evidence is **produced**, not asserted
> **Changed by D25:** the evidence is a tick. Spoken testimony is parked.

- **Floor: spoken testimony.** One sentence in your own words naming what actually
  happened. Voice-first (typing available when in public). Speaking it aloud puts it
  back through your own ears — that is the mechanism, not the input method.
- **Numbers come from the source.** Tempo (workout MCP) is already wired up: sessions,
  sets, PRs, volume. Force should never ask whether you trained. It should already
  know, and open with the consequence.
- **AI challenges, never grades.** An AI that scores you becomes an opponent you game
  or resent, and you can lie to it for free. But it may push once:
  *"That's the fourth day running you've written 'went gym' and nothing else. That's
  not a record, that's a signature."*

*Disqualified: the checkbox.* It is literally v1. A box can be ticked while your mind
is elsewhere — that's the entire problem.

### D4 — One primary claim + up to two background; 28-day pursuit
> **Changed by D25:** no limit on the number of habits and no 28-day pursuit.

**Selection rule — the no-external-enforcer test.** Force only covers life areas that
nothing else enforces.

| Domain | Enforcer if you go quiet |
|---|---|
| Studies | deadlines, grades, uni |
| Contract work / business | clients, invoices, people waiting |
| DSEC | meetings, other humans, a calendar |
| **Health** | **nobody** |
| **Job hunt / PR** | **nobody, ever** |
| **Relationships** | **nobody — and it decays silently** |

Burying the two things that need defending inside six that don't is how they got lost
in v1. Once you strip out what enforces itself, the list *produces* three claims — one
primary, two background. Not a restriction; an output.

**Primary is chosen by what your mind is most willing to quietly drop** — not by what
matters most.

**Change rules — revise freely, retire with a receipt.**
- The **sentence** is editable any time, zero friction. Rewording until it's true *is*
  the work; you'll rewrite a claim five times before it fits.
- The **pursuit** is locked for **28 days**. Exiting costs one spoken receipt: what the
  evidence showed and why you're stopping. It goes into your record permanently — not
  as punishment, but because a log of what you've abandoned and why is the most useful
  document about you that could exist.

*Rejected:* "locked 28 days but changeable any time" (those cancel out — a lock with
an any-time exit is a suggestion); a hard 30-day lock with no exit (teaches you the app
doesn't listen, and you route around it by not opening it — exactly how v1 ended).

### D5 — Two beats a day, exactly one of them a gate
> **Changed by D27:** you choose when it takes over. The default is at most twice a day.

**Morning — ~10 seconds, no lock.** Not a habit list. One line: your claim, and the
single thing today that would count as evidence for it. One tap to adjust. A briefing,
not a trial. (This is where implementation intentions live — and it's what makes the
evening beat measurable, since "did I do what I said" requires that you said something.)

**Evening — 60–90 seconds. This is the wall.** Your claim, what you committed to this
morning, and you speak what actually happened. Tempo has pre-filled the numbers. The
day settles as **kept / partial / broken**.

**Three hard rules:**
1. **One gate per day, exactly one.** v1 ran 6–9 gates a day in week one — that is the
   direct cause of "I scrolled through without reading." Scarcity is what makes a gate
   mean anything.
2. **"I didn't" is a complete, valid, closeable answer.** If the only exit is success,
   you'll lie or you'll stop opening it — and v1 shows which one you pick. A day that
   closes as *broken*, spoken honestly, is worth more than a day that closes as *kept*.
3. **The evening beat is day-close-based, not clock-based.** Shifts are chaos; some
   nights are 1am. It fires when you close the day, whenever that is. If you never
   close it, the next morning opens with *"yesterday never settled — what happened?"*
   One unsettled day is a question. Two in a row changes the app's behaviour toward you.

### D6 — The gate's form is **adaptive**: one prompt by default, conversation when earned
Most nights: one question, you speak, it closes. ~30 seconds.

It opens into a real conversation only when the data earns it:
- the day settled as **broken**
- the testimony was **vague** (*"went gym"* and nothing else)
- **Tempo contradicts you** — you said you trained, there's no session
- it's your **second consecutive miss**
- the **28-day review** is due

Every one of those is a moment where a human who cared about you would say something.
On every other night it shuts up and gets out of the way — which is what buys it the
right to not shut up on those five.

**Why not a conversation every night:** four turns at 11pm becomes a chore by night
twelve, and worse, it becomes *predictable* — you'd learn its questions and pre-load
your answers on the walk home. That's v1's scroll-and-tick with extra steps.
**Why not a fixed ritual:** three identical fields every night *is* v1's structure with
better labels.
**The property that matters:** you cannot predict what tonight costs you. Fixed
intensity trains you to it no matter how high you set it.

### D7 — The escape hatch: **"Not tonight"**, and the day logs as `unsettled`
There is no close button. There is a button that says *Not tonight*.
**The exit must be a statement, not a dismissal.**

A day ends in one of three states:

| State | Meaning |
|---|---|
| `kept` | you did it, evidenced |
| `broken` | you engaged and failed, spoken |
| `unsettled` | you didn't answer |

**`unsettled` is not `broken`.** Broken means you showed up and lost. Unsettled means you
didn't show up. Conflating them corrupts the record — and unsettled is the *more*
diagnostic signal, because a run of unsettled days is **the app dying**, and that's the
one thing v1 could never see about itself. It just stopped, and nobody noticed for 25
days until someone read a log file.

Rules:
1. **One tap. No confirm dialog, no guilt copy, no "are you sure".** It closes instantly.
   The moment quitting the night gets expensive, you quit the app instead.
2. Never-miss-twice applies to `unsettled` too. One is noise, zero guilt. Two consecutive
   changes the app's behaviour.
3. **What returns the next morning is not the same gate.** Re-showing last night's
   question builds a nag. It asks one smaller, different thing — *"Yesterday didn't
   settle. Bad day, or busy day?"* Two taps. Those two answers deserve completely
   different responses and it's the only distinction that matters.
4. **Never hard-lock the machine.** v1's `windowShouldClose` returning `false` is
   precisely what got the app deleted. A gate blocking a machine you earn money on is a
   hostage situation with your income attached. The gate owns its own window and nothing
   else.

> v1's `App.swift:30` carries the comment `// the "no escape" rule`. It produced exactly
> one outcome: total escape. An easy exit makes the app *more* effective, because the
> alternative to a cheap exit is never compliance — it's uninstallation.

### D8 — Lifecycle law: gate state is derived from persisted wall-clock facts, **never** from process memory

**The v1 bug, diagnosed.** `AcknowledgementGate.swift:31`:
```swift
case .everyLaunch, .onLogin:
    return sessionAcknowledged     // a per-process Bool
```
In those two modes the gate depends *only* on a boolean scoped to the process lifetime.
So: Force is running in the background → you acknowledge → `sessionAcknowledged = true` →
launchd fires `open Force.app` → `SingleInstance` hands off to the live process instead of
starting a new one → `didBecomeActive` → `recomputeGate()` → the Bool is *still true* →
**the gate never re-locks for as long as that process lives.** Sleep/wake, days passing,
nothing recovers it. A `Bool` has no clock.

The 30s `Timer` at `Store.swift:50` papers over `daily`/`hourly` but cannot help here —
there is no wall-clock fact to re-derive from. (The `flock`-based single-instance lock is
fine; the kernel releases it on process death. That part wasn't the problem.)

**Requirements for v2:**
- The **logical day** is the unit, with a configurable boundary — **default 4am, not
  midnight.** A 12:30am evening beat belongs to *that* day, not the next one. Shifts are
  chaos; the clock must match the life.
- Every beat's state is persisted and re-derived from timestamps. No process-scoped
  booleans anywhere in gate logic.
- Recompute on **all** of: launch, `didBecomeActive`, `NSWorkspace.didWakeNotification`,
  `NSCalendarDayChangedNotification`, `significantTimeChangeNotification`, plus a coarse
  timer as backstop. v1 observed *none* of the middle three.
- Recomputation is **idempotent** — running it a hundred times equals running it once.
- Must survive: wake from sleep (not just cold boot), restart mid-day after the morning
  beat, and the app sitting in the background for days without ever quitting.

### D9 — Onboarding: commit on night one, sharpen on day seven
**Structure of C, ceremony of B.** Nothing is labelled "provisional" in the UI — night one
is a real commitment with a real ritual, because the *felt* sense of "this is what I'm
sticking to" is load-bearing and a placeholder can't produce it.

- **Night 1** — you yap (voice or writing). The AI proposes 2–3 candidate claims. You pick
  one, edit it until it sounds like you, and commit. The 28-day clock starts here.
- **Day 7** — the first scheduled review. You've now got a week of real evidence, including
  at least one bad day. The AI shows you what actually happened and you *sharpen the
  wording*. You cannot retire at day 7 — only rewrite. (D4 already permits rewording any
  time; day 7 is just the first time the app makes you look.)
- **Day 28** — first retirement window. Receipt rule applies.

**Why not commit-and-never-review:** every claim written on day one is written by the
wrong person. Day-one you is maximally motivated and has just spent twenty minutes
thinking about who they want to be; tired-you on day nineteen has to live with the
sentence. Those two people don't know each other. v1's contract is the artifact of
day-one you and none of it survived contact with tired-you.
**Why not observe-first-with-no-claim:** a week with nothing to defend is a week with
nothing to do, in the exact window the research says decides retention.

**Two mechanics locked regardless:**

1. **Every proposed claim is shown with the quote it came from.**
   > **"I am someone who trains when I don't feel like it."**
   > *from what you said: "the days I actually go are the days I almost didn't"*

   The attribution is the mechanic, not decoration. It's the proof the sentence came out
   of your mouth rather than the model's — and that's what makes it yours. **If the AI
   can't cite you, it doesn't get to propose it.**
2. **v1's contract is onboarding input.** 160 lines of you already exist in
   `force-old`. The first session reads it and brings it as material. Don't start from
   zero when you've already written the thing.

### D10 — The name is **Force**
"Acknowledgement Force" is a description, not a name. Force is short, memorable, and
carries the idea.

**Reframe that resolves the tension with the product we designed:** Force is not what the
app applies to you — the app refuses to coerce. **Force is what you apply to your own
life.** The app is the thing that keeps the record honest. This reading is also a better
brand than the original.

### D11 — No persona. A voice, a register, and nothing to fanboy
**No character, no celebrity mentor.** Rejected because:
1. A character is something you *enjoy* — fun for two weeks, then it's a bit, and the day
   it stops being funny you stop opening the app.
2. Borrowed authority. Hormozi has never seen your record.
3. **It dilutes the only real advantage.** The most powerful thing Force can say is
   *"third tired session this week, and you slept past midnight before all three."* Nobody
   else on earth can say that. Dressing it in a podcast voice makes it sound like content
   — and you already ignore content. **Character comes from what it knows, not how it
   talks.**
4. A permanently-intense voice is a permanently-uninformative one. Always-loud equals
   always-silent.

*Also rejected:* "speaks as your future self" — that's the trait-affirmation the research
doc says failed to replicate, with a microphone.

**What you get instead — voice selection, 4 options, chosen for *stance* not demographics**
(warm / flat / dry / hard; gender and accent fall out rather than drive). Open question
worth prototyping: **voice choice and register dial may be the same control** — you pick a
voice and the voice *is* the register, so you hear what you're signing up for instead of
reading an adjective.

- **ElevenLabs is fine, pipelined.** Naively it's two network hops before you hear
  anything. But you speak for ~30s, and that's 30s of headroom: draft + synthesise while
  the user is still talking, ready the instant they stop.
- **On-device fallback is mandatory.** Offline or API down, the day still settles and
  something still gets said. The gate never depends on a network call.
- **The voice is always interruptible.** One tap kills it mid-sentence. A voice you can't
  stop becomes a voice you dread, and dread is how apps get deleted at 1am.

### D12 — Escalation: nothing, then a question, then a trial
| Event | Response |
|---|---|
| **1st miss** (`broken` or `unsettled`) | **Nothing. Genuinely nothing.** No colour change, no "streak broken", no gentle reminder. Silence. |
| **2nd consecutive** | The gate opens into conversation — and asks about the *pattern*, not the day. (Already a D6 trigger; no new machinery.) |
| **3rd consecutive** | **The claim goes on trial.** *"Three in a row. Is this claim wrong, or is this week wrong?"* Miscalibrated → rewrite the wording (always free). Hostile week → name it, and the app backs off instead of pushing. |
| **Strict mode** | **Never auto-offered.** Suggesting it right after you fail reads as punishment and you'll feel handled. It lives in settings, is mentioned once at onboarding, and is never brought up again. You go looking for it on a *good* day. |

**Why nothing on the first miss:** if one bad day produces any visible reaction, you learn
the app is watching for failure — and then the cheapest way to avoid the reaction is to
stop opening it. That is precisely the behaviour that killed v1.

### D13 — Platform: **Flutter** (decided by spike, against the initial recommendation)
> **Superseded by D26:** native Swift and Kotlin.


> **RESOLVED 2026-08-04.** The spike overturned the Tauri recommendation on its own
> evidence. See the results table and the Android build log below.

**Why Flutter won:**
1. **Cold start 208 ms vs Tauri's 458 ms** — and it *matched native SwiftUI* (212 ms) with
   half the variance and the lowest memory of the three.
2. **The quality worry was false.** Fraunces renders indistinguishably from native. That
   was the main argument against shipping your own renderer; it's dead.
3. **Android built first try, zero source changes.** Tauri needed three fixes for the same
   screen: a `#[cfg(desktop)]` guard (`set_always_on_top` does not exist on Android), a
   Gradle/JDK version conflict (generates Gradle 8.14.3, which rejects the Java 25 that
   Android Studio ships), and then a `buildSrc` Kotlin failure when Gradle was bumped.
   Three toolchain blockers on a screen with **one** window API call.

**What it costs, stated honestly:** the design system now lives in two places — Dart for
the app, React for the Vercel landing page and dashboard. That was Tauri's single best
argument and it was real. But it's a tax paid once at the design-token level, versus
Tauri charging a platform-divergence tax forever *and* a 2.2× slower launch on the one
screen faced every night.

*(Original framing, kept for the record:)*
Target set is **macOS → Windows → Android** (the user has a Mac and an Android phone; no
iPhone; Windows is the market). That set rules Swift out as the cross-platform answer —
iOS-is-nearly-free is worth nothing to someone without an iPhone.

**Three-way spike before committing.** Same screen, three stacks, side by side on the
user's own Mac, judged by feel:

| | Renderer | Reaches | Cost |
|---|---|---|---|
| **SwiftUI** (`force-old`) | native AppKit/Metal | macOS only | the quality **benchmark**, not a contender |
| **Tauri v2 + React** | OS webview | Mac / Win / Linux / Android | engine differs per platform → look & motion diverge |
| **Flutter** | ships its own renderer | Mac / Win / Android / iOS | identical everywhere; Dart; no sharing with the Next.js web |

**Tauri is not Electron** — this was a live misconception and it's settled:

| | Electron | Tauri |
|---|---|---|
| Renderer | **bundles Chromium** | **uses the OS webview** |
| Backend | bundled Node.js | Rust, native binary |
| macOS engine | Chromium (in your app) | **WKWebView — same engine as Safari**, already in the OS |
| Windows engine | Chromium (in your app) | WebView2 — Chromium-based but *system-installed and shared* |
| Hello-world bundle | ~120–150 MB | **~5–10 MB** |

Tauri's real cost is **not** bloat — it's that each platform renders through a *different*
engine, so Mac / Windows / Android diverge in look and motion. That's precisely what
Flutter's own-renderer approach solves, and precisely what the spike exists to measure.

#### Spike results — macOS (2026-08-04). Full detail in `spikes/RESULTS.md`.

| | SwiftUI | Tauri v2 | Flutter |
|---|---|---|---|
| **Cold start → first paint** (median of 5) | 212 ms | **458 ms** | **208 ms** |
| spread | 174–318 | 418–470 | **196–223** |
| idle RSS | 103–107 MB | 111 MB | **99 MB** |
| bundle | **1.7 MB** | 10 MB | 36 MB |
| LOC, same screen | **799** | 881 | 944 |

**Three findings, two of which contradict the reasoning that produced D13's recommendation:**

1. **Flutter matched native and beat it on consistency** — 208 ms vs 212 ms, half the
   variance, *and* the lowest memory of the three. The expected penalty for shipping its
   own renderer did not appear.
2. **Tauri is 2.2× slower to first paint.** For a product whose whole job is to appear at
   11pm and be faced, this is the most relevant number in the table.
3. **The serif-rendering worry was unfounded.** All three render Fraunces cleanly and
   near-identically. That was the main qualitative risk cited against Flutter; it's dead.

**The Electron fear was misdirected but not baseless** — Tauri's webview costs ~8 MB more
memory than native, not 200 MB. Bloat was never the problem. *Latency* is.

**Still open:** sustained animation under load (the 40-bar meter exists in all three but
needs a human watching it, not a number), Windows (needs CI), and **Android — the actual
tiebreaker**, since that's where Flutter carries its own renderer and Tauri inherits
Android System WebView.

### D14 — Web dashboard: read the record, not settle the day
| Web (Vercel) | Native app |
|---|---|
| Landing page | **The evening gate — only ever here** |
| Progress, statistics, analysis | The morning beat |
| Reading the full record | Voice capture |
| *Some* claim edits — **wording, never commitments** | |
| Account & billing | |

**Why the gate can never live on the web:** if you can settle your day in a browser tab,
the gate loses scarcity, and you'd settle days half-watching something else. That is
reflex-ticking with extra steps — v1's death reproduced faithfully in a new medium.

### D15 — Phase discipline
**Now (experiment phase): functionality only.** Prove the loop works and the stack feels
right. The spike deliberately reuses v1's existing monochrome theme and fonts so the
comparison is about the *stack*, not the design.

**Later (product phase):** the full design pass — palette, motion, identity, polish. Do
not let theming leak into the experiment phase; do not let the experiment's throwaway
styling survive into the product.

---

## 1b. Hard constraints (non-negotiable, stated by the user)

- **UI quality is a primary requirement, not a finish.** This is a product judged by
  whether it *feels* right; a correct app that feels cheap is a dead app.
- **Speed is a primary requirement.** Every beat must feel instant.
- **Cloud sync + restore.** State lives on a server, not only on the device.
- **Hosting is Vercel.** Any web surface or server component deploys there.

> ⚠️ **Tension to resolve at architecture time:** speed vs. LLM. If a model call sits in
> the critical path of the nightly gate, the gate is only ever as fast as the network.
> Any design where you wait on a spinner before you can speak is disqualified. Likely
> shape: local-first writes, model responses stream in *after* the day is already
> settled, and the day settles with or without the model. Same question applies to
> speech-to-text (on-device vs. cloud).

---

## 2. Architecture: two surfaces

**The Loop** — morning/evening, rhythmic, automatic, low-effort. Claims and evidence.

**The Counsel** — on demand, conversational, for when you're stuck.
*"I have two things and I don't know which to defend this week."*

The Counsel is only worth anything **because the Loop feeds it.** Any chatbot can debate
two options with you. Only Force can say *"you've claimed this for nineteen days and
defended it four times — the question isn't which to prioritise, it's whether you're
going to keep saying that sentence out loud."* The Loop is what makes the Counsel
unfakeable.

### The north star (acceptance test)
> *"You should not be the one helping me organise my thoughts. Force should be."*

**Concretely: this grilling session should be a Counsel session.** Same structure — it
interrogates, you answer, it converges, and something gets decided and written down.

**Scope boundary.** Force does not answer *"what should I do at 2pm."* You have a
calendar and a todo list; any app that tries to own your task list becomes a task list.
Force answers **"which part of me am I defending this month, and is that still the right
one."** Choosing your primary claim *is* the prioritisation act. Everything below it is
downstream — you already know what to do once you know who you're being.

---

## 3. Principles (violate these and we rebuild v1)

1. **Scarcity over ubiquity.** One gate a day. More surfaces multiply the loop's value;
   they don't create it.
2. **Unpredictability defeats habituation.** If the gate is identical every night, you
   will learn to sleep through it.
3. **The AI may only say things that are impossible without your record.** Generic
   encouragement — *"that's okay, just make sure to..."* — is the canned mantra again,
   now with audio. You'd habituate to it faster than to the contract. **Silence is a
   valid output.**
4. **Failure must be a first-class, closeable state.** The bad night is the product.
5. **The user authors; the AI proposes.** It may never hand you your identity. It offers
   candidates *built from phrases you actually said*; you pick one and edit it until it
   sounds like you. If the machine wrote it, you didn't author it.
6. **Never miss twice.** One miss is noise, zero guilt. Two consecutive misses is when
   the app changes.

---

## 4. Open questions

```
✓ 1–8  diagnosis · atomic unit · evidence · claims · rhythm · gate form · escape hatch · lifecycle
✓ 9.  Onboarding — commit night one, sharpen day seven
✓ 10. No persona; voice selection; name is Force
✓ 11. Escalation — nothing / question / trial
✓ 12. Platform & stack — Flutter (D13)
✓ 13. v1 scope — Counsel is in (D22)
✓ 14. Palette — Ash (D19); motion (D20)
✓ 15. Rewrite vs evolve — full rewrite; force-old is reference only
```

**All numbered questions are closed.** What remains open is listed below, and none of it
blocks starting work.

### Still open — decide when reached
| | Default if unspecified |
|---|---|
| **The onboarding questions themselves** | not written; draft four and react to them |
| **Where the per-claim illustration appears** | record and reviews, *not* the morning beat — ten seconds is no time to look at a picture |
| **Sign-in in v1** | local-first, no account; sync arrives with the backend |
| **What happens to voice recordings** | transcribe on device where possible, keep the text, **discard the audio**. The record is words, not recordings. Affects onboarding copy, because users must be told |
| Backend / database | Supabase again — v1's schema already worked |
| Speech-to-text | platform-native first, cloud later; must degrade offline |
| LLM for challenges and the Counsel | Claude; model chosen at build time |
| TTS voices | four chosen for stance; prototype whether it is the same control as the register dial |
| Hosting costs / who pays | open source, self-host free, hosted backend optional |
| MCP carry-forward | yes eventually — it fits the suite plan |
| Travel / timezones | 4am boundary in device-local time; revisit if it bites |

### Genuinely undecided, not merely unscheduled
- **Does the app reject a bad claim?** D2 defines what makes one good — it names its own
  evidence and can be false. It was never decided whether the app *enforces* that. If
  someone writes *"I am someone who is happy"*, does it accept, push back once, or refuse?
  *Leaning: push back once, then accept.* Refusing grades you before you have started.
- **What strict mode actually does.** D18 proved what the OS permits. It was never decided
  what Force *does* with that — interrupt on a schedule, or block chosen apps until the day
  is settled. Those are different products. The Kotlin work in `force-old/android` was built
  for the second one.

### On the palette (raised mid-session)
The current system is **strictly monochrome** — `Theme.swift:69` maps `accent`, `info`
and `sale` all to `ink`. The instinct that "the colours don't portray Force" is literally
correct: **there are no colours.** Zero chroma, by design ("Digital Curator").

Two reasons not to touch it yet, and one reason it must change:

- **The brief doesn't exist yet.** Two hours ago Force was about coercion —
  `App.swift:30` says *"the no escape rule"*, and the product is named *Acknowledgement
  Force*. Today we designed its opposite: it cannot lock you out, *Not tonight* is one
  tap, failure is a first-class state, and its power comes from knowing your record
  rather than from blocking your screen. Choosing "stronger" colours this morning would
  have meant portraying **force** harder — the exact thing we just removed.
- **The name is upstream of the palette** and is now genuinely in question — resolved by D10 (the name is Force) and D19 (the palette is Ash).
- **But it must change, for a functional reason:** v2 has three day-states
  (`kept` / `broken` / `unsettled`) and the current palette can express exactly one.
  A monochrome system where `accent == ink` physically cannot render the record.

---

## 5. Parked ideas (not rejected, not scheduled)

- **Persona debate** — stand up two arguers for two options and watch which one you
  flinch at. The point isn't that the AI decides; it's that hearing a case made for the
  option you *weren't* going to pick exposes what you already wanted. Lives in the
  Counsel.
- **Interruption mode (opt-in escalation).** Not the base rhythm — an tier you unlock
  after repeated breaks, which interrupts during the day. Matches the research doc's
  escalate-on-second-miss guidance.
- **Voice output on the evening beat only.** Voice in the morning is a podcast you'll
  mute. Subject to Principle 3.
- **Register dial** — one setting at onboarding for how blunt the AI is by default,
  locked for the 28 days. But *mode* (encourage / plan / challenge) is picked by the app
  from your readiness state, not your preference. Rationale: you'll pick "harsh" in week
  one when you're motivated, and harsh is exactly what makes you close the laptop on the
  1am night after a bad week — which is the moment that decides everything. You set the
  accent; it picks what to say.
- ~~**Celebrity mentor personas** (Hormozi et al.)~~ — raised in the opening brief,
  **rejected by D11.** Kept here only so nobody re-proposes it.
- **Contract → claim migration.** The AI reviews your existing v1 contract and proposes
  claims from it, rather than starting from nothing.

---

## 5b. Deferred — things we agreed to do LATER (do not lose these)

> The user asked explicitly for this list: *"please keep note about all of these things
> because I'll probably forget about what we need to do down the line."*

### D18 — Strict mode: what the OS actually permits
Tested, not read. Full evidence in `spikes/strict-mode/FINDINGS.md` (25 screenshots + event log).

**Headline: Flutter changes nothing about the walls or the escapes.** Everything possible
natively is still possible. The cost is that **100% of strict mode is platform code — zero
lines are possible in Dart.** The gate's *UI* stays Flutter, running on a second engine.

**The wall remembered from v1 — "my window can't get above a full-screen app" — was not a
wall. It was the wrong window.** Six attempts to fix `MainFlutterWindow`
(`canJoinAllSpaces`, `fullScreenAuxiliary`, `stationary`, level 3 and 1000,
`orderFrontRegardless`) all reported `isOnActiveSpace: false`. A hand-written AppKit app
with identical flags overlaid instantly — so it was Flutter's main window, not macOS.

| Capability | macOS | Android | iOS |
|---|---|---|---|
| Raise itself unprompted | ✅ ~5 lines Swift *(fails while screen is locked)* | ✅ overlay | ❌ **impossible, no API** |
| Cover a full-screen app | ✅ **only via a separate `NSPanel`** | ✅ *(except over Settings)* | ❌ |
| Refuse to close / quit | ✅ both — **but `kill -TERM` always wins** | n/a | ❌ |
| Launch itself on a schedule | ✅ LaunchAgent — **requires sandbox off** | ✅ `BOOT_COMPLETED` + FGS | ❌ |
| Wake-from-sleep events → Dart | ✅ `screensDidWake` verified end-to-end | n/a | n/a |

**Two decisions this forces:**

1. **The gate must be a second `NSPanel`, not the main window.** Borderless
   `.nonactivatingPanel` at `.screenSaver` level with
   `[.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]`, hosting a `FlutterViewController`
   on a second `FlutterEngine` (`@pragma('vm:entry-point') gateMain`). ~35 lines. It covers
   another app's full-screen Space **without stealing focus or switching Spaces** — which
   hands D7 "insistent but always escapable" for free.
2. **Strict mode takes Force off the Mac App Store.** LaunchAgent needs the sandbox off →
   Developer ID + notarization + a self-hosted updater. *A distribution decision hiding
   inside a settings toggle.* **UNRESOLVED — needs a call.**

**Confirmations and honest gaps:**
- **D8 is impossible in Dart.** `AppLifecycleState` fired for activation but **never** for
  sleep/wake. The ~35 lines of `NSWorkspace` observers are mandatory, not optional.
- **`kill -TERM` kills it instantly** — Force Quit and Activity Monitor can never be blocked.
  That is the OS boundary, and it is exactly the escape hatch D7 requires.
- **Android has a hole:** over the **Settings** app the OS force-hides the overlay
  (`mForceHideNonSystemOverlayWindow`). Any app calling `setHideOverlayWindows(true)` escapes
  the gate. Fine under D7 — but *"you can't get past it"* would be a lie.
- **Android code split: ~165 Kotlin + ~35 XML vs ~50 Dart.** Dart owns the pixels and nothing
  else. When the gate appears, whether it may, staying alive, surviving reboot — all Kotlin.
- **iOS cannot force itself to the foreground. No API, no entitlement, no workaround.**
  `FamilyControls` failed at runtime (`NSCocoaErrorDomain 4099`) — needs the Apple-gated
  `com.apple.developer.family-controls`. And shield UI is a **SwiftUI app extension**, so
  **Flutter can never render one.** iOS strict mode = notifications only.
- **Not tested, stated plainly:** real `didWakeNotification` (needs sudo); physical Android
  hardware; OEM battery-killer behaviour; Play policy on `SYSTEM_ALERT_WINDOW` / specialUse.

### D16 — Illustration language: **engraving line art, knocked out, recoloured**
Chosen from four generated directions (`spikes/illustration/`). Abstract and cinematic were
rejected — *"the abstract one didn't make sense to me"*, *"cinematic is just a street with a
kid in it"*. Risograph read as a generic agency poster.

**Why engraving wins:** it's the most workable and the most dynamic. The subject can be
knocked out to transparency and recoloured onto any ground, so it inherits the palette
instead of dictating one. It also carries forward from v1, which used sketchy hand-drawn
marks — so the product keeps a thread of its own history.

**Proven, not assumed** — `spikes/illustration/proof-recolour.png` shows the same three
engravings on dark, paper, and deep-teal grounds. Knockout uses luminance as alpha so the
cross-hatching keeps its anti-aliased edges rather than collapsing to jagged 1-bit lines.

> **Prompting rule discovered the hard way:** the prompt must explicitly forbid *paper
> texture, vignette, border, frame and drop shadow*, or the image knocks out as a visible
> rectangle. The `dir3-engraving` tile in the proof sheet shows exactly this failure.

**Where illustration goes, and where it must never go:**
- **Per-claim image** — generated once at commit, regenerated every 28 days from the user's
  own sentence and yap. This is the "visualise it" mechanism from the opening brief. Because
  it's rare and always changing, it can't become wallpaper.
- **Record, reviews, onboarding** — the sit-down-and-read surfaces.
- **Never the evening gate.** That screen is the claim, the voice, and what happened.
  Decoration there is the app patting you on the head at the moment it should be taking you
  seriously — the Calm/Headspace failure mode.

**Principle it produces:** *what repeats must be abstract or absent; what is rare can be
vivid.* Straight out of how v1 died — repetition kills anything.

**Generation provider** — full pricing research in `spikes/illustration/COSTS.md` (live
pricing, 2026-08-04; goes stale fast).

| Option | $/image | $/1000 users/yr | Note |
|---|---|---|---|
| **Recraft V3 Vector** | $0.08 | $1,040 | **Ships a literal `Engraving` style and returns true SVG.** Spike before committing. |
| **Ideogram 3.0 Turbo** `generate-transparent` | $0.04 | $520 | Only provider with native-alpha *generation*. `style_code` = persistent style ID. |
| **FLUX.1 [schnell]** via Together | $0.0027 | $39 | 15× cheaper, Apache-2.0, no style ID, DIY knockout |

- **Recraft is the one to test.** True SVG means no knockout step, recolour via
  `currentColor`, infinite scale. Risk: fine cross-hatching is the worst case for vector —
  every hatch line becomes a path. Generate five, check path count and file size.
- **DIY knockout is not the weak option.** Because the subject is black line art on white,
  luminance thresholding is *more* reliable than a segmentation model, which eats thin hatch
  lines. Already proven — see `proof-recolour.png`.
- **Time bombs to avoid depending on:** `gpt-image-2` has **no transparency support**;
  `gpt-image-1-mini`/`1.5` (which do) **shut down 2026-12-01**; **Imagen 4 shuts down
  2026-08-17**; **no Gemini/Nano-Banana model has an alpha channel at all**.
- **Self-hosting is never worth it here.** At ~13 images/user/year, cold starts dominate; a
  13 GB checkpoint costs more in load time than the API call. Crossover vs a $0.04 API is
  ~20,500 users/yr. Only reason to go there is a **custom LoRA** (~$2 one-off) if
  off-the-shelf engraving styles fail the taste test.
- **Vercel is fine** — Fluid Compute gives 300s max duration on Hobby, not 10s. Watch the
  4.5 MB response cap: stream to Blob, don't return the PNG inline.

### D17 — Minimum legibility (hard requirement, not a preference)
Raised after the user could not comfortably read label text in the Flutter showcase **on a
large screen at close distance**.

| Element | Minimum |
|---|---|
| Any readable text | **15px** |
| Body / conversational text | **17px** |
| Uppercase tracked labels | **14px** + real letter-spacing |
| Text contrast | **4.5:1**, and no text below 0.7 opacity |
| OS text-size setting | respected (`MediaQuery.textScaler`), never hard-clamped |

**Why this binds harder here than in most apps:** Force is *designed* to be opened on the
user's worst nights, when they are tired and not sharp. Poor legibility isn't an edge case
for this product — it's the core case. A screen that's hard to read at 11pm is a screen that
gets closed. If a composition depends on tiny type, the composition changes, not the type.

### D19 — Palette: **Ash** (RESOLVED)
Chosen from three live directions in the motion lab (Ash / Slate & Brass / Plate).

| Token | Hex | Role |
|---|---|---|
| `bg` | `#101112` | ground |
| `bg2` | `#191B1D` | raised surface |
| `ink` | `#EDEAE4` | primary text |
| `ink2` | `#A8AEB3` | secondary text |
| `ink3` | `#7E858B` | tertiary text |
| `kept` | `#EDEAE4` | day kept |
| `broken` | `#8A7566` | day broken |
| `unsettled` | `#5A6066` | day unsettled (ring) |
| `accent` | `#B4553A` | **one use only — see D20** |
| `rule` | `#2B2F33` | hairlines |

**What it replaces and why it had to change.** v1's theme mapped `accent`, `info` and
`sale` all to `ink` (`Theme.swift:69`), so it physically could not render three day-states.
Two of its colours also *failed measurement*: `stone` `#60646A` at **3.07:1** against the
4.5:1 minimum, and `outline` at **1.72:1**, which made the `unsettled` ring nearly
invisible — hiding the exact state that signals the app is dying.

### D20 — Motion: four locked choices (RESOLVED)
| Moment | Choice | Spec |
|---|---|---|
| **Claim entrance** | **Ink Bloom** | whole sentence resolves out of blur at once, ~1.15s. **No stagger** — word-by-word was rejected as too slow by day twenty |
| **Emphasis** | **Italic + rule** | the falsifiable half of the claim in italic; an accent rule draws left-to-right ~0.72s, starting ~0.9s after the bloom settles |
| **Hold to speak** | **Layered ring** | three closed contours drawn back to front, each a **solid body of its own colour** (`broken`, `ink3`, `accent`). Depth from overlap and occlusion. **The radial gradient was explicitly rejected.** |
| **Settle** | **Fling** | real spring physics integrated per frame, interruptible, no CSS/`Curve` easing. Constants live in `spikes/flutter-showcase/lib/scenes/settle_scene.dart` — read them there, don't restate them |

**Where the accent goes, and it is almost nowhere:** the emphasis mark inside the claim,
on the half of the sentence that can actually be false. *"I am someone who trains"* is
unfalsifiable; *"when I don't feel like it"* is the half that can be broken, and therefore
the only half that can be kept. One spot of colour in the whole app, on the words the
product is about.

### D21 — Distribution: **GitHub + Developer ID, not the App Store** (RESOLVED)
Resolves the question D18 left open. Ships openly on GitHub for download, signed with
Developer ID and notarised, with Gatekeeper bypass instructions in the README — v1 already
distributed this way and its README is a good model. Strict mode requires the sandbox off,
which the App Store forbids; keeping the interruption feature that was the original point
of Force matters more than store presence.

### D22 — v1 scope includes the Counsel (RESOLVED)
> **Changed by D25 and D28:** the Counsel is parked, and all three platforms ship together.

Confirmed. Time is not the bottleneck; iteration quality is. The one ordering rule stands:
**macOS ships first and alone**, and nothing touches Windows or Android until 28 consecutive
days have been run on it personally.

### D23 — Copy voice (RESOLVED — and this corrects a rule stated too narrowly)
The sentence that was **rejected**:
> "Drop it now and you're not deprioritising a habit — you're retiring a claim four days
> early, without the receipt."

The rewrite that was **approved**:
> "You started this 19 days ago. You've gone on 11 of them. There are 9 days left. Stop now
> and you never find out if it would have stuck."

Same idea. The second one you can *see* — a number, a countdown, a thing that happens.

**"Short sentences" is NOT the principle. Plain words and something picturable is.** That
distinction was collapsed once and corrected. Length is allowed and sometimes wanted,
because more words on screen means more seconds spent, and more seconds means more time to
visualise. The limit is that **v1 died of *passive* length** — 160 lines scrolled past.
Length only helps where the reader chose to read.

| Surface | Length |
|---|---|
| The claim | one sentence, always |
| The evening gate | short by default, with an openable "more" |
| **What the user says** | **no limit, ever** — this is the mechanism |
| Day-7 and day-28 reviews | properly long; nothing is trying to get you out |
| The Counsel | long |

Say **stop**, **wrong for you**, **quit** — never *deprioritise*, *miscalibrated*,
*retire a claim*.

### D24 — Image generation provider: stay with what produced the approved samples
Native transparency was the main reason to prefer Ideogram, and it turned out to be
unnecessary — for black line art on white, luminance thresholding beats a segmentation
model, which eats thin hatch lines. At ~13 images/user/year the price gap between providers
is a few dollars. **One provider, one pipeline.** Revisit at thousands of users.
*Watch:* confirm the exact model ID at wiring time — Imagen 4 shut down 2026-08-17, and
that is a different model from the Gemini image model used for the samples.

> **Correction to D11's example.** The canonical line was *"you slept past midnight before
> all three."* **Force has no sleep data and should not ask for it.** The line only claims
> what it can prove from its own timestamps: **"you closed this app after 1am on all three
> of those nights."** Same insight, no health permissions, no tracking.

---

**Design & identity (product phase, after the loop works)**
- [ ] **Full palette rework.** Current system is monochrome (`Theme.swift:69` — `accent`,
      `info`, `sale` all map to `ink`). It physically cannot render `kept` / `broken` /
      `unsettled`. Must change — but only once the register of "Force" is settled.
- [ ] Visual identity for the renamed product (Force, not Acknowledgement Force):
      logo, landing page, app icon, `force.clupai.com`.
- [ ] Motion design pass — the settle animation is the emotional centre of the gate.

**Product features parked, not rejected**
- [ ] **Counsel surface** — on-demand conversation for when you're stuck.
- [ ] **Persona debate mode** — two arguers for two options; you watch which you flinch at.
- [ ] **Strict mode** — opt-in daytime interruption tier. Never auto-offered.
- [ ] **Android app-blocking** (the Kotlin `AccessibilityService` work in `force-old/android`)
      — genuinely the most interesting engineering in the old repo. It's an *escalation*
      feature; it returns once strict mode is real.
- [ ] **28-day review ritual** — needs its own design; it's the moment claims live or die.
- [ ] **Voice/register unification** — prototype whether picking a voice IS picking the
      register, rather than two separate settings.

**Integrations**
- [ ] **The suite.** The user is building several apps for themselves — **Tempo** (workout
      logging), **Recall** (screen recording / personal management), **Kiro** (time
      management), Force, and more. Long-term intent: **one API so they all talk to each
      other.** Force is arguably the natural hub, since it's the one asking "what did today
      actually contain" — and every other app in the suite already knows part of the answer.
      Treat this as a standing design constraint: **prefer reading facts from a sibling app
      over asking the user.** Tempo→Force is the first instance and proves the pattern.
- [ ] **Calendar.** Not "remind me at 6pm". The user's framing, which is the right one:
      *"look at the calendar and say — you seem to be free at this time, do it then. Sounds
      good, I'd commit to it."* Force proposes the gap it found; the user accepts. Never a
      fixed clock time that reality then invalidates over and over.
- [ ] **Accessibility.** Raised explicitly: the app should work for people who aren't in a
      sharp mental state — which, given it's designed to be faced on bad nights, is *most*
      users *some* of the time. Plain language, low reading load, nothing that punishes a
      slow response, and every action reachable without precision.
- [ ] **Tempo (workout MCP)** — already connected in this environment. Sessions, sets, PRs,
      volume. Force should never *ask* whether you trained.
      *(Note: no Tempo data has been read. Only the tool list and its one-line description
      were visible in the session — that is how the app was known about at all.)*
- [ ] MCP server from `force-old/mcp` — re-point at the v2 data model once it exists.
- [ ] Migration: read the v1 contract + `acknowledgements.log` as onboarding material.

**Platform / infra**
- [ ] **Full Xcode is required for Flutter macOS *and* for any future iOS work.** Only
      Command Line Tools are installed (`/Library/Developer/CommandLineTools`). Tauri and
      SwiftUI build fine on CLT; Flutter desktop does not. ~15 GB, App Store, needs the
      user's Apple ID — cannot be automated.
- [ ] Windows build (GitHub Actions — can't be built or felt from this Mac).
- [ ] Android build (needs Android SDK + JDK + NDK, ~5 GB, none currently installed;
      user's phone is Android so this is a real target, not hypothetical).
- [ ] Vercel: API, auth, sync endpoint, model calls, web dashboard, landing.
- [ ] Decide STT: on-device vs cloud. Must degrade to *something* offline (D11).
- [ ] The latency pipeline from §1b — draft + synthesise the response **while the user is
      still speaking**, so nothing waits on a spinner.

**Known traps to re-check before shipping**
- [ ] Every lifecycle case in **D8** — wake from sleep, restart mid-day, app alive in
      background for days, 4am boundary. This is what broke v1 and it broke silently.
- [ ] No process-scoped booleans anywhere in gate logic, ever.
- [ ] Verify nothing visible happens on a **first** miss. Not a colour, not a word.

---

## 6. Process agreement

Every feature gets shown individually, in **multiple approaches**, and is judged by
whether it *feels* right in use — not by whether the spec reads well. A feature the user
feels no pull toward is a feature that's dead in six weeks, like the last one.
