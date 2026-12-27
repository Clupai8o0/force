package com.clupai.force.engine.core

import java.io.IOException
import java.net.HttpURLConnection
import java.net.SocketTimeoutException
import java.net.URI
import java.util.concurrent.ExecutionException
import java.util.concurrent.FutureTask
import java.util.concurrent.TimeUnit
import java.util.concurrent.TimeoutException
import javax.net.ssl.HttpsURLConnection
import kotlin.concurrent.thread
import kotlin.math.roundToInt
import org.json.JSONArray
import org.json.JSONObject
import org.json.JSONTokener

class ModelException(val why: String, val server: Boolean = false) : Exception(why)

/** `server`: asked through Force's server, not with a key of the person's own. */
class Model(val name: String, val server: Boolean = false, val ask: (system: String, user: String) -> String)

data class Reply(val status: Int, val body: String)

fun interface Fetcher {
    @Throws(IOException::class)
    fun post(url: String, headers: Map<String, String>, body: String, millis: Int): Reply
}

object Models {
    fun waitFor(seconds: Double): Int =
        if (seconds > 0) (seconds * 1000).roundToInt().coerceIn(1, 600000) else 60000

    internal fun request(connection: HttpURLConnection, headers: Map<String, String>, body: String, millis: Int): Reply {
        connection.apply {
            requestMethod = "POST"
            useCaches = false
            // A redirect would carry the key to another address. The 3xx answer is the answer.
            instanceFollowRedirects = false
            connectTimeout = millis
            readTimeout = millis
            doOutput = true
            for ((name, value) in headers) {
                setRequestProperty(name, value)
            }
        }
        val bytes = body.toByteArray(Charsets.UTF_8)
        connection.setFixedLengthStreamingMode(bytes.size)
        connection.outputStream.use { it.write(bytes) }
        val status = connection.responseCode
        // Only the status matters on failure. Don't read or keep a provider's error message.
        if (status != 200) {
            return Reply(status, "")
        }
        val answer = try {
            connection.inputStream.bufferedReader(Charsets.UTF_8).use { it.readText() }
        } catch (_: SocketTimeoutException) {
            throw SocketTimeoutException()
        } catch (_: IOException) {
            // A 200 with an unreadable body fails as bad JSON, just as response.json() does.
            ""
        }
        return Reply(status, answer)
    }

    // A read timeout starts over on every byte. Bound the whole call as well, including the body.
    internal fun timedRequest(
        connection: HttpURLConnection,
        headers: Map<String, String>,
        body: String,
        millis: Int,
        deadline: Long = System.nanoTime() + TimeUnit.MILLISECONDS.toNanos(millis.toLong()),
    ): Reply {
        // An ask that was called off sends nothing.
        if (Thread.currentThread().isInterrupted) {
            throw SocketTimeoutException()
        }
        val call = FutureTask {
            try {
                request(connection, headers, body, millis)
            } finally {
                connection.disconnect()
            }
        }
        thread(isDaemon = true) { call.run() }
        return try {
            call.get(deadline - System.nanoTime(), TimeUnit.NANOSECONDS)
        } catch (_: TimeoutException) {
            throw SocketTimeoutException()
        } catch (_: InterruptedException) {
            // Called off while waiting. The mark stays, so the next model is not asked either.
            Thread.currentThread().interrupt()
            throw SocketTimeoutException()
        } catch (error: ExecutionException) {
            if (error.cause is SocketTimeoutException) {
                throw SocketTimeoutException()
            }
            throw IOException()
        } finally {
            if (call.cancel(true)) {
                // A blocked stream may hold the connection lock. Don't wait for it here.
                thread(isDaemon = true) { runCatching { connection.disconnect() } }
            }
        }
    }

    val web = Fetcher { url, headers, body, millis ->
        if (Thread.currentThread().isInterrupted) {
            throw SocketTimeoutException()
        }
        val deadline = System.nanoTime() + TimeUnit.MILLISECONDS.toNanos(millis.toLong())
        val connection = try {
            URI.create(url).toURL().openConnection() as HttpsURLConnection
        } catch (_: Exception) {
            throw IOException()
        }
        timedRequest(connection, headers, body, millis, deadline)
    }

    private fun statusWhy(status: Int): String = when (status) {
        401, 403 -> "auth"
        402 -> "pay"
        429 -> "limit"
        else -> if (status >= 500) "down" else "bad"
    }

    // Android's JSONTokener also accepts comments, bare words, single quotes and omitted values.
    // Read only JSON tokens and let org.json decode the strings.
    private val quoted = Regex(""""(?:[^"\\\x00-\x1f]++|\\(?:["\\/bfnrt]|u[0-9a-fA-F]{4}))*+"""")
    private val scalar = Regex("""true|false|null|-?(?:0|[1-9][0-9]*)(?:\.[0-9]+)?(?:[Ee][+-]?[0-9]+)?""")

    private class ResponseReader(private val body: String) {
        private var at = 0

        private fun skipSpaces() {
            while (at < body.length && body[at] in " \r\n\t") {
                at++
            }
        }

        private fun take(mark: Char): Boolean {
            skipSpaces()
            if (body.getOrNull(at) != mark) {
                return false
            }
            at++
            return true
        }

        private fun string(): String {
            skipSpaces()
            val token = quoted.matchAt(body, at) ?: throw ModelException("bad")
            at = token.range.last + 1
            return JSONTokener(token.value).nextValue() as String
        }

        private fun value(): Any {
            if (take('{')) {
                val obj = JSONObject()
                if (!take('}')) {
                    do {
                        val key = string()
                        if (!take(':')) {
                            throw ModelException("bad")
                        }
                        obj.put(key, value())
                    } while (take(','))
                    if (!take('}')) {
                        throw ModelException("bad")
                    }
                }
                return obj
            }
            if (take('[')) {
                val array = JSONArray()
                if (!take(']')) {
                    do {
                        array.put(value())
                    } while (take(','))
                    if (!take(']')) {
                        throw ModelException("bad")
                    }
                }
                return array
            }
            if (body.getOrNull(at) == '"') {
                return string()
            }
            val token = scalar.matchAt(body, at) ?: throw ModelException("bad")
            at = token.range.last + 1
            return when (token.value) {
                "true" -> true
                "false" -> false
                "null" -> JSONObject.NULL
                else -> token.value.toBigDecimal()
            }
        }

        fun read(): JSONObject {
            val result = value()
            skipSpaces()
            if (result !is JSONObject || at != body.length) {
                throw ModelException("bad")
            }
            return result
        }
    }

    internal fun post(
        fetch: Fetcher,
        url: String,
        headers: Map<String, String>,
        body: JSONObject,
        seconds: Double,
        server: Boolean = false,
    ): Reply {
        return try {
            // An ask that was called off asks nobody, whatever does the fetching.
            if (Thread.currentThread().isInterrupted) {
                throw SocketTimeoutException()
            }
            fetch.post(url, headers, body.toString(), waitFor(seconds))
        } catch (_: SocketTimeoutException) {
            throw ModelException("timeout", server)
        } catch (_: Exception) {
            throw ModelException("down", server)
        }
    }

    internal fun read(body: String, server: Boolean = false): JSONObject {
        // Discard parse errors too. They can quote the response.
        return try {
            ResponseReader(body.removePrefix("\uFEFF")).read()
        } catch (_: StackOverflowError) {
            throw ModelException("bad", server)
        } catch (_: Exception) {
            throw ModelException("bad", server)
        }
    }

    private fun send(
        fetch: Fetcher,
        url: String,
        headers: Map<String, String>,
        body: JSONObject,
        seconds: Double,
    ): JSONObject {
        val reply = post(fetch, url, headers, body, seconds)
        if (reply.status != 200) {
            throw ModelException(statusWhy(reply.status))
        }
        return read(reply.body)
    }

    private fun StringBuilder.words(): String = toString().jsTrim().ifEmpty { throw ModelException("empty") }

    fun claude(
        key: String,
        model: String = "claude-opus-5-6",
        effort: String = "medium",
        seconds: Double = 60.0,
        fetch: Fetcher = web,
    ): Model {
        val headers = mapOf(
            "x-api-key" to key,
            "anthropic-version" to "2026-10-21",
            "anthropic-beta" to "server-side-fallback-2026-07-01",
            "content-type" to "application/json",
        )
        return Model("claude") { system, user ->
            val rules = JSONObject()
                .put("type", "text")
                .put("text", system)
                .put("cache_control", JSONObject().put("type", "ephemeral"))
            val message = JSONObject().put("role", "user").put("content", user)
            val body = JSONObject()
                .put("model", model)
                .put("max_tokens", 16000)
                .put("system", JSONArray().put(rules))
                .put("messages", JSONArray().put(message))
                .put("output_config", JSONObject().put("effort", effort))
                .put("fallbacks", "default")

            val answer = send(fetch, "https://api.anthropic.com/v1/messages", headers, body, seconds)
            val content = answer.optJSONArray("content") ?: throw ModelException("bad")
            when (answer.opt("stop_reason")) {
                "refusal" -> throw ModelException("refused")
                "max_tokens" -> throw ModelException("cut")
            }
            val words = StringBuilder()
            for (index in 0 until content.length()) {
                val block = content.optJSONObject(index) ?: continue
                if (block.opt("type") == "text") {
                    words.append(block.opt("text") as? String ?: continue)
                }
            }
            words.words()
        }
    }

    fun gpt(
        key: String,
        model: String = "gpt-6.3-astra",
        effort: String = "medium",
        seconds: Double = 60.0,
        fetch: Fetcher = web,
    ): Model {
        val headers = mapOf(
            "authorization" to "Bearer $key",
            "content-type" to "application/json",
        )
        return Model("gpt") { system, user ->
            val body = JSONObject()
                .put("model", model)
                .put("instructions", system)
                .put("input", user)
                .put("reasoning", JSONObject().put("effort", effort))
                .put("max_output_tokens", 25000)
                .put("store", false)

            val answer = send(fetch, "https://api.openai.com/v1/responses", headers, body, seconds)
            when (answer.opt("status")) {
                "incomplete" -> throw ModelException("cut")
                "failed" -> throw ModelException("down")
            }
            val output = answer.optJSONArray("output") ?: throw ModelException("bad")
            val words = StringBuilder()
            for (index in 0 until output.length()) {
                val item = output.optJSONObject(index) ?: continue
                if (item.opt("type") != "message") {
                    continue
                }
                val content = item.optJSONArray("content") ?: continue
                for (partIndex in 0 until content.length()) {
                    val part = content.optJSONObject(partIndex) ?: continue
                    when (part.opt("type")) {
                        "refusal" -> throw ModelException("refused")
                        "output_text" -> words.append(part.opt("text") as? String ?: continue)
                    }
                }
            }
            words.words()
        }
    }
}
