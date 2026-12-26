package com.clupai.force.engine.core

object Fallback {
    fun line(record: Record, finding: Finding): String {
        val start = "${finding.name} was left open on"
        if (finding.kind == "weekday") {
            val weekday = Days.weekday(finding.days.first())
            return "$start the last 3 ${weekday}s: ${Days.join(finding.days.map(Days::short))}."
        }
        val dates = Days.join(finding.days.map(Days::long))
        if (finding.kind == "two") {
            return "$start its last 2 days: $dates."
        }
        val question = if (finding.days.first() < Days.back(record.today, 7)) {
            "Is the habit wrong, or is the day wrong?"
        } else {
            "Is the habit wrong, or is this week wrong?"
        }
        return "$start its last 3 days: $dates. $question"
    }

    fun review(record: Record, span: Int): String? = Findings.reviewFacts(record, span)?.substringAfter('\n')
}
