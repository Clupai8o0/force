package com.clupai.force.engine.core

import java.time.LocalDate
import java.time.format.DateTimeFormatter
import java.time.format.DateTimeParseException
import java.util.Locale

object Days {
    private val dayShape = Regex("[0-9]{4}-[0-9]{2}-[0-9]{2}")
    private val weekday = DateTimeFormatter.ofPattern("EEEE", Locale.ENGLISH)
    private val short = DateTimeFormatter.ofPattern("d MMMM", Locale.ENGLISH)

    fun isDay(text: Any?): Boolean {
        if (text !is String || !dayShape.matches(text)) {
            return false
        }
        return try {
            LocalDate.parse(text)
            true
        } catch (_: DateTimeParseException) {
            false
        }
    }

    // Date.UTC counts years 0 to 99 from 1900, even though the written date keeps its year.
    private fun utc(day: String): LocalDate {
        val date = LocalDate.parse(day)
        if (date.year in 0..99) {
            return LocalDate.of(1900 + date.year, date.month, 1).plusDays(date.dayOfMonth - 1L)
        }
        return date
    }

    fun back(day: String, n: Int): String = utc(day).minusDays(n.toLong()).toString()

    fun weekday(day: String): String = utc(day).format(weekday)

    fun short(day: String): String = LocalDate.parse(day).format(short)

    fun long(day: String): String = "${weekday(day)} ${short(day)}"

    fun full(day: String): String = "${long(day)} ${day.take(4)}"

    fun join(items: List<String>): String = when (items.size) {
        0 -> ""
        1 -> items.first()
        else -> items.dropLast(1).joinToString(", ") + " and " + items.last()
    }
}
