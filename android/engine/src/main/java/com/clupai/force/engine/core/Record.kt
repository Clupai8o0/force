package com.clupai.force.engine.core

import org.json.JSONObject

data class EngineHabit(
    val id: String,
    val name: String,
    val marks: String,
    val since: String? = null,
    val ended: String? = null,
)

class RecordException(message: String) : Exception(message)

data class Record(val today: String, val habits: List<EngineHabit>) {
    companion object {
        private fun bad(field: String): Nothing = throw RecordException("bad record: $field")

        private fun habit(value: Any?, number: Int): EngineHabit {
            val field = "habit $number"
            if (value !is JSONObject) {
                bad("$field id")
            }
            fun text(key: String): String {
                val part = value.opt(key)
                if (part !is String || part.isEmpty()) {
                    bad("$field $key")
                }
                return part
            }
            fun day(key: String): String? {
                val part = value.opt(key)
                if (part == null || part === JSONObject.NULL) {
                    return null
                }
                if (part !is String || !Days.isDay(part)) {
                    bad("$field $key")
                }
                return part
            }

            val id = text("id")
            val name = text("name")
            val marks = text("marks")
            if (marks.length > 366 || marks.any { it != 'x' && it != 'o' && it != '-' }) {
                bad("$field marks")
            }
            return EngineHabit(id, name, marks, day("since"), day("ended"))
        }

        fun read(value: Any?): Record {
            if (value !is JSONObject) {
                bad("today")
            }
            val today = value.opt("today")
            if (today !is String || !Days.isDay(today)) {
                bad("today")
            }
            val rows = value.optJSONArray("habits") ?: bad("habits")
            val habits = List(rows.length()) { index -> habit(rows.opt(index), index + 1) }
            // A bad field takes precedence over unequal lengths, even in the last habit.
            if (habits.any { it.marks.length != habits.first().marks.length }) {
                bad("length")
            }
            return Record(today, habits)
        }
    }
}
