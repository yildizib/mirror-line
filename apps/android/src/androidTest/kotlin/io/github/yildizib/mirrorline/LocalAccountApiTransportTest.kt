package io.github.yildizib.mirrorline

import io.github.yildizib.mirrorline.client.account.application.RegistrationOutcome
import io.github.yildizib.mirrorline.client.account.application.RestoreSession
import io.github.yildizib.mirrorline.client.account.application.SessionStatus
import io.github.yildizib.mirrorline.client.account.application.SignInOutcome
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import java.net.ConnectException
import java.net.SocketTimeoutException

class LocalAccountApiTransportTest {
    private val session = """{"accessToken":"synthetic-access","refreshToken":"synthetic-refresh"}"""

    private fun signIn(reply: FakeReply): Pair<SignInOutcome, FakeLocalApi> {
        val api = FakeLocalApi(reply)
        val adapter = LocalAccountApi("installation-1", api.open)
        val outcome = runBlocking { adapter.signIn("a@example.test", "synthetic-pw") }
        return outcome to api
    }

    @Test
    fun signInUsesTheInjectedOpenerForTheSignInPath() {
        val (outcome, api) = signIn(FakeReply(200, session))
        val accepted = outcome as SignInOutcome.Accepted
        assertEquals("synthetic-access", accepted.session.accessToken)
        assertEquals("synthetic-refresh", accepted.session.refreshToken)
        assertEquals(listOf("/accounts/sign-in"), api.paths)
        assertTrue(api.sentBody.contains(""""installationId":"installation-1""""))
    }

    @Test
    fun signInMapsEveryStatus() {
        assertEquals(SignInOutcome.Rejected, signIn(FakeReply(401)).first)
        assertEquals(SignInOutcome.ApprovalRequired, signIn(FakeReply(409)).first)
        assertEquals(SignInOutcome.RateLimited(7), signIn(FakeReply(429, headers = mapOf("Retry-After" to "7"))).first)
        assertEquals(SignInOutcome.Unavailable, signIn(FakeReply(500)).first)
    }

    @Test
    fun signInWithMalformedOrBlankSessionIsUnavailable() {
        assertEquals(SignInOutcome.Unavailable, signIn(FakeReply(200, "not json")).first)
        assertEquals(SignInOutcome.Unavailable, signIn(FakeReply(200, """{"accessToken":"x"}""")).first)
        val blank = """{"accessToken":" ","refreshToken":"r"}"""
        assertEquals(SignInOutcome.Unavailable, signIn(FakeReply(200, blank)).first)
    }

    @Test
    fun signInTimeoutAndRefusedConnectionAreUnavailable() {
        assertEquals(SignInOutcome.Unavailable, signIn(FakeReply(failure = SocketTimeoutException("timeout"))).first)
        assertEquals(SignInOutcome.Unavailable, signIn(FakeReply(failure = ConnectException("refused"))).first)
    }

    @Test
    fun checkAndRevokeMapNoContentAndUnauthorized() {
        for ((status, expected) in listOf(
            204 to SessionStatus.Accepted,
            401 to SessionStatus.Rejected,
            500 to SessionStatus.Unavailable,
        )) {
            val check = FakeLocalApi(FakeReply(status))
            assertEquals(expected, runBlocking { LocalAccountApi("i", check.open).check("synthetic-access") })
            assertEquals(listOf("/accounts/session"), check.paths)
            assertEquals("Bearer synthetic-access", check.connections.single().requestHeaders["Authorization"])
            val revoke = FakeLocalApi(FakeReply(status))
            assertEquals(expected, runBlocking { LocalAccountApi("i", revoke.open).revoke("synthetic-refresh") })
            assertEquals("DELETE", revoke.connections.single().requestMethod)
        }
        val refused = FakeLocalApi(FakeReply(failure = ConnectException("refused")))
        assertEquals(SessionStatus.Unavailable, runBlocking { LocalAccountApi("i", refused.open).check("t") })
    }

    @Test
    fun refreshMapsSessionSignedOutAndUnavailable() {
        fun refresh(reply: FakeReply): Pair<RestoreSession, FakeLocalApi> {
            val api = FakeLocalApi(reply)
            return runBlocking { LocalAccountApi("i", api.open).refresh("synthetic-refresh") } to api
        }
        val (active, api) = refresh(FakeReply(200, session))
        assertEquals("synthetic-access", (active as RestoreSession.Active).session.accessToken)
        assertEquals(listOf("/accounts/session/refresh"), api.paths)
        assertEquals(RestoreSession.SignedOut, refresh(FakeReply(401)).first)
        assertEquals(RestoreSession.Unavailable, refresh(FakeReply(200, "{")).first)
        assertEquals(RestoreSession.Unavailable, refresh(FakeReply(failure = SocketTimeoutException("t"))).first)
    }

    @Test
    fun registrationMapsStatusesAndUsesTheInjectedOpener() {
        fun register(reply: FakeReply): Pair<RegistrationOutcome, FakeLocalApi> {
            val api = FakeLocalApi(reply)
            return runBlocking { LocalAccountApi("i", api.open).register("a@example.test", "synthetic-pw") } to api
        }
        val (accepted, api) = register(FakeReply(202))
        assertEquals(RegistrationOutcome.Accepted, accepted)
        assertEquals(listOf("/accounts"), api.paths)
        assertEquals(RegistrationOutcome.Accepted, register(FakeReply(204)).first)
        assertEquals(RegistrationOutcome.InvalidDetails, register(FakeReply(400)).first)
        assertEquals(RegistrationOutcome.RateLimited, register(FakeReply(429)).first)
        assertEquals(RegistrationOutcome.Unavailable, register(FakeReply(409)).first)
        assertEquals(RegistrationOutcome.Unavailable, register(FakeReply(failure = ConnectException("r"))).first)
    }

    @Test
    fun verifyAndResendUseTheirOwnPaths() {
        val verify = FakeLocalApi(FakeReply(400))
        val invalid = runBlocking { LocalAccountApi("i", verify.open).verify("a", "1") }
        assertEquals(RegistrationOutcome.InvalidCode, invalid)
        assertEquals(listOf("/accounts/email-verification"), verify.paths)
        val resend = FakeLocalApi(FakeReply(204))
        assertEquals(RegistrationOutcome.Accepted, runBlocking { LocalAccountApi("i", resend.open).resend("a") })
        assertEquals(listOf("/accounts/email-verification/resend"), resend.paths)
    }
}
