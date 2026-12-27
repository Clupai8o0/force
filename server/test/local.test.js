import test from "node:test";
import assert from "node:assert/strict";
import cases from "../../engine/cases.json" with { type: "json" };
import { madeUp, serve } from "../local.js";
import { claude, gpt } from "../../engine/models.js";
import { line, review, talk } from "../../engine/engine.js";
import { database } from "../d1.js";
import { Server } from "node:http";
import { Readable } from "node:stream";

for (const [name, make] of [["claude", claude], ["gpt", gpt]]) {
    test(`${name}: made-up replies pass the phone check on every reference record`, async () => {
        const models = [{ name, ask: make({ key: "local", fetch: madeUp }) }];
        for (const item of cases.lines) {
            const result = await line({ today: item.today, habits: item.habits }, models);
            assert.equal(result.from, "model", item.name);
        }
        for (const item of cases.reviews) {
            const result = await review({ today: item.today, habits: item.habits }, item.span, models);
            assert.equal(result.from, item.facts === null ? null : "model", item.name);
        }
        for (const item of cases.talks) {
            const result = await talk({ today: item.today, habits: item.habits }, "What do the days show?", [], models);
            assert.equal(result.from, "model", item.name);
        }
    });
}

test("local options reject unknown words and unsafe limits before opening a listener", () => {
    for (const args of [["--other"], ["--each"], ["--day", "-1"], ["--each", "1.5"], ["--day", "9007199254740993"]]) {
        assert.throws(() => serve(args), { message: "usage: ./force server [--real] [--pay] [--day N] [--each N]" });
    }
});

for (const pay of [false, true]) {
    test(`the local HTTP adapter signs in, ${pay ? "buys asks" : "asks for free"}, and applies its limits`, async t => {
        const bound = [];
        t.mock.method(Server.prototype, "listen", function (port, host, ready) {
            bound.push({ port, host });
            ready();
            return this;
        });
        let delivered;
        const code = new Promise(resolve => { delivered = resolve; });
        t.mock.method(console, "log", text => {
            if (/^[0-9]{6}$/.test(text)) {
                delivered(text);
            }
        });
        const server = serve([...(pay ? ["--pay"] : []), "--each", "1", "--day", "2"]);
        t.after(() => { server.emit("close"); });
        assert.deepEqual(bound, [{ port: 8787, host: "127.0.0.1" }]);

        function request(path, body, token)
        {
            const bytes = Buffer.from(JSON.stringify(body));
            const incoming = Readable.from((async function* () {
                for (let at = 0; at < bytes.length; at += 32000) {
                    yield bytes.subarray(at, at + 32000);
                    await new Promise(resolve => setImmediate(resolve));
                }
            })(), { autoDestroy: false });
            incoming.method = "POST";
            incoming.url = path;
            incoming.headers = { "content-type": "application/json", ...(token ? { authorization: `Bearer ${token}` } : {}) };
            return new Promise(resolve => {
                const outgoing = {
                    writeHead(status, headers) { this.status = status; this.headers = headers; this.headersSent = true; },
                    end(bytes) { resolve({ status: this.status, headers: this.headers, body: JSON.parse(Buffer.from(bytes).toString()), incoming }); }
                };
                server.emit("request", incoming, outgoing);
            });
        }

        const sent = await request("/v1/code", { mail: "one@example.test" });
        assert.equal(sent.status, 200);
        const session = await request("/v1/session", { mail: "one@example.test", code: await code, terms: 2 });
        assert.equal(session.status, 200);
        if (pay) {
            const none = await request("/v1/ask", { by: "claude", message: "Words." }, session.body.token);
            assert.equal(none.status, 402);
            const month = await request("/v1/paid", { product: "month", purchase: "12345678901234567890" }, session.body.token);
            assert.equal(month.status, 200);
            assert.equal(month.body.month, 100);
            assert.deepEqual(month.body.sizes, { month: 100, pack: 50 });
            const pack = await request("/v1/paid", { product: "pack", purchase: "22222222222222222222" }, session.body.token);
            assert.equal(pack.body.pack, 50);
        } else {
            const standing = await request("/v1/paid", {}, session.body.token);
            assert.deepEqual(standing.body, { free: true });
        }
        const asked = await request("/v1/ask", { by: "claude", message: "Facts:\nToday is Sunday 27 December 2026.\n\nWrite a review." }, session.body.token);
        assert.deepEqual(asked.body, { text: "Today is Sunday 27 December 2026." });
        const limited = await request("/v1/ask", { by: "gpt", message: "Words." }, session.body.token);
        assert.equal(limited.status, 429);
        if (pay) {
            const repeated = await request("/v1/paid", { product: "month", purchase: "12345678901234567890" }, session.body.token);
            assert.equal(repeated.body.month, 99);
            const nextCode = new Promise(resolve => { delivered = resolve; });
            await request("/v1/code", { mail: "two@example.test" });
            const other = await request("/v1/session", { mail: "two@example.test", code: await nextCode, terms: 2 });
            assert.equal(other.status, 200);
            const wrongAccount = await request("/v1/paid", { product: "pack", purchase: "33333333333333333333" }, session.body.token);
            assert.equal(wrongAccount.status, 403);
            const lastAccount = await request("/v1/paid", { product: "pack", purchase: "33333333333333333333" }, other.body.token);
            assert.equal(lastAccount.body.pack, 50);
        }
        const oversized = await request("/v1/code", { mail: "two@example.test", extra: "x".repeat(160000) });
        assert.equal(oversized.status, 400);
        await new Promise(resolve => setImmediate(resolve));
        assert.equal(oversized.incoming.destroyed, false);
    });
}

test("D1 first, run, all and bind have D1 results", async t => {
    const db = database();
    t.after(() => { db.close(); });
    const prepared = db.prepare("SELECT mail FROM asks WHERE day = ?");
    assert.equal(await prepared.bind(1).first(), null);
    assert.deepEqual(await db.prepare("INSERT INTO asks VALUES (?, ?, ?)").bind(1, "hash", 1).run(), { success: true, results: [], meta: { changes: 1 } });
    assert.deepEqual(await prepared.bind(1).first(), { mail: "hash" });
    assert.deepEqual(await prepared.bind(2).all(), { success: true, results: [], meta: { changes: 0 } });
    assert.deepEqual(await db.prepare("UPDATE asks SET count = count + 1 RETURNING count").all(), { success: true, results: [{ count: 2 }], meta: { changes: 1 } });
    assert.deepEqual(await db.prepare("SELECT count FROM asks").run(), { success: true, results: [{ count: 2 }], meta: { changes: 0 } });
});

test("D1 batch commits together and rolls back together", async t => {
    const db = database();
    t.after(() => { db.close(); });
    const results = await db.batch([
        db.prepare("INSERT INTO asks VALUES (1, 'hash', 1)"),
        db.prepare("UPDATE asks SET count = 2 RETURNING count")
    ]);
    assert.equal(results.length, 2);
    assert.equal(results[0].meta.changes, 1);
    assert.deepEqual(results[1].results, [{ count: 2 }]);
    await assert.rejects(db.batch([
        db.prepare("UPDATE asks SET count = 3"),
        db.prepare("INSERT INTO asks VALUES (1, 'hash', 4)")
    ]), { message: "database: down" });
    assert.equal((await db.prepare("SELECT count FROM asks").first()).count, 2);
});
