package com.clupai.force.engine.core

import java.io.IOException
import java.net.HttpURLConnection
import java.net.SocketTimeoutException
import java.net.URI
import java.util.Locale
import java.util.concurrent.TimeUnit
import javax.net.ssl.HttpsURLConnection
import org.json.JSONObject

class ServerException(val status: Int) : Exception("bad")

class Server private constructor(val address: String, private val fetcher: Fetcher) {
    companion object {
        const val TERMS = 2

        // 32 bytes in base64url. Anything else the server would turn away at every ask.
        private val token = Regex("[A-Za-z0-9_-]{42}[AEIMQUYcgkosw048]")

        fun at(text: String, fetcher: Fetcher = web): Server? {
            val uri = try {
                URI(text)
            } catch (_: Exception) {
                return null
            }
            if (uri.host.isNullOrEmpty() || uri.rawUserInfo != null || uri.rawQuery != null || uri.rawFragment != null) {
                return null
            }
            val scheme = uri.scheme?.lowercase(Locale.ROOT)
            if (scheme != "https" && !(scheme == "http" && uri.host == "127.0.0.1")) {
                return null
            }
            if (uri.port < -1 || uri.port > 65535 || uri.rawAuthority.endsWith(':')) {
                return null
            }
            return Server((scheme + text.substring(text.indexOf(':'))).trimEnd('/'), fetcher)
        }

        private val web = Fetcher { url, headers, body, millis ->
            if (Thread.currentThread().isInterrupted) {
                throw SocketTimeoutException()
            }
            val deadline = System.nanoTime() + TimeUnit.MILLISECONDS.toNanos(millis.toLong())
            val connection = try {
                val uri = URI.create(url)
                if (uri.scheme == "http" && uri.host == "127.0.0.1") {
                    uri.toURL().openConnection() as HttpURLConnection
                } else {
                    uri.toURL().openConnection() as HttpsURLConnection
                }
            } catch (_: Exception) {
                throw IOException()
            }
            Models.timedRequest(connection, headers, body, millis, deadline)
        }
    }

    private fun post(path: String, body: JSONObject, token: String? = null): Reply {
        val headers = buildMap {
            put("content-type", "application/json")
            if (token != null) {
                put("authorization", "Bearer $token")
            }
        }
        return Models.post(fetcher, "$address/v1/$path", headers, body, 60.0, server = true)
    }

    private fun answer(path: String, body: JSONObject, token: String? = null): JSONObject {
        val reply = post(path, body, token)
        if (reply.status != 200) {
            if (path != "ask") {
                throw ServerException(reply.status)
            }
            val why = when (reply.status) {
                401 -> "out"
                402 -> "pay"
                429 -> "day"
                else -> if (reply.status >= 500) "down" else "bad"
            }
            throw ModelException(why, server = true)
        }
        return Models.read(reply.body, server = true)
    }

    fun code(mail: String) {
        answer("code", JSONObject().put("mail", mail))
    }

    fun session(mail: String, code: String): String {
        val answer = answer("session", JSONObject().put("mail", mail).put("code", code).put("terms", TERMS))
        return (answer.opt("token") as? String)?.takeIf { token.matches(it) }
            ?: throw ModelException("bad", server = true)
    }

    data class Paid(val free: Boolean, val until: Long? = null, val month: Long = 0, val pack: Long = 0) {
        val hasAsks: Boolean get() = free || month > 0 || pack > 0
    }

    fun paid(token: String): Paid {
        val answer = answer("paid", JSONObject(), token)
        if (answer.opt("free") == true) {
            return Paid(free = true)
        }
        if (answer.opt("free") != false) {
            throw ModelException("bad", server = true)
        }
        val buyer = answer.opt("buyer") as? String
        val uuid = Regex("[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}")
        if (buyer == null || !uuid.matches(buyer)) {
            throw ModelException("bad", server = true)
        }
        val sizes = answer.opt("sizes") as? JSONObject ?: throw ModelException("bad", server = true)
        whole(sizes.opt("month"))
        whole(sizes.opt("pack"))
        val until = if (answer.opt("until") === JSONObject.NULL) null else whole(answer.opt("until"))
        return Paid(false, until, whole(answer.opt("month")), whole(answer.opt("pack")))
    }

    private fun whole(value: Any?): Long {
        if (value !is Number) {
            throw ModelException("bad", server = true)
        }
        return try {
            value.toString().toBigDecimal().longValueExact().takeIf { it >= 0 }
                ?: throw ModelException("bad", server = true)
        } catch (_: Exception) {
            throw ModelException("bad", server = true)
        }
    }

    fun leave(token: String): Boolean = end("leave", token)

    fun forget(token: String): Boolean = end("forget", token)

    private fun end(path: String, token: String): Boolean {
        return try {
            post(path, JSONObject(), token).status in setOf(200, 401)
        } catch (_: Exception) {
            false
        }
    }

    /** `current` is looked at before each request. Once it says no, the ask is called off and nothing is sent. */
    fun models(token: String, current: () -> Boolean = { true }): List<Model> = listOf("claude", "gpt").map { name ->
        Model(name, server = true) { _, user ->
            if (!current()) {
                throw ModelException("timeout", server = true)
            }
            val answer = answer("ask", JSONObject().put("by", name).put("message", user), token)
            if (answer.has("why")) {
                val why = answer.opt("why") as? String
                val known = setOf("auth", "pay", "limit", "down", "bad", "timeout", "refused", "cut", "empty")
                // A word that is not one of these says nothing about a model. The answer can't be read.
                throw if (why in known) ModelException(why!!) else ModelException("bad", server = true)
            }
            (answer.opt("text") as? String)?.jsTrim()?.takeIf { it.isNotEmpty() }
                ?: throw ModelException("bad", server = true)
        }
    }
}
