# Turning Force Engine's server on

**Decided on 27 Dec 2026 (D49 to D53). The rules are in [`spec/SERVER.md`](../spec/SERVER.md).** This is only what
is left before a person can sign in. Nothing is running anywhere yet, and no phone has an address for it.

## What it needs from the owner

| Step | Why |
|---|---|
| A Cloudflare account on the Workers Paid plan | the free plan sends email only to your own checked addresses |
| A domain set up for sending there, with **Enable email preview** turned off for it | the code has to come from an address of yours, and the preview is on for a new domain and keeps each email for about 7 days |
| A key each from Anthropic and OpenAI, made for the server alone | so it can be ended without touching any other |
| A monthly spending limit on both keys' accounts | the last stop, if the server's own limits were wrong |
| The first screen's words read and agreed | other people will rely on them. They are in [`spec/SCREENS.md`](../spec/SCREENS.md), Signing in |
| Nothing on who may sign in | it is the owner's address alone until people can pay (D52) |

## Then, in order

1. Make the database, put its id in `server/wrangler.jsonc`, and run `server/schema.sql` on it.
2. Set the secrets: `SECRET`, both keys, and the owner's address in `GUESTS` and in `FREE` (without it in `FREE`,
   the owner is asked to pay). Set `FROM`. Keep `SECRET` somewhere safe: once anyone has paid it can't change.
3. Deploy, and put the address in both apps' builds.
4. One line, one review and one talk from each phone, read by the owner. These are the first real answers.
5. Look at the server's log and its five tables: fixed words and scrambled text, nothing else. Open one failed
   request's whole log entry and look for `cf-connecting-ip`. If it is there, turn `observability` off.
6. Add nobody else to `GUESTS` until people can pay (D52, [engine-paying.md](engine-paying.md)).
7. Before `GUESTS` is ever `*`: decide what counts as one person. `me+1@` and `me+2@` are one mailbox and two people
   to the server, each with their own 15 asks. The limit for everybody holds either way.

## Not decided

- **The price,** and how many asks a month and a pack bring (D53): [engine-paying.md](engine-paying.md).
- **A privacy page.** Both stores ask for one, and Force Engine would need it before it is listed.
- **An age limit,** and what people in countries with their own rules on this have to be told.
- **The same question for a key of your own.** Settings says where the words go, and saving a key is taken as the
  yes. Apple's rule 5.1.2(i) asks for permission before personal data goes to an AI company, so a listing may need
  the first screen there too.
