package io.github.yildizib.mirrorline

import android.content.Context
import io.github.yildizib.mirrorline.delivery.domain.DeliveryEnvelope
import io.github.yildizib.mirrorline.pairing.domain.LinkStatus
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import java.io.File
import java.util.UUID
import kotlin.io.encoding.Base64
import kotlin.time.Clock

private const val MIRRORED_SMS = "phase5-companion-sms.json"
private const val READ_STATE = "phase5-companion-read.json"

/** The isolated transport moves only signed HPKE envelopes between the provisioned devices. */
internal class CompanionSmsReadFixture(
    private val context: Context,
    private val keys: AndroidPairingKeys,
    private val crypto: AndroidDeliveryCrypto,
    private val recipients: AndroidRecipientKeys,
    private val route: CompanionSmsReadRoute,
    private val primarySigningKey: String,
) {
    suspend fun forward(messageId: String) {
        AndroidSmsInbox(context).use { inbox ->
            val sync = AndroidCompanionSmsReadSync(keys, crypto, recipients, inbox)
            val grant = route.grant
            assertNull(sync.seal(route.copy(grant = grant.copy(grants = emptySet())), messageId))
            assertNull(sync.seal(route.copy(grant = grant.copy(status = LinkStatus.Suspended)), messageId))
            val stale = grant.copy(consentRevision = grant.consentRevision - 1)
            val expired = grant.copy(validUntil = Clock.System.now())
            assertNull(sync.seal(route.copy(grant = stale), messageId))
            assertNull(sync.seal(route.copy(grant = expired), messageId))
            assertNull(sync.seal(route.copy(consent = route.consent.copy(permissions = emptySet())), messageId))
            val read = checkNotNull(sync.seal(route, messageId))
            write(READ_STATE, read)
            val event = checkNotNull(inbox.receipt(route.primaryScope, messageId)).event
            val publicKey = Base64.UrlSafe.withPadding(Base64.PaddingOption.ABSENT).decode(route.companion.publicKey)
            val seedHeader = read.header.copy(messageId = messageId)
            write(MIRRORED_SMS, crypto.seal(seedHeader, publicKey, SmsEventJson.encode(event), Clock.System.now()))
        }
        println("Primary: sealed read state; denied missing, suspended, stale or expired authority and absent consent.")
    }

    suspend fun seed(messageId: String) {
        assertTrue(route.permits(Clock.System.now()))
        val envelope = read(MIRRORED_SMS)
        assertEquals(messageId, envelope.header.messageId)
        assertEquals(route.primary.deviceId, envelope.header.senderId)
        assertEquals(route.companion.device.deviceId, envelope.header.recipientId)
        assertEquals(route.primary.generation, envelope.header.authorityGeneration)
        val recipientKey = recipients.key(route.companion.device)
        val payload = crypto.open(envelope, primarySigningKey, recipientKey, Clock.System.now())
        val event = checkNotNull(SmsEventJson.decode(envelope.header, checkNotNull(payload)))
        AndroidSmsInbox(context).use { inbox ->
            assertTrue(inbox.commit(route.companionScope.storageKey, messageId, "fixture-sms", event))
            assertFalse(checkNotNull(inbox.receipt(route.companionScope, messageId)).isRead)
        }
        println("Companion: verified and committed the same SMS as unread before delivering the read marker.")
    }

    suspend fun receive(
        messageId: String,
        expectedRead: Boolean,
    ) {
        AndroidSmsInbox(context).use { inbox ->
            val before = checkNotNull(inbox.receipt(route.companionScope, messageId))
            assertEquals(expectedRead, before.isRead)
            val envelope = read(READ_STATE)
            val sync = AndroidCompanionSmsReadSync(keys, crypto, recipients, inbox)
            val changed = envelope.ciphertext.copyOf()
            changed[0] = (changed[0].toInt() xor 1).toByte()
            val tampered = DeliveryEnvelope(envelope.header, envelope.encapsulatedKey, changed, envelope.signature)
            assertFalse(sync.receive(route, primarySigningKey, tampered))
            val unrelatedScope = route.primaryScope.copy(challengeId = UUID.randomUUID().toString())
            val unrelated = route.copy(primaryScope = unrelatedScope)
            val denied = route.copy(grant = route.grant.copy(grants = emptySet()))
            assertFalse(sync.receive(unrelated, primarySigningKey, envelope))
            assertFalse(sync.receive(denied, primarySigningKey, envelope))
            val expiredAt = envelope.header.expiresAt
            val expiredSync = AndroidCompanionSmsReadSync(keys, crypto, recipients, inbox) { expiredAt }
            assertFalse(expiredSync.receive(route, primarySigningKey, envelope))
            assertTrue(sync.receive(route, primarySigningKey, envelope))
            assertEquals(before.copy(isRead = true), inbox.receipt(route.companionScope, messageId))
        }
        println("Companion: read $expectedRead -> true; denied tampering, wrong scope, missing grant and expiry.")
        println("Companion: original mirrored receipt and SMS payload preserved.")
    }

    private fun read(file: String): DeliveryEnvelope {
        val json = File(context.filesDir, file).readText()
        return JSONObject(json).deliveryEnvelope()
    }

    private fun write(
        file: String,
        envelope: DeliveryEnvelope,
    ) = File(context.filesDir, file).writeText(envelope.toDeliveryJson().toString())
}
