# Turning Force Engine's server on

**Decided on 27 Dec 2026 (D49 to D51). The rules are in [`spec/SERVER.md`](../spec/SERVER.md).** This is only what
is left before a person can sign in. Nothing is running anywhere yet, and no phone has an address for it.

## What it needs from the owner

| Step | Why |
|---|---|
| A Cloudflare account on the Workers Paid plan | the free plan sends email only to your own checked addresses |
| A domain set up for sending there | the code has to come from an address of yours |
| A key each from Anthropic and OpenAI, made for the server alone | so it can be ended without touching any other |
| A monthly spending limit on both keys' accounts | the last stop, if the server's own limits were wrong |
| The first screen's words read and agreed | other people will rely on them. They are in [`spec/SCREENS.md`](../spec/SCREENS.md), Signing in |
| The addresses that may sign in | nobody can until they are listed |

## Then, in order

1. Make the database, put its id in `server/wrangler.jsonc`, and run `server/schema.sql` on it.
2. Set the secrets: `SECRET`, both keys, `GUESTS` with the owner's address only. Set `FROM`.
3. Deploy, and put the address in both apps' builds.
4. One line, one review and one talk from each phone, read by the owner. These are the first real answers.
5. Look at the server's log and its three tables: fixed words and scrambled text, nothing else.
6. Only then add other people to `GUESTS`.

## Not decided

- **Paying for yourself** (D51): the price, and how. It comes with the store listings.
- **A privacy page.** Both stores ask for one, and Force Engine would need it before it is listed.
- **An age limit,** and what people in countries with their own rules on this have to be told.
- **The same question for a key of your own.** Settings says where the words go, and saving a key is taken as the
  yes. Apple's rule 5.1.2(i) asks for permission before personal data goes to an AI company, so a listing may need
  the first screen there too.
