package com.clupai.force.engine.core

import java.io.File
import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.junit.runners.Parameterized

@RunWith(Parameterized::class)
class CasesTest(private val group: String, private val name: String, private val item: JSONObject) {
    companion object {
        private fun sharedCases(): File {
            var directory = File(requireNotNull(System.getProperty("user.dir"))).absoluteFile
            while (true) {
                val file = File(directory, "engine/cases.json")
                if (file.isFile) {
                    return file
                }
                directory = directory.parentFile ?: error("Could not find engine/cases.json")
            }
        }

        @JvmStatic
        @Parameterized.Parameters(name = "{0}: {1}")
        fun cases(): List<Array<Any>> = buildList {
            val groups = listOf("days", "records", "findings", "lines", "reviews", "talks", "long", "checks", "notes")
            val files = mutableListOf(sharedCases())
            val extra = System.getenv("FORCE_ENGINE_MORE_CASES")
            if (!extra.isNullOrEmpty()) {
                files.add(File(extra))
            }
            for ((index, file) in files.withIndex()) {
                val data = JSONObject(file.readText(Charsets.UTF_8))
                if (index == 0) {
                    assertEquals(groups.toSet(), data.keys().asSequence().toSet())
                }
                for (group in groups) {
                    if (!data.has(group)) {
                        continue
                    }
                    val rows = data.getJSONArray(group)
                    for (i in 0 until rows.length()) {
                        val item = rows.getJSONObject(i)
                        val name = item.opt("name") as? String ?: if (group == "days") {
                            "${item.getString("day")} back ${item.getInt("back")}"
                        } else {
                            "case ${i + 1}"
                        }
                        add(arrayOf(group, name, item))
                    }
                }
            }
        }
    }

    private fun JSONObject.text(key: String): String? = opt(key) as? String

    private fun JSONArray.strings(): List<String> = List(length()) { getString(it) }

    private fun JSONArray.findings(): List<Finding> = List(length()) { index ->
        val row = getJSONObject(index)
        Finding(
            row.getString("kind"), row.getString("id"), row.getString("name"), row.getJSONArray("days").strings(),
            row.text("before"), row.getJSONArray("ticked").strings(), row.getString("key"),
        )
    }

    // Only the records group goes through validation. Other groups can have unequal mark lengths.
    private fun JSONObject.record(): Record {
        val rows = getJSONArray("habits")
        val habits = List(rows.length()) { index ->
            val row = rows.getJSONObject(index)
            EngineHabit(
                row.getString("id"), row.getString("name"), row.getString("marks"),
                row.text("since"), row.text("ended"),
            )
        }
        return Record(getString("today"), habits)
    }

    @Test
    fun matchesJavaScript() {
        val label = "$group: $name"
        when (group) {
            "days" -> {
                val day = item.getString("day")
                assertEquals(label, item.getString("weekday"), Days.weekday(day))
                assertEquals(label, item.getString("short"), Days.short(day))
                assertEquals(label, item.getString("long"), Days.long(day))
                assertEquals(label, item.getString("full"), Days.full(day))
                assertEquals(label, item.getString("is"), Days.back(day, item.getInt("back")))
                assertTrue(label, Days.isDay(day))
            }
            "records" -> {
                val error = item.text("error")
                if (error != null) {
                    val thrown = assertThrows(label, RecordException::class.java) { Record.read(item.get("value")) }
                    assertEquals(label, error, thrown.message)
                } else {
                    assertEquals(label, item.getJSONObject("record").record(), Record.read(item.get("value")))
                }
            }
            "findings" -> assertEquals(label, item.getJSONArray("findings").findings(), Findings.all(item.record()))
            "lines" -> {
                val record = item.record()
                val finding = requireNotNull(Findings.pick(record)) { label }
                assertEquals(label, item.getString("key"), finding.key)
                assertEquals(label, item.getString("facts"), Findings.lineFacts(record, finding))
                assertEquals(label, item.getString("fallback"), Fallback.line(record, finding))
            }
            "reviews" -> {
                val record = item.record()
                val span = item.getInt("span")
                assertEquals(label, item.text("facts"), Findings.reviewFacts(record, span))
                assertEquals(label, item.text("fallback"), Fallback.review(record, span))
            }
            "talks" -> assertEquals(label, item.getString("facts"), Findings.talkFacts(item.record()))
            "long" -> {
                val of = item.getString("of")
                val turns = item.getJSONArray("said")
                val said = List(turns.length()) { index ->
                    val turn = turns.getJSONObject(index)
                    Turn(turn.getString("who"), of.repeat(turn.getInt("times")))
                }
                val message = of.repeat(item.getInt("message"))
                val kept = Prompt.recent(item.getString("facts"), said, message)
                assertEquals(label, said.takeLast(item.getInt("kept")), kept)
                assertEquals(label, item.getInt("length"), Prompt.talkAsk(item.getString("facts"), kept, message).length)
            }
            "notes" -> assertEquals(label, item.text("words"), Notes.words(item.getString("ask"), item.text("why"), item.optBoolean("server", false)))
            "checks" -> {
                val actual = Check.check(
                    item.getString("ask"), item.text("text"), item.text("facts"), item.getJSONArray("names").strings(),
                )
                assertEquals(label, CheckResult(item.getBoolean("ok"), item.text("why"), item.text("what")), actual)
            }
            else -> error(label)
        }
    }
}

class CheckTest {
    @Test
    fun countsNumbersAddedAfterUnicode13() {
        for (code in listOf(0x11F51, 0x10D41, 0x16FF4)) {
            val number = String(Character.toChars(code))
            assertEquals(CheckResult(false, "number", number), Check.check("talk", number, "1", emptyList()))
        }
    }

    @Test
    fun aSupplementaryLetterOrDigitIsNotAWordBreak() {
        for (prefix in listOf("𐐀", "𝟙")) {
            val line = Check.check("line", "${prefix}Read", prefix, listOf("Read"))
            assertEquals(CheckResult(false, "name"), line)
            assertTrue(Check.check("talk", "${prefix}New Year", prefix, emptyList()).ok)
        }
        assertTrue(Check.check("talk", "𐐀PM", "", emptyList()).ok)
        assertEquals(CheckResult(false, "day", "𝟙PM"), Check.check("talk", "𝟙PM", "𝟙", emptyList()))
    }
}

class DaysTest {
    @Test
    fun earlyYearsFollowDateUtcOnlyForArithmetic() {
        assertEquals("1900-12-31", Days.back("0001-01-01", 1))
        assertEquals("Tuesday 1 January 0001", Days.full("0001-01-01"))
        assertEquals("Thursday 29 February 0000", Days.full("0000-02-29"))
    }

    @Test
    fun rejectsInvalidShapesAndImpossibleDates() {
        val invalid = listOf(null, 20260228, "2026-2-03", "2026/02/03", "2026-02-30", "2026-13-01", "2026-01-00")
        for (value in invalid) {
            assertFalse(Days.isDay(value))
        }
        assertTrue(Days.isDay("2028-02-29"))
    }

    @Test
    fun joinsListsInPlainEnglish() {
        assertEquals("", Days.join(emptyList()))
        assertEquals("A", Days.join(listOf("A")))
        assertEquals("A and B", Days.join(listOf("A", "B")))
        assertEquals("A, B and C", Days.join(listOf("A", "B", "C")))
    }
}
