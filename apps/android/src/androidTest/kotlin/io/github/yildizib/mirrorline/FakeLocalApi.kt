package io.github.yildizib.mirrorline

import java.io.ByteArrayOutputStream
import java.io.IOException
import java.io.InputStream
import java.io.OutputStream
import java.net.HttpURLConnection
import java.net.URL

/** One scripted reply of the fake local API. Use synthetic values only. */
internal class FakeReply(
    val status: Int = HttpURLConnection.HTTP_OK,
    val body: String = "",
    val headers: Map<String, String> = emptyMap(),
    val failure: IOException? = null,
)

/**
 * A fake local API server for the adapter tests. [open] is the injected connection opener: it records the path each
 * adapter asks for and hands back an in-memory connection, so no socket is opened.
 */
internal class FakeLocalApi(
    private val reply: FakeReply,
) {
    val paths = mutableListOf<String>()
    val connections = mutableListOf<FakeApiConnection>()

    val open: (String) -> HttpURLConnection = { path ->
        paths += path
        FakeApiConnection(reply).also { connections += it }
    }

    val sentBody: String get() {
        val sent = connections.single().sentBytes
        return sent.toByteArray().decodeToString()
    }
}

internal class FakeApiConnection(
    private val reply: FakeReply,
) : HttpURLConnection(URL("http://localhost")) {
    val requestHeaders = mutableMapOf<String, String>()
    val sentBytes = ByteArrayOutputStream()

    override fun connect() = Unit

    override fun disconnect() = Unit

    override fun usingProxy(): Boolean = false

    override fun setRequestProperty(
        key: String,
        value: String,
    ) {
        requestHeaders[key] = value
    }

    override fun getOutputStream(): OutputStream {
        reply.failure?.let { throw it }
        return sentBytes
    }

    override fun getResponseCode(): Int {
        reply.failure?.let { throw it }
        return reply.status
    }

    override fun getInputStream(): InputStream = reply.body.byteInputStream()

    override fun getHeaderField(name: String): String? = reply.headers[name]
}
