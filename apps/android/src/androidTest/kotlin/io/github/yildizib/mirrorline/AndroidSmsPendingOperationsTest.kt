package io.github.yildizib.mirrorline

import androidx.test.platform.app.InstrumentationRegistry
import io.github.yildizib.mirrorline.client.pairing.application.SmsDraftKey
import io.github.yildizib.mirrorline.client.pairing.application.SmsHistoryScope
import io.github.yildizib.mirrorline.client.pairing.application.SmsPendingKey
import io.github.yildizib.mirrorline.delivery.domain.DeliveryDevice
import io.github.yildizib.mirrorline.sms.domain.SmsActionScope
import io.github.yildizib.mirrorline.sms.domain.SmsConversationKey
import io.github.yildizib.mirrorline.sms.domain.SmsOperation
import io.github.yildizib.mirrorline.sms.domain.SmsPermission
import io.github.yildizib.mirrorline.sms.domain.SmsSim
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Test
import java.util.UUID

class AndroidSmsPendingOperationsTest {
    @Test
    fun durableClaimStoresOnlyEncryptedRecoveryReferenceAndRejectsReplacement() {
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        val name = "pending-sms-test-${uuid()}"
        val protection = AndroidKeystoreBox(name)
        val scope = SmsActionScope(uuid(), uuid(), uuid(), generation = 1)
        val local = DeliveryDevice(uuid(), scope.primaryId, scope.generation, "test-key")
        val history = SmsHistoryScope(local, scope.challengeId, scope.sourceId)
        val conversation = SmsConversationKey(scope.sourceId, SmsSim(0, uuid()), "+12025550177")
        val key = SmsPendingKey(scope.challengeId, SmsDraftKey(history, conversation))
        val expected = SmsOperation(scope, uuid(), SmsPermission.Reply)
        val different = expected.copy(operationId = uuid())
        val text = "draft cannot be a queued command"
        try {
            runBlocking {
                val first = AndroidSmsPendingOperations(context, protection, name)
                assertEquals(expected, first.claim(key, expected, text)?.operation)
                val reopened = AndroidSmsPendingOperations(context, protection, name)
                assertEquals(expected, reopened.load(key)?.operation)
                assertEquals(text.smsDraftDigest(), reopened.load(key)?.draftDigest)
                assertNull(reopened.claim(key, different, text))
                reopened.finish(key, different)
                assertEquals(expected, reopened.load(key)?.operation)
                val stored = context.getSharedPreferences(name, 0).all.toString()
                assertFalse(stored.contains(text))
                assertFalse(stored.contains(conversation.peerAddress))
                assertFalse(stored.contains(expected.operationId))
                reopened.finish(key, expected)
                assertNull(first.load(key))
            }
        } finally {
            context.deleteSharedPreferences(name)
            protection.clear()
        }
    }

    private fun uuid(): String = UUID.randomUUID().toString()
}
