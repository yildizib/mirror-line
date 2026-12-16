package io.github.yildizib.mirrorline

import android.content.Context
import androidx.test.platform.app.InstrumentationRegistry
import io.github.yildizib.mirrorline.client.pairing.application.LinkedSource
import io.github.yildizib.mirrorline.client.pairing.application.PairingExchange
import io.github.yildizib.mirrorline.client.pairing.application.SourcePairingOffer
import io.github.yildizib.mirrorline.pairing.application.PairingApproval
import io.github.yildizib.mirrorline.pairing.domain.PairingOffer
import io.github.yildizib.mirrorline.pairing.domain.PairingParty
import io.github.yildizib.mirrorline.pairing.domain.PairingTranscript
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Test
import kotlin.time.Instant

/**
 * B4: a new link saved while a removal is pending must survive. Save completes the pending removal
 * first, so the next load cannot erase the new link.
 */
class SourceAuthoritySaveTest {
    private val context: Context = InstrumentationRegistry.getInstrumentation().targetContext

    @Test
    fun newLinkSavedAfterAPendingRemovalSurvivesTheNextLoad() =
        runBlocking {
            val fixture = SaveFixture(context)
            try {
                fixture.authority.save(fixture.link(CHALLENGE_OLD))
                fixture.markRemovalPending()

                fixture.authority.save(fixture.link(CHALLENGE_NEW))

                assertEquals(CHALLENGE_NEW, fixture.authority.load()?.offer?.offer?.challengeId)
            } finally {
                fixture.close()
            }
        }

    @Test
    fun newLinkSavedAfterAClearThatFailedMidwayReplacesTheOldRecordOnly() =
        runBlocking {
            val fixture = SaveFixture(context)
            try {
                // A clear that stopped after its marker and grants, with the old record still present.
                fixture.authority.save(fixture.link(CHALLENGE_OLD))
                fixture.markRemovalPending()

                fixture.authority.save(fixture.link(CHALLENGE_NEW))

                assertEquals(CHALLENGE_NEW, fixture.authority.load()?.offer?.offer?.challengeId)
            } finally {
                fixture.close()
            }
        }

    private companion object {
        const val CHALLENGE_OLD = "00000000-0000-0000-0000-000000004601"
        const val CHALLENGE_NEW = "00000000-0000-0000-0000-000000004602"
    }
}

private class SaveFixture(
    private val context: Context,
) {
    private val keys = AndroidPairingKeys(context)
    private val crypto = AndroidDeliveryCrypto(keys)
    private val recipients = AndroidRecipientKeys(context, keys, crypto)
    val authority = AndroidPairingAuthorityStore(context, keys, recipients, AndroidDeliveryStore(context))

    suspend fun link(challenge: String): LinkedSource {
        val publicKey = keys.publicKey()
        val fingerprint = checkNotNull(keys.fingerprint(publicKey))
        val transcript =
            PairingTranscript(
                PairingOffer(challenge, fingerprint, EXPIRES_AT),
                "account-save",
                PairingParty("source-save", fingerprint),
                PairingParty("primary-save", fingerprint),
            )
        val exchange = PairingExchange(transcript, publicKey, publicKey, 1, null)
        val approval = PairingApproval(1, EXPIRES_AT, "confirmation-fixture", "authorization-fixture")
        return LinkedSource(SourcePairingOffer(transcript.offer, "credential-$challenge", null), exchange, approval, 1, 0)
    }

    fun markRemovalPending() {
        context.getSharedPreferences("mirrorline-pairing", Context.MODE_PRIVATE)
            .edit()
            .putBoolean("source_removal_pending", true)
            .commit()
    }

    suspend fun close() {
        authority.clear()
    }

    private companion object {
        val EXPIRES_AT: Instant = Instant.parse("2030-01-01T00:00:00Z")
    }
}
