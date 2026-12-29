package io.github.yildizib.mirrorline

import io.github.yildizib.mirrorline.client.account.application.SecurityAddress
import io.github.yildizib.mirrorline.client.account.application.SecurityConfirmation
import io.github.yildizib.mirrorline.client.account.application.SecurityOperation
import io.github.yildizib.mirrorline.client.account.application.SecurityOutcome
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Test
import java.net.ConnectException
import java.net.SocketTimeoutException

class LocalAccountSecurityApiTransportTest {
    private fun request(reply: FakeReply): Pair<SecurityOutcome, FakeLocalApi> {
        val api = FakeLocalApi(reply)
        val outcome =
            runBlocking {
                val address = SecurityAddress("a@example.test")
                val operation = SecurityOperation.ChangePassword
                LocalAccountSecurityApi(api.open).requestCode(operation, address, "synthetic-access")
            }
        return outcome to api
    }

    @Test
    fun requestCodeUsesTheInjectedOpenerAndBearerToken() {
        val (outcome, api) = request(FakeReply(202))
        assertEquals(SecurityOutcome.Accepted, outcome)
        assertEquals(listOf("/accounts/security/change-password/code"), api.paths)
        assertEquals("Bearer synthetic-access", api.connections.single().requestHeaders["Authorization"])
    }

    @Test
    fun statusesAreMapped() {
        assertEquals(SecurityOutcome.Accepted, request(FakeReply(204)).first)
        assertEquals(SecurityOutcome.Rejected, request(FakeReply(400)).first)
        assertEquals(SecurityOutcome.Rejected, request(FakeReply(401)).first)
        assertEquals(SecurityOutcome.RateLimited, request(FakeReply(429)).first)
        assertEquals(SecurityOutcome.Unavailable, request(FakeReply(409)).first)
        assertEquals(SecurityOutcome.Unavailable, request(FakeReply(500)).first)
    }

    @Test
    fun timeoutAndRefusedConnectionAreUnavailable() {
        assertEquals(SecurityOutcome.Unavailable, request(FakeReply(failure = SocketTimeoutException("t"))).first)
        assertEquals(SecurityOutcome.Unavailable, request(FakeReply(failure = ConnectException("r"))).first)
    }

    @Test
    fun confirmUsesTheConfirmPathOfTheOperation() {
        val api = FakeLocalApi(FakeReply(204))
        val confirmation = SecurityConfirmation(SecurityAddress("a@example.test"), null, "synthetic-pw", "123456", null)
        val adapter = LocalAccountSecurityApi(api.open)
        val outcome = runBlocking { adapter.confirm(SecurityOperation.ResetPassword, confirmation, null) }
        assertEquals(SecurityOutcome.Accepted, outcome)
        assertEquals(listOf("/accounts/security/reset-password/confirm"), api.paths)
    }
}
