package com.clupai.force.core

import java.io.File
import java.io.IOException
import java.nio.charset.StandardCharsets
import java.nio.file.Files
import java.time.Instant
import java.time.ZoneId
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder

class StoreTest {
    @get:Rule
    val temporaryFolder = TemporaryFolder()

    @Test
    fun missingFolderHasDefaults() {
        val folder = File(temporaryFolder.root, "missing")
        val store = Store(folder)
        assertFalse(folder.exists())
        assertTrue(store.habits.isEmpty())
        assertEquals(Settings(), store.settings)
        assertEquals(null, store.closed)
        assertEquals(null, store.woke)
        assertEquals("", store.text)
    }

    @Test
    fun savesTextAndReopens() {
        val folder = temporaryFolder.newFolder("store")
        Store(folder).save("Gym @ mon-fri\nWater", "2026-12-25")
        val reopened = Store(folder)
        assertEquals(2, reopened.habits.size)
        assertEquals("Gym @ mon-fri\nWater", reopened.text)
        assertTrue(reopened.habits.all { it.id.matches(Regex("[0-9a-f]{8}")) })
    }

    @Test
    fun tickAndUntickSurviveReopenAndUseDayMonth() {
        val folder = temporaryFolder.newFolder("ticks")
        val store = Store(folder)
        store.tick("habit", "2027-01-02", true, 100)
        assertTrue(File(folder, "ticks-2027-01.tsv").isFile)
        assertFalse(File(folder, "ticks-2026-12.tsv").exists())
        assertTrue(Store(folder).isDone("habit", "2027-01-02"))
        Store(folder).tick("habit", "2027-01-02", false, 101)
        assertFalse(Store(folder).isDone("habit", "2027-01-02"))
    }

    @Test
    fun appendAfterTornRecordSeparatesNewRecord() {
        val folder = temporaryFolder.newFolder("torn")
        val ticks = File(folder, "ticks-2026-12.tsv")
        ticks.writeText("2026-12-25\ta\t1\t100", StandardCharsets.UTF_8)
        Store(folder).tick("b", "2026-12-25", true, 200)
        assertEquals(
            "2026-12-25\ta\t1\t100\n2026-12-25\tb\t1\t200\n",
            ticks.readText(StandardCharsets.UTF_8),
        )
    }

    @Test
    fun skipsBadHabitLines() {
        val folder = temporaryFolder.newFolder("bad-line")
        File(folder, "habits.tsv").writeText(
            "bad\nvalid\t1111111\t-\t2026-12-01\t-\tWalk\n",
            StandardCharsets.UTF_8,
        )
        assertEquals(listOf("Walk"), Store(folder).habits.map { it.name })
    }

    @Test
    fun habitsFolderMakesOpenThrow() {
        val folder = temporaryFolder.newFolder("not-a-file")
        assertTrue(File(folder, "habits.tsv").mkdir())
        var threw = false
        try {
            Store(folder)
        } catch (_: IOException) {
            threw = true
        }
        assertTrue(threw)
    }

    @Test
    fun unknownSettingsKeysSurviveSaving() {
        val folder = temporaryFolder.newFolder("unknown-settings")
        File(folder, "settings.tsv").writeText("custom\tkeep this\nfirst\t0\n", StandardCharsets.UTF_8)
        Store(folder).save(Settings(first = true, times = emptyList()))
        assertTrue(File(folder, "settings.tsv").readText(StandardCharsets.UTF_8).contains("custom\tkeep this\n"))
        assertEquals(true, Store(folder).settings.first)
    }

    @Test
    fun closeAndWakeSurviveReopen() {
        val folder = temporaryFolder.newFolder("state")
        Store(folder).close(1000)
        Store(folder).wake(1100)
        val reopened = Store(folder)
        assertEquals(1000L, reopened.closed)
        assertEquals(1100L, reopened.woke)
    }

    @Test
    fun dueBeforeAndAfterClose() {
        val folder = temporaryFolder.newFolder("due")
        val store = Store(folder)
        store.save("Walk", "2026-12-25")
        store.save(Settings(first = true, every = false, times = emptyList(), dayStart = 0))
        val now = Instant.parse("2026-12-25T10:00:00Z")
        assertTrue(store.isDue(now, ZoneId.of("UTC")))
        store.close(now.epochSecond)
        assertFalse(Store(folder).isDue(now, ZoneId.of("UTC")))
    }

    @Test
    fun cleansTabsAndControlCharactersFromNames() {
        val folder = temporaryFolder.newFolder("clean-name")
        Store(folder).save("Walk\toutside \u0007 and stretch", "2026-12-25")
        val reopened = Store(folder)
        assertEquals("Walk outside and stretch", reopened.habits.single().name)
        assertEquals("Walk outside and stretch", reopened.text)
    }

    @Test
    fun existingUnreadableTargetIsNotOverwritten() {
        val folder = temporaryFolder.newFolder("bad-target")
        val file = File(folder, "habits.tsv")
        assertTrue(file.mkdir())
        var threw = false
        try {
            Store(folder).save("Walk", "2026-12-25")
        } catch (_: IOException) {
            threw = true
        }
        assertTrue(threw)
        assertTrue(file.isDirectory)
    }

    @Test
    fun clockSetBackCanStillUntick() {
        val folder = temporaryFolder.newFolder("clock-back")
        val store = Store(folder)
        store.tick("a", "2026-12-25", true, 5000)
        store.tick("a", "2026-12-25", false, 1000)
        assertFalse(store.isDone("a", "2026-12-25"))
        assertFalse(Store(folder).isDone("a", "2026-12-25"))
    }
}
