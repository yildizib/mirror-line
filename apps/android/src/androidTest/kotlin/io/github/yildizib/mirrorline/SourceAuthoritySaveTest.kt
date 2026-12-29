package io.github.yildizib.mirrorline

import android.content.Context
import androidx.test.platform.app.InstrumentationRegistry
import io.github.yildizib.mirrorline.client.pairing.application.LinkedSource
import io.github.yildizib.mirrorline.client.pairing.application.PairingExchange
import io.github.yildizib.mirrorline.client.pairing.application.PairingStorageException
import io.github.yildizib.mirrorline.client.pairing.application.SourcePairingOffer
import io.github.yildizib.mirrorline.pairing.application.PairingApproval
import io.github.yildizib.mirrorline.pairing.domain.PairingNonce
import io.github.yildizib.mirrorline.pairing.domain.PairingOffer
import io.github.yildizib.mirrorline.pairing.domain.PairingParty
import io.github.yildizib.mirrorline.pairing.domain.PairingTranscript
import io.github.yildizib.mirrorline.pairing.domain.SourceDevice
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.launch
import kotlinx.coroutines.runBlocking
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.fail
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

                assertEquals(CHALLENGE_NEW, fixture.authority.load()?.challengeId())
            } finally {
                fixture.close()
            }
        }

    @Test
    fun aSavedLinkKeepsTheSourceDeviceAndBothNoncesAcrossALoad() =
        runBlocking {
            val fixture = SaveFixture(context)
            try {
                val saved = fixture.link(CHALLENGE_OLD)
                fixture.authority.save(saved)

                val exchange = checkNotNull(fixture.authority.load()).exchange
                assertEquals(saved.exchange.sourceDevice, exchange.sourceDevice)
                assertEquals(saved.exchange.sourceNonce, exchange.sourceNonce)
                assertEquals(saved.exchange.primaryNonce, exchange.primaryNonce)
            } finally {
                fixture.close()
            }
        }

    @Test
    fun aLinkSavedBeforeTheCommitmentProtocolLoadsWithoutNoncesAndCanBeRemoved() =
        runBlocking {
            val fixture = SaveFixture(context)
            try {
                fixture.authority.save(fixture.link(CHALLENGE_OLD))
                fixture.rewriteAsLegacyRecord()

                val loaded = checkNotNull(fixture.authority.load())
                assertEquals(null, loaded.exchange.sourceNonce)
                assertEquals(null, loaded.exchange.primaryNonce)
                assertEquals(CHALLENGE_OLD, loaded.challengeId())

                fixture.authority.clear()
                assertEquals(null, fixture.authority.load())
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

                assertEquals(CHALLENGE_NEW, fixture.authority.load()?.challengeId())
            } finally {
                fixture.close()
            }
        }

    @Test
    fun loadRacingSaveWithAPendingRemovalKeepsTheNewLink() =
        runBlocking {
            val fixture = SaveFixture(context)
            try {
                repeat(RACE_ROUNDS) { round ->
                    fixture.authority.save(fixture.link(CHALLENGE_OLD))
                    fixture.markRemovalPending()
                    coroutineScope {
                        launch(Dispatchers.IO) { fixture.authority.save(fixture.link(CHALLENGE_NEW)) }
                        launch(Dispatchers.IO) { fixture.authority.load() }
                    }
                    assertEquals("round $round", CHALLENGE_NEW, fixture.authority.load()?.challengeId())
                }
            } finally {
                fixture.close()
            }
        }

    @Test
    fun aStoredRecordThatCannotBeReadFailsClosed() =
        runBlocking {
            val fixture = SaveFixture(context)
            val preferences = context.getSharedPreferences("mirrorline-pairing", Context.MODE_PRIVATE)
            try {
                preferences.edit().putString("source_authority", "not base64 !!").commit()
                assertFailsWithStorageError { fixture.authority.load() }

                val notJson = AndroidKeystoreBox("mirrorline-pairing-authority").encrypt("not json".encodeToByteArray())
                preferences.edit().putString("source_authority", notJson).commit()
                assertFailsWithStorageError { fixture.authority.load() }
            } finally {
                fixture.close()
            }
        }

    private suspend fun assertFailsWithStorageError(read: suspend () -> Any?) {
        try {
            read()
            fail("a record that cannot be read must not load")
        } catch (_: PairingStorageException) {
            // expected: a stored record that cannot be read fails closed
        }
    }

    private companion object {
        const val RACE_ROUNDS = 1000
        const val CHALLENGE_OLD = "00000000-0000-0000-0000-000000004601"
        const val CHALLENGE_NEW = "00000000-0000-0000-0000-000000004602"
    }
}

private class SaveFixture(
    private val context: Context,
) {
    private val keys = AndroidPairingKeys(context)
    val authority = AndroidPairingAuthorityStore(context, keys, AndroidDeliveryStore(context))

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
        val offer = SourcePairingOffer(transcript.offer, "credential-$challenge", null)
        return LinkedSource(offer, exchange, approval, 1, 0)
    }

    /** Rewrites the stored record the way the first protocol saved it: no device text, no nonces. */
    fun rewriteAsLegacyRecord() {
        val box = AndroidKeystoreBox("mirrorline-pairing-authority")
        val preferences = context.getSharedPreferences("mirrorline-pairing", Context.MODE_PRIVATE)
        val record =
            JSONObject(box.decrypt(checkNotNull(preferences.getString("source_authority", null))).decodeToString())
        listOf("sourceNonce", "primaryNonce", "sourceModel", "sourceAndroid").forEach(record::remove)
        val encrypted = box.encrypt(record.toString().encodeToByteArray())
        check(preferences.edit().putString("source_authority", encrypted).commit())
    }

    fun markRemovalPending() {
        val preferences = context.getSharedPreferences("mirrorline-pairing", Context.MODE_PRIVATE)
        preferences.edit().putBoolean("source_removal_pending", true).commit()
    }

    suspend fun close() {
        authority.clear()
    }

    private companion object {
        val EXPIRES_AT: Instant = Instant.parse("2030-01-01T00:00:00Z")
    }
}

private fun LinkedSource.challengeId(): String = offer.offer.challengeId
