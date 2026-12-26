# A server for Force Engine's key (D47)

**Proposed on 27 Dec 2026. Nothing here is built or decided.** D47 says the account, the key's place and who
pays are decided first, each with its own number in `FORCE-V2.md`. This is what to decide, with a pick for each.

**In one line:** a tiny server holds the key and passes one message to Claude or GPT. The phones do everything
else as they do now. Force itself stays off the network.

## To decide

| | Pick | Instead of | Why |
|---|---|---|---|
| Account | None. One code per phone, made by the owner, typed once in Settings | Sign in with Apple or Google | Only the owner uses it. Sign-in is a later decision, for when other people do |
| Where the key is kept | A small hosted service, as one of its secrets | The home lab, over Tailscale | Works anywhere, and does not need a machine at home to be on |
| Who pays | The owner, with a limit a day on the server | Each person | One person, few asks. Without a limit a leaked code could spend freely |

## How it would work

- The phone sends the ask's message, the same text `What is sent` shows, and its code.
- The server adds the fixed rules (`engine/prompt.js`) and the key, asks Claude and then GPT, and sends the
  words back. The rules come from the server so a code can't be used to ask for anything else at will.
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

What they are told and asked before their habit names leave the phone (D38), and sign-in. Neither is part of this.

## Done when

- Every case in `engine/cases.json` still passes in all three engines.
- Tests cover a wrong code, a code turned off, the day's limit, and a provider that is down.
- A search of the server's logs after a test finds no habit name and no key.
- One real ask from each phone has been read by the owner.
