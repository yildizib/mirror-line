package io.github.yildizib.mirrorline.delivery.domain

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue
import kotlin.time.Duration.Companion.seconds
import kotlin.time.Instant

class LowBatteryTest {
    private val start = Instant.parse("2026-12-16T00:00:00Z")

    @Test
    fun alertsAtTwentyPercentAndRearmsOnlyAfterRecovery() {
        val first = LowBattery().observe(sample(20, 0))
        assertTrue(first.sendAlert)
        val same = first.next.observe(sample(18, 1))
        assertFalse(same.sendAlert)
        val nearThreshold = same.next.observe(sample(24, 2))
        assertTrue(nearThreshold.next.alerted)
        val recovered = nearThreshold.next.observe(sample(25, 3))
        assertFalse(recovered.next.alerted)
        assertTrue(recovered.next.observe(sample(19, 4)).sendAlert)
    }

    @Test
    fun doesNotInferAnAlertFromUnknownOrChargingAndIgnoresLateSamples() {
        val charging = LowBattery().observe(sample(10, 0).copy(charging = ChargingState.Charging))
        assertFalse(charging.sendAlert)
        val unknown = charging.next.observe(sample(null, 1))
        assertFalse(unknown.sendAlert)
        val first = unknown.next.observe(sample(10, 2))
        assertTrue(first.sendAlert)
        val late = first.next.observe(sample(90, 1))
        assertEquals(first.next, late.next)
        assertFalse(late.sendAlert)
        val stillUnknown = late.next.observe(sample(null, 3))
        assertTrue(stillUnknown.next.alerted)
        assertFalse(stillUnknown.next.observe(sample(10, 4)).sendAlert)
    }

    private fun sample(
        percent: Int?,
        afterSeconds: Int,
    ): DeviceStatus {
        val observedAt = start + afterSeconds.seconds
        return DeviceStatus(percent, ChargingState.NotCharging, ConnectivityState.Connected, observedAt)
    }
}
