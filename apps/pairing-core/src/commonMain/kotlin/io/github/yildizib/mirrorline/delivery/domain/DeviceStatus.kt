package io.github.yildizib.mirrorline.delivery.domain

import kotlin.time.Duration.Companion.minutes
import kotlin.time.Instant

data class DeviceStatus(
    val batteryPercent: Int?,
    val charging: ChargingState,
    val connectivity: ConnectivityState,
    val observedAt: Instant,
) {
    init {
        require(batteryPercent == null || batteryPercent in 0..MAX_BATTERY_PERCENT)
    }

    fun isStaleAt(now: Instant): Boolean = observedAt <= now - STATUS_FRESHNESS
}

enum class ChargingState(
    val wireName: String,
) {
    Unknown("unknown"),
    Charging("charging"),
    NotCharging("not-charging"),
}

enum class ConnectivityState(
    val wireName: String,
) {
    Unknown("unknown"),
    Connected("connected"),
    Offline("offline"),
}

internal const val MAX_BATTERY_PERCENT = 100
private val STATUS_FRESHNESS = 15.minutes
