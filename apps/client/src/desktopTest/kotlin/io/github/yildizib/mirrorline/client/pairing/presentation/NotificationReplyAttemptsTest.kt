package io.github.yildizib.mirrorline.client.pairing.presentation

import io.github.yildizib.mirrorline.notifications.domain.NotificationApp
import io.github.yildizib.mirrorline.notifications.domain.NotificationId
import io.github.yildizib.mirrorline.notifications.domain.NotificationReplyResult
import kotlinx.coroutines.CompletableDeferred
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
import kotlin.test.assertNotEquals
import kotlin.test.assertNull
import kotlin.test.assertTrue

/**
 * Notification replies must not be forgotten by leaving the screen, pausing or refreshing: a reply whose
 * result is pending or unknown stays visible, and retrying the same reply reuses its identifier, so the
 * Source journal can answer instead of dispatching again.
 */
@OptIn(ExperimentalCoroutinesApi::class)
class NotificationReplyAttemptsTest {
    private val dispatcher = StandardTestDispatcher()
    private val key = NotificationReplyKey(NotificationId(uuid(), NotificationApp("com.example.chat"), uuid()), 3)
    private val attempts = NotificationReplyAttempts()
    private val identifiers = mutableListOf<String>()

    @BeforeTest
    fun installMainDispatcher() {
        Dispatchers.setMain(dispatcher)
    }

    @AfterTest
    fun restoreMainDispatcher() {
        Dispatchers.resetMain()
    }

    @Test
    fun inFlightReplyKeepsRunningAndRecordsItsResultWithoutAnyScreen() =
        runTest(dispatcher) {
            val gate = CompletableDeferred<NotificationReplyResult>()

            attempts.send(key, TEXT) { id ->
                identifiers += id
                gate.await()
            }
            advanceUntilIdle()
            assertTrue(attempts.inFlight(key))
            assertNull(attempts.outcome(key))

            gate.complete(NotificationReplyResult.Dispatched)
            advanceUntilIdle()

            assertEquals(NotificationReplyResult.Dispatched, attempts.outcome(key))
            assertEquals(1, identifiers.size)
        }

    @Test
    fun secondSendWhileTheFirstIsInFlightIsIgnored() =
        runTest(dispatcher) {
            val gate = CompletableDeferred<NotificationReplyResult>()
            attempts.send(key, TEXT) { id ->
                identifiers += id
                gate.await()
            }
            advanceUntilIdle()

            attempts.send(key, TEXT) { error("must not transmit") }
            advanceUntilIdle()

            assertEquals(1, identifiers.size)
        }

    @Test
    fun uncertainResultIsKeptAndRetryReusesTheSameIdentifierAndText() =
        runTest(dispatcher) {
            val sentTexts = mutableListOf<String>()
            attempts.send(key, TEXT) { id ->
                identifiers += id
                NotificationReplyResult.Uncertain
            }
            advanceUntilIdle()
            assertEquals(NotificationReplyResult.Uncertain, attempts.outcome(key))
            assertEquals(TEXT, attempts.pendingText(key))

            attempts.retry(key) { id, text ->
                identifiers += id
                sentTexts += text
                NotificationReplyResult.Dispatched
            }
            advanceUntilIdle()

            assertEquals(2, identifiers.size)
            assertEquals(identifiers[0], identifiers[1], "same identifier")
            assertEquals(listOf(TEXT), sentTexts)
            assertEquals(NotificationReplyResult.Dispatched, attempts.outcome(key))
            assertNull(attempts.pendingText(key), "text is not retained after a final result")
        }

    @Test
    fun aFailureWhileTransmittingIsTreatedAsUncertain() =
        runTest(dispatcher) {
            attempts.send(key, TEXT) { error("connection lost") }
            advanceUntilIdle()

            assertEquals(NotificationReplyResult.Uncertain, attempts.outcome(key))
        }

    @Test
    fun retryDoesNothingUnlessTheOutcomeIsUncertain() =
        runTest(dispatcher) {
            attempts.retry(key) { _, _ -> error("must not transmit") }
            advanceUntilIdle()
            assertTrue(identifiers.isEmpty())
        }

    @Test
    fun aNewReplyAfterAFinalResultUsesANewIdentifier() =
        runTest(dispatcher) {
            for (result in listOf(NotificationReplyResult.Dispatched, NotificationReplyResult.Offline)) {
                attempts.send(key, TEXT) { id ->
                    identifiers += id
                    result
                }
                advanceUntilIdle()
            }

            assertEquals(2, identifiers.size)
            assertNotEquals(identifiers[0], identifiers[1])
        }

    @Test
    fun anOfflineOrLocallyRejectedRetryDoesNotResolveAnUncertainReply() =
        runTest(dispatcher) {
            for (inconclusive in listOf(NotificationReplyResult.Offline, NotificationReplyResult.Rejected)) {
                val local = NotificationReplyAttempts()
                val seen = mutableListOf<String>()
                local.send(key, TEXT) { id ->
                    seen += id
                    NotificationReplyResult.Uncertain
                }
                advanceUntilIdle()

                local.retry(key) { id, _ ->
                    seen += id
                    inconclusive
                }
                advanceUntilIdle()

                assertEquals(NotificationReplyResult.Uncertain, local.outcome(key), "after $inconclusive")
                assertEquals(TEXT, local.pendingText(key))
                local.send(key, "another text") { error("must not transmit a new reply") }
                local.retry(key) { id, _ ->
                    seen += id
                    NotificationReplyResult.Dispatched
                }
                advanceUntilIdle()

                assertEquals(1, seen.toSet().size, "one identifier throughout after $inconclusive")
                assertEquals(NotificationReplyResult.Dispatched, local.outcome(key))
            }
        }

    @Test
    fun aFirstAttemptThatWasOfflineGivesTheTextBackAndAllowsANewSend() =
        runTest(dispatcher) {
            attempts.send(key, TEXT) { NotificationReplyResult.Offline }
            advanceUntilIdle()

            assertEquals(NotificationReplyResult.Offline, attempts.outcome(key))
            assertEquals(TEXT, attempts.pendingText(key))

            attempts.send(key, "edited") { id ->
                identifiers += id
                NotificationReplyResult.Dispatched
            }
            advanceUntilIdle()
            assertEquals(NotificationReplyResult.Dispatched, attempts.outcome(key))
            assertNull(attempts.pendingText(key))
        }

    private companion object {
        const val TEXT = "synthetic notification reply"

        fun uuid(): String = UUID.randomUUID().toString()
    }
}
