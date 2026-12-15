package io.github.yildizib.mirrorline.account.domain

object RegistrationPasswordPolicy {
    private const val MINIMUM_LENGTH = 8

    fun isValid(password: String): Boolean =
        password.length >= MINIMUM_LENGTH &&
            password.all(::isAllowed) &&
            password.any { it in 'A'..'Z' } &&
            password.any { it in 'a'..'z' } &&
            password.any { it in '0'..'9' } &&
            password.any { it in "-_" }

    private fun isAllowed(character: Char): Boolean =
        character in 'A'..'Z' || character in 'a'..'z' || character in '0'..'9' || character in "-_"
}
