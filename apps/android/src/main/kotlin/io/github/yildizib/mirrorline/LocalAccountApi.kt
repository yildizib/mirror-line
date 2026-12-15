package io.github.yildizib.mirrorline

import io.github.yildizib.mirrorline.client.account.application.PrimarySession
import io.github.yildizib.mirrorline.client.account.application.Registration
import io.github.yildizib.mirrorline.client.account.application.RegistrationOutcome
import io.github.yildizib.mirrorline.client.account.application.SignIn
import io.github.yildizib.mirrorline.client.account.application.SignInOutcome
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.json.JSONException
import org.json.JSONObject
import java.io.IOException
import java.net.HttpURLConnection
import java.net.URI

private const val LOCAL_ACCOUNTS_URL = "http://10.0.2.2:8080/api/v1/accounts"
private const val REQUEST_TIMEOUT_MILLIS = 5_000
private const val HTTP_TOO_MANY_REQUESTS = 429

internal class LocalAccountApi(
    private val installationId: String,
) : Registration,
    SignIn {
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
        return send("/sign-in", body, SignInOutcome.Unavailable) { connection ->
            when (connection.responseCode) {
                HttpURLConnection.HTTP_OK -> parseSession(connection)
                HttpURLConnection.HTTP_UNAUTHORIZED -> SignInOutcome.Rejected
                HttpURLConnection.HTTP_CONFLICT -> SignInOutcome.ApprovalRequired
                HTTP_TOO_MANY_REQUESTS -> SignInOutcome.RateLimited(connection.getHeaderFieldLong("Retry-After", 1))
                else -> SignInOutcome.Unavailable
            }
        }
    }

    private fun parseSession(connection: HttpURLConnection): SignInOutcome =
        try {
            val json = connection.inputStream.bufferedReader().use { JSONObject(it.readText()) }
            val access = json.getString("accessToken")
            val refresh = json.getString("refreshToken")
            if (access.isBlank() || refresh.isBlank()) {
                SignInOutcome.Unavailable
            } else {
                SignInOutcome.Accepted(PrimarySession(access, refresh))
            }
        } catch (_: JSONException) {
            SignInOutcome.Unavailable
        }

    private suspend fun submit(
        path: String,
        body: JSONObject,
        rejected: RegistrationOutcome,
    ): RegistrationOutcome =
        send(path, body, RegistrationOutcome.Unavailable) { connection ->
            when (connection.responseCode) {
                HttpURLConnection.HTTP_ACCEPTED, HttpURLConnection.HTTP_NO_CONTENT -> RegistrationOutcome.Accepted
                HttpURLConnection.HTTP_BAD_REQUEST -> rejected
                HTTP_TOO_MANY_REQUESTS -> RegistrationOutcome.RateLimited
                else -> RegistrationOutcome.Unavailable
            }
        }

    private suspend fun <T> send(
        path: String,
        body: JSONObject,
        unavailable: T,
        respond: (HttpURLConnection) -> T,
    ): T =
        withContext(Dispatchers.IO) {
            val connection = URI.create("$LOCAL_ACCOUNTS_URL$path").toURL().openConnection() as HttpURLConnection
            try {
                connection.requestMethod = "POST"
                connection.instanceFollowRedirects = false
                connection.connectTimeout = REQUEST_TIMEOUT_MILLIS
                connection.readTimeout = REQUEST_TIMEOUT_MILLIS
                connection.doOutput = true
                connection.setRequestProperty("Content-Type", "application/json")
                connection.outputStream.use { it.write(body.toString().encodeToByteArray()) }
                respond(connection)
            } catch (_: IOException) {
                unavailable
            } finally {
                connection.disconnect()
            }
        }
}
