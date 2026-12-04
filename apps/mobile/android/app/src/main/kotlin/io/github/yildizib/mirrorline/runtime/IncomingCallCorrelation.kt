package io.github.yildizib.mirrorline.runtime

import java.util.UUID

/** Process-local correlation only; tokens grant no authority or persistence. */
internal class IncomingCallCorrelation(
    private val newToken: () -> String = { UUID.randomUUID().toString() },
) {
    private var current: String? = null
    private var active = false

    fun begin(): String = newToken().also {
        current = it
        active = true
    }

    fun activeToken(): String? = current.takeIf { active }

    /** Captures the incoming call at terminal scheduling time. */
    fun finish(): String? {
        val token = activeToken() ?: return null
        active = false
        return token
    }

    fun invalidate() {
        current = null
        active = false
    }
}
