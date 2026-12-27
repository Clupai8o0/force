# Each person pays for Force Engine

**Decided on 27 Dec 2026: nobody but the owner uses the server until people can pay for themselves (D52), and they pay in the
App Store, by the month or by the pack (D53).** This is why, and what it still needs.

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

## What was decided (D53)

- **A monthly subscription and packs of asks, side by side, sold on the iPhone first.** The owner ticked both. The month's asks
  are used first, then the pack's.
- **Android uses what was bought on the iPhone,** by signing in with the same address, and sells nothing. That keeps
  "no libraries" true. Someone with only an Android phone uses a key of their own until that is looked at again.
- **A number of asks a month, not a day.** At 4.99 US dollars about 4.24 is left. 100 asks at 4 cents is about 4. The number is a
  setting of the server and the price is set in the store, so neither holds up the building.
- **Said on the screen before anyone pays:** opening the app uses an ask. So a pack runs down on its own.
- **The owner is let in free,** by a list in the server's settings. A key of your own stays free for everyone.
- **Force never asks anyone to pay.** The one way to the paying screen is a tap in Force Engine's Settings. With no asks
  left the record's own sentence is shown, as at today's limit.

## How it works

The rules are in `spec/SERVER.md` (`/v1/paid`, Counting), `spec/ENGINE.md` (Buying asks) and `spec/SCREENS.md` (Buying asks).
In short: the phone buys from Apple with a mark that ties the purchase to the account, tells the server Apple's number for it,
the server asks Apple, and only then is the purchase marked as handed over. Web Crypto signs the question to Apple, so there
are still no packages.

## In order

1. Owner: ask Apple for Screen Time in a release build. It can be asked for now.
2. The rules in `spec/SERVER.md`, `spec/ENGINE.md` and `spec/SCREENS.md`, then the cases, then the server and both phones,
   tested here against a made-up Apple and Xcode's pretend store.
3. The server online with the owner's address alone ([engine-server.md](engine-server.md)). Real answers read and their cost seen.
4. The listing of Force, then of Force Engine with the subscription, the privacy page and the terms.
5. `GUESTS` opened to anyone.

## What selling needs at Apple

- The Paid Apps agreement, with bank and tax details, and the Small Business Program.
- Two things to sell, named exactly `com.clupai.force.engine.month` (a subscription, one month, Family Sharing and the grace period
  off) and `com.clupai.force.engine.pack` (a consumable).
- A key for in-app purchases, for the server: `APPLE_KEY`, `APPLE_KEY_ID`, `APPLE_ISSUER`.
- A privacy page and terms of use, on the listing and linked from the paying screen. Neither is written.
- **A way in for Apple's reviewer.** They can't read a code sent by email, and their purchases are pretend ones. They need an
  address they can open, in `GUESTS` and `TESTERS`, or another way that is not decided.

## Not decided

- **The price, and the number of asks in a month and in a pack.** After real answers. Both numbers are `0` in the settings until then.
- **Android selling it too,** with Google's library in Force Engine. Force would stay without.
- **Refunds.** The server hears of one only when the month ends, and never of a pack's. Apple can tell it. Not built.
- **How Apple's reviewer gets in** (above).
