// Finds earned lines and builds the facts shown to the model.

import { back, full, join, long, short, weekday } from "./days.js";

function habitDay(record, habit, index)
{
    return back(record.today, habit.marks.length - 1 - index);
}

function takenOffList(record, habit)
{
    const ended = habit.ended ?? null;
    return ended !== null && ended <= record.today;
}

export function findings(record)
{
    const groups = { three: [], two: [], weekday: [] };
    for (const habit of record.habits) {
        const marks = habit.marks;
        if (takenOffList(record, habit) || marks.at(-1) !== "o") {
            continue;
        }
        let index = marks.length - 2;
        const runIndexes = [];
        while (index >= 0 && marks[index] !== "x") {
            if (marks[index] === "o") {
                runIndexes.push(index);
            }
            index -= 1;
        }
        const run = runIndexes.length;
        if (run === 2 || run === 3) {
            const kind = run === 2 ? "two" : "three";
            const days = runIndexes.slice().reverse().map((i) => habitDay(record, habit, i));
            const before = index >= 0 && marks[index] === "x" ? habitDay(record, habit, index) : null;
            groups[kind].push({ kind, id: habit.id, name: habit.name, days, before, ticked: [], key: `${kind}:${habit.id}:${record.today}` });
            continue;
        }
        if (run >= 4) {
            continue;
        }
        const distances = [7, 14, 21, 28];
        const positions = distances.map((distance) => marks.length - 1 - distance);
        if (positions[3] < 0 || positions.some((i) => marks[i] === undefined)) {
            continue;
        }
        if (positions.slice(0, 3).some((i) => marks[i] !== "o") || marks[positions[3]] === "o") {
            continue;
        }
        const recentIndexes = [];
        for (let distance = 1; distance <= 7; distance += 1) {
            const i = marks.length - 1 - distance;
            if (i >= 0 && marks[i] === "x") {
                recentIndexes.push(i);
            }
        }
        if (recentIndexes.length === 0) {
            continue;
        }
        const days = positions.slice(0, 3).map((i) => habitDay(record, habit, i)).reverse();
        const ticked = recentIndexes.map((i) => habitDay(record, habit, i)).reverse();
        groups.weekday.push({ kind: "weekday", id: habit.id, name: habit.name, days, before: null, ticked, key: `weekday:${habit.id}:${record.today}` });
    }
    return [...groups.three, ...groups.two, ...groups.weekday];
}

export function pick(record)
{
    return findings(record)[0] ?? null;
}

function namedYesterday(day, today)
{
    return `${long(day)}${day === back(today, 1) ? " (yesterday)" : ""}`;
}

export function lineFacts(record, finding)
{
    const lines = [
        `Today is ${full(record.today)}.`,
        `Habit: ${finding.name}`,
        "It is on today's list and not ticked yet."
    ];
    if (finding.kind === "weekday") {
        const dayName = weekday(finding.days[0]);
        lines.push(`It was left open on the last 3 ${dayName}s: ${join(finding.days.map(short))}.`);
        lines.push(`In the 7 days before today it was ticked on: ${finding.ticked.length ? join(finding.ticked.map((day) => namedYesterday(day, record.today))) : ""}.`);
    } else {
        const count = finding.kind === "two" ? 2 : 3;
        lines.push(`It was left open on its last ${count} days on the list: ${join(finding.days.map((day) => namedYesterday(day, record.today)))}.`);
        if (finding.before !== null) {
            lines.push(`Before that it was ticked on ${long(finding.before)}.`);
        }
    }
    return lines.join("\n");
}

// The lines a review's facts open with, and a row for each habit with a day on the list in the span.
function reviewRows(record, span)
{
    const days = Math.min(span, Math.max(0, record.habits[0]?.marks.length - 1 || 0));
    const first = days > 0 ? back(record.today, days) : null;
    const last = days > 0 ? back(record.today, 1) : null;
    const lines = [`Today is ${full(record.today)}.`];
    const dayLabel = `${days} ${days === 1 ? "day" : "days"}`;
    if (days === 1) {
        lines.push(`The day before today: ${long(last)} (yesterday).`);
    } else if (days > 1) {
        lines.push(`The ${dayLabel} before today: ${long(first)} to ${namedYesterday(last, record.today)}.`);
    }
    const rows = [];
    for (const habit of record.habits) {
        const start = habit.marks.length - 1 - days;
        const range = habit.marks.slice(start, habit.marks.length - 1);
        // Before its days were changed, only its ticks are known: those days are not counted (D35).
        const since = habit.since ?? null;
        const ended = habit.ended ?? null;
        const listed = [];
        const ticked = [];
        const open = [];
        for (let offset = 0; offset < range.length; offset += 1) {
            const mark = range[offset];
            const day = back(record.today, range.length - offset);
            if (mark !== "-" && (since === null || day >= since) && (ended === null || day < ended)) {
                listed.push(offset);
                if (mark === "x") {
                    ticked.push(day);
                } else {
                    open.push(day);
                }
            }
        }
        if (listed.length === 0) {
            continue;
        }
        let name = habit.name;
        if (since !== null && since > first) {
            name += `, since its days were changed on ${namedYesterday(since, record.today)}`;
        }
        if (takenOffList(record, habit)) {
            name += ended === record.today
                ? ", taken off the list today"
                : `, taken off the list on ${namedYesterday(ended, record.today)}`;
        }
        let line = `${name}: on the list ${listed.length} ${listed.length === 1 ? "day" : "days"}, ticked ${ticked.length}`;
        if (open.length > 0) {
            line += `, left open ${open.length}: ${join(open.map((day) => namedYesterday(day, record.today)))}`;
        }
        rows.push({ name: habit.name, line: `${line}.` });
    }
    return { lines, rows };
}

export function reviewFacts(record, span)
{
    const { lines, rows } = reviewRows(record, span);
    return rows.length > 0 ? [...lines, ...rows.map((row) => row.line)].join("\n") : null;
}

// The habits a review's facts name. A reply may use these names and no others: a habit with no row
// lends its name to nothing.
export function reviewNames(record, span)
{
    return reviewRows(record, span).rows.map((row) => row.name);
}

function onToday(record)
{
    return record.habits.filter((habit) => !takenOffList(record, habit) && habit.marks.at(-1) !== "-");
}

export function talkFacts(record)
{
    const review = reviewFacts(record, 28) ?? `Today is ${full(record.today)}.`;
    const today = onToday(record).map((habit) => `${habit.name} ${habit.marks.at(-1) === "o" ? "open" : "ticked"}`);
    return today.length ? `${review}\nToday so far: ${today.join(", ")}.` : review;
}

export function talkNames(record)
{
    return [...reviewNames(record, 28), ...onToday(record).map((habit) => habit.name)];
}
