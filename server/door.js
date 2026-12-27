// Which wording of Before you sign in (spec/SCREENS.md) a sign-in has to have agreed to.
export const terms = 2;

const utf8 = new TextEncoder();
let saved;

function secretState(secret)
{
    if (saved?.secret !== secret) {
        saved = {
            secret,
            key: crypto.subtle.importKey("raw", utf8.encode(secret), { name: "HMAC", hash: "SHA-256" }, false, ["sign", "verify"])
        };
    }
    return saved;
}

export async function scramble(secret, kind, value)
{
    const bytes = await crypto.subtle.sign("HMAC", await secretState(secret).key, utf8.encode(`${kind}:${value}`));
    return Array.from(new Uint8Array(bytes), byte => byte.toString(16).padStart(2, "0")).join("");
}

export function address(value)
{
    if (typeof value !== "string") {
        return null;
    }
    const mail = value.trim().toLowerCase();
    const parts = mail.split("@");
    if (mail.length > 254 || parts.length !== 2 || !/^[a-z0-9!#$%&'*+\-/=?^_`{|}~]+(?:\.[a-z0-9!#$%&'*+\-/=?^_`{|}~]+)*$/.test(parts[0])) {
        return null;
    }
    const labels = parts[1].split(".");
    return labels.length > 1 && labels.every(label => /^[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?$/.test(label)) ? mail : null;
}

function guests(setting)
{
    return (setting ?? "").split(",").map(address).filter(Boolean);
}

function anyone(setting)
{
    return setting?.trim() === "*";
}

function allows(mail, env)
{
    return anyone(env.GUESTS) || guests(env.GUESTS).includes(mail);
}

export async function allowsHash(mail, env, setting = env.GUESTS)
{
    if (anyone(setting)) {
        return true;
    }
    const state = secretState(env.SECRET);
    state.lists ??= new Map();
    if (!state.lists.has(setting)) {
        state.lists.set(setting, Promise.all(guests(setting).map(value => scramble(env.SECRET, "mail", value))).then(values => new Set(values)));
    }
    return (await state.lists.get(setting)).has(mail);
}

function digits()
{
    const bytes = new Uint32Array(1);
    do {
        crypto.getRandomValues(bytes);
    } while (bytes[0] >= 4294000000);
    return String(bytes[0] % 1000000).padStart(6, "0");
}

export async function sendCode(mail, env, ctx, now)
{
    const day = Math.floor(now / 86400000);
    const code = digits();
    const hash = await scramble(env.SECRET, "mail", mail);
    const scrambled = await scramble(env.SECRET, "code", code);
    const sent = await env.DB.prepare(`
        INSERT INTO codes (mail, code, expires, tries, sent, day, count)
        SELECT ?, ?, ?, 0, ?, ?, 1
        WHERE CASE WHEN ? THEN (SELECT COALESCE(SUM(count), 0) FROM codes WHERE day = ?) < 100 ELSE 1 END
        ON CONFLICT(mail) DO UPDATE SET
            code = excluded.code, expires = excluded.expires, tries = 0,
            sent = excluded.sent, day = excluded.day,
            count = CASE WHEN codes.day = excluded.day THEN codes.count + 1 ELSE 1 END
        WHERE codes.sent <= excluded.sent - 60000 AND (codes.day <> excluded.day OR codes.count < 5)
        RETURNING mail
    `).bind(hash, scrambled, now + 600000, now, day, anyone(env.GUESTS) ? 1 : 0, day).first();
    if (!sent) {
        return false;
    }
    ctx.waitUntil(new Promise(resolve => setTimeout(resolve, 0)).then(async () => {
        if (allows(mail, env)) {
            await env.EMAIL.send({
                from: env.FROM,
                to: mail,
                subject: "Your Force Engine code",
                text: `${code}\n\nType it in Force Engine to sign in. It works for 10 minutes. If you didn't ask for this, you can ignore it.`
            });
        }
    }).catch(() => { console.error("mail: failed"); }));
    return true;
}

export async function signIn(mail, code, env, now)
{
    const hash = await scramble(env.SECRET, "mail", mail);
    const row = await env.DB.prepare(`
        UPDATE codes SET tries = tries + 1
        WHERE mail = ? AND code IS NOT NULL AND expires > ? AND tries < 5 RETURNING code
    `).bind(hash, now).first();
    const bytes = Uint8Array.from((row?.code ?? "00".repeat(32)).match(/../g), byte => parseInt(byte, 16));
    // Web Crypto compares the HMAC inside the cryptographic implementation.
    const right = await crypto.subtle.verify("HMAC", await secretState(env.SECRET).key, bytes, utf8.encode(`code:${code}`));
    if (!row || !right) {
        return null;
    }
    if (!allows(mail, env)) {
        return null;
    }
    const token = btoa(String.fromCharCode(...crypto.getRandomValues(new Uint8Array(32))))
        .replaceAll("+", "-").replaceAll("/", "_").replaceAll("=", "");
    const scrambled = await scramble(env.SECRET, "token", token);
    // One transaction, so a second sign-in with this code, or deleting the account, can't fall between the two.
    const [made] = await env.DB.batch([
        env.DB.prepare(`
            INSERT INTO sessions (token, mail, terms, day, expires)
            SELECT ?, mail, ?, ?, ? FROM codes WHERE mail = ? AND code = ? AND expires > ? RETURNING token
        `).bind(scrambled, terms, Math.floor(now / 86400000), now + 180 * 86400000, hash, row.code, now),
        env.DB.prepare("UPDATE codes SET code = NULL, expires = 0 WHERE mail = ? AND code = ?").bind(hash, row.code)
    ]);
    return made.results.length > 0 ? token : null;
}

export async function signedIn(request, env, now)
{
    const bearer = /^Bearer ([A-Za-z0-9_-]{43})$/.exec(request.headers.get("authorization") ?? "");
    if (!bearer) {
        return null;
    }
    const token = await scramble(env.SECRET, "token", bearer[1]);
    const row = await env.DB.prepare("SELECT token, mail FROM sessions WHERE token = ? AND terms = ? AND expires > ?")
        .bind(token, terms, now).first();
    return row && await allowsHash(row.mail, env) ? row : null;
}

export async function leave(session, env, forget)
{
    if (forget) {
        await env.DB.batch([
            env.DB.prepare("DELETE FROM sessions WHERE mail = ?").bind(session.mail),
            // Keep the day's send count after erasing the waiting code.
            env.DB.prepare("UPDATE codes SET code = NULL, expires = 0, tries = 5 WHERE mail = ?").bind(session.mail),
            env.DB.prepare("UPDATE paid SET purchase = NULL, pack = 0, looked = 0, deleted = deleted + 1 WHERE mail = ?").bind(session.mail)
        ]);
    } else {
        await env.DB.prepare("DELETE FROM sessions WHERE token = ?").bind(session.token).run();
    }
}
