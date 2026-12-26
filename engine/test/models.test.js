// Exercise both adapters with captured requests and controlled responses.
import test from "node:test";
import assert from "node:assert/strict";
import http from "node:http";
import { claude, gpt, ModelError, waitFor } from "../models.js";

const secret = "sk-test-not-a-real-key";

function captureFetch(body, status = 200) {
    const calls = [];
    const fetch = async (url, init) => {
        calls.push({ url, init });
        return new Response(JSON.stringify(body), { status });
    };
    return { calls, fetch };
}

function captureReject(error) {
    const calls = [];
    const fetch = async (url, init) => {
        calls.push({ url, init });
        throw error;
    };
    return { calls, fetch };
}

function request(body, status, options = {}) {
    const captured = captureFetch(body, status);
    return { ...captured, run: options.adapter({
        key: secret,
        fetch: captured.fetch,
        ...options.options
    }) };
}

function listen(handler) {
    return new Promise((resolve, reject) => {
        const server = http.createServer(handler);
        server.once("error", reject);
        server.listen(0, "127.0.0.1", () => resolve(server));
    });
}

function errorBody(adapter, status, body = { error: "provider detail" }) {
    return adapter({ key: secret, fetch: async () => new Response(JSON.stringify(body), { status }) })({
        system: "rules",
        user: "question"
    });
}

function badJson(adapter) {
    return adapter({ key: secret, fetch: async () => new Response("not json", { status: 200 }) })({
        system: "rules",
        user: "question"
    });
}

const adapters = [
    {
        name: "Claude",
        adapter: claude,
        address: "https://api.anthropic.com/v1/messages",
        headers: {
            "x-api-key": secret,
            "anthropic-version": "2026-10-21",
            "anthropic-beta": "server-side-fallback-2026-07-01",
            "content-type": "application/json"
        },
        body: {
            model: "claude-opus-5-6",
            max_tokens: 16000,
            system: [{ type: "text", text: "rules", cache_control: { type: "ephemeral" } }],
            messages: [{ role: "user", content: "question" }],
            output_config: { effort: "medium" },
            fallbacks: "default"
        },
        answer: { content: [{ type: "thinking", thinking: "skip" }, { type: "text", text: "  first" }, { type: "text", text: " second  " }] }
    },
    {
        name: "GPT",
        adapter: gpt,
        address: "https://api.openai.com/v1/responses",
        headers: {
            authorization: `Bearer ${secret}`,
            "content-type": "application/json"
        },
        body: {
            model: "gpt-6.3-astra",
            instructions: "rules",
            input: "question",
            reasoning: { effort: "medium" },
            max_output_tokens: 25000,
            store: false
        },
        answer: { output: [{ type: "reasoning", summary: "skip" }, { type: "message", content: [{ type: "output_text", text: "  first" }, { type: "output_text", text: " second  " }] }] }
    }
];

for (const config of adapters) {
    test(`${config.name} sends the exact default request`, async () => {
        const captured = request(config.answer, 200, { adapter: config.adapter });
        assert.equal(await captured.run({ system: "rules", user: "question" }), "first second");
        assert.equal(captured.calls.length, 1);
        assert.equal(captured.calls[0].url, config.address);
        assert.equal(captured.calls[0].init.method, "POST");
        assert.deepEqual(captured.calls[0].init.headers, config.headers);
        assert.deepEqual(JSON.parse(captured.calls[0].init.body), config.body);
        assert.equal(captured.calls[0].init.redirect, "manual");
        assert.ok(captured.calls[0].init.signal instanceof AbortSignal);
    });

    test(`${config.name} applies model, effort and timeout options`, async () => {
        const captured = request(config.answer, 200, {
            adapter: config.adapter,
            options: { model: "custom-model", effort: "high", seconds: 7 }
        });
        const originalTimeout = AbortSignal.timeout;
        let timeoutMilliseconds;
        AbortSignal.timeout = milliseconds => {
            timeoutMilliseconds = milliseconds;
            return new AbortController().signal;
        };
        try {
            await captured.run({ system: "rules", user: "question" });
        } finally {
            AbortSignal.timeout = originalTimeout;
        }
        const init = captured.calls[0].init;
        const body = JSON.parse(init.body);
        assert.equal(body.model, "custom-model");
        assert.ok(init.signal instanceof AbortSignal);
        assert.equal(timeoutMilliseconds, 7000);
        if (config.name === "Claude") {
            assert.equal(body.output_config.effort, "high");
        } else {
            assert.equal(body.reasoning.effort, "high");
        }
    });

    test(`${config.name} maps provider statuses to one-word errors`, async () => {
        for (const [status, why] of [[401, "auth"], [403, "auth"], [402, "pay"], [429, "limit"], [500, "down"], [529, "down"], [400, "bad"], [404, "bad"], [301, "bad"], [302, "bad"], [307, "bad"], [308, "bad"]]) {
            await assert.rejects(errorBody(config.adapter, status), error => error instanceof ModelError && error.why === why && error.message === why);
        }
    });

    test(`${config.name} rejects malformed JSON and response shape`, async () => {
        await assert.rejects(badJson(config.adapter), error => error instanceof ModelError && error.why === "bad");
        const wrongShape = config.name === "Claude" ? { content: {} } : { output: {} };
        await assert.rejects(errorBody(config.adapter, 200, wrongShape), error => error instanceof ModelError && error.why === "bad");
    });

    test(`${config.name} maps fetch errors`, async () => {
        for (const [failure, why] of [[new TypeError("offline"), "down"], [new DOMException("x", "TimeoutError"), "timeout"], [new DOMException("x", "AbortError"), "timeout"]]) {
            await assert.rejects(config.adapter({ key: secret, fetch: async () => { throw failure; } })({ system: "rules", user: "question" }), error => error instanceof ModelError && error.why === why);
        }
    });

    test(`${config.name} says timeout when the time runs out while the answer arrives`, async () => {
        for (const name of ["TimeoutError", "AbortError"]) {
            const fetch = async () => ({ status: 200, json: async () => { throw new DOMException("x", name); } });
            await assert.rejects(config.adapter({ key: secret, fetch })({ system: "rules", user: "question" }), error => error instanceof ModelError && error.why === "timeout");
        }
    });

    test(`${config.name} reports empty output`, async () => {
        const empty = config.name === "Claude" ? { content: [] } : { output: [] };
        await assert.rejects(errorBody(config.adapter, 200, empty), error => error instanceof ModelError && error.why === "empty");
        const spaces = config.name === "Claude" ? { content: [{ type: "text", text: "  " }] } : { output: [{ type: "message", content: [{ type: "output_text", text: "  " }] }] };
        await assert.rejects(errorBody(config.adapter, 200, spaces), error => error instanceof ModelError && error.why === "empty");
    });

    // The real fetch, against two servers of this machine's own. The first sends it on to the second.
    test(`${config.name} never follows a redirect`, async () => {
        let followed = 0;
        const second = await listen((request, response) => {
            followed += 1;
            response.end(JSON.stringify(config.answer));
        });
        const first = await listen((request, response) => {
            request.resume();
            response.writeHead(307, { location: `http://127.0.0.1:${second.address().port}/` });
            response.end();
        });
        try {
            const fetch = (url, init) => globalThis.fetch(`http://127.0.0.1:${first.address().port}/`, init);
            const asked = config.adapter({ key: secret, fetch, seconds: 10 })({ system: "rules", user: "question" });
            await assert.rejects(asked, error => error instanceof ModelError && error.why === "bad");
            assert.equal(followed, 0);
        } finally {
            for (const server of [first, second]) {
                server.close();
                server.closeAllConnections();
            }
        }
    });

    test(`${config.name} never leaks the key in errors`, async () => {
        const adapter = config.adapter({
            key: secret,
            fetch: async () => new Response(JSON.stringify({ error: secret }), { status: 401 })
        });
        await assert.rejects(adapter({ system: "rules", user: "question" }), error => {
            assert.ok(error instanceof ModelError);
            for (const value of [error.message, error.why, String(error), JSON.stringify(error)]) {
                assert.ok(!value.includes(secret));
            }
            return true;
        });
    });
}

test("the wait is whole milliseconds, ten minutes at most, a minute when it is not above zero", () => {
    for (const [seconds, ms] of [
        [60, 60000], [32.3, 32300], [1.005, 1005], [0.0004, 1], [0.001, 1], [600, 600000], [601, 600000],
        [5000000, 600000], [1e306, 600000], [Infinity, 600000], [NaN, 60000], [0, 60000], [-5, 60000],
        ["12", 12000], ["soon", 60000], [undefined, 60000],
    ]) {
        assert.equal(waitFor(seconds), ms, String(seconds));
    }
});

test("an odd wait still sends the request", async () => {
    for (const adapter of [claude, gpt]) {
        for (const seconds of [32.3, 1.005, 5000000]) {
            const captured = captureReject(new Error("stop here"));
            const ask = adapter({ key: secret, fetch: captured.fetch, seconds });
            await assert.rejects(ask({ system: "rules", user: "question" }), error => error instanceof ModelError && error.why === "down");
            assert.equal(captured.calls.length, 1);
            assert.ok(captured.calls[0].init.signal instanceof AbortSignal);
        }
    }
});

test("Claude maps refusal and max token stop reasons", async () => {
    for (const [stop_reason, why] of [["refusal", "refused"], ["max_tokens", "cut"]]) {
        await assert.rejects(errorBody(claude, 200, { stop_reason, content: [{ type: "text", text: "answer" }] }), error => error instanceof ModelError && error.why === why);
    }
});

test("GPT maps incomplete, failed and refusal output", async () => {
    for (const [body, why] of [
        [{ status: "incomplete", output: null }, "cut"],
        [{ status: "failed", output: null }, "down"],
        [{ output: [{ type: "message", content: [{ type: "refusal", refusal: "blocked" }, { type: "output_text", text: "answer" }] }] }, "refused"]
    ]) {
        await assert.rejects(errorBody(gpt, 200, body), error => error instanceof ModelError && error.why === why);
    }
});
