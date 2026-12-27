import test from "node:test";
import assert from "node:assert/strict";
import { line, review, sent, talk } from "../engine.js";
import { lineFacts, pick, reviewFacts, talkFacts } from "../findings.js";
import { fallbackLine, fallbackReview } from "../fallback.js";
import { lineAsk, reviewAsk, rules, talkAsk } from "../prompt.js";
import { ModelError } from "../models.js";

const today = "2026-12-25";
const record = { today, habits: [{ id: "a", name: "Floss", marks: "x".repeat(32) + "ooo" }] };
const quiet = { today, habits: [{ id: "a", name: "Floss", marks: "x".repeat(35) }] };

function fake(name, replies)
{
    const calls = [];
    let index = 0;
    return {
        calls,
        model: {
            name,
            async ask(message) {
                calls.push(message);
                const reply = replies[index++];
                if (reply instanceof Error) {
                    throw reply;
                }
                return reply;
            },
        },
    };
}

test("line stays silent when nothing is earned", async () => {
    const f = fake("claude", ["unused"]);
    assert.deepEqual(await line(quiet, [f.model]), { text: null, from: null, by: null, key: null, why: "nothing" });
    assert.equal(f.calls.length, 0);
});

test("line sends facts and returns checked words", async () => {
    const f = fake("claude", ["Floss was left open on Wednesday and Thursday."]);
    const answer = await line(record, [f.model]);
    assert.deepEqual(answer, { text: "Floss was left open on Wednesday and Thursday.", from: "model", by: "claude", key: "two:a:2026-12-25", why: null });
    assert.equal(f.calls.length, 1);
    assert.equal(f.calls[0].system, rules);
    assert.ok(f.calls[0].user.includes(lineFacts(record, pick(record))));
});

test("line trims the shown reply", async () => {
    const f = fake("claude", ["  Floss was left open on Wednesday and Thursday.  "]);
    assert.equal((await line(record, [f.model])).text, "Floss was left open on Wednesday and Thursday.");
});

test("line retries a failed check once with the first reply", async () => {
    const f = fake("claude", ["Floss was left open on Monday.", "Floss was left open on Wednesday and Thursday."]);
    const answer = await line(record, [f.model]);
    assert.equal(f.calls.length, 2);
    assert.ok(f.calls[1].user.startsWith(f.calls[0].user));
    assert.ok(f.calls[1].user.includes("Floss was left open on Monday."));
    assert.ok(f.calls[1].user.includes("Write it again"));
    assert.equal(answer.text, "Floss was left open on Wednesday and Thursday.");
    assert.equal(answer.from, "model");
});

test("line uses its record sentence after two failed checks and stops", async () => {
    const f = fake("claude", ["Floss was left open on Monday.", "Floss was left open on 99 December."]);
    const g = fake("gpt", ["unused"]);
    const answer = await line(record, [f.model, g.model]);
    assert.equal(answer.text, fallbackLine(record, pick(record)));
    assert.equal(answer.from, "record");
    assert.equal(answer.by, null);
    assert.equal(answer.why, "claude: check number");
    assert.equal(f.calls.length, 2);
    assert.equal(g.calls.length, 0);
});

test("line tries the next model after a provider failure", async () => {
    const f = fake("claude", [new ModelError("limit")]);
    const g = fake("gpt", ["Floss was left open on Wednesday and Thursday."]);
    const answer = await line(record, [f.model, g.model]);
    assert.equal(answer.from, "model");
    assert.equal(answer.by, "gpt");
    assert.equal(answer.why, null);
});

test("line reports provider failures without leaking error text", async () => {
    const f = fake("claude", [new ModelError("auth")]);
    const g = fake("gpt", [new ModelError("limit")]);
    assert.equal((await line(record, [f.model, g.model])).why, "claude: auth, gpt: limit");
    const secret = "made-up-secret";
    const bad = fake("claude", [new TypeError(secret)]);
    const answer = await line(record, [bad.model]);
    assert.equal(answer.why, "claude: bad");
    assert.ok(!JSON.stringify(answer).includes(secret));
});

test("line maps an unknown provider reason to bad", async () => {
    const f = fake("claude", [Object.assign(new Error("private"), { why: "mystery" })]);
    assert.equal((await line(record, [f.model])).why, "claude: bad");
});

test("line with no models reports no key", async () => {
    const answer = await line(record, []);
    assert.equal(answer.from, "record");
    assert.equal(answer.why, "no key");
});

test("review stays silent for a record with one mark", async () => {
    const one = { today, habits: [{ id: "a", name: "Floss", marks: "o" }] };
    const f = fake("claude", ["unused"]);
    assert.deepEqual(await review(one, 7, [f.model]), { text: null, from: null, by: null, key: "review:7:2026-12-25", why: "nothing" });
    assert.equal(f.calls.length, 0);
});

test("review sends its facts and returns checked words", async () => {
    const f = fake("claude", ["Floss was left open on Wednesday and Thursday."]);
    const answer = await review(record, 28, [f.model]);
    assert.equal(answer.from, "model");
    assert.equal(answer.key, "review:28:2026-12-25");
    assert.ok(f.calls[0].user.includes(reviewFacts(record, 28)));
});

test("review uses the record sentence after two failed checks", async () => {
    const f = fake("claude", ["Floss was open on Monday.", "Floss was open on Tuesday."]);
    const answer = await review(record, 7, [f.model]);
    assert.equal(answer.text, fallbackReview(record, 7));
    assert.equal(answer.from, "record");
});

test("review accepts a habit name containing a number", async () => {
    const named = { today, habits: [{ id: "b", name: "Read 20 pages", marks: "x".repeat(32) + "ooo" }] };
    const f = fake("claude", ["Read 20 pages was left open on Wednesday and Thursday."]);
    assert.equal((await review(named, 28, [f.model])).from, "model");
});

test("review does not take a number or a day from a habit's name", async () => {
    const named = { today, habits: [
        { id: "a", name: "Monday yoga", marks: "x".repeat(32) + "ooo" },
        { id: "b", name: "Read 20 pages", marks: "x".repeat(35) },
    ] };
    const invented = "Monday yoga was left open on Monday, 20 times.";
    const f = fake("claude", [invented, invented]);
    const answer = await review(named, 7, [f.model]);
    assert.equal(answer.from, "record");
    assert.equal(answer.why, "claude: check number");
    const whole = fake("claude", ["Monday yoga was left open on Wednesday and Thursday. Read 20 pages was ticked on all 7 days."]);
    assert.equal((await review(named, 7, [whole.model])).from, "model");
});

test("review counts a habit from the day its days were changed, and says so", async () => {
    const changed = { today, habits: [{ id: "a", name: "Gym", marks: "x".repeat(27) + "x--x-xoo", since: "2026-12-23" }] };
    const facts = reviewFacts(changed, 7);
    assert.ok(facts.includes("Gym, since its days were changed on Wednesday 23 December: on the list 2 days, ticked 1, left open 1: Thursday 24 December (yesterday)."));
    const before = fake("claude", ["Gym was ticked on Monday 21 December.", "Gym was ticked on Monday 21 December."]);
    assert.equal((await review(changed, 7, [before.model])).why, "claude: check number");
    const since = fake("claude", ["Since Wednesday 23 December Gym was ticked 1 day and left open on Thursday."]);
    const answer = await review(changed, 7, [since.model]);
    assert.equal(answer.from, "model");
    assert.ok(since.calls[0].user.includes(facts));
});

test("a habit taken off the list is in a review and a talk, and earns no line", async () => {
    const gone = { today, habits: [
        { id: "a", name: "Gym", marks: "x".repeat(34) + "o" },
        { id: "b", name: "Floss", marks: "x".repeat(27) + "xxoxo---", ended: "2026-12-23" },
        { id: "c", name: "Read", marks: "x".repeat(32) + "ooo", ended: today },
    ] };
    const facts = reviewFacts(gone, 7);
    assert.ok(facts.includes("Floss, taken off the list on Wednesday 23 December: on the list 5 days, ticked 3, left open 2: Sunday 20 December and Tuesday 22 December."));
    assert.ok(facts.includes("Read, taken off the list today: on the list 7 days, ticked 5, left open 2: "));
    const said = fake("claude", ["Floss was ticked on 3 of its 5 days before it came off the list on Wednesday 23 December."]);
    const answer = await review(gone, 7, [said.model]);
    assert.equal(answer.from, "model");
    assert.ok(said.calls[0].user.includes(facts));
    // Read is open on its last 2 days and today, but it was taken off: nothing is asked about it.
    const unused = fake("claude", ["unused"]);
    assert.equal((await line(gone, [unused.model])).why, "nothing");
    assert.equal(unused.calls.length, 0);
    assert.ok(talkFacts(gone).endsWith("\nToday so far: Gym open."));
    assert.ok(rules.includes("taken off the list"));
});

test("a habit the facts don't name lends its name to nothing", async () => {
    const old = { today, habits: [
        { id: "a", name: "Gym", marks: "x".repeat(32) + "oxo" },
        { id: "b", name: "Monday", marks: "x".repeat(10) + "-".repeat(25), ended: "2026-12-01" },
    ] };
    const reply = "Gym was left open on Monday.";
    const week = fake("claude", [reply, reply]);
    assert.equal((await review(old, 7, [week.model])).why, "claude: check day");
    // In the 28 days the old habit has a line, so its name can be written.
    const month = fake("claude", ["Monday was ticked on all 4 of its days."]);
    assert.equal((await review(old, 28, [month.model])).from, "model");
    const today7 = { today, habits: [{ id: "a", name: "Gym", marks: "x".repeat(34) + "o" }, { id: "b", name: "Monday", marks: "-".repeat(34) + "o" }] };
    const asked = fake("claude", ["Monday is open today."]);
    assert.equal((await talk(today7, "what is left?", [], [asked.model])).from, "model");
});

test("talk does not take a time of day from a habit's name, only from the person's own words", async () => {
    const named = { today, habits: [{ id: "a", name: "Morning run", marks: "x".repeat(32) + "ooo" }] };
    const words = "Morning run was left open on Wednesday and Thursday, both in the morning.";
    const fromName = fake("claude", [words, words]);
    const refused = await talk(named, "why is Morning run open", [], [fromName.model]);
    assert.equal(refused.text, null);
    assert.equal(refused.why, "claude: check day");
    const fromThem = fake("claude", [words]);
    assert.equal((await talk(named, "I run in the morning, why is Morning run open", [], [fromThem.model])).from, "model");
});

test("talk stays silent for an empty message", async () => {
    const f = fake("claude", ["unused"]);
    assert.deepEqual(await talk(record, "   ", [], [f.model]), { text: null, from: null, by: null, key: "talk:2026-12-25", why: "nothing" });
    assert.equal(f.calls.length, 0);
});

test("talk with no models reports no key", async () => {
    assert.deepEqual(await talk(record, "why", [], []), { text: null, from: null, by: null, key: "talk:2026-12-25", why: "no key" });
});

test("talk accepts the person's own numbers and days", async () => {
    const f = fake("claude", ["You wrote 40 minutes on Monday. Floss was open on Wednesday and Thursday."]);
    const answer = await talk(record, "I did 40 minutes on Monday, why is Floss open", [], [f.model]);
    assert.equal(answer.text, "You wrote 40 minutes on Monday. Floss was open on Wednesday and Thursday.");
    assert.equal(answer.from, "model");
});

test("talk accepts numbers from earlier messages by the person only", async () => {
    const you = fake("claude", ["You wrote 40 minutes. Floss was open on Wednesday and Thursday."]);
    assert.equal((await talk(record, "why is Floss open", [{ who: "you", text: "I did 40 minutes." }], [you.model])).from, "model");
    const force = fake("claude", ["You did 40 minutes. Floss was open on Wednesday and Thursday.", "Floss was open on Wednesday and Thursday."]);
    const answer = await talk(record, "why is Floss open", [{ who: "force", text: "You did 40 minutes." }], [force.model]);
    assert.equal(answer.from, "model");
    assert.equal(force.calls.length, 2);
});

test("talk leaves out the oldest words of a long talk, for the model and for the check", async () => {
    const words = "You wrote 40 minutes. Floss was open on Wednesday and Thursday.";
    const said = [{ who: "you", text: "I did 40 minutes." }, { who: "force", text: "Noted." }, { who: "you", text: "x".repeat(15000) }];
    const kept = fake("claude", [words]);
    assert.equal((await talk(record, "why", said, [kept.model])).from, "model");
    said[2] = { who: "you", text: "x".repeat(16000) };
    const left = fake("claude", [words, words]);
    assert.equal((await talk(record, "why", said, [left.model])).why, "claude: check number");
    assert.equal(left.calls[0].user, talkAsk(talkFacts(record), [], "why"));
    assert.equal(sent(record, "talk", "why", said), left.calls[0].user);
});

test("talk rejects a number invented by the model twice", async () => {
    const f = fake("claude", ["You did 40 minutes. Floss was open on Wednesday and Thursday.", "You did 40 minutes. Floss was open on Wednesday and Thursday."]);
    const answer = await talk(record, "why is Floss open", [], [f.model]);
    assert.equal(answer.text, null);
    assert.equal(answer.from, null);
    assert.equal(answer.why, "claude: check number");
});

test("talk sends prior turns and the new message in one user string", async () => {
    const f = fake("claude", ["Floss was open on Wednesday and Thursday."]);
    await talk(record, "why is Floss open", [{ who: "you", text: "I did 40 minutes." }, { who: "force", text: "Noted." }], [f.model]);
    assert.equal(typeof f.calls[0].user, "string");
    assert.ok(f.calls[0].user.includes("I did 40 minutes."));
    assert.ok(f.calls[0].user.includes("Noted."));
    assert.ok(f.calls[0].user.includes("why is Floss open"));
});

test("talk permits advice while line rejects it", async () => {
    const advice = "Floss was open on Wednesday and Thursday. You should tie it to brushing.";
    assert.equal((await talk(record, "what can I try", [], [fake("claude", [advice]).model])).from, "model");
    const lineModel = fake("claude", [advice, advice]);
    assert.equal((await line(record, [lineModel.model])).from, "record");
});

test("sent returns each ask message or null when it is not earned", () => {
    const finding = pick(record);
    assert.equal(sent(record, "line"), lineAsk(finding, lineFacts(record, finding)));
    assert.equal(sent(quiet, "line"), null);
    assert.equal(sent(record, "review", 7), reviewAsk(reviewFacts(record, 7)));
    assert.equal(sent(record, "talk", "why"), talkAsk(talkFacts(record), [], "why"));
    assert.equal(sent(record, "talk", " "), null);
});
