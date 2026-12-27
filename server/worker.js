import { address, leave, sendCode, signedIn, signIn, terms } from "./door.js";
import { ask } from "./asks.js";
import { paid } from "./paid.js";

function clock(env)
{
    return env.now?.() ?? Date.now();
}

function settings(env)
{
    if (typeof env.SECRET !== "string" || env.SECRET.length < 32 || !address(env.FROM)
        || typeof env.DB?.prepare !== "function" || typeof env.DB?.batch !== "function"
        || typeof env.EMAIL?.send !== "function" || typeof env.DOOR?.limit !== "function"
        || (env.GUESTS !== undefined && typeof env.GUESTS !== "string")
        || (env.fetch !== undefined && typeof env.fetch !== "function")) {
        throw new Error("settings: down");
    }
    for (const name of ["ANTHROPIC_API_KEY", "OPENAI_API_KEY", "CLAUDE_MODEL", "GPT_MODEL", "FREE", "TESTERS", "APPLE_KEY", "APPLE_KEY_ID", "APPLE_ISSUER"]) {
        if (env[name] !== undefined && typeof env[name] !== "string") {
            throw new Error("settings: down");
        }
    }
    const now = clock(env);
    if (!Number.isSafeInteger(now) || now < 0) {
        throw new Error("settings: down");
    }
}

// One home on IPv6 has a whole /64 of addresses, so that much of one counts as one.
function network(address)
{
    if (!address.includes(":")) {
        return address;
    }
    const [front, back] = address.split("::").map(part => part.split(":").filter(Boolean));
    const zeros = back ? Array(Math.max(0, 8 - front.length - back.length)).fill("0") : [];
    return [...front, ...zeros, ...(back ?? [])].slice(0, 4).map(group => parseInt(group, 16).toString(16)).join(":");
}

// A phone that hangs up would stop the work halfway, with an ask taken and not given back.
function finished(work, ctx)
{
    ctx.waitUntil(work.catch(() => {}));
    return work;
}

function reply(status, body)
{
    return Response.json(body, { status, headers: { "cache-control": "no-store" } });
}

async function readBody(request)
{
    if (!request.body) {
        return null;
    }
    const reader = request.body.getReader();
    const chunks = [];
    let size = 0;
    try {
        while (true) {
            const { done, value } = await reader.read();
            if (done) {
                break;
            }
            size += value.byteLength;
            if (size > 100000) {
                reader.cancel().catch(() => {});
                return null;
            }
            chunks.push(value);
        }
        const bytes = new Uint8Array(size);
        let at = 0;
        for (const chunk of chunks) {
            bytes.set(chunk, at);
            at += chunk.byteLength;
        }
        const body = JSON.parse(new TextDecoder("utf-8", { fatal: true }).decode(bytes));
        return body !== null && typeof body === "object" && !Array.isArray(body) ? body : null;
    } catch {
        return null;
    } finally {
        reader.releaseLock();
    }
}

export default {
    async fetch(request, env, ctx) {
        try {
            settings(env);
            const path = new URL(request.url).pathname;
            const door = path === "/v1/code" || path === "/v1/session";
            if (request.method !== "POST" || !(door || ["/v1/ask", "/v1/paid", "/v1/leave", "/v1/forget"].includes(path))) {
                return reply(404, { why: "bad" });
            }
            if (door) {
                const asked = await env.DOOR.limit({ key: network(request.headers.get("cf-connecting-ip") ?? "local") });
                if (!asked.success) {
                    return reply(429, { why: "wait" });
                }
            }
            // Signing out and deleting the account need nothing sent.
            const leaving = path === "/v1/leave" || path === "/v1/forget";
            const body = leaving ? null : path === "/v1/paid" && !request.body ? {} : await readBody(request);
            // What was sent can take a while to arrive, past midnight or past signing out. So the time, and who is
            // signed in, are looked at once it is all here.
            const now = clock(env);
            const session = door ? null : await signedIn(request, env, now);
            if (!door && !session) {
                return reply(401, { why: "out" });
            }
            if (leaving) {
                await leave(session, env, path === "/v1/forget");
                return reply(200, {});
            }
            if (path === "/v1/paid") {
                const allowed = await env.DOOR.limit({ key: `paid:${session.mail}` });
                if (!allowed.success) {
                    return reply(429, { why: "wait" });
                }
                const result = await finished(paid(body, session, env, clock(env)), ctx);
                return reply(result.status, result.body);
            }
            if (body === null) {
                return reply(400, { why: "bad" });
            }
            if (door) {
                const mail = address(body.mail);
                if (!mail || (path === "/v1/session" && (typeof body.code !== "string" || !Number.isSafeInteger(body.terms)))) {
                    return reply(400, { why: "bad" });
                }
                if (path === "/v1/code") {
                    return await sendCode(mail, env, ctx, now) ? reply(200, {}) : reply(429, { why: "wait" });
                }
                if (body.terms !== terms) {
                    return reply(426, { why: "old" });
                }
                // Not a code at all is a code that is wrong. It can't be right, so it costs no try.
                const token = /^[0-9]{6}$/.test(body.code) && await signIn(mail, body.code, env, now);
                return token ? reply(200, { token }) : reply(401, { why: "code" });
            }
            // Finding who is signed in takes a moment as well, so the day is read once more.
            const result = await finished(ask(body, session, env, clock(env)), ctx);
            return reply(result.status, result.body);
        } catch {
            console.error("server: down");
            return reply(500, { why: "down" });
        }
    },
    scheduled(event, env, ctx) {
        ctx.waitUntil(Promise.resolve().then(async () => {
            // The clearing needs the database and nothing else, so another setting that is wrong can't stop it.
            const now = clock(env);
            const day = Math.floor(now / 86400000);
            await env.DB.batch([
                env.DB.prepare("DELETE FROM codes WHERE day < ? AND expires <= ?").bind(day, now),
                env.DB.prepare("DELETE FROM sessions WHERE expires <= ? OR terms <> ?").bind(now, terms),
                env.DB.prepare("DELETE FROM asks WHERE day < ?").bind(day),
                env.DB.prepare("DELETE FROM months WHERE until <= ?").bind(now),
                env.DB.prepare(`DELETE FROM paid WHERE pack = 0 AND until <= ?
                    AND (purchase IS NULL OR until <= ?) AND (day < ? OR today = 0)`)
                    .bind(now, now - 90 * 86400000, day),
                env.DB.prepare("UPDATE paid SET day = ?, today = 0 WHERE day < ?").bind(day, day)
            ]);
        }).catch(() => { console.error("server: down"); }));
    }
};
