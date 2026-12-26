package com.clupai.force.engine

import com.clupai.force.engine.core.EngineHabit
import com.clupai.force.engine.core.Record
import org.junit.Assert.assertEquals
import org.junit.Test

class ListedTest {
    private val good = """{"today":"2026-12-25","habits":[{"id":"a","name":"Floss","marks":"xooo"}]}"""

    @Test
    fun readsTheRecord() {
        val record = Record("2026-12-25", listOf(EngineHabit("a", "Floss", "xooo")))
        assertEquals(Listed.Has(record), Listed.from(good, null))
    }

    @Test
    fun anErrorTakesPrecedence() {
        assertEquals(Listed.NoList, Listed.from(null, "no list"))
        assertEquals(Listed.Unreadable, Listed.from(null, "unreadable"))
        assertEquals(Listed.Unreadable, Listed.from(good, "other"))
    }

    @Test
    fun missingOrBadDataNeverMeansAnEmptyList() {
        assertEquals(Listed.Unreadable, Listed.from("not JSON", null))
        assertEquals(Listed.Unreadable, Listed.from("""{"habits":[]}""", null))
        assertEquals(Listed.Unreadable, Listed.from(null, null))
    }
}
