package com.clupai.force.engine.core

import java.io.ByteArrayInputStream
import java.io.ByteArrayOutputStream
import java.io.IOException
import java.io.InputStream
import java.io.OutputStream
import java.net.SocketTimeoutException
import java.net.URI
import java.security.cert.Certificate
import javax.net.ssl.HttpsURLConnection
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Test

private const val KEY = "sk-test-not-a-real-key"

// Stands in for the network. Nothing leaves this machine.
private class Line(private val status: Int, private val answer: InputStream) :
    HttpsURLConnection(URI.create("https://example.invalid/").toURL()) {
    val sent = ByteArrayOutputStream()
    var read = false

    override fun getResponseCode(): Int = status

    override fun getOutputStream(): OutputStream = sent

    override fun getInputStream(): InputStream {
        read = true
        return answer
    }

    override fun connect() = Unit

    override fun disconnect() = Unit

    override fun usingProxy(): Boolean = false

    override fun getCipherSuite(): String = ""

    override fun getLocalCertificates(): Array<Certificate>? = null

    override fun getServerCertificates(): Array<Certificate> = emptyArray()
}

private class Broken(private val error: IOException) : InputStream() {
    override fun read(): Int = throw error
}

class WebTest {
    private fun words(text: String) = ByteArrayInputStream(text.toByteArray())

    @Test
    fun aRedirectIsTheAnswerAndIsNeverFollowed() {
        for (status in listOf(301, 302, 303, 307, 308)) {
            val line = Line(status, words("moved"))
            assertEquals(Reply(status, ""), Models.request(line, mapOf("x-api-key" to KEY), "{}", 1000))
            assertFalse(line.instanceFollowRedirects)
            assertFalse(line.useCaches)
            assertFalse(line.read)
        }
    }

    @Test
    fun theStatusIsJudgedBeforeTheBody() {
        for (status in listOf(401, 402, 429, 500)) {
            val line = Line(status, Broken(SocketTimeoutException()))
            assertEquals(Reply(status, ""), Models.request(line, emptyMap(), "{}", 1000))
            assertFalse(line.read)
        }
    }

    @Test
    fun sendsTheBodyAndReadsTheAnswer() {
        val line = Line(200, words("""{"ok":"yes"}"""))
        val reply = Models.request(line, mapOf("x-api-key" to KEY), """{"ask":"é"}""", 1000)
        assertEquals(Reply(200, """{"ok":"yes"}"""), reply)
        assertEquals("POST", line.requestMethod)
        assertEquals(KEY, line.getRequestProperty("x-api-key"))
        assertEquals("""{"ask":"é"}""", line.sent.toString(Charsets.UTF_8))
        assertEquals(1000, line.connectTimeout)
        assertEquals(1000, line.readTimeout)
    }

    @Test
    fun anAnswerThatStopsIsUnreadableOrOutOfTime() {
        val stopped = Line(200, Broken(IOException("reset")))
        assertEquals(Reply(200, ""), Models.request(stopped, emptyMap(), "{}", 1000))
        val slow = Line(200, Broken(SocketTimeoutException("read timed out")))
        assertThrows(SocketTimeoutException::class.java) { Models.request(slow, emptyMap(), "{}", 1000) }
    }

    @Test
    fun anAskThatWasCalledOffSendsNothing() {
        Thread.currentThread().interrupt()
        try {
            // The address is this machine's own, and is never reached.
            assertThrows(SocketTimeoutException::class.java) {
                Models.web.post("https://127.0.0.1:9/", emptyMap(), "{}", 1000)
            }
            assertTrue(Thread.currentThread().isInterrupted)
        } finally {
            Thread.interrupted()
        }
    }
}
