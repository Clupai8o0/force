package com.clupai.force.engine

import com.clupai.force.engine.core.Fetcher
import com.clupai.force.engine.core.Reply
import com.clupai.force.engine.core.Server
import java.io.File
import java.io.IOException
import java.util.concurrent.Executor
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder

class AccountPaidTest {
    @get:Rule
    val temp = TemporaryFolder()

    private class Held : Executor {
        private val tasks = ArrayDeque<Runnable>()
        val size get() = tasks.size
        override fun execute(command: Runnable) {
            tasks.addLast(command)
        }
        fun next() {
            tasks.removeFirst().run()
        }
        fun last() {
            tasks.removeLast().run()
        }
    }

    private object Plain : Locker {
        override fun lock(plain: ByteArray): ByteArray = plain
        override fun open(locked: ByteArray): ByteArray = locked
        override fun renew() = Unit
    }

    private val keys by lazy { Keys(File(temp.root, "keys"), Plain) }
    private val work = Held()
    private val main = Held()
    private val calls = mutableListOf<String>()
    private var response: () -> Reply = { Reply(200, """{"free":true}""") }
    private val server = requireNotNull(Server.at("https://example.invalid", Fetcher { url, _, body, _ ->
        val path = url.substringAfterLast('/')
        calls.add(path)
        if (path == "paid") {
            assertEquals(0, JSONObject(body).length())
        }
        response()
    }))
    private val heard = mutableListOf<Pair<Server.Paid?, Boolean>>()
    private val account by lazy {
        Account(server, keys, work, main) {}.apply { onPaid = { answer, out -> heard.add(answer to out) } }
    }

    private fun signedIn() {
        assertTrue(keys.save("server https%3A%2F%2Fexample.invalid", "made-up-token-AAAAAAAAAAAAAAAAAAAAAAAAAAAAA"))
    }

    @Test
    fun settingsAsksOnItsWorkerEachOpeningAndShowsOnlyOnMain() {
        signedIn()
        account.opened()
        account.opened()
        assertTrue(calls.isEmpty())
        assertEquals(1, work.size)
        work.next()
        assertNull(account.standing)
        assertEquals(listOf("paid"), calls)
        main.next()
        assertEquals(Server.Paid(true), account.standing)
        account.left()
        assertNull(account.standing)
        account.opened()
        work.next()
        main.next()
        assertEquals(listOf("paid", "paid"), calls)
    }

    @Test
    fun settingsWithNoSignInAsksNothing() {
        account.opened()
        account.paid()
        assertEquals(0, work.size)
        assertEquals(0, main.size)
        assertNull(account.standing)
    }

    @Test
    fun leavingBeforeOrAfterTheRequestDiscardsItsAnswer() {
        signedIn()
        account.opened()
        account.left()
        work.next()
        assertTrue(calls.isEmpty())
        account.opened()
        work.next()
        account.left()
        main.next()
        assertNull(account.standing)
        assertFalse(account.paidFailed)
        assertTrue(heard.isEmpty())
    }

    @Test
    fun anAnswerFromThePreviousOpeningCannotReplaceThisOne() {
        signedIn()
        account.opened()
        work.next()
        account.left()
        account.opened()
        response = { Reply(500, "") }
        work.next()
        main.next()
        assertNull(account.standing)
        assertTrue(heard.isEmpty())
        main.next()
        assertTrue(account.paidFailed)
        assertEquals(1, heard.size)
    }

    @Test
    fun failuresOfferAnotherTryAndOutKeepsTheTokenForSignInAgain() {
        signedIn()
        account.opened()
        for (answer in listOf({ Reply(500, "") }, { Reply(429, "") }, { Reply(200, "{}") }, { throw IOException() })) {
            response = answer
            work.next()
            main.next()
            assertTrue(account.paidFailed)
            assertNull(account.standing)
            assertTrue(account.signedIn)
            account.paid()
        }
        response = { Reply(401, "") }
        work.next()
        main.next()
        assertFalse(account.paidFailed)
        assertTrue(account.signedIn)
        assertEquals(null to true, heard.last())
        account.paid()
        response = { Reply(200, """{"free":true}""") }
        work.next()
        main.next()
        assertEquals(Server.Paid(true), account.standing)
        assertFalse(account.paidFailed)
    }

    @Test
    fun aNewSignInInvalidatesAnOlderStandingAndAsksAgain() {
        signedIn()
        account.opened()
        work.next()
        val door = account.door()
        door.agree()
        door.send("someone@example.invalid")
        work.next()
        main.last()
        door.enter("123456")
        response = { Reply(200, """{"token":"new-token-AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA"}""") }
        work.next()
        // The old answer lands after a new token is saved, before the screen hears about it.
        assertEquals(listOf("paid", "code", "session"), calls)
        main.next()
        assertNull(account.standing)
        assertTrue(heard.isEmpty())
        main.next()
        main.next()
        response = { Reply(200, """{"free":true}""") }
        work.next()
        work.next()
        main.next()
        assertEquals(listOf("paid", "code", "session", "leave", "paid"), calls)
        assertEquals(Server.Paid(true), account.standing)
        assertEquals(1, heard.size)
    }

    @Test
    fun aReplyThatLandsAfterSignOutCannotShowTheOldStanding() {
        signedIn()
        account.opened()
        work.next()
        account.end(deleting = false)
        work.next()
        main.next()
        main.next()
        assertNull(account.standing)
        assertFalse(account.signedIn)
        assertTrue(heard.isEmpty())
    }

    @Test
    fun settingsUsesTheAfterSignInRequestAlreadyUnderWay() {
        val door = account.door()
        door.agree()
        door.send("someone@example.invalid")
        work.next()
        main.next()
        door.enter("123456")
        response = { Reply(200, """{"token":"new-token-AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA"}""") }
        work.next()
        main.next()
        main.next()
        account.opened()
        assertEquals(1, work.size)
        response = { Reply(200, """{"free":true}""") }
        work.next()
        main.next()
        assertEquals(listOf("code", "session", "paid"), calls)
        assertEquals(Server.Paid(true), account.standing)
    }
}
