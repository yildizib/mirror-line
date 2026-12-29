package io.github.yildizib.mirrorline

import io.github.yildizib.mirrorline.delivery.domain.DeliveryHeader
import io.github.yildizib.mirrorline.delivery.domain.DeliveryPurpose
import io.github.yildizib.mirrorline.pairing.domain.SharingPermission
import io.github.yildizib.mirrorline.sms.domain.SmsDirection
import io.github.yildizib.mirrorline.sms.domain.SmsEvent
import io.github.yildizib.mirrorline.sms.domain.SmsSim
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test
import kotlin.time.Duration.Companion.minutes
import kotlin.time.Instant

class SmsEventJsonTest {
    private val now = Instant.parse("2026-12-15T11:00:00Z")
    private val event =
        SmsEvent(
            SmsEvent.VERSION,
            SmsSim(1, "00000000-0000-4000-8000-000000000001"),
            "BankAlert",
            SmsDirection.Incoming,
            now,
            "Türkçe 🙂\nİkinci satır",
        )
    private val header =
        DeliveryHeader(
            DeliveryHeader.VERSION,
            "00000000-0000-4000-8000-000000000002",
            "00000000-0000-4000-8000-000000000003",
            "00000000-0000-4000-8000-000000000004",
            1,
            "1".repeat(64),
            now + 1.minutes,
            DeliveryPurpose.Event,
            SharingPermission.ViewSms,
        )

    @Test
    fun unicodeAndHiddenSenderRoundTripUnderSmsCategory() {
        assertEquals(event, SmsEventJson.decode(header, SmsEventJson.encode(event)))
        val hidden = event.copy(peerAddress = null)
        assertEquals(hidden, SmsEventJson.decode(header, SmsEventJson.encode(hidden)))
    }

    @Test
    fun malformedAndMismatchedEventsAreRejected() {
        val encoded = SmsEventJson.encode(event)
        assertNull(SmsEventJson.decode(header.copy(permission = SharingPermission.ViewStatus), encoded))
        assertNull(SmsEventJson.decode(header.copy(purpose = DeliveryPurpose.Action), encoded))
        assertNull(SmsEventJson.decode(header, SmsEventJson.encode(event.copy(version = 2))))
        val json = JSONObject(encoded.decodeToString()).put("body", 42)
        assertNull(SmsEventJson.decode(header, json.toString().encodeToByteArray()))
        assertNull(SmsEventJson.decode(header, byteArrayOf(0xff.toByte())))
        assertNull(SmsEventJson.decode(header, "{".encodeToByteArray()))
    }

    @Test
    fun currentDecoderIgnoresAnUnknownField() {
        val json =
            JSONObject(SmsEventJson.encode(event).decodeToString())
                .put("futureField", JSONObject().put("name", "x"))
        assertEquals(event, SmsEventJson.decode(header, json.toString().encodeToByteArray()))
    }
}
