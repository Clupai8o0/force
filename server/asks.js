import { claude, gpt, ModelError } from "../engine/models.js";
import { rules } from "../engine/prompt.js";
import { allowsHash } from "./door.js";
import { giveBack, limit, take } from "./paid.js";

export async function ask(body, session, env, now)
{
    const { by, message } = body;
    if ((by !== "claude" && by !== "gpt") || typeof message !== "string" || !message.trim() || message.length > 20000) {
        return { status: 400, body: { why: "bad" } };
    }
    const key = by === "claude" ? env.ANTHROPIC_API_KEY : env.OPENAI_API_KEY;
    if (!key?.trim()) {
        return { status: 200, body: { why: "down" } };
    }
    let taken;
    if (await allowsHash(session.mail, env, env.FREE ?? "")) {
        const day = Math.floor(now / 86400000);
        const counted = await env.DB.prepare(`
            INSERT INTO asks (day, mail, count)
            SELECT ?, ?, 1 WHERE ? > 0 AND (SELECT COALESCE(SUM(count), 0) FROM asks WHERE day = ?) < ?
            ON CONFLICT(day, mail) DO UPDATE SET count = asks.count + 1 WHERE asks.count < ?
            RETURNING count
        `).bind(day, session.mail, limit(env.ASKS_EACH), day, limit(env.ASKS_ALL), limit(env.ASKS_EACH)).first();
        if (!counted) {
            return { status: 429, body: { why: "day" } };
        }
    } else {
        taken = await take(session, env, now);
        if (taken.status) {
            return taken;
        }
    }
    const options = {
        key,
        effort: "medium",
        // Apple may have been asked first, and the phone hangs up at 60.
        seconds: Math.max(1, 55 - Math.ceil(((env.now?.() ?? Date.now()) - now) / 1000)),
        fetch: env.fetch ?? ((...args) => globalThis.fetch(...args))
    };
    const model = by === "claude" ? env.CLAUDE_MODEL : env.GPT_MODEL;
    if (model) {
        options.model = model;
    }
    try {
        const text = await (by === "claude" ? claude(options) : gpt(options))({ system: rules, user: message });
        return { status: 200, body: { text } };
    } catch (error) {
        if (!(error instanceof ModelError)) {
            throw error;
        }
        if (taken && ["down", "limit", "auth", "pay", "bad"].includes(error.why)) {
            await giveBack(taken, session, env);
        }
        console.error(`${by}: ${error.why}`);
        return { status: 200, body: { why: error.why === "auth" || error.why === "pay" ? "down" : error.why } };
    }
}
