import { address, leave, sendCode, signedIn, signIn, terms } from "./door.js";
import { ask } from "./asks.js";

function settings(env)
{
    if (typeof env.SECRET !== "string" || env.SECRET.length < 32 || !address(env.FROM)
        || typeof env.DB?.prepare !== "function" || typeof env.DB?.batch !== "function"
        || typeof env.EMAIL?.send !== "function" || typeof env.DOOR?.limit !== "function"
        || (env.GUESTS !== undefined && typeof env.GUESTS !== "string")
        || (env.fetch !== undefined && typeof env.fetch !== "function")) {
        throw new Error("settings: down");
    }
    for (const name of ["ANTHROPIC_API_KEY", "OPENAI_API_KEY", "CLAUDE_MODEL", "GPT_MODEL"]) {
        if (env[name] !== undefined && typeof env[name] !== "string") {
            throw new Error("settings: down");
        }
    }
    const now = env.now?.() ?? Date.now();
    if (!Number.isSafeInteger(now) || now < 0) {
        throw new Error("settings: down");
    }
    return now;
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
            const now = settings(env);
            const path = new URL(request.url).pathname;
            if (request.method !== "POST" || !["/v1/code", "/v1/session", "/v1/ask", "/v1/leave", "/v1/forget"].includes(path)) {
                return reply(404, { why: "bad" });
            }
            if (path === "/v1/code" || path === "/v1/session") {
                const door = await env.DOOR.limit({ key: request.headers.get("cf-connecting-ip") ?? "local" });
                if (!door.success) {
                    return reply(429, { why: "wait" });
                }
            }
            const body = await readBody(request);
            if (body === null) {
                return reply(400, { why: "bad" });
            }
            if (path === "/v1/code" || path === "/v1/session") {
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
            const session = await signedIn(request, env, now);
            if (!session) {
                return reply(401, { why: "out" });
            }
            if (path === "/v1/ask") {
                const result = await ask(body, session, env, now);
                return reply(result.status, result.body);
            }
            await leave(session, env, path === "/v1/forget");
            return reply(200, {});
        } catch {
            console.error("server: down");
            return reply(500, { why: "down" });
        }
    },
    scheduled(event, env, ctx) {
        ctx.waitUntil(Promise.resolve().then(async () => {
            const now = settings(env);
            const day = Math.floor(now / 86400000);
            await env.DB.batch([
                env.DB.prepare("DELETE FROM codes WHERE day < ? AND expires <= ?").bind(day, now),
                env.DB.prepare("DELETE FROM sessions WHERE expires <= ? OR terms <> ?").bind(now, terms),
                env.DB.prepare("DELETE FROM asks WHERE day < ?").bind(day)
            ]);
        }).catch(() => { console.error("server: down"); }));
    }
};
