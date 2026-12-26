package com.clupai.force.engine.core

data class Finding(
    val kind: String,
    val id: String,
    val name: String,
    val days: List<String>,
    val before: String?,
    val ticked: List<String>,
    val key: String,
)

object Findings {
    private fun EngineHabit.takenOff(today: String): Boolean = ended != null && ended <= today

    private fun finding(today: String, habit: EngineHabit): Finding? {
        val marks = habit.marks
        if (habit.takenOff(today) || marks.lastOrNull() != 'o') {
            return null
        }

        val open = mutableListOf<String>()
        var index = marks.lastIndex - 1
        while (index >= 0 && marks[index] != 'x') {
            if (marks[index] == 'o') {
                open.add(Days.back(today, marks.lastIndex - index))
                // After the third open day, drop it, even if it's the same weekday (D3).
                if (open.size == 4) {
                    return null
                }
            }
            index--
        }
        if (open.size >= 2) {
            val kind = if (open.size == 2) "two" else "three"
            val before = if (index >= 0) Days.back(today, marks.lastIndex - index) else null
            return Finding(
                kind, habit.id, habit.name, open.reversed(), before, emptyList(), "$kind:${habit.id}:$today",
            )
        }

        fun mark(distance: Int): Char = marks[marks.lastIndex - distance]
        val weeks = listOf(21, 14, 7)
        if (marks.lastIndex < 28 || mark(28) == 'o' || weeks.any { mark(it) != 'o' }) {
            return null
        }
        val ticked = (7 downTo 1).filter { mark(it) == 'x' }.map { Days.back(today, it) }
        if (ticked.isEmpty()) {
            return null
        }
        return Finding(
            "weekday", habit.id, habit.name, weeks.map { Days.back(today, it) },
            null, ticked, "weekday:${habit.id}:$today",
        )
    }

    fun all(record: Record): List<Finding> {
        val groups = record.habits.mapNotNull { finding(record.today, it) }.groupBy { it.kind }
        return groups["three"].orEmpty() + groups["two"].orEmpty() + groups["weekday"].orEmpty()
    }

    fun pick(record: Record): Finding? = all(record).firstOrNull()

    private fun named(day: String, yesterday: String): String =
        Days.long(day) + if (day == yesterday) " (yesterday)" else ""

    fun lineFacts(record: Record, finding: Finding): String {
        val yesterday = Days.back(record.today, 1)
        val lines = mutableListOf(
            "Today is ${Days.full(record.today)}.",
            "Habit: ${finding.name}",
            "It is on today's list and not ticked yet.",
        )
        if (finding.kind == "weekday") {
            val weekday = Days.weekday(finding.days.first())
            val days = Days.join(finding.days.map(Days::short))
            val ticked = Days.join(finding.ticked.map { named(it, yesterday) })
            lines.add("It was left open on the last 3 ${weekday}s: $days.")
            lines.add("In the 7 days before today it was ticked on: $ticked.")
        } else {
            val count = if (finding.kind == "two") 2 else 3
            val days = Days.join(finding.days.map { named(it, yesterday) })
            lines.add("It was left open on its last $count days on the list: $days.")
            if (finding.before != null) {
                lines.add("Before that it was ticked on ${Days.long(finding.before)}.")
            }
        }
        return lines.joinToString("\n")
    }

    // The span comes from the first habit. For a shorter one, JS slice counts a negative start from the end.
    private fun String.beforeToday(days: Int): String {
        val end = lastIndex.coerceAtLeast(0)
        val start = lastIndex - days
        val from = if (start < 0) length + start else start
        return substring(from.coerceIn(0, end), end)
    }

    private fun reviewLine(habit: EngineHabit, today: String, days: Int, first: String, yesterday: String): String? {
        val range = habit.marks.beforeToday(days)
        val open = mutableListOf<String>()
        var ticked = 0
        for ((offset, mark) in range.withIndex()) {
            val day = Days.back(today, range.length - offset)
            // Before its days were changed, only its ticks are known (D35).
            if (mark == '-' || (habit.since != null && day < habit.since) ||
                (habit.ended != null && day >= habit.ended)
            ) {
                continue
            }
            if (mark == 'x') {
                ticked++
            } else {
                open.add(named(day, yesterday))
            }
        }
        val listed = ticked + open.size
        if (listed == 0) {
            return null
        }
        return buildString {
            append(habit.name)
            if (habit.since != null && habit.since > first) {
                append(", since its days were changed on ${named(habit.since, yesterday)}")
            }
            if (habit.ended == today) {
                append(", taken off the list today")
            } else if (habit.ended != null && habit.ended < today) {
                append(", taken off the list on ${named(habit.ended, yesterday)}")
            }
            val unit = if (listed == 1) "day" else "days"
            append(": on the list $listed $unit, ticked $ticked")
            if (open.isNotEmpty()) {
                append(", left open ${open.size}: ${Days.join(open)}")
            }
            append('.')
        }
    }

    // Only the habits with a row in the facts can lend their names to a reply.
    internal data class Facts(val text: String, val names: List<String>)

    internal fun reviewRows(record: Record, span: Int): Facts? {
        val days = minOf(span, record.habits.firstOrNull()?.marks?.lastIndex ?: 0)
        if (days <= 0) {
            return null
        }
        val first = Days.back(record.today, days)
        val yesterday = Days.back(record.today, 1)
        val spanText = if (days == 1) {
            "The day before today: ${Days.long(yesterday)} (yesterday)."
        } else {
            "The $days days before today: ${Days.long(first)} to ${Days.long(yesterday)} (yesterday)."
        }
        val lines = mutableListOf("Today is ${Days.full(record.today)}.", spanText)
        val names = mutableListOf<String>()
        for (habit in record.habits) {
            val line = reviewLine(habit, record.today, days, first, yesterday) ?: continue
            lines.add(line)
            names.add(habit.name)
        }
        return if (names.isEmpty()) null else Facts(lines.joinToString("\n"), names)
    }

    fun reviewFacts(record: Record, span: Int): String? = reviewRows(record, span)?.text

    fun reviewNames(record: Record, span: Int): List<String> = reviewRows(record, span)?.names.orEmpty()

    internal fun talkRows(record: Record): Facts {
        val review = reviewRows(record, 28) ?: Facts("Today is ${Days.full(record.today)}.", emptyList())
        val today = record.habits.filter { !it.takenOff(record.today) && it.marks.lastOrNull() != '-' }
        if (today.isEmpty()) {
            return review
        }
        val soFar = today.joinToString(", ") {
            val state = if (it.marks.lastOrNull() == 'o') "open" else "ticked"
            "${it.name} $state"
        }
        return Facts("${review.text}\nToday so far: $soFar.", review.names + today.map { it.name })
    }

    fun talkFacts(record: Record): String = talkRows(record).text

    fun talkNames(record: Record): List<String> = talkRows(record).names
}
