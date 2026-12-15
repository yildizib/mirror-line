package io.github.yildizib.mirrorline.delivery.domain

import io.github.yildizib.mirrorline.pairing.domain.SharingPermission
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue
import kotlin.time.Duration.Companion.minutes
import kotlin.time.Duration.Companion.seconds
import kotlin.time.Instant

class DeviceStatusTest {
    private val observedAt = Instant.parse("2026-12-16T00:00:00Z")
    private val status = DeviceStatus(20, ChargingState.NotCharging, ConnectivityState.Connected, observedAt)
    private val header =
        DeliveryHeader(
            version = DeliveryHeader.VERSION,
            messageId = "973ae07d-6512-4d68-9f6f-00525b20e3fe",
            senderId = "2f6c2c17-0c20-4a48-9049-fa052b53f146",
            recipientId = "b290221b-992e-4164-b00b-7e0c6c8c5210",
            authorityGeneration = 1,
            recipientKeyId = "a".repeat(64),
            expiresAt = observedAt + 60.seconds,
            purpose = DeliveryPurpose.Event,
            permission = SharingPermission.ViewStatus,
        )

    @Test
    fun roundTripsKnownUnknownAndBoundaryValues() {
        val samples =
            listOf(
                status,
                status.copy(batteryPercent = 0, connectivity = ConnectivityState.Offline),
                status.copy(batteryPercent = 100, charging = ChargingState.Charging),
                DeviceStatus(null, ChargingState.Unknown, ConnectivityState.Unknown, observedAt),
            )
        for (sample in samples) {
            assertEquals(sample, StatusDeliveryEvent.decode(StatusDeliveryEvent.encode(sample)))
        }
    }

    @Test
    fun rejectsMalformedAndUnsupportedObservations() {
        val encoded = StatusDeliveryEvent.encode(status).decodeToString()
        val invalid =
            listOf(
                encoded.replace("/2", "/3"),
                encoded.replace("|20|", "|101|"),
                encoded.replace("|20|", "|-1|"),
                encoded.replace("|20|", "|missing|"),
                encoded.replace("|not-charging|", "|plugged-in|"),
                encoded.replace("|connected|", "|wifi|"),
                encoded.replace(observedAt.toString(), "yesterday"),
                "$encoded|extra",
                "x".repeat(129),
            )
        for (value in invalid) {
            assertNull(StatusDeliveryEvent.decode(value.encodeToByteArray()), value)
        }
    }

    @Test
    fun reportsStalenessAtTheFifteenMinuteBoundary() {
        assertFalse(status.isStaleAt(observedAt + 15.minutes - 1.seconds))
        assertTrue(status.isStaleAt(observedAt + 15.minutes))
    }

    @Test
    fun acceptsOnlyStatusEventsAndNeverInterpretsTheLegacyProbeAsAnObservation() {
        val current = StatusDeliveryEvent.encode(status)
        val legacy = StatusDeliveryEvent.encode()
        assertTrue(StatusDeliveryEvent.matches(header, legacy))
        assertNull(StatusDeliveryEvent.decode(legacy))
        assertFalse(StatusDeliveryEvent.matches(header, current))
        assertEquals(status, StatusDeliveryEvent.observation(header, current))
        assertNull(StatusDeliveryEvent.observation(header.copy(expiresAt = observedAt), current))
        assertNull(StatusDeliveryEvent.observation(header.copy(permission = SharingPermission.ViewSms), current))
        assertNull(StatusDeliveryEvent.observation(header.copy(purpose = DeliveryPurpose.Action), current))
    }
}
