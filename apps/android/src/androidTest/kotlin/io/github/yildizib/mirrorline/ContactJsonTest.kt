package io.github.yildizib.mirrorline

import io.github.yildizib.mirrorline.calls.domain.CallSim
import io.github.yildizib.mirrorline.calls.domain.IncomingCallEvent
import io.github.yildizib.mirrorline.calls.domain.IncomingCallId
import io.github.yildizib.mirrorline.calls.domain.IncomingCallState
import io.github.yildizib.mirrorline.contacts.domain.ContactCard
import io.github.yildizib.mirrorline.contacts.domain.ContactPhoto
import io.github.yildizib.mirrorline.delivery.domain.DeliveryHeader
import io.github.yildizib.mirrorline.delivery.domain.DeliveryPurpose
import io.github.yildizib.mirrorline.pairing.domain.SharingPermission
import io.github.yildizib.mirrorline.sms.domain.SmsDirection
import io.github.yildizib.mirrorline.sms.domain.SmsEvent
import io.github.yildizib.mirrorline.sms.domain.SmsSim
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Test
import kotlin.io.encoding.Base64
import kotlin.time.Duration.Companion.minutes
import kotlin.time.Instant

/** Synthetic contacts only. A bad contact or photo is dropped; the event itself is never lost. */
class ContactJsonTest {
    private val now = Instant.parse("2026-12-15T11:00:00Z")
    private val jpeg = byteArrayOf(0xFF.toByte(), 0xD8.toByte(), 0xFF.toByte(), 0xE0.toByte(), 1, 2, 3, 4)
    private val photo = ContactPhoto("image/jpeg", 64, 64, jpeg)
    private val card = ContactCard("Test Person", photo)
    private val sms =
        SmsEvent(
            SmsEvent.VERSION,
            SmsSim(1, "00000000-0000-4000-8000-000000000001"),
            "+10000000001",
            SmsDirection.Incoming,
            now,
            "hello",
        )
    private val call =
        IncomingCallEvent(
            IncomingCallId(
                "00000000-0000-4000-8000-000000000001",
                "00000000-0000-4000-8000-000000000002",
                CallSim(0, "00000000-0000-4000-8000-000000000003"),
            ),
            1,
            now,
            IncomingCallState.Ringing,
            "+10000000001",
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

    private fun smsWith(contact: Any?): SmsEvent? = SmsEventJson.decode(header, smsJson(contact))

    private fun smsJson(contact: Any?): ByteArray =
        JSONObject(SmsEventJson.encode(sms).decodeToString())
            .put("contact", contact)
            .toString()
            .encodeToByteArray()

    private fun callWith(contact: Any?): IncomingCallEvent? =
        JSONObject(CallEventJson.encode(call).decodeToString())
            .put("contact", contact)
            .toString()
            .encodeToByteArray()
            .let(CallEventJson::decode)

    private fun photoJson(
        mime: String = "image/jpeg",
        width: Int = 64,
        height: Int = 64,
        data: Any = Base64.encode(jpeg),
    ) = JSONObject()
        .put("mime", mime)
        .put("width", width)
        .put("height", height)
        .put("data", data)

    private fun contactJson(photo: Any? = photoJson()) = JSONObject().put("name", "Test Person").put("photo", photo)

    @Test
    fun smsAndCallKeepVersionOneAndRoundTripTheContact() {
        val withContact = sms.copy(contact = card)
        assertEquals(withContact, SmsEventJson.decode(header, SmsEventJson.encode(withContact)))
        assertEquals(1, JSONObject(SmsEventJson.encode(withContact).decodeToString()).getInt("version"))
        val ringing = call.copy(contact = card)
        assertEquals(ringing, CallEventJson.decode(CallEventJson.encode(ringing)))
        assertEquals(1, JSONObject(CallEventJson.encode(ringing).decodeToString()).getInt("version"))
    }

    @Test
    fun nameOnlyContactRoundTripsAndAbsentContactStaysAbsent() {
        val nameOnly = sms.copy(contact = ContactCard("Test Person", null))
        assertEquals(nameOnly, SmsEventJson.decode(header, SmsEventJson.encode(nameOnly)))
        assertTrue(!JSONObject(SmsEventJson.encode(sms).decodeToString()).has("contact"))
        assertTrue(!JSONObject(CallEventJson.encode(call).decodeToString()).has("contact"))
    }

    @Test
    fun aMalformedContactNeverLosesTheEvent() {
        val bad: List<Any?> =
            listOf(
                "text",
                42,
                JSONObject.NULL,
                JSONObject(),
                JSONObject().put("name", 5),
                JSONObject().put("name", "  "),
                JSONObject().put("name", "\u0001\u202E"),
            )
        for (contact in bad) {
            assertEquals(sms, smsWith(contact))
            assertEquals(call, callWith(contact))
        }
    }

    @Test
    fun aBadPhotoIsDroppedButTheNameIsKept() {
        val named = sms.copy(contact = ContactCard("Test Person", null))
        val badPhotos: List<Any?> =
            listOf(
                "text",
                photoJson(mime = "image/gif"),
                photoJson(width = 4096),
                photoJson(height = 0),
                photoJson(data = "not base64 !!"),
                photoJson(data = 7),
                photoJson(data = Base64.encode(byteArrayOf(1, 2, 3, 4))),
                photoJson(data = Base64.encode(jpeg + ByteArray(ContactPhoto.MAX_BYTES))),
                photoJson(data = "A".repeat(2_000_000)),
                JSONObject().put("mime", "image/jpeg"),
            )
        for (bad in badPhotos) {
            assertEquals(named, smsWith(contactJson(bad)))
        }
        assertEquals(named.contact, callWith(contactJson(photoJson(width = 4096)))?.contact)
    }

    @Test
    fun theNameIsCleanedOnDecode() {
        val dirty = JSONObject().put("name", " Test\u202E Person\u0000 ")
        assertEquals(ContactCard("Test Person", null), smsWith(dirty)?.contact)
    }

    @Test
    fun aMaximumContactStaysFarBelowThePlaintextLimit() {
        val big = ContactPhoto("image/jpeg", 128, 128, jpeg + ByteArray(ContactPhoto.SEND_BYTES - jpeg.size))
        val name = "😀".repeat(ContactCard.MAX_NAME_CHARS / 2)
        val encoded = SmsEventJson.encode(sms.copy(contact = ContactCard(name, big)))
        assertNotNull(SmsEventJson.decode(header, encoded)?.contact)
        assertTrue(encoded.size < 24 * 1024)
    }
}
