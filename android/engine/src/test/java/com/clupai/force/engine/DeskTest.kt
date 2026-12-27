package com.clupai.force.engine

import com.clupai.force.engine.core.Engine
import com.clupai.force.engine.core.Fetcher
import com.clupai.force.engine.core.Model
import com.clupai.force.engine.core.ModelException
import com.clupai.force.engine.core.Record
import com.clupai.force.engine.core.Reply
import com.clupai.force.engine.core.Server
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

        fun last() {
            work.removeLast().run()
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
            assertNull(desk.review(7))
            desk.again(null)
            desk.again(28)
            assertNull(desk.review(28))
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
    fun anAskIsBusyFromTheTapUntilItsAnswerLands() {
        val reads = Held()
        val asks = Held()
        val main = Held()
        val desk = desk(reads, asks, main)
        var rests = 0
        desk.onRest = { rests++ }
        desk.front()
        assertTrue(desk.busy)
        assertEquals(0, rests)
        reads.next()
        assertTrue(desk.busy)
        assertEquals(0, rests)
        main.next()
        assertTrue(desk.busy)
        assertEquals(0, rests)
        assertEquals(1, asks.size)
        asks.next()
        assertTrue(desk.busy)
        assertEquals(0, rests)
        main.next()
        assertFalse(desk.busy)
        assertEquals(1, rests)
        assertEquals(reply, desk.line.answer().text)
    }

    @Test
    fun aListThatEarnsNothingRestsOnceItIsRead() {
        source = quiet
        val reads = Held()
        val asks = Held()
        val main = Held()
        val desk = desk(reads, asks, main)
        var rests = 0
        desk.onRest = { rests++ }
        desk.front()
        assertTrue(desk.busy)
        assertEquals(0, rests)
        reads.next()
        assertTrue(desk.busy)
        assertEquals(0, rests)
        main.next()
        assertFalse(desk.busy)
        assertEquals(1, rests)
        assertEquals(0, asks.size)
        assertEquals(0, loads)
        assertTrue(calls.isEmpty())
    }

    @Test
    fun aTalkIsBusyUntilItIsAnswered() {
        source = quiet
        val asks = Held()
        val main = Held()
        val desk = desk(asks = asks, main = main)
        desk.front()
        main.next()
        assertFalse(desk.busy)
        var rests = 0
        desk.onRest = { rests++ }
        assertTrue(desk.ask("why"))
        assertTrue(desk.busy)
        assertEquals(0, rests)
        main.next()
        assertTrue(desk.busy)
        assertEquals(0, rests)
        asks.next()
        assertTrue(desk.busy)
        assertEquals(0, rests)
        main.next()
        assertFalse(desk.busy)
        assertEquals(1, rests)
        assertEquals(2, desk.talk.size)
    }

    @Test
    fun aSettingsChangeLeavesNothingToHold() {
        val asks = Held()
        val main = Held()
        val desk = desk(asks = asks, main = main)
        var rests = 0
        desk.onRest = { rests++ }
        desk.front()
        main.next()
        assertTrue(desk.busy)
        assertEquals(0, rests)
        desk.forget()
        assertFalse(desk.busy)
        assertEquals(1, rests)
        val shown = desk.line
        asks.next()
        main.next()
        assertFalse(desk.busy)
        assertEquals(2, rests)
        assertEquals(shown, desk.line)
        assertTrue(desk.talk.isEmpty())
    }

    @Test
    fun everyListReadMustLandBeforeTheDeskRests() {
        source = quiet
        val reads = Held()
        val main = Held()
        val desk = desk(reads = reads, main = main)
        var rests = 0
        desk.onRest = { rests++ }
        desk.front()
        desk.front()
        reads.next()
        main.next()
        assertTrue(desk.busy)
        assertEquals(0, rests)
        reads.next()
        main.next()
        assertFalse(desk.busy)
        assertEquals(1, rests)
    }

    @Test
    fun theLastOfSeveralAsksLetsTheDeskRest() {
        val asks = Held()
        val main = Held()
        val desk = desk(asks = asks, main = main)
        var rests = 0
        desk.onRest = { rests++ }
        desk.front()
        main.next()
        desk.open(7)
        main.next()
        assertEquals(2, asks.size)
        asks.next()
        main.next()
        assertTrue(desk.busy)
        assertEquals(0, rests)
        asks.next()
        main.next()
        assertFalse(desk.busy)
        assertEquals(1, rests)
    }

    @Test
    fun aTalkWhoseListIsGoneRestsAndAsksNobody() {
        source = quiet
        val reads = Held()
        val desk = desk(reads = reads)
        desk.front()
        reads.next()
        var rests = 0
        desk.onRest = { rests++ }
        assertTrue(desk.ask("why"))
        assertTrue(desk.busy)
        source = Listed.NoList
        reads.next()
        assertFalse(desk.talking)
        assertFalse(desk.busy)
        assertEquals(1, rests)
        assertTrue(calls.isEmpty())
    }

    @Test
    fun aSettingsChangeWhileTheListIsReadStillHasSomethingToHold() {
        val reads = Held()
        val asks = Held()
        val desk = desk(reads = reads, asks = asks)
        var rests = 0
        desk.onRest = { rests++ }
        desk.front()
        desk.forget()
        assertTrue(desk.busy)
        assertEquals(0, rests)
        reads.next()
        assertTrue(desk.busy)
        assertEquals(0, rests)
        asks.next()
        assertFalse(desk.busy)
        assertEquals(1, rests)
    }

    @Test
    fun aForgottenAnswerLandingWhileItsMessageIsAskedAgainIsNoRest() {
        val asks = Held()
        val desk = desk(asks = asks)
        var rests = 0
        desk.onRest = { rests++ }
        desk.front()
        desk.forget()
        assertEquals(1, rests)
        desk.front()
        assertTrue(desk.busy)
        asks.next()
        assertTrue(desk.busy)
        assertEquals(1, rests)
        assertEquals(Place.Asking, desk.line)
        asks.next()
        assertFalse(desk.busy)
        assertEquals(2, rests)
        assertEquals(reply, desk.line.answer().text)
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
    fun noKeyIsNeverTheLastWord() {
        val saved = available
        available = emptyList()
        val asks = Held()
        val desk = desk(asks = asks)
        desk.front()
        asks.next()
        assertEquals("no key", desk.line.answer().why)
        // The key could not be opened then. It can now, and coming to the front tries again.
        available = saved
        desk.front()
        // The words stay until the new answer takes their place.
        assertEquals("no key", desk.line.answer().why)
        asks.next()
        assertEquals("model", desk.line.answer().from)
        desk.front()
        assertEquals(0, asks.size)
        assertEquals(1, calls.size)
    }

    @Test
    fun wordsSentOnceTheKeyOpensGetTodayItsLineToo() {
        val saved = available
        available = emptyList()
        val desk = desk()
        desk.front()
        assertEquals("no key", desk.line.answer().why)
        available = saved
        assertTrue(desk.ask("why?"))
        // "No key" was never the last word: the tap that sent the words gets Today its line as well.
        assertEquals("model", desk.line.answer().from)
        assertEquals(2, calls.size)
        assertTrue(desk.ask("when?"))
        assertEquals(3, calls.size)
        assertEquals(1, calls.count { it == Engine.sent(earned.record, "line") })
    }

    @Test
    fun askAgainLeavesAnAnswerInHandForAListThatChangedBack() {
        val other = list("x".repeat(31) + "oooo")
        val desk = desk()
        desk.front()
        desk.open(7)
        assertEquals(2, calls.size)
        // The list changes, and both asks about it fail.
        source = other
        available = listOf(Model("claude") { _, message ->
            calls.add(message)
            throw ModelException("down")
        })
        desk.front()
        desk.open(7)
        assertEquals("claude: down", desk.line.answer().why)
        assertEquals("claude: down", desk.review(7)!!.answer().why)
        assertEquals(4, calls.size)
        // It changes back with nobody looking. Ask again stands under the failed answers, not the ones in hand.
        source = earned
        desk.again(null)
        assertEquals("model", desk.line.answer().from)
        source = other
        desk.front()
        source = earned
        desk.again(7)
        assertEquals("model", desk.review(7)!!.answer().from)
        assertEquals(4, calls.size)
        // Tapped again on the other list, the review shows the answer that failed, and asks nobody.
        source = other
        desk.open(7)
        assertEquals("claude: down", desk.review(7)!!.answer().why)
        assertEquals(4, calls.size)
        // Under that answer, Ask again does ask.
        desk.again(7)
        assertEquals(5, calls.size)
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
        val main = Held()
        val desk = desk(asks = asks, main = main)
        desk.front()
        main.next()
        asks.next()
        desk.forget()
        desk.front()
        main.last()
        assertEquals(1, asks.size)
        // The first answer was already on its way.
        main.next()
        assertEquals(Place.Asking, desk.line)
        desk.front()
        main.next()
        assertEquals(1, asks.size)
        reply = "Floss was left open."
        asks.next()
        main.next()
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
        assertEquals("model", desk.review(7)!!.answer().from)
        assertEquals("model", desk.review(28)!!.answer().from)
        val week = Engine.sent(quiet.record, "review", 7)
        val month = Engine.sent(quiet.record, "review", 28)
        assertEquals(listOf(week, month), calls)
        desk.again(7)
        desk.open(28)
        assertEquals(listOf(week, month, week), calls)
        // Changed settings close a review. It takes a tap to pay for it again.
        desk.forget()
        assertNull(desk.review(7))
        assertNull(desk.review(28))
        desk.open(28)
        assertEquals(listOf(week, month, week, month), calls)
        assertNull(desk.review(7))
    }

    @Test
    fun aReviewStaysTheOneThatWasTapped() {
        source = quiet
        reply = "Floss was ticked."
        val asks = Held()
        val desk = desk(asks = asks)
        assertNull(desk.review(7))
        desk.front()
        desk.open(7)
        assertEquals(Place.Asking, desk.review(7))
        source = list("o")
        desk.front()
        asks.next()
        assertEquals(reply, desk.review(7)!!.answer().text)
        assertEquals(0, asks.size)
        assertEquals(1, calls.size)
        // The next tap is about the list as it is then.
        desk.open(7)
        assertEquals(Place.Empty, desk.review(7))
        assertEquals(1, calls.size)
    }

    @Test
    fun aReviewTapReadsTheListBeforeItAsks() {
        source = quiet
        reply = "Floss was ticked."
        val reads = Held()
        val desk = desk(reads = reads)
        desk.front()
        reads.next()
        // The list changed behind the app, and nobody has looked since.
        source = earned
        desk.open(7)
        assertEquals(Place.Asking, desk.review(7))
        assertEquals(quiet, desk.listed)
        assertTrue(calls.isEmpty())
        reads.next()
        assertEquals(earned, desk.listed)
        // The review is asked for. The line is not: Today is not the screen in front.
        assertEquals(listOf(Engine.sent(earned.record, "review", 7)), calls)
        source = quiet
        desk.again(7)
        assertEquals(Place.Asking, desk.review(7))
        assertEquals(1, calls.size)
        reads.next()
        assertEquals(Engine.sent(quiet.record, "review", 7), calls.last())
        assertEquals(2, calls.size)
    }

    @Test
    fun aTapThatFindsNoListOpensNoReview() {
        source = quiet
        reply = "Floss was ticked."
        val desk = desk()
        desk.front()
        desk.open(7)
        assertEquals(reply, desk.review(7)!!.answer().text)
        for (missing in listOf(Listed.NoList, Listed.NotFound, Listed.Unreadable)) {
            source = missing
            desk.again(7)
            assertNull(desk.review(7))
            desk.open(28)
            assertNull(desk.review(28))
            assertEquals(missing, desk.listed)
        }
        assertEquals(1, calls.size)
    }

    @Test
    fun askAgainReadsTheListFirst() {
        val reads = Held()
        val desk = desk(reads = reads)
        desk.front()
        reads.next()
        assertEquals(1, calls.size)
        source = quiet
        desk.again(null)
        assertEquals(1, calls.size)
        reads.next()
        // Nothing is earned on the list as it is now, so nobody is asked.
        assertEquals(1, calls.size)
        assertEquals(Place.Empty, desk.line)
    }

    @Test
    fun aTalkIsAboutTheListReadWhenItWasSent() {
        source = quiet
        val reads = Held()
        val desk = desk(reads = reads)
        desk.front()
        reads.next()
        source = earned
        var sent = 0
        assertTrue(desk.ask("why?") { sent++ })
        assertTrue(desk.talking)
        assertFalse(desk.ask("wait"))
        assertTrue(desk.talk.isEmpty())
        assertTrue(calls.isEmpty())
        assertEquals(0, sent)
        reads.next()
        assertEquals(1, sent)
        assertFalse(desk.talking)
        assertEquals(Entry.Yours("why?"), desk.talk.first())
        assertEquals(Engine.sent(earned.record, "talk", message = "why?"), calls.first())
        // Today is in front, so the list that was found gets its line too.
        assertEquals(reply, desk.line.answer().text)
        assertTrue(Engine.sent(earned.record, "line") in calls)
    }

    @Test
    fun wordsWrittenForAListThatIsGoneAreNotSent() {
        source = quiet
        val reads = Held()
        val desk = desk(reads = reads)
        desk.front()
        reads.next()
        source = Listed.Unreadable
        var sent = 0
        assertTrue(desk.ask("why?") { sent++ })
        assertTrue(desk.talking)
        reads.next()
        assertFalse(desk.talking)
        assertTrue(desk.talk.isEmpty())
        assertEquals(0, sent)
        assertEquals(0, loads)
        assertEquals(Listed.Unreadable, desk.listed)
    }

    @Test
    fun aForgottenAnswerThatLandsLastDoesNotReplaceTheNewOne() {
        val main = Held()
        val desk = desk(main = main)
        reply = "Floss was left open."
        desk.front()
        main.next()
        desk.forget()
        reply = "Floss was left open on Wednesday and Thursday."
        desk.front()
        main.last()
        assertEquals(2, main.size)
        main.last()
        assertEquals(reply, desk.line.answer().text)
        main.next()
        assertEquals(reply, desk.line.answer().text)
        assertEquals(2, calls.size)
    }

    private val asked = mutableListOf<String>()

    private fun twoModels(first: () -> String) {
        available = listOf(
            Model("claude") { _, _ ->
                asked.add("claude")
                first()
            },
            Model("gpt") { _, _ ->
                asked.add("gpt")
                reply
            },
        )
    }

    @Test
    fun aModelThatFailsAfterTheAppLeftIsTheLastOneAsked() {
        twoModels { throw ModelException("down") }
        val asks = Held()
        val desk = desk(asks = asks)
        desk.front()
        desk.away()
        asks.next()
        assertEquals(listOf("claude"), asked)
        assertEquals("record", desk.line.answer().from)
        assertEquals("claude: down", desk.line.answer().why)
        // The mark was that ask's alone: the thread and the next ask are not called off.
        assertFalse(Thread.currentThread().isInterrupted)
        desk.again(null)
        asks.next()
        assertEquals(listOf("claude", "claude", "gpt"), asked)
        assertEquals("model", desk.line.answer().from)
        assertEquals("gpt", desk.line.answer().by)
    }

    @Test
    fun aServerAskStillRetriesAfterLeavingAndStaysBusyUntilItLands() {
        val messages = mutableListOf<String>()
        val server = requireNotNull(Server.at("https://example.invalid", Fetcher { _, _, body, _ ->
            val sent = JSONObject(body)
            assertEquals("claude", sent.getString("by"))
            messages.add(sent.getString("message"))
            Reply(200, JSONObject().put("text", if (messages.size == 1) "Floss was open on Monday." else reply).toString())
        }))
        available = server.models("made-up-token")
        val asks = Held()
        val main = Held()
        val desk = desk(asks = asks, main = main)
        desk.front()
        main.next()
        desk.away()
        assertTrue(desk.busy)
        asks.next()
        assertEquals(2, messages.size)
        assertTrue(messages.last().startsWith(messages.first()))
        assertTrue(desk.busy)
        main.next()
        assertFalse(desk.busy)
        assertEquals("claude", desk.line.answer().by)
        assertFalse(Thread.currentThread().isInterrupted)
    }

    // What the server answers next: a status, or the words.
    private fun viaServer(answer: () -> Reply) {
        available = requireNotNull(Server.at("https://example.invalid", Fetcher { _, _, _, _ -> answer() })).models("made-up-token")
    }

    @Test
    fun asksBecomingAvailableRetryOnlyTheLineHeldForPay() {
        var status = 402
        var requests = 0
        viaServer {
            requests++
            if (status == 200) Reply(200, JSONObject().put("text", reply).toString()) else Reply(status, "{}")
        }
        val desk = desk()
        desk.front()
        desk.open(7)
        desk.ask("Why?")
        assertEquals("server: pay", desk.line.answer().why)
        val review = desk.review(7)
        val talk = desk.talk.toList()
        assertEquals(3, requests)
        desk.paid(false)
        assertEquals(3, requests)
        status = 200
        desk.paid(true)
        assertEquals(4, requests)
        assertEquals("model", desk.line.answer().from)
        assertEquals(review, desk.review(7))
        assertEquals(talk, desk.talk)
        desk.paid(true)
        assertEquals(4, requests)
    }

    @Test
    fun asksBecomingAvailableKeepOtherFailuresAndModelAnswers() {
        for (status in listOf(200, 400, 401, 429, 500)) {
            var requests = 0
            viaServer {
                requests++
                Reply(status, JSONObject().put("text", reply).toString())
            }
            val desk = desk()
            desk.front()
            val before = desk.line
            desk.paid(true)
            assertEquals(before, desk.line)
            assertEquals(1, requests)
        }
    }

    @Test
    fun asksBecomingAvailableKeepAProvidersPayAndACombinedWhy() {
        for (server in listOf(false, true)) {
            var requests = 0
            available = if (server) {
                listOf(
                    Model("claude", server = true) { _, _ ->
                        requests++
                        throw ModelException("down")
                    },
                    Model("gpt", server = true) { _, _ ->
                        requests++
                        throw ModelException("pay", server = true)
                    },
                )
            } else {
                listOf(Model("claude") { _, _ ->
                    requests++
                    throw ModelException("pay")
                })
            }
            val desk = desk()
            desk.front()
            val before = desk.line
            desk.paid(true)
            assertEquals(before, desk.line)
            assertEquals(if (server) 2 else 1, requests)
        }
    }

    @Test
    fun aPayRecoveryReadsAgainAndKeepsTheOtherListInHand() {
        var status = 402
        var requests = 0
        viaServer {
            requests++
            Reply(status, JSONObject().put("text", reply).toString())
        }
        val reads = Held()
        val desk = desk(reads = reads)
        desk.front()
        reads.next()
        source = list("x".repeat(31) + "oooo")
        desk.front()
        status = 200
        reads.next()
        val kept = desk.line
        assertEquals("model", kept.answer().from)
        desk.paid(true)
        assertEquals(2, requests)
        reads.next()
        assertEquals(kept, desk.line)
        source = earned
        desk.front()
        reads.next()
        assertEquals(3, requests)
    }

    @Test
    fun paidOutUsesTheExistingSignInAgainStateAndKeepsAnswers() {
        val desk = desk()
        desk.front()
        val before = desk.line
        desk.paid(false, out = true)
        assertTrue(desk.signedOut)
        assertEquals(before, desk.line)
        desk.paid(true)
        assertTrue(desk.signedOut)
        desk.forget(account = true)
        assertFalse(desk.signedOut)
    }

    @Test
    fun theServersNoIsKnownUntilItAnswersAgain() {
        var status = 401
        viaServer { if (status == 200) Reply(200, JSONObject().put("text", reply).toString()) else Reply(status, "{}") }
        val desk = desk()
        assertFalse(desk.signedOut)
        desk.front()
        assertEquals("server: out", desk.line.answer().why)
        assertTrue(desk.signedOut)
        // Not getting through says nothing about the sign-in.
        status = 500
        desk.again(null)
        assertEquals("server: down", desk.line.answer().why)
        assertTrue(desk.signedOut)
        status = 200
        desk.again(null)
        assertEquals("model", desk.line.answer().from)
        assertFalse(desk.signedOut)
        // A talk hears it as well, and signing in again forgets it, though the talk still stands.
        status = 401
        assertTrue(desk.ask("Why?"))
        assertTrue(desk.signedOut)
        // A key or a model's name is not the sign-in.
        desk.forget()
        assertTrue(desk.signedOut)
        desk.forget(account = true)
        assertFalse(desk.signedOut)
        assertEquals(2, desk.talk.size)
    }

    @Test
    fun wordsThatFailTheCheckStillSayTheServerLetThisPhoneIn() {
        var status = 401
        viaServer { Reply(status, JSONObject().put("text", "Floss was ticked 99 times.").toString()) }
        val desk = desk()
        desk.front()
        assertTrue(desk.signedOut)
        status = 200
        desk.again(null)
        assertEquals("claude: check number", desk.line.answer().why)
        assertFalse(desk.signedOut)
    }

    @Test
    fun anAnswerWithAKeyOfOnesOwnSaysNothingOfTheSignIn() {
        viaServer { Reply(401, "{}") }
        val desk = desk()
        desk.front()
        assertTrue(desk.signedOut)
        available = listOf(Model("claude") { _, _ -> reply })
        desk.forget()
        desk.front()
        assertEquals("model", desk.line.answer().from)
        assertTrue(desk.signedOut)
        assertTrue(desk.ask("Why?"))
        assertEquals(2, desk.talk.size)
        assertTrue(desk.signedOut)
    }

    @Test
    fun aNoFromBeforeSigningInAgainIsNotAboutThisSignIn() {
        viaServer { Reply(401, "{}") }
        val main = Held()
        val desk = desk(main = main)
        desk.front()
        main.next()
        assertTrue(desk.ask("Why?"))
        // The talk's list lands first, so both answers are waiting when the sign-in changes.
        main.last()
        assertEquals(2, main.size)
        desk.forget(account = true)
        main.next()
        main.next()
        assertFalse(desk.signedOut)
        assertFalse(desk.busy)
    }

    @Test
    fun anAskFromBeforeASettingsChangeIsNotSentAfterIt() {
        val asks = Held()
        val desk = desk(asks = asks)
        var rests = 0
        desk.onRest = { rests++ }
        desk.front()
        desk.forget()
        assertEquals(1, rests)
        asks.next()
        assertEquals(0, loads)
        assertTrue(calls.isEmpty())
        assertEquals(2, rests)
        desk.front()
        asks.next()
        assertEquals(1, calls.size)
        assertEquals("model", desk.line.answer().from)
    }

    @Test
    fun aSettingsChangeDuringAnAskStopsTheSecondTryAndTheNextModel() {
        // A failed check is tried again, and a model that is down hands over. Neither for an ask from before the change.
        for (failure in listOf<() -> String>({ "Floss was ticked 99 times." }, { throw ModelException("down") })) {
            for (talks in listOf(false, true)) {
                val asked = mutableListOf<String>()
                lateinit var desk: Desk
                var change = false
                available = listOf("claude", "gpt").map { name ->
                    Model(name) { _, _ ->
                        asked.add(name)
                        if (change) {
                            desk.forget()
                        }
                        failure()
                    }
                }
                desk = desk()
                source = quiet
                desk.front()
                assertTrue(asked.isEmpty())
                source = if (talks) quiet else earned
                fun go() = if (talks) assertTrue(desk.ask("Why?")) else desk.front()
                go()
                assertTrue(asked.size > 1)
                asked.clear()
                desk.forget()
                change = true
                go()
                assertEquals(listOf("claude"), asked)
                assertFalse(desk.busy)
                assertFalse(Thread.currentThread().isInterrupted)
            }
        }
    }

    @Test
    fun aModelFailureThroughTheServerAfterLeavingDoesNotTryGpt() {
        val requested = mutableListOf<String>()
        val server = requireNotNull(Server.at("https://example.invalid", Fetcher { _, _, body, _ ->
            requested.add(JSONObject(body).getString("by"))
            Reply(200, """{"why":"down"}""")
        }))
        available = server.models("made-up-token")
        val asks = Held()
        val desk = desk(asks = asks)
        desk.front()
        desk.away()
        asks.next()
        assertEquals(listOf("claude"), requested)
        assertEquals("claude: down", desk.line.answer().why)
        assertFalse(desk.busy)
        assertFalse(Thread.currentThread().isInterrupted)
    }

    @Test
    fun leavingWhileTheListIsStillBeingReadCountsTheSame() {
        twoModels { throw ModelException("down") }
        val reads = Held()
        val desk = desk(reads = reads)
        desk.front()
        desk.away()
        reads.next()
        assertEquals("claude: down", desk.line.answer().why)
        desk.open(7)
        desk.away()
        reads.next()
        assertEquals("claude: down", desk.review(7)!!.answer().why)
        desk.again(null)
        desk.away()
        reads.next()
        assertTrue(desk.ask("why"))
        desk.away()
        reads.next()
        assertEquals("claude: down", (desk.talk.last() as Entry.Back).answer.why)
        assertEquals(List(4) { "claude" }, asked)
        assertFalse(Thread.currentThread().isInterrupted)
    }

    @Test
    fun aModelThatFailsWithTheAppInFrontHandsOverToTheNext() {
        twoModels { throw ModelException("down") }
        val asks = Held()
        val desk = desk(asks = asks)
        desk.away()
        desk.front()
        asks.next()
        assertEquals(listOf("claude", "gpt"), asked)
        assertEquals("gpt", desk.line.answer().by)
    }

    @Test
    fun anAnswerThatLandsAfterTheAppLeftIsKept() {
        twoModels { reply }
        val asks = Held()
        val desk = desk(asks = asks)
        desk.front()
        desk.away()
        asks.next()
        assertEquals(listOf("claude"), asked)
        assertEquals("claude", desk.line.answer().by)
        assertEquals(reply, desk.line.answer().text)
    }

    @Test
    fun aTalkLeftBehindAsksNobodyElseEither() {
        source = quiet
        twoModels { throw ModelException("timeout") }
        val asks = Held()
        val desk = desk(asks = asks)
        desk.front()
        assertTrue(desk.ask("why?"))
        desk.away()
        asks.next()
        assertEquals(listOf("claude"), asked)
        val back = (desk.talk.last() as Entry.Back).answer
        assertNull(back.text)
        assertEquals("claude: timeout", back.why)
        assertFalse(desk.talking)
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
        var change = true
        available = listOf(Model("claude") { _, message ->
            calls.add(message)
            // The keys change while the first answer is on its way.
            if (change) {
                change = false
                desk.forget()
            }
            reply
        })
        desk.front()
        assertFalse(desk.ask("  "))
        assertFalse(desk.ask("\uFEFF\u00a0"))
        assertTrue(desk.ask(" \uFEFFwhy? \n"))
        assertTrue(desk.talking)
        assertFalse(desk.ask("wait"))
        assertEquals(listOf(Entry.Yours("why?")), desk.talk)
        asks.next()
        assertFalse(change)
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
    fun aTalkFromBeforeASettingsChangeIsNotSentAfterIt() {
        val asks = Held()
        val desk = desk(asks = asks)
        source = quiet
        desk.front()
        assertTrue(desk.ask("Why?"))
        desk.forget()
        asks.next()
        assertTrue(calls.isEmpty())
        assertEquals("claude: timeout", (desk.talk.last() as Entry.Back).answer.why)
        assertFalse(desk.busy)
        assertFalse(Thread.currentThread().isInterrupted)
    }

    @Test
    fun aTalkGoesByTheSettingsOfItsTap() {
        val reads = Held()
        val desk = desk(reads = reads)
        source = quiet
        desk.front()
        reads.next()
        assertTrue(desk.ask("Why?"))
        // The key goes while the list is still being read.
        desk.forget()
        reads.next()
        assertTrue(calls.isEmpty())
        assertEquals("claude: timeout", (desk.talk.last() as Entry.Back).answer.why)
        assertFalse(desk.busy)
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
