package com.clupai.force.engine

import com.clupai.force.engine.core.Engine
import com.clupai.force.engine.core.Fetcher
import com.clupai.force.engine.core.ModelException
import com.clupai.force.engine.core.Record
import com.clupai.force.engine.core.Reply
import com.clupai.force.engine.core.Server
import java.io.File
import java.io.IOException
import java.util.concurrent.Executor
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder

class AccountTest {
    @get:Rule
    val temp = TemporaryFolder()

    private val now = Executor { it.run() }

    private class Held : Executor {
        private val work = ArrayDeque<Runnable>()

        override fun execute(command: Runnable) {
            work.addLast(command)
        }

        fun next() {
            work.removeFirst().run()
        }
    }

    private object Plain : Locker {
        override fun lock(plain: ByteArray): ByteArray? = plain
        override fun open(locked: ByteArray): ByteArray? = locked
        override fun renew() = Unit
    }

    private val keys by lazy { Keys(File(temp.root, "keys"), Plain) }
    private val calls = mutableListOf<Pair<String, String?>>()
    private var reply: () -> Reply = { Reply(200, "{}") }
    private val server = server("https://example.invalid")
    private val landings = mutableListOf<Boolean>()

    private fun server(address: String) = requireNotNull(Server.at(address, Fetcher { url, headers, _, _ ->
        calls.add(url.substringAfterLast('/') to headers["authorization"])
        reply()
    }))

    private fun account(server: Server = this.server, work: Executor = now) = Account(server, keys, work, now) { landings.add(it) }

    private fun Account.signIn(token: String) {
        reply = { Reply(200, JSONObject().put("token", token).toString()) }
        door().apply {
            agree()
            send("someone@example.invalid")
            enter("123456")
            assertEquals(Door.Step.DONE, step)
        }
        calls.clear()
    }

    @Test
    fun aSignInIsKeptWithItsAddressAndHeardOnce() {
        val account = account()
        assertFalse(account.signedIn)
        account.signIn("made-up-token")
        assertTrue(account.signedIn)
        assertEquals(listOf(true), landings)
        assertEquals("https://example.invalid made-up-token", keys.read("server"))
        reply = { Reply(200, """{"text":"answer"}""") }
        assertEquals("answer", account.models().first().ask("rules", "message"))
        assertEquals(listOf<Pair<String, String?>>("ask" to "Bearer made-up-token"), calls)
    }

    @Test
    fun aSignInForAnotherAddressIsNeverSentAndGoes() {
        account().signIn("made-up-token")
        val other = account(server("https://example.invalid.other"))
        assertTrue(other.models().isEmpty())
        assertFalse(other.signedIn)
        assertTrue(calls.isEmpty())

        account().signIn("made-up-token")
        val another = account(server("https://other.invalid"))
        another.end(deleting = false)
        assertFalse(another.signedIn)
        assertTrue(calls.isEmpty())
    }

    @Test
    fun signingOutAndDeletingRemoveTheSignInOnceTheServerSaysSo() {
        for ((deleting, path) in listOf(false to "leave", true to "forget")) {
            // 401 means it was already over there.
            for (status in listOf(200, 401)) {
                val account = account()
                account.signIn("made-up-token")
                landings.clear()
                reply = { Reply(status, "{}") }
                account.end(deleting)
                assertEquals(listOf<Pair<String, String?>>(path to "Bearer made-up-token"), calls)
                assertFalse(account.signedIn)
                assertFalse(account.failed)
                assertFalse(account.ending)
                assertEquals(listOf(false, true), landings)
            }
        }
    }

    @Test
    fun aServerThatDoesNotSaySoKeepsTheSignIn() {
        for (answer in listOf({ Reply(500, "{}") }, { Reply(429, "{}") }, { throw IOException() })) {
            val account = account()
            account.signIn("made-up-token")
            landings.clear()
            reply = answer
            account.end(deleting = true)
            assertTrue(account.signedIn)
            assertTrue(account.failed)
            assertFalse(account.ending)
            assertEquals(listOf(false, false), landings)
            account.left()
            assertFalse(account.failed)
            reply = { Reply(200, "{}") }
            account.end(deleting = true)
            assertFalse(account.signedIn)
            assertFalse(account.failed)
        }
    }

    @Test
    fun aSecondTapWhileOneIsUnderWaySendsNothing() {
        val work = Held()
        account().signIn("made-up-token")
        val account = account(work = work)
        account.end(deleting = false)
        assertTrue(account.ending)
        account.end(deleting = true)
        reply = { Reply(200, "{}") }
        work.next()
        assertEquals(listOf<Pair<String, String?>>("leave" to "Bearer made-up-token"), calls)
        assertThrows(NoSuchElementException::class.java) { work.next() }
    }

    @Test
    fun aNewerSignInIsLeftAloneByTheEndOfTheOldOne() {
        val work = Held()
        account().signIn("old-token")
        val account = account(work = work)
        account.end(deleting = true)
        assertTrue(keys.save("server", "https://example.invalid new-token"))
        landings.clear()
        reply = { Reply(200, "{}") }
        work.next()
        assertEquals(listOf<Pair<String, String?>>("forget" to "Bearer old-token"), calls)
        assertTrue(account.signedIn)
        assertFalse(account.failed)
        assertEquals("https://example.invalid new-token", keys.read("server"))
        assertEquals(listOf(false), landings)
    }

    @Test
    fun nothingMoreGoesToTheServerOnceAKeyIsSavedOrTheSignInChanged() {
        for (change in listOf<() -> Unit>(
            { keys.save("gpt", "made-up-key") },
            { keys.save("server", "https://example.invalid new-token") },
            { keys.remove("server") },
        )) {
            keys.remove("gpt")
            val account = account()
            account.signIn("made-up-token")
            val models = account.models()
            change()
            for (model in models) {
                val error = assertThrows(ModelException::class.java) { model.ask("rules", "message") }
                assertTrue(error.server)
            }
            assertTrue(calls.isEmpty())
        }
    }

    @Test
    fun aKeySavedDuringAnAskStopsItBeforeTheNextRequest() {
        val account = account()
        account.signIn("made-up-token")
        // The first model fails, which would go on to the second.
        reply = {
            keys.save("claude", "made-up-key")
            Reply(200, """{"why":"down"}""")
        }
        val record = Record.read(JSONObject("""{"today":"2026-12-25","habits":[{"id":"a","name":"Floss","marks":"${"x".repeat(32)}ooo"}]}"""))
        val answer = Engine.line(record, account.models())
        assertEquals("record", answer.from)
        assertEquals(1, calls.size)
        assertNull(answer.by)
    }
}
