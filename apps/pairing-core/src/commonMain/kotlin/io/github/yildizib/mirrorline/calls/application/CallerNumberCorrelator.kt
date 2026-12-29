package io.github.yildizib.mirrorline.calls.application

import kotlin.time.Duration
import kotlin.time.Duration.Companion.seconds
import kotlin.time.Instant

/**
 * Joins the number reported by call screening to the ringing event of the
 * subscription callback. State is memory only and lives for seconds: the
 * screening service answers within milliseconds and the ring follows at once,
 * so a longer wait would only let a number from a call that never rang (or was
 * not screened) attach to the next call. A number joins
 * only when exactly one screened call and one ringing call are open; any
 * doubt yields no number rather than a wrong one. Not thread safe: the caller
 * serializes access.
 */
class CallerNumberCorrelator(
    private val window: Duration = DEFAULT_WINDOW,
) {
    private class Screened(
        val number: String?,
        val at: Instant,
    )

    private val screens = mutableListOf<Screened>()
    private val rings = mutableMapOf<String, Instant>()
    private var quietUntil: Instant? = null

    /** [number] is null when Android withholds it; that still counts as the call's screening. */
    fun screened(
        number: String?,
        at: Instant,
    ): CallerJoin? {
        expire(at)
        if (quietUntil?.let { at < it } == true) return null
        screens.add(Screened(number, at))
        return resolve(at)
    }

    fun ringing(
        callId: String,
        at: Instant,
    ): CallerJoin? {
        expire(at)
        rings[callId] = at
        return resolve(at)
    }

    /** A number that arrives after its call ended must not attach to the next call. */
    fun ended(
        callId: String,
        at: Instant,
    ) {
        if (rings.remove(callId) != null) quietUntil = at + window
    }

    private fun resolve(at: Instant): CallerJoin? {
        if (screens.isEmpty() || rings.isEmpty()) return null
        val join =
            if (screens.size == 1 && rings.size == 1) CallerJoin(rings.keys.single(), screens.single().number) else null
        if (join == null) quietUntil = at + window
        screens.clear()
        rings.clear()
        return join
    }

    private fun expire(now: Instant) {
        screens.removeAll { it.at + window <= now }
        rings.values.removeAll { it + window <= now }
    }

    companion object {
        val DEFAULT_WINDOW: Duration = 3.seconds
    }
}

/** [number] is null when the call is known to have no number. */
data class CallerJoin(
    val callId: String,
    val number: String?,
) {
    override fun toString(): String = "CallerJoin(callId=$callId)"
}
