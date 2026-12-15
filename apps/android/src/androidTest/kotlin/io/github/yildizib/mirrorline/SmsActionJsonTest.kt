package io.github.yildizib.mirrorline

import androidx.test.platform.app.InstrumentationRegistry
import io.github.yildizib.mirrorline.delivery.domain.DeliveryHeader
import io.github.yildizib.mirrorline.delivery.domain.DeliveryPurpose
import io.github.yildizib.mirrorline.sms.application.SmsActionResult
import io.github.yildizib.mirrorline.sms.application.SmsSendSlotsResult
import io.github.yildizib.mirrorline.sms.domain.SmsAction
import io.github.yildizib.mirrorline.sms.domain.SmsActionScope
import io.github.yildizib.mirrorline.sms.domain.SmsActionStatus
import io.github.yildizib.mirrorline.sms.domain.SmsDestination
import io.github.yildizib.mirrorline.sms.domain.SmsOperation
import io.github.yildizib.mirrorline.sms.domain.SmsPermission
import io.github.yildizib.mirrorline.sms.domain.SmsSim
import kotlinx.coroutines.runBlocking
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Test
import kotlin.time.Duration.Companion.minutes
import kotlin.time.Instant

class SmsActionJsonTest {
    private val now = Instant.parse("2026-12-15T11:00:00Z")
    private val scope = SmsActionScope(id(1), id(2), id(3), 1)
    private val operation = SmsOperation(scope, id(4), SmsPermission.Reply)
    private val reply =
        SmsAction(operation, SmsSim(0, id(5)), SmsDestination.Reply(id(6)), "Türkçe 🙂\nİkinci satır")
    private val header =
        DeliveryHeader(
            DeliveryHeader.VERSION,
            id(7),
            scope.primaryId,
            scope.sourceId,
            scope.generation,
            "a".repeat(64),
            now + 1.minutes,
            DeliveryPurpose.Action,
            operation.permission.sharingPermission,
        )

    @Test
    fun signedHpkeCommandPreservesReplyReferenceSimAndUnicode() {
        runBlocking {
            val keys = AndroidPairingKeys(InstrumentationRegistry.getInstrumentation().targetContext)
            val crypto = AndroidDeliveryCrypto(keys)
            val recipient = crypto.generateRecipientKey()
            val publicKey = crypto.publicKey(recipient)
            val request = header.copy(recipientKeyId = keys.digest(publicKey).toHexString())
            val sealed = crypto.seal(request, publicKey, SmsActionJson.encodeCommand(reply), now)
            val payload = checkNotNull(crypto.open(sealed, keys.publicKey(), recipient, now))
            assertEquals(reply, SmsActionJson.decodeCommand(request, payload, now))
            assertNull(SmsActionJson.decodeLookup(request, payload, now))
            assertNull(crypto.open(sealed, keys.publicKey(), recipient, request.expiresAt))
        }
    }

    @Test
    fun sendSlotsUseTheirOwnPayloadKindsAndRejectDuplicateSlots() {
        val send = operation.copy(permission = SmsPermission.Send)
        val request = header.copy(permission = SmsPermission.Send.sharingPermission)
        val query = SmsActionJson.encodeSendSlotQuery(send)
        assertEquals(send, SmsActionJson.decodeSendSlotQuery(request, query, now))
        assertNull(SmsActionJson.decodeCommand(request, query, now))
        assertNull(SmsActionJson.decodeLookup(request, query, now))
        val response =
            request.copy(
                senderId = scope.sourceId,
                recipientId = scope.primaryId,
                purpose = DeliveryPurpose.ActionResult,
            )
        val sim = SmsSim(0, id(5))
        val payload = SmsActionJson.encodeSendSlots(send, listOf(sim))
        val expected = SmsSendSlotsResult.Available(send, listOf(sim))
        assertEquals(expected, SmsActionJson.decodeSendSlots(response, payload, now))
        val duplicated = SmsActionJson.encodeSendSlots(send, listOf(sim, sim.copy(activationId = id(8))))
        assertNull(SmsActionJson.decodeSendSlots(response, duplicated, now))
    }

    @Test
    fun newSmsAndReplyCannotUseEachOthersCategoryOrRecipientFields() {
        val send =
            reply.copy(
                operation = operation.copy(permission = SmsPermission.Send),
                destination = SmsDestination.New("+12025550194"),
            )
        val sendHeader = header.copy(permission = SmsPermission.Send.sharingPermission)
        val sendCommand = SmsActionJson.encodeCommand(send)
        assertEquals(send, SmsActionJson.decodeCommand(sendHeader, sendCommand, now))
        assertNull(SmsActionJson.decodeCommand(header, sendCommand, now))
        val replyCommand = SmsActionJson.encodeCommand(reply)
        assertNull(SmsActionJson.decodeCommand(sendHeader, replyCommand, now))
        val mixed = JSONObject(replyCommand.decodeToString()).put("address", "+12025550194")
        assertNull(SmsActionJson.decodeCommand(header, mixed.toString().encodeToByteArray(), now))
    }

    @Test
    fun statusLookupCarriesOnlyTheReferenceAndReportsReverseTheRoute() {
        val lookup = SmsActionJson.encodeLookup(operation)
        val json = JSONObject(lookup.decodeToString())
        assertFalse(json.has("address"))
        assertFalse(json.has("originalMessageId"))
        assertFalse(json.has("body"))
        assertEquals(operation, SmsActionJson.decodeLookup(header, lookup, now))
        assertNull(SmsActionJson.decodeCommand(header, lookup, now))
        val invalid = json.put("body", "unexpected").toString().encodeToByteArray()
        assertNull(SmsActionJson.decodeLookup(header, invalid, now))

        val report = SmsActionResult.Reported(operation, SmsActionStatus.Sent)
        val resultHeader =
            header.copy(
                senderId = scope.sourceId,
                recipientId = scope.primaryId,
                purpose = DeliveryPurpose.ActionResult,
            )
        val encodedReport = SmsActionJson.encodeReport(report)
        assertEquals(report, SmsActionJson.decodeReport(resultHeader, encodedReport, now))
        assertNull(SmsActionJson.decodeReport(header, encodedReport, now))
        assertNull(SmsActionJson.decodeLookup(resultHeader, lookup, now))
    }

    @Test
    fun rejectsMalformedExpiredAndUnsupportedActionPayloads() {
        val encoded = SmsActionJson.encodeCommand(reply)
        assertNull(SmsActionJson.decodeCommand(header, encoded, header.expiresAt))
        assertNull(SmsActionJson.decodeCommand(header.copy(authorityGeneration = 2), encoded, now))
        assertNull(SmsActionJson.decodeCommand(header, byteArrayOf(0xff.toByte()), now))
        assertNull(SmsActionJson.decodeCommand(header, "{".encodeToByteArray(), now))
        for ((field, invalid) in mapOf("version" to 2, "body" to 12, "generation" to "1", "slot" to 1.5)) {
            val malformed = JSONObject(encoded.decodeToString()).put(field, invalid)
            assertNull(SmsActionJson.decodeCommand(header, malformed.toString().encodeToByteArray(), now))
        }
    }
}

private fun id(lastDigit: Int): String = "00000000-0000-4000-8000-00000000000$lastDigit"
