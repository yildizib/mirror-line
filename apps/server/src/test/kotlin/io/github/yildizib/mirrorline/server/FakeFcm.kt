package io.github.yildizib.mirrorline.server

import com.sun.net.httpserver.HttpExchange
import com.sun.net.httpserver.HttpServer
import io.github.yildizib.mirrorline.delivery.domain.DeliveryDevice
import io.github.yildizib.mirrorline.server.pairing.infrastructure.FcmWakeSender
import io.github.yildizib.mirrorline.server.pairing.infrastructure.WakeRegistrations
import io.github.yildizib.mirrorline.server.pairing.infrastructure.WakeResult
import io.github.yildizib.mirrorline.server.pairing.infrastructure.WakeSender
import java.net.InetSocketAddress
import java.net.URI
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.CopyOnWriteArrayList
import java.util.concurrent.atomic.AtomicReference

internal class FakeFcm :
    WakeRegistrations,
    WakeSender,
    AutoCloseable {
    private val tokens = ConcurrentHashMap<String, String>()
    private val response = AtomicReference(Reply(200, """{"name":"projects/fixture/messages/1"}"""))
    val requests = CopyOnWriteArrayList<Request>()
    private val server =
        HttpServer.create(InetSocketAddress("127.0.0.1", 0), 0).apply {
            createContext("/v1/projects/fixture/messages:send", ::respond)
            start()
        }
    private val endpoint = URI.create("http://127.0.0.1:${server.address.port}/v1/projects/fixture/messages:send")
    private val sender = FcmWakeSender(endpoint, { "fixture-bearer" })

    fun register(
        deviceId: String,
        token: String,
    ) {
        tokens[deviceId] = token
    }

    fun registration(deviceId: String): String? = tokens[deviceId]

    fun respondWith(
        status: Int,
        body: String,
    ) {
        response.set(Reply(status, body))
    }

    override fun tokenFor(recipient: DeliveryDevice): String? = registration(recipient.deviceId)

    override fun removeInvalidToken(
        recipient: DeliveryDevice,
        token: String,
    ) {
        tokens.remove(recipient.deviceId, token)
    }

    override fun wake(token: String): WakeResult = sender.wake(token)

    override fun close() {
        server.stop(0)
    }

    private fun respond(exchange: HttpExchange) {
        exchange.use {
            val body = exchange.requestBody.bufferedReader().readText()
            requests.add(Request(exchange.requestMethod, exchange.requestHeaders.getFirst("Authorization"), body))
            val reply = response.get()
            val bytes = reply.body.encodeToByteArray()
            exchange.sendResponseHeaders(reply.status, bytes.size.toLong())
            exchange.responseBody.write(bytes)
        }
    }

    data class Request(
        val method: String,
        val authorization: String?,
        val body: String,
    )

    private data class Reply(
        val status: Int,
        val body: String,
    )
}
