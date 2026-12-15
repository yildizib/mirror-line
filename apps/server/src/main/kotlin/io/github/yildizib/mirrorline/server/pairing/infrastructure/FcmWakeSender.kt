package io.github.yildizib.mirrorline.server.pairing.infrastructure

import tools.jackson.core.JacksonException
import tools.jackson.databind.json.JsonMapper
import java.io.IOException
import java.net.URI
import java.net.http.HttpClient
import java.net.http.HttpRequest
import java.net.http.HttpResponse
import java.time.Duration

internal fun interface WakeSender {
    fun wake(token: String): WakeResult
}

internal enum class WakeResult { Accepted, InvalidToken, Unavailable }

/** The provider receives the registration token and a constant sync marker. */
internal class FcmWakeSender(
    private val endpoint: URI,
    private val accessToken: () -> String?,
    private val http: HttpClient = HttpClient.newBuilder().connectTimeout(FCM_TIMEOUT).build(),
) : WakeSender {
    private val json = JsonMapper.shared()

    override fun wake(token: String): WakeResult {
        val bearer = accessToken() ?: return WakeResult.Unavailable
        val body = json.writeValueAsString(mapOf("message" to mapOf("token" to token, "data" to mapOf("wake" to "1"))))
        val request =
            HttpRequest
                .newBuilder(endpoint)
                .timeout(FCM_TIMEOUT)
                .header("Authorization", "Bearer $bearer")
                .header("Content-Type", "application/json")
                .POST(HttpRequest.BodyPublishers.ofString(body))
                .build()
        return try {
            val response = http.send(request, HttpResponse.BodyHandlers.ofString())
            when {
                response.statusCode() in HTTP_SUCCESS -> WakeResult.Accepted
                response.statusCode() == HTTP_NOT_FOUND && unregistered(response.body()) -> WakeResult.InvalidToken
                else -> WakeResult.Unavailable
            }
        } catch (_: IOException) {
            WakeResult.Unavailable
        } catch (_: InterruptedException) {
            Thread.currentThread().interrupt()
            WakeResult.Unavailable
        }
    }

    private fun unregistered(error: String): Boolean =
        try {
            val details = json.readTree(error)?.path("error")?.path("details")
            details?.any {
                it.path("@type").asString() == FCM_ERROR && it.path("errorCode").asString() == "UNREGISTERED"
            } == true
        } catch (_: JacksonException) {
            false
        }

    companion object {
        fun forProject(
            project: String,
            accessToken: () -> String?,
        ): FcmWakeSender {
            require(FCM_PROJECT.matches(project))
            val endpoint = URI.create("https://fcm.googleapis.com/v1/projects/$project/messages:send")
            return FcmWakeSender(endpoint, accessToken)
        }
    }
}

private val HTTP_SUCCESS = 200..299
private const val HTTP_NOT_FOUND = 404
private val FCM_TIMEOUT = Duration.ofSeconds(3)
private val FCM_PROJECT = Regex("[a-z][a-z0-9-]{4,28}[a-z0-9]")
private const val FCM_ERROR = "type.googleapis.com/google.firebase.fcm.v1.FcmError"
