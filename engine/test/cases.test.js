// Runs the reference engine cases and a few direct edge checks.

import test from "node:test";
import assert from "node:assert/strict";
import cases from "../cases.json" with { type: "json" };
import { back, full, isDay, join, long, short, weekday } from "../days.js";
import { readRecord } from "../record.js";
import { findings, lineFacts, pick, reviewFacts, talkFacts } from "../findings.js";
import { fallbackLine, fallbackReview } from "../fallback.js";
import { check } from "../check.js";
import { recent, talkAsk } from "../prompt.js";

for (const item of cases.days) {
    test(`days: ${item.day} back ${item.back}`, () => {
        assert.equal(weekday(item.day), item.weekday);
        assert.equal(short(item.day), item.short);
        assert.equal(long(item.day), item.long);
        assert.equal(full(item.day), item.full);
        assert.equal(back(item.day, item.back), item.is);
        assert.equal(isDay(item.day), true);
    });
}

for (const item of cases.records) {
    test(`records: ${item.name}`, () => {
        if (item.error) {
            assert.throws(() => readRecord(item.value), (error) => error instanceof Error && error.message === item.error);
        } else {
            assert.deepEqual(readRecord(item.value), item.record);
        }
    });
}

for (const item of cases.findings) {
    test(`findings: ${item.name}`, () => {
        assert.deepEqual(findings({ today: item.today, habits: item.habits }), item.findings);
    });
}

for (const item of cases.lines) {
    test(`lines: ${item.name}`, () => {
        const record = { today: item.today, habits: item.habits };
        const finding = pick(record);
        assert.equal(finding.key, item.key);
        assert.equal(lineFacts(record, finding), item.facts);
        assert.equal(fallbackLine(record, finding), item.fallback);
    });
}

for (const item of cases.reviews) {
    test(`reviews: ${item.name}`, () => {
        const record = { today: item.today, habits: item.habits };
        assert.equal(reviewFacts(record, item.span), item.facts);
        assert.equal(fallbackReview(record, item.span), item.fallback);
    });
}

for (const item of cases.talks) {
    test(`talks: ${item.name}`, () => {
        assert.equal(talkFacts({ today: item.today, habits: item.habits }), item.facts);
    });
}

for (const item of cases.long) {
    test(`long: ${item.name}`, () => {
        const said = item.said.map(({ who, times }) => ({ who, text: item.of.repeat(times) }));
        const message = item.of.repeat(item.message);
        const kept = recent(item.facts, said, message);
        assert.deepEqual(kept, said.slice(said.length - item.kept));
        assert.equal(talkAsk(item.facts, kept, message).length, item.length);
    });
}

for (const item of cases.checks) {
    test(`checks: ${item.name}`, () => {
        const actual = check(item.ask, item.text, item.facts, item.names);
        const expected = { ok: item.ok };
        if (item.why !== undefined) {
            expected.why = item.why;
        }
        if (item.what !== undefined) {
            expected.what = item.what;
        }
        assert.deepEqual(actual, expected);
    });
}

test("days: rejects invalid shapes and impossible dates", () => {
    for (const value of [null, 20260228, "2026-2-03", "2026/02/03", "2026-02-30", "2026-13-01", "2026-01-00"]) {
        assert.equal(isDay(value), false);
    }
    assert.equal(isDay("2028-02-29"), true);
});

test("days: joins lists in plain English", () => {
    assert.equal(join([]), "");
    assert.equal(join(["A"]), "A");
    assert.equal(join(["A", "B"]), "A and B");
    assert.equal(join(["A", "B", "C"]), "A, B and C");
});
