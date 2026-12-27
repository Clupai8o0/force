# The engine

The part of Force that may say something about your record (D37). It reads which days each habit was
ticked, works out whether anything is worth saying, asks a model to say it, and checks the reply
before anyone sees it. It lives in [`engine/`](../engine) and runs outside Force: as a command on the
Mac, and as its own app on the phones, Force Engine (D43, [On the phones](#on-the-phones)).

What holds, whatever else changes:

- **Force never calls it.** Force has no network and no key (D25), and none of its screens shows the
  engine's words (D39).
- **Nothing is remembered.** What it says comes from the record and today's date, the way the
  takeover comes from the files and the clock (D8). Ask twice on one day and the same thing is earned.
- **Silence is an answer.** When the record earns nothing, nothing is asked of any model.
- **Words that fail the check are never shown.** The record's own sentence is shown instead, or nothing.
- No libraries: Node 22 or later, its own `fetch` and test runner. On the phones, Swift and Kotlin
  with what the system has.
- **One rule, three places.** The JavaScript, the Swift and the Kotlin run the same cases,
  `engine/cases.json`. Change this file first, add a case, then all three. Where these words run
  out, the JavaScript is the one to follow.

## The record

What the engine is given. Force makes it with the core's `record` ([CORE.md](CORE.md), Looking
back): `./force engine` from a folder on the Mac, Force Engine from the list on the phone.

```json
{ "today": "2026-12-25",
  "habits": [ { "id": "a1b2c3d4", "name": "Floss", "marks": "xxxxxoo…o", "since": "2026-12-20" } ],
  "models": { "claude": "claude-opus-5-5" } }
```

- `today`: a real day, `YYYY-MM-DD`.
- `habits`: every habit in the file, in file order: the ones on the list now, then the ones taken
  off it (D40). None is fine. Force leaves out one taken off the list with no day on it in the
  marks: there is nothing to say about it.
- `marks`: one character a day, oldest first, ending today: `x` ticked, `o` on the list and open,
  `-` not on the list that day ([CORE.md](CORE.md), Looking back). Every habit has the same number,
  1 to 366. Force sends 35.
- `since`: the day the habit's days were last changed (D35), a real day. Left out, or `null`, when
  they never were. Before that day a mark is `x` or `-`: nobody knows which days were left open.
- `ended`: the day the habit was taken off the list, a real day: the first day it was not on it
  ([CORE.md](CORE.md)). Left out, or `null`, while it is on the list. A habit is **taken off the
  list** when `ended` is today or earlier. From that day on Force's marks are `-`, and a mark that
  says otherwise is not counted. An `ended` after today changes nothing: the habit is on the list
  until that day, in the apps as well. A clock that went back, or a day set to start later, can
  leave one.
- `models`: the model names typed into the Mac's Settings (D42), `claude`, `gpt` or both. Mac only:
  on a phone the names are in Force Engine's own Settings. Left out, or `null`, when none was. Each is left out, `null`, or 1 to 64 of `A-Z a-z 0-9 . _ : / -`. It is
  read beside the record and is no part of what the facts are made from.
- Other keys are dropped. `id` and `name` are strings that are not empty.
- Anything else is refused with the first of these that is true: `bad record: today` (also when it
  is not an object at all), `bad record: habits`, `bad record: habit 2 id` (then `name`, `marks`,
  `since`, `ended`; habits are counted from 1, and one that is not an object fails on `id`),
  after every habit has passed, `bad record: length`, and last `bad record: models` (not an object,
  or a name that is not one).

A model is sent habit names and the days each was ticked or left open, as the facts below, and in
a talk what was said so far, by the person and by Force (D38). A second try also holds the reply
that failed the check. Nothing else: not who they are, no device, no times of day.

## Days in words

| Form | Example |
|---|---|
| long | `Wednesday 23 December` |
| short | `23 December` |
| with year | `Friday 25 December 2026` |

English names, no leading zero. Lists read `A`, `A and B`, `A, B and C`.

## What earns a line

Looked for in each habit that is **open today** (its last mark is `o`) and not taken off the list.
One the person took off earns nothing, whatever its marks say. The days before today are read
backwards from yesterday, and `-` days are stepped over.

- **run**: how many `o` come before the first `x`, or before the marks end.
- **`two`**: the run is exactly 2.
- **`three`**: the run is exactly 3.
- **`weekday`**: the marks 7, 14 and 21 days before today are all `o`, the mark 28 days before is
  there and is not `o`, and at least one of the 7 days before today is `x`. It is not looked for in a
  habit that earned `two` or `three`.

A habit earns one finding at most. A run of 1 earns no words of its own (D12: the first miss gets
none from the engine), though the habit can still earn `weekday`. A habit with a run of 4 or more
earns nothing at all, `weekday` included: it was said at 2 and asked at 3, and it is dropped (D3:
push once). The same goes for a fourth open weekday.

Order: every `three`, then every `two`, then every `weekday`, each in list order. `line` uses the
first. So one line at most.

A finding: `{ kind, id, name, days, before, ticked, key }`.

- `days`: the open days it is about, oldest first.
- `before`: for `two` and `three`, the ticked day the run stopped at, or `null`.
- `ticked`: for `weekday`, the ticked days among the 7 before today, oldest first. Otherwise `[]`.
- `key`: `kind:id:today`. A caller that keeps the words keeps them under this.

## What the model is told

Plain text, one fact a line. The day before today is followed by ` (yesterday)` wherever it is named.

For `two` and `three`:

```
Today is Friday 25 December 2026.
Habit: Floss
It is on today's list and not ticked yet.
It was left open on its last 2 days on the list: Wednesday 23 December and Thursday 24 December (yesterday).
Before that it was ticked on Tuesday 22 December.
```

The last line is left out when `before` is `null`.

For `weekday`:

```
Today is Friday 25 December 2026.
Habit: Gym
It is on today's list and not ticked yet.
It was left open on the last 3 Fridays: 4 December, 11 December and 18 December.
In the 7 days before today it was ticked on: Tuesday 22 December and Wednesday 23 December.
```

For a review of `span` days (7 or 28), which end yesterday. A span longer than the marks before
today is cut to them. A habit with no day on the list in the span gets no line. With no habit left
there are no facts, and the review is silence. When only one day is left, the second line reads
`The day before today: Thursday 24 December (yesterday).`

```
Today is Friday 25 December 2026.
The 7 days before today: Friday 18 December to Thursday 24 December (yesterday).
Floss: on the list 7 days, ticked 5, left open 2: Wednesday 23 December and Thursday 24 December (yesterday).
Gym: on the list 5 days, ticked 5.
Read: on the list 1 day, ticked 0, left open 1: Sunday 20 December.
```

A habit whose days were changed after the first day of the span is counted from `since` only, and
its line says so. The days before it would read as kept on every day they are known for, which
nobody can say (D35). With no day on the list from `since` on, it gets no line.

```
Gym, since its days were changed on Wednesday 23 December: on the list 2 days, ticked 1, left open 1: Thursday 24 December (yesterday).
```

A habit taken off the list keeps its days in a review (D40). It is counted on the days before
`ended`, and its line says when it went: the day, or `today`. One whose days were changed inside
the span as well says both, the change first. With no day on the list before `ended`, it gets no
line.

```
Floss, taken off the list on Wednesday 23 December: on the list 5 days, ticked 3, left open 2: Sunday 20 December and Tuesday 22 December.
Read, taken off the list today: on the list 7 days, ticked 7.
Gym, since its days were changed on Sunday 20 December, taken off the list on Wednesday 23 December: on the list 3 days, ticked 1, left open 2: Sunday 20 December and Tuesday 22 December.
```

For a talk: the review facts for 28 days (or only the `Today is` line when there are none), then one
more line when any habit is on today's list, in list order. A habit taken off the list is never in
it:

```
Today so far: Floss open, Gym ticked.
```

## Three things to ask

| Ask | Earned when | A model fails |
|---|---|---|
| `line` | there is a finding | the record's own sentence |
| `review 7`, `review 28` | there are review facts | the review facts, without `Today is` |
| `talk` | always: the person wrote something | nothing |

One call is the fixed rules, then one message: the facts and what to write. A talk adds what was
said so far, and the new message. The words of the rules are in `engine/prompt.js`.

While a talk's message is over 16,000 characters, counted as JavaScript counts them, the oldest thing said is
left out, whoever said it, until it fits or nothing said is left. The new message always goes, however long. So a
talk can go on all day: Force's server takes 20,000, which leaves room for a second try. A new message about that
long by itself, or a first reply far longer than it was asked to be, can still be too much for the server. The
cases are the group `long`.

1. Not earned: the answer is nothing, and no model is asked.
2. Ask the first model that has a key. If it can't answer (no access, limit, down, too slow,
   refused), ask the next.
3. Check the reply. If it fails, ask the same model once more, saying what was wrong.
4. If that fails too, or no model answered, use the right-hand column.

## The check

`check(ask, text, facts, names)`. `names` are the habit names the reply may use: for a line, the one
habit. For a review, the habits with a line in its facts. For a talk, those of the 28 days and the
ones in `Today so far`. A habit the facts don't name lends its name to nothing: one called `Monday`
that was taken off the list weeks ago can't let a Monday into a review. For a talk, `facts` also
holds everything the person wrote that the message holds, so their own numbers pass.

**What it proves, and what it doesn't.** Every number and every day in the words is somewhere in the
facts, and nothing in the words praises, grades or advises. It does not prove the sentence is true:
`ticked 2, left open 5` passes when the facts say `ticked 5, left open 2`. No program reading words
can. That is why the model is given the facts ready-made and told to add nothing, and why the first
run on a real model should be read by a person.

The text is trimmed. In the text, the facts and the names, `’` is read as `'`. Then, in this order,
the first failure is the answer:

| Why | Fails when |
|---|---|
| `empty` | nothing is left |
| `long` | over 240 characters for a line, 1800 for a review, 900 for a talk, counted as JavaScript counts them |
| `name` | a line that does not hold the habit's name exactly, as a word of its own |
| `shape` | `!`, `*`, `#`, a backtick or `\|`; an emoji (U+1F000 to U+1FAFF, U+2600 to U+27BF, U+2B00 to U+2BFF, U+FE0F); a list (a row that starts, after any spaces or tabs, with `-`, `•`, or digits and then `.` or `)`, and then a space or tab); a line with a line break in it; more than one `?` in a line, more than two in a review or talk |
| `banned` | one of the phrases below |
| `number` | a number that is not in the facts |
| `day` | a weekday, a month, a part of a day, a named day or a time that is not in the facts |

**Names.** After `name`, every habit name in `names` is swapped for the letter `x`, in the text and
in the facts. A name is swapped only as a word of its own: where the character before it and the
character after it are not a letter or a digit of any script. Where two names start at one place the
longer is taken, and the text is gone through once, left to right. So a habit called `Read 20 pages`
or `No sugar!` trips nothing, one called `Sat` does not hide `Saturday`, and one called `Monday yoga`
or `Morning run` does not let a Monday or a morning into the words. A habit whose whole name is a
day or a number can still be written as one: nothing can tell the two apart.

**Numbers.** The text is read as runs of digits, single number signs, and runs of the letters A to
Z. Each number must equal a number in the facts, which are read the same way.

- A run of digits, with zeros in front dropped. Digits of any script count, so `４` is a number, and
  not the `4` in the facts.
- Runs of digits joined by a comma or a full stop are one number, read as written: `2,023` is not a
  2 and a 23, and `22.24` is not a 22 and a 24. A `/` does not join: `2/25` is a 2 and a 25.
- A number sign that is not a digit, such as `½`, `②` or `Ⅳ` (Unicode's other numbers and letter
  numbers). It must be in the facts as the same sign.
- These words, in any case: `zero`, `two` to `twenty`, `thirty` to `ninety` by tens, `hundred`,
  `thousand`, `third` to `twentieth`, `thirtieth` to `ninetieth` by tens, `hundredth`, `thousandth`,
  `dozen` (12), `fortnight` (14), `couple`, `twice`, `double` and `doubled` (2), `thrice`, `triple`
  and `tripled` (3), `quadruple` and `quadrupled` (4).
- These must be in the facts as the same word, which only a person's own message can do. Each line
  is one word: `half`, `halves`, `halved` and `halfway`; `quarter`, `quarters` and `quarterly`;
  `dozens`; `hundreds`; `thousands`; `million` and `millions`; `billion` and `billions`.
- One of the words above with `s` or `es` on the end, or `ies` where it ends in `y`: `thirds` is 3,
  `sixes` is 6, `twenties` is 20. So `two thirds` is a 2 and a 3.
- One of the words above with `fold` on the end: `threefold` is 3.
- `twenty` to `ninety` run together with what follows: `twentythree` is 20 and 3, and `fortyone`
  is 40.

Each run of letters is tried in that order, and the first that fits is the answer. `twenty-three`
is read as 20 and 3, so a model has to write `23`. `one`, `first` and `second` are not checked:
they mean too many other things.

**Days.** Among the runs of letters, each of these must be in the facts, read the same way
(`Fridays` in the facts allows `Friday`). A short form is read as the full name. All in any case:

- `Monday` to `Sunday`, with or without an `s` on the end.
- `Mon`, `Tue`, `Tues`, `Wed`, `Weds`, `Thu`, `Thur`, `Thurs`, `Fri`, `Sat`, `Sun`, written just so:
  `thus` is not a Thursday.
- `January` to `December` but for `May`, and `Jan`, `Feb`, `Mar`, `Apr`, `Jun`, `Jul`, `Aug`, `Sep`,
  `Sept`, `Oct`, `Nov`, `Dec`, written just so.
- `march`, `mar`, `wed`, `weds`, `sat` and `sun` are also plain words, so they count only when the
  first letter is a capital: `sat` is a word and `Sat` is a day.
- `May` or `MAY`, in two places. Next to a number: `24 May`, `24th May`, `24th of May`, `May 24`,
  `May the 24th`, with one to three joining marks between the two: a space, a hard space, a thin or
  narrow space, a tab, a line break, a hyphen, an en dash, a comma or a `/` (`24-May`, `May, 24`,
  `24/May`). And after a word on the same row, one to three spaces or tabs on: `in May`, `last May`,
  `Is May the reason?`. Anywhere else it is a word, so it is one at the start of a sentence:
  `on its last 2. May it rest.` In small letters it is always a word.
- `yesterday`.
- A part of a day, with or without an `s` on the end: `morning`, `afternoon`, `evening`, `night`,
  `tonight`, `midnight`, `noon`, `midday`, `dawn`, `dusk`, `sunrise`, `sunset`, `lunchtime`,
  `bedtime`, `overnight`, `daytime`, `nighttime`, `weekend`, `weeknight`, `midweek`, `hour`,
  `minute`, `bed`, `breakfast`, `lunch`, `dinner`, `supper`. `nightly` is read as `night`, `hr` and
  `hrs` as `hour`, `min` and `mins` as `minute`. `mid-week` is read as `midweek`, and `week-end` or
  `week-ends` as `weekend`, with a hyphen or an en dash. And `weekdays`, only with its `s`:
  `the same weekday` says nothing new, `on weekdays` does.
- A named day: `Christmas`, `Xmas` (read as Christmas), `Easter`, `Halloween`, `Thanksgiving`,
  `Valentine` and `Valentines`, `Hanukkah`, `Diwali`, `Eid`, `Ramadan`, `Passover`, `Dashain`,
  `Tihar`. And two of two words, whatever comes after: `New Year` (so `New Year's Day` too) and
  `Boxing Day`, with one to three spaces of any of those kinds, tabs, line breaks, hyphens or en
  dashes between the words.
- A time, in one of five shapes:
  - Digits, `:`, two digits: `7:30`.
  - Digits, then `am`, `pm`, `a.m.`, `p.m.`, `h`, or `h` and two digits, ending as a word of its
    own: `2pm`, `23h`, `22h23`, `7:30 pm`. Up to three spaces of those kinds, tabs, line breaks,
    hyphens or en dashes may stand between: `2 pm`, `2-pm`.
  - Digits, then `o'clock` or `oclock`, across the same gap or none: `7 o'clock`, `2o'clock`.
  - With no number: `a.m.`, `p.m.`, `AM`, `PM` or `pm` as a word of its own (`in the a.m.`). Not
    `am` in small letters, which is a word.
  - `o'clock` or `oclock` with no digits before it: `seven o'clock`.

  A time counts as itself, in small letters, keeping only its digits, its letters and `:`. So
  `2 PM`, `2pm` and `2 p.m.` are one time, and `2 am`, `12 pm` and `14:00` are three others;
  `7 o'clock` is not `2 o'clock`, and neither is `seven o'clock`. Its digits are numbers like any
  others.

  A line break is `\n` or `\r`, each one mark, so a Windows line break is two of the three.

The record holds days and no times, so a part of a day, a named day or a time passes only in a talk
where the person wrote one. The words are looked at first, then the ones of two words (`New Year`,
`Boxing Day`, `mid-week`, `week-end`, in that order), then the times, each in the order they are
written.

No list of this kind is ever whole. A day or a size said in words the lists don't hold gets
through, which is one more reason the first real runs are read by a person.

**Banned phrases.** In any case, and only where the character before is not a letter, so `score`
does not catch `underscored`. They are looked for in this order, and the first found is the answer.
Praise and comfort: `great job`, `good job`, `well done`, `nice work`,
`keep it up`, `keep going`, `you've got this`, `you got this`, `proud`, `congrat`, `amazing`,
`awesome`, `fresh start`, `don't be too hard on yourself`, `that's okay`, `that's ok`, `it's okay`,
`it's ok`, `no worries`. Grades: `%`, `percent`, `score`, `grade`, `streak`. Guessed feelings:
`you feel`, `you're feeling`, `you are feeling`, `you must be`, `you seem`. Clever words (D23):
`deprioriti`, `miscalibrat`, `optimi`, `leverage`, `robust`, `retire a claim`. Itself: `as an ai`,
`i'm here`, `i am here`. And in a line or review only, advice and what is not on record: `you should`,
`you need to`, `try to`, `make sure`, `remember to`, `tomorrow`.

The answer: `{ ok: true }`, or `{ ok: false, why, what }` with the phrase, number, day or time as
written (lower case for a phrase). `what` is left out for `empty`, `long`, `name` and `shape`.

## The record's own sentence

Used when no model answered or its words failed. Built only from the finding.

| Kind | Sentence |
|---|---|
| `two` | `Floss was left open on its last 2 days: Wednesday 23 December and Thursday 24 December.` |
| `three` | `Floss was left open on its last 3 days: Tuesday 22 December, Wednesday 23 December and Thursday 24 December. Is the habit wrong, or is this week wrong?` |
| `weekday` | `Gym was left open on the last 3 Fridays: 4 December, 11 December and 18 December.` |

For `three`, when the oldest of the days is more than 7 days before today, the question is
`Is the habit wrong, or is the day wrong?` No `(yesterday)` here.

## The models

Tried in this order, each only when it has a key. `FORCE_ENGINE_MODELS` changes the order
(`claude,gpt`); `none` asks nobody, and stands alone: `none,claude` is refused, not read as
`claude`.

| | Claude | GPT |
|---|---|---|
| Key | `ANTHROPIC_API_KEY` | `OPENAI_API_KEY` |
| Model | `claude-opus-5-6` (`FORCE_ENGINE_CLAUDE`) | `gpt-6.3-astra` (`FORCE_ENGINE_GPT`) |
| Address | `https://api.anthropic.com/v1/messages` | `https://api.openai.com/v1/responses` |

Keys, and every setting named here, come from the environment, or from `~/.config/force/engine.env`
(`NAME=value` a line), the engine's settings file. The environment wins. Keys are never read from the
repo, and never printed. `FORCE_ENGINE_EFFORT` (`medium`) and `FORCE_ENGINE_SECONDS` (`60`, at most
`600`; one that is not a number above zero is `60`) apply to both.

The model is a setting, changed by hand (D41), in one of three places. The first that has a name
wins: the environment (`FORCE_ENGINE_CLAUDE`, `FORCE_ENGINE_GPT`), then the record's `models`, which
is what the Mac's Settings rows hold (D42), then the same two names in the settings file.
`FORCE_ENGINE_CLAUDE=claude-opus-5-5` in the environment asks Opus 5.5 for that run; typed into the
`Claude` box in Settings, from the next run on. `claude-opus-5-6` needs the Anthropic account to keep what it is sent for
30 days; Opus 5.5 does not. The name is sent as typed, with no list to check it against. One the
account can't use gives `claude: bad`, and the next model is asked.

The file is opened only when a model may be asked: something is earned, and the models are not
`none`. So a file that can't be read never stops a day with nothing to say, or a run that asks
nobody.

**Claude.** Headers `x-api-key`, `anthropic-version: 2026-10-21`,
`anthropic-beta: server-side-fallback-2026-07-01`, `content-type: application/json`. Body:

```json
{ "model": "claude-opus-5-6", "max_tokens": 16000,
  "system": [ { "type": "text", "text": "…", "cache_control": { "type": "ephemeral" } } ],
  "messages": [ { "role": "user", "content": "…" } ],
  "output_config": { "effort": "medium" },
  "fallbacks": "default" }
```

The words are every `content` block of type `text`, joined. `stop_reason` `refusal` is `refused`,
`max_tokens` is `cut`.

**GPT.** Headers `authorization: Bearer …`, `content-type: application/json`. Body:

```json
{ "model": "gpt-6.3-astra", "instructions": "…", "input": "…",
  "reasoning": { "effort": "medium" }, "max_output_tokens": 25000, "store": false }
```

The words are every `output_text` part of every `output` item of type `message`, joined. A `refusal`
part is `refused`. `status` `incomplete` is `cut`, `failed` is `down`.

**Both.** One user message a call, never an earlier reply passed back as the model's own turn.
A redirect is never followed: the key would go with it to another address. An answer in the 300s is
`bad`, like any other that is not 200. Once the status is known and is not 200, the body is not
waited for or read. What went wrong is one word, never the provider's own text:

| Word | When |
|---|---|
| `auth` | 401, 403 |
| `pay` | 402 |
| `limit` | 429 |
| `down` | 500 and up, or the request did not get through |
| `bad` | any other answer that is not 200, or a body that can't be read |
| `timeout` | no answer in time, one that stopped arriving, or the ask was called off |
| `refused`, `cut` | as above |
| `empty` | no words in the answer |

## The answer

```json
{ "text": "…", "from": "model", "by": "claude", "key": "two:a1b2c3d4:2026-12-25", "why": null }
```

- `from`: `model`, `record` (the record's own sentence), or `null` with `text` `null` for silence.
- `by`: which model, or `null`.
- `key`: for a line as above, or `null` when no line is earned; `review:7:2026-12-25`;
  `talk:2026-12-25`.
- `why`: `null` when a model's words passed. Otherwise what happened, such as `nothing`, `no key`,
  `claude: auth, gpt: limit`, or `claude: check number`.

## Commands

```sh
./force engine line                # the one line, or nothing
./force engine review 7            # or 28
./force engine talk "why do I keep missing Fridays"
./force engine facts line          # what would be sent about you, and nothing is sent
./force engine record              # the record itself
```

- `./force engine -folder PATH line` reads another list.
- `--json` prints the whole answer. `--models none` asks nobody, and `--models gpt,claude` sets the
  order for one run.
- `talk --said FILE` adds what was said so far: `[ { "who": "you" | "force", "text": "…" } ]`.
- `facts` takes the same words as an ask (`facts review 7`, `facts talk "…"`). It prints the one
  message a model would get, or nothing when nothing is earned. The fixed rules that go with every
  message are in `engine/prompt.js`.
- Without `--json`, the words go to standard output and nothing else does. When they did not come
  from a model, one line on standard error says why (`engine: no key`).
- `node engine/cli.js line < record.json` is the same without Force's files.
- Status 2, one line on standard error and no words, when it can't go on: a command that can't be
  read (the usage, also for `--models` with nothing after it), a record that is refused, a model
  that is not one of the two, or `none` with another beside it (`engine: the models are claude and
  gpt, or none`, never the name that was given: a key pasted there by mistake must not be printed),
  a keys file that is needed, is there and can't be read (`engine: can't read the keys file`), and a
  folder with no list in it
  (`force-record: no list in PATH`). A folder with no list is not an empty list.

## On the phones

Force Engine (D43) is a second app, `com.clupai.force.engine`, on the iPhone and on Android. It is
the engine above with screens ([SCREENS.md](SCREENS.md), Force Engine) in place of the commands.
Force itself is not changed by it, but for the door below.

**The same engine, written again.** `apple/Sources/ForceEngine` in Swift and
`android/engine/src/main/java/com/clupai/force/engine/core` in Kotlin. What a port has to copy from
JavaScript, because a phone's own tools do it differently:

- Lengths and places in text are counted in UTF-16 units, as JavaScript counts them.
- A digit in a rule is `0` to `9` and nothing else, except where the rule says any digit.
- Trimming takes off what JavaScript's `trim` does: U+0009 to U+000D, U+0020, U+00A0, U+1680,
  U+2000 to U+200A, U+2028, U+2029, U+202F, U+205F, U+3000 and U+FEFF.
- A row of a reply starts after U+000A, U+000D, U+2028 or U+2029, and nowhere else.
- Capitals matter wherever the rules spell both out, and lower case is made the same way in every
  language the phone is set to.
- Days are worked out as plain dates, never in a time zone.

**Where the record comes from.**

| | How | When it can't |
|---|---|---|
| iPhone | Both apps are in the group `group.com.clupai.force`. Force keeps its files in the folder `Force` there. Force Engine reads them with the core, and never writes | no `habits.tsv`: no list. A file that can't be read: unreadable |
| Android | It asks Force: `call("record")` on `content://com.clupai.force.record` gives `record`, the JSON above, or `error`, `no list` or `unreadable` | Force is not on the phone, or is signed with another key: not found |

On Android the door opens only for an app signed with the same key as Force: the permission
`com.clupai.force.permission.READ_RECORD` is `signature`, both apps name it, and Force checks the
caller again itself. Force reads its files fresh for every call, hands over `today` and `habits`
and nothing else, and writes nothing. It has no internet permission, before or after.

Both read 35 days, with `today` by Force's own start of day. The record is read again every time
the app comes to the front.

**Keys.** The person's own, typed or pasted into Settings. Never in a build, the repo, a log, a
backup or a message on screen, and never shown again once saved.

| | Kept in |
|---|---|
| iPhone | the Keychain, readable only while the phone is unlocked, on this device only |
| Android | the app's own files, locked with a key that stays inside the Android Keystore; the app is left out of backups |

On Android a saved key is only removed when the Keystore can never open it again, never for a fault
that may pass. A Keystore key the phone says can never be used again is made again at once: what
it locked is already lost. One that will not lock a new key for any other reason is made again only
when no saved key was locked with it, the one being replaced included: making it again shuts out
whatever it locked, and the new key may still fail to save. Saved keys that cannot be looked for
count as one being there.

**The models.** Claude, then GPT, each only when its key is saved. The names are the two boxes in
Settings, by the rule of the record's `models`; an empty box is the model in the table above.
Effort `medium`, 60 seconds. There is no environment and no `engine.env` on a phone, and the
requests are the ones above: the same address, headers and JSON.

**Through the server (D49).** A person without a key can sign in, and the server of [SERVER.md](SERVER.md)
asks for them. The models are then Claude and GPT again, in that order, each asked through it with
the same message. In everything below, `a key` is a key or a sign-in.

- **A saved key wins.** With one saved, the server is never asked, signed in or not.
- The server adds the fixed rules and picks the model names. The boxes in Settings go with a key.
- A second try, and whether the next model is asked, are decided on the phone as they are for a key.
- **Looked at again before every request**, with a key as well: a key, a model's name or a sign-in that changed
  since the ask began calls it off, and nothing more is sent.
- What went wrong at a model comes back as the same words as with a key. What went wrong at the server
  itself is noted as `server: …`, and **no other model is asked**: it would meet the same thing.

| Word | When |
|---|---|
| `out` | 401 |
| `day` | 429 |
| `pay` | 402: this sign-in has no asks left |
| `bad` | 400, any other status not named here, a redirect, or an answer that can't be read: a word for a model that is not one of those above included |
| `down` | 500 and up, or the request did not get through |
| `timeout` | no answer in 60 seconds, one that stopped arriving, or the ask was called off |

- The token is kept where the keys are, by the same rules, and never shown. Nothing else about the
  sign-in is on the phone: not the address, not a code. It is kept under the server's address and is only ever
  sent there: a build with another address is not signed in. After `out` the token stays until the person
  signs in again or out: a fault at the server must not sign a phone out. Settings offers `Sign in` meanwhile.
  An answer to a sign-in whose token is not 32 bytes in base64url is an answer that can't be read.
- A sign-in or a sign-out that lands drops the answers in hand, as a change of key does. On Today the line is
  then asked for as on coming to the front.
- `Sign out` and `Delete account` take the token off the phone once the server has answered 200 or 401.
  When it can't be reached the phone stays signed in and says so, since the server would still be
  holding the sign-in. What is ended is the sign-in there was at the tap: a newer one is left alone. A sign-in
  that takes another's place ends the old one at the server, and nobody is told if that fails.
- **The server's address is part of the build.** A build without one has no sign-in: every screen and
  word is as it was before D49. An address is `https`, or this Mac's own (`127.0.0.1`) in a test build only.
- Agreeing, the address and the code are steps of one screen. Leaving it forgets all of them. A sign-in
  under way as it is left still counts if the code was right: the person tapped `Sign in`.
- The wording agreed to is `terms` `2`, a number in the app beside its words. New words, a new number,
  there and at the server.

**Buying asks (D53).** Someone signed in needs asks, unless the server lets them in free. The server alone knows how many
there are ([SERVER.md](SERVER.md), `/v1/paid`), and the phone shows what it answered. The phone never works out for
itself who has paid, and keeps no note of it (D8).

- **Settings asks how it stands** each time it opens with this phone signed in, and after a sign-in. No model is asked and
  no ask is used. An answer with a part missing or of another kind, or a `buyer` that is not a UUID, can't be read, and is as if
  the server had not answered. `{ "free": true }` needs nothing else.
- When it says there are asks, a line in hand whose `why` is `server: pay` is dropped, and is asked for again as on coming to
  the front. Other answers stay.
- **Only the iPhone sells,** and only in a build with a server. A build without one never talks to the App Store. On Android
  nothing is bought, and nothing leads out of the app to a place where it is.
- **A purchase is made with the server's `buyer`** as its mark (`appAccountToken`). So nothing can be bought before the server has
  answered, or while its `sizes` for it is `0`.
- **Bought, the phone tells the server** the product and Apple's number, and only then tells Apple it was handed over (`finish`):

| The server's answer | The purchase |
|---|---|
| 200, or 410 `over` | finished |
| 401 `out`, 403 `other`, 409 `none`, 429 `wait`, 500 `down`, or no answer | kept, and told again |

- **Told again:** purchases not finished are told when the app opens, when Settings asks how it stands, after a sign-in,
  and when the App Store sends one while the app is open, as it does when a parent says yes later. Each is told once at each of those,
  one after another. With nobody signed in they wait.
  The App Store can leave a purchase out of its own list for a while after it was made, so the app keeps it in hand too until
  it is finished, for as long as the app is open.
- When the server says no month is running and the App Store says this iPhone has one, it is told as well. So a
  subscription is found again after deleting the account and signing in anew, with nothing to tap. Just after a sign-in, and at
  Restore, it is told even when the server knows of a month: deleting an account leaves the month and takes its number away, and without
  the number the server can't see that it was renewed.
- `Restore purchases` asks the App Store to look again (`AppStore.sync`), which may ask for the Apple Account's password, and then
  tells everything as above. It is never done without the tap.
- A purchase the phone itself can't vouch for (StoreKit's `unverified`) is left alone: not told, not finished.
- What is told goes to the sign-in there is at that moment. If that changed before the answer came, the answer is
  not shown and the purchase is not finished by it.

**When a model is asked.** Never without a key, and never when nothing is earned.

| Ask | When |
|---|---|
| `line` | the app comes to the front, the record earns one, and its answer is not already in hand |
| `review` | `Last 7 days` or `Last 28 days` is tapped |
| `talk` | `Ask` is tapped with something written |

The list is read again before every ask: when the app comes to the front, and at each tap on a
review, on `Ask again` and on `Ask`. So a list that changed since is never paid for, and with no
list to read nobody is asked. When the read at `Ask` finds a changed list, its line is asked for too,
as on coming to the front: Today is the screen showing it.

`Ask again` drops the answer it stands under, and no other. When the read at that tap finds another
list, an answer already in hand for it is shown, and nobody is asked.

A review stays the one that was tapped. It is about the list read at that tap, and a list that
changes while it is open asks nobody. Its screen is there only while it has a review to show: a tap
that finds no list stays on Today, which says why, and a review screen the phone brings back after
closing the app is Today.

An ask under way when the app leaves the front goes on, and it is given time to land: the iPhone
gives the app a while of its own, and on Android the app holds itself (below). A second try, after
a reply that failed the check, is part of the ask and goes on too (D45). But a model that fails
once the app has left the front is the last one asked. A call the phone cut short looks like a
model that is down, and the next model would be paid for an answer nobody is looking at. The
answer is then the record's own, and its `why` names the models that were asked and no other. An
ask starts at the tap: leaving while its list is still being read counts the same.

**Held on Android (D44).** Android gives an app no time once it has left the front. So when Force
Engine leaves with an ask under way, from its tap to its answer, it starts a foreground service of
Android's short kind (`shortService`), which keeps the app running. The service asks nobody and
reads nothing. It stops when the last answer has landed, when the app is back at the front, or
when its time is up, which is after about three minutes: an ask is by then at most one model
asked twice, 60 seconds each. Android 14 and later end such a service then. Android 12 and 13
have no limit, so there Force Engine keeps the same three minutes itself. If Android will not
start it, or its time runs out, the ask goes on unheld as it did before, and a call cut then ends
as the record's own words. One hold is enough: while it stands, leaving again starts no second.
Android shows a notice for it ([SCREENS.md](SCREENS.md), The notice). With notifications off the
ask is held just the same, and Android 13 and later list the app as running.

**Asking to send notifications (D46).** Android 13 and later start an app with notifications off.
So on opening, Force Engine has Android ask, when all three hold: the phone runs Android 13 or
later, notifications are not allowed, and the person has not said No before. Android remembers a
No, and Force Engine reads that and keeps no note of its own. A question closed without an answer
is no answer, so it comes again at the next opening. Nothing else depends on the answer.

**The `why`, in words.** Under words that are not a model's the app says why, in the words of
[SCREENS.md](SCREENS.md), The note. The cases are the group `notes` in `engine/cases.json`: an
ask, a `why`, whether the build has a server (`server`, no when it is left out), and the words, or
none. Only the Swift and the Kotlin run them. The command prints the `why` as it is.

**What is kept.** On the phone's storage: the keys, the two model names and the sign-in. Nothing else: no
answer, no talk, no "already asked" (D8). While the app is running it holds each answer beside the
exact message that earned it, so going to Settings and back does not ask twice. A changed record,
a new day, a changed key, model name or sign-in, or `Ask again` asks afresh. An answer that says `no key`
asked nobody, so it is never the last word: the next ask for its message tries the keys again, and
its words stay until the new answer takes their place. Closing the app forgets all of it, the talk
as well.

## Files

| File | What |
|---|---|
| `days.js` | days in words |
| `record.js` | reads and refuses a record |
| `findings.js` | what earns a line, and the facts |
| `check.js` | the check |
| `fallback.js` | the record's own sentence |
| `prompt.js` | the fixed rules and the three asks, in words |
| `models.js` | Claude and GPT |
| `engine.js` | the four steps above |
| `cli.js` | the commands |
| `cases.json` | the test cases |
| `test/` | runs the cases, and tries the engine and the commands with made-up models: `./force check` |
| `apple/Sources/ForceEngine/` | the same eight files in Swift, without the commands. Its tests run `cases.json` |
| `android/engine/…/engine/core/` | the same in Kotlin. Its tests run `cases.json` |
| `apple/Engine/`, `android/engine/…/engine/` | Force Engine's screens |
| `server/` | the server ([SERVER.md](SERVER.md)). It imports `models.js` and `prompt.js` |
