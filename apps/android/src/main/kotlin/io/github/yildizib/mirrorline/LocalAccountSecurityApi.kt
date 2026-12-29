package io.github.yildizib.mirrorline

import io.github.yildizib.mirrorline.client.account.application.AccountSecurity
import io.github.yildizib.mirrorline.client.account.application.SecurityAddress
import io.github.yildizib.mirrorline.client.account.application.SecurityConfirmation
import io.github.yildizib.mirrorline.client.account.application.SecurityOperation
import io.github.yildizib.mirrorline.client.account.application.SecurityOutcome
import org.json.JSONObject
import java.net.HttpURLConnection

private const val HTTP_RATE_LIMITED = 429

internal class LocalAccountSecurityApi(
    private val open: (String) -> HttpURLConnection = ::openLocalApi,
) : AccountSecurity {
    override suspend fun requestCode(
        operation: SecurityOperation,
        address: SecurityAddress,
        accessToken: String?,
    ): SecurityOutcome = submit(operation, "code", address.json(), accessToken)

    override suspend fun confirm(
        operation: SecurityOperation,
        request: SecurityConfirmation,
        accessToken: String?,
    ): SecurityOutcome {
        val body =
            request.address
                .json()
                .put("currentPassword", request.currentPassword)
                .put("newPassword", request.newPassword)
                .put("currentAddressCode", request.currentAddressCode)
                .put("newAddressCode", request.newAddressCode)
        return submit(operation, "confirm", body, accessToken)
    }

    private suspend fun submit(
        operation: SecurityOperation,
        step: String,
        body: JSONObject,
        access: String?,
    ): SecurityOutcome =
        sendLocalAccountRequest(
            "/security/${operation.path}/$step",
            SecurityOutcome.Unavailable,
            ApiRequest(token = access, body = body),
            open,
        ) {
            when (it.responseCode) {
                HttpURLConnection.HTTP_ACCEPTED, HttpURLConnection.HTTP_NO_CONTENT -> SecurityOutcome.Accepted
                HttpURLConnection.HTTP_BAD_REQUEST, HttpURLConnection.HTTP_UNAUTHORIZED -> SecurityOutcome.Rejected
                HTTP_RATE_LIMITED -> SecurityOutcome.RateLimited
                else -> SecurityOutcome.Unavailable
            }
        }

    private fun SecurityAddress.json(): JSONObject = JSONObject().put("email", email).put("newEmail", newEmail)

    private val SecurityOperation.path: String
        get() =
            when (this) {
                SecurityOperation.ResetPassword -> "reset-password"
                SecurityOperation.ChangePassword -> "change-password"
                SecurityOperation.ChangeEmail -> "change-email"
                SecurityOperation.DeleteAccount -> "delete"
                SecurityOperation.RecoverAccount -> "recover"
            }
}
