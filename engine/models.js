// Provider failures stay small so no response content or credentials escape.
const CLAUDE_URL = "https://api.anthropic.com/v1/messages";
const GPT_URL = "https://api.openai.com/v1/responses";

export class ModelError extends Error {
    constructor(why)
    {
        super(why);
        this.name = "ModelError";
        this.why = why;
    }
}

function statusWhy(status)
{
    if (status === 401 || status === 403) {
        return "auth";
    }
    if (status === 402) {
        return "pay";
    }
    if (status === 429) {
        return "limit";
    }
    if (status >= 500) {
        return "down";
    }
    return "bad";
}

function ranOut(error)
{
    return error?.name === "TimeoutError" || error?.name === "AbortError";
}

// How long to wait, in whole milliseconds: one at least, ten minutes at most, and a minute when it
// is not a number above zero. A timer refuses anything else, which would look like a model that is
// down.
export function waitFor(seconds)
{
    const asked = Number(seconds);
    return asked > 0 ? Math.min(Math.max(Math.round(asked * 1000), 1), 600000) : 60000;
}

// A redirect is never followed: the key would go with it. The 3xx answer is the answer.
function makeRequest(fetcher, url, headers, body, seconds)
{
    return fetcher(url, {
        method: "POST",
        headers,
        body: JSON.stringify(body),
        redirect: "manual",
        signal: AbortSignal.timeout(waitFor(seconds))
    });
}

async function send(fetcher, url, headers, body, seconds)
{
    let response;
    try {
        response = await makeRequest(fetcher, url, headers, body, seconds);
    } catch (error) {
        throw new ModelError(ranOut(error) ? "timeout" : "down");
    }

    if (response.status !== 200) {
        throw new ModelError(statusWhy(response.status));
    }

    // The time can run out while the answer is still arriving.
    try {
        return await response.json();
    } catch (error) {
        throw new ModelError(ranOut(error) ? "timeout" : "bad");
    }
}

export function claude(options)
{
    const { key, fetch: fetcher = globalThis.fetch, model = "claude-opus-5-6", effort = "medium", seconds = 60 } = options;
    const headers = {
        "x-api-key": key,
        "anthropic-version": "2026-10-21",
        "anthropic-beta": "server-side-fallback-2026-07-01",
        "content-type": "application/json"
    };

    return async ({ system, user }) => {
        const body = {
            model,
            max_tokens: 16000,
            system: [{ type: "text", text: system, cache_control: { type: "ephemeral" } }],
            messages: [{ role: "user", content: user }],
            output_config: { effort },
            fallbacks: "default"
        };
        const answer = await send(fetcher, CLAUDE_URL, headers, body, seconds);
        if (!answer || !Array.isArray(answer.content)) {
            throw new ModelError("bad");
        }
        if (answer.stop_reason === "refusal") {
            throw new ModelError("refused");
        }
        if (answer.stop_reason === "max_tokens") {
            throw new ModelError("cut");
        }

        const words = answer.content
            .filter(block => block?.type === "text" && typeof block.text === "string")
            .map(block => block.text)
            .join("")
            .trim();
        if (!words) {
            throw new ModelError("empty");
        }
        return words;
    };
}

export function gpt(options)
{
    const { key, fetch: fetcher = globalThis.fetch, model = "gpt-6.3-astra", effort = "medium", seconds = 60 } = options;
    const headers = {
        authorization: `Bearer ${key}`,
        "content-type": "application/json"
    };

    return async ({ system, user }) => {
        const body = {
            model,
            instructions: system,
            input: user,
            reasoning: { effort },
            max_output_tokens: 25000,
            store: false
        };
        const answer = await send(fetcher, GPT_URL, headers, body, seconds);
        if (answer?.status === "incomplete") {
            throw new ModelError("cut");
        }
        if (answer?.status === "failed") {
            throw new ModelError("down");
        }
        if (!answer || !Array.isArray(answer.output)) {
            throw new ModelError("bad");
        }

        let refused = false;
        const words = [];
        for (const item of answer.output) {
            if (item?.type !== "message" || !Array.isArray(item.content)) {
                continue;
            }
            for (const part of item.content) {
                if (part?.type === "refusal") {
                    refused = true;
                } else if (part?.type === "output_text" && typeof part.text === "string") {
                    words.push(part.text);
                }
            }
        }
        if (refused) {
            throw new ModelError("refused");
        }
        const result = words.join("").trim();
        if (!result) {
            throw new ModelError("empty");
        }
        return result;
    };
}
