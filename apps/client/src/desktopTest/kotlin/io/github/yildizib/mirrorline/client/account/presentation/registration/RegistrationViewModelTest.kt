package io.github.yildizib.mirrorline.client.account.presentation.registration

import io.github.yildizib.mirrorline.client.account.application.Registration
import io.github.yildizib.mirrorline.client.account.application.RegistrationOutcome
import io.github.yildizib.mirrorline.client.resources.Res
import io.github.yildizib.mirrorline.client.resources.account_invalid_code
import io.github.yildizib.mirrorline.client.resources.account_invalid_details
import io.github.yildizib.mirrorline.client.resources.account_missing_credentials
import io.github.yildizib.mirrorline.client.resources.account_rate_limited
import io.github.yildizib.mirrorline.client.resources.account_service_unavailable
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.withTimeout
import java.util.concurrent.CopyOnWriteArrayList
import javax.swing.SwingUtilities
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue

// The ViewModel launches on Dispatchers.Main, which the desktop Swing dispatcher provides,
// so these tests wait for state changes instead of driving a test dispatcher.
class RegistrationViewModelTest {
    @Test
    fun blankInputShowsMissingCredentialsWithoutRegistering() {
        val cases = listOf("" to "secret", "   " to "secret", "a@example.com" to "", "a@example.com" to "  ")
        for ((address, password) in cases) {
            val registration = FakeRegistration()
            val viewModel = RegistrationViewModel(registration)

            viewModel.register(address, password)

            val state = viewModel.state.value
            assertEquals(Res.string.account_missing_credentials, state.error, "address='$address' password='$password'")
            assertEquals(RegistrationStep.Details, state.step)
            assertFalse(state.loading)
            assertTrue(registration.calls.isEmpty())
        }
    }

    @Test
    fun registrationRejectionsMapToTheirMessages() {
        val expected =
            listOf(
                RegistrationOutcome.InvalidDetails to Res.string.account_invalid_details,
                RegistrationOutcome.InvalidCode to Res.string.account_invalid_code,
                RegistrationOutcome.RateLimited to Res.string.account_rate_limited,
                RegistrationOutcome.Unavailable to Res.string.account_service_unavailable,
            )
        for ((outcome, message) in expected) {
            val registration = FakeRegistration(reply = outcome)
            val viewModel = RegistrationViewModel(registration)

            viewModel.register("a@example.com", "secret")
            val state = awaitState(viewModel) { !it.loading }

            assertEquals(message, state.error, "outcome=$outcome")
            assertEquals(RegistrationStep.Details, state.step)
            assertFalse(state.resent)
        }
    }

    @Test
    fun acceptedRegistrationMovesToVerificationWithoutError() {
        val viewModel = RegistrationViewModel(FakeRegistration(reply = RegistrationOutcome.Accepted))

        viewModel.register("a@example.com", "secret")
        val state = awaitState(viewModel) { it.step == RegistrationStep.Verification && !it.loading }

        assertNull(state.error)
    }

    @Test
    fun acceptedVerificationCompletesRegistrationWithoutError() {
        val registration = FakeRegistration(reply = RegistrationOutcome.Accepted)
        val viewModel = RegistrationViewModel(registration)
        viewModel.register("a@example.com", "secret")
        awaitState(viewModel) { it.step == RegistrationStep.Verification && !it.loading }

        viewModel.verify("123456")
        val state = awaitState(viewModel) { !it.loading }

        assertEquals(RegistrationStep.Complete, state.step)
        assertNull(state.error)
        assertFalse(state.loading)
        assertEquals(listOf("register:a@example.com", "verify:a@example.com:123456"), registration.calls)
    }

    @Test
    fun wrongVerificationCodeKeepsTheCodeStepAndShowsInvalidCode() {
        val registration = FakeRegistration(reply = RegistrationOutcome.Accepted)
        val viewModel = RegistrationViewModel(registration)
        viewModel.register("a@example.com", "secret")
        awaitState(viewModel) { it.step == RegistrationStep.Verification && !it.loading }

        registration.reply = RegistrationOutcome.InvalidCode
        viewModel.verify("000000")
        val state = awaitState(viewModel) { !it.loading }

        assertEquals(Res.string.account_invalid_code, state.error)
        assertEquals(RegistrationStep.Verification, state.step)
        assertEquals(listOf("register:a@example.com", "verify:a@example.com:000000"), registration.calls)
    }

    @Test
    fun secondSubmitWhileLoadingIsIgnored() {
        val gate = CompletableDeferred<RegistrationOutcome>()
        val registration = FakeRegistration(gate = gate)
        val viewModel = RegistrationViewModel(registration)

        viewModel.register("a@example.com", "secret")
        awaitState(viewModel) { it.loading }
        viewModel.register("a@example.com", "secret")
        viewModel.resend()
        flushMainThread()
        gate.complete(RegistrationOutcome.Accepted)
        val state = awaitState(viewModel) { !it.loading }

        assertEquals(RegistrationStep.Verification, state.step)
        assertEquals(listOf("register:a@example.com"), registration.calls)
    }

    @Test
    fun verifyWhileLoadingIsIgnored() {
        val registration = FakeRegistration(reply = RegistrationOutcome.Accepted)
        val viewModel = RegistrationViewModel(registration)
        viewModel.register("a@example.com", "secret")
        awaitState(viewModel) { it.step == RegistrationStep.Verification && !it.loading }

        val gate = CompletableDeferred<RegistrationOutcome>()
        registration.gate = gate
        viewModel.verify("123456")
        awaitState(viewModel) { it.loading }
        viewModel.verify("123456")
        viewModel.resend()
        flushMainThread()

        assertEquals(listOf("register:a@example.com", "verify:a@example.com:123456"), registration.calls)
        gate.complete(RegistrationOutcome.Accepted)
        assertEquals(RegistrationStep.Complete, awaitState(viewModel) { !it.loading }.step)
    }

    @Test
    fun resendWhileLoadingIsIgnored() {
        val registration = FakeRegistration(reply = RegistrationOutcome.Accepted)
        val viewModel = RegistrationViewModel(registration)
        viewModel.register("a@example.com", "secret")
        awaitState(viewModel) { it.step == RegistrationStep.Verification && !it.loading }

        val gate = CompletableDeferred<RegistrationOutcome>()
        registration.gate = gate
        viewModel.resend()
        awaitState(viewModel) { it.loading }
        viewModel.resend()
        viewModel.verify("123456")
        flushMainThread()

        assertEquals(listOf("register:a@example.com", "resend:a@example.com"), registration.calls)
        gate.complete(RegistrationOutcome.Accepted)
        val state = awaitState(viewModel) { !it.loading }
        assertEquals(RegistrationStep.Verification, state.step)
        assertTrue(state.resent)
    }

    @Test
    fun resendUsesTheTrimmedAddressAndMarksTheResend() {
        val registration = FakeRegistration(reply = RegistrationOutcome.Accepted)
        val viewModel = RegistrationViewModel(registration)
        viewModel.resend()
        assertTrue(registration.calls.isEmpty(), "resend before registration must do nothing")

        viewModel.register("  a@example.com ", "secret")
        awaitState(viewModel) { it.step == RegistrationStep.Verification && !it.loading }
        viewModel.resend()
        val state = awaitState(viewModel) { it.step == RegistrationStep.Verification && !it.loading && it.resent }

        assertEquals(
            listOf("register:a@example.com", "resend:a@example.com"),
            registration.calls,
        )
        assertNull(state.error)
    }

    @Test
    fun failedResendShowsErrorAndClearsTheResentMark() {
        val registration = FakeRegistration(reply = RegistrationOutcome.Accepted)
        val viewModel = RegistrationViewModel(registration)
        viewModel.register("a@example.com", "secret")
        awaitState(viewModel) { it.step == RegistrationStep.Verification && !it.loading }

        registration.reply = RegistrationOutcome.RateLimited
        viewModel.resend()
        val state = awaitState(viewModel) { !it.loading }

        assertEquals(Res.string.account_rate_limited, state.error)
        assertFalse(state.resent)
        assertEquals(RegistrationStep.Verification, state.step)
    }

    @Test
    fun resetCancelsTheInFlightRegistration() {
        val gate = CompletableDeferred<RegistrationOutcome>()
        val registration = FakeRegistration(gate = gate)
        val viewModel = RegistrationViewModel(registration)
        viewModel.register("a@example.com", "secret")
        awaitState(viewModel) { it.loading }
        // Cancelling before the fake starts would not run its cancellation handler, so wait for entry.
        awaitEntered(registration)

        viewModel.reset()
        awaitCancellation(registration)
        gate.complete(RegistrationOutcome.Accepted)

        assertEquals(RegistrationUiState(), viewModel.state.value)
    }
}

private const val TIMEOUT_MILLIS = 5_000L
private const val POLL_MILLIS = 5L

private fun awaitState(
    viewModel: RegistrationViewModel,
    predicate: (RegistrationUiState) -> Boolean,
): RegistrationUiState =
    runBlocking {
        withTimeout(TIMEOUT_MILLIS) { viewModel.state.first(predicate) }
    }

private fun awaitEntered(registration: FakeRegistration) {
    runBlocking {
        withTimeout(TIMEOUT_MILLIS) { registration.entered.await() }
    }
}

private fun awaitCancellation(registration: FakeRegistration) {
    runBlocking {
        withTimeout(TIMEOUT_MILLIS) {
            while (!registration.cancelled) delay(POLL_MILLIS)
        }
    }
}

// Work queued on the Swing dispatcher before this call has run when it returns.
private fun flushMainThread() {
    SwingUtilities.invokeAndWait {}
}

private class FakeRegistration(
    @Volatile var reply: RegistrationOutcome = RegistrationOutcome.Accepted,
    @Volatile var gate: CompletableDeferred<RegistrationOutcome>? = null,
) : Registration {
    val calls = CopyOnWriteArrayList<String>()
    val entered = CompletableDeferred<Unit>()

    @Volatile
    var cancelled = false
        private set

    override suspend fun register(
        email: String,
        password: String,
    ): RegistrationOutcome = answer("register:$email")

    override suspend fun verify(
        email: String,
        code: String,
    ): RegistrationOutcome = answer("verify:$email:$code")

    override suspend fun resend(email: String): RegistrationOutcome = answer("resend:$email")

    private suspend fun answer(call: String): RegistrationOutcome {
        calls += call
        entered.complete(Unit)
        try {
            return gate?.await() ?: reply
        } catch (cancellation: CancellationException) {
            cancelled = true
            throw cancellation
        }
    }
}
