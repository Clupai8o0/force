package com.clupai.force.engine

import com.clupai.force.engine.core.Fetcher
import com.clupai.force.engine.core.Reply
import com.clupai.force.engine.core.Server
import java.io.IOException
import java.net.SocketTimeoutException
import java.util.concurrent.CountDownLatch
import java.util.concurrent.Executor
import java.util.concurrent.TimeUnit
import kotlin.concurrent.thread
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

private const val TOKEN = "made-up-token-AAAAAAAAAAAAAAAAAAAAAAAAAAAAA"

class DoorTest {
    private val now = Executor { it.run() }

    private class Held : Executor {
        private val work = ArrayDeque<Runnable>()
        val size get() = work.size

        @Synchronized
        override fun execute(command: Runnable) {
            work.addLast(command)
        }

        fun next() {
            work.removeFirst().run()
        }
    }

    private data class Call(val path: String, val body: JSONObject)
    private val calls = mutableListOf<Call>()
    private var reply = Reply(200, "{}")
    private var thrown: Exception? = null
    private val tokens = mutableListOf<String>()
    private var save = true
    private val server = requireNotNull(Server.at("https://example.invalid", Fetcher { url, _, body, _ ->
        calls.add(Call(url.substringAfterLast('/'), JSONObject(body)))
        thrown?.let { throw it }
        reply
    }))

    private fun door(work: Executor = now, main: Executor = now, saveToken: (String) -> Boolean = {
        tokens.add(it)
        save
    }) = Door(server, saveToken, work, main)

    private fun Door.ready() {
        agree()
        send("someone@example.invalid")
        assertEquals(Door.Step.CODE, step)
    }

    @Test
    fun nothingLeavesUntilAgreeAndOnlyTheRightStepCanAct() {
        val door = door()
        assertEquals(Door.Step.TERMS, door.step)
        assertFalse(door.busy)
        assertNull(door.problem)
        assertEquals("", door.mail)
        door.send("someone@example.invalid")
        door.another()
        door.back()
        door.enter("123456")
        assertTrue(calls.isEmpty())
        door.agree()
        assertEquals(Door.Step.MAIL, door.step)
        door.agree()
        door.another()
        door.back()
        door.enter("123456")
        door.send(" \uFEFF\n")
        assertTrue(calls.isEmpty())
        door.send(" someone@example.invalid ")
        assertEquals(Door.Step.CODE, door.step)
        assertEquals("someone@example.invalid", door.mail)
        assertEquals("code", calls.single().path)
        assertEquals("someone@example.invalid", calls.single().body.getString("mail"))
        door.send("other@example.invalid")
        door.enter(" \n ")
        assertEquals(1, calls.size)
    }

    @Test
    fun anotherCodeAndAnotherAddressKeepTheAddress() {
        val door = door()
        door.ready()
        door.another()
        assertEquals(listOf("code", "code"), calls.map { it.path })
        assertEquals(Door.Step.CODE, door.step)
        door.back()
        assertEquals(Door.Step.MAIL, door.step)
        assertEquals("someone@example.invalid", door.mail)
        door.send("other@example.invalid")
        assertEquals("other@example.invalid", door.mail)
        assertEquals("other@example.invalid", calls.last().body.getString("mail"))
    }

    @Test
    fun theTokenIsSavedOffTheMainExecutorAndOnlyThenIsItDone() {
        val work = Held()
        val main = Held()
        var saving = false
        val door = door(work, main) { token ->
            saving = true
            tokens.add(token)
            true
        }
        val changes = mutableListOf<Door.Step>()
        door.onChange = { changes.add(door.step) }
        door.agree()
        door.send("someone@example.invalid")
        assertTrue(door.busy)
        assertTrue(calls.isEmpty())
        door.agree()
        door.send("other@example.invalid")
        door.another()
        door.back()
        door.enter("123456")
        assertEquals(1, work.size)
        work.next()
        assertEquals(Door.Step.MAIL, door.step)
        main.next()
        assertEquals(Door.Step.CODE, door.step)
        reply = Reply(200, """{"token":"$TOKEN"}""")
        door.enter(" \n12 3 456 \t")
        assertFalse(saving)
        assertTrue(door.busy)
        door.enter("000000")
        door.back()
        door.another()
        assertEquals(1, work.size)
        work.next()
        assertTrue(saving)
        assertEquals(Door.Step.CODE, door.step)
        assertEquals("123456", calls.last().body.getString("code"))
        assertEquals(2, calls.last().body.getInt("terms"))
        main.next()
        assertEquals(Door.Step.DONE, door.step)
        assertFalse(door.busy)
        assertNull(door.problem)
        assertEquals(listOf(TOKEN), tokens)
        assertEquals(listOf(Door.Step.MAIL, Door.Step.MAIL, Door.Step.CODE, Door.Step.CODE, Door.Step.DONE), changes)
        val count = calls.size
        door.agree()
        door.send("other@example.invalid")
        door.another()
        door.back()
        door.enter("123456")
        assertEquals(count, calls.size)
    }

    @Test
    fun leavingTheScreenDoesNotCancelSavingASignIn() {
        val work = Held()
        val main = Held()
        val door = door(work, main)
        door.agree()
        door.send("someone@example.invalid")
        work.next()
        main.next()
        reply = Reply(200, """{"token":"$TOKEN"}""")
        door.enter("123456")
        door.onChange = {}
        work.next()
        assertEquals(listOf(TOKEN), tokens)
        main.next()
        assertEquals(Door.Step.DONE, door.step)
        assertEquals(Door.Step.TERMS, door().step)
    }

    @Test
    fun everyCodeStatusMapsToAFixedProblem() {
        for ((status, expected) in mapOf(400 to Door.Problem.ADDRESS, 429 to Door.Problem.WAIT, 401 to Door.Problem.DOWN, 426 to Door.Problem.DOWN, 302 to Door.Problem.DOWN, 500 to Door.Problem.DOWN)) {
            reply = Reply(status, "private input")
            val door = door()
            door.agree()
            door.send("someone@example.invalid")
            assertEquals(expected, door.problem)
            assertEquals(Door.Step.MAIL, door.step)
            assertFalse(door.busy)
        }
    }

    @Test
    fun everySessionStatusMapsToAFixedProblemAndCanBeTriedAgain() {
        for ((status, expected) in mapOf(400 to Door.Problem.ADDRESS, 401 to Door.Problem.CODE, 426 to Door.Problem.OLD, 429 to Door.Problem.WAIT, 302 to Door.Problem.DOWN, 500 to Door.Problem.DOWN)) {
            reply = Reply(200, "{}")
            val door = door()
            door.ready()
            reply = Reply(status, "private input")
            door.enter("123456")
            assertEquals(expected, door.problem)
            assertEquals(Door.Step.CODE, door.step)
            assertFalse(door.busy)
            door.back()
            assertNull(door.problem)
            reply = Reply(200, "{}")
            door.send("someone@example.invalid")
            assertEquals(Door.Step.CODE, door.step)
        }
    }

    @Test
    fun badBodiesAndNetworkFaultsDoNotQuoteAnythingTyped() {
        for (error in listOf(null, IOException("private input"), SocketTimeoutException("private input"))) {
            thrown = null
            reply = Reply(200, "{}")
            val door = door()
            door.ready()
            thrown = error
            reply = Reply(200, "private input")
            door.enter("123456")
            assertEquals(Door.Problem.DOWN, door.problem)
            assertEquals(Door.Step.CODE, door.step)
            assertTrue(tokens.isEmpty())
        }
    }

    @Test
    fun aFailedSaveLeavesTheTokenBestEffort() {
        for (failsByThrowing in listOf(false, true)) {
            reply = Reply(200, "{}")
            val door = door(saveToken = {
                if (failsByThrowing) {
                    throw IOException("private input")
                }
                false
            })
            door.ready()
            reply = Reply(200, """{"token":"$TOKEN"}""")
            door.enter("123456")
            assertEquals(Door.Problem.SAVE, door.problem)
            assertEquals(Door.Step.CODE, door.step)
            assertFalse(door.busy)
            assertEquals("leave", calls.last().path)
        }
    }

    @Test
    fun aFailedLeaveAfterAFailedSaveStillSaysSave() {
        val door = door(saveToken = {
            thrown = IOException("private input")
            false
        })
        door.ready()
        reply = Reply(200, """{"token":"$TOKEN"}""")
        door.enter("123456")
        assertEquals(Door.Problem.SAVE, door.problem)
        assertEquals("leave", calls.last().path)
    }

    @Test(timeout = 10000)
    fun twoTapsAtOnceSendOnce() {
        val work = Held()
        val door = door(work)
        door.agree()
        val ready = CountDownLatch(2)
        val start = CountDownLatch(1)
        val taps = List(2) {
            thread {
                ready.countDown()
                check(start.await(3, TimeUnit.SECONDS))
                door.send("someone@example.invalid")
            }
        }
        assertTrue(ready.await(3, TimeUnit.SECONDS))
        start.countDown()
        taps.forEach { it.join(3000) }
        assertTrue(taps.none { it.isAlive })
        assertEquals(1, work.size)
        work.next()
        assertEquals(1, calls.size)
    }

    @Test(timeout = 10000)
    fun twoSignInTapsAtOnceSaveOnce() {
        val work = Held()
        val door = door(work)
        door.agree()
        door.send("someone@example.invalid")
        work.next()
        reply = Reply(200, """{"token":"$TOKEN"}""")
        val ready = CountDownLatch(2)
        val start = CountDownLatch(1)
        val taps = List(2) {
            thread {
                ready.countDown()
                check(start.await(3, TimeUnit.SECONDS))
                door.enter("123456")
            }
        }
        assertTrue(ready.await(3, TimeUnit.SECONDS))
        start.countDown()
        taps.forEach { it.join(3000) }
        assertTrue(taps.none { it.isAlive })
        assertEquals(1, work.size)
        work.next()
        assertEquals(listOf("code", "session"), calls.map { it.path })
        assertEquals(listOf(TOKEN), tokens)
    }
}
