package com.clupai.force.engine.core

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class EngineTest {
    private val today = "2026-12-25"
    private val two = "x".repeat(32) + "ooo"
    private val all = "x".repeat(35)
    private val record = Record(today, listOf(EngineHabit("a", "Floss", two)))
    private val quiet = Record(today, listOf(EngineHabit("a", "Floss", all)))
    private val finding = requireNotNull(Findings.pick(record))
    private val valid = "Floss was left open on Wednesday and Thursday."
    private val monday = "Floss was left open on Monday."

    private data class Call(val system: String, val user: String)

    private class Fake(vararg replies: Any, name: String = "claude") {
        val calls = mutableListOf<Call>()
        val model = Model(name) { system, user ->
            calls.add(Call(system, user))
            if (calls.size > replies.size) {
                throw AssertionError("Unexpected call to $name")
            }
            val reply = replies[calls.lastIndex]
            if (reply is Exception) {
                throw reply
            }
            reply as String
        }
    }

    @Test
    fun lineStaysSilentWhenNothingIsEarned() {
        val fake = Fake()
        assertEquals(Answer(null, null, null, null, "nothing"), Engine.line(quiet, listOf(fake.model)))
        assertTrue(fake.calls.isEmpty())
    }

    @Test
    fun lineSendsFactsAndReturnsCheckedWords() {
        val fake = Fake(valid)
        val answer = Engine.line(record, listOf(fake.model))
        assertEquals(Answer(valid, "model", "claude", "two:a:$today", null), answer)
        assertEquals(Prompt.rules, fake.calls.single().system)
        assertTrue(fake.calls.single().user.contains(Findings.lineFacts(record, finding)))
    }

    @Test
    fun lineTrimsTheShownReply() {
        val fake = Fake("\uFEFF  $valid  \u00A0")
        assertEquals(valid, Engine.line(record, listOf(fake.model)).text)
    }

    @Test
    fun lineRetriesOnceWithTheFirstReply() {
        val fake = Fake(monday, valid)
        val answer = Engine.line(record, listOf(fake.model))
        assertEquals(2, fake.calls.size)
        val retry = fake.calls[1].user
        assertTrue(retry.startsWith(fake.calls[0].user))
        assertTrue(retry.contains(monday))
        assertTrue(retry.contains("it names Monday, which is not in the facts. Write it again."))
        assertEquals(valid, answer.text)
        assertEquals("model", answer.from)
    }

    @Test
    fun lineUsesItsRecordSentenceAfterTwoFailedChecksAndStops() {
        val first = Fake(monday, "Floss was left open on 99 December.")
        val next = Fake(name = "gpt")
        val answer = Engine.line(record, listOf(first.model, next.model))
        assertEquals(Fallback.line(record, finding), answer.text)
        assertEquals("record", answer.from)
        assertNull(answer.by)
        assertEquals("claude: check number", answer.why)
        assertEquals(2, first.calls.size)
        assertTrue(next.calls.isEmpty())
    }

    @Test
    fun lineTriesTheNextModelAfterAProviderFailureOnEitherTry() {
        for (first in listOf(Fake(ModelException("limit")), Fake(monday, ModelException("timeout")))) {
            val next = Fake(valid, name = "gpt")
            val answer = Engine.line(record, listOf(first.model, next.model))
            assertEquals("model", answer.from)
            assertEquals("gpt", answer.by)
            assertNull(answer.why)
            assertEquals(first.calls.first(), next.calls.single())
        }
    }

    @Test
    fun anAskThatWasCalledOffAsksNobodyElse() {
        val first = Model("claude") { _, _ ->
            Thread.currentThread().interrupt()
            throw ModelException("timeout")
        }
        val next = Fake(valid, name = "gpt")
        try {
            val answer = Engine.line(record, listOf(first, next.model))
            assertEquals("record", answer.from)
            assertEquals("claude: timeout", answer.why)
            assertTrue(next.calls.isEmpty())
        } finally {
            Thread.interrupted()
        }
    }

    @Test
    fun lineReportsProviderFailuresWithoutLeakingErrorText() {
        val first = Fake(ModelException("auth"))
        val next = Fake(ModelException("limit"), name = "gpt")
        assertEquals("claude: auth, gpt: limit", Engine.line(record, listOf(first.model, next.model)).why)
        val secret = "made-up-secret"
        val bad = Fake(IllegalArgumentException(secret))
        val answer = Engine.line(record, listOf(bad.model))
        assertEquals("claude: bad", answer.why)
        assertFalse(answer.toString().contains(secret))
    }

    @Test
    fun lineMapsAnUnknownProviderReasonToBad() {
        val fake = Fake(ModelException("mystery"))
        assertEquals("claude: bad", Engine.line(record, listOf(fake.model)).why)
    }

    @Test
    fun aServerFailureStopsEveryAskWithoutNamingTheModel() {
        for (word in listOf("out", "day", "pay", "down", "timeout", "bad", "auth", "private input")) {
            for (ask in listOf("line", "review", "talk")) {
                val first = Fake(ModelException(word, server = true))
                val next = Fake(valid, name = "gpt")
                val models = listOf(first.model, next.model)
                val answer = when (ask) {
                    "line" -> Engine.line(record, models)
                    "review" -> Engine.review(record, 7, models)
                    else -> Engine.talk(record, "why", emptyList(), models)
                }
                val why = if (word == "auth" || word == "private input") "bad" else word
                assertEquals("server: $why", answer.why)
                assertEquals(1, first.calls.size)
                assertTrue(next.calls.isEmpty())
                assertFalse(answer.toString().contains("private input"))
            }
        }
    }

    @Test
    fun aServerFailureKeepsTheEarlierModelsNote() {
        val first = Fake(ModelException("timeout"))
        val next = Fake(ModelException("day", server = true), name = "gpt")
        val third = Fake(valid, name = "unused")
        val answer = Engine.line(record, listOf(first.model, next.model, third.model))
        assertEquals("claude: timeout, server: day", answer.why)
        assertTrue(third.calls.isEmpty())
    }

    @Test
    fun aServerFailureOnTheSecondTryStillEndsTheAsk() {
        val first = Fake(monday, ModelException("out", server = true))
        val next = Fake(valid, name = "gpt")
        assertEquals("server: out", Engine.line(record, listOf(first.model, next.model)).why)
        assertEquals(2, first.calls.size)
        assertTrue(next.calls.isEmpty())
    }

    @Test
    fun lineWithNoModelsReportsNoKey() {
        val answer = Engine.line(record, emptyList())
        assertEquals("record", answer.from)
        assertEquals("no key", answer.why)
    }

    @Test
    fun reviewStaysSilentWithOneMark() {
        val one = Record(today, listOf(EngineHabit("a", "Floss", "o")))
        val fake = Fake()
        val answer = Engine.review(one, 7, listOf(fake.model))
        assertEquals(Answer(null, null, null, "review:7:$today", "nothing"), answer)
        assertTrue(fake.calls.isEmpty())
    }

    @Test
    fun reviewSendsItsFactsAndReturnsCheckedWords() {
        val fake = Fake(valid)
        val answer = Engine.review(record, 28, listOf(fake.model))
        assertEquals("model", answer.from)
        assertEquals("review:28:$today", answer.key)
        assertTrue(fake.calls.single().user.contains(requireNotNull(Findings.reviewFacts(record, 28))))
    }

    @Test
    fun reviewUsesTheRecordSentenceAfterTwoFailedChecks() {
        val fake = Fake("Floss was open on Monday.", "Floss was open on Tuesday.")
        val answer = Engine.review(record, 7, listOf(fake.model))
        assertEquals(Fallback.review(record, 7), answer.text)
        assertEquals("record", answer.from)
    }

    @Test
    fun reviewAcceptsAHabitNameContainingANumber() {
        val named = Record(today, listOf(EngineHabit("b", "Read 20 pages", two)))
        val fake = Fake("Read 20 pages was left open on Wednesday and Thursday.")
        assertEquals("model", Engine.review(named, 28, listOf(fake.model)).from)
    }

    @Test
    fun reviewDoesNotTakeANumberOrADayFromAHabitName() {
        val named = Record(today, listOf(EngineHabit("a", "Monday yoga", two), EngineHabit("b", "Read 20 pages", all)))
        val invented = "Monday yoga was left open on Monday, 20 times."
        val fake = Fake(invented, invented)
        val answer = Engine.review(named, 7, listOf(fake.model))
        assertEquals("record", answer.from)
        assertEquals("claude: check number", answer.why)
        val whole = Fake("Monday yoga was left open on Wednesday and Thursday. Read 20 pages was ticked on all 7 days.")
        assertEquals("model", Engine.review(named, 7, listOf(whole.model)).from)
    }

    @Test
    fun reviewCountsFromTheDayTheHabitsDaysWereChanged() {
        val gym = EngineHabit("a", "Gym", "x".repeat(27) + "x--x-xoo", since = "2026-12-23")
        val changed = Record(today, listOf(gym))
        val facts = requireNotNull(Findings.reviewFacts(changed, 7))
        val row = "Gym, since its days were changed on Wednesday 23 December: on the list 2 days, " +
            "ticked 1, left open 1: Thursday 24 December (yesterday)."
        assertTrue(facts.contains(row))
        val old = "Gym was ticked on Monday 21 December."
        val before = Fake(old, old)
        assertEquals("claude: check number", Engine.review(changed, 7, listOf(before.model)).why)
        val since = Fake("Since Wednesday 23 December Gym was ticked 1 day and left open on Thursday.")
        assertEquals("model", Engine.review(changed, 7, listOf(since.model)).from)
        assertTrue(since.calls.single().user.contains(facts))
    }

    @Test
    fun aHabitTakenOffTheListIsInReviewsAndTalkButEarnsNoLine() {
        val habits = listOf(
            EngineHabit("a", "Gym", "x".repeat(34) + "o"),
            EngineHabit("b", "Floss", "x".repeat(27) + "xxoxo---", ended = "2026-12-23"),
            EngineHabit("c", "Read", two, ended = today),
        )
        val gone = Record(today, habits)
        val facts = requireNotNull(Findings.reviewFacts(gone, 7))
        val row = "Floss, taken off the list on Wednesday 23 December: on the list 5 days, ticked 3, " +
            "left open 2: Sunday 20 December and Tuesday 22 December."
        assertTrue(facts.contains(row))
        assertTrue(facts.contains("Read, taken off the list today: on the list 7 days, ticked 5, left open 2: "))
        val fake = Fake("Floss was ticked on 3 of its 5 days before it came off the list on Wednesday 23 December.")
        assertEquals("model", Engine.review(gone, 7, listOf(fake.model)).from)
        assertTrue(fake.calls.single().user.contains(facts))
        val unused = Fake()
        assertEquals("nothing", Engine.line(gone, listOf(unused.model)).why)
        assertTrue(unused.calls.isEmpty())
        assertTrue(Findings.talkFacts(gone).endsWith("\nToday so far: Gym open."))
        assertTrue(Prompt.rules.contains("taken off the list"))
    }

    @Test
    fun aHabitTheFactsDoNotNameLendsItsNameToNothing() {
        val habits = listOf(
            EngineHabit("a", "Gym", "x".repeat(32) + "oxo"),
            EngineHabit("b", "Monday", "x".repeat(10) + "-".repeat(25), ended = "2026-12-01"),
        )
        val old = Record(today, habits)
        val reply = "Gym was left open on Monday."
        val week = Fake(reply, reply)
        assertEquals("claude: check day", Engine.review(old, 7, listOf(week.model)).why)
        val month = Fake("Monday was ticked on all 4 of its days.")
        assertEquals("model", Engine.review(old, 28, listOf(month.model)).from)
        val todayOnly = listOf(
            EngineHabit("a", "Gym", "x".repeat(34) + "o"),
            EngineHabit("b", "Monday", "-".repeat(34) + "o"),
        )
        val asked = Fake("Monday is open today.")
        val talk = Engine.talk(Record(today, todayOnly), "what is left?", emptyList(), listOf(asked.model))
        assertEquals("model", talk.from)
    }

    @Test
    fun talkTakesATimeOfDayOnlyFromThePerson() {
        val named = Record(today, listOf(EngineHabit("a", "Morning run", two)))
        val words = "Morning run was left open on Wednesday and Thursday, both in the morning."
        val fromName = Fake(words, words)
        val refused = Engine.talk(named, "why is Morning run open", emptyList(), listOf(fromName.model))
        assertNull(refused.text)
        assertEquals("claude: check day", refused.why)
        val fromThem = Fake(words)
        val question = "I run in the morning, why is Morning run open"
        assertEquals("model", Engine.talk(named, question, emptyList(), listOf(fromThem.model)).from)
    }

    @Test
    fun talkStaysSilentForAnEmptyMessage() {
        val fake = Fake()
        val answer = Engine.talk(record, "   ", emptyList(), listOf(fake.model))
        assertEquals(Answer(null, null, null, "talk:$today", "nothing"), answer)
        assertTrue(fake.calls.isEmpty())
    }

    @Test
    fun talkWithNoModelsReportsNoKey() {
        val answer = Engine.talk(record, "why", emptyList(), emptyList())
        assertEquals(Answer(null, null, null, "talk:$today", "no key"), answer)
    }

    @Test
    fun talkAcceptsThePersonsNumbersAndDays() {
        val words = "You wrote 40 minutes on Monday. Floss was open on Wednesday and Thursday."
        val fake = Fake(words)
        val answer = Engine.talk(record, "I did 40 minutes on Monday, why is Floss open", emptyList(), listOf(fake.model))
        assertEquals(words, answer.text)
        assertEquals("model", answer.from)
    }

    @Test
    fun talkAcceptsNumbersFromEarlierMessagesByThePersonOnly() {
        val you = Fake("You wrote 40 minutes. Floss was open on Wednesday and Thursday.")
        val question = "why is Floss open"
        val earlier = listOf(Turn("you", "I did 40 minutes."))
        assertEquals("model", Engine.talk(record, question, earlier, listOf(you.model)).from)
        val force = Fake("You did 40 minutes. Floss was open on Wednesday and Thursday.", valid)
        val answer = Engine.talk(record, question, listOf(Turn("force", "You did 40 minutes.")), listOf(force.model))
        assertEquals("model", answer.from)
        assertEquals(2, force.calls.size)
    }

    @Test
    fun aLongTalkLeavesOutItsOldestWords() {
        val words = "You wrote 40 minutes. Floss was open on Wednesday and Thursday."
        val said = listOf(Turn("you", "I did 40 minutes."), Turn("force", "Noted."), Turn("you", "x".repeat(15000)))
        assertEquals("model", Engine.talk(record, "why", said, listOf(Fake(words).model)).from)
        val longer = said.dropLast(1) + Turn("you", "x".repeat(16000))
        val left = Fake(words, words)
        assertEquals("claude: check number", Engine.talk(record, "why", longer, listOf(left.model)).why)
        val user = left.calls.first().user
        assertEquals(Prompt.talkAsk(Findings.talkFacts(record), emptyList(), "why"), user)
        assertEquals(user, Engine.sent(record, "talk", message = "why", said = longer))
    }

    @Test
    fun talkRejectsANumberInventedTwice() {
        val words = "You did 40 minutes. Floss was open on Wednesday and Thursday."
        val fake = Fake(words, words)
        val answer = Engine.talk(record, "why is Floss open", emptyList(), listOf(fake.model))
        assertNull(answer.text)
        assertNull(answer.from)
        assertEquals("claude: check number", answer.why)
    }

    @Test
    fun talkSendsPriorTurnsAndTheNewMessageTogether() {
        val fake = Fake(valid)
        val turns = listOf(Turn("you", "I did 40 minutes."), Turn("force", "Noted."))
        Engine.talk(record, "why is Floss open", turns, listOf(fake.model))
        val user = fake.calls.single().user
        assertTrue(user.contains("Said so far:\nThey wrote: I did 40 minutes.\nForce answered: Noted.\n\n"))
        assertTrue(user.contains("They now wrote:\nwhy is Floss open"))
    }

    @Test
    fun talkPermitsAdviceWhileLineRejectsIt() {
        val advice = "Floss was open on Wednesday and Thursday. You should tie it to brushing."
        val talk = Engine.talk(record, "what can I try", emptyList(), listOf(Fake(advice).model))
        assertEquals("model", talk.from)
        assertEquals("record", Engine.line(record, listOf(Fake(advice, advice).model)).from)
    }

    @Test
    fun sentReturnsEachMessageOrNullWhenItIsNotEarned() {
        assertEquals(Prompt.lineAsk(finding, Findings.lineFacts(record, finding)), Engine.sent(record, "line"))
        assertNull(Engine.sent(quiet, "line"))
        val facts = requireNotNull(Findings.reviewFacts(record, 7))
        assertEquals(Prompt.reviewAsk(facts), Engine.sent(record, "review", 7))
        assertNull(Engine.sent(Record(today, emptyList()), "review"))
        val talk = Prompt.talkAsk(Findings.talkFacts(record), emptyList(), "why")
        assertEquals(talk, Engine.sent(record, "talk", message = "why"))
        assertNull(Engine.sent(record, "talk", message = " "))
    }
}
