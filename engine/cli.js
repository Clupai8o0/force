#!/usr/bin/env node
// The engine's commands (spec/ENGINE.md, Commands). The record comes in on standard input.

import { readFileSync, realpathSync } from "node:fs";
import { homedir } from "node:os";
import { join } from "node:path";
import { pathToFileURL } from "node:url";
import { line, review, sent, talk } from "./engine.js";
import { claude, gpt } from "./models.js";
import { readPicked, readRecord } from "./record.js";

const usage = `usage: node engine/cli.js line | review 7|28 | talk "…" | facts line|review 7|28|talk "…"
       [--json] [--models claude,gpt|none] [--said FILE]      (the record is read from standard input)`;

class Stop extends Error {}

// `line`, `review 7`, `talk "…"`, each with `facts` in front or not, and the options in any place.
export function readCommand(args)
{
    const command = { facts: false, ask: null, option: null, json: false, models: null, said: null };
    const words = [];
    for (let i = 0; i < args.length; i += 1) {
        if (args[i] === "--json") {
            command.json = true;
        } else if (args[i] === "--models" || args[i] === "--said") {
            if (i + 1 >= args.length || args[i + 1] === "") {
                throw new Stop(usage);
            }
            command[args[i].slice(2)] = args[i + 1];
            i += 1;
        } else {
            words.push(args[i]);
        }
    }
    if (words[0] === "facts") {
        command.facts = true;
        words.shift();
    }
    const [ask, option] = words;
    if (ask === "line" && words.length === 1) {
        command.ask = "line";
    } else if (ask === "review" && words.length === 2 && (option === "7" || option === "28")) {
        command.ask = "review";
        command.option = Number(option);
    } else if (ask === "talk" && words.length === 2) {
        command.ask = "talk";
        command.option = option;
    } else {
        throw new Stop(usage);
    }
    return command;
}

// `NAME=value` a line. Blank lines and lines that start with # are skipped.
export function readKeys(text)
{
    const keys = {};
    for (const row of text.split(/\r?\n/)) {
        const found = /^\s*(?:export\s+)?([A-Za-z_][A-Za-z0-9_]*)\s*=\s*(.*?)\s*$/.exec(row);
        if (found === null) {
            continue;
        }
        const quoted = /^(["'])(.*)\1$/.exec(found[2]);
        keys[found[1]] = quoted === null ? found[2] : quoted[2];
    }
    return keys;
}

// The models to ask, in order, each only when it has a key. The environment wins over the keys file.
// A model's name comes from the environment, then `picked` (the record's `models`: what the Mac's
// Settings holds, D42), then the keys file.
// `keys` is the text of the keys file, or what gives it. It is asked for only when a name is
// needed that the environment does not have, so a run that asks nobody never opens the file.
export function readModels(names, env, keys, fetcher, picked = {})
{
    let file = null;
    const get = (name) => {
        if (env[name]) {
            return env[name];
        }
        file ??= readKeys(typeof keys === "function" ? keys() : keys);
        return file[name] || "";
    };
    const makers = {
        claude: (shared) => get("ANTHROPIC_API_KEY") && claude({
            ...shared, key: get("ANTHROPIC_API_KEY"), model: env.FORCE_ENGINE_CLAUDE || picked.claude || get("FORCE_ENGINE_CLAUDE") || "claude-opus-5-6",
        }),
        gpt: (shared) => get("OPENAI_API_KEY") && gpt({
            ...shared, key: get("OPENAI_API_KEY"), model: env.FORCE_ENGINE_GPT || picked.gpt || get("FORCE_ENGINE_GPT") || "gpt-6.3-astra",
        }),
    };
    const order = (names || get("FORCE_ENGINE_MODELS") || "claude,gpt").split(",").map((name) => name.trim());
    const nobody = order.includes("none");
    // The name is not said back: a key pasted here by mistake must not be printed.
    if (nobody ? order.length > 1 : !order.every((name) => Object.hasOwn(makers, name))) {
        throw new Stop("engine: the models are claude and gpt, or none");
    }
    if (nobody) {
        return [];
    }
    const seconds = Number(get("FORCE_ENGINE_SECONDS"));
    const shared = {
        effort: get("FORCE_ENGINE_EFFORT") || "medium",
        seconds: seconds > 0 ? seconds : 60,
        fetch: fetcher,
    };
    const models = [];
    for (const name of order) {
        const ask = makers[name](shared);
        if (ask && !models.some((model) => model.name === name)) {
            models.push({ name, ask });
        }
    }
    return models;
}

function readSaid(path)
{
    let said;
    try {
        said = JSON.parse(readFileSync(path, "utf8"));
    } catch {
        throw new Stop("engine: can't read what was said so far");
    }
    const fine = Array.isArray(said) && said.every((turn) => turn !== null && typeof turn === "object"
        && (turn.who === "you" || turn.who === "force") && typeof turn.text === "string");
    if (!fine) {
        throw new Stop("engine: what was said so far is a list of { who: \"you\" or \"force\", text }");
    }
    return said.map((turn) => ({ who: turn.who, text: turn.text }));
}

// The text of the keys file. One that is not there is no keys. One that can't be read is said.
export function keysText(path, read = readFileSync)
{
    try {
        return read(path, "utf8");
    } catch (error) {
        if (error?.code === "ENOENT" || error?.code === "ENOTDIR") {
            return "";
        }
        throw new Stop("engine: can't read the keys file");
    }
}

// Everything the command does. The outside world is handed in, so that tests can stand in for it:
// `input` is the record as text, `keys` gives the text of the keys file and is only called when a
// model may be asked, `out` and `err` take a line each.
export async function run({ args, input, env, keys, fetch, out, err })
{
    try {
        const command = readCommand(args);
        let record;
        let picked;
        try {
            const value = JSON.parse(input);
            record = readRecord(value);
            picked = readPicked(value);
        } catch (error) {
            throw new Stop(`engine: ${error instanceof SyntaxError ? "bad record: not JSON" : error.message}`);
        }
        const said = command.said === null ? [] : readSaid(command.said);
        const message = sent(record, command.ask, command.option, said);
        if (command.facts) {
            if (message !== null) {
                out(message);
            }
            return 0;
        }
        // With nothing to send no model is asked, so the keys file is left alone.
        const models = readModels(command.models, env, message === null ? "" : keys, fetch, picked);
        const answer = command.ask === "line" ? await line(record, models)
            : command.ask === "review" ? await review(record, command.option, models)
                : await talk(record, command.option, said, models);
        if (command.json) {
            out(JSON.stringify(answer, null, 2));
            return 0;
        }
        if (answer.text !== null) {
            out(answer.text);
        }
        if (answer.why !== null) {
            err(`engine: ${answer.why}`);
        }
        return 0;
    } catch (error) {
        if (!(error instanceof Stop)) {
            throw error;
        }
        err(error.message);
        return 2;
    }
}

function isMain()
{
    try {
        return import.meta.url === pathToFileURL(realpathSync(process.argv[1])).href;
    } catch {
        return false;
    }
}

if (isMain()) {
    let input = "";
    process.stdin.setEncoding("utf8");
    for await (const piece of process.stdin) {
        input += piece;
    }
    process.exitCode = await run({
        args: process.argv.slice(2),
        input,
        env: process.env,
        keys: () => keysText(join(homedir(), ".config", "force", "engine.env")),
        fetch: globalThis.fetch,
        out: (text) => console.log(text),
        err: (text) => console.error(text),
    });
}
