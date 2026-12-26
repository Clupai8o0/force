package com.clupai.force.engine.core

import java.io.IOException
import java.net.SocketTimeoutException
import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.junit.runners.Parameterized

private const val KEY = "sk-test-not-a-real-key"

private fun failure(why: String, model: Model): ModelException {
    val error = assertThrows(ModelException::class.java) { model.ask("rules", "question") }
    assertEquals(why, error.why)
    assertEquals(why, error.message)
    assertNull(error.cause)
    return error
}

@RunWith(Parameterized::class)
class ModelsTest(private val provider: String) {
    companion object {
        @JvmStatic
        @Parameterized.Parameters(name = "{0}")
        fun providers() = listOf("claude", "gpt")
    }

    private val claude = provider == "claude"
    private val answer = if (claude) {
        """{"content":[{"type":"thinking","thinking":"skip"},
            {"type":"text","text":"  first"},{"type":"text","text":" second  "}]}"""
    } else {
        """{"output":[{"type":"reasoning","summary":"skip"},{"type":"message","content":[
            {"type":"output_text","text":"  first"},{"type":"output_text","text":" second  "}]}]}"""
    }

    private class Call(val url: String, val headers: Map<String, String>, val body: JSONObject, val millis: Int)

    private val calls = mutableListOf<Call>()

    private fun capture(body: String = answer, status: Int = 200) = Fetcher { url, headers, posted, millis ->
        calls.add(Call(url, headers, JSONObject(posted), millis))
        Reply(status, body)
    }

    private fun model(fetch: Fetcher): Model =
        if (claude) Models.claude(KEY, fetch = fetch) else Models.gpt(KEY, fetch = fetch)

    // Object key order can differ between Android and the JVM.
    private fun jsonValue(value: Any): Any = when (value) {
        is JSONObject -> value.keys().asSequence().associateWith { jsonValue(value.get(it)) }
        is JSONArray -> List(value.length()) { jsonValue(value.get(it)) }
        else -> value
    }

    @Test
    fun sendsTheExactDefaultRequest() {
        val model = model(capture())
        assertEquals(provider, model.name)
        assertEquals("first second", model.ask("rules", "question"))
        val call = calls.single()
        assertEquals(60000, call.millis)
        val expected = if (claude) {
            assertEquals("https://api.anthropic.com/v1/messages", call.url)
            val headers = mapOf(
                "x-api-key" to KEY,
                "anthropic-version" to "2026-10-21",
                "anthropic-beta" to "server-side-fallback-2026-07-01",
                "content-type" to "application/json",
            )
            assertEquals(headers, call.headers)
            """{"model":"claude-opus-5-6","max_tokens":16000,
                "system":[{"type":"text","text":"rules","cache_control":{"type":"ephemeral"}}],
                "messages":[{"role":"user","content":"question"}],
                "output_config":{"effort":"medium"},"fallbacks":"default"}"""
        } else {
            assertEquals("https://api.openai.com/v1/responses", call.url)
            val headers = mapOf("authorization" to "Bearer $KEY", "content-type" to "application/json")
            assertEquals(headers, call.headers)
            """{"model":"gpt-6.3-astra","instructions":"rules","input":"question",
                "reasoning":{"effort":"medium"},"max_output_tokens":25000,"store":false}"""
        }
        assertEquals(jsonValue(JSONObject(expected)), jsonValue(call.body))
    }

    @Test
    fun appliesModelEffortAndTimeoutOptions() {
        val model = if (claude) {
            Models.claude(KEY, "custom-model", "high", 7.0, capture())
        } else {
            Models.gpt(KEY, "custom-model", "high", 7.0, capture())
        }
        model.ask("rules", "question")
        val call = calls.single()
        assertEquals(7000, call.millis)
        assertEquals("custom-model", call.body.getString("model"))
        val config = call.body.getJSONObject(if (claude) "output_config" else "reasoning")
        assertEquals("high", config.getString("effort"))
    }

    @Test
    fun mapsStatusesToOneWordErrors() {
        val codes = mapOf(
            401 to "auth", 403 to "auth", 402 to "pay", 429 to "limit", 500 to "down",
            529 to "down", 400 to "bad", 404 to "bad", 302 to "bad", 201 to "bad",
        )
        for ((status, why) in codes) {
            failure(why, model(capture("""{"error":"provider detail"}""", status)))
        }
    }

    @Test
    fun rejectsMalformedJsonAndWrongResponseShape() {
        val wrong = if (claude) """{"content":{}}""" else """{"output":{}}"""
        val malformed = listOf(
            "not json", "null", "[]", wrong, "$answer trailing", answer.replace('"', '\''),
            answer.dropLast(1) + ",}", answer.replace("first", "first\n"), answer.replace("first", "first\\q"),
            answer.replaceFirst("[", "[,"), answer.replaceFirst("{", "{/* ignored */"),
        )
        for (body in malformed) {
            failure("bad", model(capture(body)))
        }
    }

    @Test
    fun ignoresNonStringBlocksAndDecodesEscapedText() {
        val field = if (claude) "content" else "output"
        val type = if (claude) "text" else "output_text"
        val parts = """[null,true,{"type":"$type","text":12},{"type":"$type","text":"\uFEFFone\n\"two\"  "}]"""
        val rows = if (claude) parts else """[null,{"type":"message","content":$parts}]"""
        val body = """{"other":-12.34e+5,"$field":$rows}"""
        assertEquals("one\n\"two\"", model(capture(body)).ask("rules", "question"))
        assertEquals("first second", model(capture("\uFEFF$answer")).ask("rules", "question"))
    }

    @Test
    fun mapsFetchErrors() {
        failure("down", model(Fetcher { _, _, _, _ -> throw IOException("offline") }))
        failure("down", model(Fetcher { _, _, _, _ -> throw IllegalStateException("offline") }))
        failure("timeout", model(Fetcher { _, _, _, _ -> throw SocketTimeoutException() }))
    }

    @Test
    fun anAskThatWasCalledOffAsksNobody() {
        val asked = model(capture())
        Thread.currentThread().interrupt()
        try {
            failure("timeout", asked)
            // The mark is left for whoever called.
            assertTrue(Thread.currentThread().isInterrupted)
        } finally {
            Thread.interrupted()
        }
        assertTrue(calls.isEmpty())
    }

    @Test
    fun reportsTimeoutWhileTheAnswerIsArriving() {
        val fetch = Fetcher { _, _, _, _ ->
            // Reading the body is part of post, even after a successful status.
            throw SocketTimeoutException("read timed out")
        }
        failure("timeout", model(fetch))
    }

    @Test
    fun reportsEmptyOutput() {
        val empty = if (claude) """{"content":[]}""" else """{"output":[]}"""
        val spaces = if (claude) {
            """{"content":[{"type":"text","text":"  "}]}"""
        } else {
            """{"output":[{"type":"message","content":[{"type":"output_text","text":"  "}]}]}"""
        }
        failure("empty", model(capture(empty)))
        failure("empty", model(capture(spaces)))
    }

    @Test
    fun neverLeaksTheKeyInErrors() {
        val auth = failure("auth", model(capture("""{"error":"$KEY"}""", 401)))
        val down = failure("down", model(Fetcher { _, _, _, _ -> throw IOException(KEY) }))
        val bad = failure("bad", model(capture("""{"error":"$KEY" """)))
        for (error in listOf(auth, down, bad)) {
            assertFalse(error.stackTraceToString().contains(KEY))
        }
    }

    @Test
    fun stillSendsTheRequestWithAnOddWait() {
        for (seconds in listOf(32.3, 1.005, 5000000.0)) {
            val waits = mutableListOf<Int>()
            val fetch = Fetcher { _, _, _, millis ->
                waits.add(millis)
                throw IOException()
            }
            val model = if (claude) {
                Models.claude(KEY, seconds = seconds, fetch = fetch)
            } else {
                Models.gpt(KEY, seconds = seconds, fetch = fetch)
            }
            failure("down", model)
            assertEquals(Models.waitFor(seconds), waits.single())
        }
    }
}

class ModelOptionsTest {
    @Test
    fun waitIsWholeMillisecondsWithAMinuteDefaultAndTenMinuteLimit() {
        val cases = listOf(
            60.0 to 60000, 32.3 to 32300, 1.005 to 1005, 0.0004 to 1, 0.001 to 1, 0.0025 to 3,
            600.0 to 600000, 601.0 to 600000, 5000000.0 to 600000, 1e306 to 600000,
            Double.POSITIVE_INFINITY to 600000, Double.NaN to 60000, 0.0 to 60000, -5.0 to 60000,
            "12".toDouble() to 12000, ("soon".toDoubleOrNull() ?: Double.NaN) to 60000,
        )
        for ((seconds, millis) in cases) {
            assertEquals(seconds.toString(), millis, Models.waitFor(seconds))
        }
    }

    @Test
    fun claudeMapsRefusalAndMaxTokenStopReasons() {
        for ((reason, why) in mapOf("refusal" to "refused", "max_tokens" to "cut")) {
            val body = """{"stop_reason":"$reason","content":[{"type":"text","text":"answer"}]}"""
            failure(why, Models.claude(KEY, fetch = Fetcher { _, _, _, _ -> Reply(200, body) }))
        }
    }

    @Test
    fun gptMapsIncompleteFailedAndRefusalOutput() {
        val refusal = """{"output":[{"type":"message","content":[{"type":"refusal","refusal":"blocked"},
            {"type":"output_text","text":"answer"}]}]}"""
        val cases = listOf(
            """{"status":"incomplete","output":null}""" to "cut",
            """{"status":"failed","output":null}""" to "down",
            refusal to "refused",
        )
        for ((body, why) in cases) {
            failure(why, Models.gpt(KEY, fetch = Fetcher { _, _, _, _ -> Reply(200, body) }))
        }
    }
}
