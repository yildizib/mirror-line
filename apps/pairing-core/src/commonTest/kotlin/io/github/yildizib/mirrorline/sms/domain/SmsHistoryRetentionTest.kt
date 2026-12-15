package io.github.yildizib.mirrorline.sms.domain

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue
import kotlin.time.Duration.Companion.days
import kotlin.time.Duration.Companion.seconds
import kotlin.time.Instant

class SmsHistoryRetentionTest {
    @Test
    fun expiresAtTheExactCutoffWithNinetyDayDefault() {
        val now = Instant.parse("2026-12-15T12:00:00Z")
        assertEquals(SmsHistoryRetention.NinetyDays, SmsHistoryRetention.Default)
        val choices =
            mapOf(
                SmsHistoryRetention.SevenDays to 7.days,
                SmsHistoryRetention.ThirtyDays to 30.days,
                SmsHistoryRetention.NinetyDays to 90.days,
                SmsHistoryRetention.OneYear to 365.days,
            )
        for ((policy, duration) in choices) {
            assertTrue(policy.expires(now - duration, now))
            assertFalse(policy.expires(now - duration + 1.seconds, now))
        }
        assertFalse(SmsHistoryRetention.Forever.expires(now - 366.days, now))
    }
}
