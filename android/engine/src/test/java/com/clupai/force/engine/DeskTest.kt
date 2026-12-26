package com.clupai.force.engine

import com.clupai.force.engine.core.Engine
import com.clupai.force.engine.core.Model
import com.clupai.force.engine.core.ModelException
import com.clupai.force.engine.core.Record
import com.clupai.force.engine.core.Turn
import java.util.concurrent.Executor
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class DeskTest {
    private val now = Executor { it.run() }

    // Run exactly one piece of work at a time. An unexpected empty queue fails immediately.
    private class Held : Executor {
        private val work = ArrayDeque<Runnable>()
        val size get() = work.size

        override fun execute(command: Runnable) {
            work.addLast(command)
        }

        fun next() {
            work.removeFirst().run()
        }
    }

    private fun list(marks: String): Listed.Has {
        val json = """{"today":"2026-12-25","habits":[{"id":"a","name":"Floss","marks":"$marks"}]}"""
        return Listed.Has(Record.read(JSONObject(json)))
    }

    private val earned = list("x".repeat(32) + "ooo")
    private val quiet = list("x".repeat(35))
    private var source: Listed = earned
    private var loads = 0
    private val calls = mutableListOf<String>()
    private var reply = "Floss was left open on Wednesday and Thursday."
    private var available = listOf(Model("claude") { _, message ->
        calls.add(message)
        reply
    })

    private fun desk(reads: Executor = now, asks: Executor = now, main: Executor = now) = Desk(
        read = { source },
        models = {
            loads++
            available
        },
        reads, asks, main,
    )

    private fun Place.answer() = (this as Place.Words).answer

    @Test
    fun noListMeansNoAsks() {
        val desk = desk()
        assertNull(desk.listed)
        assertFalse(desk.ask("why"))
        for (missing in listOf(Listed.NoList, Listed.NotFound, Listed.Unreadable)) {
            source = missing
            desk.front()
            assertEquals(missing, desk.listed)
            assertEquals(Place.Empty, desk.line)
            desk.open(7)
            desk.again(null)
            assertFalse(desk.ask("why"))
        }
        assertEquals(0, loads)
        assertTrue(desk.talk.isEmpty())
    }

    @Test
    fun comingToTheFrontReusesTheCheckedAnswer() {
        val desk = desk()
        desk.front()
        assertEquals("model", desk.line.answer().from)
        assertEquals(reply, desk.line.answer().text)
        desk.front()
        desk.front()
        assertEquals(1, loads)
        assertEquals(Engine.sent(earned.record, "line"), calls.single())
    }

    @Test
    fun readingAskingAndShowingUseTheirOwnExecutors() {
        val reads = Held()
        val asks = Held()
        val main = Held()
        val desk = desk(reads, asks, main)
        val changes = mutableListOf<Place>()
        desk.onChange = { changes.add(desk.line) }
        desk.front()
        desk.front()
        assertEquals(2, reads.size)
        reads.next()
        reads.next()
        assertTrue(changes.isEmpty())
        assertNull(desk.listed)
        main.next()
        main.next()
        assertEquals(Place.Asking, changes.last())
        assertEquals(0, loads)
        assertEquals(1, asks.size)
        asks.next()
        assertEquals(1, calls.size)
        assertEquals(Place.Asking, desk.line)
        main.next()
        assertEquals(reply, changes.last().answer().text)
    }

    @Test
    fun differentFactsForTheSameHabitAndDayGetTheirOwnAnswer() {
        val desk = desk()
        desk.front()
        val first = desk.line.answer()
        source = list("-".repeat(32) + "ooo")
        reply = "Floss was left open."
        desk.front()
        assertEquals(first.key, desk.line.answer().key)
        assertEquals(reply, desk.line.answer().text)
        source = earned
        desk.front()
        assertEquals(first, desk.line.answer())
        assertEquals(2, calls.size)
    }

    @Test
    fun nothingEarnedDoesNotEvenOpenKeys() {
        source = quiet
        val desk = desk()
        desk.front()
        desk.again(null)
        assertEquals(Place.Empty, desk.line)
        assertEquals(0, loads)
    }

    @Test
    fun noKeyUsesTheRecord() {
        available = emptyList()
        val desk = desk()
        desk.front()
        assertEquals("record", desk.line.answer().from)
        assertEquals("no key", desk.line.answer().why)
        assertTrue(calls.isEmpty())
    }

    @Test
    fun againAsksOnlyForThatAnswerAndOnlyOnceWhilePending() {
        val asks = Held()
        val desk = desk(asks = asks)
        desk.front()
        asks.next()
        desk.again(null)
        desk.again(null)
        assertEquals(Place.Asking, desk.line)
        assertEquals(1, asks.size)
        asks.next()
        assertEquals(2, calls.size)
        assertEquals(2, loads)
    }

    @Test
    fun frontReadsBeforeItAsksSoAChangedListIsNeverPaidFor() {
        val reads = Held()
        val desk = desk(reads = reads)
        desk.front()
        reads.next()
        desk.forget()
        assertEquals(1, calls.size)
        source = Listed.NoList
        desk.front()
        assertEquals(1, calls.size)
        reads.next()
        assertEquals(1, calls.size)
        assertEquals(Place.Empty, desk.line)
    }

    @Test
    fun afterForgettingFrontAsksAgainOnceTheReadLands() {
        val reads = Held()
        val desk = desk(reads = reads)
        desk.front()
        reads.next()
        desk.forget()
        desk.front()
        assertEquals(1, calls.size)
        reads.next()
        assertEquals(2, calls.size)
        assertEquals(reply, desk.line.answer().text)
    }

    @Test
    fun aForgottenAnswerCannotReplaceOrUnmarkTheNewAsk() {
        val asks = Held()
        val desk = desk(asks = asks)
        desk.front()
        desk.forget()
        assertEquals(1, asks.size)
        desk.front()
        assertEquals(2, asks.size)
        asks.next()
        assertEquals(Place.Asking, desk.line)
        desk.front()
        assertEquals(1, asks.size)
        reply = "Floss was left open."
        asks.next()
        assertEquals(reply, desk.line.answer().text)
        assertEquals(2, calls.size)
    }

    @Test
    fun reviewsAreAskedOnlyWhenOpenedAndKeptByMessage() {
        source = quiet
        reply = "Floss was ticked."
        val desk = desk()
        desk.front()
        assertEquals(0, loads)
        desk.open(7)
        desk.open(7)
        desk.open(28)
        assertEquals("model", desk.review(7).answer().from)
        assertEquals("model", desk.review(28).answer().from)
        val week = Engine.sent(quiet.record, "review", 7)
        val month = Engine.sent(quiet.record, "review", 28)
        assertEquals(listOf(week, month), calls)
        desk.again(7)
        desk.open(28)
        assertEquals(listOf(week, month, week), calls)
        desk.forget()
        desk.open(28)
        assertEquals(listOf(week, month, week, month), calls)
    }

    @Test
    fun theReviewTheyOpenedCanFinishAfterAFreshReadWithoutAnotherAsk() {
        source = quiet
        reply = "Floss was ticked."
        val asks = Held()
        val desk = desk(asks = asks)
        desk.front()
        desk.open(7)
        source = list("o")
        desk.front()
        asks.next()
        assertEquals(Place.Empty, desk.review(7))
        assertEquals(reply, desk.review(7, quiet.record).answer().text)
        assertEquals(0, asks.size)
        assertEquals(1, calls.size)
    }

    @Test
    fun noDaysToReadDoesNotAskForAReview() {
        source = list("o")
        val desk = desk()
        desk.front()
        desk.open(7)
        desk.open(28)
        assertEquals(Place.Empty, desk.review(7))
        assertEquals(Place.Empty, desk.review(28))
        assertEquals(0, loads)
    }

    @Test
    fun talkIncludesOnlyWhatWasSaidAndSurvivesChangedKeys() {
        source = quiet
        reply = "Floss was ticked."
        val asks = Held()
        val desk = desk(asks = asks)
        desk.front()
        assertFalse(desk.ask("  "))
        assertFalse(desk.ask("\uFEFF\u00a0"))
        assertTrue(desk.ask(" \uFEFFwhy? \n"))
        assertTrue(desk.talking)
        assertFalse(desk.ask("wait"))
        assertEquals(listOf(Entry.Yours("why?")), desk.talk)
        desk.forget()
        asks.next()
        assertFalse(desk.talking)
        assertEquals(reply, (desk.talk.last() as Entry.Back).answer.text)

        val saved = available
        available = emptyList()
        assertTrue(desk.ask("when?"))
        asks.next()
        val none = (desk.talk.last() as Entry.Back).answer
        assertNull(none.text)
        assertEquals("no key", none.why)

        available = saved
        assertTrue(desk.ask("why?"))
        asks.next()
        val said = listOf(Turn("you", "why?"), Turn("force", reply), Turn("you", "when?"))
        assertEquals(Engine.sent(quiet.record, "talk", message = "why?", said = said), calls.last())
        assertEquals(2, calls.size)
        assertEquals(3, loads)
        assertEquals(6, desk.talk.size)
    }

    @Test
    fun aRefusedKeyDoesNotSpendAnotherRequestOnResume() {
        available = listOf(Model("claude") { _, message ->
            calls.add(message)
            throw ModelException("auth")
        })
        val desk = desk()
        desk.front()
        assertEquals("claude: auth", desk.line.answer().why)
        desk.front()
        assertEquals(1, calls.size)
    }
}
