package io.github.yildizib.mirrorline

import android.content.Context
import androidx.test.platform.app.InstrumentationRegistry
import io.github.yildizib.mirrorline.calls.domain.CallSim
import io.github.yildizib.mirrorline.calls.domain.IncomingCallEvent
import io.github.yildizib.mirrorline.calls.domain.IncomingCallId
import io.github.yildizib.mirrorline.calls.domain.IncomingCallState
import io.github.yildizib.mirrorline.client.account.application.PrimarySession
import io.github.yildizib.mirrorline.client.pairing.application.LinkedSource
import io.github.yildizib.mirrorline.client.pairing.application.PairingExchange
import io.github.yildizib.mirrorline.client.pairing.application.SourcePairingOffer
import io.github.yildizib.mirrorline.delivery.domain.ChargingState
import io.github.yildizib.mirrorline.delivery.domain.ConnectivityState
import io.github.yildizib.mirrorline.delivery.domain.DeliveryDevice
import io.github.yildizib.mirrorline.delivery.domain.DeviceStatus
import io.github.yildizib.mirrorline.notifications.domain.NotificationApp
import io.github.yildizib.mirrorline.notifications.domain.NotificationAppGrant
import io.github.yildizib.mirrorline.notifications.domain.NotificationContent
import io.github.yildizib.mirrorline.notifications.domain.NotificationMessage
import io.github.yildizib.mirrorline.pairing.application.PairingApproval
import io.github.yildizib.mirrorline.pairing.domain.PairingNonce
import io.github.yildizib.mirrorline.pairing.domain.PairingOffer
import io.github.yildizib.mirrorline.pairing.domain.PairingParty
import io.github.yildizib.mirrorline.pairing.domain.PairingTranscript
import io.github.yildizib.mirrorline.pairing.domain.SourceDevice
import io.github.yildizib.mirrorline.sms.domain.SmsDirection
import io.github.yildizib.mirrorline.sms.domain.SmsEvent
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.util.UUID
import kotlin.time.Clock
import kotlin.time.Duration.Companion.hours
import kotlin.time.Instant

/**
 * Removing one Source link on a phone. Device signing and recipient keys are never deleted by a
 * removal, sign-out or disconnect, on a Main phone or a Source-only phone. A removal deletes only the
 * link's own record, and an interrupted removal stays closed until it completes.
 */
class SourceLinkForgetStoreTest {
    private val context: Context = InstrumentationRegistry.getInstrumentation().targetContext

    @Test
    fun mainPhoneKeepsItsKeysAcrossSignOutForgetAndSignInAgain() =
        runBlocking {
            val fixture = ForgetFixture(context)
            try {
                fixture.session.write(PrimarySession("access-token-fixture", "refresh-token-fixture"))
                fixture.authority.save(fixture.linkedSource(CHALLENGE_OLD))
                val signingBefore = fixture.keys.publicKey()
                val recipientBefore = fixture.recipientPublicKey()

                fixture.session.clear()
                fixture.authority.clear()
                fixture.session.write(PrimarySession("access-token-again", "refresh-token-again"))

                assertEquals("signing key after sign-out, forget and sign-in", signingBefore, fixture.keys.publicKey())
                assertEquals(
                    "recipient key after sign-out, forget and sign-in",
                    recipientBefore.toList(),
                    fixture.recipientPublicKey().toList(),
                )
                assertNotNull("the Main session is signed in again", fixture.session.read())
            } finally {
                fixture.close()
            }
        }

    @Test
    fun sourceOnlyPhoneKeepsItsKeysWhenItsLinkIsForgotten() =
        runBlocking {
            val fixture = ForgetFixture(context)
            try {
                fixture.authority.save(fixture.linkedSource(CHALLENGE_OLD))
                val signingBefore = fixture.keys.publicKey()
                val recipientBefore = fixture.recipientPublicKey()

                fixture.authority.clear()

                assertEquals("signing key is kept", signingBefore, fixture.keys.publicKey())
                assertEquals(
                    "recipient key is kept",
                    recipientBefore.toList(),
                    fixture.recipientPublicKey().toList(),
                )
            } finally {
                fixture.close()
            }
        }

    @Test
    fun sourceOnlyPhoneRemovesTheLinkRecordAfterForgetting() =
        runBlocking {
            val fixture = ForgetFixture(context)
            try {
                fixture.authority.save(fixture.linkedSource(CHALLENGE_OLD))

                fixture.authority.clear()

                assertNull("no credential or approval remains to be loaded", fixture.authority.load())
                assertFalse(
                    "the stored authority record is gone",
                    fixture.preferences().contains(AUTHORITY_RECORD_KEY),
                )
            } finally {
                fixture.close()
            }
        }

    @Test
    fun sourceOnlyPhonePairsAgainWithTheSameSigningKeyAfterForgetting() =
        runBlocking {
            val fixture = ForgetFixture(context)
            try {
                fixture.authority.save(fixture.linkedSource(CHALLENGE_OLD))
                val signingBefore = fixture.keys.publicKey()
                fixture.authority.clear()

                fixture.authority.save(fixture.linkedSource(CHALLENGE_NEW))

                assertEquals(CHALLENGE_NEW, fixture.authority.load()?.challengeId())
                assertEquals("a new pairing uses the same signing key", signingBefore, fixture.keys.publicKey())
            } finally {
                fixture.close()
            }
        }

    @Test
    fun removalClearsEverySourceStoreAndKeepsTheDeviceKeys() =
        runBlocking {
            val fixture = ForgetFixture(context)
            try {
                val now = Clock.System.now()
                val nowMillis = now.toEpochMilliseconds()
                val signingBefore = fixture.keys.publicKey()
                seedSms(now)
                seedCalls(nowMillis)
                seedNotifications(now)
                seedDeviceStatus(now)
                fixture.deliveryStore.queue(CHALLENGE_OLD, "envelope-fixture")
                fixture.authority.save(fixture.linkedSource(CHALLENGE_OLD))

                fixture.authority.clear()

                assertNull("authority record", fixture.authority.load())
                assertSmsCleared(nowMillis)
                assertCallsCleared(nowMillis)
                assertNotificationsCleared(now)
                assertNull("device status pending", AndroidDeviceStatusStore(context).use { it.pending(CHALLENGE_OLD) })
                assertNull("delivery outbox", fixture.deliveryStore.pending(CHALLENGE_OLD))
                assertEquals("device signing key is kept", signingBefore, fixture.keys.publicKey())
            } finally {
                fixture.close()
            }
        }

    private fun seedSms(now: Instant) {
        AndroidSmsOutbox(context).use { outbox ->
            val sim = outbox.activate(AndroidSmsLine(slot = 0, subscriptionId = 1, cardId = 2))
            outbox.grant(SMS_GRANT, slot = 0)
            val event = SmsEvent(SmsEvent.VERSION, sim, "+12025550143", SmsDirection.Incoming, now, "fixture body")
            val id = UUID.randomUUID().toString()
            assertTrue(outbox.capture(CHALLENGE_OLD, SMS_GRANT.lifecycleRevision, id, event, Long.MAX_VALUE))
            assertTrue("sms grant seeded", outbox.enabled(SMS_GRANT, 0))
            assertEquals("sms pending seeded", 1, outbox.pending(SMS_GRANT, now.toEpochMilliseconds()).size)
        }
    }

    private fun assertSmsCleared(nowMillis: Long) {
        AndroidSmsOutbox(context).use { outbox ->
            assertFalse("sms grant", outbox.enabled(SMS_GRANT, 0))
            assertTrue("sms pending", outbox.pending(SMS_GRANT, nowMillis).isEmpty())
        }
    }

    private fun seedCalls(nowMillis: Long) {
        val sim = CallSim(slot = 0, activationId = UUID.randomUUID().toString())
        AndroidCallStore(context).use { store ->
            store.grant(CALL_SCOPE, sim, true)
            val event =
                IncomingCallEvent(
                    IncomingCallId(UUID.randomUUID().toString(), UUID.randomUUID().toString(), sim),
                    1,
                    Instant.parse("2026-12-16T10:00:00Z"),
                    IncomingCallState.Ringing,
                    null,
                )
            store.capture(CALL_SCOPE, event, nowMillis + 60_000)
            assertTrue("call grant seeded", store.granted(CALL_SCOPE, sim))
            assertEquals("call pending seeded", 1, store.pending(CALL_SCOPE, nowMillis).size)
        }
    }

    private fun assertCallsCleared(nowMillis: Long) {
        AndroidCallStore(context).use { store ->
            assertTrue("call pending", store.pending(CALL_SCOPE, nowMillis).isEmpty())
        }
    }

    private fun seedNotifications(now: Instant) {
        val grants = AndroidNotificationGrants(context)
        grants.save(NOTIFICATION_SCOPE, NOTIFICATION_APP, NotificationAppGrant(view = true, reply = true))
        val activation = checkNotNull(grants.activation(NOTIFICATION_SCOPE, NOTIFICATION_APP))
        val capture =
            NotificationCapture(
                NOTIFICATION_SCOPE,
                UUID.randomUUID().toString(),
                NOTIFICATION_APP,
                "platform-hash-fixture",
                activation,
                now.plus(1.hours),
                now.plus(1.hours),
            )
        AndroidNotificationOutbox(context).use { outbox ->
            outbox.post(
                capture,
                authorized = { true },
                content = {
                    NotificationContent(
                        "Messages",
                        null,
                        "Title",
                        listOf(NotificationMessage(UUID.randomUUID().toString(), null, "Body")),
                        false,
                    )
                },
            )
            assertEquals("notification pending seeded", 1, outbox.pending(NOTIFICATION_SCOPE, now).size)
        }
    }

    private fun assertNotificationsCleared(now: Instant) {
        val grants = AndroidNotificationGrants(context)
        assertFalse("notification grant", grants.read(NOTIFICATION_SCOPE, NOTIFICATION_APP).view)
        assertNull("notification activation", grants.activation(NOTIFICATION_SCOPE, NOTIFICATION_APP))
        AndroidNotificationOutbox(context).use { outbox ->
            assertTrue("notification pending", outbox.pending(NOTIFICATION_SCOPE, now).isEmpty())
        }
    }

    private fun seedDeviceStatus(now: Instant) {
        AndroidDeviceStatusStore(context).use { store ->
            store.capture(CHALLENGE_OLD, DeviceStatus(50, ChargingState.NotCharging, ConnectivityState.Offline, now))
            assertNotNull("device status seeded", store.pending(CHALLENGE_OLD))
        }
    }

    @Test
    fun interruptedRemovalFailsClosedAndCompletesOnTheNextLoad() =
        runBlocking {
            val fixture = ForgetFixture(context)
            try {
                fixture.authority.save(fixture.linkedSource(CHALLENGE_OLD))
                // Simulates a process kill after the removal marker was committed and before the record was removed.
                fixture.markRemovalPending()
                assertNull("a pending removal never yields a usable link", fixture.authority.load())
                assertNull("the next load finishes the removal", fixture.authority.load())
                assertFalse(
                    "the stored authority record is gone",
                    fixture.preferences().contains(AUTHORITY_RECORD_KEY),
                )
            } finally {
                fixture.close()
            }
        }

    private companion object {
        val SMS_GRANT = SmsGrantScope(CHALLENGE_OLD, consentRevision = 2, lifecycleRevision = 1)
        val CALL_SCOPE = CallCaptureScope(CHALLENGE_OLD, 2, 1)
        val NOTIFICATION_SCOPE = NotificationGrantScope(CHALLENGE_OLD, 1, 1)
        val NOTIFICATION_APP = NotificationApp("example.messages")
        const val CHALLENGE_OLD = "00000000-0000-0000-0000-000000004501"
        const val CHALLENGE_NEW = "00000000-0000-0000-0000-000000004503"
        const val AUTHORITY_RECORD_KEY = "source_authority"
    }
}

private class ForgetFixture(
    private val context: Context,
) {
    val keys = AndroidPairingKeys(context)
    private val crypto = AndroidDeliveryCrypto(keys)
    private val recipients = AndroidRecipientKeys(context, keys, crypto)
    val deliveryStore = AndroidDeliveryStore(context)
    val authority = AndroidPairingAuthorityStore(context, keys, deliveryStore)
    val session = AndroidSessionStore(context)
    private val device = DeliveryDevice("account-forget", "primary-forget", 1, "signing-forget")

    suspend fun recipientPublicKey(): ByteArray = crypto.publicKey(recipients.key(device))

    suspend fun linkedSource(challenge: String): LinkedSource {
        val publicKey = keys.publicKey()
        val fingerprint = checkNotNull(keys.fingerprint(publicKey))
        val transcript =
            PairingTranscript(
                PairingOffer(challenge, fingerprint, EXPIRES_AT),
                "account-forget",
                PairingParty(SOURCE_DEVICE_ID, fingerprint),
                PairingParty("primary-forget", fingerprint),
            )
        val exchange =
            PairingExchange(
                transcript,
                publicKey,
                publicKey,
                1,
                null,
                SourceDevice.of("Google", "Pixel", "15"),
                "c".repeat(64),
                PairingNonce("a".repeat(64)),
                PairingNonce("b".repeat(64)),
            )
        val approval = PairingApproval(1, EXPIRES_AT, "confirmation-fixture", "authorization-fixture")
        return LinkedSource(SourcePairingOffer(transcript.offer, "credential-fixture", null), exchange, approval, 1, 0)
    }

    fun preferences() = context.getSharedPreferences("mirrorline-pairing", Context.MODE_PRIVATE)

    fun markRemovalPending() {
        preferences().edit().putBoolean("source_removal_pending", true).commit()
    }

    suspend fun close() {
        session.clear()
        authority.clear()
    }

    private companion object {
        const val SOURCE_DEVICE_ID = "00000000-0000-0000-0000-000000004502"
        val EXPIRES_AT: Instant = Instant.parse("2030-01-01T00:00:00Z")
    }
}

private fun LinkedSource.challengeId(): String = offer.offer.challengeId
