import { allowsHash, scramble } from "./door.js";
import { purchase } from "./apple.js";

export function limit(value)
{
    const count = typeof value === "number" ? value : typeof value === "string" && /^\d+$/.test(value) ? Number(value) : 0;
    return Number.isSafeInteger(count) && count >= 0 ? count : 0;
}

export async function buyer(secret, mail)
{
    const bytes = Uint8Array.from((await scramble(secret, "buyer", mail)).match(/../g).slice(0, 16), byte => parseInt(byte, 16));
    bytes[6] = (bytes[6] & 15) | 64;
    bytes[8] = (bytes[8] & 63) | 128;
    const text = Array.from(bytes, byte => byte.toString(16).padStart(2, "0")).join("");
    return `${text.slice(0, 8)}-${text.slice(8, 12)}-${text.slice(12, 16)}-${text.slice(16, 20)}-${text.slice(20)}`;
}

async function lockKey(secret)
{
    const bytes = Uint8Array.from((await scramble(secret, "lock", "purchase")).match(/../g), byte => parseInt(byte, 16));
    return crypto.subtle.importKey("raw", bytes, "AES-GCM", false, ["encrypt", "decrypt"]);
}

export async function lock(secret, number)
{
    const iv = crypto.getRandomValues(new Uint8Array(12));
    const encrypted = await crypto.subtle.encrypt({ name: "AES-GCM", iv }, await lockKey(secret), new TextEncoder().encode(number));
    const bytes = new Uint8Array(12 + encrypted.byteLength);
    bytes.set(iv);
    bytes.set(new Uint8Array(encrypted), 12);
    return btoa(String.fromCharCode(...bytes));
}

export async function unlock(secret, text)
{
    const bytes = Uint8Array.from(atob(text), char => char.charCodeAt(0));
    const clear = await crypto.subtle.decrypt({ name: "AES-GCM", iv: bytes.subarray(0, 12) }, await lockKey(secret), bytes.subarray(12));
    return new TextDecoder("utf-8", { fatal: true }).decode(clear);
}

function failure(why)
{
    return { status: { bad: 400, out: 401, other: 403, none: 409, over: 410, down: 500, day: 429, pay: 402 }[why], body: { why } };
}

async function row(session, env)
{
    return env.DB.prepare("SELECT * FROM paid WHERE mail = ?").bind(session.mail).first();
}

async function exists(session, env)
{
    return env.DB.prepare("SELECT token FROM sessions WHERE token = ? AND mail = ?").bind(session.token, session.mail).first();
}

async function count(product, value, session, env, now)
{
    const size = limit(product === "month" ? env.MONTH_ASKS : env.PACK_ASKS);
    if (size === 0 || (product === "pack" && !Number.isSafeInteger(size * value.quantity))) {
        return failure("down");
    }
    const day = Math.floor(now / 86400000);
    if (product === "month") {
        const locked = await lock(env.SECRET, value.originalTransactionId);
        const number = await scramble(env.SECRET, "month", value.originalTransactionId);
        const end = value.expiresDate;
        const signed = "EXISTS (SELECT 1 FROM sessions WHERE token = ? AND mail = ?)";
        const [, , , held] = await env.DB.batch([
            // A month nobody was given yet. What is left of the one before goes, unless another subscription still runs.
            env.DB.prepare(`
                INSERT INTO paid (mail, purchase, until, month, pack, looked, day, today)
                SELECT ?, NULL, ?, ?, 0, 0, ?, 0
                WHERE NOT EXISTS (SELECT 1 FROM months WHERE number = ? AND until >= ?) AND ${signed}
                ON CONFLICT(mail) DO UPDATE SET until = MAX(paid.until, excluded.until),
                    month = excluded.month + CASE WHEN EXISTS (SELECT 1 FROM months WHERE mail = excluded.mail AND number <> ? AND until > ?)
                        THEN paid.month ELSE 0 END
            `).bind(session.mail, end, size, day, number, end, session.token, session.mail, number, now),
            env.DB.prepare(`
                INSERT INTO months (number, mail, until) SELECT ?, ?, ? WHERE ${signed}
                ON CONFLICT(number) DO UPDATE SET mail = excluded.mail, until = excluded.until WHERE excluded.until > months.until
            `).bind(number, session.mail, end, session.token, session.mail),
            env.DB.prepare(`
                UPDATE paid SET purchase = ?, looked = ? WHERE mail = ? AND ${signed}
                    AND EXISTS (SELECT 1 FROM months WHERE number = ? AND mail = ?)
            `).bind(locked, now, session.mail, session.token, session.mail, number, session.mail),
            env.DB.prepare("SELECT mail FROM months WHERE number = ?").bind(number)
        ]);
        if (held.results[0] && held.results[0].mail !== session.mail) {
            return failure("other");
        }
    } else {
        const number = await scramble(env.SECRET, "pack", value.transactionId);
        await env.DB.batch([
            env.DB.prepare(`
                INSERT INTO paid (mail, purchase, until, month, pack, looked, day, today)
                SELECT ?, NULL, 0, 0, ?, 0, ?, 0
                WHERE NOT EXISTS (SELECT 1 FROM packs WHERE number = ?)
                    AND EXISTS (SELECT 1 FROM sessions WHERE token = ? AND mail = ?)
                ON CONFLICT(mail) DO UPDATE SET pack = paid.pack + excluded.pack
            `).bind(session.mail, size * value.quantity, day, number, session.token, session.mail),
            env.DB.prepare(`
                INSERT INTO packs (number) SELECT ? WHERE NOT EXISTS (SELECT 1 FROM packs WHERE number = ?)
                    AND EXISTS (SELECT 1 FROM sessions WHERE token = ? AND mail = ?)
            `).bind(number, number, session.token, session.mail)
        ]);
    }
    return null;
}

async function check(product, number, session, env, now)
{
    if (!limit(product === "month" ? env.MONTH_ASKS : env.PACK_ASKS)) {
        return failure("down");
    }
    const value = await purchase(product, number, await buyer(env.SECRET, session.mail), env, now,
        await allowsHash(session.mail, env, env.TESTERS ?? ""));
    if (value.why) {
        return failure(value.why);
    }
    return count(product, value, session, env, now);
}

// Null when the month may be counted on as it is kept: it is under way, there is none, a month brings nothing now, or
// Apple was asked and has said.
async function renew(session, env, now, wait)
{
    const kept = await row(session, env);
    if (!limit(env.MONTH_ASKS) || !kept?.purchase || kept.until > now || (wait && kept.looked >= kept.until && kept.looked > now - 3600000)) {
        return null;
    }
    const result = await check("month", await unlock(env.SECRET, kept.purchase), session, env, now);
    // `other` is a no as well: subscribing again with another sign-in moves Apple's number for it to that one.
    if (![403, 409, 410].includes(result?.status)) {
        return result;
    }
    await env.DB.prepare("UPDATE paid SET looked = ? WHERE mail = ? AND purchase = ?").bind(now, session.mail, kept.purchase).run();
    return null;
}

export async function paid(body, session, env, now)
{
    const free = await allowsHash(session.mail, env, env.FREE ?? "");
    if (free && !body?.product && !body?.purchase) {
        return { status: 200, body: { free: true } };
    }
    if (!body || ((body.product !== undefined || body.purchase !== undefined)
        && (!["month", "pack"].includes(body.product) || typeof body.purchase !== "string" || !/^\d{1,40}$/.test(body.purchase)))) {
        return failure("bad");
    }
    const result = body.product ? await check(body.product, body.purchase, session, env, now) : await renew(session, env, now, false);
    if (result) {
        return result;
    }
    if (!await exists(session, env)) {
        return failure("out");
    }
    if (free) {
        return { status: 200, body: { free: true } };
    }
    const kept = await row(session, env);
    const running = kept && kept.until > (env.now?.() ?? Date.now());
    return { status: 200, body: {
        free: false, buyer: await buyer(env.SECRET, session.mail),
        until: running ? kept.until : null, month: running ? kept.month : 0, pack: kept?.pack ?? 0,
        sizes: { month: limit(env.MONTH_ASKS), pack: limit(env.PACK_ASKS) }
    } };
}

export async function take(session, env, now)
{
    const refreshed = await renew(session, env, now, true);
    if (refreshed) {
        return refreshed;
    }
    now = env.now?.() ?? Date.now();
    const day = Math.floor(now / 86400000);
    const each = limit(env.ASKS_EACH);
    const month = await env.DB.prepare(`
        UPDATE paid SET month = month - 1, day = ?, today = CASE WHEN day = ? THEN today + 1 ELSE 1 END
        WHERE mail = ? AND until > ? AND month > 0 AND (day <> ? OR today < ?) AND ? > 0
            AND EXISTS (SELECT 1 FROM sessions WHERE token = ? AND mail = ?) RETURNING until, deleted
    `).bind(day, day, session.mail, now, day, each, each, session.token, session.mail).first();
    if (month) {
        return { source: "month", until: month.until, deleted: month.deleted };
    }
    const pack = await env.DB.prepare(`
        UPDATE paid SET pack = pack - 1, day = ?, today = CASE WHEN day = ? THEN today + 1 ELSE 1 END
        WHERE mail = ? AND pack > 0 AND (day <> ? OR today < ?) AND ? > 0
            AND EXISTS (SELECT 1 FROM sessions WHERE token = ? AND mail = ?) RETURNING deleted
    `).bind(day, day, session.mail, day, each, each, session.token, session.mail).first();
    if (pack) {
        return { source: "pack", deleted: pack.deleted };
    }
    if (!await exists(session, env)) {
        return failure("out");
    }
    const kept = await row(session, env);
    return failure(kept && ((kept.until > now && kept.month > 0) || kept.pack > 0) ? "day" : "pay");
}

// Signing out meanwhile changes nothing here. Deleting the account does: `deleted` has gone up.
export async function giveBack(taken, session, env)
{
    await env.DB.prepare(`
        UPDATE paid SET ${taken.source} = ${taken.source} + 1 WHERE mail = ? AND deleted = ?
            ${taken.source === "month" ? "AND until = ?" : ""}
    `).bind(session.mail, taken.deleted, ...(taken.source === "month" ? [taken.until] : [])).run();
}
