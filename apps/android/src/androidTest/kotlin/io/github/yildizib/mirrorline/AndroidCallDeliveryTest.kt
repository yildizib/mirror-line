package io.github.yildizib.mirrorline

import android.app.Notification
import android.app.NotificationManager
import android.telephony.TelephonyManager
import androidx.test.platform.app.InstrumentationRegistry
import io.github.yildizib.mirrorline.calls.domain.CallSim
import io.github.yildizib.mirrorline.calls.domain.IncomingCallEvent
import io.github.yildizib.mirrorline.calls.domain.IncomingCallState
import io.github.yildizib.mirrorline.client.pairing.application.CallHistoryScope
import io.github.yildizib.mirrorline.client.pairing.application.PairingResult
import io.github.yildizib.mirrorline.client.pairing.application.VerifiedDeliveryLink
import io.github.yildizib.mirrorline.delivery.domain.DeliveryDevice
import io.github.yildizib.mirrorline.delivery.domain.DeliveryHeader
import io.github.yildizib.mirrorline.delivery.domain.DeliveryPurpose
import io.github.yildizib.mirrorline.pairing.domain.SharingPermission
import io.github.yildizib.mirrorline.pairing.domain.SourceConsent
import kotlinx.coroutines.delay
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.withTimeout
import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Assume.assumeTrue
import org.junit.Test
import java.io.ByteArrayInputStream
import java.io.ByteArrayOutputStream
import java.net.HttpURLConnection
import java.net.URL
import java.util.UUID
import kotlin.io.encoding.Base64
import kotlin.time.Clock
import kotlin.time.Duration.Companion.days
import kotlin.time.Duration.Companion.minutes

class AndroidCallDeliveryTest {
    private val context = InstrumentationRegistry.getInstrumentation().targetContext
    private val keys = AndroidPairingKeys(context)
    private val crypto = AndroidDeliveryCrypto(keys)
    private val recipients = AndroidRecipientKeys(context, keys, crypto)
    private val database = "calls-fixture-${id()}.db"
    private val protection = AndroidKeystoreBox(database)

    @Test
    fun backgroundCallNotificationHidesNumberAndIsCanceledOnEnd() =
        runBlocking {
            val manager = context.getSystemService(NotificationManager::class.java)
            assumeTrue("Grant notification permission on the isolated emulator.", manager.areNotificationsEnabled())
            val (ring, end) = observe(id())
            val notifications = AndroidCallNotifications(context) { false }
            val scope = id()
            try {
                notifications.observe(scope, ring.copy(caller = "+12025550199"))
                val posted =
                    withTimeout(NOTIFICATION_TIMEOUT_MS) {
                        var result = manager.callNotification()
                        while (result == null) {
                            delay(NOTIFICATION_POLL_MS)
                            result = manager.callNotification()
                        }
                        result
                    }
                assertEquals(Notification.VISIBILITY_SECRET, posted.visibility)
                assertEquals("Incoming call on a linked device", posted.extras.getString(Notification.EXTRA_TITLE))
                assertNull(posted.extras.getString(Notification.EXTRA_TEXT))
                notifications.observe(scope, end)
                withTimeout(NOTIFICATION_TIMEOUT_MS) {
                    while (manager.callNotification() != null) {
                        delay(NOTIFICATION_POLL_MS)
                    }
                }
            } finally {
                notifications.observe(scope, end)
            }
        }

    @Test
    fun defaultRetentionRemovesHistoryWithoutAllowingReplayToRestoreIt() =
        runBlocking {
            val link = link()
            val (_, end) = observe(link.peer.device.deviceId)
            val scope = link.storageScope
            val receipt = id()
            try {
                AndroidCallStore(context, database, protection).use { store ->
                    assertEquals(CallReceipt.Advanced, store.commit(scope, receipt, "fixture-digest", end))
                    assertEquals(listOf(end), store.history(scope, end.observedAt + 90.days))
                    assertTrue(store.history(scope, end.observedAt + 91.days).isEmpty())
                    assertEquals(CallReceipt.Known, store.commit(scope, receipt, "fixture-digest", end))
                    assertTrue(store.history(scope).isEmpty())
                }
            } finally {
                context.deleteDatabase(database)
                protection.clear()
            }
        }

    @Test
    fun sourceReusesSealedEnvelopeAfterUploadFailureAndRevocationDropsPendingCalls() =
        runBlocking {
            val receiver = link()
            val link = receiver.copy(local = receiver.peer.device, peer = recipients.proof(receiver.local).first)
            val (ring, ended) = observe(link.local.deviceId)
            val scope = CallCaptureScope(link.challengeId, link.consent.revision, link.lifecycleRevision)
            val expiry = (Clock.System.now() + 1.minutes).toEpochMilliseconds()
            val attempts = mutableListOf<ByteArrayOutputStream>()
            val queue =
                LocalDeliveryQueue {
                    val status = if (attempts.isEmpty()) HTTP_UNAVAILABLE else HTTP_ACCEPTED
                    FixtureCallResponse(status).also { attempts.add(it.sent) }
                }
            try {
                AndroidCallStore(context, database, protection).use { store ->
                    val upload = AndroidCallDelivery(context, store, crypto, keys, queue) { ring.call.sim }
                    store.capture(scope, ring, expiry)
                    assertTrue(store.pending(scope, 0).isEmpty())
                    store.grant(scope, ring.call.sim, true)
                    store.capture(scope, ring, expiry)
                    assertEquals(PairingResult.Unavailable, upload.send(link))
                    assertEquals(PairingResult.Success(1), upload.send(link))
                    assertEquals(2, attempts.size)
                    assertEquals(attempts[0].toString(), attempts[1].toString())
                    assertFalse(attempts[0].toString().contains(ring.call.callId))
                    store.capture(scope, ended, expiry)
                    store.grant(scope, ring.call.sim, false)
                    store.grant(scope, ring.call.sim, true)
                    assertTrue(store.pending(scope, 0).isEmpty())
                }
            } finally {
                context.deleteDatabase(database)
                protection.clear()
            }
        }

    @Test
    fun protectedCallIsCommittedBeforeAckAndAnAckRetryDoesNotDuplicateOrReviveIt() =
        runBlocking {
            val link = link()
            val (ring, ended) = observe(link.peer.device.deviceId)
            val page = JSONObject().put("items", JSONArray().put(envelope(link, ended)).put(envelope(link, ring)))
            var acknowledgements = 0
            val queue =
                LocalDeliveryQueue { path ->
                    if (!path.endsWith("/ack")) {
                        FixtureCallResponse(HTTP_OK, page.toString())
                    } else {
                        AndroidCallStore(context, database, protection).use { independentReader ->
                            assertEquals(listOf(ended), independentReader.history(link.storageScope))
                            val db = independentReader.readableDatabase
                            db.rawQuery("SELECT payload FROM call_history", null).use {
                                assertTrue(it.moveToFirst())
                                assertFalse(it.getString(0).contains(ended.call.callId))
                            }
                        }
                        val status = if (++acknowledgements == 1) HTTP_UNAVAILABLE else HTTP_EMPTY
                        FixtureCallResponse(status)
                    }
                }
            try {
                AndroidCallStore(context, database, protection).use {
                    assertEquals(PairingResult.Unavailable, delivery(it, queue).receiveEvents(link))
                }
                AndroidCallStore(context, database, protection).use {
                    assertEquals(PairingResult.Success(2), delivery(it, queue).receiveEvents(link))
                    assertEquals(listOf(ended), it.history(link.storageScope))
                }
                assertEquals(3, acknowledgements)
            } finally {
                context.deleteDatabase(database)
                protection.clear()
            }
        }

    @Test
    fun undecodableCallHistoryRowFailsAsStorageFailureAndIsKept() =
        assertCorruptCallHistoryFailsAsStorage { _, seal -> seal(UNDECODABLE_HISTORY_PLAINTEXT.encodeToByteArray()) }

    @Test
    fun tamperedCallHistoryCiphertextFailsAsStorageFailureAndIsKept() =
        assertCorruptCallHistoryFailsAsStorage { stored, _ -> tamperCiphertext(stored) }

    @Test
    fun malformedCallHistoryEncodingFailsAsStorageFailureAndIsKept() =
        assertCorruptCallHistoryFailsAsStorage { _, _ -> "not base64 at all!" }

    @Test
    fun corruptCallHistoryRowBlocksLaterCommitWithoutReplacingIt() =
        runBlocking {
            val link = link()
            val (_, corrupt) = observe(link.peer.device.deviceId)
            val scope = link.storageScope
            try {
                AndroidCallStore(context, database, protection).use { store ->
                    assertEquals(CallReceipt.Advanced, store.commit(scope, id(), "fixture-digest", corrupt))
                    store.corruptHistoryRow(scope, corrupt) { _, seal ->
                        seal(UNDECODABLE_HISTORY_PLAINTEXT.encodeToByteArray())
                    }
                    val later = corrupt.copy(revision = corrupt.revision + 1)
                    val failure = runCatching { store.commit(scope, id(), "later-digest", later) }
                    assertStorageFailure(failure.exceptionOrNull())
                    assertEquals(1, store.historyRowCount(scope))
                }
            } finally {
                context.deleteDatabase(database)
                protection.clear()
            }
        }

    private fun assertCorruptCallHistoryFailsAsStorage(replacement: HistoryRowReplacement) =
        runBlocking {
            val link = link()
            val (_, valid) = observe(link.peer.device.deviceId)
            val (_, corrupt) = observe(link.peer.device.deviceId)
            val scope = link.storageScope
            val historyScope =
                CallHistoryScope(link.local, link.challengeId, link.peer.device.deviceId, canSendSms = false)
            try {
                AndroidCallStore(context, database, protection).use { store ->
                    assertEquals(CallReceipt.Advanced, store.commit(scope, id(), "fixture-digest", valid))
                    assertEquals(CallReceipt.Advanced, store.commit(scope, id(), "fixture-digest", corrupt))
                    store.corruptHistoryRow(scope, corrupt, replacement)
                    val failure =
                        runCatching { delivery(store, LocalDeliveryQueue()).callHistory(listOf(historyScope)) }
                    assertStorageFailure(failure.exceptionOrNull())
                    assertEquals(2, store.historyRowCount(scope))
                }
            } finally {
                context.deleteDatabase(database)
                protection.clear()
            }
        }

    private fun AndroidCallStore.corruptHistoryRow(
        scope: String,
        event: IncomingCallEvent,
        replacement: HistoryRowReplacement,
    ) {
        val id = "${event.call.callId}:${event.call.sim.activationId}"
        val stored =
            readableDatabase
                .rawQuery(
                    "SELECT payload FROM call_history WHERE scope = ? AND id = ?",
                    arrayOf(scope, id),
                ).use {
                    it.moveToFirst()
                    it.getString(0)
                }
        val seal: (ByteArray) -> String = { plaintext ->
            this@AndroidCallDeliveryTest.protection.encrypt(plaintext, callHistoryAad(scope, id))
        }
        writableDatabase.execSQL(
            "UPDATE call_history SET payload = ? WHERE scope = ? AND id = ?",
            arrayOf(replacement(stored, seal), scope, id),
        )
    }

    private fun AndroidCallStore.historyRowCount(scope: String): Int =
        readableDatabase.rawQuery("SELECT COUNT(*) FROM call_history WHERE scope = ?", arrayOf(scope)).use {
            it.moveToFirst()
            it.getInt(0)
        }

    private fun observe(source: String): Pair<IncomingCallEvent, IncomingCallEvent> {
        val now = Clock.System.now()
        val observation = IncomingCallObservation(source, CallSim(0, id()))
        assertNull(observation.update(TelephonyManager.CALL_STATE_RINGING, now))
        assertNull(observation.update(TelephonyManager.CALL_STATE_IDLE, now))
        val ring = checkNotNull(observation.update(TelephonyManager.CALL_STATE_RINGING, now))
        assertNull(observation.update(TelephonyManager.CALL_STATE_RINGING, now))
        val ended = checkNotNull(observation.update(TelephonyManager.CALL_STATE_IDLE, now))
        assertEquals(IncomingCallState.Unknown, ended.state)
        return ring to ended
    }

    private suspend fun link(): VerifiedDeliveryLink {
        val fingerprint = checkNotNull(keys.fingerprint(keys.publicKey()))
        val primary = DeliveryDevice(id(), id(), 1, fingerprint)
        val source = primary.copy(deviceId = id())
        return VerifiedDeliveryLink(
            "local-fixture",
            id(),
            primary,
            recipients.proof(source).first,
            keys.publicKey(),
            SourceConsent(1, setOf(SharingPermission.ViewCalls)),
            1,
        )
    }

    private suspend fun envelope(
        link: VerifiedDeliveryLink,
        event: IncomingCallEvent,
    ): JSONObject {
        val encoded = recipients.proof(link.local).first.publicKey
        val key = Base64.UrlSafe.withPadding(Base64.PaddingOption.ABSENT).decode(encoded)
        val now = Clock.System.now()
        val header =
            DeliveryHeader(
                DeliveryHeader.VERSION,
                id(),
                event.call.sourceId,
                link.local.deviceId,
                link.local.generation,
                keys.digest(key).toHexString(),
                now + 1.minutes,
                DeliveryPurpose.Event,
                SharingPermission.ViewCalls,
            )
        val signed = crypto.seal(header, key, CallEventJson.encode(event), now)
        return JSONObject().put("envelope", signed.toDeliveryJson())
    }

    private fun delivery(
        store: AndroidCallStore,
        queue: LocalDeliveryQueue,
    ): AndroidDeliveryEvents {
        val events = AndroidDeliveryStore(context)
        val outbox = AndroidSmsOutbox(context)
        return AndroidDeliveryEvents(
            crypto,
            keys,
            recipients,
            events,
            AndroidSmsInbox(context),
            queue,
            AndroidSmsUpload(context, outbox, crypto, keys, queue),
            calls = AndroidCallDelivery(context, store, crypto, keys, queue),
        )
    }
}

private class FixtureCallResponse(
    private val status: Int,
    private val response: String = "",
) : HttpURLConnection(URL("http://localhost")) {
    val sent = ByteArrayOutputStream()

    override fun connect() = Unit

    override fun disconnect() = Unit

    override fun usingProxy(): Boolean = false

    override fun getResponseCode(): Int = status

    override fun getInputStream() = ByteArrayInputStream(response.encodeToByteArray())

    override fun getOutputStream() = sent
}

private fun id(): String = UUID.randomUUID().toString()

/** Mirrors the authenticated context of a stored call history row; the fixture needs it to seal valid-looking rows. */
private fun callHistoryAad(
    scope: String,
    id: String,
): ByteArray = JSONArray(listOf("mirrorline/call/1", "history", scope, id)).toString().encodeToByteArray()

private fun NotificationManager.callNotification(): Notification? =
    activeNotifications.singleOrNull { it.notification.channelId == "mirrorline-mirrored-calls" }?.notification

private const val NOTIFICATION_TIMEOUT_MS = 3_000L
private const val NOTIFICATION_POLL_MS = 40L

private const val HTTP_OK = 200
private const val HTTP_EMPTY = 204
private const val HTTP_ACCEPTED = 202
private const val HTTP_UNAVAILABLE = 503
