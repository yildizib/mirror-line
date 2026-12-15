package io.github.yildizib.mirrorline

import androidx.test.platform.app.InstrumentationRegistry
import io.github.yildizib.mirrorline.sms.domain.SmsDirection
import io.github.yildizib.mirrorline.sms.domain.SmsEvent
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.util.UUID
import kotlin.time.Clock

class AndroidSmsOutboxTest {
    @Test
    fun encryptedCaptureSurvivesReopenButCannotUploadAfterSimReplacementOrRevocation() {
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        val name = "mirrorline-sms-outbox-test-${UUID.randomUUID()}"
        val protector = AndroidKeystoreBox(name)
        val scope = SmsGrantScope("challenge", consentRevision = 2, lifecycleRevision = 1)
        val line = AndroidSmsLine(slot = 0, subscriptionId = 1, cardId = 2)
        val now = Clock.System.now()
        val expiration = (now + smsQueueLifetime).toEpochMilliseconds()
        val id = UUID.randomUUID().toString()
        try {
            val event =
                AndroidSmsOutbox(context, protector, "$name.db").use { outbox ->
                    val sim = outbox.activate(line)
                    val sms = SmsEvent(SmsEvent.VERSION, sim, "+12025550143", SmsDirection.Incoming, now, FIXTURE_BODY)
                    assertFalse(outbox.capture(scope.challenge, scope.lifecycleRevision, id, sms, expiration))
                    outbox.grant(scope, line.slot)
                    assertTrue(outbox.capture(scope.challenge, scope.lifecycleRevision, id, sms, expiration))
                    assertFalse(outbox.capture(scope.challenge, scope.lifecycleRevision, id, sms, expiration))
                    val pending = outbox.pending(scope, now.toEpochMilliseconds()).single()
                    assertTrue(outbox.seal(scope.challenge, pending, "first sealed envelope"))
                    assertFalse(outbox.seal(scope.challenge, pending, "different envelope"))
                    sms
                }
            AndroidSmsOutbox(context, protector, "$name.db").use { outbox ->
                val nowMillis = now.toEpochMilliseconds()
                val pending = outbox.pending(scope, nowMillis).single()
                assertEquals("first sealed envelope", pending.envelope)
                assertArrayEquals(SmsEventJson.encode(event), outbox.payload(scope.challenge, pending))
                assertTrue(outbox.canUpload(scope, pending, outbox.activate(line), nowMillis))
                assertFalse(outbox.canUpload(scope, pending, outbox.activate(line.copy(cardId = 3)), nowMillis))
                assertTrue(outbox.pending(scope.copy(consentRevision = 3), nowMillis).isEmpty())
                outbox.revoke(scope.challenge, line.slot)
                assertTrue(outbox.pending(scope, nowMillis).isEmpty())
                assertFalse(outbox.enabled(scope, line.slot))
            }
        } finally {
            context.deleteDatabase("$name.db")
            protector.clear()
        }
    }
}

private const val FIXTURE_BODY = "outbox fixture"
