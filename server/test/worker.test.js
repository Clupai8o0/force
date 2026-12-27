import test from "node:test";
import assert from "node:assert/strict";
import worker from "../worker.js";
import { database } from "../d1.js";
import { claude, gpt } from "../../engine/models.js";
import { rules } from "../../engine/prompt.js";

function visit(t, settings = {})
{
    const db = database();
    t.after(() => { db.close(); });
    const mail = [];
    const calls = [];
    const statements = [];
    const logs = [];
    t.mock.method(console, "error", (...words) => { logs.push(words.join(" ")); });
    let clock = Date.UTC(2026, 11, 27, 12);
    const env = {
        SECRET: "a made up secret that is at least 32 characters",
        FROM: "codes@example.test",
        GUESTS: "*",
        FREE: "*",
        ASKS_EACH: "15",
        ASKS_ALL: "50",
        ANTHROPIC_API_KEY: "made-up-claude-key",
        OPENAI_API_KEY: "made-up-gpt-key",
        now: () => clock,
        DB: {
            ...db,
            prepare(sql) {
                statements.push(sql);
                return db.prepare(sql);
            }
        },
        EMAIL: { async send(message) { mail.push(message); } },
        DOOR: { async limit() { return { success: true }; } },
        async fetch(url, options) {
            calls.push({ url, ...options });
            return Response.json(url.includes("anthropic") ? { content: [{ type: "text", text: "A sentence." }] }
                : { output: [{ type: "message", content: [{ type: "output_text", text: "A sentence." }] }] });
        },
        ...settings
    };

    async function request(path, body = {}, token, options = {})
    {
        const pending = [];
        const method = options.method ?? "POST";
        const headers = { "content-type": "application/json", ...options.headers };
        if (token) {
            headers.authorization = `Bearer ${token}`;
        }
        const sent = new Request(`https://force.example${path}`, {
            method, headers,
            ...(method === "GET" || method === "HEAD" ? {} : { body: options.raw ?? JSON.stringify(body), duplex: "half" })
        });
        const response = await worker.fetch(sent, env, { waitUntil(work) { pending.push(work); } });
        if (options.wait !== false) {
            await Promise.all(pending);
        }
        return { status: response.status, body: await response.json(), headers: Object.fromEntries(response.headers), pending };
    }

    async function code(address = "one@example.test")
    {
        const result = await request("/v1/code", { mail: address });
        assert.equal(result.status, 200);
        return mail.at(-1)?.text.slice(0, 6);
    }

    async function session(address = "one@example.test")
    {
        const digits = await code(address);
        const result = await request("/v1/session", { mail: address, code: digits, terms: 2 });
        assert.equal(result.status, 200);
        assert.match(result.body.token, /^[A-Za-z0-9_-]{43}$/);
        return result.body.token;
    }

    return {
        env, db, mail, calls, statements, logs, request, code, session,
        advance(ms) { clock += ms; },
        async rows(table) { return (await db.prepare(`SELECT * FROM ${table}`).all()).results; },
        async count(table) { return (await db.prepare(`SELECT COALESCE(SUM(count), 0) AS n FROM ${table}`).first()).n; }
    };
}

function answer(result, status, body)
{
    assert.equal(result.status, status);
    assert.deepEqual(result.body, body);
    assert.equal(result.headers["cache-control"], "no-store");
    assert.match(result.headers["content-type"], /^application\/json/);
    assert.equal(Object.keys(result.headers).some(name => name.startsWith("access-control-") || name === "set-cookie"), false);
}

test("every Requests row: a visit, sign out and delete account", async t => {
    const v = visit(t);
    const token = await v.session();
    answer(await v.request("/v1/ask", { by: "claude", message: "The message." }, token), 200, { text: "A sentence." });
    answer(await v.request("/v1/leave", {}, token), 200, {});
    answer(await v.request("/v1/leave", {}, token), 401, { why: "out" });
    v.advance(60000);
    const next = await v.session();
    answer(await v.request("/v1/forget", {}, next), 200, {});
    answer(await v.request("/v1/forget", {}, next), 401, { why: "out" });
    for (const path of ["/v1/ask", "/v1/leave", "/v1/forget"]) {
        answer(await v.request(path), 401, { why: "out" });
    }
});

test("an address is trimmed, lower case, and safe for headers", async t => {
    const v = visit(t);
    await v.code("  A.Name+tag@Example.TEST  ");
    assert.equal(v.mail[0].to, "a.name+tag@example.test");
    assert.equal(v.mail[0].from, v.env.FROM);
    assert.equal(v.mail[0].subject, "Your Force Engine code");
    assert.match(v.mail[0].text, /^[0-9]{6}\n\nType it in Force Engine to sign in\. It works for 10 minutes\. If you didn't ask for this, you can ignore it\.$/);
    for (const mail of [undefined, null, 1, "", "a@b", "a@@b.test", "a b@c.test", "a@b..test", "a@-b.test", ".a@b.test", "a..b@c.test", "a@b.test\r\nBcc: c@d.test", `${"a".repeat(248)}@b.test`]) {
        answer(await v.request("/v1/code", { mail }), 400, { why: "bad" });
    }
    assert.equal(v.mail.length, 1);
});

test("the random tail is rejected before making six digits", async t => {
    const v = visit(t);
    const numbers = [4294967295, 4294000000, 1234];
    t.mock.method(crypto, "getRandomValues", values => {
        values[0] = numbers.shift();
        return values;
    });
    assert.equal(await v.code(), "001234");
    assert.equal(numbers.length, 0);
});

test("wrong, right, and used twice are small answers", async t => {
    const v = visit(t);
    const code = await v.code();
    const wrong = code === "000000" ? "000001" : "000000";
    answer(await v.request("/v1/session", { mail: "one@example.test", code: wrong, terms: 2 }), 401, { why: "code" });
    const right = await v.request("/v1/session", { mail: "one@example.test", code, terms: 2 });
    assert.equal(right.status, 200);
    answer(await v.request("/v1/session", { mail: "one@example.test", code, terms: 2 }), 401, { why: "code" });
    answer(await v.request("/v1/session", { mail: "nobody@example.test", code, terms: 2 }), 401, { why: "code" });
});

for (const tries of [4, 5]) {
    test(`a right code after ${tries} wrong tries`, async t => {
        const v = visit(t);
        const code = await v.code();
        const wrong = code === "000000" ? "000001" : "000000";
        for (let i = 0; i < tries; i += 1) {
            answer(await v.request("/v1/session", { mail: "one@example.test", code: wrong, terms: 2 }), 401, { why: "code" });
        }
        const result = await v.request("/v1/session", { mail: "one@example.test", code, terms: 2 });
        assert.equal(result.status, tries === 4 ? 200 : 401);
        assert.equal((await v.rows("codes"))[0].tries, 5);
    });
}

for (const elapsed of [599999, 600000]) {
    test(`a code at ${elapsed} milliseconds`, async t => {
        const v = visit(t);
        const code = await v.code();
        v.advance(elapsed);
        const result = await v.request("/v1/session", { mail: "one@example.test", code, terms: 2 });
        assert.equal(result.status, elapsed < 600000 ? 200 : 401);
    });
}

test("a new code replaces a live one", async t => {
    const v = visit(t);
    let next = 123456;
    t.mock.method(crypto, "getRandomValues", values => {
        values.fill(next++);
        return values;
    });
    const first = await v.code();
    v.advance(60000);
    const second = await v.code();
    assert.notEqual(first, second);
    answer(await v.request("/v1/session", { mail: "one@example.test", code: first, terms: 2 }), 401, { why: "code" });
    assert.equal((await v.request("/v1/session", { mail: "one@example.test", code: second, terms: 2 })).status, 200);
    assert.equal((await v.rows("codes"))[0].count, 2);
});

test("two sign-ins with one code give one token", async t => {
    const v = visit(t);
    const code = await v.code();
    const results = await Promise.all(Array.from({ length: 2 }, () => v.request("/v1/session", { mail: "one@example.test", code, terms: 2 })));
    assert.deepEqual(results.map(result => result.status).sort(), [200, 401]);
    assert.equal((await v.rows("sessions")).length, 1);
    assert.equal(results.filter(result => result.body.token).length, 1);
});

test("forgetting while a code is being used cannot leave a new session behind", async t => {
    const v = visit(t);
    const token = await v.session();
    v.advance(60000);
    const code = await v.code();
    const batch = v.env.DB.batch;
    let resume;
    const paused = new Promise(resolve => { resume = resolve; });
    let arrived;
    const waiting = new Promise(resolve => { arrived = resolve; });
    let batches = 0;
    v.env.DB.batch = async statements => {
        batches += 1;
        if (batches === 1) {
            arrived();
            await paused;
        }
        return batch(statements);
    };
    const signing = v.request("/v1/session", { mail: "one@example.test", code, terms: 2 });
    await waiting;
    answer(await v.request("/v1/forget", {}, token), 200, {});
    resume();
    answer(await signing, 401, { why: "code" });
    assert.equal((await v.rows("sessions")).length, 0);
});

test("twenty wrong tries spend five at most", async t => {
    const v = visit(t);
    const code = await v.code();
    const wrong = code === "000000" ? "000001" : "000000";
    const results = await Promise.all(Array.from({ length: 20 }, () => v.request("/v1/session", { mail: "one@example.test", code: wrong, terms: 2 })));
    assert.equal(results.every(result => result.status === 401), true);
    assert.equal((await v.rows("codes"))[0].tries, 5);
});

test("one code a minute and five a UTC day, even after use", async t => {
    const v = visit(t);
    await v.session();
    v.advance(59999);
    answer(await v.request("/v1/code", { mail: "one@example.test" }), 429, { why: "wait" });
    v.advance(1);
    for (let i = 1; i < 5; i += 1) {
        await v.code();
        v.advance(60000);
    }
    answer(await v.request("/v1/code", { mail: "one@example.test" }), 429, { why: "wait" });
    assert.equal((await v.rows("codes"))[0].count, 5);
    v.advance(12 * 3600000 - 4 * 60000);
    await v.code();
    assert.equal((await v.rows("codes"))[0].count, 1);
});

test("concurrent code requests cannot pass one a minute", async t => {
    const v = visit(t);
    const results = await Promise.all(Array.from({ length: 20 }, () => v.request("/v1/code", { mail: "one@example.test" })));
    assert.equal(results.filter(result => result.status === 200).length, 1);
    assert.equal(v.mail.length, 1);
});

test("the minute is counted from the last code, not the first", async t => {
    const v = visit(t);
    await v.code();
    v.advance(60000);
    await v.code();
    v.advance(1000);
    answer(await v.request("/v1/code", { mail: "one@example.test" }), 429, { why: "wait" });
});

test("strangers cannot use up the codes of the people on the list", async t => {
    const v = visit(t, { GUESTS: "one@example.test" });
    for (let i = 0; i < 150; i += 1) {
        answer(await v.request("/v1/code", { mail: `stranger${i}@example.test` }), 200, {});
    }
    assert.equal(v.mail.length, 0);
    await v.session();
    assert.equal(v.mail.length, 1);
    // However many they ask for.
    await v.db.prepare("UPDATE codes SET count = 1000000 WHERE mail = (SELECT mail FROM codes LIMIT 1)").run();
    v.advance(60000);
    await v.session();
    assert.equal(v.mail.length, 2);
});

test("when anyone can sign in, one hundred codes a day is the most", async t => {
    const v = visit(t);
    const results = await Promise.all(Array.from({ length: 120 }, (_, i) => v.request("/v1/code", { mail: `guest${i}@example.test` })));
    assert.equal(results.filter(result => result.status === 200).length, 100);
    assert.equal(results.filter(result => result.status === 429).length, 20);
    assert.equal(await v.count("codes"), 100);
    assert.equal(v.mail.length, 100);
    // Yesterday's are not today's.
    v.advance(86400000);
    await v.code("tomorrow@example.test");
});

test("an IPv6 address counts by its first half", async t => {
    const v = visit(t);
    const seen = [];
    v.env.DOOR.limit = async ({ key }) => { seen.push(key); return { success: true }; };
    for (const ip of ["2001:db8:1:2:3:4:5:6", "2001:0DB8:0001:0002::9", "2001:db8:1:3::", "2001:db8::1", "::1", "192.0.2.10"]) {
        await v.request("/v1/code", {}, undefined, { headers: { "cf-connecting-ip": ip } });
    }
    assert.deepEqual(seen, ["2001:db8:1:2", "2001:db8:1:2", "2001:db8:1:3", "2001:db8:0:0", "0:0:0:0", "192.0.2.10"]);
});

test("DOOR is shared by code and session, with the network address only there", async t => {
    const v = visit(t);
    const seen = [];
    v.env.DOOR.limit = async value => {
        seen.push(value);
        return { success: seen.length <= 10 };
    };
    for (let i = 0; i < 12; i += 1) {
        const result = await v.request(i % 2 ? "/v1/session" : "/v1/code", {}, undefined, { headers: { "cf-connecting-ip": "192.0.2.10" } });
        answer(result, i < 10 ? 400 : 429, { why: i < 10 ? "bad" : "wait" });
    }
    assert.deepEqual(seen, Array.from({ length: 12 }, () => ({ key: "192.0.2.10" })));
    assert.equal((await v.rows("codes")).length, 0);
});

test("allowed and denied addresses use the same statements and background waits", async t => {
    const v = visit(t, { GUESTS: " One@Example.TEST " });
    const allowed = await v.request("/v1/code", { mail: "one@example.test" }, undefined, { wait: false });
    const statements = [...v.statements];
    v.statements.length = 0;
    const denied = await v.request("/v1/code", { mail: "two@example.test" }, undefined, { wait: false });
    assert.deepEqual({ ...denied, pending: [] }, { ...allowed, pending: [] });
    assert.equal(allowed.pending.length, 1);
    assert.equal(denied.pending.length, 1);
    assert.deepEqual(v.statements, statements);
    await Promise.all([...allowed.pending, ...denied.pending]);
    assert.equal(v.mail.length, 1);
    assert.equal(await v.count("codes"), 2);
    v.advance(1000);
    const a = await v.request("/v1/code", { mail: "one@example.test" });
    const b = await v.request("/v1/code", { mail: "two@example.test" });
    answer(a, 429, { why: "wait" });
    answer(b, 429, { why: "wait" });
});

test("empty or missing GUESTS sends nothing, while star admits anyone", async t => {
    const v = visit(t, { GUESTS: "" });
    answer(await v.request("/v1/code", { mail: "one@example.test" }), 200, {});
    v.env.GUESTS = undefined;
    answer(await v.request("/v1/code", { mail: "two@example.test" }), 200, {});
    assert.equal(v.mail.length, 0);
    v.env.GUESTS = "*";
    await v.session("three@example.test");
    assert.equal(v.mail.length, 1);
});

test("removing a guest ends the session at the next ask", async t => {
    const v = visit(t, { GUESTS: "one@example.test,two@example.test" });
    const token = await v.session();
    answer(await v.request("/v1/ask", { by: "claude", message: "Words." }, token), 200, { text: "A sentence." });
    v.env.GUESTS = "two@example.test";
    answer(await v.request("/v1/ask", { by: "gpt", message: "Words." }, token), 401, { why: "out" });
    v.env.GUESTS = "";
    answer(await v.request("/v1/ask", { by: "gpt", message: "Words." }, token), 401, { why: "out" });
    assert.equal(v.calls.length, 1);
});

test("fifty guest HMACs are cached, rather than repeated at every ask", async t => {
    const names = Array.from({ length: 50 }, (_, i) => `guest${i}@example.test`);
    const v = visit(t, { GUESTS: names.join(",") });
    const token = await v.session(names[0]);
    let signed = 0;
    const sign = crypto.subtle.sign.bind(crypto.subtle);
    t.mock.method(crypto.subtle, "sign", (...args) => { signed += 1; return sign(...args); });
    await v.request("/v1/ask", { by: "claude", message: "Words." }, token);
    assert.equal(signed, 51);
    await v.request("/v1/ask", { by: "gpt", message: "Words." }, token);
    assert.equal(signed, 52);
});

test("old terms are answered before spending a try; malformed sessions are bad", async t => {
    const v = visit(t);
    const code = await v.code();
    for (const terms of [0, 1, -1]) {
        answer(await v.request("/v1/session", { mail: "one@example.test", code, terms }), 426, { why: "old" });
    }
    assert.equal((await v.rows("codes"))[0].tries, 0);
    for (const body of [{}, { mail: "one@example.test", code, terms: "1" }, { mail: "one@example.test", code, terms: 1.2 }, { mail: "one@example.test", code: 123456, terms: 2 }]) {
        answer(await v.request("/v1/session", body), 400, { why: "bad" });
    }
    for (const typed of ["", "12345", "1234567", "12345a", "१२३४५६"]) {
        answer(await v.request("/v1/session", { mail: "one@example.test", code: typed, terms: 2 }), 401, { why: "code" });
    }
    assert.equal((await v.rows("codes"))[0].tries, 0);
    assert.equal((await v.request("/v1/session", { mail: "one@example.test", code, terms: 2 })).status, 200);
});

test("sessions expire at 180 days and old wording is out", async t => {
    const v = visit(t);
    const token = await v.session();
    v.advance(180 * 86400000 - 1);
    assert.equal((await v.request("/v1/ask", { by: "claude", message: "Words." }, token)).status, 200);
    v.advance(1);
    answer(await v.request("/v1/ask", { by: "claude", message: "Words." }, token), 401, { why: "out" });
    const next = await v.session("two@example.test");
    await v.db.prepare("UPDATE sessions SET terms = 0").run();
    answer(await v.request("/v1/ask", { by: "gpt", message: "Words." }, next), 401, { why: "out" });
});

test("leave ends only that phone; forget ends all phones and preserves both counts", async t => {
    const v = visit(t, { ASKS_EACH: "1" });
    const first = await v.session();
    v.advance(60000);
    const second = await v.session();
    answer(await v.request("/v1/ask", { by: "claude", message: "Words." }, first), 200, { text: "A sentence." });
    answer(await v.request("/v1/leave", {}, first), 200, {});
    answer(await v.request("/v1/ask", { by: "gpt", message: "Words." }, first), 401, { why: "out" });
    answer(await v.request("/v1/ask", { by: "gpt", message: "Words." }, second), 429, { why: "day" });
    v.advance(60000);
    const third = await v.session();
    const other = await v.session("other@example.test");
    v.advance(60000);
    const pending = await v.code();
    answer(await v.request("/v1/forget", {}, second), 200, {});
    answer(await v.request("/v1/ask", { by: "gpt", message: "Words." }, third), 401, { why: "out" });
    answer(await v.request("/v1/session", { mail: "one@example.test", code: pending, terms: 2 }), 401, { why: "code" });
    assert.equal((await v.rows("sessions")).length, 1);
    assert.equal((await v.request("/v1/ask", { by: "gpt", message: "Words." }, other)).status, 200);
    v.advance(60000);
    const again = await v.session();
    answer(await v.request("/v1/ask", { by: "gpt", message: "Words." }, again), 429, { why: "day" });
    v.advance(60000);
    answer(await v.request("/v1/code", { mail: "one@example.test" }), 429, { why: "wait" });
});

for (const [each, all, want] of [["3", "50", 3], ["50", "5", 5]]) {
    test(`twenty asks obey each ${each} and all ${all}`, async t => {
        const v = visit(t, { ASKS_EACH: each, ASKS_ALL: all });
        const token = await v.session();
        const results = await Promise.all(Array.from({ length: 20 }, () => v.request("/v1/ask", { by: "claude", message: "Words." }, token)));
        assert.equal(results.filter(result => result.status === 200).length, want);
        assert.equal(results.filter(result => result.status === 429).length, 20 - want);
        assert.equal(await v.count("asks"), want);
        assert.equal(v.calls.length, want);
        v.advance(86400000);
        assert.equal((await v.request("/v1/ask", { by: "gpt", message: "Words." }, token)).status, 200);
    });
}

test("twenty simultaneous asks by two people share the global cap", async t => {
    const v = visit(t, { ASKS_EACH: "2", ASKS_ALL: "3" });
    const tokens = [await v.session(), await v.session("two@example.test")];
    const results = await Promise.all(Array.from({ length: 20 }, (_, i) => v.request("/v1/ask", { by: "gpt", message: "Words." }, tokens[i % 2])));
    assert.equal(results.filter(result => result.status === 200).length, 3);
    assert.equal(await v.count("asks"), 3);
    assert.equal((await v.rows("asks")).every(row => row.count <= 2), true);
});

for (const name of ["ASKS_EACH", "ASKS_ALL"]) {
    test(`${name}: zero, nonsense and missing shut the door on spending`, async t => {
        const v = visit(t);
        const token = await v.session();
        for (const limit of ["0", "-1", "1.5", "wat", "", "Infinity", "1e2", " 15 ", "9007199254740993", undefined, null, true, -1, 1.5, Infinity, NaN]) {
            v.env[name] = limit;
            answer(await v.request("/v1/ask", { by: "claude", message: "Words." }, token), 429, { why: "day" });
        }
        assert.equal(await v.count("asks"), 0);
        assert.equal(v.calls.length, 0);
    });
}

test("a request that is still arriving at midnight belongs to the day it is all there", async t => {
    const v = visit(t, { ASKS_EACH: "1", ASKS_ALL: "1" });
    const slowly = (body, ms) => ({ raw: new ReadableStream({
        pull(controller) {
            v.advance(ms);
            controller.enqueue(new TextEncoder().encode(JSON.stringify(body)));
            controller.close();
        }
    }, { highWaterMark: 0 }) });
    const token = await v.session();
    // From noon to one second before midnight, and two seconds on the way.
    v.advance(12 * 3600000 - 1000);
    const words = { by: "claude", message: "The message." };
    answer(await v.request("/v1/ask", {}, token, slowly(words, 2000)), 200, { text: "A sentence." });
    answer(await v.request("/v1/ask", words, token), 429, { why: "day" });
    assert.equal(v.calls.length, 1);
    // A code that ran out on the way has run out.
    const digits = await v.code("two@example.test");
    answer(await v.request("/v1/session", {}, null, slowly({ mail: "two@example.test", code: digits, terms: 2 }, 600000)), 401, { why: "code" });
});

test("midnight while the sign-in is looked up belongs to the new day", async t => {
    const v = visit(t, { ASKS_EACH: "1", ASKS_ALL: "1" });
    const token = await v.session();
    v.advance(12 * 3600000 - 1000);
    const prepare = v.env.DB.prepare;
    v.env.DB.prepare = sql => {
        if (sql.startsWith("SELECT token, mail FROM sessions")) {
            v.advance(2000);
        }
        return prepare(sql);
    };
    const words = { by: "claude", message: "The message." };
    answer(await v.request("/v1/ask", words, token), 200, { text: "A sentence." });
    answer(await v.request("/v1/ask", words, token), 429, { why: "day" });
    assert.equal(v.calls.length, 1);
});

test("a request that is still arriving when the account goes is not asked", async t => {
    for (const path of ["/v1/leave", "/v1/forget"]) {
        const v = visit(t);
        const token = await v.session();
        const raw = new ReadableStream({
            async pull(controller) {
                assert.equal((await v.request(path, {}, token)).status, 200);
                controller.enqueue(new TextEncoder().encode(JSON.stringify({ by: "claude", message: "Words." })));
                controller.close();
            }
        }, { highWaterMark: 0 });
        answer(await v.request("/v1/ask", {}, token, { raw }), 401, { why: "out" });
        assert.equal(v.calls.length, 0);
        assert.equal(await v.count("asks"), 0);
    }
});

test("whole numeric limits work too", async t => {
    const v = visit(t, { ASKS_EACH: 1, ASKS_ALL: 2 });
    const token = await v.session();
    answer(await v.request("/v1/ask", { by: "gpt", message: "Words." }, token), 200, { text: "A sentence." });
    answer(await v.request("/v1/ask", { by: "gpt", message: "Words." }, token), 429, { why: "day" });
});

test("by and the message are validated before counting; JavaScript counts length", async t => {
    const v = visit(t);
    const token = await v.session();
    for (const body of [{}, { by: "other", message: "Words." }, { by: "claude", message: " \n\t" }, { by: "gpt", message: 1 }, { by: "claude", message: "x".repeat(20001) }, { by: "gpt", message: "😀".repeat(10001) }]) {
        answer(await v.request("/v1/ask", body, token), 400, { why: "bad" });
    }
    assert.equal(await v.count("asks"), 0);
    assert.equal((await v.request("/v1/ask", { by: "claude", message: "x".repeat(20000) }, token)).status, 200);
    assert.equal((await v.request("/v1/ask", { by: "gpt", message: "😀".repeat(10000) }, token)).status, 200);
    assert.equal(await v.count("asks"), 2);
});

test("bad JSON, non-objects, and streaming bytes above 100000 are bad", async t => {
    const v = visit(t);
    for (const raw of ["{", "null", "[]", '"text"', "12", "true", ""]) {
        answer(await v.request("/v1/code", {}, undefined, { raw }), 400, { why: "bad" });
    }
    const exact = JSON.stringify({ mail: "one@example.test", extra: "" });
    const boundary = exact.slice(0, -2) + " ".repeat(100000 - new TextEncoder().encode(exact).length) + '"}';
    assert.equal(new TextEncoder().encode(boundary).length, 100000);
    answer(await v.request("/v1/code", {}, undefined, { raw: boundary }), 200, {});
    let chunks = 0;
    let cancelled = false;
    const stream = new ReadableStream({
        pull(controller) {
            chunks += 1;
            controller.enqueue(new TextEncoder().encode("é".repeat(10000)));
        },
        cancel() { cancelled = true; }
    });
    answer(await v.request("/v1/code", {}, undefined, { raw: stream, headers: { "content-length": "1" } }), 400, { why: "bad" });
    assert.equal(cancelled, true);
    assert.equal(chunks < 10, true);
    answer(await v.request("/v1/code", {}, undefined, { raw: boundary + " " }), 400, { why: "bad" });
});

test("GET, OPTIONS, wrong paths and missing bodies have no web behaviour", async t => {
    const v = visit(t);
    for (const [path, method] of [["/v1/code", "GET"], ["/v1/ask", "OPTIONS"], ["/no", "POST"], ["/v1/code/", "POST"]]) {
        answer(await v.request(path, {}, undefined, { method }), 404, { why: "bad" });
    }
    const result = await worker.fetch(new Request("https://force.example/v1/code", { method: "POST" }), v.env, {});
    assert.equal(result.status, 400);
});

test("who is asking comes before what was sent, and signing out needs nothing sent", async t => {
    const v = visit(t);
    for (const path of ["/v1/ask", "/v1/leave", "/v1/forget"]) {
        answer(await v.request(path, {}, undefined, { raw: "{broken" }), 401, { why: "out" });
    }
    for (const path of ["/v1/leave", "/v1/forget"]) {
        const token = await v.session();
        const sent = new Request(`https://force.example${path}`, { method: "POST", headers: { authorization: `Bearer ${token}` } });
        assert.equal((await worker.fetch(sent, v.env, {})).status, 200);
        assert.equal((await v.rows("sessions")).length, 0);
        v.advance(60000);
    }
});

test("no key does not count, while a failed model does", async t => {
    const v = visit(t);
    const token = await v.session();
    for (const [by, setting] of [["claude", "ANTHROPIC_API_KEY"], ["gpt", "OPENAI_API_KEY"]]) {
        for (const none of ["", " \n"]) {
            v.env[setting] = none;
            answer(await v.request("/v1/ask", { by, message: "Words." }, token), 200, { why: "down" });
        }
    }
    assert.equal(await v.count("asks"), 0);
    v.env.OPENAI_API_KEY = "made-up";
    v.env.fetch = async () => { throw new Error("private provider text"); };
    answer(await v.request("/v1/ask", { by: "gpt", message: "Words." }, token), 200, { why: "down" });
    assert.equal(await v.count("asks"), 1);
    assert.deepEqual(v.logs, ["gpt: down"]);
});

for (const by of ["claude", "gpt"]) {
    test(`${by}: every provider failure word is fixed, with auth and pay answered as down`, async t => {
        const v = visit(t, { ASKS_EACH: "50" });
        const token = await v.session();
        const failures = [
            [401, "auth"], [403, "auth"], [402, "pay"], [429, "limit"], [503, "down"], [400, "bad"], [302, "bad"],
            ["network", "down"], ["timeout", "timeout"], ["broken", "bad"], ["slow-body", "timeout"],
            ["refused", "refused"], ["cut", "cut"], ["empty", "empty"], ["shape", "bad"]
        ];
        if (by === "gpt") {
            failures.push(["failed", "down"]);
        }
        let read = 0;
        for (const [mode, why] of failures) {
            v.env.fetch = async (url, options) => {
                assert.equal(options.redirect, "manual");
                if (typeof mode === "number") {
                    return { status: mode, async json() { read += 1; throw new Error("private body"); } };
                }
                if (mode === "network") {
                    throw new Error("private provider text");
                }
                if (mode === "timeout") {
                    throw new DOMException("private timeout text", "TimeoutError");
                }
                if (mode === "broken" || mode === "slow-body") {
                    return { status: 200, async json() { throw mode === "broken" ? new Error("private body") : new DOMException("private body", "AbortError"); } };
                }
                const body = mode === "shape" ? {} : by === "claude"
                    ? { content: [{ type: "text", text: "" }], stop_reason: mode === "refused" ? "refusal" : mode === "cut" ? "max_tokens" : "end_turn" }
                    : { status: mode === "cut" ? "incomplete" : mode === "failed" ? "failed" : "completed", output: [{ type: "message", content: [{ type: mode === "refused" ? "refusal" : "output_text", text: "" }] }] };
                return Response.json(body);
            };
            answer(await v.request("/v1/ask", { by, message: "Words." }, token), 200, { why: why === "auth" || why === "pay" ? "down" : why });
            assert.equal(v.logs.at(-1), `${by}: ${why}`);
        }
        assert.equal(read, 0);
        assert.equal(await v.count("asks"), failures.length);
    });
}

for (const by of ["claude", "gpt"]) {
    test(`${by}: the provider request is engine/models.js, with rules, medium and 55 seconds`, async t => {
        const v = visit(t, { CLAUDE_MODEL: "claude-made-up", GPT_MODEL: "gpt-made-up" });
        const token = await v.session();
        const waits = [];
        t.mock.method(AbortSignal, "timeout", ms => { waits.push(ms); return new AbortController().signal; });
        const message = "The exact message.\nIts spaces stay. ";
        answer(await v.request("/v1/ask", { by, message }, token), 200, { text: "A sentence." });
        const actual = v.calls[0];
        await (by === "claude" ? claude : gpt)({
            key: by === "claude" ? v.env.ANTHROPIC_API_KEY : v.env.OPENAI_API_KEY,
            model: by === "claude" ? v.env.CLAUDE_MODEL : v.env.GPT_MODEL,
            effort: "medium", seconds: 55, fetch: v.env.fetch
        })({ system: rules, user: message });
        const expected = v.calls[1];
        assert.deepEqual({ ...actual, signal: null }, { ...expected, signal: null });
        assert.equal(actual.signal instanceof AbortSignal, true);
        assert.deepEqual(waits, [55000, 55000]);
    });
}

test("the default fetch is called with its global receiver", async t => {
    const v = visit(t, { fetch: undefined });
    const token = await v.session();
    let receiver;
    t.mock.method(globalThis, "fetch", function () {
        receiver = this;
        return Promise.resolve(Response.json({ content: [{ type: "text", text: "Words." }] }));
    });
    answer(await v.request("/v1/ask", { by: "claude", message: "Words." }, token), 200, { text: "Words." });
    assert.equal(receiver, globalThis);
});

test("bad settings and missing bindings are 500 down, even on a wrong path", async t => {
    const v = visit(t);
    for (const [name, value] of [["SECRET", undefined], ["SECRET", "short"], ["SECRET", "x".repeat(31)], ["DB", undefined], ["EMAIL", undefined], ["DOOR", undefined], ["FROM", undefined], ["FROM", "not an address"], ["GUESTS", 1], ["GPT_MODEL", {}], ["fetch", 1]]) {
        const previous = v.env[name];
        v.env[name] = value;
        answer(await v.request("/v1/code", { mail: "one@example.test" }), 500, { why: "down" });
        answer(await v.request("/wrong", {}, undefined, { method: "GET" }), 500, { why: "down" });
        v.env[name] = previous;
    }
    assert.equal(v.logs.every(log => log === "server: down"), true);
    assert.equal(v.mail.length, 0);
});

test("database and DOOR faults reveal nothing; failed mail stays a success", async t => {
    const v = visit(t);
    const original = v.env.DB;
    v.env.DB = { prepare() { throw new Error("private database text"); }, batch() {} };
    answer(await v.request("/v1/code", { mail: "one@example.test" }), 500, { why: "down" });
    v.env.DB = original;
    v.env.DOOR.limit = async () => { throw new Error("private network text"); };
    answer(await v.request("/v1/code", { mail: "one@example.test" }), 500, { why: "down" });
    v.env.DOOR.limit = async () => ({ success: true });
    v.env.EMAIL.send = async () => { throw new Error("private mail text"); };
    answer(await v.request("/v1/code", { mail: "one@example.test" }), 200, {});
    assert.deepEqual(v.logs, ["server: down", "server: down", "mail: failed"]);
});

test("the daily clearing removes old counts, expired codes and sessions", async t => {
    const v = visit(t);
    const token = await v.session();
    await v.request("/v1/ask", { by: "claude", message: "Words." }, token);
    v.advance(86400000);
    await v.code("two@example.test");
    await v.request("/v1/ask", { by: "claude", message: "Words." }, token);
    await v.db.prepare("INSERT INTO sessions VALUES ('expired', 'mail', 1, 0, 0), ('old-terms', 'mail', 0, 0, ?)").bind(v.env.now() + 1000).run();
    const waiting = [];
    worker.scheduled({}, v.env, { waitUntil(work) { waiting.push(work); } });
    assert.equal(waiting.length, 1);
    await Promise.all(waiting);
    assert.equal((await v.rows("codes")).length, 1);
    assert.equal((await v.rows("sessions")).length, 1);
    assert.equal((await v.rows("asks")).length, 1);
    assert.equal(await v.count("asks"), 1);
    // A code used today is gone, but it was still sent today.
    await v.session("three@example.test");
    v.env.EMAIL = undefined;
    v.env.SECRET = "";
    worker.scheduled({}, v.env, { waitUntil(work) { waiting.push(work); } });
    await Promise.all(waiting);
    assert.equal(await v.count("codes"), 2);
    v.advance(86400000);
    worker.scheduled({}, v.env, { waitUntil(work) { waiting.push(work); } });
    await Promise.all(waiting);
    assert.equal((await v.rows("codes")).length, 0);
    assert.deepEqual(v.logs, []);
    v.env.DB.batch = async () => { throw new Error("private scheduled text"); };
    worker.scheduled({}, v.env, { waitUntil(work) { waiting.push(work); } });
    await Promise.all(waiting);
    assert.equal(v.logs.at(-1), "server: down");
});

test("a whole marked visit leaves no private marks in logs or any stored row", async t => {
    const v = visit(t);
    const logs = [];
    for (const method of ["log", "info", "warn", "error", "debug", "trace"]) {
        t.mock.method(console, method, (...words) => { logs.push(words.join(" ")); });
    }
    const habit = "HABITMARKqxyz";
    const mail = "addressmarkqxyz@example.test";
    const key = "KEYMARKqxyz";
    v.env.ANTHROPIC_API_KEY = key;
    const snapshots = [];
    async function keep()
    {
        snapshots.push(...await v.rows("codes"), ...await v.rows("sessions"), ...await v.rows("asks"));
    }
    const code = await v.code(mail);
    await keep();
    const signed = await v.request("/v1/session", { mail, code, terms: 2 });
    const token = signed.body.token;
    assert.equal(typeof token, "string");
    await keep();
    await v.request("/v1/ask", { by: "claude", message: `${habit} was open.` }, token);
    await keep();
    v.env.fetch = async () => { throw new Error([habit, mail, code, token, key].join(" ")); };
    await v.request("/v1/ask", { by: "claude", message: `${habit} was open.` }, token);
    await keep();
    v.advance(60000);
    await v.code(mail);
    await v.request("/v1/forget", {}, token);
    await keep();
    const kept = JSON.stringify({ logs, snapshots });
    for (const mark of [habit, mail, token, key]) {
        assert.equal(kept.includes(mark), false);
    }
    // Six digits can stand inside a time or a scramble by chance, so a code is looked for as a whole value.
    assert.equal([...logs, ...snapshots.flatMap(row => Object.values(row))].map(String).includes(code), false);
    assert.deepEqual(logs, ["claude: down"]);
});
