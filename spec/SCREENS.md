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
- **The goal (D48):** when there is one, 17 in `ink`, in the app and the takeover, on every day. It is the first
  thing in what scrolls, above the line of D32. It wraps, never cut. No label. None written: nothing there.
- **When Force can't cover the screen (D33):** phones, app only, under that line and scrolling with it. While a takeover switch is on
  (`first`, `every` or a set time) and the permission is off, one row, the whole of it the target: `Force can't
  cover the screen yet.` in `ink`, then `Turn it on` in `ink2`. It opens what the permission row in Settings
  opens. On the iPhone the words are `Force can't cover other apps yet.`
- **Row:** mark, name, time. The mark is a 22 circle: a 1.5 ring in `ink3` when open, filled `ink`
  with a `bg` tick when done. The name wraps, never cut. A done name goes `ink3`. Rows do not move
  when ticked. Time at the right edge, `ink2`, fixed-width digits, `07:00`.
  On the iPhone's largest text sizes the time goes under the name.
- **The why (D48):** when the habit has one, under its name, 15 in `ink2`, `ink3` once done, lined up with the
  name and part of the row's target. It wraps, never cut. Screen readers say it after the name. Reminders,
  the notification and the Lock Screen do not show it.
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
  carry on.`, or the goal when there is one (D48); iOS cuts it if it is too long. Buttons `Open the list` and `Not now`.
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

- Title `Your list`. Under it: `One habit a line. Add a time or days after @. Under a habit, > and why you do
  it. # and your goal, if you want one.` The first time, it goes on: `Start with a few, each tied to something you already do.` (D29)
- One plain text box, 17, `bg2`. Empty, it shows an example in `ink3`:

  ```
  # Hike the coast track in March
  Vitamins after breakfast
  Gym @ mon-fri 18:00
  > So my back stops hurting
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

## Force Engine

A second app on the phones (D43): what the engine says about your days ([ENGINE.md](ENGINE.md), On the
phones). Force's own screens above do not change and show none of this. Same colours, no dividers, same
sizes: its sentences are 17 or larger, notes 15 or larger, and all of it follows the system text size.
Portrait. Its name under the icon is `Force Engine`.

### Today

The one screen it opens on. Everything scrolls together.

- **Heading:** as on the list: the weekday, large and semibold, and under it the date in `ink2`. No count. The
  day is the record's `today`. With no record in hand it is by the usual start of day, 04:00, so in the small
  hours it is still the day Force is on.
- **The line**, under the heading, 20 in `ink`, wrapping, never cut:
  - a line is earned and a model is being asked: `Asking…` in `ink2`.
  - the model's words passed the check: the words. Under them, 15 in `ink3`, who said them: `Claude` or `GPT`.
  - the words are the record's own sentence: the sentence, and under it a note (below).
  - nothing is earned: `Nothing to say today.` in `ink2`, and no model is asked.
- **Two buttons side by side**, each half the width: `Last 7 days`, `Last 28 days`. Each opens the review.
- **The talk.** What was said so far, oldest first: what you wrote in `ink2`, what came back in `ink`, each
  wrapping. Under it a text box, 17, `bg2`, growing to five rows, showing `Ask about your days` in `ink3`
  while empty. Under the box one wide button, `Ask`. It does nothing while the box is empty. Tapped, your
  words join the talk, the box empties, and `Asking…` shows in `ink2` until the answer takes its place. An
  answer with no words is a note alone. The talk is gone when the app is closed. On the iPhone `Ask` also closes
  the keyboard, which would cover the answer, and so does pulling the page down.
- At the bottom, quiet text buttons: `What is sent`, `Settings`.

**The note**, 15 in `ink2`, under words that are not a model's. It starts `From your record.` under a line
or a review, and `No answer.` in a talk. Then why:

| The engine's `why` | Words |
|---|---|
| `no key` | `No key yet. Add one in Settings.` |
| `no key`, in a build with a server | `Sign in, or add a key, in Settings.` |
| `claude: auth` | `Claude: the key was refused.` |
| `pay` | `Claude: the account has no credit.` |
| `limit` | `Claude: too many requests just now.` |
| `down` | `Claude: couldn't be reached.` |
| `timeout` | `Claude: took too long.` |
| `bad` | `Claude: didn't take the request.` |
| `refused` | `Claude: wouldn't answer.` |
| `cut` | `Claude: ran out of room.` |
| `empty` | `Claude: sent back nothing.` |
| `check` and any word after it | `Claude: its words didn't pass the check.` |
| `server: out` | `You're signed out. Sign in again in Settings.` |
| `server: day` | `No more asks for now. There will be more by this time tomorrow.` |
| `server: pay` | `You have no asks left. See Settings.` |
| `server: down` | `Couldn't reach Force's server.` |
| `server: timeout` | `Force's server took too long.` |
| `server: bad` | `Force's server didn't take the request.` |

`gpt` reads `GPT`. Two models, two sentences, in the order they were asked: `From your record. Claude: took
too long. GPT: the key was refused.` Under a line or a review, when a key is saved or the person is signed in,
the note is followed by a quiet button, `Ask again`.

**When there is no list to read,** the heading stays, the line's place holds one of these in `ink`, and the
two buttons and the talk are not shown:

| | Words |
|---|---|
| Force has not saved a list | `Force has no list on this phone yet.` |
| Android: Force is not there, or will not hand its list over | `Couldn't find Force on this phone.` |
| the list can't be read | `Couldn't read your list.` |

### A review

- Title `Last 7 days` or `Last 28 days`, large and semibold. The phone's own way back closes it.
- The words, 17 in `ink`, as long as they are, with every line break kept. `Asking…` in `ink2` while a model
  is asked. Who said them, or the note and `Ask again`, under the words as on Today.
- No day to read in those days: `No days to read yet.` in `ink2`.
- It is about the list as it was when the button was tapped. With no list to read then, the review does
  not open, and Today says why.

### Settings

- Only in a build with a server (D49), first on the screen: title `Sign in`. Under it, in `ink2`: `Force's server
  asks Claude and GPT for you. You buy asks and need no key.` On Android: `Force's server asks Claude and GPT for you. You
  buy asks on an iPhone and need no key.` Then one wide button, `Sign in`, which opens Signing in. Signed in,
  the title stays, and under it are `Signed in` in `ink2` and two quiet buttons, `Sign out` and `Delete account`.
  - `Delete account` asks once more in its own place: it becomes `Delete it for good`, with `This takes your
    account off Force's server and signs out every phone. Your list stays on this phone.` in `ink2` over it. Leaving
    Settings puts it back. For someone who isn't let in free, more words follow in the same paragraph:
    - a month is running: `Your subscription goes on until you stop it with Apple.`
    - asks are left from packs: `The 40 asks left from packs are lost.` One: `The 1 ask left from packs is lost.`
    - how it stands is not known: `A subscription goes on until you stop it with Apple, and asks left from packs are lost.`
  - While either is under way its button reads `One moment…` and both do nothing. If it can't be done: `Couldn't reach Force's server.` in `ink2`, and
    the phone stays signed in. Leaving Settings takes the line away.
  - The server has answered an ask with `out`, and has not passed on a model's answer since: `Force's server signed
    this phone out.` in `ink2` and the button `Sign in`, in place of all of that. The person can sign in again from
    there without signing out first. It is known only while the app is open.
  - With a key saved as well, under `Signed in`: `Your own key is used while one is saved.` in `ink2`.
- `Asks` (D53), a title of its own under all of that, only while signed in, and not for someone the server lets in free. Not
  there until the server has said how it stands. All of it in `ink2`:
  - What is left, a line each: `63 asks left until 27 January.` while a month is running, and `40 asks left from packs.` when
    there are any. One is `1 ask left …`. With no month and nothing from packs: `You have no asks.`
  - The day is by the phone's own clock and time zone, written as under the weekday on Today: `27 January`. The year is not said.
  - `An ask is one question to Claude or GPT. Opening the app, a review and a talk each use one, and now and then more.`
  - iPhone: a quiet button, `Buy asks`, which opens Buying asks. With `sizes` both `0` it is not there. While a month is running,
    under it, `Manage subscription`, which opens Apple's own sheet.
  - Android: `More can be bought in Force Engine on an iPhone, with the same sign-in.`
  - If it can't be asked: `Couldn't reach Force's server.` in place of all of it, and a quiet button, `Try again`.
- Title `Keys`. Under it, in `ink2`: `Your own, from Anthropic or OpenAI. Kept on this phone, and never
  shown again.`
- `Claude key` and `GPT key`, a row each. No key saved: a box that hides what is typed, and `Save`. A key
  saved: `Saved` in `ink2`, and a quiet button `Remove`, which takes it off the phone in one tap. If it
  can't be kept: `Couldn't save that key.`, and the box keeps what was typed.
- `AI models`, as on the Mac (D42): two boxes to type in, `Claude` showing `claude-opus-5-6` while empty and
  `GPT` showing `gpt-6.3-astra`. Saved when the box is left or Settings closes. The box then shows what was
  saved, which is what was typed without spaces and other characters a name can't have. Under them, in
  `ink2`: `claude-opus-5-6 needs your Anthropic account to keep what it is sent for 30 days.
  claude-opus-5-5 does not.` In a build with a server, before that: `These go with a key of your own.`
- `What leaves this phone`. Under it, in `ink2`: `With a key saved, your habit names, the days each was
  ticked or left open, and what you write here go to Anthropic or OpenAI. Nothing else does.` Then a quiet
  button, `What is sent`. In a build with a server the words are: `Your habit names, the days each was ticked or
  left open, and what you write here. With a key of your own they go straight to Anthropic or OpenAI. Signed in,
  they go to Force's server, which passes them on to Anthropic or OpenAI and keeps none of them. With neither,
  nothing is sent.` On the iPhone, then: `If you buy asks, the server is told the number of the purchase and asks Apple about it.`
- iPhone: one wide button at the bottom, `Done`, closes it, as Force's own Settings does. On Android the
  phone's own Back closes it.

### Buying asks

iPhone only, in a build with a server (D53). Opened by `Buy asks` in Settings and by nothing else. The phone's own way back
closes it, and so does signing out.

- Title `Buy asks`. Under it, in `ink2`, what is left, as in Settings.
- `Every month`, a name in `ink`. Under it, in `ink2`: `100 asks each month for $4.99. It goes on until you stop it with Apple.
  Asks left when a month ends are gone.` Then one wide button, `Subscribe for $4.99 a month`. While a month is running the button is not
  there, and in its place is the quiet one, `Manage subscription`.
- `A pack`, the same way: `50 more asks, once, for $2.99. They are used after the month's and don't run out.` One wide button,
  `Buy 50 asks for $2.99`.
- A price is the store's own words for it, in the person's own money. A part whose size is `0`, or that the store doesn't sell, is
  not there. With neither: `Couldn't reach the App Store.` in `ink2` and a quiet button, `Try again`. While the store is asked: `One moment…`.
- Last, a quiet button, `Restore purchases`.

While something is under way its button reads `One moment…` and nothing on the screen can be tapped but the way back. Leaving
does not stop a purchase. When Force's server can't be reached the two parts are not there. In their place, in `ink2`:
`Couldn't reach Force's server.`, or the words below for something bought and not counted yet, and a quiet button, `Try again`.
Under the button that was tapped, in `ink2`, until the next tap on one of the three:

| | Words |
|---|---|
| counted | nothing: what is left, at the top, has gone up. VoiceOver is told it |
| the person closed Apple's sheet | nothing |
| Apple waits for someone's yes | `Apple is waiting for a yes. Your asks come once it has one.` |
| the App Store refused, or failed | `The App Store couldn't do that.` |
| bought, and the server can't be reached or won't answer now | `Bought. Force's server couldn't be reached, so your asks come the next time you open the app.` |
| bought, and Apple doesn't know the number yet | `Bought, but Apple hasn't told Force's server yet. Your asks come the next time you open the app.` |
| it belongs to another account | `That was bought with another sign-in. Sign in with that address to use it.` |
| it is over, or was paid back | `That purchase is over.` |
| this phone was signed out | `Sign in again to use what you bought.` |
| Restore found nothing to tell | `There was nothing to restore.` |

### Signing in

Only in a build with a server (D49, [SERVER.md](SERVER.md)). One screen in three steps, opened from Settings. The
phone's own way back leaves it from any step, and leaving forgets all of it.

**1. Before you sign in.** Title `Before you sign in`. Then, each a name in `ink` and its words in `ink2`:

- `What is sent`: `Your habit names, the days each was ticked or left open, and what you write to Force Engine. A
  habit's name can say something private, such as a medicine. Change it in Force first if you'd rather not send it.`
- `Where it goes`: `To Force's server, which runs at Cloudflare. From there to Anthropic, for Claude, or OpenAI, for
  GPT. They write the answer, and may keep what they are sent for a time under their own rules. If you buy asks, Apple
  sells them, and Force's server asks Apple about the purchase.`
- `What is kept`: `Force's server keeps a scrambled copy of your email address, that you are signed in, the day you
  agreed, and how many times you asked today. If you buy asks, it also keeps how many are left, when the month ends and
  the number of the subscription, locked. It doesn't keep your habits, what you write or the answers.
  Cloudflare sends you the code, so it sees your address. Its backups can hold what was deleted for up to 30 days.`
- `Stopping`: `You can sign out or delete the account in Settings, whenever you like. A subscription is stopped with
  Apple. After deleting, how many asks were left this month and a scrambled number of the subscription stay until the month ends, and a scrambled number of each pack
  stays for good, so nothing is counted twice.`

One wide button, `I agree`. Nothing has left the phone until it is tapped, and nothing but the address and the code
leaves it before step 3 is done.

**2. Your address.** Title `Sign in`. A box, `Email address`, and one wide button, `Send me a code`. It does nothing
while the box is empty.

**3. The code.** Title `Sign in`. In `ink2`: `If that address can sign in, a code is on its way. It works for 10
minutes.` A box, `Code`, for digits, and one wide button, `Sign in`. Under it two quiet buttons: `Send another` and
`Use another address`, which goes back to step 2 with the address still in its box. Signed in, the screen closes to
Settings, which says so.

While something is under way its button reads `One moment…` and nothing on the screen can be tapped but the way back.
Under the button, in `ink2`, what went wrong:

| | Words |
|---|---|
| not an address | `That doesn't look like an email address.` |
| too many codes, or too many tries | `Wait a while, then try again.` |
| the code is wrong, used or too old | `That code didn't work. Check it, or send another.` |
| the app's wording is an old one | `Update Force Engine to sign in.` |
| the server can't be reached, or anything else | `Couldn't reach Force's server.` |
| the sign-in can't be kept on the phone | `Couldn't save the sign-in.` |

### What is sent

- Title `What is sent`. Under it, in `ink2`: `These words, and no others. Looking here sends nothing.`
- Four parts, each a name in `ink` and under it the exact message in `ink2`, 15, every line break kept:
  `The line`, `Last 7 days`, `Last 28 days`, `A talk`. A part with nothing to send says `Nothing.` The talk
  is shown with what was said so far, since that is sent again, and `(what you write)` where your next
  words go. A very long talk is sent without its oldest words ([ENGINE.md](ENGINE.md), Three things to ask).
  How many fit goes by the length of your next words, so there the oldest shown may not be sent, or one more may be.
- Last, `With every message`, and under it the fixed rules a model is given. They are shown with or
  without a list.

### The notice

Android only, while an ask is held after the app has left the front ([ENGINE.md](ENGINE.md), Held on
Android). One silent notice under the app's name: `Asking…`. Tapping it opens the app. It goes when the
answer lands, the app is opened, or its three minutes are up. Android may hold it back for some seconds, so a quick answer shows none.
In Android's settings its kind is named `Asking`. With notifications off for Force Engine there is no
notice. Android 13 and later start out that way, so on opening the app Android's own question is shown
(D46): its words are Android's, and Force Engine adds none. After a No it is not shown again.
