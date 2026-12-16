package io.github.yildizib.mirrorline

import android.content.Context
import androidx.test.platform.app.InstrumentationRegistry
import io.github.yildizib.mirrorline.client.account.application.PrimarySession
import io.github.yildizib.mirrorline.client.pairing.application.LinkedSource
import io.github.yildizib.mirrorline.client.pairing.application.PairingExchange
import io.github.yildizib.mirrorline.client.pairing.application.SourcePairingOffer
import io.github.yildizib.mirrorline.delivery.domain.DeliveryDevice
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
 * Safe behaviour of forgetting or removing one Source link on a phone that may also run the Main.
 * Keys are device-wide: they are kept while a Main session is present, because the Main uses them.
 * The link's own record is always removed, and an interrupted removal stays closed until it completes.
 */
class SourceLinkForgetStoreTest {
    private val context: Context = InstrumentationRegistry.getInstrumentation().targetContext

    @Test
    fun forgettingALinkWithMainSignedInKeepsTheSharedDeviceAndRecipientKeys() =
        runBlocking {
            val fixture = ForgetFixture(context)
            try {
                fixture.session.write(PrimarySession("access-token-fixture", "refresh-token-fixture"))
                fixture.authority.save(fixture.linkedSource())
                val signingBefore = fixture.keys.publicKey()
                val recipientBefore = fixture.recipientPublicKey()

                fixture.authority.clear()

                assertNull("link record is removed", fixture.authority.load())
                assertEquals("device signing key is kept", signingBefore, fixture.keys.publicKey())
                assertEquals("recipient key is kept", recipientBefore.toList(), fixture.recipientPublicKey().toList())
                assertNotNull("Main session is kept", fixture.session.read())
            } finally {
                fixture.close()
            }
        }

    @Test
    fun forgettingALinkWithoutMainSignedInReplacesTheDeviceKeysAsBefore() =
        runBlocking {
            val fixture = ForgetFixture(context)
            try {
                fixture.authority.save(fixture.linkedSource())
                val signingBefore = fixture.keys.publicKey()

                fixture.authority.clear()

                assertNull("link record is removed", fixture.authority.load())
                assertFalse(
                    "device signing key is replaced when nothing else needs it",
                    signingBefore == fixture.keys.publicKey(),
                )
            } finally {
                fixture.close()
            }
        }

    @Test
    fun interruptedRemovalFailsClosedAndCompletesOnTheNextLoad() =
        runBlocking {
            val fixture = ForgetFixture(context)
            try {
                fixture.authority.save(fixture.linkedSource())
                // Simulates a process kill after the removal marker was committed and before the record was removed.
                fixture.markRemovalPending()

                assertNull("a pending removal never yields a usable link", fixture.authority.load())
                assertNull("the next load finishes the removal", fixture.authority.load())
                assertNull("the record stays removed", fixture.authority.load())
            } finally {
                fixture.close()
            }
        }
}

private class ForgetFixture(
    private val context: Context,
) {
    val keys = AndroidPairingKeys(context)
    private val crypto = AndroidDeliveryCrypto(keys)
    private val recipients = AndroidRecipientKeys(context, keys, crypto)
    val authority = AndroidPairingAuthorityStore(context, keys, recipients, AndroidDeliveryStore(context))
    val session = AndroidSessionStore(context)
    private val device = DeliveryDevice("account-forget", "primary-forget", 1, "signing-forget")

    suspend fun recipientPublicKey(): ByteArray = crypto.publicKey(recipients.key(device))

    suspend fun linkedSource(): LinkedSource {
        val publicKey = keys.publicKey()
        val fingerprint = checkNotNull(keys.fingerprint(publicKey))
        val transcript =
            PairingTranscript(
                PairingOffer(CHALLENGE_ID, fingerprint, EXPIRES_AT),
                "account-forget",
                PairingParty(SOURCE_DEVICE_ID, fingerprint),
                PairingParty("primary-forget", fingerprint),
            )
        val exchange = PairingExchange(transcript, publicKey, publicKey, 1, null)
        val approval = PairingApproval(1, EXPIRES_AT, "confirmation-fixture", "authorization-fixture")
        return LinkedSource(SourcePairingOffer(transcript.offer, "credential-fixture", null), exchange, approval, 1, 0)
    }

    fun markRemovalPending() {
        val preferences = context.getSharedPreferences("mirrorline-pairing", Context.MODE_PRIVATE)
        preferences.edit().putBoolean("source_removal_pending", true).commit()
    }

    suspend fun close() {
        session.clear()
        authority.clear()
    }

    private companion object {
        const val CHALLENGE_ID = "00000000-0000-0000-0000-000000004501"
        const val SOURCE_DEVICE_ID = "00000000-0000-0000-0000-000000004502"
        val EXPIRES_AT: Instant = Instant.parse("2030-01-01T00:00:00Z")
    }
}
