package io.github.yildizib.mirrorline

import androidx.test.platform.app.InstrumentationRegistry
import io.github.yildizib.mirrorline.calls.domain.IncomingCallEvent
import io.github.yildizib.mirrorline.client.pairing.application.CallHistoryScope
import io.github.yildizib.mirrorline.client.pairing.application.PairingResult
import io.github.yildizib.mirrorline.client.pairing.application.VerifiedDeliveryLink
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Test
import java.util.UUID
import kotlin.time.Clock
import kotlin.time.Duration.Companion.minutes

/** Call store NULL columns: corrupt NULLs fail as storage errors; valid or expired-by-meaning NULLs do not. */
class AndroidCallNullColumnTest {
    private val context = InstrumentationRegistry.getInstrumentation().targetContext
    private val keys = AndroidPairingKeys(context)
    private val crypto = AndroidDeliveryCrypto(keys)
    private val recipients = AndroidRecipientKeys(context, keys, crypto)
    private val database = "calls-null-column-${id()}.db"
    private val protection = AndroidKeystoreBox(database)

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
    fun nullCallPendingExpiryIsSkippedAndDoesNotBlockLaterCall() =
        runBlocking {
            val receiver = link()
            val link = receiver.copy(local = receiver.peer.device, peer = recipients.proof(receiver.local).first)
            val (ring, _) = observe(link.local.deviceId)
            val scope = CallCaptureScope(link.challengeId, link.consent.revision, link.lifecycleRevision)
            val expiry = (Clock.System.now() + 1.minutes).toEpochMilliseconds()
            val sentPaths = mutableListOf<String>()
            val queue =
                LocalDeliveryQueue { path ->
                    sentPaths.add(path)
                    FixtureCallResponse(HTTP_ACCEPTED_STATUS)
                }
            try {
                AndroidCallStore(context, database, protection).use { store ->
                    store.grant(scope, ring.call.sim, true)
                    store.capture(scope, ring, expiry)
                    store.writableDatabase.execSQL("UPDATE call_pending SET expires = NULL")
                    store.capture(scope, ring, expiry)
                    val before = store.readableDatabase.rowSnapshot("call_pending")
                    val upload = AndroidCallDelivery(context, store, crypto, keys, queue) { ring.call.sim }
                    assertEquals(PairingResult.Success(1), upload.send(link))
                    assertEquals(1, sentPaths.size)
                    assertEquals(listOf(before.first()), store.readableDatabase.rowSnapshot("call_pending"))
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

    private suspend fun link(): VerifiedDeliveryLink = callLink(keys, recipients)

    private fun observe(source: String): Pair<IncomingCallEvent, IncomingCallEvent> = observeCall(source)

    private fun delivery(store: AndroidCallStore) = callDelivery(context, store, crypto, keys, recipients)
}

private fun id(): String = UUID.randomUUID().toString()

private const val HTTP_ACCEPTED_STATUS = 202
