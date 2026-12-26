// Validates and narrows an engine record.

import { isDay } from "./days.js";

export function readRecord(value)
{
    if (value === null || typeof value !== "object" || Array.isArray(value) || !isDay(value.today)) {
        throw new Error("bad record: today");
    }
    if (!Array.isArray(value.habits)) {
        throw new Error("bad record: habits");
    }
    const habits = value.habits.map((habit, index) => {
        const number = index + 1;
        if (habit === null || typeof habit !== "object" || Array.isArray(habit) || typeof habit.id !== "string" || habit.id.length === 0) {
            throw new Error(`bad record: habit ${number} id`);
        }
        if (typeof habit.name !== "string" || habit.name.length === 0) {
            throw new Error(`bad record: habit ${number} name`);
        }
        if (typeof habit.marks !== "string" || habit.marks.length < 1 || habit.marks.length > 366 || !/^[xo-]+$/.test(habit.marks)) {
            throw new Error(`bad record: habit ${number} marks`);
        }
        const since = habit.since ?? null;
        if (since !== null && !isDay(since)) {
            throw new Error(`bad record: habit ${number} since`);
        }
        const ended = habit.ended ?? null;
        if (ended !== null && !isDay(ended)) {
            throw new Error(`bad record: habit ${number} ended`);
        }
        return { id: habit.id, name: habit.name, marks: habit.marks, since, ended };
    });
    if (habits.some((habit) => habit.marks.length !== habits[0]?.marks.length)) {
        throw new Error("bad record: length");
    }
    return { today: value.today, habits };
}

export function readPicked(value)
{
    const models = value.models ?? {};
    if (typeof models !== "object" || Array.isArray(models)
        || (Object.getPrototypeOf(models) !== Object.prototype && Object.getPrototypeOf(models) !== null)) {
        throw new Error("bad record: models");
    }
    const picked = { claude: null, gpt: null };
    for (const key of ["claude", "gpt"]) {
        const name = models[key] ?? null;
        if (name !== null && (typeof name !== "string" || !/^[A-Za-z0-9._:\/-]{1,64}$/.test(name))) {
            throw new Error("bad record: models");
        }
        picked[key] = name;
    }
    return picked;
}
