package io.github.yildizib.mirrorline.delivery.domain

import io.github.yildizib.mirrorline.pairing.domain.SharingPermission
import kotlin.time.Instant

/** Version 1 remains a delivery probe and never represents a device observation. */
object StatusDeliveryEvent {
    val permission = SharingPermission.ViewStatus
    private const val REACHABLE = "mirrorline/status/1:reachable"
    private const val OBSERVATION = "mirrorline/status/2"
    private const val UNKNOWN_BATTERY = "unknown"

    fun encode(): ByteArray = REACHABLE.encodeToByteArray()

    fun encode(status: DeviceStatus): ByteArray =
        listOf(
            OBSERVATION,
            status.batteryPercent?.toString() ?: UNKNOWN_BATTERY,
            status.charging.wireName,
            status.connectivity.wireName,
            status.observedAt.toString(),
        ).joinToString("|").encodeToByteArray()

    fun matches(
        header: DeliveryHeader,
        payload: ByteArray,
    ): Boolean =
        header.purpose == DeliveryPurpose.Event &&
            header.permission == permission &&
            payload.contentEquals(encode())

    fun observation(
        header: DeliveryHeader,
        payload: ByteArray,
    ): DeviceStatus? {
        if (header.purpose != DeliveryPurpose.Event || header.permission != permission) return null
        return decode(payload)?.takeIf { it.observedAt < header.expiresAt }
    }

    fun decode(payload: ByteArray): DeviceStatus? {
        if (payload.size > MAX_STATUS_BYTES) return null
        val fields = payload.decodeToString().split('|', limit = FIELD_COUNT + 1)
        return if (fields.size == FIELD_COUNT && fields.first() == OBSERVATION) {
            val (_, battery, charging, connectivity, observedAt) = fields
            parse(battery, charging, connectivity, observedAt)
        } else {
            null
        }
    }

    private fun parse(
        battery: String,
        charging: String,
        connectivity: String,
        observedAt: String,
    ): DeviceStatus? {
        val percentage = battery.toIntOrNull()?.takeIf { it in 0..MAX_BATTERY_PERCENT }
        val charge = ChargingState.entries.firstOrNull { it.wireName == charging }
        val connection = ConnectivityState.entries.firstOrNull { it.wireName == connectivity }
        val time = runCatching { Instant.parse(observedAt) }.getOrNull() ?: return null
        val knownBattery = percentage != null || battery == UNKNOWN_BATTERY
        return if (knownBattery && charge != null && connection != null) {
            DeviceStatus(percentage, charge, connection, time)
        } else {
            null
        }
    }
}

private const val FIELD_COUNT = 5
private const val MAX_STATUS_BYTES = 128
