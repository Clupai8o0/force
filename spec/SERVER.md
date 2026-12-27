# The server

What Force Engine's server does (D49 to D51). It lets a person use the engine without a key of their own: they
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

- **Scrambled** is HMAC-SHA-256 with the server's `SECRET`, over the kind of thing and the thing itself
  (`mail:…`, `code:…`, `token:…`), so one can't stand in for another. Nothing in the database can be read
  back into an address, a code or a token without the secret.
- A day is a day in UTC. An ask counts on the day it is counted, not the day it started to arrive.
- **Never kept, and never logged:** a message, an answer, a habit name, an address, a code, a token, a network
  address, a key, or a provider's own text.
- **The log** holds fixed words only: which part failed and how, such as `claude: pay` or `mail: failed`. The
  host's own log of each request is off.

## Settings

| Name | Kind | What |
|---|---|---|
| `SECRET` | secret | 32 characters or more. Changing it signs everybody out |
| `ANTHROPIC_API_KEY`, `OPENAI_API_KEY` | secret | the owner's keys. A model with no key, or a blank one, answers `down` |
| `GUESTS` | secret | who can sign in: addresses, with commas between. `*` alone is anyone. Empty is nobody. The owner alone, until people can pay (D52) |
| `FROM` | plain | the address the code is sent from |
| `ASKS_EACH` | plain | asks a day for one person. `15` |
| `ASKS_ALL` | plain | asks a day for everybody together. `50` |
| `CLAUDE_MODEL`, `GPT_MODEL` | plain | the model names. Empty is the engine's own |
| `DB`, `EMAIL`, `DOOR` | bindings | the database, the email sender, and a limit by network address |

**Shut when unsure.** A `SECRET` that is missing or short, or a missing binding, answers every request with 500.
A limit that is not a whole number of 0 or more is `0`. So a slip in a setting costs nothing.

With both limits as above, the most a day can cost is about 60 US dollars, if every ask went to GPT and ran to its longest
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
| `/v1/ask` | `by`, `message` | `{ "text": "…" }` or `{ "why": "…" }` | 400 `bad`. 401 `out`. 429 `day` |
| `/v1/leave` | nothing | `{}` | 401 `out` |
| `/v1/forget` | nothing | `{}` | 401 `out` |

The last three carry `authorization: Bearer <token>`, and `out` comes before `bad`. For the last two nothing that is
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
a whole number. It has to be the server's own, which is `1`. Another is `old`, and is answered before the code is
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
4. The ask is counted, in one step that also looks at both limits. At either, `day`, and nobody is asked.
5. The model is asked with `rules` from `engine/prompt.js`, effort `medium`, for at most 55 seconds: the phone
   waits 60, so it hears the server's answer and not its own clock.
6. The words, or the one word for what went wrong, as in [ENGINE.md](ENGINE.md), The models. `auth` and `pay` are
   about the owner's account, not the person's, so they are logged and answered as `down`.

An ask is never given back once counted, whatever came of it. Two at once can't pass the limit between them.

**`/v1/leave`** signs this phone out. **`/v1/forget`** deletes the account: every session of that address and any code
waiting. The day's counts stay until the day after, scrambled as they were, or deleting the account would be a
way round the limits.

**Once a day** the server clears what the table above says is over, whatever else is wrong with its settings.

## On this Mac

`./force server` runs the same code on this Mac at `http://127.0.0.1:8787`, with a database in memory. Codes are
printed in the terminal and not sent, anyone can sign in, and the models are made up: they repeat a line of the
message and cost nothing. `./force server --real` asks the real ones, with the keys in `~/.config/force/engine.env`.
