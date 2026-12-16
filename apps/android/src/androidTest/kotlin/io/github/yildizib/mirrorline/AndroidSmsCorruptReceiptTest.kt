package io.github.yildizib.mirrorline

import androidx.test.platform.app.InstrumentationRegistry
import io.github.yildizib.mirrorline.client.pairing.application.PairingStorageException
import io.github.yildizib.mirrorline.client.pairing.application.SmsHistoryScope
import io.github.yildizib.mirrorline.delivery.domain.DeliveryDevice
import io.github.yildizib.mirrorline.sms.domain.SmsDirection
import io.github.yildizib.mirrorline.sms.domain.SmsEvent
import io.github.yildizib.mirrorline.sms.domain.SmsSim
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Test
import java.util.UUID
import kotlin.time.Clock

class AndroidSmsCorruptReceiptTest {
    private val context = InstrumentationRegistry.getInstrumentation().targetContext

    @Test
    fun receiptWhoseDecryptedPayloadIsNotAnSmsEventFailsAsPairingStorageException() {
        val fixture = CorruptReceiptFixture()
        try {
            fixture.inbox().use { inbox ->
                assertTrue(inbox.commit(fixture.scope.storageKey, MESSAGE_ID, FINGERPRINT, fixture.event()))
                val sealed = fixture.protector.encrypt("{}".encodeToByteArray(), fixture.aad())
                fixture.replaceProtectedEvent(inbox, sealed)
                assertThrows(PairingStorageException::class.java) { inbox.page(listOf(fixture.scope)) }
                assertThrows(PairingStorageException::class.java) { inbox.records(listOf(fixture.scope)) }
            }
        } finally {
            fixture.cleanup()
        }
    }

    @Test
    fun receiptWhoseProtectedValueIsNotCiphertextFailsAsPairingStorageException() {
        val fixture = CorruptReceiptFixture()
        try {
            fixture.inbox().use { inbox ->
                assertTrue(inbox.commit(fixture.scope.storageKey, MESSAGE_ID, FINGERPRINT, fixture.event()))
                fixture.replaceProtectedEvent(inbox, "not base64 ciphertext!")
                assertThrows(PairingStorageException::class.java) { inbox.page(listOf(fixture.scope)) }
                assertThrows(PairingStorageException::class.java) { inbox.records(listOf(fixture.scope)) }
            }
        } finally {
            fixture.cleanup()
        }
    }

    private inner class CorruptReceiptFixture {
        val name = "mirrorline-sms-corrupt-test-${UUID.randomUUID()}"
        val database = "$name.db"
        val protector = AndroidKeystoreBox(name)
        val scope = SmsHistoryScope(DeliveryDevice("account", "primary", 1, "key"), "challenge", "source")

        fun inbox() = AndroidSmsInbox(context, protector, database)

        fun aad() = smsReceiptContext(scope.storageKey, MESSAGE_ID, FINGERPRINT)

        fun event() =
            SmsEvent(
                SmsEvent.VERSION,
                SmsSim(0, "00000000-0000-0000-0000-000000000003"),
                "+12025550161",
                SmsDirection.Incoming,
                Clock.System.now(),
                "corrupt fixture body",
            )

        fun replaceProtectedEvent(
            inbox: AndroidSmsInbox,
            protectedEvent: String,
        ) {
            inbox.writableDatabase.execSQL(
                "UPDATE sms_receipt SET protected_event = ? WHERE message_id = ?",
                arrayOf(protectedEvent, MESSAGE_ID),
            )
        }

        fun cleanup() {
            context.deleteDatabase(database)
            context.deleteSharedPreferences("$database-settings")
            protector.clear()
        }
    }
}

private const val MESSAGE_ID = "00000000-0000-0000-0000-000000309931"
private const val FINGERPRINT = "mirrorline-corrupt-receipt-fixture"
