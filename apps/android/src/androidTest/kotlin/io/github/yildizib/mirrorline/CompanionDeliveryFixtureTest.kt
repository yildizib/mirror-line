package io.github.yildizib.mirrorline

import android.content.Context
import android.database.DatabaseUtils
import android.database.DatabaseUtils.longForQuery
import android.database.sqlite.SQLiteDatabase
import androidx.test.platform.app.InstrumentationRegistry
import io.github.yildizib.mirrorline.client.pairing.application.PairingResult
import io.github.yildizib.mirrorline.client.pairing.application.PairingTrust
import io.github.yildizib.mirrorline.delivery.domain.DeliveryDevice
import io.github.yildizib.mirrorline.delivery.domain.DeliveryEnvelope
import io.github.yildizib.mirrorline.delivery.domain.RecipientKeyBinding
import io.github.yildizib.mirrorline.delivery.domain.StatusDeliveryEvent
import io.github.yildizib.mirrorline.pairing.domain.DeviceRole
import io.github.yildizib.mirrorline.pairing.domain.LinkStatus
import io.github.yildizib.mirrorline.pairing.domain.PermissionAuthority
import kotlinx.coroutines.runBlocking
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Assume.assumeTrue
import org.junit.Test
import java.io.File
import java.util.UUID
import kotlin.time.Clock
import kotlin.time.Duration.Companion.minutes

private const val PRIMARY_IDENTITY = "phase4-companion-primary.json"
private const val COMPANION_RECIPIENT = "phase4-companion-recipient.json"
private const val COMPANION_ENVELOPE = "phase4-companion-envelope.json"
private const val DELIVERY_DATABASE = "encrypted-delivery.db"

/** Deliberately provisions trust through the isolated test harness, without a Companion enrollment endpoint. */
class CompanionDeliveryFixtureTest {
    @Test
    fun runCompanionFixture() {
        val args = InstrumentationRegistry.getArguments()
        val stage = args.getString("companionFixture")
        assumeTrue("Requires the isolated Companion fixture.", stage != null)
        val fixture = CompanionDeliveryFixture(InstrumentationRegistry.getInstrumentation().targetContext)
        runBlocking {
            when (stage) {
                "primary" -> fixture.exportPrimary()
                "companion" -> fixture.exportRecipient()
                "forward" -> fixture.forward(checkNotNull(args.getString("messageId")))
                "receive" -> fixture.receive(checkNotNull(args.getString("expectedBefore")).toLong())
                else -> error("Unknown Companion fixture stage.")
            }
        }
    }
}

private class CompanionDeliveryFixture(
    private val context: Context,
) {
    private val keys = AndroidPairingKeys(context)
    private val crypto = AndroidDeliveryCrypto(keys)
    private val recipients = AndroidRecipientKeys(context, keys, crypto)
    private val now = Clock.System::now

    suspend fun exportPrimary() {
        val primary = currentPrimary()
        write(
            PRIMARY_IDENTITY,
            JSONObject()
                .put("device", primary.device.fixtureJson())
                .put("challenge", primary.challenge)
                .put("signingKey", keys.publicKey()),
        )
    }

    suspend fun exportRecipient() {
        val primary = read(PRIMARY_IDENTITY).getJSONObject("device").fixtureDevice()
        val signingKey = keys.publicKey()
        val companion = primary.copy(deviceId = UUID.randomUUID().toString(), signingKeyId = fingerprint(signingKey))
        val (binding, proof) = recipients.proof(companion)
        write(
            COMPANION_RECIPIENT,
            JSONObject()
                .put("device", companion.fixtureJson())
                .put("publicKey", binding.publicKey)
                .put("signingKey", signingKey)
                .put("proof", proof),
        )
    }

    suspend fun forward(message: String) {
        val current = currentPrimary()
        val primary = read(PRIMARY_IDENTITY)
        assertEquals(current.device, primary.getJSONObject("device").fixtureDevice())
        assertEquals(current.challenge, primary.getString("challenge"))
        val recipient = verifiedRecipient(current.device)
        val original = readPrimaryEnvelope(current, message)
        val grant =
            PermissionAuthority(
                DeviceRole.Companion,
                LinkStatus.Active,
                current.consent.revision,
                now() + 5.minutes,
                setOf(StatusDeliveryEvent.permission),
            )
        val forwarder = CompanionStatusForwarder(crypto, keys, now)
        assertNull(forwarder.seal(original, recipient, current.consent, grant.copy(grants = emptySet())))
        assertNull(forwarder.seal(original, recipient, current.consent, grant.copy(status = LinkStatus.Suspended)))
        val stale = grant.copy(consentRevision = grant.consentRevision - 1)
        assertNull(forwarder.seal(original, recipient, current.consent, stale))
        assertNull(forwarder.seal(original, recipient, current.consent.copy(permissions = emptySet()), grant))
        val forwarded = checkNotNull(forwarder.seal(original, recipient, current.consent, grant))
        assertEquals(original.envelope.header.messageId, forwarded.header.messageId)
        assertNotEquals(original.envelope.header.recipientKeyId, forwarded.header.recipientKeyId)
        assertFalse(original.envelope.ciphertext.contentEquals(forwarded.ciphertext))
        write(COMPANION_ENVELOPE, forwarded.toDeliveryJson())
        println("Companion fixture: unauthorized grants denied; event re-encrypted for Companion.")
    }

    suspend fun receive(expectedBefore: Long) {
        val primary = read(PRIMARY_IDENTITY)
        val trusted = primary.getJSONObject("device").fixtureDevice()
        val trustedKey = primary.getString("signingKey")
        assertEquals(trusted.signingKeyId, fingerprint(trustedKey))
        val companion = read(COMPANION_RECIPIENT).getJSONObject("device").fixtureDevice()
        assertEquals(companion.signingKeyId, fingerprint(keys.publicKey()))
        assertEquals(trusted.accountId, companion.accountId)
        assertEquals(trusted.generation, companion.generation)
        val envelope = read(COMPANION_ENVELOPE).deliveryEnvelope()
        assertEquals(trusted.deviceId, envelope.header.senderId)
        assertEquals(companion.deviceId, envelope.header.recipientId)
        assertEquals(trusted.generation, envelope.header.authorityGeneration)
        val recipientKey = recipients.key(companion)
        val changed = envelope.ciphertext.copyOf()
        changed[0] = (changed[0].toInt() xor 1).toByte()
        val tampered = DeliveryEnvelope(envelope.header, envelope.encapsulatedKey, changed, envelope.signature)
        assertNull(crypto.open(tampered, trustedKey, recipientKey, now()))
        val payload = checkNotNull(crypto.open(envelope, trustedKey, recipientKey, now()))
        assertTrue(StatusDeliveryEvent.matches(envelope.header, payload))
        val challenge = primary.getString("challenge")
        val scope = "${trusted.accountId}:${companion.deviceId}:${trusted.generation}:$challenge"
        val wireEnvelope = envelope.toDeliveryJson().toString()
        AndroidDeliveryStore(context).use { store ->
            val db = store.writableDatabase
            assertEquals(expectedBefore, receiptCount(db))
            assertTrue(store.commitStatus(scope, envelope.header.messageId, wireEnvelope, payload))
            assertEquals(1L, receiptCount(db))
        }
        println("Companion fixture: tampering rejected; durable SQLite count $expectedBefore -> 1.")
    }

    private suspend fun currentPrimary(): FixturePrimary {
        val token = checkNotNull(AndroidSessionStore(context).read()).accessToken
        val links = LocalLinkLifecycleApi().list(token).success()
        val link = links.single { it.status == LinkStatus.Active }
        val progress = LocalPairingApi(keys).primaryProgress(token, link.challengeId).success()
        val exchange = checkNotNull(progress.exchange)
        val trust = PairingTrust(keys, now)
        assertTrue(trust.hasSourceProof(exchange))
        assertTrue(trust.verifyLinked(exchange, checkNotNull(progress.approval)))
        val consent = checkNotNull(trust.verifiedConsent(exchange, progress.consent))
        val device = LocalDeliveryKeys(recipients).register(token, null).success()
        val transcript = exchange.transcript
        assertEquals(transcript.accountId, device.accountId)
        assertEquals(transcript.primary.deviceId, device.deviceId)
        return FixturePrimary(device, link.challengeId, transcript.source.deviceId, exchange.sourcePublicKey, consent)
    }

    private fun verifiedRecipient(primary: DeliveryDevice): RecipientKeyBinding {
        val fixture = read(COMPANION_RECIPIENT)
        val device = fixture.getJSONObject("device").fixtureDevice()
        val signingKey = fixture.getString("signingKey")
        val binding = RecipientKeyBinding(device, fixture.getString("publicKey"))
        assertEquals(primary.accountId, device.accountId)
        assertEquals(primary.generation, device.generation)
        assertNotEquals(primary.deviceId, device.deviceId)
        assertEquals(device.signingKeyId, fingerprint(signingKey))
        assertTrue(keys.verify(signingKey, binding.signedBytes(), fixture.getString("proof")))
        return binding
    }

    private suspend fun readPrimaryEnvelope(
        primary: FixturePrimary,
        message: String,
    ): VerifiedStatus {
        val scope =
            "${primary.device.accountId}:${primary.device.deviceId}:${primary.device.generation}:" +
                "${primary.challenge}:${primary.sourceId}"
        val file = context.getDatabasePath(DELIVERY_DATABASE)
        val record =
            SQLiteDatabase.openDatabase(file.path, null, SQLiteDatabase.OPEN_READONLY).use { db ->
                val query = "SELECT envelope FROM inbox WHERE scope = ? AND message_id = ?"
                DatabaseUtils.stringForQuery(db, query, arrayOf(scope, message))
            }
        val envelope = JSONObject(record).deliveryEnvelope()
        assertEquals(primary.sourceId, envelope.header.senderId)
        assertEquals(primary.device.deviceId, envelope.header.recipientId)
        assertEquals(primary.device.generation, envelope.header.authorityGeneration)
        val payload = checkNotNull(crypto.open(envelope, primary.sourceKey, recipients.key(primary.device), now()))
        assertTrue(StatusDeliveryEvent.matches(envelope.header, payload))
        return VerifiedStatus(envelope, payload)
    }

    private fun receiptCount(db: SQLiteDatabase): Long = longForQuery(db, "SELECT count(*) FROM inbox", null)

    private fun fingerprint(signingKey: String): String = checkNotNull(keys.fingerprint(signingKey))

    private fun read(file: String): JSONObject = JSONObject(File(context.filesDir, file).readText())

    private fun write(
        file: String,
        json: JSONObject,
    ) = File(context.filesDir, file).writeText(json.toString())
}

private fun DeliveryDevice.fixtureJson(): JSONObject =
    JSONObject()
        .put("accountId", accountId)
        .put("deviceId", deviceId)
        .put("generation", generation)
        .put("signingKeyId", signingKeyId)

private fun JSONObject.fixtureDevice(): DeliveryDevice =
    DeliveryDevice(getString("accountId"), getString("deviceId"), getLong("generation"), getString("signingKeyId"))

private fun <T> PairingResult<T>.success(): T = checkNotNull((this as? PairingResult.Success)?.value)
