# The server

What Force Engine's server does (D49 to D53). It lets a person use the engine without a key of their own: they
sign in, and the server asks Claude or GPT with the owner's keys. Force itself never talks to it.

The code is in `server/`: plain JavaScript, no packages, run by Cloudflare Workers with one D1 database (SQLite).
It imports `engine/models.js` and `engine/prompt.js` and copies neither.

**What it does not do.** It never decides when to ask, never tries again, never goes on to another model, and
never checks the words. All of that stays on the phone ([ENGINE.md](ENGINE.md), Through the server).

## What it keeps

| Table | A row | Gone when |
|---|---|---|
| `codes` | the scrambled address, the scrambled code, when it runs out, tries, when it was sent, and how many were sent that day | the day after |
| `sessions` | the scrambled token, the scrambled address, which wording was agreed to, the day, when it runs out | signed out, the account is deleted, or 180 days after signing in |
| `asks` | the day, the scrambled address, a count | the day after |
| `paid` | the scrambled address, the subscription's number locked, when its month ends, the month's asks left, the packs' asks left, when Apple was last asked, the day's count, and how often the account was deleted | there is nothing left in it: no asks from a pack, and the month over by 90 days, or over at all once the account is deleted |
| `months` | the scrambled number of a subscription, the scrambled address its month was counted for, and when that month ends | that month is over |
| `packs` | the scrambled number of a pack that was counted, and nothing about whose it was | never, or it could be counted twice |

- **Scrambled** is HMAC-SHA-256 with the server's `SECRET`, over the kind of thing and the thing itself
  (`mail:…`, `code:…`, `token:…`, `month:…`, `pack:…`), so one can't stand in for another. Nothing in the database can be read
  back into an address, a code or a token without the secret.
- **Locked** is AES-256-GCM with a key made from `SECRET` (HMAC over `lock:purchase`) and a new random start each time. It
  can be read back, by the server only: Apple has to be asked about the same purchase again after each month.
- A day is a day in UTC. An ask counts on the day it is counted, not the day it started to arrive.
- **Never kept, and never logged:** a message, an answer, a habit name, an address, a code, a token, a network
  address, a key, a provider's own text, or a purchase's price, country or number as it is.
- **The log** holds fixed words only: which part failed and how, such as `claude: pay`, `apple: down` or `mail: failed`. The
  host's own log of each request is off.

## Settings

| Name | Kind | What |
|---|---|---|
| `SECRET` | secret | 32 characters or more. Changing it signs everybody out **and loses every ask that was bought**, so never once anyone has paid |
| `ANTHROPIC_API_KEY`, `OPENAI_API_KEY` | secret | the owner's keys. A model with no key, or a blank one, answers `down` |
| `GUESTS` | secret | who can sign in: addresses, with commas between. `*` alone is anyone. Empty is nobody. The owner alone, until people can pay (D52) |
| `FREE` | secret | who asks without paying, written like `GUESTS`. Empty is nobody |
| `TESTERS` | secret | whose pretend purchases count (Apple's sandbox), written like `GUESTS`. Empty is nobody. Never `*` online |
| `APPLE_KEY` | secret | the App Store Connect key for in-app purchases, the text of the `.p8` file |
| `APPLE_KEY_ID`, `APPLE_ISSUER` | secret | which key it is, and whose |
| `FROM` | plain | the address the code is sent from |
| `MONTH_ASKS`, `PACK_ASKS` | plain | how many asks a month and a pack bring. `0` until decided: then nothing is sold. To stop selling later, do it at Apple: at `0` a subscription that goes on brings nothing |
| `ASKS_EACH` | plain | asks a day for one person, paid for or not. `15` |
| `ASKS_ALL` | plain | asks a day for everybody together who asks without paying. `50` |
| `CLAUDE_MODEL`, `GPT_MODEL` | plain | the model names. Empty is the engine's own |
| `DB`, `EMAIL`, `DOOR` | bindings | the database, the email sender, and a limit by network address |

**Shut when unsure.** A `SECRET` that is missing or short, or a missing binding, answers every request with 500.
A limit that is not a whole number of 0 or more is `0`. So a slip in a setting costs nothing. With no Apple key, or a wrong one,
no purchase can be checked: that request alone is 500, and whoever asks for free goes on.

With both limits as above, the most a day of free asks can cost is about 60 US dollars, if every one went to GPT and ran to its longest
(prices on 27 Dec 2026). An ordinary ask is a small part of that. The provider's own spending limit is
set as well: it is the one that holds if this code is wrong.

## Requests

All are `POST` with a JSON object, at most 100,000 bytes, and answer JSON with `cache-control: no-store`. A
status other than 200 carries `{ "why": "…" }`, and the status alone says everything the phone needs. Anything
else asked of the server is 404. There is no web page and nothing for a browser: no CORS headers, no cookies.

| Path | Sent | 200 | Otherwise |
|---|---|---|---|
| `/v1/code` | `mail` | `{}` | 400 `bad`: not an address. 429 `wait` |
| `/v1/session` | `mail`, `code`, `terms` | `{ "token": "…" }` | 400 `bad`. 401 `code`. 426 `old`. 429 `wait` |
| `/v1/ask` | `by`, `message` | `{ "text": "…" }` or `{ "why": "…" }` | 400 `bad`. 401 `out`. 402 `pay`. 429 `day` |
| `/v1/paid` | nothing, or `product` and `purchase` | how it stands (below) | 400 `bad`. 401 `out`. 403 `other`. 409 `none`. 410 `over`. 429 `wait` |
| `/v1/leave` | nothing | `{}` | 401 `out` |
| `/v1/forget` | nothing | `{}` | 401 `out` |

The last four carry `authorization: Bearer <token>`, and `out` comes before `bad`. For the last two nothing that is
sent is read. A fault of the server's own is 500 `down`.

**An address** is trimmed and made lower case. It is letters, digits and the usual marks, one `@`, and a name with
a dot in it, 254 characters at most. Anything else is `bad`, so nothing typed can reach an email's headers.

**`/v1/code`** sends six digits, from the system's own random source, each number as likely as another.

- A code works once, for 10 minutes, for 5 tries. A new one ends the one before.
- For one address: one a minute, five a day. For everybody: 100 a day when anyone can sign in. With a list only the
  listed are sent any, so there is no limit for everybody: a stranger could use it up and shut everyone out. By network
  address: 10 requests a minute, shared with `/v1/session`, and an IPv6 address counts by its first half, since one
  home has all of the second. Cloudflare counts that one for each of its places and not to the last request. Past any
  of them it is `wait`.
- **What is left open:** someone who knows a listed address can ask for its five codes a day, and then its owner can't
  sign in until the day after. Whoever is signed in stays signed in, and a key of your own works as before.
- **An address that can't sign in gets the same answer, at the same speed.** The email is sent after the answer
  has gone, so neither the words nor the wait say who is on the list. It counts as a code sent, and none is.
- A mail that fails to send is not told to the person: they send another.
- The email. Subject: `Your Force Engine code`. Words: `123456`, an empty line, then `Type it in Force Engine to
  sign in. It works for 10 minutes. If you didn't ask for this, you can ignore it.`

**`/v1/session`** trades a code for a token: 32 random bytes, base64url. `terms` is the wording that was agreed to,
a whole number. It has to be the server's own, which is `2`. Another is `old`, and is answered before the code is
looked at, so the try is not spent. A code that is wrong, used, too old or tried too often is one answer, `code`.
One that isn't six digits is `code` too, and costs no try.
A try is counted before the code is compared, and the comparing takes the same time whatever was typed. Two
requests with one right code get one token between them.

**Signed in** means: the token is known, its 180 days are not up, its wording is the server's, and its address can
still sign in. Any of these failing is `out`. So taking an address out of `GUESTS` ends its sessions at the next
ask, and new wording signs everybody out.

**`/v1/ask`** asks one model once. Anthropic may have another Claude answer when the one asked for can't, within that
one ask ([ENGINE.md](ENGINE.md), The models). `by` is `claude` or `gpt`. `message` is text, not blank, at most 20,000
characters as JavaScript counts them.

1. Signed in, or `out`. It is looked at once all of the request is there, so one still arriving when the person signs
   out or deletes the account is not asked.
2. The request is one that can be asked, or `bad`. Nothing is counted.
3. The model has a key, or 200 with `why` `down`. Nothing is counted.
4. The ask is counted (below), or `day` or `pay`, and nobody is asked.
5. The model is asked with `rules` from `engine/prompt.js`, effort `medium`, for at most 55 seconds, less what step 4 took: the phone
   waits 60, so it hears the server's answer and not its own clock.
6. The words, or the one word for what went wrong, as in [ENGINE.md](ENGINE.md), The models. `auth` and `pay` are
   about the owner's account, not the person's, so they are logged and answered as `down`.

**Counting.** Two asks at once can't pass a limit, or spend the last ask, between them.

- **For free** (`FREE`): one step looks at both limits of a day and counts. At either it is `day`. Never given back.
- **For everyone else** one step looks at the person's own limit of a day, takes one ask, and counts it. The month's are taken
  first, while the month lasts, then the packs'. None left is `pay`. Some left, but the day's limit reached, is `day`.
- **When the month is over** and the subscription's number is known, Apple is asked first whether it goes on, at most once an
  hour while the answer is no. If Apple can't be asked, it is 500 `down` and nothing is counted: a pack is not spent on what
  the month may have paid for. With `MONTH_ASKS` at `0` a month brings nothing, so Apple is not asked and the packs can be used. A subscription taken up again with another sign-in is that one's now, so here the answer is no.
- **A bought ask is given back** when the model could not be used at all: `down`, `limit`, `auth`, `pay` or `bad`. It goes back where it
  came from. Not after `timeout`, `refused`, `cut` or `empty`, which cost the owner money. The day's count is never given back.
  It is given back to a person who has signed out meanwhile, and not to an account deleted meanwhile. The host is asked to let an ask
  end when the phone has hung up, so that this still happens.

**`/v1/paid`** says how a person stands, after counting a purchase if one was sent. It is asked at most ten times a minute by
one account; past that it is `wait`.

The answer for someone in `FREE` is `{ "free": true }`. With nothing sent Apple is not asked. A purchase that is sent is counted first, as
anyone's is, and a no to it is the answer: the iPhone finishes what was answered with 200, and it would be lost on leaving the list.
For everyone else:

```json
{ "free": false, "buyer": "…", "until": 1790000000000, "month": 63, "pack": 40, "sizes": { "month": 100, "pack": 50 } }
```

- `buyer` is the mark a purchase is made with, a UUID made from `SECRET` and the address (HMAC over `buyer:` and the
  scrambled address). It is the same each time, says nothing about the address, and ties the purchase to this account.
- `until` is when the month ends, in milliseconds, or `null` with none running. `month` is what is left of it, `0` with none.
- `pack` is what is left from packs. `sizes` is what a month and a pack bring now. A month under way keeps the number it began with.
- With nothing sent, and the month over, Apple is asked whether it goes on, as at an ask but without the hour's wait.

`product` is `month` or `pack`, and `purchase` is Apple's number for it, digits only. One without the other is `bad`. They only say
what to ask Apple about. **What Apple answers is what counts:**

1. A month: `GET /inApps/v1/subscriptions/{purchase}`. A pack: `GET /inApps/v1/transactions/{purchase}`. The address is Apple's own, reached over
   https, so its answer is read without checking its signature again. Each is asked once, for at most 10 seconds.
2. It has to be this app's (`com.clupai.force.engine`), the right product (`com.clupai.force.engine.month` or `….pack`) and kind, and
   from the store that was asked. Anything else, or a number Apple doesn't know or can't read, is `none`: Apple's 4000006, 4000008, 4040001, 4040005 and
   4040010. Its other 404s mean try again, so they are `down`.
3. Its mark has to be this account's `buyer`. Another's is `other`. One with no mark, or an empty one, bought outside the app, is given this
   account's at Apple (`PUT /inApps/v1/transactions/{original}/appAccountToken`), and is then this account's.
4. A month has to be active (Apple's status 1) with its end still to come, and a pack not paid back. Otherwise it is `over`.
5. **A month:** its first number is kept, locked, with its end. An end later than the one kept is a new month, with all
   its asks. The same end again changes nothing, so telling the server twice is harmless.
   One month of one subscription is counted for one account: in one step with the scrambled number, its end and the scrambled address.
   Told by another account it is `other`, even if both found it with no mark at the same moment. A later end can be another account's.
   With another subscription's month still under way on the same account, as when two Apple Accounts share a sign-in, the new
   month's asks are added to what is left, and the later end holds for all of them.
6. **A pack:** its asks are added once, in one step with the scrambled number, times how many were bought at once. Told again
   it is the same answer as the first time, with nothing added.
7. If Apple can't be asked, it is 500 `down`, nothing is kept, and the phone tells it again later.
8. If `MONTH_ASKS` or `PACK_ASKS` is `0` when one is told, nothing is kept and it is 500: the person would get nothing for it.

**The pretend store.** Apple's real store is asked first. Only for someone in `TESTERS`, and only when the real one doesn't
know the number, its sandbox is asked the same thing. TestFlight buys there, and so does Apple's own reviewer. For them the sandbox is
asked after a 401 as well: people report that the real store answers so for an app that is not out yet. If the sandbox
doesn't know the number then, it is `down`.

**What is left open:** a purchase that is paid back is heard of only when its month ends, and a pack that was counted keeps its
asks. Apple can tell a server of refunds. That is not built.
With two subscriptions on one account, only the number told last is asked about again as the month ends. The other's renewal is
counted when the iPhone it was bought on tells it.

**`/v1/leave`** signs this phone out. **`/v1/forget`** deletes the account: every session of that address, any code
waiting, the subscription's number and the asks left from packs. The day's counts stay until the day after, and the month's asks
left and the subscription's scrambled number until the month ends, or deleting the account would be a way round the limits. Someone who
signs in again before that finds the month as they left it. An ask or a purchase still under way as the account is
deleted puts nothing back.

**Once a day** the server clears what the table above says is over, whatever else is wrong with its settings.

## On this Mac

`./force server` runs the same code on this Mac at `http://127.0.0.1:8787`, with a database in memory. Codes are
printed in the terminal and not sent, anyone can sign in and asks for free, and the models are made up: they repeat a line of the
message and cost nothing. With `--pay` nobody asks for free, and a made-up Apple says yes to any number, for whoever signed in
last: a month of 100 asks, a pack of 50. `./force server --real` asks the real ones, with the keys in `~/.config/force/engine.env`.
