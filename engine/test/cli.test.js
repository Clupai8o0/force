import test from "node:test";
import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { mkdtempSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { fileURLToPath } from "node:url";
import { keysText, run, readCommand, readKeys, readModels } from "../cli.js";
import { sent } from "../engine.js";

const record = { today: "2026-12-25", habits: [{ id: "a", name: "Floss", marks: "x".repeat(32) + "ooo" }] };
const quiet = { today: "2026-12-25", habits: [{ id: "a", name: "Floss", marks: "x".repeat(35) }] };
const key = "sk-made-up";
const keyText = `ANTHROPIC_API_KEY=${key}\nOPENAI_API_KEY=sk-gpt-made-up`;

function providerFetch({ claude = "Floss was left open on Wednesday and Thursday.", gpt = "Floss was left open on Wednesday and Thursday.", statuses = {} } = {})
{
    const calls = [];
    const fetch = async (url, init) => {
        calls.push({ url, init, body: JSON.parse(init.body) });
        const status = statuses[url] ?? 200;
        const body = url.includes("anthropic")
            ? { content: [{ type: "text", text: claude }] }
            : { output: [{ type: "message", content: [{ type: "output_text", text: gpt }] }] };
        return new Response(JSON.stringify(body), { status });
    };
    return { calls, fetch };
}

async function invoke(args, options = {})
{
    const captured = providerFetch(options.responses);
    const out = [];
    const err = [];
    const status = await run({
        args,
        input: options.input ?? JSON.stringify(record),
        env: options.env ?? {},
        keys: options.keys ?? "",
        fetch: options.fetch ?? captured.fetch,
        out: (value) => out.push(value),
        err: (value) => err.push(value),
    });
    return { status, out, err, calls: captured.calls };
}

test("bad commands print usage without output or a request", async () => {
    for (const args of [[], ["what"], ["review", "9"], ["review"], ["talk"], ["line", "extra"], ["line", "--models"]]) {
        const result = await invoke(args, { keys: keyText });
        assert.equal(result.status, 2);
        assert.equal(result.out.length, 0);
        assert.match(result.err[0], /^usage:/);
        assert.equal(result.calls.length, 0);
    }
});

test("invalid JSON and refused records return status two", async () => {
    const invalid = await invoke(["line"], { input: "not JSON" });
    assert.equal(invalid.status, 2);
    assert.deepEqual(invalid.err, ["engine: bad record: not JSON"]);
    const refused = await invoke(["line"], { input: "{}" });
    assert.equal(refused.status, 2);
    assert.deepEqual(refused.err, ["engine: bad record: today"]);
});

test("line without keys shows the record sentence and reports no key", async () => {
    const result = await invoke(["line"]);
    assert.equal(result.status, 0);
    assert.equal(result.out.length, 1);
    assert.match(result.out[0], /^Floss was left open on its last 2 days/);
    assert.deepEqual(result.err, ["engine: no key"]);
    assert.equal(result.calls.length, 0);
});

test("line with models none ignores available keys", async () => {
    const result = await invoke(["line", "--models", "none"], { keys: keyText });
    assert.equal(result.status, 0);
    assert.equal(result.out.length, 1);
    assert.deepEqual(result.err, ["engine: no key"]);
    assert.equal(result.calls.length, 0);
});

test("Claude uses a key file key and prints its checked words", async () => {
    const result = await invoke(["line"], { keys: `ANTHROPIC_API_KEY=${key}` });
    assert.deepEqual(result.out, ["Floss was left open on Wednesday and Thursday."]);
    assert.deepEqual(result.err, []);
    assert.equal(result.calls.length, 1);
    assert.equal(result.calls[0].init.headers["x-api-key"], key);
});

test("environment keys override file keys but empty values fall back to the file", async () => {
    const envWins = await invoke(["line", "--models", "claude"], { keys: `ANTHROPIC_API_KEY=${key}`, env: { ANTHROPIC_API_KEY: "sk-environment" } });
    assert.equal(envWins.calls[0].init.headers["x-api-key"], "sk-environment");
    const fallback = await invoke(["line", "--models", "claude"], { keys: `ANTHROPIC_API_KEY=${key}`, env: { ANTHROPIC_API_KEY: "" } });
    assert.equal(fallback.calls[0].init.headers["x-api-key"], key);
});

test("model order follows defaults and environment or file overrides", async () => {
    const defaultOrder = await invoke(["line"], { keys: keyText });
    assert.ok(defaultOrder.calls[0].url.includes("anthropic"));
    const envOrder = await invoke(["line"], { keys: keyText, env: { FORCE_ENGINE_MODELS: "gpt,claude" } });
    assert.ok(envOrder.calls[0].url.includes("openai"));
    const fileOrder = await invoke(["line"], { keys: `${keyText}\nFORCE_ENGINE_MODELS=gpt,claude` });
    assert.ok(fileOrder.calls[0].url.includes("openai"));
    const explicit = await invoke(["line", "--models", "gpt"], { keys: `${keyText}\nFORCE_ENGINE_MODELS=claude` });
    assert.equal(explicit.calls.length, 1);
    assert.ok(explicit.calls[0].url.includes("openai"));
});

test("an unknown model is refused before any request, and its name is not said back", async () => {
    for (const options of [
        { args: ["line", "--models", "sk-pasted-by-mistake"], env: {} },
        { args: ["line"], env: { FORCE_ENGINE_MODELS: "sk-pasted-by-mistake" } },
        { args: ["line", "--models", "claude,,gpt"], env: {} },
        // `none` stands alone: beside a model it would be easy to read as that model.
        { args: ["line", "--models", "none,claude"], env: {} },
        { args: ["line", "--models", "claude, none"], env: {} },
        { args: ["line"], env: { FORCE_ENGINE_MODELS: "none,claude" } },
    ]) {
        const result = await invoke(options.args, { keys: keyText, env: options.env });
        assert.equal(result.status, 2);
        assert.deepEqual(result.out, []);
        assert.deepEqual(result.err, ["engine: the models are claude and gpt, or none"]);
        assert.equal(result.calls.length, 0);
    }
});

test("models with nothing after it is a bad command, not the usual models", async () => {
    const result = await invoke(["line", "--models", ""], { keys: keyText });
    assert.equal(result.status, 2);
    assert.match(result.err[0], /^usage:/);
    assert.equal(result.calls.length, 0);
});

test("a keys file that is not there is no keys, and one that can't be read is said", async () => {
    const dir = mkdtempSync(join(tmpdir(), "force-engine-test-"));
    try {
        assert.equal(keysText(join(dir, "engine.env")), "");
        assert.equal(keysText(join(dir, "engine.env", "under-nothing")), "");
        writeFileSync(join(dir, "engine.env"), keyText);
        assert.equal(keysText(join(dir, "engine.env")), keyText);
        assert.equal(keysText(join(dir, "engine.env", "under-a-file")), "");
        // A folder where the file should be can't be read as one.
        const unreadable = () => keysText(dir);
        assert.throws(unreadable, (error) => error.message === "engine: can't read the keys file");
        const result = await invoke(["line"], { keys: unreadable });
        assert.equal(result.status, 2);
        assert.deepEqual(result.out, []);
        assert.deepEqual(result.err, ["engine: can't read the keys file"]);
        assert.equal(result.calls.length, 0);
    } finally {
        rmSync(dir, { recursive: true, force: true });
    }
});

test("the keys are only read when a model may be asked", async () => {
    let reads = 0;
    const keys = () => {
        reads += 1;
        return keyText;
    };
    await invoke(["facts", "line"], { keys });
    await invoke(["line"], { keys, input: "{}" });
    await invoke(["what"], { keys });
    assert.equal(reads, 0);
    const asked = await invoke(["line"], { keys });
    assert.equal(reads, 1);
    assert.equal(asked.calls.length, 1);
});

test("a keys file that can't be read stops nothing when nobody is asked", async () => {
    const unreadable = () => keysText("engine.env", () => {
        throw Object.assign(new Error("not allowed"), { code: "EACCES" });
    });
    for (const options of [
        { args: ["line", "--models", "none"], env: {} },
        { args: ["line"], env: { FORCE_ENGINE_MODELS: "none" } },
        { args: ["review", "7", "--models", "none"], env: {} },
    ]) {
        const result = await invoke(options.args, { keys: unreadable, env: options.env });
        assert.equal(result.status, 0);
        assert.equal(result.out.length, 1);
        assert.deepEqual(result.err, ["engine: no key"]);
        assert.equal(result.calls.length, 0);
    }
    // Nothing earned: no model would be asked, whatever the keys say.
    const nothing = await invoke(["line"], { keys: unreadable, input: JSON.stringify(quiet) });
    assert.equal(nothing.status, 0);
    assert.deepEqual(nothing.out, []);
    assert.equal(nothing.calls.length, 0);
    // A key in the environment: the file may still name the model, so it is opened, and says so.
    const needed = await invoke(["line"], { keys: unreadable, env: { ANTHROPIC_API_KEY: key, FORCE_ENGINE_MODELS: "claude" } });
    assert.equal(needed.status, 2);
    assert.deepEqual(needed.err, ["engine: can't read the keys file"]);
    assert.equal(needed.calls.length, 0);
});

test("the command itself runs: a record in, the record's own sentence out", () => {
    const home = mkdtempSync(join(tmpdir(), "force-engine-home-"));
    try {
        // A home with no keys file, and no keys in the environment: nothing can be asked of a model.
        const env = { PATH: process.env.PATH, HOME: home, USERPROFILE: home };
        const cli = fileURLToPath(new URL("../cli.js", import.meta.url));
        const line = spawnSync(process.execPath, [cli, "line"], { input: JSON.stringify(record), env, encoding: "utf8" });
        assert.equal(line.status, 0);
        assert.match(line.stdout, /^Floss was left open on its last 2 days: Wednesday 23 December and Thursday 24 December\.\n$/);
        assert.equal(line.stderr, "engine: no key\n");
        const refused = spawnSync(process.execPath, [cli, "line"], { input: "{}", env, encoding: "utf8" });
        assert.equal(refused.status, 2);
        assert.equal(refused.stdout, "");
        assert.equal(refused.stderr, "engine: bad record: today\n");
        const facts = spawnSync(process.execPath, [cli, "facts", "review", "7"], { input: JSON.stringify(record), env, encoding: "utf8" });
        assert.equal(facts.status, 0);
        assert.equal(facts.stdout, `${sent(record, "review", 7)}\n`);
    } finally {
        rmSync(home, { recursive: true, force: true });
    }
});

test("model and effort options reach both request bodies", async () => {
    const claude = await invoke(["line", "--models", "claude"], { keys: keyText, env: { FORCE_ENGINE_CLAUDE: "claude-test", FORCE_ENGINE_EFFORT: "high" } });
    assert.equal(claude.calls[0].body.model, "claude-test");
    assert.equal(claude.calls[0].body.output_config.effort, "high");
    const gpt = await invoke(["line", "--models", "gpt"], { keys: keyText, env: { FORCE_ENGINE_GPT: "gpt-test", FORCE_ENGINE_EFFORT: "low" } });
    assert.equal(gpt.calls[0].body.model, "gpt-test");
    assert.equal(gpt.calls[0].body.reasoning.effort, "low");
});

test("a model named in the settings file is the one asked, and the environment wins", async () => {
    const keys = `${keyText}\nFORCE_ENGINE_CLAUDE=claude-from-file\nFORCE_ENGINE_GPT=gpt-from-file`;
    const claude = await invoke(["line", "--models", "claude"], { keys });
    assert.equal(claude.calls[0].body.model, "claude-from-file");
    const gpt = await invoke(["line", "--models", "gpt"], { keys });
    assert.equal(gpt.calls[0].body.model, "gpt-from-file");
    const both = await invoke(["line", "--models", "claude"], { keys, env: { FORCE_ENGINE_CLAUDE: "claude-from-env" } });
    assert.equal(both.calls[0].body.model, "claude-from-env");
    const neither = await invoke(["line", "--models", "claude"], { keys: keyText });
    assert.equal(neither.calls[0].body.model, "claude-opus-5-6");
});

test("the record's model is asked before the file's, and the environment wins", async () => {
    const models = { claude: "claude-from-record", gpt: "gpt-from-record" };
    const input = JSON.stringify({ ...record, models });
    const keys = `${keyText}\nFORCE_ENGINE_CLAUDE=claude-from-file\nFORCE_ENGINE_GPT=gpt-from-file`;
    for (const name of ["claude", "gpt"]) {
        const picked = await invoke(["line", "--models", name], { input, keys: keyText });
        assert.equal(picked.status, 0);
        assert.equal(picked.calls[0].body.model, models[name]);
        const beforeFile = await invoke(["line", "--models", name], { input, keys });
        assert.equal(beforeFile.calls[0].body.model, models[name]);
        const env = { [`FORCE_ENGINE_${name.toUpperCase()}`]: `${name}-from-env` };
        const beforeRecord = await invoke(["line", "--models", name], { input, keys, env });
        assert.equal(beforeRecord.calls[0].body.model, `${name}-from-env`);
    }
});

test("empty or null record models use the defaults", async () => {
    for (const models of [{}, null, { claude: null, gpt: null }]) {
        const input = JSON.stringify({ ...record, models });
        for (const [name, model] of [["claude", "claude-opus-5-6"], ["gpt", "gpt-6.3-astra"]]) {
            const result = await invoke(["line", "--models", name], { input, keys: keyText });
            assert.equal(result.status, 0);
            assert.equal(result.calls[0].body.model, model);
        }
    }
});

test("bad record models stop before reading keys or making a call", async () => {
    for (const models of ["x", [], 5, true, { claude: 5 }, { claude: "" }, { gpt: "a b" }, { gpt: "é" }, { gpt: "a".repeat(65) }]) {
        const result = await invoke(["line"], {
            input: JSON.stringify({ ...record, models }),
            keys: () => assert.fail("keys were read"),
        });
        assert.equal(result.status, 2);
        assert.deepEqual(result.out, []);
        assert.deepEqual(result.err, ["engine: bad record: models"]);
        assert.equal(result.calls.length, 0);
    }
});

test("record errors are reported before bad models", async () => {
    for (const [value, why] of [
        [{ models: "x" }, "today"],
        [{ ...record, habits: null, models: "x" }, "habits"],
        [{ ...record, habits: [{}], models: "x" }, "habit 1 id"],
        [{ ...record, habits: [...record.habits, { id: "b", name: "Gym", marks: "x" }], models: "x" }, "length"],
    ]) {
        const result = await invoke(["line"], { input: JSON.stringify(value), keys: keyText });
        assert.equal(result.status, 2);
        assert.deepEqual(result.err, [`engine: bad record: ${why}`]);
        assert.equal(result.calls.length, 0);
    }
});

test("valid record models leave none, facts and quiet days unchanged", async () => {
    const models = { claude: "AZaz09._:/-", gpt: "a".repeat(64), other: 5 };
    const input = JSON.stringify({ ...record, models });
    const keys = () => assert.fail("keys were read");
    const none = await invoke(["line", "--models", "none"], { input, keys });
    assert.equal(none.status, 0);
    assert.match(none.out[0], /^Floss was left open on its last 2 days/);
    assert.deepEqual(none.err, ["engine: no key"]);
    assert.equal(none.calls.length, 0);
    const facts = await invoke(["facts", "line"], { input, keys });
    assert.equal(facts.status, 0);
    assert.deepEqual(facts.out, [sent(record, "line")]);
    assert.deepEqual(facts.err, []);
    assert.equal(facts.calls.length, 0);
    const nothing = await invoke(["line"], { input: JSON.stringify({ ...quiet, models }), keys });
    assert.equal(nothing.status, 0);
    assert.deepEqual(nothing.out, []);
    assert.deepEqual(nothing.err, ["engine: nothing"]);
    assert.equal(nothing.calls.length, 0);
});

test("a model name the account can't use says so and the next model is asked", async () => {
    const keys = `${keyText}\nFORCE_ENGINE_CLAUDE=claude-not-a-model`;
    const result = await invoke(["line", "--json"], { keys, responses: { statuses: { "https://api.anthropic.com/v1/messages": 404 } } });
    const answer = JSON.parse(result.out.join("\n"));
    assert.equal(result.calls[0].body.model, "claude-not-a-model");
    assert.equal(answer.by, "gpt");
    const alone = await invoke(["line", "--json", "--models", "claude"], { keys, responses: { statuses: { "https://api.anthropic.com/v1/messages": 400 } } });
    const own = JSON.parse(alone.out.join("\n"));
    assert.equal(own.from, "record");
    assert.equal(own.why, "claude: bad");
});

test("Claude limit falls through to GPT", async () => {
    const result = await invoke(["line"], { keys: keyText, responses: { statuses: { "https://api.anthropic.com/v1/messages": 429 } } });
    assert.deepEqual(result.out, ["Floss was left open on Wednesday and Thursday."]);
    assert.deepEqual(result.err, []);
    assert.equal(result.calls.length, 2);
});

test("two provider failures show the record sentence and safe reasons", async () => {
    const result = await invoke(["line"], { keys: keyText, responses: { statuses: { "https://api.anthropic.com/v1/messages": 401, "https://api.openai.com/v1/responses": 500 } } });
    assert.match(result.out[0], /^Floss was left open on its last 2 days/);
    assert.deepEqual(result.err, ["engine: claude: auth, gpt: down"]);
});

test("json prints the whole answer and suppresses reason stderr", async () => {
    const result = await invoke(["line", "--json"], { keys: keyText });
    assert.deepEqual(JSON.parse(result.out[0]), { text: "Floss was left open on Wednesday and Thursday.", from: "model", by: "claude", key: "two:a:2026-12-25", why: null });
    assert.deepEqual(result.err, []);
    const noKey = await invoke(["line", "--json"]);
    assert.equal(JSON.parse(noKey.out[0]).why, "no key");
    assert.deepEqual(noKey.err, []);
});

test("nothing earned reports nothing with no output", async () => {
    const result = await invoke(["line"], { input: JSON.stringify(quiet), keys: keyText });
    assert.equal(result.status, 0);
    assert.deepEqual(result.out, []);
    assert.deepEqual(result.err, ["engine: nothing"]);
    assert.equal(result.calls.length, 0);
});

test("facts print the exact sent message without calling a model", async () => {
    const lineFacts = await invoke(["facts", "line"], { keys: keyText });
    assert.deepEqual(lineFacts.out, [sent(record, "line")]);
    assert.equal(lineFacts.calls.length, 0);
    const none = await invoke(["facts", "line"], { input: JSON.stringify(quiet), keys: keyText });
    assert.deepEqual(none.out, []);
    assert.equal(none.status, 0);
    const reviewFacts = await invoke(["facts", "review", "7"]);
    assert.deepEqual(reviewFacts.out, [sent(record, "review", 7)]);
    const talkFacts = await invoke(["facts", "talk", "why"]);
    assert.deepEqual(talkFacts.out, [sent(record, "talk", "why")]);
});

test("review and talk commands reach the model", async () => {
    const review = await invoke(["review", "7"], { keys: keyText });
    assert.equal(review.out[0], "Floss was left open on Wednesday and Thursday.");
    const talk = await invoke(["talk", "why is Floss open"], { keys: keyText });
    assert.equal(talk.out[0], "Floss was left open on Wednesday and Thursday.");
});

test("talk said file contributes earlier turns", async () => {
    const dir = mkdtempSync(join(tmpdir(), "force-engine-test-"));
    const path = join(dir, "said.json");
    try {
        writeFileSync(path, JSON.stringify([{ who: "you", text: "I did 40 minutes." }]));
        const result = await invoke(["talk", "why is Floss open", "--said", path], { keys: keyText });
        assert.equal(result.status, 0);
        assert.ok(result.calls[0].body.messages[0].content.includes("I did 40 minutes."));
    } finally {
        rmSync(dir, { recursive: true, force: true });
    }
});

test("invalid said files return an engine error", async () => {
    const dir = mkdtempSync(join(tmpdir(), "force-engine-test-"));
    const path = join(dir, "said.json");
    try {
        for (const content of [null, "not json", JSON.stringify({ who: "you", text: "hi" })]) {
            if (content === null) {
                const missing = await invoke(["talk", "why", "--said", join(dir, "missing.json")]);
                assert.equal(missing.status, 2);
                assert.match(missing.err[0], /^engine:/);
            } else {
                writeFileSync(path, content);
                const result = await invoke(["talk", "why", "--said", path]);
                assert.equal(result.status, 2);
                assert.match(result.err[0], /^engine:/);
            }
        }
    } finally {
        rmSync(dir, { recursive: true, force: true });
    }
});

test("options work before between and after command words", async () => {
    assert.equal(readCommand(["--json", "line"]).json, true);
    assert.equal(readCommand(["review", "--json", "7"]).option, 7);
    assert.equal((await invoke(["--json", "line"], { keys: keyText })).status, 0);
    assert.equal((await invoke(["review", "--json", "7"], { keys: keyText })).status, 0);
});

test("provider error bodies never leak keys to output", async () => {
    const calls = [];
    const fetch = async (url, init) => {
        calls.push({ url, init });
        return new Response(JSON.stringify({ error: key }), { status: 401 });
    };
    const result = await invoke(["line"], { keys: `ANTHROPIC_API_KEY=${key}`, fetch });
    assert.ok(![...result.out, ...result.err].join(" ").includes(key));
});

test("readKeys handles assignments comments and Windows lines", () => {
    assert.deepEqual(readKeys("\r\n# comment\r\nA=one\r\nexport B = 'two words'\r\nC=\"three\"\r\nnot an assignment\r\n"), { A: "one", B: "two words", C: "three" });
});

test("readModels deduplicates names and leaves unkeyed models out", () => {
    const calls = [];
    const models = readModels("claude,claude,gpt", { ANTHROPIC_API_KEY: "a" }, "", async (...args) => calls.push(args));
    assert.deepEqual(models.map((model) => model.name), ["claude"]);
    const fromFile = readModels("gpt,claude,gpt", {}, () => "OPENAI_API_KEY=b", async (...args) => calls.push(args));
    assert.deepEqual(fromFile.map((model) => model.name), ["gpt"]);
});
