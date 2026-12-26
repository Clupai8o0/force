package com.clupai.force.engine.core

import com.sun.net.httpserver.HttpExchange
import com.sun.net.httpserver.HttpServer
import java.io.ByteArrayInputStream
import java.io.ByteArrayOutputStream
import java.io.IOException
import java.io.InputStream
import java.io.OutputStream
import java.net.HttpURLConnection
import java.net.InetSocketAddress
import java.net.SocketTimeoutException
import java.net.URI
import java.security.cert.Certificate
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicInteger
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
    val opened = CountDownLatch(1)
    var read = false

    override fun getResponseCode(): Int = status

    override fun getOutputStream(): OutputStream {
        opened.countDown()
        return sent
    }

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

    private fun withServer(handle: (HttpExchange) -> Unit, test: (HttpServer) -> Unit) {
        val server = HttpServer.create(InetSocketAddress("127.0.0.1", 0), 0)
        try {
            server.createContext("/") { exchange ->
                try {
                    handle(exchange)
                } finally {
                    exchange.close()
                }
            }
            server.start()
            test(server)
        } finally {
            server.stop(0)
        }
    }

    private fun address(server: HttpServer): String = "http://127.0.0.1:${server.address.port}/"

    private fun connection(server: HttpServer): HttpURLConnection =
        URI.create(address(server)).toURL().openConnection() as HttpURLConnection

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
        val line = Line(200, words("{}"))
        Thread.currentThread().interrupt()
        try {
            assertThrows(SocketTimeoutException::class.java) {
                Models.timedRequest(line, mapOf("x-api-key" to KEY), "{}", 1000)
            }
            // The mark is left for whoever called. It is taken off here so the wait below can wait.
            assertTrue(Thread.interrupted())
            // A request started by mistake would open the line on a thread of its own. Give it time to.
            assertFalse(line.opened.await(300, TimeUnit.MILLISECONDS))
            assertEquals(0, line.sent.size())
        } finally {
            Thread.interrupted()
        }
    }

    @Test(timeout = 10000)
    fun aLocalRedirectNeverReachesTheOtherServer() {
        val redirected = AtomicInteger()
        val received = AtomicInteger()
        withServer({ exchange ->
            redirected.incrementAndGet()
            exchange.sendResponseHeaders(200, -1)
        }) { target ->
            withServer({ exchange ->
                received.incrementAndGet()
                exchange.requestBody.use { it.readBytes() }
                exchange.responseHeaders.add("Location", address(target))
                exchange.sendResponseHeaders(302, -1)
            }) { source ->
                assertEquals(Reply(302, ""), Models.timedRequest(
                    connection(source), mapOf("x-api-key" to KEY), "{}", 5000,
                ))
                assertEquals(1, received.get())
                assertEquals(0, redirected.get())
            }
        }
        assertEquals(0, redirected.get())
    }

    @Test(timeout = 10000)
    fun aLocalFailureReturnsWithoutWaitingForItsUnfinishedBody() {
        val finish = CountDownLatch(1)
        withServer({ exchange ->
            exchange.requestBody.use { it.readBytes() }
            exchange.sendResponseHeaders(401, 0)
            exchange.responseBody.flush()
            finish.await()
        }) { server ->
            try {
                val start = System.nanoTime()
                assertEquals(Reply(401, ""), Models.timedRequest(connection(server), emptyMap(), "{}", 5000))
                val elapsed = TimeUnit.NANOSECONDS.toMillis(System.nanoTime() - start)
                assertTrue("Status took ${elapsed}ms", elapsed < 3000)
                assertEquals(1L, finish.count)
            } finally {
                finish.countDown()
            }
        }
    }

    @Test(timeout = 10000)
    fun theWholeCallTimesOutEvenWhileBytesKeepArriving() {
        val finish = CountDownLatch(1)
        val sent = AtomicInteger()
        withServer({ exchange ->
            exchange.requestBody.use { it.readBytes() }
            exchange.sendResponseHeaders(200, 0)
            try {
                do {
                    exchange.responseBody.write('x'.code)
                    exchange.responseBody.flush()
                    sent.incrementAndGet()
                } while (!finish.await(50, TimeUnit.MILLISECONDS))
            } catch (_: IOException) {
                // The timed-out caller closes its stream.
            }
        }) { server ->
            try {
                val start = System.nanoTime()
                assertThrows(SocketTimeoutException::class.java) {
                    Models.timedRequest(connection(server), emptyMap(), "{}", 400)
                }
                val elapsed = TimeUnit.NANOSECONDS.toMillis(System.nanoTime() - start)
                assertTrue("Deadline ended early at ${elapsed}ms", elapsed >= 250)
                assertTrue("Deadline took ${elapsed}ms", elapsed < 3000)
                assertTrue("The server must keep sending bytes", sent.get() >= 3)
            } finally {
                finish.countDown()
            }
        }
    }

    @Test(timeout = 10000)
    fun anAlreadyInterruptedLocalCallSendsNothing() {
        val received = AtomicInteger()
        withServer({ exchange ->
            received.incrementAndGet()
            exchange.sendResponseHeaders(200, -1)
        }) { server ->
            val line = connection(server)
            Thread.currentThread().interrupt()
            try {
                assertThrows(SocketTimeoutException::class.java) {
                    Models.timedRequest(line, mapOf("x-api-key" to KEY), "{}", 1000)
                }
                assertTrue(Thread.currentThread().isInterrupted)
                assertEquals(0, received.get())
            } finally {
                Thread.interrupted()
            }
        }
        assertEquals(0, received.get())
    }

    @Test(timeout = 10000)
    fun theShippedFetcherStillRefusesPlainHttp() {
        val received = AtomicInteger()
        withServer({ exchange ->
            received.incrementAndGet()
            exchange.sendResponseHeaders(200, -1)
        }) { server ->
            assertThrows(IOException::class.java) {
                Models.web.post(address(server), mapOf("x-api-key" to KEY), "{}", 1000)
            }
            assertEquals(0, received.get())
        }
        assertEquals(0, received.get())
    }
}
