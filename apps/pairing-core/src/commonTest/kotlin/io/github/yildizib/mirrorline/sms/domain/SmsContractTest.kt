package io.github.yildizib.mirrorline.sms.domain

import io.github.yildizib.mirrorline.delivery.domain.DeliveryHeader
import io.github.yildizib.mirrorline.delivery.domain.DeliveryPurpose
import io.github.yildizib.mirrorline.pairing.domain.DeviceRole
import io.github.yildizib.mirrorline.pairing.domain.LinkStatus
import io.github.yildizib.mirrorline.pairing.domain.PermissionAuthority
import io.github.yildizib.mirrorline.pairing.domain.SharingPermission
import io.github.yildizib.mirrorline.pairing.domain.SourceConsent
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFailsWith
import kotlin.test.assertFalse
import kotlin.test.assertNotEquals
import kotlin.test.assertNull
import kotlin.test.assertTrue
import kotlin.time.Duration.Companion.minutes
import kotlin.time.Instant

class SmsContractTest {
    private val now = Instant.parse("2026-12-15T11:00:00Z")
    private val sim = SmsSim(0, "00000000-0000-4000-8000-000000000001")
    private val replacement = sim.copy(activationId = "00000000-0000-4000-8000-000000000002")
    private val consent = SourceConsent(4, SmsPermission.entries.map(SmsPermission::sharingPermission).toSet())
    private val body = "Türkçe 🙂"

    @Test
    fun smsRequiresItsSignedCategoryAndSupportedPayloadVersion() {
        val sms = event("+12025550143")
        val header = header()
        assertTrue(sms.matches(header))
        assertFalse(sms.matches(header.copy(permission = SharingPermission.ViewStatus)))
        assertFalse(sms.matches(header.copy(purpose = DeliveryPurpose.Action)))
        assertFalse(sms.copy(version = 2).matches(header))
    }

    @Test
    fun readMarkerIdentifiesTheOriginalReceiptAndRequiresTheViewEventCategory() {
        val header = header()
        val originalMessageId = sim.activationId
        val marker = SmsReadState(replacement.activationId, header.senderId, originalMessageId)

        assertEquals(originalMessageId, marker.sourceMessageId)
        assertNotEquals(header.messageId, marker.sourceMessageId)
        assertTrue(marker.matches(header))
        assertFalse(marker.matches(header.copy(permission = SharingPermission.ViewStatus)))
        assertFalse(marker.matches(header.copy(purpose = DeliveryPurpose.Action)))
        assertFailsWith<IllegalArgumentException> { marker.copy(challengeId = "") }
        assertFailsWith<IllegalArgumentException> { marker.copy(sourceId = "invalid") }
        assertFailsWith<IllegalArgumentException> { marker.copy(sourceMessageId = "invalid") }
    }

    @Test
    fun conversationIdentityPreservesSenderAndSeparatesSourcesAndSimActivations() {
        val sms = event("BankAlert")
        val header = header()
        val key = SmsConversationKey(header.senderId, sim, "BankAlert")
        assertEquals(key, sms.conversationKey(header))
        assertEquals(key, sms.copy(direction = SmsDirection.Outgoing).conversationKey(header))
        val differentSource = header.copy(senderId = "00000000-0000-4000-8000-000000000006")
        assertNotEquals(key, sms.conversationKey(differentSource))
        assertNotEquals(key, sms.copy(sim = replacement).conversationKey(header))
        assertEquals("12345", event("12345").conversationKey(header)?.peerAddress)
        assertNull(event(null).conversationKey(header))
        assertNull(sms.conversationKey(header.copy(permission = SharingPermission.ViewStatus)))
        assertFailsWith<IllegalArgumentException> { event(" ") }
        assertFailsWith<IllegalArgumentException> { event("sender\n") }
        assertFailsWith<IllegalArgumentException> { SmsSim(-1, sim.activationId) }
        assertFailsWith<IllegalArgumentException> { SmsSim(0, "raw-sim-identifier") }
        assertFailsWith<IllegalArgumentException> { SmsSlotConsent(-1) }
    }

    @Test
    fun viewReplyAndSendAreSeparateAndRequireTheSlotAndGlobalConsent() {
        val view = SmsSlotConsent(0, setOf(SmsPermission.View))
        assertFalse(SmsSlotConsent(0).permitsSource(SmsPermission.View, sim, sim, consent))
        assertTrue(view.permitsSource(SmsPermission.View, sim, sim, consent))
        assertFalse(view.permitsSource(SmsPermission.Reply, sim, sim, consent))
        assertFalse(view.permitsSource(SmsPermission.Send, sim, sim, consent))
        assertFalse(view.permitsSource(SmsPermission.View, sim, sim, consent.copy(permissions = emptySet())))
        val other = sim.copy(slot = 1)
        assertFalse(view.permitsSource(SmsPermission.View, other, other, consent))
    }

    @Test
    fun slotGrantSurvivesReplacementButOldCommandsCannotUseTheNewSim() {
        val slot = SmsSlotConsent(0, setOf(SmsPermission.Reply))
        assertFalse(slot.permitsSource(SmsPermission.Reply, sim, replacement, consent))
        assertFalse(slot.permitsSource(SmsPermission.Reply, sim, null, consent))
        assertTrue(slot.permitsSource(SmsPermission.Reply, replacement, replacement, consent))
    }

    @Test
    fun recipientMustAlsoHoldCurrentActiveAuthorityAndCompanionGrant() {
        val slot = SmsSlotConsent(0, setOf(SmsPermission.Send))
        val primary = PermissionAuthority(DeviceRole.Primary, LinkStatus.Active, consent.revision, now + 1.minutes)
        assertTrue(slot.permitsRecipient(SmsPermission.Send, sim, sim, consent, primary, now))
        assertFalse(slot.permitsRecipient(SmsPermission.View, sim, sim, consent, primary, now))
        val suspended = primary.copy(status = LinkStatus.Suspended)
        assertFalse(slot.permitsRecipient(SmsPermission.Send, sim, sim, consent, suspended, now))
        val companion = primary.copy(role = DeviceRole.Companion)
        assertFalse(slot.permitsRecipient(SmsPermission.Send, sim, sim, consent, companion, now))
        val granted = companion.copy(grants = setOf(SharingPermission.SendSms))
        assertTrue(slot.permitsRecipient(SmsPermission.Send, sim, sim, consent, granted, now))
    }

    private fun event(address: String?): SmsEvent =
        SmsEvent(
            version = SmsEvent.VERSION,
            sim = sim,
            peerAddress = address,
            direction = SmsDirection.Incoming,
            occurredAt = now,
            body = body,
        )

    private fun header(): DeliveryHeader =
        DeliveryHeader(
            DeliveryHeader.VERSION,
            "00000000-0000-4000-8000-000000000003",
            "00000000-0000-4000-8000-000000000004",
            "00000000-0000-4000-8000-000000000005",
            1,
            "1".repeat(64),
            now + 1.minutes,
            DeliveryPurpose.Event,
            SharingPermission.ViewSms,
        )
}
