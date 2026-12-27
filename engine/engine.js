// The four steps of spec/ENGINE.md: is it earned, ask a model, check its words, or use the record's own.

import { check } from "./check.js";
import { fallbackLine, fallbackReview } from "./fallback.js";
import { lineFacts, pick, reviewFacts, reviewNames, talkFacts, talkNames } from "./findings.js";
import { again, lineAsk, recent, reviewAsk, rules, talkAsk } from "./prompt.js";

const wrongs = ["auth", "pay", "limit", "down", "bad", "timeout", "refused", "cut", "empty"];

// One word for what went wrong, and never the provider's own text.
function wrong(error)
{
    return wrongs.includes(error?.why) ? error.why : "bad";
}

// A model's checked words, or why there are none. `models` is a list of { name, ask }.
async function say(ask, user, facts, names, models)
{
    const notes = [];
    for (const model of models) {
        try {
            let reply = await model.ask({ system: rules, user });
            let result = check(ask, reply, facts, names);
            if (!result.ok) {
                reply = await model.ask({ system: rules, user: again(user, reply, result) });
                result = check(ask, reply, facts, names);
            }
            if (result.ok) {
                return { text: reply.trim(), by: model.name, why: null };
            }
            notes.push(`${model.name}: check ${result.why}`);
            break;
        } catch (error) {
            notes.push(`${model.name}: ${wrong(error)}`);
        }
    }
    return { text: null, by: null, why: notes.length > 0 ? notes.join(", ") : "no key" };
}

function answer(said, key, fallback)
{
    if (said.text !== null) {
        return { text: said.text, from: "model", by: said.by, key, why: null };
    }
    return { text: fallback, from: fallback === null ? null : "record", by: null, key, why: said.why };
}

const nothing = (key) => ({ text: null, from: null, by: null, key, why: "nothing" });

export async function line(record, models)
{
    const finding = pick(record);
    if (finding === null) {
        return nothing(null);
    }
    const facts = lineFacts(record, finding);
    const said = await say("line", lineAsk(finding, facts), facts, [finding.name], models);
    return answer(said, finding.key, fallbackLine(record, finding));
}

export async function review(record, span, models)
{
    const key = `review:${span}:${record.today}`;
    const facts = reviewFacts(record, span);
    if (facts === null) {
        return nothing(key);
    }
    const said = await say("review", reviewAsk(facts), facts, reviewNames(record, span), models);
    return answer(said, key, fallbackReview(record, span));
}

// `said` is what was said so far: [{ who: "you" | "force", text }]. There is no fallback for a talk.
export async function talk(record, message, said, models)
{
    const key = `talk:${record.today}`;
    if (message.trim() === "") {
        return nothing(key);
    }
    const facts = talkFacts(record);
    const kept = recent(facts, said, message);
    // The person's own numbers and days pass the check, so their words count as facts for it.
    const theirs = [...kept.filter((turn) => turn.who === "you").map((turn) => turn.text), message];
    const reply = await say("talk", talkAsk(facts, kept, message), [facts, ...theirs].join("\n"), talkNames(record), models);
    return answer(reply, key, null);
}

// What would be sent about the person for an ask, or null when nothing would be.
export function sent(record, ask, option, said = [])
{
    if (ask === "line") {
        const finding = pick(record);
        return finding === null ? null : lineAsk(finding, lineFacts(record, finding));
    }
    if (ask === "review") {
        const facts = reviewFacts(record, option);
        return facts === null ? null : reviewAsk(facts);
    }
    if (option.trim() === "") {
        return null;
    }
    const facts = talkFacts(record);
    return talkAsk(facts, recent(facts, said, option), option);
}
