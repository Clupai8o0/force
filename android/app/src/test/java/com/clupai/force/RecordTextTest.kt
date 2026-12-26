package com.clupai.force

import com.clupai.force.core.Store
import java.io.File
import java.io.IOException
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder

class RecordTextTest {
    @get:Rule
    val temporaryFolder = TemporaryFolder()

    @Test
    fun recordKeepsFileOrderAndEscapesNames() {
        val folder = temporaryFolder.newFolder()
        val name = "Quote \" and\ttab \u0007"
        File(folder, "habits.tsv").writeText(
            "b\t1111111\t-\t2026-12-01\t-\t-\t$name\n" +
                "a\t1111111\t420\t2026-12-01\t2026-12-25\t2026-12-20\tEnded\n",
        )
        assertTrue(Store.hasList(folder))
        val result = JSONObject(recordText(Store(folder), "2026-12-25"))
        assertEquals(setOf("today", "habits"), result.keys().asSequence().toSet())
        assertEquals("2026-12-25", result.getString("today"))
        val habits = result.getJSONArray("habits")
        assertEquals(2, habits.length())
        val first = habits.getJSONObject(0)
        assertEquals(setOf("id", "name", "marks"), first.keys().asSequence().toSet())
        assertEquals("b", first.getString("id"))
        assertEquals(name, first.getString("name"))
        assertEquals(35, first.getString("marks").length)
        assertFalse(first.has("since"))
        assertFalse(first.has("ended"))
        val second = habits.getJSONObject(1)
        assertEquals(setOf("id", "name", "marks", "since", "ended"), second.keys().asSequence().toSet())
        assertEquals("a", second.getString("id"))
        assertEquals("2026-12-20", second.getString("since"))
        assertEquals("2026-12-25", second.getString("ended"))
        assertEquals(35, second.getString("marks").length)
    }

    @Test
    fun unreadableTicksThrow() {
        val folder = temporaryFolder.newFolder()
        File(folder, "habits.tsv").writeText("a\t1111111\t-\t2026-12-01\t-\t-\tWalk\n")
        File(folder, "ticks-2026-12.tsv").mkdir()
        assertThrows(IOException::class.java) { recordText(Store(folder), "2026-12-25") }
    }
}
