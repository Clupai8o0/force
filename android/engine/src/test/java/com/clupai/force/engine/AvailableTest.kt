package com.clupai.force.engine

import com.clupai.force.engine.core.Fetcher
import com.clupai.force.engine.core.Reply
import com.clupai.force.engine.core.Server
import java.io.File
import java.io.IOException
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder

class AvailableTest {
    @get:Rule
    val temp = TemporaryFolder()

    private open class Plain : Locker {
        override fun lock(plain: ByteArray): ByteArray? = plain
        override fun open(locked: ByteArray): ByteArray? = locked
        override fun renew() = Unit
    }

    private val folder get() = File(temp.root, "keys")
    private val keys get() = Keys(folder, Plain())
    private var requests = 0
    private val server = requireNotNull(Server.at("https://example.invalid", Fetcher { _, headers, _, _ ->
        requests++
        assertEquals("Bearer made-up-token", headers["authorization"])
        Reply(200, """{"text":"answer"}""")
    }))

    @Test
    fun noKeysOrSignInMeansNoModels() {
        assertTrue(availableModels(keys, server) { "" }.isEmpty())
        assertTrue(availableModels(keys, null) { "" }.isEmpty())
        assertEquals(0, requests)
    }

    @Test
    fun aSignInUsesBothServerModelsAndNeverTheModelNames() {
        assertTrue(keys.save("server", "made-up-token"))
        val models = availableModels(keys, server) { throw AssertionError("Names go with own keys") }
        assertEquals(listOf("claude", "gpt"), models.map { it.name })
        assertEquals("answer", models.first().ask("rules", "message"))
        assertEquals(1, requests)
        assertTrue(availableModels(keys, null) { "" }.isEmpty())
    }

    @Test
    fun eitherOwnKeyWinsOverASignIn() {
        assertTrue(keys.save("server", "made-up-token"))
        for (name in listOf("claude", "gpt")) {
            assertTrue(keys.save(name, "made-up-key"))
            val names = mutableListOf<String>()
            assertEquals(listOf(name), availableModels(keys, server) {
                names.add(it)
                "custom-model"
            }.map { it.name })
            assertEquals(listOf(name), names)
            keys.remove(name)
        }
        assertEquals(0, requests)
    }

    @Test
    fun aSavedKeyThatCannotBeReadDoesNotAllowTheServer() {
        assertTrue(keys.save("server", "made-up-token"))
        assertTrue(keys.save("claude", "made-up-key"))
        val unreadable = Keys(folder, object : Plain() {
            override fun open(locked: ByteArray): ByteArray? = throw IOException("private input")
        })
        assertTrue(availableModels(unreadable, server) { "" }.isEmpty())
        assertTrue(keys.has("claude"))
        assertEquals(0, requests)
    }

    @Test
    fun aPermanentlyLostOwnKeyDoesNotFallThroughDuringTheSameAsk() {
        assertTrue(keys.save("server", "made-up-token"))
        assertTrue(keys.save("claude", "made-up-key"))
        val lost = Keys(folder, object : Plain() {
            override fun open(locked: ByteArray): ByteArray? = null
        })
        assertTrue(availableModels(lost, server) { "" }.isEmpty())
        assertFalse(keys.has("claude"))
        assertEquals(0, requests)
    }

    @Test
    fun anUnreadableTokenMeansNobodyIsAsked() {
        assertTrue(keys.save("server", "made-up-token"))
        val unreadable = Keys(folder, object : Plain() {
            override fun open(locked: ByteArray): ByteArray? = throw IOException()
        })
        assertTrue(availableModels(unreadable, server) { "" }.isEmpty())
        assertTrue(keys.has("server"))
    }
}
