package com.clupai.force.core

import java.io.File
import java.nio.charset.StandardCharsets
import java.nio.file.Files
import java.time.Instant
import java.time.ZoneId
import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Test

class VectorTest {
    private val vectors = loadVectors()

    @Test
    fun everyVectorGroupHasCoverage() {
        val expected = setOf(
            "moments", "weekdays", "lines", "edits", "applies", "order", "ticks",
            "takeover", "next", "settings", "reminders", "leftOpen", "habitLines", "counts", "marks",
            "listed", "records", "wordFiles", "wordEdits",
        )
        assertEquals(expected, vectors.keys().asSequence().toSet())
    }

    @Test
    fun moments() {
        val cases = group("moments")
        assertTrue("moments has no cases", cases.length() > 0)
        for (case in cases.objects()) {
            val actual = Moment.at(
                Instant.ofEpochSecond(case.getLong("epoch")),
                ZoneId.of(case.getString("zone")),
                case.getInt("dayStart"),
            )
            assertEquals(case.getString("name"), case.getString("day"), actual.day)
            assertEquals(case.getString("name"), case.getInt("dayMinute"), actual.dayMinute)
            assertEquals(case.getString("name"), case.getLong("epoch"), actual.epoch)
        }
    }

    @Test
    fun weekdays() {
        val cases = group("weekdays")
        assertTrue("weekdays has no cases", cases.length() > 0)
        for (case in cases.objects()) {
            assertEquals(case.getString("day"), case.getInt("monday0"), Day.weekday(case.getString("day")))
        }
        assertEquals(null, Day.weekday("not-a-day"))
    }

    @Test
    fun lines() {
        val cases = group("lines")
        assertTrue("lines has no cases", cases.length() > 0)
        for (case in cases.objects()) {
            val actual = ListText.read(case.getString("text"))
            if (case.isNull("name")) {
                assertEquals(case.getString("text"), null, actual)
                continue
            }
            assertNotNull(case.getString("text"), actual)
            assertEquals(case.getString("text"), case.getString("name"), actual?.name)
            assertEquals(case.getString("text"), case.getString("days"), actual?.days)
            assertEquals(case.getString("text"), nullableInt(case, "minute"), actual?.minute)
            if (case.has("written")) {
                assertEquals(case.getString("text"), case.getString("written"), ListText.write(actual!!))
            }
            assertEquals(case.getString("text") + " survives a second reading", actual, ListText.read(ListText.write(actual!!)))
        }
    }

    @Test
    fun edits() {
        val cases = group("edits")
        assertTrue("edits has no cases", cases.length() > 0)
        for (case in cases.objects()) {
            val before = case.getJSONArray("before").objects().map(::habit)
            val actual = ListText.apply(case.getString("text"), before, case.getString("today"))
            val expected = case.getJSONArray("after").objects()
            assertEquals(case.getString("name"), expected.size, actual.size)
            val ids = actual.map { it.id }
            assertEquals(case.getString("name"), ids.size, ids.toSet().size)
            for (index in expected.indices) {
                val wanted = expected[index]
                val got = actual[index]
                if (wanted.isNull("id")) {
                    assertTrue(case.getString("name"), got.id.matches(Regex("[0-9a-f]{8}")))
                } else {
                    assertEquals(case.getString("name"), wanted.getString("id"), got.id)
                }
                assertEquals(case.getString("name"), wanted.getString("name"), got.name)
                assertEquals(case.getString("name"), wanted.getString("days"), got.days)
                assertEquals(case.getString("name"), nullableInt(wanted, "minute"), got.minute)
                assertEquals(case.getString("name"), wanted.getString("created"), got.created)
                assertEquals(case.getString("name"), nullableString(wanted, "ended"), got.ended)
                assertEquals(case.getString("name"), nullableString(wanted, "since"), got.since)
                assertEquals(case.getString("name"), nullableString(wanted, "why"), got.why)
            }
        }
    }

    @Test
    fun wordFiles() {
        val cases = group("wordFiles")
        assertTrue("wordFiles has no cases", cases.length() > 0)
        for (case in cases.objects()) {
            val folder = Files.createTempDirectory("force-vector-words").toFile()
            try {
                File(folder, "habits.tsv").writeText(case.getString("file"), StandardCharsets.UTF_8)
                val store = Store(folder)
                val name = case.getString("name")
                assertEquals(name, nullableString(case, "goal"), store.goal)
                assertEquals(name, case.getJSONArray("habits").objects().map(::habit), store.habits)
                assertEquals(name, case.getString("written"), HabitFile(store.habits, store.goal).text)
                assertEquals(name, case.getString("text"), store.text)
            } finally {
                folder.deleteRecursively()
            }
        }
    }

    @Test
    fun wordEdits() {
        val cases = group("wordEdits")
        assertTrue("wordEdits has no cases", cases.length() > 0)
        for (case in cases.objects()) {
            val list = ListText.readList(case.getString("text"))
            val actual = ListText.apply(list, case.getJSONArray("before").objects().map(::habit), case.getString("today"))
            assertEquals(case.getString("name"), nullableString(case, "goal"), list.goal)
            assertEquals(case.getString("name"), case.getJSONArray("after").objects().map(::habit), actual)
        }
    }

    @Test
    fun applies() {
        val cases = group("applies")
        assertTrue("applies has no cases", cases.length() > 0)
        for (case in cases.objects()) {
            assertEquals(
                case.getJSONObject("habit").getString("id"), case.getBoolean("applies"),
                habit(case.getJSONObject("habit")).applies(case.getString("day")),
            )
        }
    }

    @Test
    fun order() {
        val cases = group("order")
        assertTrue("order has no cases", cases.length() > 0)
        for (case in cases.objects()) {
            val actual = Habit.ordered(
                case.getJSONArray("habits").objects().map(::habit), case.getInt("dayStart"),
            ).map { it.id }
            assertEquals(case.getJSONArray("ids").strings().toList(), actual)
        }
    }

    @Test
    fun ticks() {
        val cases = group("ticks")
        assertTrue("ticks has no cases", cases.length() > 0)
        for (case in cases.objects()) {
            val folder = Files.createTempDirectory("force-vector-ticks").toFile()
            try {
                val day = case.getString("day")
                File(folder, "ticks-${day.substring(0, 7)}.tsv")
                    .writeText(case.getString("text"), StandardCharsets.UTF_8)
                val store = Store(folder)
                val actual = ('a'..'z').map(Char::toString).filter { store.isDone(it, day) }.toSet()
                assertEquals(case.getString("name"), case.getJSONArray("done").strings().toSet(), actual)
            } finally {
                folder.deleteRecursively()
            }
        }
    }

    @Test
    fun takeover() {
        val cases = group("takeover")
        assertTrue("takeover has no cases", cases.length() > 0)
        for (case in cases.objects()) {
            val now = moment(case.getJSONObject("now"))
            val closed = if (case.isNull("closed")) null else moment(case.getJSONObject("closed"))
            val woke = if (case.isNull("woke")) null else case.getLong("woke")
            assertEquals(
                case.getString("name"), case.getBoolean("due"),
                Takeover.isDue(settings(case.getJSONObject("settings")), now, closed, woke, case.getInt("open")),
            )
        }
    }

    @Test
    fun next() {
        val cases = group("next")
        assertTrue("next has no cases", cases.length() > 0)
        for (case in cases.objects()) {
            assertEquals(
                case.getInt("minutes"), Takeover.minutesToNext(
                    settings(case.getJSONObject("settings")), case.getInt("now"),
                ),
            )
        }
    }

    @Test
    fun settings() {
        val cases = group("settings")
        assertTrue("settings has no cases", cases.length() > 0)
        for (case in cases.objects()) {
            val folder = Files.createTempDirectory("force-vector-settings").toFile()
            try {
                File(folder, "settings.tsv").writeText(case.getString("text"), StandardCharsets.UTF_8)
                assertEquals(case.getString("name"), settings(case.getJSONObject("settings")), Store(folder).settings)
            } finally {
                folder.deleteRecursively()
            }
        }
    }

    @Test
    fun reminders() {
        val cases = group("reminders")
        assertTrue("reminders has no cases", cases.length() > 0)
        for (case in cases.objects()) {
            val done = case.getJSONArray("done").objects().map { it.getString("id") to it.getString("day") }.toSet()
            val actual = Reminder.next(
                case.getJSONArray("habits").objects().map(::habit), settings(case.getJSONObject("settings")),
                moment(case.getJSONObject("now")), case.getInt("limit"),
            ) { id, day -> (id to day) in done }
            assertEquals(
                case.getString("name"),
                case.getJSONArray("reminders").objects().map {
                    listOf(it.getString("day"), it.getString("date"), it.getInt("minute"), it.getString("id"))
                },
                actual.map { listOf(it.day, it.date, it.minute, it.habit.id) },
            )
        }
    }

    @Test
    fun leftOpen() {
        val cases = group("leftOpen")
        assertTrue("leftOpen has no cases", cases.length() > 0)
        for (case in cases.objects()) {
            val done = case.getJSONArray("done").objects()
                .map { it.getString("id") to it.getString("day") }.toSet()
            val actual = Habit.leftOpen(
                case.getJSONArray("habits").objects().map(::habit), case.getString("today"),
                case.getInt("dayStart"), case.optBoolean("nudge", true),
            ) { id, day -> (id to day) in done }.map { it.id }
            assertEquals(case.getString("name"), case.getJSONArray("left").strings().toList(), actual)
        }
    }

    @Test
    fun habitLines() {
        for (case in group("habitLines").objects()) {
            val actual = parseHabitLine(case.getString("line"))
            val expected = if (case.isNull("habit")) null else habit(case.getJSONObject("habit"))
            assertEquals(case.getString("name"), expected, actual)
            if (case.has("written")) {
                assertEquals(case.getString("name"), case.getString("written") + "\n", actual?.let(::habitLine))
            }
        }
    }

    @Test
    fun counts() {
        for (case in group("counts").objects()) {
            val item = habit(case.getJSONObject("habit"))
            assertEquals(case.getString("name"), case.getBoolean("counts"), item.counts(case.getString("day"), case.getString("today"), case.getBoolean("ticked")))
        }
    }

    @Test
    fun marks() {
        for (case in group("marks").objects()) {
            val item = habit(case.getJSONObject("habit"))
            val done = case.getJSONArray("done").strings().toSet()
            val today = case.getString("today")
            val until = if (case.has("until")) case.getString("until") else today
            assertEquals(case.getString("name"), case.getString("marks"), item.marks(today, case.getInt("count"), until) { it in done })
        }
    }

    @Test
    fun listed() {
        val cases = group("listed")
        assertTrue("listed has no cases", cases.length() > 0)
        for (case in cases.objects()) {
            val done = case.getJSONArray("done").strings().toSet()
            val keep = case.optJSONArray("keep")?.strings()?.toSet() ?: emptySet()
            val actual = Habit.listed(
                case.getJSONArray("habits").objects().map(::habit), case.getString("day"), case.getString("today"),
                case.getInt("dayStart"), keep,
            ) { it in done }.map { it.id }
            assertEquals(case.getString("name"), case.getJSONArray("ids").strings().toList(), actual)
        }
    }

    @Test
    fun records() {
        val cases = group("records")
        assertTrue("records has no cases", cases.length() > 0)
        for (case in cases.objects()) {
            val done = case.getJSONArray("done").objects().map { it.getString("id") to it.getString("day") }.toSet()
            val actual = Habit.record(case.getJSONArray("habits").objects().map(::habit), case.getString("today"), case.getInt("count")) { id, day ->
                (id to day) in done
            }
            val expected = case.getJSONArray("rows").objects().map {
                RecordRow(it.getString("id"), it.getString("name"), it.getString("marks"), nullableString(it, "since"), nullableString(it, "ended"))
            }
            assertEquals(case.getString("name"), expected, actual)
        }
    }

    private fun group(name: String): JSONArray {
        assertTrue("Missing top-level vector group $name", vectors.has(name))
        return vectors.getJSONArray(name)
    }

    private fun habit(value: JSONObject): Habit = Habit(
        nullableString(value, "id") ?: "", value.getString("name"), value.getString("days"),
        nullableInt(value, "minute"), value.getString("created"), nullableString(value, "ended"), nullableString(value, "since"),
        nullableString(value, "why"),
    )

    private fun moment(value: JSONObject): Moment = Moment(
        value.getString("day"), value.getInt("dayMinute"), value.getLong("epoch"),
    )

    private fun settings(value: JSONObject): Settings = Settings(
        value.getBoolean("first"), value.getBoolean("every"),
        value.getJSONArray("times").ints(), value.getInt("dayStart"),
        value.optBoolean("remind", true), value.optBoolean("pin", true), value.optBoolean("nudge", true),
    )

    private fun nullableInt(value: JSONObject, key: String): Int? =
        if (value.isNull(key)) null else value.getInt(key)

    private fun nullableString(value: JSONObject, key: String): String? =
        if (value.isNull(key)) null else value.getString(key)

    private fun JSONArray.objects(): List<JSONObject> = (0 until length()).map { getJSONObject(it) }

    private fun JSONArray.strings(): List<String> = (0 until length()).map { getString(it) }

    private fun JSONArray.ints(): List<Int> = (0 until length()).map { getInt(it) }

    companion object {
        private fun loadVectors(): JSONObject {
            var directory = File(System.getProperty("user.dir")).absoluteFile
            while (true) {
                val file = File(directory, "spec/vectors.json")
                if (file.isFile) {
                    return JSONObject(file.readText(StandardCharsets.UTF_8))
                }
                directory = directory.parentFile ?: error("Could not find spec/vectors.json")
            }
        }
    }
}
