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

    private fun sent(vararg calls: Pair<String, String?>) = calls.map { (path, token) -> path to token?.let { "Bearer $it" } }

    private companion object {
        const val SIGN_IN = "server https%3A%2F%2Fexample.invalid"
        const val TOKEN = "made-up-token-AAAAAAAAAAAAAAAAAAAAAAAAAAAAA"
        const val OLD = "old-token-AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA"
        const val NEW = "new-token-AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA"
    }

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
    fun aSignInIsKeptUnderItsAddressAndHeardOnce() {
        val account = account()
        assertFalse(account.signedIn)
        account.signIn(TOKEN)
        assertTrue(account.signedIn)
        assertEquals(listOf(true), landings)
        assertEquals(TOKEN, keys.read(SIGN_IN))
        reply = { Reply(200, """{"text":"answer"}""") }
        assertEquals("answer", account.models().first().ask("rules", "message"))
        assertEquals(sent("ask" to TOKEN), calls)
    }

    @Test
    fun aSignInForAnotherAddressIsNeverSentNorShown() {
        account().signIn(TOKEN)
        for (address in listOf("https://example.invalid.other", "https://other.invalid", "https://example.invalid/more")) {
            val other = account(server(address))
            assertFalse(other.signedIn)
            assertTrue(other.models().isEmpty())
            other.end(deleting = false)
            assertFalse(other.failed)
        }
        assertTrue(calls.isEmpty())
        assertTrue(account().signedIn)
    }

    @Test
    fun aSignInOverAnotherEndsTheOldOne() {
        val account = account()
        account.signIn(OLD)
        reply = { Reply(200, """{"token":"$NEW"}""") }
        account.door().apply {
            agree()
            send("someone@example.invalid")
            enter("123456")
        }
        assertEquals(sent("code" to null, "session" to null, "paid" to NEW, "leave" to OLD), calls)
        assertEquals(NEW, keys.read(SIGN_IN))
        assertTrue(account.signedIn)
    }

    @Test
    fun signingOutAndDeletingRemoveTheSignInOnceTheServerSaysSo() {
        for ((deleting, path) in listOf(false to "leave", true to "forget")) {
            // 401 means it was already over there.
            for (status in listOf(200, 401)) {
                val account = account()
                account.signIn(TOKEN)
                landings.clear()
                reply = { Reply(status, "{}") }
                account.end(deleting)
                assertEquals(sent(path to TOKEN), calls)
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
            account.signIn(TOKEN)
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
        account().signIn(TOKEN)
        val account = account(work = work)
        account.end(deleting = false)
        assertTrue(account.ending)
        account.end(deleting = true)
        // The button that reads One moment… is still the one that was tapped.
        assertFalse(account.deleting)
        reply = { Reply(200, "{}") }
        work.next()
        assertEquals(sent("leave" to TOKEN), calls)
        assertThrows(NoSuchElementException::class.java) { work.next() }
    }

    @Test
    fun aSignInThatLandsAfterTheTapIsLeftAlone() {
        account().signIn(OLD)
        val work = Held()
        val account = account(work = work)
        val door = account.door()
        door.agree()
        door.send("someone@example.invalid")
        work.next()
        // The code is on its way to the server as the old sign-in's account is deleted.
        door.enter("123456")
        account.end(deleting = true)
        calls.clear()
        landings.clear()
        reply = { Reply(200, """{"token":"$NEW"}""") }
        work.next()
        assertEquals(listOf(true), landings)
        work.next()
        work.next()
        work.next()
        assertEquals(sent("session" to null, "paid" to NEW, "leave" to OLD), calls)
        assertTrue(account.signedIn)
        assertFalse(account.failed)
        assertFalse(account.ending)
        assertEquals(NEW, keys.read(SIGN_IN))
        assertEquals(listOf(true, false), landings)
    }

    @Test
    fun aSignInTheScreenHasNotShownYetIsLeftAlone() {
        account().signIn(OLD)
        val work = Held()
        val main = Held()
        val account = Account(server, keys, work, main) { landings.add(it) }
        val door = account.door()
        door.agree()
        door.send("someone@example.invalid")
        work.next()
        main.next()
        door.enter("123456")
        calls.clear()
        reply = { Reply(200, """{"token":"$NEW"}""") }
        // Saved, but the tap is made on a screen that still shows the old one.
        work.next()
        account.end(deleting = true)
        work.next()
        work.next()
        assertEquals(sent("session" to null, "leave" to OLD), calls)
        assertEquals(NEW, keys.read(SIGN_IN))
        assertTrue(account.signedIn)
        assertEquals(0, account.shown)
        main.next()
        assertEquals(1, account.shown)
    }

    @Test
    fun aSignInIsNotAskedWithUntilTheOldAnswersAreGone() {
        val main = Held()
        val during = mutableListOf<Int>()
        lateinit var account: Account
        account = Account(server, keys, now, main) { during.add(account.models().size) }
        val door = account.door()
        door.agree()
        door.send("someone@example.invalid")
        main.next()
        reply = { Reply(200, """{"token":"$TOKEN"}""") }
        door.enter("123456")
        // Saved, but an ask from before it would be asked again as soon as its landing is heard.
        assertTrue(account.signedIn)
        assertTrue(account.models().isEmpty())
        main.next()
        assertEquals(listOf(0), during)
        assertEquals(2, account.models().size)
    }

    @Test
    fun aSignInThatCouldNotBeSavedLeavesTheOldOneInUse() {
        var full = false
        val keys = Keys(File(temp.root, "keys"), object : Locker by Plain {
            override fun lock(plain: ByteArray): ByteArray? = if (full) null else plain
        })
        val account = Account(server, keys, now, now) { landings.add(it) }
        account.signIn(OLD)
        full = true
        reply = { Reply(200, """{"token":"$NEW"}""") }
        account.door().apply {
            agree()
            send("someone@example.invalid")
            enter("123456")
            assertEquals(Door.Step.CODE, step)
        }
        assertEquals(OLD, keys.read(SIGN_IN))
        assertEquals(2, account.models().size)
    }

    @Test
    fun nothingMoreGoesToTheServerOnceAKeyIsSavedOrTheSignInChanged() {
        for (change in listOf<() -> Unit>(
            { keys.save("gpt", "made-up-key") },
            { keys.save(SIGN_IN, NEW) },
            { keys.remove(SIGN_IN) },
            // Gone again, but this ask is from before it.
            {
                keys.save("claude", "made-up-key")
                keys.remove("claude")
            },
        )) {
            keys.remove("gpt")
            val account = account()
            account.signIn(TOKEN)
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
        account.signIn(TOKEN)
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
