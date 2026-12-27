package com.clupai.force.engine.core

import java.io.IOException
import java.net.SocketTimeoutException
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.junit.runners.Parameterized

private const val TOKEN = "made-up-token-AAAAAAAAAAAAAAAAAAAAAAAAAAAAA"
private const val MAIL = "someone@example.invalid"
private const val CODE = "123456"

@RunWith(Parameterized::class)
class ServerTest(private val call: String) {
    companion object {
        @JvmStatic
        @Parameterized.Parameters(name = "{0}")
        fun calls() = listOf("code", "session", "leave", "forget", "paid", "claude", "gpt")
    }

    private fun call(server: Server): Any = when (call) {
        "code" -> server.code(MAIL)
        "session" -> server.session(MAIL, CODE)
        "leave" -> server.leave(TOKEN)
        "forget" -> server.forget(TOKEN)
        "paid" -> server.paid(TOKEN)
        else -> server.models(TOKEN).first { it.name == call }.ask("never sent", "the message")
    }

    private val ending get() = call == "leave" || call == "forget"
    private val asking get() = call == "claude" || call == "gpt"
    private val path get() = if (asking) "ask" else call

    private fun server(fetch: Fetcher) = requireNotNull(Server.at("https://example.invalid/base/", fetch))

    @Test
    fun sendsTheExactRequest() {
        val server = server(Fetcher { url, headers, body, millis ->
            assertEquals("https://example.invalid/base/v1/$path", url)
            assertEquals(60000, millis)
            val expectedHeaders = mutableMapOf("content-type" to "application/json")
            if (ending || asking || call == "paid") {
                expectedHeaders["authorization"] = "Bearer $TOKEN"
            }
            assertEquals(expectedHeaders, headers)
            val expected = when (call) {
                "code" -> mapOf("mail" to MAIL)
                "session" -> mapOf("mail" to MAIL, "code" to CODE, "terms" to 2)
                "leave", "forget", "paid" -> emptyMap()
                else -> mapOf("by" to call, "message" to "the message")
            }
            val sent = JSONObject(body)
            assertEquals(expected, sent.keys().asSequence().associateWith { sent.get(it) })
            Reply(200, """{"token":"$TOKEN","text":"  answer  ","free":true}""")
        })
        assertEquals(listOf("claude", "gpt"), server.models(TOKEN).map { it.name })
        val result = call(server)
        when {
            ending -> assertEquals(true, result)
            asking -> assertEquals("answer", result)
            call == "session" -> assertEquals(TOKEN, result)
            call == "paid" -> assertEquals(Server.Paid(free = true), result)
        }
    }

    @Test
    fun everyStatusIsJudgedWithoutReadingItsBody() {
        for (status in 100..599) {
            val server = server(Fetcher { _, _, _, _ -> Reply(status, "a body that is not JSON") })
            if (ending) {
                assertEquals(status.toString(), status == 200 || status == 401, call(server))
                continue
            }
            if (!asking && status != 200) {
                val error = assertThrows(ServerException::class.java) { call(server) }
                assertEquals(status, error.status)
                assertEquals("bad", error.message)
                assertNull(error.cause)
                continue
            }
            val why = when (status) {
                401 -> "out"
                402 -> "pay"
                429 -> "day"
                else -> if (status >= 500) "down" else "bad"
            }
            val error = assertThrows(ModelException::class.java) { call(server) }
            assertEquals(status.toString(), why, error.why)
            assertTrue(error.server)
            assertNull(error.cause)
        }
    }

    @Test
    fun failedRequestsCarryOnlyFixedWords() {
        for ((thrown, why) in listOf(IOException("private input") to "down", SocketTimeoutException("private input") to "timeout")) {
            val server = server(Fetcher { _, _, _, _ -> throw thrown })
            if (ending) {
                assertEquals(false, call(server))
            } else {
                val error = assertThrows(ModelException::class.java) { call(server) }
                assertEquals(why, error.message)
                assertNull(error.cause)
                assertTrue(error.server)
                assertFalse(error.stackTraceToString().contains("private input"))
            }
        }
    }

    @Test
    fun calledOffRequestsSendNothing() {
        var calls = 0
        val server = server(Fetcher { _, _, _, _ ->
            calls++
            Reply(200, "{}")
        })
        Thread.currentThread().interrupt()
        try {
            if (ending) {
                assertEquals(false, call(server))
            } else {
                val error = assertThrows(ModelException::class.java) { call(server) }
                assertEquals("timeout", error.why)
                assertTrue(error.server)
            }
            assertTrue(Thread.currentThread().isInterrupted)
            assertEquals(0, calls)
        } finally {
            Thread.interrupted()
        }
    }
}

class ServerAnswersTest {
    private fun server(body: String) = requireNotNull(Server.at("https://example.invalid", Fetcher { _, _, _, _ -> Reply(200, body) }))

    @Test
    fun onlyHttpsOrTheExactLoopbackAddressIsAccepted() {
        for (address in listOf(
            "", " ", "example.invalid", "/path", "https:", "https:///path", "ftp://example.invalid",
            "http://example.invalid", "http://localhost", "http://127.0.0.2", "http://127.1", "http://[::1]",
            "http://127.0.0.1.example.invalid", "http://127.0.0.1@other.invalid", "https://user@example.invalid",
            "https://example.invalid?query", "https://example.invalid#part", "https://example.invalid:99999",
            "https://example.invalid:", "https://example.invalid:word", " https://example.invalid",
        )) {
            assertNull(address, Server.at(address))
        }
        for (address in listOf("https://example.invalid", "https://example.invalid/", "https://example.invalid/base", "HTTPS://EXAMPLE.INVALID", "http://127.0.0.1:8787")) {
            var sent = ""
            val server = requireNotNull(Server.at(address, Fetcher { url, _, _, _ ->
                sent = url
                Reply(200, "{}")
            }))
            server.code(MAIL)
            assertEquals(address.replace("HTTPS:", "https:").trimEnd('/') + "/v1/code", sent)
        }
    }

    @Test
    fun modelFailuresRemainTheModelsOwn() {
        for (why in listOf("auth", "pay", "limit", "down", "bad", "timeout", "refused", "cut", "empty")) {
            val model = server(JSONObject().put("why", why).toString()).models(TOKEN).first()
            val error = assertThrows(ModelException::class.java) { model.ask("rules", "message") }
            assertEquals(why, error.why)
            assertFalse(error.server)
            assertNull(error.cause)
        }
    }

    @Test
    fun aWordTheServerNeverSaysOfAModelIsTheServersFailure() {
        for (why in listOf(""""out"""", """"day"""", """"private input"""", "null", "12", "{}", "[]", "true")) {
            val error = assertThrows(ModelException::class.java) {
                server("""{"why":$why}""").models(TOKEN).first().ask("rules", "message")
            }
            assertEquals("bad", error.why)
            assertTrue(error.server)
        }
    }

    @Test
    fun unreadableOrEmptyAnswersAreTheServersFailure() {
        for (body in listOf("private input", "[]", "null", "{}", "{'text':'answer'}", "{\"text\":\"private input\n\"}", """{"text":"answer",}""", """{"text":null}""", """{"text":12}""", """{"text":" \uFEFF "}""")) {
            val error = assertThrows(ModelException::class.java) { server(body).models(TOKEN).first().ask("rules", "message") }
            assertEquals("bad", error.why)
            assertTrue(error.server)
            assertNull(error.cause)
            assertFalse(error.stackTraceToString().contains("private input"))
        }
    }

    @Test
    fun aSessionNeedsATokenTheServerWouldTake() {
        val short = TOKEN.dropLast(1)
        // 43 characters hold two bits more than 32 bytes do, and those are nothing.
        for (token in listOf("", " ", "abc", short, "${TOKEN}A", "$short=", "$short+", "${short}B", " $short", "$TOKEN\\n")) {
            val error = assertThrows(ModelException::class.java) { server("""{"token":"$token"}""").session(MAIL, CODE) }
            assertEquals("bad", error.why)
            assertTrue(error.server)
        }
        for (body in listOf("{}", """{"token":12}""", """{"token":null}""")) {
            val error = assertThrows(ModelException::class.java) { server(body).session(MAIL, CODE) }
            assertEquals("bad", error.why)
            assertTrue(error.server)
        }
    }

    @Test
    fun errorsNeverCarryAnAddressCodeTokenOrMessage() {
        val secrets = listOf(MAIL, CODE, TOKEN, "the private message")
        for (secret in secrets) {
            val server = server(JSONObject().put("why", secret).toString())
            val error = assertThrows(ModelException::class.java) { server.models(TOKEN).first().ask("rules", "the private message") }
            for (word in secrets) {
                assertFalse(error.stackTraceToString().contains(word))
            }
        }
    }

    @Test
    fun aServerFailureStopsTheEngineAtTheFirstModel() {
        val record = Record("2026-12-25", listOf(EngineHabit("a", "Floss", "x".repeat(32) + "ooo")))
        for ((status, why) in mapOf(401 to "out", 402 to "pay", 429 to "day", 500 to "down", 400 to "bad", 302 to "bad")) {
            var calls = 0
            val server = requireNotNull(Server.at("https://example.invalid", Fetcher { _, _, _, _ ->
                calls++
                Reply(status, "")
            }))
            val answer = Engine.line(record, server.models(TOKEN))
            assertEquals("server: $why", answer.why)
            assertEquals("record", answer.from)
            assertEquals(1, calls)
        }
    }

    @Test
    fun thePhoneTriesGptAfterAClaudeFailureThroughTheServer() {
        val record = Record("2026-12-25", listOf(EngineHabit("a", "Floss", "x".repeat(32) + "ooo")))
        val messages = mutableListOf<String>()
        val names = mutableListOf<String>()
        val server = requireNotNull(Server.at("https://example.invalid", Fetcher { _, _, body, _ ->
            val sent = JSONObject(body)
            names.add(sent.getString("by"))
            messages.add(sent.getString("message"))
            Reply(200, if (names.size == 1) """{"why":"timeout"}""" else """{"text":"Floss was left open on Wednesday and Thursday."}""")
        }))
        assertEquals("gpt", Engine.line(record, server.models(TOKEN)).by)
        assertEquals(listOf("claude", "gpt"), names)
        assertEquals(messages.first(), messages.last())
    }
}
