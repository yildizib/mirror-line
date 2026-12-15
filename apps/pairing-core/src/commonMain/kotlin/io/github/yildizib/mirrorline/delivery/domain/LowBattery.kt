package io.github.yildizib.mirrorline.delivery.domain

import kotlin.time.Instant

/** Persist with the latest observation so replay and restart do not re-alert within a band. */
data class LowBattery(
    val lastObservedAt: Instant? = null,
    val alerted: Boolean = false,
) {
    fun observe(status: DeviceStatus): LowBatteryTransition {
        if (lastObservedAt != null && status.observedAt <= lastObservedAt) {
            return LowBatteryTransition(this, sendAlert = false)
        }
        val level = status.batteryPercent
        val previouslyAlerted = alerted && (level == null || level < RECOVERY_PERCENT)
        val isLow = level != null && level <= LOW_PERCENT
        val shouldAlert = !previouslyAlerted && isLow && status.charging == ChargingState.NotCharging
        val next = LowBattery(status.observedAt, alerted = previouslyAlerted || shouldAlert)
        return LowBatteryTransition(next, shouldAlert)
    }
}

data class LowBatteryTransition(
    val next: LowBattery,
    val sendAlert: Boolean,
)

private const val LOW_PERCENT = 20
private const val RECOVERY_PERCENT = 25
