# Each person pays for Force Engine

**Decided on 27 Dec 2026 (D52): nobody but the owner uses the server until people can pay for themselves.** How they
pay is not decided. This is the pick, why, and what it needs. **Nothing of it is built.**

## What the stores allow (their own pages, read 27 Dec 2026)

| | iPhone | Android |
|---|---|---|
| Must a listed app sell through the store? | Yes, outside the US. Things bought elsewhere may be used too, if the app sells them as well (3.1.1, 3.1.3(b)) | Yes, except where Google lets an app send people to another way to pay |
| What the store keeps of a subscription | 15%, once signed up for the Small Business Program | 15% |
| What selling needs in the app | Nothing new: StoreKit is part of iOS | Google's billing library, which brings about ten more, one of them Google's own reporting |
| May the app only use what was bought elsewhere? | No, see above | Yes |
| Can someone pay before the app is listed? | No. In TestFlight buying is only pretend | Only someone in one of Google's test groups |

So paying waits on the listings, and Force Engine is no use without Force. **Force has to be in the store first.** On the
iPhone that needs Apple's yes to Screen Time in a release build, which the account's owner asks for.

## What an ask costs

Not known yet: no real model has answered. The rules and a week of habits are about 1,500 tokens to read. A guess of
1,500 to write, the model's thinking included, makes one ask to Claude 3 to 5 US cents and one to GPT twice that. The most
one ask can ever cost is about 35 cents (Claude) or 1.05 dollars (GPT). **Read real answers, and what they cost, before
setting a price.**

## The pick

- **One monthly subscription, sold on the iPhone first.** One thing to buy, no sizes, no trial. A pack of asks fits worse:
  opening the app asks for the day's line, so a pack would run down without a tap, and Apple says bought credits may not
  run out by date.
- **Android uses what was bought on the iPhone,** by signing in with the same address, and sells nothing yet. That keeps
  "no libraries" true. Someone with only an Android phone uses a key of their own until that is looked at again.
- **A number of asks a month, not a day.** At 4.99 US dollars about 4.24 is left. 100 asks at 4 cents is about 4. The number is a
  setting of the server and the price is set in the store, so neither holds up the building.
- **The owner is let in free,** by a list in the server's settings. A key of your own stays free for everyone.
- **Force never asks anyone to pay.** The one way to the paying screen is a tap in Force Engine's Settings. With no asks
  left the record's own sentence is shown, as at today's limit.

## How it would work

1. Signed in, Settings shows what a month costs, as the store says it, with `Subscribe` and `Restore`.
2. The phone buys it from Apple, marked with a number the server made from the account, so it can't be used for a second one.
3. The phone sends the purchase's number to the server (`/v1/paid`). The server asks Apple if it is real, for this app and
   this account, and until when. Web Crypto can sign that question, so there are still no packages.
4. The server keeps the end date, the count of asks this month, and the purchase's number locked with `SECRET`, which it
   needs to ask Apple again after each month. It keeps no name, card or price.
5. `/v1/ask` looks at that before it asks a model. Not paid is its own answer.

What changes with it: the first screen's words (what is kept), so `terms` becomes `2`; `Delete account` has to say that it
does not end the subscription, and open where that is done; the limit for everybody has to grow with who pays, or it shuts
out people who have.

## In order

1. Owner: how people pay (below). Owner: ask Apple for Screen Time in a release build. It can be asked for now.
2. The rules in `spec/SERVER.md`, `spec/ENGINE.md` and `spec/SCREENS.md`, then the cases, then the server and both phones,
   tested here against a made-up Apple and Xcode's pretend store.
3. The server online with the owner's address alone ([engine-server.md](engine-server.md)). Real answers read and their cost seen.
4. The listing of Force, then of Force Engine with the subscription, the privacy page and the terms.
5. `GUESTS` opened to anyone.

## Not decided

- **How people pay.** The pick is above. The others: packs of asks in the stores; or a web page that takes cards, for
  people the owner knows, before any listing. The page is the quickest to build, and a listed app could not point to it
  outside the US.
- **The price and the number of asks.** After real answers.
- **Android selling it too,** with Google's library in Force Engine. Force would stay without.
- **A refund.** The server would hear of it only when the month ends.
