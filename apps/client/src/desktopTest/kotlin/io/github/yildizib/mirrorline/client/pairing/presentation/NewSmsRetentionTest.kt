package io.github.yildizib.mirrorline.client.pairing.presentation

import io.github.yildizib.mirrorline.client.pairing.application.PendingSmsOperation
import io.github.yildizib.mirrorline.client.pairing.application.SmsDraftKey
import io.github.yildizib.mirrorline.client.pairing.application.SmsHistoryScope
import io.github.yildizib.mirrorline.client.pairing.application.SmsPendingKey
import io.github.yildizib.mirrorline.client.pairing.application.SmsPendingOperations
import io.github.yildizib.mirrorline.client.resources.Res
import io.github.yildizib.mirrorline.client.resources.sms_failed_nothing_sent
import io.github.yildizib.mirrorline.client.resources.sms_outcome_uncertain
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

/** Unsent New SMS input is retained in memory across recreation, never shared across targets. */
@OptIn(ExperimentalCoroutinesApi::class)
class NewSmsRetentionTest {
    private val dispatcher = StandardTestDispatcher()
    private val challengeId = uuid()
    private val sim = SmsSim(slot = 0, activationId = uuid())
    private val source = FakeSource(SmsActionScope(challengeId, uuid(), uuid(), generation = 1))

    @BeforeTest
    fun installMainDispatcher() {
        Dispatchers.setMain(dispatcher)
    }

    @AfterTest
    fun restoreMainDispatcher() {
        Dispatchers.resetMain()
    }

    /** The New SMS fields live in the retained composer, so recreating the dialog or activity keeps them. */
    @Test
    fun newSmsFieldsSurviveRecreationOfTheDialogForTheSameTarget() =
        runTest(dispatcher) {
            val composer = SmsComposeViewModel(SmsPendingKey(challengeId), MemoryPendingOperations())
            advanceUntilIdle()
            val typed = composer.newSms.fieldsFor(null)
            typed.number = "+15550101"
            typed.body = TEXT
            typed.sim = sim

            val reopened = composer.newSms.fieldsFor(null)

            assertEquals("+15550101", reopened.number)
            assertEquals(TEXT, reopened.body)
            assertEquals(sim, reopened.sim)
        }

    /** Text typed for one recipient must never appear in another target's composer. */
    @Test
    fun newSmsFieldsAreNotSharedWithAnotherTarget() =
        runTest(dispatcher) {
            val composer = SmsComposeViewModel(SmsPendingKey(challengeId), MemoryPendingOperations())
            advanceUntilIdle()
            composer.newSms.fieldsFor(null).body = TEXT

            val pinned = composer.newSms.fieldsFor(NewSmsTarget("+15550102", sim))

            assertEquals("", pinned.body)
            assertEquals("+15550102", pinned.number)
        }

    /** A confirmed send clears the retained text, so it cannot be sent a second time from memory. */
    @Test
    fun confirmedNewSmsClearsTheRetainedFields() =
        runTest(dispatcher) {
            val composer = SmsComposeViewModel(SmsPendingKey(challengeId), MemoryPendingOperations())
            advanceUntilIdle()
            composer.newSms.fieldsFor(null).body = TEXT
            val newDestination = SmsDestination.New.parse("+15550101") ?: error("synthetic number")

            composer.send(newDestination, sim, TEXT) { source.transport }
            advanceUntilIdle()

            assertTrue(composer.sent)
            assertEquals("", composer.newSms.fieldsFor(null).body)
        }

    private companion object {
        const val TEXT = "synthetic message"

        fun uuid(): String = UUID.randomUUID().toString()
    }
}
