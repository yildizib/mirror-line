package io.github.yildizib.mirrorline.client.pairing.presentation

import io.github.yildizib.mirrorline.client.pairing.application.PendingSmsOperation
import io.github.yildizib.mirrorline.client.pairing.application.SmsDraftKey
import io.github.yildizib.mirrorline.client.pairing.application.SmsHistoryScope
import io.github.yildizib.mirrorline.client.pairing.application.SmsPendingKey
import io.github.yildizib.mirrorline.client.pairing.application.SmsPendingOperations
import io.github.yildizib.mirrorline.delivery.domain.DeliveryDevice
import io.github.yildizib.mirrorline.sms.application.SmsActionResult
import io.github.yildizib.mirrorline.sms.application.SmsOnlineActionTransport
import io.github.yildizib.mirrorline.sms.application.SmsOnlineActions
import io.github.yildizib.mirrorline.sms.domain.SmsAction
import io.github.yildizib.mirrorline.sms.domain.SmsActionScope
import io.github.yildizib.mirrorline.sms.domain.SmsActionStatus
import io.github.yildizib.mirrorline.sms.domain.SmsConversationKey
import io.github.yildizib.mirrorline.sms.domain.SmsDestination
import io.github.yildizib.mirrorline.sms.domain.SmsOperation
import io.github.yildizib.mirrorline.sms.domain.SmsSim
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.StandardTestDispatcher
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.resetMain
import kotlinx.coroutines.test.runTest
import kotlinx.coroutines.test.setMain
import java.util.UUID
import kotlin.test.AfterTest
import kotlin.test.BeforeTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue

/**
 * Evidence for duplicate SMS replies (UI-RESTORE UI-05 claim 3).
 *
 * Runs the real [SmsComposeViewModel] and [SmsOnlineActions] against a fake Source. The fake claims each
 * operation ID once, records the platform outcome, and counts physical sends. It does not model the
 * Android sender beyond that; its dedupe is the claim rule in SmsSourceActions and AndroidSmsOperationStore.
 * Composable draft and privacy state (claims 4 and 5) is not covered here.
 */
@OptIn(ExperimentalCoroutinesApi::class)
class SmsReplyResendEvidenceTest {
    private val dispatcher = StandardTestDispatcher()
    private val sourceId = uuid()
    private val challengeId = uuid()
    private val actionScope = SmsActionScope(challengeId, uuid(), sourceId, generation = 1)
    private val sim = SmsSim(slot = 0, activationId = uuid())
    private val peer = "+15550100"
    private val destination = SmsDestination.Reply(uuid())
    private val historyScope =
        SmsHistoryScope(DeliveryDevice("account", "primary", 1, "primary-key"), challengeId, sourceId)
    private val draft = SmsDraftKey(historyScope, SmsConversationKey(sourceId, sim, peer))
    private val key = SmsPendingKey(challengeId, draft)
    private val source = FakeSource(actionScope)

    @BeforeTest
    fun installMainDispatcher() {
        Dispatchers.setMain(dispatcher)
    }

    @AfterTest
    fun restoreMainDispatcher() {
        Dispatchers.resetMain()
    }

    /**
     * Observed: the Source sends once; the response was lost, so the composer waits for a status lookup
     * instead of submitting again, and recovery reuses the same operation ID.
     * Safe behavior: the same as observed.
     */
    @Test
    fun unavailableResultSendsOnceAndRecoveryReusesTheOperation() =
        runTest(dispatcher) {
            val pending = MemoryPendingOperations()
            val composer = SmsComposeViewModel(key, pending)
            advanceUntilIdle()
            source.responseLost = true

            composer.send(destination, sim, TEXT) { source.transport }
            advanceUntilIdle()
            assertTrue(composer.awaitingStatus)
            assertFalse(composer.canSend(TEXT))

            source.responseLost = false
            composer.recover { source.transport }
            advanceUntilIdle()

            assertEquals(1, source.submissions.size, "submit attempts")
            assertEquals(1, source.physicalSends.size, "physical sends")
            assertEquals(source.submissions.single(), source.lookups.single(), "lookup reused the operation")
            assertTrue(composer.sent)
            assertFalse(composer.awaitingStatus)
        }

    /**
     * Observed: an uncertain outcome keeps the reply pending; sending is refused until a status is recorded.
     * Safe behavior: the same as observed.
     */
    @Test
    fun uncertainResultKeepsTheReplyPendingAndRefusesAnotherSend() =
        runTest(dispatcher) {
            val composer = SmsComposeViewModel(key, MemoryPendingOperations())
            advanceUntilIdle()
            source.platformOutcome = SmsActionStatus.Uncertain

            composer.send(destination, sim, TEXT) { source.transport }
            advanceUntilIdle()
            composer.send(destination, sim, TEXT) { source.transport }
            advanceUntilIdle()

            assertTrue(composer.awaitingStatus)
            assertFalse(composer.canSend(TEXT))
            assertEquals(1, source.submissions.size, "submit attempts")
            assertEquals(1, source.physicalSends.size, "physical sends")
        }

    /**
     * Observed DEFECT: after a Failed result (some SMS parts unconfirmed, others may already be sent),
     * the pending reply is released and the same text is sent again with a new operation ID. The Source
     * does not dedupe across operation IDs, so two physical sends happen. This test records that behavior.
     * Safe behavior: keep the reply blocked until the outcome is confirmed, or ask the user before resending.
     */
    @Test
    fun failedResultReleasesThePendingReplyAndTheSameTextIsSentAgainWithANewOperation() =
        runTest(dispatcher) {
            val composer = SmsComposeViewModel(key, MemoryPendingOperations())
            advanceUntilIdle()
            source.platformOutcome = SmsActionStatus.Failed

            composer.send(destination, sim, TEXT) { source.transport }
            advanceUntilIdle()
            assertFalse(composer.awaitingStatus)
            assertTrue(composer.canSend(TEXT))

            source.platformOutcome = SmsActionStatus.Sent
            composer.send(destination, sim, TEXT) { source.transport }
            advanceUntilIdle()

            val sentOperations = source.physicalSends.map { it.operation.operationId }.toSet()
            val sentBodies = source.physicalSends.map { it.body }.toSet()
            assertEquals(2, source.physicalSends.size, "physical sends")
            assertEquals(2, sentOperations.size, "distinct operation IDs")
            assertEquals(setOf(TEXT), sentBodies)
        }

    /**
     * Observed: Source was offline before it claimed the command, so the status lookup finds no record.
     * The reply is released once, and the single physical send comes from the second attempt.
     * Safe behavior: the same as observed.
     */
    @Test
    fun offlineResultThenUnknownStatusAllowsOneSendAfterRecovery() =
        runTest(dispatcher) {
            val composer = SmsComposeViewModel(key, MemoryPendingOperations())
            advanceUntilIdle()
            source.offline = true

            composer.send(destination, sim, TEXT) { source.transport }
            advanceUntilIdle()
            assertTrue(composer.awaitingStatus)

            source.offline = false
            composer.recover { source.transport }
            advanceUntilIdle()
            assertFalse(composer.awaitingStatus)

            composer.send(destination, sim, TEXT) { source.transport }
            advanceUntilIdle()

            assertEquals(1, source.physicalSends.size, "physical sends")
        }

    /**
     * Observed: a new composer built from the persisted pending record (as after process death or leaving
     * the screen) still refuses a second send, and recovery reuses the original operation ID.
     * Safe behavior: the same as observed.
     */
    @Test
    fun pendingReplySurvivesComposerRecreationAndRecoveryReusesItsOperation() =
        runTest(dispatcher) {
            val pending = MemoryPendingOperations()
            val first = SmsComposeViewModel(key, pending)
            advanceUntilIdle()
            source.responseLost = true
            first.send(destination, sim, TEXT) { source.transport }
            advanceUntilIdle()

            val recreated = SmsComposeViewModel(key, pending)
            advanceUntilIdle()
            assertTrue(recreated.awaitingStatus)
            assertFalse(recreated.canSend(TEXT))

            source.responseLost = false
            recreated.recover { source.transport }
            advanceUntilIdle()

            assertEquals(1, source.physicalSends.size, "physical sends")
            assertEquals(source.submissions.single(), source.lookups.single(), "lookup reused the operation")
        }

    private companion object {
        const val TEXT = "synthetic reply"

        fun uuid(): String = UUID.randomUUID().toString()
    }
}

/** Keeps at most one pending operation per key, as AndroidSmsPendingOperations.claim does. */
private class MemoryPendingOperations : SmsPendingOperations {
    private val records = mutableMapOf<SmsPendingKey, PendingSmsOperation>()

    override suspend fun load(key: SmsPendingKey): PendingSmsOperation? = records[key]

    override suspend fun claim(
        key: SmsPendingKey,
        operation: SmsOperation,
        draftText: String?,
    ): PendingSmsOperation? {
        if (records.containsKey(key)) return null
        return PendingSmsOperation(operation, draftText?.let { "digest" }).also { records[key] = it }
    }

    override suspend fun finish(
        key: SmsPendingKey,
        operation: SmsOperation,
    ) {
        if (records[key]?.operation == operation) records.remove(key)
    }
}

/**
 * Source-side model for one reply. An operation ID is claimed once; a repeat returns the recorded status
 * and does not send again. [physicalSends] counts claims that reached the platform sender.
 */
private class FakeSource(
    private val scope: SmsActionScope,
) {
    var platformOutcome = SmsActionStatus.Sent
    var responseLost = false
    var offline = false

    val physicalSends = mutableListOf<SmsAction>()
    val submissions = mutableListOf<SmsOperation>()
    val lookups = mutableListOf<SmsOperation>()
    private val records = mutableMapOf<SmsOperation, SmsActionStatus>()

    val transport: VerifiedPrimarySmsTransport =
        VerifiedPrimarySmsTransport(
            scope,
            SmsOnlineActions(
                object : SmsOnlineActionTransport {
                    override suspend fun submit(action: SmsAction): SmsActionResult = handleSubmit(action)

                    override suspend fun status(operation: SmsOperation): SmsActionResult = handleLookup(operation)
                },
            ),
        )

    private fun handleSubmit(action: SmsAction): SmsActionResult {
        submissions += action.operation
        if (offline) return SmsActionResult.Offline
        val status =
            records.getOrPut(action.operation) {
                physicalSends += action
                platformOutcome
            }
        return if (responseLost) SmsActionResult.Unavailable else SmsActionResult.Reported(action.operation, status)
    }

    private fun handleLookup(operation: SmsOperation): SmsActionResult {
        lookups += operation
        return SmsActionResult.Reported(operation, records[operation] ?: SmsActionStatus.Unknown)
    }
}
