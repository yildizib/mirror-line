package io.github.yildizib.mirrorline

import androidx.test.platform.app.InstrumentationRegistry
import io.github.yildizib.mirrorline.calls.domain.IncomingCallEvent
import io.github.yildizib.mirrorline.client.pairing.application.CallHistoryScope
import io.github.yildizib.mirrorline.client.pairing.application.PairingResult
import io.github.yildizib.mirrorline.client.pairing.application.VerifiedDeliveryLink
import io.github.yildizib.mirrorline.pairing.domain.SharingPermission
import io.github.yildizib.mirrorline.pairing.domain.SourceConsent
import io.github.yildizib.mirrorline.sms.domain.SmsDirection
import io.github.yildizib.mirrorline.sms.domain.SmsEvent
import io.github.yildizib.mirrorline.sms.domain.SmsSim
import kotlinx.coroutines.runBlocking
import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import java.net.HttpURLConnection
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
    fun nullCallHistoryPayloadIsOverwrittenAndLaterSmsOnSamePageIsAcknowledged() =
        runBlocking {
            val consent = SourceConsent(1, setOf(SharingPermission.ViewCalls, SharingPermission.ViewSms))
            val link = link().copy(consent = consent)
            val (_, emptied) = observe(link.peer.device.deviceId)
            val later = emptied.copy(revision = emptied.revision + 1)
            val callMessage = id()
            val smsMessage = id()
            val page =
                JSONObject().put(
                    "items",
                    JSONArray()
                        .put(callEnvelope(crypto, keys, recipients, link, later, callMessage))
                        .put(smsEnvelope(crypto, keys, recipients, link, sms(), smsMessage)),
                )
            val acknowledgements = mutableListOf<String>()
            val queue = recordingQueue(page, acknowledgements)
            val scope = link.storageScope
            try {
                AndroidCallStore(context, database, protection).use { store ->
                    assertEquals(CallReceipt.Advanced, store.commit(scope, id(), "fixture-digest", emptied))
                    store.writableDatabase.execSQL(
                        "UPDATE call_history SET payload = NULL WHERE scope = ? AND id = ?",
                        arrayOf(scope, historyRowId(emptied)),
                    )
                    assertEquals(PairingResult.Success(2), delivery(store, queue).receiveEvents(link))
                    assertEquals(listOf(later), store.history(scope))
                }
                assertEquals(2, acknowledgements.size)
                assertTrue(acknowledgements[0].contains(callMessage))
                assertTrue(acknowledgements[1].contains(smsMessage))
            } finally {
                context.deleteDatabase(database)
                protection.clear()
            }
        }

    private suspend fun link(): VerifiedDeliveryLink = callLink(keys, recipients)

    private fun observe(source: String): Pair<IncomingCallEvent, IncomingCallEvent> = observeCall(source)

    /** Serves [page] on fetch and records every acknowledgement path. */
    private fun recordingQueue(
        page: JSONObject,
        acknowledgements: MutableList<String>,
    ): LocalDeliveryQueue =
        LocalDeliveryQueue { path ->
            if (path.endsWith("/ack")) {
                acknowledgements.add(path)
                FixtureCallResponse(HttpURLConnection.HTTP_NO_CONTENT)
            } else {
                FixtureCallResponse(HttpURLConnection.HTTP_OK, page.toString())
            }
        }

    private fun sms(): SmsEvent =
        SmsEvent(
            SmsEvent.VERSION,
            SmsSim(1, id()),
            "BankAlert",
            SmsDirection.Incoming,
            Clock.System.now(),
            "Fixture body",
        )

    private fun delivery(
        store: AndroidCallStore,
        queue: LocalDeliveryQueue = LocalDeliveryQueue(),
    ) = callDelivery(context, store, crypto, keys, recipients, queue)
}

private fun id(): String = UUID.randomUUID().toString()

private const val HTTP_ACCEPTED_STATUS = 202
