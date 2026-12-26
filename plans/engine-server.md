# A server for Force Engine's key (D47)

**Proposed on 27 Dec 2026. Nothing here is built or decided.** D47 says the account, the key's place and who
pays are decided first, and D38 adds what other people are told. Each gets its own number in `FORCE-V2.md`.
This is what to decide, with a pick for each.

**In one line:** a tiny server holds the key and passes one message to Claude or GPT. The phones do everything
else as they do now. Force itself stays off the network.

## To decide

| | Pick | Instead of | Why |
|---|---|---|---|
| Account | None. One code per phone, made by the owner, typed once in Settings | Sign in with Apple or Google | Only the owner uses it. Sign-in is a later decision, for when other people do |
| Where the key is kept | A small hosted service, as one of its secrets | The home lab, over Tailscale | Works anywhere, and does not need a machine at home to be on |
| Who pays | The owner, with a limit a day on the server | Each person | One person, few asks. Without a limit a leaked code could spend freely |
| What other people are told | Nobody but the owner gets a code. Their consent is decided before anyone else does, and D38 is changed to say so | Deciding the words now | D38 wants this settled before a server is built. An owner-only server has nobody to ask |

## How it would work

- The phone sends the ask's message, the same text `What is sent` shows, its code, and which one to ask: Claude
  or GPT, with the model name typed in Settings (D41).
- The server adds the fixed rules (`engine/prompt.js`) and the key, asks that one model once, and sends the words
  back. It never tries again or goes on to the next model by itself: the phone decides that by the rules it has
  now. After the app has left, a second try still goes on, and no other model is asked (D45).
- The rules come from the server, which makes a stolen code less useful but not harmless. The day's limit, and
  turning the code off, are what stop it.
- The phone checks the words as it does today, and falls back to the record's own sentence.
- A code can be turned off on its own. The server keeps the count of asks for the day, and nothing that was
  said: no message, no answer, no habit name, in a log or anywhere else.
- A phone with its own key goes on using that. Nothing is taken away.

## What changes

| Where | What |
|---|---|
| `spec/ENGINE.md` first | the request, the code, the limit, and two new `why` words: code refused, limit reached |
| `engine/server.js` | new and small. The engine's other files need nothing from Node except `cli.js`, so they can be used as they are |
| Both phones | one more way to ask, beside Claude and GPT, and one row in Settings |
| Words on screen | `What leaves this phone` has to name the server |

## Before anyone but the owner uses it

What they are told and asked before their habit names leave the phone, and sign-in. Both are decided before
the first such code is made.

## Done when

- Every case in `engine/cases.json` still passes in all three engines.
- Tests cover a wrong code, a code turned off, the day's limit, and a provider that is down.
- A search of the server's logs after a test finds no habit name and no key.
- One real ask from each phone has been read by the owner.
