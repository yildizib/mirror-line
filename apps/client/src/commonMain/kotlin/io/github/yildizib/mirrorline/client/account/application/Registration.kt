package io.github.yildizib.mirrorline.client.account.application

interface Registration {
    suspend fun register(
        email: String,
        password: String,
    ): RegistrationOutcome

    suspend fun verify(
        email: String,
        code: String,
    ): RegistrationOutcome

    suspend fun resend(email: String): RegistrationOutcome
}

sealed interface RegistrationOutcome {
    data object Accepted : RegistrationOutcome

    data object InvalidDetails : RegistrationOutcome

    data object InvalidCode : RegistrationOutcome

    data object RateLimited : RegistrationOutcome

    data object Unavailable : RegistrationOutcome
}
