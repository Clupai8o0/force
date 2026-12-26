package com.clupai.force.core

import java.io.File
import java.io.IOException
import java.nio.charset.StandardCharsets
import java.nio.file.Files
import java.time.Instant
import java.time.ZoneId
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertThrows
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
    fun sinceSurvivesSavingAndReopening() {
        val folder = temporaryFolder.newFolder("since")
        File(folder, "habits.tsv").writeText("a\t1111111\t-\t2026-12-01\t-\t2026-12-20\tGym\n", StandardCharsets.UTF_8)
        val store = Store(folder)
        store.save("Gym", "2026-12-25")
        assertEquals("2026-12-20", Store(folder).habits.single().since)
    }

    @Test
    fun legacyHabitLineReadsAndNextSaveWritesSevenFields() {
        val folder = temporaryFolder.newFolder("legacy-habit")
        File(folder, "habits.tsv").writeText("a\t1111111\t-\t2026-12-01\t-\tGym\n", StandardCharsets.UTF_8)
        val store = Store(folder)
        assertEquals("Gym", store.habits.single().name)
        assertEquals(null, store.habits.single().since)
        store.save("Gym", "2026-12-25")
        assertEquals(
            "a\t1111111\t-\t2026-12-01\t-\t-\tGym\n",
            File(folder, "habits.tsv").readText(StandardCharsets.UTF_8),
        )
    }

    @Test
    fun marksReadAcrossMonthFiles() {
        val folder = temporaryFolder.newFolder("marks-months")
        File(folder, "habits.tsv").writeText("a\t1111111\t-\t2026-11-01\t-\t-\tGym\n", StandardCharsets.UTF_8)
        val store = Store(folder)
        store.tick("a", "2026-11-30", true, 1)
        store.tick("a", "2026-12-01", true, 2)
        assertEquals("oxx", Store(folder).marks(Store(folder).habits.single(), "2026-12-01", 3))
    }

    @Test
    fun anEarlierDayIsSeenFromToday() {
        // Gym went from Friday only to every day on the 24th. Floss never changed.
        val folder = temporaryFolder.newFolder("earlier-day")
        File(folder, "habits.tsv").writeText(
            "a\t1111111\t-\t2026-12-01\t-\t2026-12-24\tGym\nb\t1111111\t-\t2026-12-01\t-\t-\tFloss\n",
            StandardCharsets.UTF_8,
        )
        File(folder, "ticks-2026-12.tsv").writeText("2026-12-21\ta\t1\t1\n", StandardCharsets.UTF_8)
        val store = Store(folder)
        val gym = store.habits[0]
        val today = "2026-12-25"
        assertEquals(listOf("b"), store.items("2026-12-22", today).map { it.habit.id })
        assertEquals(listOf("a", "b"), store.items("2026-12-21", today).map { it.habit.id })
        assertEquals(listOf(true, false), store.items("2026-12-21", today).map { it.done })
        assertEquals(listOf("a", "b"), store.items("2026-12-24", today).map { it.habit.id })
        assertEquals(listOf("a", "b"), store.items(today).map { it.habit.id })
        assertEquals("-----x-", store.marks(gym, today, 7, "2026-12-22"))
        assertEquals("--x--oo", store.marks(gym, today, 7))
    }

    @Test
    fun aTickTakenOffAnEarlierDayLeavesItsRowWhileShown() {
        val folder = temporaryFolder.newFolder("kept-row")
        File(folder, "habits.tsv").writeText(
            "a\t1111111\t-\t2026-12-01\t-\t2026-12-24\tGym\nb\t1111111\t-\t2026-12-01\t-\t-\tFloss\n",
            StandardCharsets.UTF_8,
        )
        File(folder, "ticks-2026-12.tsv").writeText("2026-12-21\ta\t1\t1\n", StandardCharsets.UTF_8)
        val store = Store(folder)
        val today = "2026-12-25"
        val shown = store.items("2026-12-21", today).map { it.habit.id }.toSet()
        store.tick("a", "2026-12-21", false, 2)
        // The screen that showed it keeps it, open, so the tick can go back on.
        assertEquals(listOf("a", "b"), store.items("2026-12-21", today, shown).map { it.habit.id })
        assertEquals(listOf(false, false), store.items("2026-12-21", today, shown).map { it.done })
        // Anything that shows the day afresh does not.
        assertEquals(listOf("b"), store.items("2026-12-21", today).map { it.habit.id })
        assertEquals("-------", store.marks(store.habits[0], today, 7, "2026-12-22"))
        // Keeping adds no habit to a day before it was made.
        assertEquals(emptyList<String>(), store.items("2026-11-30", today, shown).map { it.habit.id })
    }

    @Test
    fun savedNudgeOffDisablesLeftOpen() {
        val folder = temporaryFolder.newFolder("nudge-off")
        val store = Store(folder)
        store.save("Gym", "2026-12-01")
        store.save(store.settings.copy(nudge = false))
        assertTrue(Store(folder).leftOpen("2026-12-25").isEmpty())
        assertEquals(false, Store(folder).settings.nudge)
    }

    @Test
    fun changingDaysRecordsTodayAsSince() {
        val folder = temporaryFolder.newFolder("changed-days")
        File(folder, "habits.tsv").writeText("a\t1111100\t-\t2026-12-01\t-\t-\tGym\n", StandardCharsets.UTF_8)
        val store = Store(folder)
        store.save("Gym", "2026-12-25")
        assertEquals("2026-12-25", store.habits.single().since)
        assertEquals(
            "a\t1111111\t-\t2026-12-01\t-\t2026-12-25\tGym\n",
            File(folder, "habits.tsv").readText(StandardCharsets.UTF_8),
        )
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
    fun filesThatStopBeingReadableAreNotWrittenOver() {
        val folder = temporaryFolder.newFolder("bad-target")
        val store = Store(folder)
        store.save("Walk", "2026-12-25")
        val habits = File(folder, "habits.tsv")
        assertTrue(habits.setReadable(false))
        assertThrows(IOException::class.java) { store.save("Swim", "2026-12-25") }
        assertTrue(habits.setReadable(true))
        assertEquals("Walk", Store(folder).text)

        val month = File(folder, "ticks-2026-12.tsv")
        assertTrue(month.mkdir())
        assertThrows(IOException::class.java) { store.tick(store.habits.single().id, "2026-12-25", true, 1) }
        assertTrue(month.isDirectory)
    }

    @Test
    fun aTickThatCannotBeSavedDoesNotCount() {
        val folder = temporaryFolder.newFolder("bad-tick")
        val store = Store(folder)
        store.save("Walk", "2026-12-25")
        val id = store.habits.single().id
        assertFalse(store.isDone(id, "2026-12-25"))
        assertTrue(File(folder, "ticks-2026-12.tsv").mkdir())
        assertThrows(IOException::class.java) { store.tick(id, "2026-12-25", true, 1) }
        assertFalse(store.isDone(id, "2026-12-25"))
    }

    @Test
    fun failedSaveKeepsGoalAndWhys() {
        val folder = temporaryFolder.newFolder("failed-words")
        val store = Store(folder)
        val text = "# Hike in March\nGym\n> My back\nFloss\n> Teeth"
        store.save(text, "2026-12-25")
        val habits = store.habits
        val file = File(folder, "habits.tsv").readText(StandardCharsets.UTF_8)
        assertEquals(text, Store(folder).text)
        // Prevent the temporary file being opened, so the atomic write cannot start.
        assertTrue(File(folder, "habits.tsv.new").mkdir())
        assertThrows(IOException::class.java) {
            store.save("# New goal\nGym\n> New why\nFloss", "2026-12-25")
        }
        assertEquals("Hike in March", store.goal)
        assertEquals(habits, store.habits)
        assertEquals(text, store.text)
        assertEquals(file, File(folder, "habits.tsv").readText(StandardCharsets.UTF_8))
    }

    @Test
    fun recordContainsNoGoalOrWhy() {
        val store = Store(temporaryFolder.newFolder("record-words"))
        store.save("Gym", "2026-12-25")
        val before = store.record("2026-12-25")
        store.save("# Hike in March\nGym\n> My back", "2026-12-25")
        assertEquals(before, store.record("2026-12-25"))
        assertEquals(setOf("id", "name", "marks", "since", "ended"), RecordRow::class.java.declaredFields.map { it.name }.toSet())
    }

    @Test
    fun wakeKeepsTheLatestAndDropsOneFromTheFuture() {
        val folder = temporaryFolder.newFolder("wake")
        val store = Store(folder)
        store.wake(1000)
        store.wake(500, now = 1000)
        assertEquals(1000L, store.woke)
        store.wake(1030)
        store.wake(1000)
        assertEquals(1030L, store.woke)
        store.wake(90_000)
        store.wake(2000)
        assertEquals(2000L, Store(folder).woke)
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
