#!/usr/bin/env node
import { createServer } from "node:http";
import { PassThrough, Readable } from "node:stream";
import { homedir } from "node:os";
import { join } from "node:path";
import { pathToFileURL } from "node:url";
import { generateKeyPairSync } from "node:crypto";
import { keysText, readKeys } from "../engine/cli.js";
import { database } from "./d1.js";
import worker from "./worker.js";
import { buyer } from "./paid.js";

export async function madeUp(url, options)
{
    const claude = url === "https://api.anthropic.com/v1/messages";
    if (!claude && url !== "https://api.openai.com/v1/responses") {
        throw new Error("model: bad");
    }
    const body = JSON.parse(options.body);
    const message = claude ? body.messages[0].content : body.input;
    const facts = message.startsWith("Facts:\n") ? message.slice(7).split("\n\n")[0].split("\n") : [];
    const habit = facts.find(row => row.startsWith("Habit: "));
    const text = habit ? `"${habit.slice(7)}" is on today's list and not ticked yet.`
        : facts.find(row => row.endsWith(".")) ?? "The facts can't answer that.";
    return Response.json(claude ? { content: [{ type: "text", text }], stop_reason: "end_turn" }
        : { status: "completed", output: [{ type: "message", content: [{ type: "output_text", text }] }] });
}

export function serve(args)
{
    const settings = { ASKS_EACH: "15", ASKS_ALL: "50", MONTH_ASKS: "100", PACK_ASKS: "50", FREE: "*" };
    let real = false;
    for (let i = 0; i < args.length; i += 1) {
        if (args[i] === "--real") {
            real = true;
        } else if (args[i] === "--pay") {
            settings.FREE = "";
        } else if ((args[i] === "--day" || args[i] === "--each") && /^[0-9]+$/.test(args[i + 1] ?? "") && Number.isSafeInteger(Number(args[i + 1]))) {
            settings[args[i] === "--day" ? "ASKS_ALL" : "ASKS_EACH"] = args[++i];
        } else {
            throw new Error("usage: ./force server [--real] [--pay] [--day N] [--each N]");
        }
    }
    const keys = real ? readKeys(keysText(join(homedir(), ".config", "force", "engine.env"))) : {};
    const { privateKey } = generateKeyPairSync("ec", { namedCurve: "prime256v1" });
    const until = Date.now() + 30 * 86400000;
    const env = {
        ...settings,
        SECRET: Array.from(crypto.getRandomValues(new Uint8Array(32)), byte => byte.toString(16).padStart(2, "0")).join(""),
        DB: database(),
        // Only the local runner prints codes; no address or other part of the mail is printed.
        EMAIL: { async send(mail) { console.log(mail.text.slice(0, 6)); } },
        DOOR: { async limit() { return { success: true }; } },
        FROM: "codes@example.com",
        GUESTS: "*",
        APPLE_KEY: privateKey.export({ type: "pkcs8", format: "pem" }),
        APPLE_KEY_ID: "local",
        APPLE_ISSUER: "local",
        ANTHROPIC_API_KEY: real ? process.env.ANTHROPIC_API_KEY || keys.ANTHROPIC_API_KEY : "local",
        OPENAI_API_KEY: real ? process.env.OPENAI_API_KEY || keys.OPENAI_API_KEY : "local",
        async fetch(url, options) {
            const apple = /^https:\/\/api\.storekit(?:-sandbox)?\.apple\.com\/inApps\/v1\/(subscriptions|transactions)\/(\d+)(\/appAccountToken)?$/.exec(url);
            if (apple) {
                if (options.method === "PUT") {
                    return new Response(null, { status: 200 });
                }
                const session = await env.DB.prepare("SELECT mail FROM sessions ORDER BY rowid DESC LIMIT 1").first();
                if (!session) {
                    return Response.json({ errorCode: 4040010 }, { status: 404 });
                }
                const month = apple[1] === "subscriptions";
                const value = {
                    transactionId: apple[2], originalTransactionId: apple[2], bundleId: "com.clupai.force.engine",
                    productId: `com.clupai.force.engine.${month ? "month" : "pack"}`,
                    type: month ? "Auto-Renewable Subscription" : "Consumable", environment: "Production",
                    appAccountToken: await buyer(env.SECRET, session.mail), quantity: 1,
                    ...(month ? { expiresDate: until } : {})
                };
                const signed = `e30.${Buffer.from(JSON.stringify(value)).toString("base64url")}.c2ln`;
                return Response.json(month ? { environment: "Production", bundleId: value.bundleId, data: [{
                    subscriptionGroupIdentifier: "local", lastTransactions: [{
                        originalTransactionId: apple[2], status: 1, signedTransactionInfo: signed, signedRenewalInfo: signed
                    }]
                }] } : { signedTransactionInfo: signed });
            }
            return real ? globalThis.fetch(url, options) : madeUp(url, options);
        }
    };
    const server = createServer(async (incoming, outgoing) => {
        const waiting = [];
        try {
            const method = incoming.method;
            let body;
            if (method !== "GET" && method !== "HEAD") {
                // Refusing a large body must leave its socket open for the answer.
                body = new PassThrough();
                incoming.on("error", () => { body.destroy(new Error("request: bad")); });
                body.on("close", () => { incoming.resume(); });
                incoming.pipe(body);
            }
            const request = new Request(new URL(incoming.url, "http://127.0.0.1:8787"), {
                method,
                headers: incoming.headers,
                ...(body ? { body: Readable.toWeb(body), duplex: "half" } : {})
            });
            const response = await worker.fetch(request, env, { waitUntil(work) { waiting.push(work); } });
            outgoing.writeHead(response.status, Object.fromEntries(response.headers));
            outgoing.end(new Uint8Array(await response.arrayBuffer()));
            // What nobody read is let go, so the connection is free for the next request.
            body?.destroy();
            await Promise.all(waiting);
        } catch {
            console.error("server: down");
            if (!outgoing.headersSent) {
                outgoing.writeHead(500, { "content-type": "application/json", "cache-control": "no-store" });
            }
            outgoing.end('{"why":"down"}');
        }
    });
    server.on("error", () => { console.error("server: down"); process.exitCode = 1; });
    server.on("close", () => { env.DB.close(); });
    server.listen(8787, "127.0.0.1", () => { console.log("http://127.0.0.1:8787"); });
    return server;
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
    try {
        serve(process.argv.slice(2));
    } catch {
        console.error("server: down");
        process.exitCode = 1;
    }
}
