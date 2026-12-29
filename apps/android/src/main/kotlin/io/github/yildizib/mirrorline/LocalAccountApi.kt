package io.github.yildizib.mirrorline

import io.github.yildizib.mirrorline.client.account.application.PrimarySession
import io.github.yildizib.mirrorline.client.account.application.Registration
import io.github.yildizib.mirrorline.client.account.application.RegistrationOutcome
import io.github.yildizib.mirrorline.client.account.application.RestoreSession
import io.github.yildizib.mirrorline.client.account.application.SessionGateway
import io.github.yildizib.mirrorline.client.account.application.SessionStatus
import io.github.yildizib.mirrorline.client.account.application.SignIn
import io.github.yildizib.mirrorline.client.account.application.SignInOutcome
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.json.JSONException
import org.json.JSONObject
import java.io.IOException
import java.net.HttpURLConnection
import java.net.URI

private const val LOCAL_API_URL = "http://10.0.2.2:8080/api/v1"
private const val REQUEST_TIMEOUT_MILLIS = 5_000
private const val HTTP_TOO_MANY_REQUESTS = 429

internal class LocalAccountApi(
    private val installationId: String,
    private val open: (String) -> HttpURLConnection = ::openLocalApi,
) : Registration,
    SignIn,
    SessionGateway {
    override suspend fun register(
        email: String,
        password: String,
    ): RegistrationOutcome {
        val body = JSONObject().put("email", email).put("password", password)
        return submit("", body, RegistrationOutcome.InvalidDetails)
    }

    override suspend fun verify(
        email: String,
        code: String,
    ): RegistrationOutcome =
        submit(
            "/email-verification",
            JSONObject().put("email", email).put("code", code),
            RegistrationOutcome.InvalidCode,
        )

    override suspend fun resend(email: String): RegistrationOutcome =
        submit("/email-verification/resend", JSONObject().put("email", email), RegistrationOutcome.InvalidDetails)

    override suspend fun signIn(
        email: String,
        password: String,
    ): SignInOutcome {
        val body = JSONObject().put("email", email).put("password", password).put("installationId", installationId)
        val request = ApiRequest(body = body)
        return sendLocalAccountRequest("/sign-in", SignInOutcome.Unavailable, request, open) { connection ->
            when (connection.responseCode) {
                HttpURLConnection.HTTP_OK -> {
                    parseSession(connection)?.let(SignInOutcome::Accepted) ?: SignInOutcome.Unavailable
                }

                HttpURLConnection.HTTP_UNAUTHORIZED -> {
                    SignInOutcome.Rejected
                }

                HttpURLConnection.HTTP_CONFLICT -> {
                    SignInOutcome.ApprovalRequired
                }

                HTTP_TOO_MANY_REQUESTS -> {
                    SignInOutcome.RateLimited(connection.getHeaderFieldLong("Retry-After", 1))
                }

                else -> {
                    SignInOutcome.Unavailable
                }
            }
        }
    }

    override suspend fun check(accessToken: String): SessionStatus =
        sendLocalAccountRequest("/session", SessionStatus.Unavailable, ApiRequest("GET", accessToken), open, ::status)

    override suspend fun refresh(refreshToken: String): RestoreSession =
        sendLocalAccountRequest(
            "/session/refresh",
            RestoreSession.Unavailable,
            ApiRequest(token = refreshToken),
            open,
        ) { connection ->
            when (connection.responseCode) {
                HttpURLConnection.HTTP_OK -> {
                    val session = parseSession(connection)
                    if (session == null) RestoreSession.Unavailable else RestoreSession.Active(session)
                }

                HttpURLConnection.HTTP_UNAUTHORIZED -> {
                    RestoreSession.SignedOut
                }

                else -> {
                    RestoreSession.Unavailable
                }
            }
        }

    override suspend fun revoke(refreshToken: String): SessionStatus =
        sendLocalAccountRequest(
            "/session",
            SessionStatus.Unavailable,
            ApiRequest("DELETE", refreshToken),
            open,
            ::status,
        )

    private fun status(connection: HttpURLConnection): SessionStatus =
        when (connection.responseCode) {
            HttpURLConnection.HTTP_NO_CONTENT -> SessionStatus.Accepted
            HttpURLConnection.HTTP_UNAUTHORIZED -> SessionStatus.Rejected
            else -> SessionStatus.Unavailable
        }

    private fun parseSession(connection: HttpURLConnection): PrimarySession? =
        try {
            val json = connection.inputStream.bufferedReader().use { JSONObject(it.readText()) }
            val access = json.getString("accessToken")
            val refresh = json.getString("refreshToken")
            if (access.isBlank() || refresh.isBlank()) {
                null
            } else {
                PrimarySession(access, refresh)
            }
        } catch (_: JSONException) {
            null
        }

    private suspend fun submit(
        path: String,
        body: JSONObject,
        rejected: RegistrationOutcome,
    ): RegistrationOutcome =
        sendLocalAccountRequest(path, RegistrationOutcome.Unavailable, ApiRequest(body = body), open) { connection ->
            when (connection.responseCode) {
                HttpURLConnection.HTTP_ACCEPTED, HttpURLConnection.HTTP_NO_CONTENT -> RegistrationOutcome.Accepted
                HttpURLConnection.HTTP_BAD_REQUEST -> rejected
                HTTP_TOO_MANY_REQUESTS -> RegistrationOutcome.RateLimited
                else -> RegistrationOutcome.Unavailable
            }
        }
}

internal suspend fun <T> sendLocalAccountRequest(
    path: String,
    unavailable: T,
    request: ApiRequest,
    open: (String) -> HttpURLConnection,
    respond: (HttpURLConnection) -> T,
): T = sendLocalRequest("/accounts$path", unavailable, request, open, respond)

internal suspend fun <T> sendLocalRequest(
    path: String,
    unavailable: T,
    request: ApiRequest,
    open: (String) -> HttpURLConnection = ::openLocalApi,
    respond: (HttpURLConnection) -> T,
): T =
    withContext(Dispatchers.IO) {
        val connection = open(path)
        try {
            connection.requestMethod = request.method
            connection.instanceFollowRedirects = false
            connection.connectTimeout = REQUEST_TIMEOUT_MILLIS
            connection.readTimeout = request.readTimeoutMillis
            request.token?.let { connection.setRequestProperty("Authorization", "Bearer $it") }
            request.body?.let { body ->
                connection.doOutput = true
                connection.setRequestProperty("Content-Type", "application/json")
                val bytes = body.toString().encodeToByteArray()
                if (request.oneShot) connection.setFixedLengthStreamingMode(bytes.size)
                connection.outputStream.use { it.write(bytes) }
            }
            respond(connection)
        } catch (_: IOException) {
            unavailable
        } finally {
            connection.disconnect()
        }
    }

internal fun openLocalApi(path: String): HttpURLConnection {
    val endpoint = URI.create("$LOCAL_API_URL$path").toURL()
    return endpoint.openConnection() as HttpURLConnection
}

internal class ApiRequest(
    val method: String = "POST",
    val token: String? = null,
    val body: JSONObject? = null,
    val oneShot: Boolean = false,
    val readTimeoutMillis: Int = REQUEST_TIMEOUT_MILLIS,
)
