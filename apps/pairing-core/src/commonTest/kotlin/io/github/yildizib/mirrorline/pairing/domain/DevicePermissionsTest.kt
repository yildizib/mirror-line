package io.github.yildizib.mirrorline.pairing.domain

import kotlin.test.Test
import kotlin.test.assertContentEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue
import kotlin.time.Duration.Companion.milliseconds
import kotlin.time.Duration.Companion.seconds
import kotlin.time.Instant

class DevicePermissionsTest {
    private val now = Instant.parse("2026-12-15T12:00:00Z")
    private val until = Instant.parse("2026-12-15T12:05:00Z")
    private val sms = SharingPermission.ViewSms
    private val reply = SharingPermission.ReplyToSms

    @Test
    fun `permits stays true only before the authority validUntil instant for an Active link with matching consent`() {
        val consent = SourceConsent(1, setOf(sms))
        val primary = PermissionAuthority(DeviceRole.Primary, LinkStatus.Active, 1, until)
        assertTrue(primary.permits(sms, consent, until - 1.milliseconds))
        assertFalse(primary.permits(sms, consent, until))
        assertFalse(primary.permits(sms, consent, until + 1.seconds))
    }

    @Test
    fun grantsAreInitiallyOffAndActionsAreIndependent() {
        val primary = PermissionAuthority(DeviceRole.Primary, LinkStatus.Active, 1, until)
        assertFalse(primary.permits(sms, SourceConsent(), now))
        val viewingOnly = SourceConsent(1, setOf(sms))
        assertTrue(primary.permits(sms, viewingOnly, now))
        assertFalse(primary.permits(reply, viewingOnly, now))
        val actionOnly = SourceConsent(1, setOf(reply))
        assertTrue(primary.permits(reply, actionOnly, now))
        assertFalse(primary.permits(sms, actionOnly, now))
    }

    @Test
    fun companionCannotExceedSourceConsentAndStaleOrSuspendedGrantsFailClosed() {
        val consent = SourceConsent(2, setOf(sms, reply))
        val companion = PermissionAuthority(DeviceRole.Companion, LinkStatus.Active, 2, until, setOf(sms))
        assertTrue(companion.permits(sms, consent, now))
        assertFalse(companion.permits(reply, consent, now))
        assertFalse(companion.permits(sms, consent.copy(permissions = emptySet()), now))
        assertFalse(companion.permits(sms, consent.copy(revision = 3), now))
        assertFalse(companion.permits(sms, consent, until))
        assertFalse(companion.copy(status = LinkStatus.Suspended).permits(sms, consent, now))
        assertFalse(companion.copy(role = DeviceRole.Source).permits(sms, consent, now))
    }

    @Test
    fun quotasAreIndependentAndOnlyGateNewLinks() {
        val quota = PairingQuota(sources = 2, companions = 5)
        assertTrue(quota.allowsNewLink(DeviceRole.Source, 1))
        assertFalse(quota.allowsNewLink(DeviceRole.Source, 2))
        assertFalse(quota.allowsNewLink(DeviceRole.Source, 5))
        assertTrue(quota.allowsNewLink(DeviceRole.Companion, 2))
        assertFalse(quota.allowsNewLink(DeviceRole.Primary, 0))
    }

    @Test
    fun delayedConsentCannotOverwriteANewerDecision() {
        val accepted = SourceConsent(2, setOf(sms))
        assertFalse(SourceConsent(1, setOf(reply)).follows(accepted))
        assertFalse(SourceConsent(2, setOf(reply)).follows(accepted))
        assertFalse(SourceConsent(4, setOf(reply)).follows(accepted))
        assertTrue(SourceConsent(3).follows(accepted))
    }

    @Test
    fun consentEncodingIsCanonicalAndBoundToTheSignedLink() {
        val transcript =
            PairingTranscript(PairingOffer("challenge", "source-key", until), "account", sourceParty, primaryParty)
        val consent = SourceConsent(1, setOf(sms, reply))
        val reversed = consent.copy(permissions = setOf(reply, sms))
        val encoded = PairingEncoding.sourceConsent(transcript, 1, consent)
        assertContentEquals(encoded, PairingEncoding.sourceConsent(transcript, 1, reversed))
        assertFalse(encoded.contentEquals(PairingEncoding.sourceConsent(transcript, 2, consent)))
        assertFalse(encoded.contentEquals(PairingEncoding.sourceConsent(transcript, 1, SourceConsent(2))))
    }

    private val sourceParty = PairingParty("source", "source-key")
    private val primaryParty = PairingParty("primary", "primary-key")
}
