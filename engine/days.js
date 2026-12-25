// Calendar day parsing and English day names.

const weekdays = ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"];
const months = ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"];

export function isDay(text)
{
    if (typeof text !== "string" || !/^\d{4}-\d{2}-\d{2}$/.test(text)) {
        return false;
    }
    const [year, month, date] = text.split("-").map(Number);
    const value = new Date(0);
    value.setUTCHours(0, 0, 0, 0);
    value.setUTCFullYear(year, month - 1, date);
    return value.getUTCFullYear() === year && value.getUTCMonth() === month - 1 && value.getUTCDate() === date;
}

export function back(day, n)
{
    const [year, month, date] = day.split("-").map(Number);
    return new Date(Date.UTC(year, month - 1, date - n)).toISOString().slice(0, 10);
}

export function weekday(day)
{
    const [year, month, date] = day.split("-").map(Number);
    return weekdays[new Date(Date.UTC(year, month - 1, date)).getUTCDay()];
}

export function short(day)
{
    const [, month, date] = day.split("-").map(Number);
    return `${date} ${months[month - 1]}`;
}

export function long(day)
{
    return `${weekday(day)} ${short(day)}`;
}

export function full(day)
{
    return `${long(day)} ${day.slice(0, 4)}`;
}

export function join(items)
{
    if (items.length === 0) {
        return "";
    }
    if (items.length === 1) {
        return items[0];
    }
    if (items.length === 2) {
        return `${items[0]} and ${items[1]}`;
    }
    return `${items.slice(0, -1).join(", ")} and ${items.at(-1)}`;
}
