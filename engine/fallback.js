// Builds the record-based words used when a model answer cannot be shown.

import { back, join, long, short, weekday } from "./days.js";
import { reviewFacts } from "./findings.js";

export function fallbackLine(record, finding)
{
    const dates = join(finding.days.map(long));
    if (finding.kind === "two") {
        return `${finding.name} was left open on its last 2 days: ${dates}.`;
    }
    if (finding.kind === "weekday") {
        const dayName = weekday(finding.days[0]);
        return `${finding.name} was left open on the last 3 ${dayName}s: ${join(finding.days.map(short))}.`;
    }
    const oldest = finding.days[0];
    const question = (new Date(`${record.today}T00:00:00Z`) - new Date(`${oldest}T00:00:00Z`)) / 86400000 > 7
        ? "Is the habit wrong, or is the day wrong?"
        : "Is the habit wrong, or is this week wrong?";
    return `${finding.name} was left open on its last 3 days: ${dates}. ${question}`;
}

export function fallbackReview(record, span)
{
    const facts = reviewFacts(record, span);
    return facts === null ? null : facts.split("\n").slice(1).join("\n");
}
