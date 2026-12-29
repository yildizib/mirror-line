package io.github.yildizib.mirrorline

import java.net.HttpURLConnection
import java.util.concurrent.CopyOnWriteArrayList

/** One request the fake account server received: [body] is what the adapter wrote, [authorization] its header. */
internal class RecordedRequest(
    val method: String,
    val path: String,
    val authorization: String?,
    val body: String,
) {
    override fun toString() = "$method $path"
}

/**
 * A fake account server for device tests. It is injected through the adapters' `open` parameter, so the real
 * adapters run against it and no socket is opened. Replies are scripted per path, because the adapter chooses the
 * method only after it opens the connection. An unscripted path answers 404 and is recorded like any other request,
 * so a test that compares [requests] fails on it. Test sources only; use synthetic values.
 */
internal class FakeAccountServer {
    private val scripts = mutableMapOf<String, ArrayDeque<FakeReply>>()
    private val opened = CopyOnWriteArrayList<Pair<String, FakeApiConnection>>()

    /** Answers [path] with [replies] in order; the last reply repeats. */
    fun script(
        path: String,
        vararg replies: FakeReply,
    ) {
        synchronized(scripts) { scripts[path] = ArrayDeque(replies.toList()) }
    }

    val open: (String) -> HttpURLConnection = { path ->
        FakeApiConnection(next(path)).also { opened += path to it }
    }

    /** Every request so far, oldest first, as the adapters sent it. */
    val requests: List<RecordedRequest>
        get() =
            opened.map { (path, connection) ->
                RecordedRequest(
                    method = connection.requestMethod,
                    path = path,
                    authorization = connection.requestHeaders["Authorization"],
                    body = connection.sentBytes.toByteArray().decodeToString(),
                )
            }

    private fun next(path: String): FakeReply =
        synchronized(scripts) {
            val queue = scripts[path] ?: return FakeReply(HttpURLConnection.HTTP_NOT_FOUND)
            if (queue.size > 1) queue.removeFirst() else queue.first()
        }
}
