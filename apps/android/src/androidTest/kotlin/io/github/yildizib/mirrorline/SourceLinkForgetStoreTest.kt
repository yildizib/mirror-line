package io.github.yildizib.mirrorline

import android.content.Context
import androidx.test.platform.app.InstrumentationRegistry
import io.github.yildizib.mirrorline.client.account.application.PrimarySession
import io.github.yildizib.mirrorline.client.pairing.application.LinkedSource
import io.github.yildizib.mirrorline.client.pairing.application.PairingExchange
import io.github.yildizib.mirrorline.client.pairing.application.SourcePairingOffer
import io.github.yildizib.mirrorline.delivery.domain.DeliveryDevice
import io.github.yildizib.mirrorline.notifications.domain.NotificationApp
import io.github.yildizib.mirrorline.notifications.domain.NotificationAppGrant
import io.github.yildizib.mirrorline.pairing.application.PairingApproval
import io.github.yildizib.mirrorline.pairing.domain.PairingOffer
import io.github.yildizib.mirrorline.pairing.domain.PairingParty
import io.github.yildizib.mirrorline.pairing.domain.PairingTranscript
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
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
    fun removalClearsTheLinkGrantsAndItsOutbox() =
        runBlocking {
            val fixture = ForgetFixture(context)
            try {
                fixture.authority.save(fixture.linkedSource(CHALLENGE_OLD))
                val scope = NotificationGrantScope(CHALLENGE_OLD, 1, 1)
                val app = NotificationApp("example.messages")
                val grants = AndroidNotificationGrants(context)
                assertTrue(grants.save(scope, app, NotificationAppGrant(view = true, reply = true)))
                fixture.deliveryStore.queue(CHALLENGE_OLD, "envelope-fixture")
                assertNotNull(fixture.deliveryStore.pending(CHALLENGE_OLD))

                fixture.authority.clear()

                assertFalse("a granted app is no longer granted", grants.read(scope, app).view)
                assertNull("the grant activation is gone", grants.activation(scope, app))
                assertNull("no queued item for this link remains", fixture.deliveryStore.pending(CHALLENGE_OLD))
            } finally {
                fixture.close()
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
        val exchange = PairingExchange(transcript, publicKey, publicKey, 1, null)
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
