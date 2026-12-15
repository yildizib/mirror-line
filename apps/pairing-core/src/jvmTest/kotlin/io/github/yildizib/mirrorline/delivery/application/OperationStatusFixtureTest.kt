package io.github.yildizib.mirrorline.delivery.application

import com.sun.net.httpserver.HttpExchange
import com.sun.net.httpserver.HttpServer
import java.io.IOException
import java.net.ConnectException
import java.net.InetSocketAddress
import java.net.URI
import java.net.http.HttpClient
import java.net.http.HttpRequest
import java.net.http.HttpResponse
import java.nio.file.Files
import java.nio.file.Path
import java.nio.file.StandardOpenOption.APPEND
import java.time.Duration
import java.util.UUID
import java.util.concurrent.CopyOnWriteArrayList
import java.util.concurrent.atomic.AtomicBoolean
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

class OperationStatusFixtureTest {
    @Test
    fun `lost result is recovered by operation ID without submitting or applying the action again`() {
        val operationId = UUID.randomUUID()
        val effects = Files.createTempFile("mirrorline-operation-fixture-", ".log")
        try {
            SourceActionFixture(effects).use { source ->
                val primary = PrimaryActionFixture(source.origin)
                val attempt = primary.submit(operationId)
                assertEquals(ActionStatus.Uncertain, attempt.status)
                assertEquals(listOf(operationId.toString()), Files.readAllLines(effects))
                assertEquals(ActionStatus.Uncertain, primary.readStatus(attempt))
                assertEquals(ActionStatus.Completed, primary.readStatus(attempt))
                assertEquals(ActionStatus.Completed, primary.readStatus(attempt))
                assertEquals(
                    listOf("POST", "GET", "GET", "GET").map { RequestTrace(it, operationId) },
                    source.requests,
                )
                assertEquals(listOf(operationId.toString()), Files.readAllLines(effects))
                println("One POST, three GETs for the same operationId, one durable synthetic effect.")
            }
        } finally {
            Files.deleteIfExists(effects)
        }
    }

    @Test
    fun `command attempted while Source is offline is not delivered after reconnect`() {
        val operationId = UUID.randomUUID()
        val effects = Files.createTempFile("mirrorline-offline-action-fixture-", ".log")
        try {
            val origin = SourceActionFixture(effects).use { it.origin }
            val primary = PrimaryActionFixture(origin)
            val attempt = primary.submit(operationId)
            assertEquals(ActionStatus.Offline, attempt.status)
            assertTrue(Files.readAllLines(effects).isEmpty())
            SourceActionFixture(effects, origin.port).use { reconnected ->
                assertEquals(ActionStatus.Unknown, primary.readStatus(attempt))
                assertEquals(listOf(RequestTrace("GET", operationId)), reconnected.requests)
                assertTrue(Files.readAllLines(effects).isEmpty())
                println("Source offline at submit; after reconnect: one GET, zero POSTs, zero synthetic effects.")
            }
        } finally {
            Files.deleteIfExists(effects)
        }
    }
}

private enum class ActionStatus { Offline, Uncertain, Completed, Unknown }

private data class ActionAttempt(
    val operationId: UUID,
    val status: ActionStatus,
)

private class PrimaryActionFixture(
    private val source: URI,
) {
    private val client = HttpClient.newBuilder().connectTimeout(Duration.ofSeconds(2)).build()

    fun submit(operationId: UUID): ActionAttempt = ActionAttempt(operationId, exchange(operationId, "POST"))

    fun readStatus(attempt: ActionAttempt): ActionStatus = exchange(attempt.operationId, "GET")

    private fun exchange(
        operationId: UUID,
        method: String,
    ): ActionStatus {
        val request =
            HttpRequest
                .newBuilder(source.resolve("/operations/$operationId"))
                .timeout(Duration.ofSeconds(3))
                .method(method, HttpRequest.BodyPublishers.noBody())
                .build()
        return try {
            val response = client.send(request, HttpResponse.BodyHandlers.discarding())
            when (response.statusCode()) {
                200 -> ActionStatus.Completed
                404 -> ActionStatus.Unknown
                else -> ActionStatus.Uncertain
            }
        } catch (_: ConnectException) {
            ActionStatus.Offline
        } catch (_: IOException) {
            ActionStatus.Uncertain
        }
    }
}

private data class RequestTrace(
    val method: String,
    val operationId: UUID,
)

private class SourceActionFixture(
    private val effects: Path,
    port: Int = 0,
) : AutoCloseable {
    val requests = CopyOnWriteArrayList<RequestTrace>()
    private val statusUnavailable = AtomicBoolean(false)
    private val server =
        HttpServer.create(InetSocketAddress("127.0.0.1", port), 0).apply {
            createContext("/operations/", ::handle)
            start()
        }

    val origin: URI get() = URI.create("http://127.0.0.1:${server.address.port}")

    override fun close() {
        server.stop(0)
    }

    private fun handle(exchange: HttpExchange) {
        exchange.use {
            val operationId = UUID.fromString(exchange.requestURI.path.substringAfterLast('/'))
            requests.add(RequestTrace(exchange.requestMethod, operationId))
            when (exchange.requestMethod) {
                "POST" -> {
                    // Record every invocation so a duplicate cannot be hidden by fixture deduplication.
                    Files.writeString(effects, "$operationId\n", APPEND)
                    statusUnavailable.set(true)
                    // Close without response headers after the effect has been written.
                }

                "GET" -> {
                    exchange.sendResponseHeaders(readStatus(operationId), -1)
                }

                else -> {
                    exchange.sendResponseHeaders(405, -1)
                }
            }
        }
    }

    private fun readStatus(operationId: UUID): Int =
        when {
            statusUnavailable.getAndSet(false) -> 503
            operationId.toString() in Files.readAllLines(effects) -> 200
            else -> 404
        }
}
