package io.github.yildizib.mirrorline.client.account.application

enum class SecurityOperation(
    val signedIn: Boolean,
    val needsNewPassword: Boolean = false,
) {
    ResetPassword(false, needsNewPassword = true),
    ChangePassword(true, needsNewPassword = true),
    ChangeEmail(true),
    DeleteAccount(true),
    RecoverAccount(false),
}

class SecurityAddress(
    val email: String,
    val newEmail: String? = null,
)

class SecurityConfirmation(
    val address: SecurityAddress,
    val currentPassword: String?,
    val newPassword: String?,
    val currentAddressCode: String,
    val newAddressCode: String?,
)

enum class SecurityOutcome { Accepted, Rejected, RateLimited, Unavailable }

interface AccountSecurity {
    suspend fun requestCode(
        operation: SecurityOperation,
        address: SecurityAddress,
        accessToken: String?,
    ): SecurityOutcome

    suspend fun confirm(
        operation: SecurityOperation,
        request: SecurityConfirmation,
        accessToken: String?,
    ): SecurityOutcome
}
