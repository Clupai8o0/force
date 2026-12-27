import test from "node:test";
import assert from "node:assert/strict";
import worker from "../worker.js";
import { database } from "../d1.js";
import { scramble } from "../door.js";
import { buyer, lock, unlock } from "../paid.js";

const key = await crypto.subtle.generateKey({ name: "ECDSA", namedCurve: "P-256" }, true, ["sign", "verify"]);
const pem = `-----BEGIN PRIVATE KEY-----\n${Buffer.from(await crypto.subtle.exportKey("pkcs8", key.privateKey)).toString("base64")}\n-----END PRIVATE KEY-----`;
const app = "com.clupai.force.engine";
const words = { by: "claude", message: "Words." };

function signed(value)
{
    return `e30.${Buffer.from(JSON.stringify(value)).toString("base64url")}.c2ln`;
}

function deferred()
{
    let resolve;
    const promise = new Promise(done => { resolve = done; });
    return { promise, resolve };
}

function visit(t, settings = {})
{
    const db = database();
    t.after(() => { db.close(); });
    let now = Date.UTC(2026, 11, 27, 12);
    const v = {
        db, calls: [], logs: [], transaction: {}, status: 1, end: now + 30 * 86400000,
        advance(ms) { now += ms; },
        async rows(table) { return (await db.prepare(`SELECT * FROM ${table}`).all()).results; }
    };
    t.mock.method(console, "error", (...values) => { v.logs.push(values.join(" ")); });
    v.env = {
        SECRET: "made up secret for paid tests, 32 characters",
        FROM: "codes@example.test", GUESTS: "*", FREE: "", TESTERS: "",
        MONTH_ASKS: "100", PACK_ASKS: "50", ASKS_EACH: "100", ASKS_ALL: "0",
        APPLE_KEY: pem, APPLE_KEY_ID: "KEYMARK", APPLE_ISSUER: "ISSUERMARK",
        ANTHROPIC_API_KEY: "MODELKEYMARK", OPENAI_API_KEY: "MODELKEYMARK",
        DB: db, now: () => now,
        EMAIL: { async send(mail) { v.mail = mail; } },
        DOOR: { async limit() { return { success: true }; } },
        async fetch(url, options) {
            v.calls.push({ url, ...options });
            if (!url.includes("storekit")) {
                if (v.modelReply) {
                    return v.modelReply(url, options);
                }
                return Response.json(url.includes("anthropic") ? { content: [{ type: "text", text: "Words." }] }
                    : { output: [{ type: "message", content: [{ type: "output_text", text: "Words." }] }] });
            }
            if (v.appleReply) {
                const response = await v.appleReply(url, options);
                if (response !== undefined) {
                    return response;
                }
            }
            if (options.method === "PUT") {
                return new Response(null, { status: 200 });
            }
            const month = url.includes("/subscriptions/");
            const number = new URL(url).pathname.split("/").at(-1);
            const value = {
                transactionId: number, originalTransactionId: number, bundleId: app,
                productId: `${app}.${month ? "month" : "pack"}`,
                type: month ? "Auto-Renewable Subscription" : "Consumable",
                environment: "Production", appAccountToken: v.owner.buyer, quantity: 1,
                ...(month ? { expiresDate: v.end } : {}), ...v.transaction
            };
            return Response.json(month ? { environment: value.environment, bundleId: value.bundleId, data: [{
                subscriptionGroupIdentifier: "1", lastTransactions: [{ originalTransactionId: value.originalTransactionId,
                    status: v.status, signedTransactionInfo: signed(value), signedRenewalInfo: "renewal" }]
            }] } : { signedTransactionInfo: signed(value) });
        },
        ...settings
    };
    v.request = async (path, body = {}, account, raw) => {
        const pending = [];
        const response = await worker.fetch(new Request(`https://force.example/v1/${path}`, {
            method: "POST", headers: account ? { authorization: `Bearer ${account.token}` } : {},
            ...(raw === null ? {} : { body: raw ?? JSON.stringify(body) })
        }), v.env, { waitUntil(work) { pending.push(work); } });
        await Promise.all(pending);
        assert.equal(response.headers.get("cache-control"), "no-store");
        return { status: response.status, body: await response.json() };
    };
    v.session = async (address = "one@example.test") => {
        assert.equal((await v.request("code", { mail: address })).status, 200);
        const response = await v.request("session", { mail: address, code: v.mail.text.slice(0, 6), terms: 2 });
        assert.equal(response.status, 200);
        const mail = await scramble(v.env.SECRET, "mail", address);
        const account = { mail, token: response.body.token, buyer: await buyer(v.env.SECRET, mail) };
        v.owner ??= account;
        return account;
    };
    v.buy = (account, product = "month", purchase = "12345678901234567890") => v.request("paid", { product, purchase }, account);
    v.ask = (account, body = words) => v.request("ask", body, account);
    v.balance = account => v.request("paid", {}, account);
    v.appleCalls = () => v.calls.filter(call => call.url.includes("storekit"));
    return v;
}

function answer(result, status, why)
{
    assert.equal(result.status, status);
    if (why) {
        assert.deepEqual(result.body, { why });
    }
}

test("buyer is a stable HMAC UUID; purchase locking authenticates and uses a new IV", async () => {
    const secret = "a secret longer than thirty two characters";
    const mail = await scramble(secret, "mail", "one@example.test");
    const expected = Buffer.from(await crypto.subtle.sign("HMAC", await crypto.subtle.importKey("raw", new TextEncoder().encode(secret),
        { name: "HMAC", hash: "SHA-256" }, false, ["sign"]), new TextEncoder().encode(`buyer:${mail}`))).subarray(0, 16);
    const mark = await buyer(secret, mail);
    assert.match(mark, /^[a-f0-9]{8}-[a-f0-9]{4}-4[a-f0-9]{3}-[89ab][a-f0-9]{3}-[a-f0-9]{12}$/);
    expected[6] = (expected[6] & 15) | 64;
    expected[8] = (expected[8] & 63) | 128;
    assert.equal(mark.replaceAll("-", ""), expected.toString("hex"));
    assert.equal(await buyer(secret, mail), mark);
    assert.notEqual(await buyer(secret, "other"), mark);
    const number = "12345678901234567890";
    const first = await lock(secret, number);
    const second = await lock(secret, number);
    assert.notEqual(first, second);
    assert.notDeepEqual(Buffer.from(first, "base64").subarray(0, 12), Buffer.from(second, "base64").subarray(0, 12));
    assert.equal(await unlock(secret, first), number);
    const bytes = Buffer.from(first, "base64");
    bytes[12] ^= 1;
    await assert.rejects(unlock(secret, bytes.toString("base64")));
    await assert.rejects(unlock(secret + "x", first));
});

for (const literal of [false, true]) {
    test(`Apple JWT verifies, has the contract fields, and accepts ${literal ? "literal" : "real"} newlines`, async t => {
        const v = visit(t, { APPLE_KEY: literal ? pem.replaceAll("\n", "\\n") : pem });
        const account = await v.session();
        answer(await v.buy(account), 200);
        const call = v.appleCalls()[0];
        assert.equal(call.url, "https://api.storekit.apple.com/inApps/v1/subscriptions/12345678901234567890");
        assert.equal(call.method, "GET");
        assert.equal(call.redirect, "manual");
        const [header, payload, signature] = call.headers.authorization.slice(7).split(".");
        assert.deepEqual(JSON.parse(Buffer.from(header, "base64url")), { alg: "ES256", kid: "KEYMARK", typ: "JWT" });
        const iat = Math.floor(v.env.now() / 1000);
        assert.deepEqual(JSON.parse(Buffer.from(payload, "base64url")), { iss: "ISSUERMARK", iat, exp: iat + 300, aud: "appstoreconnect-v1", bid: app });
        assert.equal(await crypto.subtle.verify({ name: "ECDSA", hash: "SHA-256" }, key.publicKey, Buffer.from(signature, "base64url"),
            new TextEncoder().encode(`${header}.${payload}`)), true);
        assert.deepEqual(v.logs, []);
    });
}

for (const product of ["month", "pack"]) {
    test(`${product}: buying, replaying after spending, and simultaneous reports count once`, async t => {
        const v = visit(t);
        const account = await v.session();
        const results = await Promise.all([v.buy(account, product), v.buy(account, product)]);
        results.forEach(result => { answer(result, 200); });
        const size = product === "month" ? 100 : 50;
        assert.equal(results.at(-1).body[product], size);
        answer(await v.ask(account), 200);
        assert.equal((await v.buy(account, product)).body[product], size - 1);
        assert.equal((await v.buy(account, product)).body[product], size - 1);
        assert.equal((await v.rows("packs")).length, product === "pack" ? 1 : 0);
        assert.equal((await v.rows("asks")).length, 0);
        assert.equal((await v.rows("paid"))[0].today, 1);
        assert.deepEqual(v.logs, []);
    });
}

test("only a later subscription end resets its month; a quantity adds that many packs", async t => {
    const v = visit(t, { MONTH_ASKS: "3", PACK_ASKS: "2" });
    const account = await v.session();
    await v.buy(account);
    await v.ask(account);
    const end = v.end;
    v.env.MONTH_ASKS = "9";
    v.end -= 1000;
    assert.equal((await v.buy(account)).body.month, 2);
    assert.equal((await v.rows("paid"))[0].until, end);
    v.transaction.quantity = 3;
    assert.equal((await v.buy(account, "pack", "22222222222222222222")).body.pack, 6);
    assert.equal((await v.buy(account, "pack", "22222222222222222222")).body.pack, 6);
    v.end = end + 30 * 86400000;
    const renewed = await v.buy(account);
    assert.equal(renewed.body.month, 9);
    assert.equal(renewed.body.pack, 6);
});

for (const product of ["month", "pack"]) {
    test(`${product}: another account's mark is other; a missing mark is PUT before counting`, async t => {
        const v = visit(t);
        const account = await v.session();
        const other = await v.session("two@example.test");
        answer(await v.buy(other, product), 403, "other");
        assert.equal((await v.rows("paid")).length, 0);
        v.transaction.appAccountToken = undefined;
        v.transaction.originalTransactionId = "77777777777777777777";
        const arrived = deferred();
        const resume = deferred();
        v.appleReply = async (url, options) => {
            if (options.method === "PUT") {
                assert.equal(url, "https://api.storekit.apple.com/inApps/v1/transactions/77777777777777777777/appAccountToken");
                assert.deepEqual(JSON.parse(options.body), { appAccountToken: account.buyer });
                assert.equal(options.redirect, "manual");
                arrived.resolve();
                await resume.promise;
            }
        };
        const pending = v.buy(account, product);
        await arrived.promise;
        assert.equal((await v.rows("paid")).length, 0);
        assert.equal((await v.rows("packs")).length, 0);
        resume.resolve();
        answer(await pending, 200);
        assert.equal((await v.rows("paid"))[0][product], product === "month" ? 100 : 50);
        if (product === "month") {
            assert.equal(await unlock(v.env.SECRET, (await v.rows("paid"))[0].purchase), "77777777777777777777");
        }
        assert.equal(v.appleCalls().filter(call => call.method === "PUT").length, 1);
    });

    test(`${product}: a failed mark counts nothing and a later retry counts`, async t => {
        const v = visit(t);
        const account = await v.session();
        v.transaction.appAccountToken = undefined;
        v.appleReply = (url, options) => options.method === "PUT" ? new Response(null, { status: 500 }) : undefined;
        answer(await v.buy(account, product), 500, "down");
        assert.equal((await v.rows("paid")).length, 0);
        assert.equal((await v.rows("packs")).length, 0);
        assert.deepEqual(v.logs, ["apple: down"]);
        v.appleReply = null;
        answer(await v.buy(account, product), 200);
    });
}

for (const product of ["month", "pack"]) {
    for (const [field, value] of [["bundleId", "wrong"], ["productId", `${app}.wrong`], ["type", "wrong"], ["environment", "Sandbox"]]) {
        test(`${product}: wrong ${field} is none and never marked`, async t => {
            const v = visit(t, { TESTERS: "*" });
            const account = await v.session();
            v.transaction = { [field]: value, appAccountToken: undefined };
            answer(await v.buy(account, product), 409, "none");
            assert.equal(v.appleCalls().length, 1);
            assert.equal((await v.rows("paid")).length, 0);
        });
    }
    test(`${product}: a paid-back purchase is over and is not marked`, async t => {
        const v = visit(t);
        const account = await v.session();
        v.transaction = { revocationDate: v.env.now(), appAccountToken: undefined };
        answer(await v.buy(account, product), 410, "over");
        assert.equal(v.appleCalls().length, 1);
        assert.equal((await v.rows("paid")).length, 0);
    });
}

test("a pack's answer must name the transaction asked for", async t => {
    const v = visit(t);
    const account = await v.session();
    v.transaction.transactionId = "99999999999999999999";
    answer(await v.buy(account, "pack"), 409, "none");
    assert.equal((await v.rows("packs")).length, 0);
});

test("ended and inactive months are over, including at the exact end", async t => {
    const v = visit(t);
    const account = await v.session();
    v.transaction.appAccountToken = undefined;
    for (const status of [2, 3, 4, 5]) {
        v.status = status;
        answer(await v.buy(account), 410, "over");
    }
    v.status = 1;
    v.end = v.env.now();
    answer(await v.buy(account), 410, "over");
    assert.equal(v.appleCalls().every(call => call.method === "GET"), true);
    assert.equal((await v.rows("paid")).length, 0);
});

for (const product of ["month", "pack"]) {
    for (const tester of ["", "someone@example.test", "one@example.test", "*"]) {
        test(`${product}: sandbox follows a real 404 for ${tester === "*" ? "any tester" : tester === "one@example.test" ? "a listed tester" : tester ? "a stranger" : "no testers"}`, async t => {
            const v = visit(t, { TESTERS: tester });
            const account = await v.session();
            v.transaction.environment = "Sandbox";
            v.appleReply = url => url.startsWith("https://api.storekit.apple.com/") ? Response.json({ errorCode: 4040010 }, { status: 404 }) : undefined;
            const allowed = tester === "*" || tester === "one@example.test";
            answer(await v.buy(account, product), allowed ? 200 : 409, allowed ? undefined : "none");
            assert.equal(v.appleCalls().length, allowed ? 2 : 1);
            if (allowed) {
                assert.equal(v.appleCalls()[1].url.startsWith("https://api.storekit-sandbox.apple.com/"), true);
            }
        });
    }
}

test("a sandbox mark is PUT on that same store; its unknown number is none", async t => {
    const v = visit(t, { TESTERS: "one@example.test" });
    const account = await v.session();
    v.transaction = { environment: "Sandbox", appAccountToken: undefined };
    v.appleReply = url => url.startsWith("https://api.storekit.apple.com/") ? Response.json({ errorCode: 4040010 }, { status: 404 }) : undefined;
    answer(await v.buy(account, "pack"), 200);
    assert.equal(v.appleCalls().at(-1).url.startsWith("https://api.storekit-sandbox.apple.com/"), true);
    assert.equal(v.appleCalls().at(-1).method, "PUT");
    v.appleReply = () => Response.json({ errorCode: 4040010 }, { status: 404 });
    answer(await v.buy(account), 409, "none");
});

for (const [mode, log] of [[429, "limit"], [503, "down"], [302, "down"], [204, "down"], ["network", "down"], ["missing", "down"], ["json", "bad"]]) {
    test(`Apple ${mode} is down, logs a fixed word, and never tries sandbox`, async t => {
        const v = visit(t, { TESTERS: "*" });
        const account = await v.session();
        v.appleReply = () => {
            if (mode === "network") {
                throw new Error("PRIVATE PROVIDER TEXT");
            }
            if (mode === "missing") {
                return null;
            }
            return new Response(mode === "json" ? "PRIVATE PROVIDER TEXT" : null, { status: typeof mode === "number" ? mode : 200 });
        };
        answer(await v.buy(account), 500, "down");
        assert.deepEqual(v.logs, [`apple: ${log}`]);
        assert.equal(v.appleCalls().length, 1);
        assert.equal((await v.rows("paid")).length, 0);
    });
}

for (const stage of ["fetch", "body"]) {
    test(`Apple ${stage} is bounded by 10 seconds even when the injected fetch ignores abort`, async t => {
        const v = visit(t);
        const account = await v.session();
        const controller = new AbortController();
        const waits = [];
        t.mock.method(AbortSignal, "timeout", ms => { waits.push(ms); return controller.signal; });
        const arrived = deferred();
        v.appleReply = async () => {
            if (stage === "fetch") {
                arrived.resolve();
                return new Promise(() => {});
            }
            return { status: 200, json() { arrived.resolve(); return new Promise(() => {}); } };
        };
        const pending = v.buy(account);
        await arrived.promise;
        controller.abort();
        answer(await pending, 500, "down");
        assert.deepEqual(waits, [10000]);
        assert.deepEqual(v.logs, ["apple: down"]);
        assert.equal((await v.rows("paid")).length, 0);
    });
}

test("unreadable Apple envelopes and transactions are faults, not unknown purchases", async t => {
    const v = visit(t);
    const account = await v.session();
    const bodies = [null, [], {}, { data: [] }, { environment: "Production", bundleId: app, data: [null] },
        { environment: "Production", bundleId: app, data: [{ subscriptionGroupIdentifier: "1", lastTransactions: [{}] }] }];
    for (const body of bodies) {
        v.appleReply = () => Response.json(body);
        answer(await v.buy(account), 500, "down");
    }
    for (const body of [{}, { signedTransactionInfo: "bad" }, { signedTransactionInfo: "e30._w.c2ln" }, { signedTransactionInfo: signed([]) },
        { signedTransactionInfo: signed({ transactionId: "1" }) }]) {
        v.appleReply = () => Response.json(body);
        answer(await v.buy(account, "pack"), 500, "down");
    }
    v.appleReply = null;
    for (const transaction of [{ quantity: 0 }, { quantity: 1.5 }, { appAccountToken: 1 }, { revocationDate: "1" }, { originalTransactionId: null }]) {
        v.transaction = transaction;
        answer(await v.buy(account, "pack"), 500, "down");
    }
    v.transaction = { expiresDate: "not a time" };
    answer(await v.buy(account), 500, "down");
    assert.equal(v.logs.every(log => log === "apple: bad"), true);
    assert.equal((await v.rows("paid")).length, 0);
    v.transaction = { unknownField: "unknown", appAccountToken: account.buyer.toUpperCase() };
    answer(await v.buy(account), 200);
});

test("an empty, well-formed subscription result is none", async t => {
    const v = visit(t);
    const account = await v.session();
    v.appleReply = () => Response.json({ environment: "Production", bundleId: app, data: [] });
    answer(await v.buy(account), 409, "none");
    assert.deepEqual(v.logs, []);
});

test("missing or wrong Apple credentials affect Apple alone; new settings are typed", async t => {
    const v = visit(t, { ASKS_ALL: "50" });
    const account = await v.session();
    for (const name of ["APPLE_KEY", "APPLE_KEY_ID", "APPLE_ISSUER"]) {
        const original = v.env[name];
        for (const value of [undefined, "", " "]) {
            v.env[name] = value;
            answer(await v.balance(account), 200);
            answer(await v.buy(account), 500, "down");
            v.env.FREE = "*";
            answer(await v.ask(account), 200);
            v.env.FREE = "";
        }
        v.env[name] = original;
    }
    v.env.APPLE_KEY = "wrong key";
    answer(await v.buy(account), 500, "down");
    for (const name of ["FREE", "TESTERS", "APPLE_KEY", "APPLE_KEY_ID", "APPLE_ISSUER"]) {
        const value = v.env[name];
        v.env[name] = 1;
        answer(await v.balance(account), 500, "down");
        v.env[name] = value;
    }
});

test("whoever is free is asked nothing of Apple, but what they bought is counted for later", async t => {
    const v = visit(t, { FREE: "one@example.test", ASKS_ALL: "50" });
    const account = await v.session();
    const key = v.env.APPLE_KEY;
    v.env.APPLE_KEY = undefined;
    assert.deepEqual((await v.balance(account)).body, { free: true });
    answer(await v.ask(account), 200);
    assert.equal(v.appleCalls().length, 0);
    assert.equal((await v.rows("paid")).length, 0);
    answer(await v.buy(account, "wrong", "not a number"), 400, "bad");
    answer(await v.request("paid", { purchase: "" }, account), 400, "bad");
    answer(await v.request("paid", {}, account, "{"), 400, "bad");
    answer(await v.buy(account, "pack"), 500, "down");
    v.env.APPLE_KEY = key;
    assert.deepEqual(await v.buy(account, "pack"), { status: 200, body: { free: true } });
    assert.deepEqual(await v.buy(account, "month", "77777777777777777777"), { status: 200, body: { free: true } });
    assert.equal((await v.rows("asks"))[0].count, 1);
    v.env.FREE = "";
    const { body } = await v.balance(account);
    assert.deepEqual([body.free, body.month, body.pack], [false, 100, 50]);
    answer(await v.ask(account), 200);
    assert.equal((await v.rows("asks"))[0].count, 1);
    v.env.FREE = "one@example.test";
    answer(await v.ask(account), 200);
    assert.equal((await v.rows("asks"))[0].count, 2);
    assert.equal((await v.rows("paid"))[0].month, 99);
});

test("paid route authenticates first, validates pairs, accepts no body and limits by scrambled account", async t => {
    const v = visit(t);
    answer(await v.request("paid", {}, undefined, "{"), 401, "out");
    const account = await v.session();
    for (const body of [{ product: "month" }, { purchase: "123" }, { product: "other", purchase: "123" },
        { product: "pack", purchase: 123 }, { product: "pack", purchase: "123a" }, { product: "pack", purchase: "" }]) {
        answer(await v.request("paid", body, account), 400, "bad");
    }
    answer(await v.request("paid", {}, account, "{"), 400, "bad");
    const standing = await v.request("paid", {}, account, null);
    assert.deepEqual(standing.body, { free: false, buyer: account.buyer, until: null, month: 0, pack: 0, sizes: { month: 100, pack: 50 } });
    const keys = [];
    v.env.DOOR.limit = async ({ key }) => { keys.push(key); return { success: keys.length <= 10 }; };
    for (let i = 0; i < 12; i += 1) {
        answer(await v.balance(account), i < 10 ? 200 : 429, i < 10 ? undefined : "wait");
    }
    assert.deepEqual(keys, Array(12).fill(`paid:${account.mail}`));
});

for (const setting of ["MONTH_ASKS", "PACK_ASKS"]) {
    test(`${setting}: zero and bad sizes sell nothing and are reported as zero`, async t => {
        const v = visit(t);
        const account = await v.session();
        for (const value of ["0", "-1", "1.5", "", "wat", "9007199254740993", undefined, null, true, {}, -1, Infinity]) {
            v.env[setting] = value;
            const product = setting === "MONTH_ASKS" ? "month" : "pack";
            assert.equal((await v.balance(account)).body.sizes[product], 0);
            answer(await v.buy(account, product), 500, "down");
        }
        assert.equal((await v.rows("paid")).length, 0);
        assert.equal((await v.rows("packs")).length, 0);
        assert.equal(v.appleCalls().length, 0);
    });
}

test("paid asks spend month then pack and ignore the free global cap", async t => {
    const v = visit(t, { MONTH_ASKS: "1", PACK_ASKS: "1" });
    const account = await v.session();
    await v.buy(account);
    await v.buy(account, "pack", "22222222222222222222");
    answer(await v.ask(account), 200);
    assert.deepEqual((await v.rows("paid")).map(row => [row.month, row.pack, row.today]), [[0, 1, 1]]);
    answer(await v.ask(account), 200);
    assert.deepEqual((await v.rows("paid")).map(row => [row.month, row.pack, row.today]), [[0, 0, 2]]);
    answer(await v.ask(account), 402, "pay");
    assert.equal((await v.rows("asks")).length, 0);
});

for (const product of ["month", "pack"]) {
    test(`${product}: two simultaneous asks cannot spend the last ask twice`, async t => {
        const v = visit(t, { MONTH_ASKS: "1", PACK_ASKS: "1" });
        const account = await v.session();
        await v.buy(account, product);
        const results = await Promise.all([v.ask(account), v.ask(account)]);
        assert.deepEqual(results.map(result => result.status).sort(), [200, 402]);
        assert.equal((await v.rows("paid"))[0][product], 0);
        assert.equal((await v.rows("paid"))[0].today, 1);
        assert.equal(v.calls.filter(call => !call.url.includes("storekit")).length, 1);
    });
}

test("the day's cap is day when a paid ask remains and pay otherwise; midnight resets it", async t => {
    const v = visit(t, { ASKS_EACH: "1", PACK_ASKS: "2" });
    const account = await v.session();
    await v.buy(account, "pack");
    const results = await Promise.all([v.ask(account), v.ask(account)]);
    assert.deepEqual(results.map(result => result.status).sort(), [200, 429]);
    answer(results.find(result => result.status === 429), 429, "day");
    v.advance(86400000);
    answer(await v.ask(account), 200);
    answer(await v.ask(account), 402, "pay");
    assert.equal((await v.rows("paid"))[0].today, 1);
});

for (const product of ["month", "pack"]) {
    for (const by of ["claude", "gpt"]) {
        test(`${product}/${by}: only unusable-model words give back an ask and never its day count`, async t => {
            const v = visit(t);
            const account = await v.session();
            await v.buy(account, product);
            const size = product === "month" ? 100 : 50;
            let spent = 0;
            let today = 0;
            for (const [mode, why, refund] of [[503, "down", true], [429, "limit", true], [401, "down", true], [402, "down", true], [400, "bad", true],
                ["timeout", "timeout", false], ["refused", "refused", false], ["cut", "cut", false], ["empty", "empty", false]]) {
                v.modelReply = () => {
                    if (typeof mode === "number") {
                        return new Response(null, { status: mode });
                    }
                    if (mode === "timeout") {
                        throw new DOMException("PRIVATE PROVIDER TEXT", "TimeoutError");
                    }
                    return Response.json(by === "claude" ? { content: [{ type: "text", text: "" }], stop_reason: mode === "cut" ? "max_tokens" : mode === "refused" ? "refusal" : "end_turn" }
                        : { status: mode === "cut" ? "incomplete" : "completed", output: [{ type: "message", content: [{ type: mode === "refused" ? "refusal" : "output_text", text: "" }] }] });
                };
                answer(await v.ask(account, { ...words, by }), 200, why);
                spent += refund ? 0 : 1;
                today += 1;
                const kept = (await v.rows("paid"))[0];
                assert.equal(kept[product], size - spent);
                assert.equal(kept.today, today);
            }
        });
    }
}

test("an old month's failure cannot credit the new month", async t => {
    const v = visit(t, { MONTH_ASKS: "2" });
    const account = await v.session();
    await v.buy(account);
    const arrived = deferred();
    const resume = deferred();
    v.modelReply = async () => { arrived.resolve(); await resume.promise; return new Response(null, { status: 503 }); };
    const pending = v.ask(account);
    await arrived.promise;
    v.end += 30 * 86400000;
    await v.buy(account);
    resume.resolve();
    answer(await pending, 200, "down");
    assert.equal((await v.rows("paid"))[0].month, 2);
    assert.equal((await v.rows("paid"))[0].today, 1);
});

test("an ask discovers a renewal before using a pack; validation and model key come first", async t => {
    const v = visit(t, { MONTH_ASKS: "2" });
    const account = await v.session();
    v.end = v.env.now() + 1000;
    await v.buy(account);
    await v.buy(account, "pack", "22222222222222222222");
    v.advance(1000);
    v.end += 30 * 86400000;
    v.calls.length = 0;
    answer(await v.ask(account, { by: "other", message: "Words." }), 400, "bad");
    v.env.ANTHROPIC_API_KEY = "";
    answer(await v.ask(account), 200, "down");
    assert.equal(v.calls.length, 0);
    v.env.ANTHROPIC_API_KEY = "model";
    answer(await v.ask(account), 200);
    assert.equal(v.calls[0].url.includes("/subscriptions/"), true);
    assert.equal((await v.rows("paid"))[0].month, 1);
    assert.equal((await v.rows("paid"))[0].pack, 50);
});

test("renewal asks about the locked original number even when a later transaction was reported", async t => {
    const v = visit(t);
    const account = await v.session();
    v.end = v.env.now() + 1000;
    v.transaction.originalTransactionId = "77777777777777777777";
    await v.buy(account);
    v.advance(1000);
    v.end += 30 * 86400000;
    answer(await v.ask(account), 200);
    assert.equal(v.appleCalls()[1].url, "https://api.storekit.apple.com/inApps/v1/subscriptions/77777777777777777777");
});

for (const missing of [false, true]) {
    test(`an ${missing ? "unknown" : "ended"} renewal waits an hour on asks, but paid checks immediately`, async t => {
        const v = visit(t);
        const account = await v.session();
        v.end = v.env.now() + 1000;
        await v.buy(account);
        await v.buy(account, "pack", "22222222222222222222");
        v.advance(1000);
        v.status = 2;
        if (missing) {
            v.appleReply = () => Response.json({ errorCode: 4040010 }, { status: 404 });
        }
        v.calls.length = 0;
        answer(await v.ask(account), 200);
        answer(await v.ask(account), 200);
        assert.equal(v.appleCalls().length, 1);
        v.advance(3599999);
        answer(await v.ask(account), 200);
        assert.equal(v.appleCalls().length, 1);
        v.advance(1);
        answer(await v.ask(account), 200);
        assert.equal(v.appleCalls().length, 2);
        const balance = await v.balance(account);
        answer(balance, 200);
        assert.equal(balance.body.until, null);
        assert.equal(balance.body.month, 0);
        assert.equal(v.appleCalls().length, 3);
        assert.equal((await v.rows("paid"))[0].pack, 46);
    });
}

test("Apple down at renewal spends nothing, keeps no failed hour wait, then retries", async t => {
    const v = visit(t);
    const account = await v.session();
    v.end = v.env.now() + 1000;
    await v.buy(account);
    await v.buy(account, "pack", "22222222222222222222");
    v.advance(1000);
    v.appleReply = () => new Response(null, { status: 503 });
    answer(await v.ask(account), 500, "down");
    let kept = (await v.rows("paid"))[0];
    assert.equal(kept.pack, 50);
    assert.equal(kept.today, 0);
    v.appleReply = null;
    v.end += 30 * 86400000;
    answer(await v.ask(account), 200);
    kept = (await v.rows("paid"))[0];
    assert.equal(kept.pack, 50);
    assert.equal(kept.month, 99);
});

test("two asks at once as a month ends both find it renewed, and it is one month", async t => {
    const v = visit(t);
    const account = await v.session();
    v.end = v.env.now() + 1000;
    await v.buy(account);
    v.advance(1000);
    v.end += 30 * 86400000;
    for (const result of await Promise.all([v.ask(account), v.ask(account), v.balance(account)])) {
        answer(result, 200);
    }
    assert.equal((await v.rows("paid"))[0].month, 98);
});

test("after a no, Apple is not asked again at an ask for an hour", async t => {
    const v = visit(t);
    const account = await v.session();
    v.end = v.env.now() + 1000;
    await v.buy(account);
    await v.buy(account, "pack", "22222222222222222222");
    v.advance(1000);
    v.status = 2;
    v.calls.length = 0;
    answer(await v.ask(account), 200);
    v.advance(3599999);
    answer(await v.ask(account), 200);
    assert.equal(v.appleCalls().length, 1);
    v.advance(1);
    answer(await v.ask(account), 200);
    assert.equal(v.appleCalls().length, 2);
});

test("a subscription taken up again with another sign-in is no month here, and the packs can be used", async t => {
    const v = visit(t);
    const first = await v.session();
    v.end = v.env.now() + 1000;
    await v.buy(first);
    await v.buy(first, "pack", "22222222222222222222");
    v.advance(1000);
    v.end += 30 * 86400000;
    const second = await v.session("two@example.test");
    v.transaction.appAccountToken = second.buyer;
    answer(await v.buy(second), 200);
    answer(await v.ask(first), 200);
    const { body } = await v.balance(first);
    assert.deepEqual([body.until, body.month, body.pack], [null, 0, 49]);
    assert.equal((await v.balance(second)).body.month, 100);
});

test("deleting keeps the month's balance and day counts, erases pack and purchase, and preserves replay markers", async t => {
    const v = visit(t, { MONTH_ASKS: "2", ASKS_EACH: "1" });
    const account = await v.session();
    await v.buy(account);
    await v.buy(account, "pack", "22222222222222222222");
    await v.ask(account);
    const second = await v.session("two@example.test");
    v.advance(60000);
    const anotherPhone = await v.session();
    v.advance(60000);
    await v.request("code", { mail: "one@example.test" });
    answer(await v.request("forget", {}, account), 200);
    answer(await v.balance(anotherPhone), 401, "out");
    assert.equal((await v.rows("sessions")).length, 1);
    const kept = (await v.rows("paid"))[0];
    assert.equal(kept.purchase, null);
    assert.equal(kept.pack, 0);
    assert.equal(kept.month, 1);
    assert.equal(kept.today, 1);
    assert.equal((await v.rows("codes")).find(row => row.mail === account.mail).code, null);
    assert.equal((await v.rows("packs")).length, 1);
    answer(await v.balance(second), 200);
    v.advance(60000);
    const again = await v.session();
    const balance = await v.balance(again);
    assert.equal(balance.body.month, 1);
    assert.equal(balance.body.buyer, account.buyer);
    assert.equal((await v.buy(again)).body.month, 1);
    answer(await v.ask(again), 429, "day");
    assert.equal((await v.buy(again, "pack", "22222222222222222222")).body.pack, 0);
});

test("a failed pack transaction leaves neither credit nor its replay marker", async t => {
    const v = visit(t);
    const account = await v.session();
    const batch = v.env.DB.batch;
    v.env.DB.batch = statements => batch([...statements, v.db.prepare("INSERT INTO missing_table VALUES (1)")]);
    answer(await v.buy(account, "pack"), 500, "down");
    assert.equal((await v.rows("paid")).length, 0);
    assert.equal((await v.rows("packs")).length, 0);
    v.env.DB.batch = batch;
    assert.equal((await v.buy(account, "pack")).body.pack, 50);
});

test("midnight during a renewal counts the ask on the new day", async t => {
    const v = visit(t, { ASKS_EACH: "1" });
    const account = await v.session();
    v.end = v.env.now() + 1000;
    await v.buy(account);
    v.advance(12 * 3600000 - 1);
    v.end += 30 * 86400000;
    v.appleReply = () => { v.advance(2); };
    answer(await v.ask(account), 200);
    answer(await v.ask(account), 429, "day");
    const kept = (await v.rows("paid"))[0];
    assert.equal(kept.day, Math.floor(v.env.now() / 86400000));
    assert.equal(kept.today, 1);
});

test("zero and invalid daily paid limits cannot spend a balance", async t => {
    const v = visit(t);
    const account = await v.session();
    await v.buy(account);
    for (const value of ["0", "-1", "bad", "1.5", undefined]) {
        v.env.ASKS_EACH = value;
        answer(await v.ask(account), 429, "day");
    }
    assert.equal((await v.rows("paid"))[0].month, 100);
    assert.equal((await v.rows("paid"))[0].today, 0);
    assert.equal(v.calls.filter(call => !call.url.includes("storekit")).length, 0);
});

for (const product of ["month", "pack"]) {
    test(`${product}: a purchase under way at deletion counts nothing, even after signing back in`, async t => {
        const v = visit(t);
        const account = await v.session();
        const arrived = deferred();
        const resume = deferred();
        v.appleReply = async () => { arrived.resolve(); await resume.promise; };
        const buying = v.buy(account, product);
        await arrived.promise;
        await v.request("forget", {}, account);
        v.advance(60000);
        const again = await v.session();
        resume.resolve();
        answer(await buying, 401, "out");
        assert.equal((await v.rows("paid")).length, 0);
        assert.equal((await v.rows("packs")).length, 0);
        v.appleReply = null;
        answer(await v.buy(again, product), 200);
    });

    test(`${product}: a failure after deletion gives nothing back, even after a new session`, async t => {
        const v = visit(t);
        const account = await v.session();
        await v.buy(account, product);
        const arrived = deferred();
        const resume = deferred();
        v.modelReply = async () => { arrived.resolve(); await resume.promise; return new Response(null, { status: 503 }); };
        const asking = v.ask(account);
        await arrived.promise;
        await v.request("forget", {}, account);
        v.advance(60000);
        await v.session();
        resume.resolve();
        answer(await asking, 200, "down");
        const kept = (await v.rows("paid"))[0];
        assert.equal(kept[product], product === "month" ? 99 : 0);
        assert.equal(kept.today, 1);
        assert.equal(kept.purchase, null);
    });
}

test("daily clearing preserves packs and current balances, removes only spent old rows, and runs with broken settings", async t => {
    const v = visit(t);
    const now = v.env.now();
    const day = Math.floor(now / 86400000);
    const values = [
        ["active", "locked", now + 1, 7, 0, day - 1, 3],
        ["recent", "locked", now - 89 * 86400000, 7, 0, day - 1, 3],
        ["old", "locked", now - 90 * 86400000, 7, 0, day - 1, 3],
        ["has-pack", "locked", 0, 0, 1, day - 1, 3],
        ["deleted", null, now - 1, 7, 0, day - 1, 3],
        ["today", null, now - 1, 0, 0, day, 3],
        ["deleted-active", null, now + 1, 7, 0, day - 1, 3]
    ];
    for (const [mail, number, until, month, pack, keptDay, today] of values) {
        await v.db.prepare("INSERT INTO paid VALUES (?, ?, ?, ?, ?, 0, ?, ?, 0)").bind(mail, number, until, month, pack, keptDay, today).run();
    }
    await v.db.prepare("INSERT INTO packs VALUES ('scrambled')").run();
    await v.db.prepare("INSERT INTO months VALUES ('over', 'a', ?), ('under way', 'a', ?)").bind(now, now + 1).run();
    v.env.SECRET = "";
    v.env.EMAIL = null;
    const pending = [];
    worker.scheduled({}, v.env, { waitUntil(work) { pending.push(work); } });
    await Promise.all(pending);
    const rows = await v.rows("paid");
    assert.deepEqual(rows.map(row => row.mail).sort(), ["active", "recent", "has-pack", "today", "deleted-active"].sort());
    assert.equal(rows.find(row => row.mail === "today").today, 3);
    assert.equal(rows.filter(row => row.mail !== "today").every(row => row.today === 0 && row.day === day), true);
    assert.equal((await v.rows("packs")).length, 1);
    assert.deepEqual((await v.rows("months")).map(row => row.number), ["under way"]);
    assert.deepEqual(v.logs, []);
});

test("all columns and log methods stay free of addresses, tokens, codes, keys, price and purchase numbers", async t => {
    const v = visit(t);
    const logs = [];
    for (const name of ["log", "info", "warn", "error", "debug", "trace"]) {
        t.mock.method(console, name, (...values) => { logs.push(values.join(" ")); });
    }
    const address = "addressmark@example.test";
    const account = await v.session(address);
    const code = v.mail.text.slice(0, 6);
    const monthNumber = "12345678901234567890";
    const packNumber = "22222222222222222222";
    const originalNumber = "33333333333333333333";
    const price = "PRICEMARK";
    v.transaction = { originalTransactionId: originalNumber, price, currency: "COUNTRYMARK" };
    const snapshots = [];
    async function keep()
    {
        for (const table of ["codes", "sessions", "asks", "paid", "months", "packs"]) {
            snapshots.push(...await v.rows(table));
        }
    }
    await keep();
    await v.buy(account, "month", monthNumber);
    await keep();
    await v.buy(account, "pack", packNumber);
    await keep();
    await v.ask(account);
    await keep();
    const marks = [address, account.token, monthNumber, packNumber, originalNumber, price, "COUNTRYMARK", "MODELKEYMARK", "KEYMARK", "ISSUERMARK", pem, v.env.SECRET];
    v.appleReply = () => { throw new Error(marks.join(" ")); };
    await v.buy(account);
    v.modelReply = () => { throw new Error(marks.join(" ")); };
    await v.ask(account);
    await v.request("forget", {}, account);
    await keep();
    const kept = JSON.stringify({ logs, snapshots });
    for (const mark of marks) {
        assert.equal(kept.includes(mark), false);
    }
    assert.equal([...logs, ...snapshots.flatMap(row => Object.values(row))].map(String).includes(code), false);
    assert.deepEqual(logs, ["apple: down", "claude: down"]);
    assert.deepEqual((await v.db.prepare("PRAGMA table_info(packs)").all()).results.map(column => column.name), ["number"]);
    assert.deepEqual((await v.db.prepare("PRAGMA table_info(paid)").all()).results.map(column => column.name), ["mail", "purchase", "until", "month", "pack", "looked", "day", "today", "deleted"]);
    assert.deepEqual((await v.db.prepare("PRAGMA table_info(months)").all()).results.map(column => column.name), ["number", "mail", "until"]);
});

test("a month with no mark, told by three accounts at once, is counted for one", async t => {
    const v = visit(t);
    const accounts = [];
    for (const name of ["one", "two", "three"]) {
        accounts.push(await v.session(`${name}@example.test`));
    }
    v.transaction.appAccountToken = undefined;
    const all = deferred();
    let looks = 0;
    v.appleReply = async (url, options) => {
        if (options.method === "GET") {
            looks += 1;
            if (looks === 3) {
                all.resolve();
            }
            await all.promise;
        }
    };
    const results = await Promise.all(accounts.map(account => v.buy(account)));
    assert.deepEqual(results.map(result => result.status).sort(), [200, 403, 403]);
    assert.deepEqual((await v.rows("paid")).map(row => row.month), [100]);
    assert.equal((await v.rows("months")).length, 1);
});

for (const product of ["month", "pack"]) {
    test(`an empty mark on a ${product} is no mark, and it is given this account's`, async t => {
        const v = visit(t);
        const account = await v.session();
        v.transaction.appAccountToken = "";
        answer(await v.buy(account, product), 200);
        assert.deepEqual(JSON.parse(v.appleCalls().at(-1).body), { appAccountToken: account.buyer });
    });
}

test("with months no longer counted the packs can be used, and Apple is not asked", async t => {
    const v = visit(t);
    const account = await v.session();
    await v.buy(account);
    await v.buy(account, "pack", "22222222222222222222");
    v.advance(31 * 86400000);
    v.end = v.env.now() + 86400000;
    v.env.MONTH_ASKS = "0";
    v.calls.length = 0;
    answer(await v.ask(account), 200);
    const { body } = await v.balance(account);
    assert.deepEqual([body.until, body.month, body.pack], [null, 0, 49]);
    assert.equal(v.appleCalls().length, 0);
    v.env.MONTH_ASKS = "100";
    assert.equal((await v.balance(account)).body.month, 100);
});

for (const [status, code, unknown] of [[404, 4040001, true], [404, 4040005, true], [404, 4040010, true], [400, 4000006, true],
    [400, 4000008, true], [404, 4040002, false], [404, 4040004, false], [404, 4040006, false], [404, null, false], [400, null, false]]) {
    test(`Apple's ${status} ${code ?? "with no number"} is ${unknown ? "none" : "down, and a pack is not spent on it"}`, async t => {
        const v = visit(t);
        const account = await v.session();
        await v.buy(account);
        await v.buy(account, "pack", "22222222222222222222");
        v.advance(31 * 86400000);
        v.appleReply = () => code ? Response.json({ errorCode: code }, { status }) : new Response("no", { status });
        answer(await v.buy(account, "month", "99"), unknown ? 409 : 500, unknown ? "none" : "down");
        answer(await v.ask(account), unknown ? 200 : 500);
        assert.equal((await v.rows("paid"))[0].pack, unknown ? 49 : 50);
    });
}

for (const [tester, sandbox] of [[true, "knows"], [true, "none"], [true, "shut"], [false, "knows"]]) {
    test(`a 401 from the real store: ${tester ? `the sandbox is asked for a tester and ${sandbox}` : "no sandbox for a stranger"}`, async t => {
        const v = visit(t, { TESTERS: tester ? "one@example.test" : "" });
        const account = await v.session();
        v.transaction.environment = "Sandbox";
        v.appleReply = url => !url.includes("sandbox") || sandbox === "shut" ? new Response("no", { status: 401 })
            : sandbox === "none" ? Response.json({ errorCode: 4040010 }, { status: 404 }) : undefined;
        const works = tester && sandbox === "knows";
        answer(await v.buy(account), works ? 200 : 500, works ? undefined : "down");
        assert.equal(v.appleCalls().length, tester ? 2 : 1);
        assert.equal(v.logs.every(line => line === "apple: auth"), true);
    });
}

for (const [source, end] of [["pack", "leave"], ["month", "leave"], ["pack", "forget"], ["month", "forget"]]) {
    test(`an ask from the ${source} that failed after ${end}: ${end === "leave" ? "given back" : "nothing is put back"}`, async t => {
        const v = visit(t);
        const account = await v.session();
        await v.buy(account, source);
        const asked = deferred();
        const go = deferred();
        v.modelReply = async () => {
            asked.resolve();
            await go.promise;
            return new Response(null, { status: 529 });
        };
        const pending = v.ask(account);
        await asked.promise;
        answer(await v.request(end, {}, account), 200);
        go.resolve();
        answer(await pending, 200);
        const kept = (await v.rows("paid"))[0];
        const size = source === "pack" ? 50 : 100;
        assert.equal(kept[source], end === "leave" ? size : source === "pack" ? 0 : size - 1);
    });
}

test("an ask and a purchase are handed to the host to finish, whatever the phone does", async t => {
    const v = visit(t);
    const account = await v.session();
    for (const [path, body] of [["paid", { product: "pack", purchase: "1" }], ["ask", words]]) {
        const kept = [];
        await worker.fetch(new Request(`https://force.example/v1/${path}`, {
            method: "POST", headers: { authorization: `Bearer ${account.token}` }, body: JSON.stringify(body)
        }), v.env, { waitUntil(work) { kept.push(work); } });
        assert.equal(kept.length, 1);
    }
});

test("the model gets what is left of the 55 seconds after Apple was slow", async t => {
    const v = visit(t);
    const account = await v.session();
    await v.buy(account);
    v.advance(31 * 86400000);
    v.end = v.env.now() + 86400000;
    v.appleReply = () => { v.advance(9500); };
    const waits = [];
    const real = AbortSignal.timeout;
    t.mock.method(AbortSignal, "timeout", ms => { waits.push(ms); return real.call(AbortSignal, ms); });
    answer(await v.ask(account), 200);
    answer(await v.ask(account), 200);
    assert.deepEqual(waits, [10000, 45000, 55000]);
});

for (const later of [true, false]) {
    test(`two subscriptions on one account are both counted, the second ending ${later ? "later" : "sooner"}`, async t => {
        const v = visit(t);
        const account = await v.session();
        const end = v.end;
        await v.buy(account, "month", "1");
        await v.ask(account);
        v.end += later ? 86400000 : -86400000;
        assert.equal((await v.buy(account, "month", "2")).body.month, 199);
        const { body } = await v.buy(account, "month", "2");
        assert.deepEqual([body.month, body.until], [199, Math.max(end, v.end)]);
    });
}

test("a month told again after the account was deleted and made anew adds nothing, and is asked about at its end", async t => {
    const v = visit(t);
    const first = await v.session();
    await v.buy(first);
    await v.ask(first);
    await v.request("forget", {}, first);
    v.advance(61000);
    const second = await v.session();
    assert.equal((await v.buy(second)).body.month, 99);
    v.advance(31 * 86400000);
    v.end += 40 * 86400000;
    assert.equal((await v.balance(second)).body.month, 100);
});
