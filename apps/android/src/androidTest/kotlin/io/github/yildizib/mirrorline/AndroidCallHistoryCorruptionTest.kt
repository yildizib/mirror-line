package io.github.yildizib.mirrorline

import android.telephony.TelephonyManager
import androidx.test.platform.app.InstrumentationRegistry
import io.github.yildizib.mirrorline.calls.domain.CallSim
import io.github.yildizib.mirrorline.calls.domain.IncomingCallEvent
import io.github.yildizib.mirrorline.calls.domain.IncomingCallState
import io.github.yildizib.mirrorline.client.pairing.application.CallHistoryScope
import io.github.yildizib.mirrorline.client.pairing.application.VerifiedDeliveryLink
import io.github.yildizib.mirrorline.delivery.domain.DeliveryDevice
import io.github.yildizib.mirrorline.pairing.domain.SharingPermission
import io.github.yildizib.mirrorline.pairing.domain.SourceConsent
import kotlinx.coroutines.runBlocking
import org.json.JSONArray
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test
import java.util.UUID
import kotlin.time.Clock
import kotlin.time.Duration.Companion.minutes

/** Call store rows that fail to decode must surface as storage failures and stay in place. */
class AndroidCallHistoryCorruptionTest {
    private val context = InstrumentationRegistry.getInstrumentation().targetContext
    private val keys = AndroidPairingKeys(context)
    private val crypto = AndroidDeliveryCrypto(keys)
    private val recipients = AndroidRecipientKeys(context, keys, crypto)
    private val database = "calls-corruption-${id()}.db"
    private val protection = AndroidKeystoreBox(database)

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
                    val history = store.readableDatabase.rowSnapshot("call_history")
                    val receipts = store.readableDatabase.rowSnapshot("call_receipt")
                    val later = corrupt.copy(revision = corrupt.revision + 1)
                    val failure = runCatching { store.commit(scope, id(), "later-digest", later) }
                    assertStorageFailure(failure.exceptionOrNull())
                    assertEquals(history, store.readableDatabase.rowSnapshot("call_history"))
                    assertEquals(receipts, store.readableDatabase.rowSnapshot("call_receipt"))
                }
            } finally {
                context.deleteDatabase(database)
                protection.clear()
            }
        }

    @Test
    fun corruptPendingCallRowFailsAsStorageFailureAndIsKept() =
        runBlocking {
            val link = link()
            val (ring, _) = observe(link.peer.device.deviceId)
            val scope = CallCaptureScope(id(), 1, 1)
            val expiry = (Clock.System.now() + 1.minutes).toEpochMilliseconds()
            try {
                AndroidCallStore(context, database, protection).use { store ->
                    store.grant(scope, ring.call.sim, true)
                    store.capture(scope, ring, expiry)
                    store.capture(scope, ring, expiry)
                    store.corruptLatestPending(scope.key) { _, seal ->
                        seal(UNDECODABLE_HISTORY_PLAINTEXT.encodeToByteArray())
                    }
                    val pending = store.readableDatabase.rowSnapshot("call_pending")
                    assertStorageFailure(runCatching { store.pending(scope, 0) }.exceptionOrNull())
                    assertEquals(pending, store.readableDatabase.rowSnapshot("call_pending"))
                }
            } finally {
                context.deleteDatabase(database)
                protection.clear()
            }
        }

    @Test
    fun nullCallHistoryPayloadFailsAsStorageFailureThroughStoreAndAdapterAndIsKept() =
        runBlocking {
            val link = link()
            val (_, valid) = observe(link.peer.device.deviceId)
            val (_, nulled) = observe(link.peer.device.deviceId)
            val scope = link.storageScope
            val historyScope =
                CallHistoryScope(link.local, link.challengeId, link.peer.device.deviceId, canSendSms = false)
            try {
                AndroidCallStore(context, database, protection).use { store ->
                    assertEquals(CallReceipt.Advanced, store.commit(scope, id(), "fixture-digest", valid))
                    assertEquals(CallReceipt.Advanced, store.commit(scope, id(), "fixture-digest", nulled))
                    store.writableDatabase.execSQL(
                        "UPDATE call_history SET payload = NULL WHERE scope = ? AND id = ?",
                        arrayOf(scope, historyRowId(nulled)),
                    )
                    val rows = store.readableDatabase.rowSnapshot("call_history")
                    assertStorageFailure(runCatching { store.history(scope) }.exceptionOrNull())
                    val adapter = runCatching { delivery(store).callHistory(listOf(historyScope)) }
                    assertStorageFailure(adapter.exceptionOrNull())
                    assertEquals(rows, store.readableDatabase.rowSnapshot("call_history"))
                }
            } finally {
                context.deleteDatabase(database)
                protection.clear()
            }
        }

    @Test
    fun nullCallPendingPayloadFailsAsStorageFailureAndIsKept() =
        runBlocking {
            val link = link()
            val (ring, _) = observe(link.peer.device.deviceId)
            val scope = CallCaptureScope(id(), 1, 1)
            val expiry = (Clock.System.now() + 1.minutes).toEpochMilliseconds()
            try {
                AndroidCallStore(context, database, protection).use { store ->
                    store.grant(scope, ring.call.sim, true)
                    store.capture(scope, ring, expiry)
                    store.capture(scope, ring, expiry)
                    store.writableDatabase.execSQL(
                        "UPDATE call_pending SET payload = NULL WHERE id = " +
                            "(SELECT id FROM call_pending WHERE scope = ? ORDER BY rowid DESC LIMIT 1)",
                        arrayOf(scope.key),
                    )
                    val rows = store.readableDatabase.rowSnapshot("call_pending")
                    assertStorageFailure(runCatching { store.pending(scope, 0) }.exceptionOrNull())
                    assertEquals(rows, store.readableDatabase.rowSnapshot("call_pending"))
                }
            } finally {
                context.deleteDatabase(database)
                protection.clear()
            }
        }

    @Test
    fun nullCallPendingExpiryFailsAsStorageFailureAndIsKept() =
        runBlocking {
            val link = link()
            val (ring, _) = observe(link.peer.device.deviceId)
            val scope = CallCaptureScope(id(), 1, 1)
            val expiry = (Clock.System.now() + 1.minutes).toEpochMilliseconds()
            try {
                AndroidCallStore(context, database, protection).use { store ->
                    store.grant(scope, ring.call.sim, true)
                    store.capture(scope, ring, expiry)
                    store.writableDatabase.execSQL("UPDATE call_pending SET expires = NULL")
                    val rows = store.readableDatabase.rowSnapshot("call_pending")
                    assertStorageFailure(runCatching { store.pending(scope, 0) }.exceptionOrNull())
                    assertEquals(rows, store.readableDatabase.rowSnapshot("call_pending"))
                }
            } finally {
                context.deleteDatabase(database)
                protection.clear()
            }
        }

    @Test
    fun nullCallReceiptFingerprintFailsCommitWithoutReplacingAnything() =
        runBlocking {
            val link = link()
            val (_, valid) = observe(link.peer.device.deviceId)
            val scope = link.storageScope
            val receipt = id()
            try {
                AndroidCallStore(context, database, protection).use { store ->
                    assertEquals(CallReceipt.Advanced, store.commit(scope, receipt, "fixture-digest", valid))
                    store.writableDatabase.execSQL(
                        "UPDATE call_receipt SET fingerprint = NULL WHERE scope = ? AND id = ?",
                        arrayOf(scope, receipt),
                    )
                    val history = store.readableDatabase.rowSnapshot("call_history")
                    val receipts = store.readableDatabase.rowSnapshot("call_receipt")
                    val failure = runCatching { store.commit(scope, receipt, "fixture-digest", valid) }
                    assertStorageFailure(failure.exceptionOrNull())
                    assertEquals(history, store.readableDatabase.rowSnapshot("call_history"))
                    assertEquals(receipts, store.readableDatabase.rowSnapshot("call_receipt"))
                }
            } finally {
                context.deleteDatabase(database)
                protection.clear()
            }
        }

    @Test
    fun nullCallHistoryPayloadBlocksLaterCommitWithoutOverwritingIt() =
        runBlocking {
            val link = link()
            val (_, corrupt) = observe(link.peer.device.deviceId)
            val scope = link.storageScope
            try {
                AndroidCallStore(context, database, protection).use { store ->
                    assertEquals(CallReceipt.Advanced, store.commit(scope, id(), "fixture-digest", corrupt))
                    store.writableDatabase.execSQL(
                        "UPDATE call_history SET payload = NULL WHERE scope = ? AND id = ?",
                        arrayOf(scope, historyRowId(corrupt)),
                    )
                    val history = store.readableDatabase.rowSnapshot("call_history")
                    val receipts = store.readableDatabase.rowSnapshot("call_receipt")
                    val later = corrupt.copy(revision = corrupt.revision + 1)
                    val failure = runCatching { store.commit(scope, id(), "later-digest", later) }
                    assertStorageFailure(failure.exceptionOrNull())
                    assertEquals(history, store.readableDatabase.rowSnapshot("call_history"))
                    assertEquals(receipts, store.readableDatabase.rowSnapshot("call_receipt"))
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
                    val history = store.readableDatabase.rowSnapshot("call_history")
                    val failure = runCatching { delivery(store).callHistory(listOf(historyScope)) }
                    assertStorageFailure(failure.exceptionOrNull())
                    assertEquals(history, store.readableDatabase.rowSnapshot("call_history"))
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
    ): String {
        val id = historyRowId(event)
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
            this@AndroidCallHistoryCorruptionTest.protection.encrypt(plaintext, callRowAad("history", scope, id))
        }
        val payload = replacement(stored, seal)
        writableDatabase.execSQL(
            "UPDATE call_history SET payload = ? WHERE scope = ? AND id = ?",
            arrayOf(payload, scope, id),
        )
        return payload
    }

    /** Replaces the newest pending row's payload and returns its id and new payload. */
    private fun AndroidCallStore.corruptLatestPending(
        scope: String,
        replacement: HistoryRowReplacement,
    ): Pair<String, String> {
        val (id, stored) =
            readableDatabase
                .rawQuery(
                    "SELECT id, payload FROM call_pending WHERE scope = ? ORDER BY rowid DESC LIMIT 1",
                    arrayOf(scope),
                ).use {
                    it.moveToFirst()
                    it.getString(0) to it.getString(1)
                }
        val seal: (ByteArray) -> String = { plaintext ->
            this@AndroidCallHistoryCorruptionTest.protection.encrypt(plaintext, callRowAad("pending", scope, id))
        }
        val payload = replacement(stored, seal)
        writableDatabase.execSQL("UPDATE call_pending SET payload = ? WHERE id = ?", arrayOf(payload, id))
        return id to payload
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

    private fun delivery(store: AndroidCallStore): AndroidDeliveryEvents {
        val queue = LocalDeliveryQueue()
        return AndroidDeliveryEvents(
            crypto,
            keys,
            recipients,
            AndroidDeliveryStore(context),
            AndroidSmsInbox(context),
            queue,
            AndroidSmsUpload(context, AndroidSmsOutbox(context), crypto, keys, queue),
            calls = AndroidCallDelivery(context, store, crypto, keys, queue),
        )
    }
}

/** Mirrors the authenticated context of a stored call row; the fixture needs it to seal valid-looking rows. */
private fun callRowAad(
    kind: String,
    scope: String,
    id: String,
): ByteArray = JSONArray(listOf("mirrorline/call/1", kind, scope, id)).toString().encodeToByteArray()

private fun historyRowId(event: IncomingCallEvent): String = "${event.call.callId}:${event.call.sim.activationId}"

private fun id(): String = UUID.randomUUID().toString()
