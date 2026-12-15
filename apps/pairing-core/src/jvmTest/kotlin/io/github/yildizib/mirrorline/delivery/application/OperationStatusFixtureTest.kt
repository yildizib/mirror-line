package io.github.yildizib.mirrorline.delivery.application

import com.sun.net.httpserver.HttpExchange
import com.sun.net.httpserver.HttpServer
import io.github.yildizib.mirrorline.sms.application.SmsActionResult
import io.github.yildizib.mirrorline.sms.application.SmsOnlineActionTransport
import io.github.yildizib.mirrorline.sms.application.SmsOnlineActions
import io.github.yildizib.mirrorline.sms.domain.SmsAction
import io.github.yildizib.mirrorline.sms.domain.SmsActionScope
import io.github.yildizib.mirrorline.sms.domain.SmsActionStatus
import io.github.yildizib.mirrorline.sms.domain.SmsDestination
import io.github.yildizib.mirrorline.sms.domain.SmsOperation
import io.github.yildizib.mirrorline.sms.domain.SmsPermission
import io.github.yildizib.mirrorline.sms.domain.SmsSim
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
import java.util.concurrent.CompletableFuture
import java.util.concurrent.CopyOnWriteArrayList
import java.util.concurrent.atomic.AtomicBoolean
import kotlin.coroutines.Continuation
import kotlin.coroutines.EmptyCoroutineContext
import kotlin.coroutines.startCoroutine
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

class OperationStatusFixtureTest {
    @Test
    fun `lost result is recovered by operation ID without submitting or applying the action again`() =
        runExchange {
            val action = sampleAction()
            val operation = action.operation
            val operationId = UUID.fromString(operation.operationId)
            val effects = Files.createTempFile("mirrorline-operation-fixture-", ".log")
            try {
                SourceActionFixture(effects).use { source ->
                    val primary = SmsOnlineActions(LoopbackSmsTransport(source.origin))
                    assertEquals(SmsActionResult.Unavailable, primary.submit(action))
                    assertEquals(listOf(operationId.toString()), Files.readAllLines(effects))
                    assertEquals(SmsActionResult.Unavailable, primary.recover(operation))
                    val sent = SmsActionResult.Reported(operation, SmsActionStatus.Sent)
                    assertEquals(sent, primary.recover(operation))
                    assertEquals(sent, primary.recover(operation))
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
    fun `command attempted while Source is offline is not delivered after reconnect`() =
        runExchange {
            val action = sampleAction()
            val operation = action.operation
            val operationId = UUID.fromString(operation.operationId)
            val effects = Files.createTempFile("mirrorline-offline-action-fixture-", ".log")
            try {
                val origin = SourceActionFixture(effects).use { it.origin }
                val primary = SmsOnlineActions(LoopbackSmsTransport(origin))
                assertEquals(SmsActionResult.Offline, primary.submit(action))
                assertTrue(Files.readAllLines(effects).isEmpty())
                SourceActionFixture(effects, origin.port).use { reconnected ->
                    val unknown = SmsActionResult.Reported(operation, SmsActionStatus.Unknown)
                    assertEquals(unknown, primary.recover(operation))
                    assertEquals(listOf(RequestTrace("GET", operationId)), reconnected.requests)
                    assertTrue(Files.readAllLines(effects).isEmpty())
                    println("Source offline at submit; after reconnect: one GET, zero POSTs, zero synthetic effects.")
                }
            } finally {
                Files.deleteIfExists(effects)
            }
        }

    @Test
    fun `reports for another operation are discarded without a second submission`() =
        runExchange {
            val action = sampleAction()
            val unrelated = SmsActionResult.Reported(sampleAction().operation, SmsActionStatus.Sent)
            val primary =
                SmsOnlineActions(
                    object : SmsOnlineActionTransport {
                        override suspend fun submit(action: SmsAction): SmsActionResult = unrelated

                        override suspend fun status(operation: SmsOperation): SmsActionResult = unrelated
                    },
                )
            assertEquals(SmsActionResult.Unavailable, primary.submit(action))
            assertEquals(SmsActionResult.Unavailable, primary.recover(action.operation))
        }
}

private class LoopbackSmsTransport(
    private val source: URI,
) : SmsOnlineActionTransport {
    private val client = HttpClient.newBuilder().connectTimeout(Duration.ofSeconds(2)).build()

    override suspend fun submit(action: SmsAction): SmsActionResult = exchange(action.operation, "POST")

    override suspend fun status(operation: SmsOperation): SmsActionResult = exchange(operation, "GET")

    private fun exchange(
        operation: SmsOperation,
        method: String,
    ): SmsActionResult {
        val request =
            HttpRequest
                .newBuilder(source.resolve("/operations/${operation.operationId}"))
                .timeout(Duration.ofSeconds(3))
                .method(method, HttpRequest.BodyPublishers.noBody())
                .build()
        return try {
            val response = client.send(request, HttpResponse.BodyHandlers.discarding())
            when (response.statusCode()) {
                200 -> SmsActionResult.Reported(operation, SmsActionStatus.Sent)
                404 -> SmsActionResult.Reported(operation, SmsActionStatus.Unknown)
                else -> SmsActionResult.Unavailable
            }
        } catch (_: ConnectException) {
            SmsActionResult.Offline
        } catch (_: IOException) {
            SmsActionResult.Unavailable
        }
    }
}

private fun sampleAction(): SmsAction {
    val scope = SmsActionScope(randomId(), randomId(), randomId(), 1)
    val operation = SmsOperation(scope, randomId(), SmsPermission.Send)
    return SmsAction(operation, SmsSim(0, randomId()), SmsDestination.New("+12025550194"), "Fixture SMS")
}

private fun randomId(): String = UUID.randomUUID().toString()

private fun runExchange(block: suspend () -> Unit) {
    val finished = CompletableFuture<Unit>()
    block.startCoroutine(
        object : Continuation<Unit> {
            override val context = EmptyCoroutineContext

            override fun resumeWith(result: Result<Unit>) {
                result.fold(finished::complete, finished::completeExceptionally)
            }
        },
    )
    finished.get()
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
