package io.github.yildizib.mirrorline

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Test
import java.util.Base64
import java.util.UUID
import kotlin.time.Duration.Companion.minutes
import kotlin.time.Instant

class AndroidSmsNotificationTokenTest {
    @Test
    fun replyAndStatusTokensAuthenticateTheOriginalLinkAndExpireAtTheSameTime() {
        val protection = AndroidKeystoreBox("notification-action-test-${UUID.randomUUID()}")
        val codec = AndroidSmsNotificationTokens(protection)
        val now = Instant.parse("2026-12-15T11:00:00Z")
        val expiry = now + 5.minutes
        val reply =
            SmsNotificationToken(
                UUID.randomUUID().toString(),
                "account:primary:generation:challenge:source",
                UUID.randomUUID().toString(),
                UUID.randomUUID().toString(),
                3,
                2,
                expiry.toEpochMilliseconds(),
            )
        try {
            val sealed = codec.seal(reply)
            assertEquals(reply, codec.open(sealed, now))
            assertFalse(sealed.contains(reply.storageScope))
            val status = reply.copy(confirmedTextDigest = "test reply".smsDraftDigest())
            val statusToken = codec.seal(status)
            assertEquals(status, codec.open(statusToken, now))
            assertNull(codec.open(sealed, expiry))
            assertNull(codec.open(statusToken, expiry))
            val tampered = Base64.getDecoder().decode(sealed)
            tampered[tampered.lastIndex] = (tampered.last().toInt() xor 1).toByte()
            assertNull(codec.open(Base64.getEncoder().encodeToString(tampered), now))
        } finally {
            protection.clear()
        }
    }
}
