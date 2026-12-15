package io.github.yildizib.mirrorline.sms.domain

import kotlin.time.Duration
import kotlin.time.Duration.Companion.days
import kotlin.time.Instant

enum class SmsHistoryRetention(
    private val duration: Duration?,
) {
    SevenDays(7.days),
    ThirtyDays(30.days),
    NinetyDays(90.days),
    OneYear(365.days),
    Forever(null),
    ;

    fun expires(
        occurredAt: Instant,
        now: Instant,
    ): Boolean = duration?.let { occurredAt <= now - it } ?: false

    companion object {
        val Default = NinetyDays
    }
}
