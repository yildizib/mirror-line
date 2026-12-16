package io.github.yildizib.mirrorline

import android.database.DatabaseUtils
import androidx.test.platform.app.InstrumentationRegistry
import io.github.yildizib.mirrorline.client.pairing.application.PairingStorageException
import io.github.yildizib.mirrorline.client.pairing.application.SmsHistoryScope
import io.github.yildizib.mirrorline.delivery.domain.DeliveryDevice
import io.github.yildizib.mirrorline.sms.domain.SmsDirection
import io.github.yildizib.mirrorline.sms.domain.SmsEvent
import io.github.yildizib.mirrorline.sms.domain.SmsSim
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Test
import java.security.GeneralSecurityException
import java.util.Base64
import java.util.UUID
import kotlin.time.Clock
import kotlin.time.Duration.Companion.days

class AndroidSmsTamperedGatewayTest {
    private val context = InstrumentationRegistry.getInstrumentation().targetContext

    @Test
    fun tamperedCiphertextFailsRecordReadAndConversationPageAsPairingStorageException() {
        val name = "mirrorline-sms-tamper-test-${UUID.randomUUID()}"
        val database = "$name.db"
        val protector = AndroidKeystoreBox(name)
        val scope = SmsHistoryScope(DeliveryDevice("account", "primary", 1, "key"), CHALLENGE_ID, SOURCE_ID)
        val keys = AndroidPairingKeys(context)
        val crypto = AndroidDeliveryCrypto(keys)
        try {
            AndroidSmsInbox(context, protector, database).use { inbox ->
                val gateway = deliveryGateway(inbox, keys, crypto)
                assertTrue(inbox.commit(scope.storageKey, MESSAGE_ID, FINGERPRINT, event()))
                tamperProtectedEvent(inbox)
                val recordFailure =
                    assertThrows(PairingStorageException::class.java) {
                        runBlocking { gateway.smsRecords(listOf(scope)) }
                    }
                assertTrue(recordFailure.cause is GeneralSecurityException)
                val pageFailure =
                    assertThrows(PairingStorageException::class.java) {
                        runBlocking { gateway.smsConversations(listOf(scope)) }
                    }
                assertTrue(pageFailure.cause is GeneralSecurityException)
            }
        } finally {
            context.deleteDatabase(database)
            context.deleteSharedPreferences("$database-settings")
            protector.clear()
        }
    }

    private fun deliveryGateway(
        inbox: AndroidSmsInbox,
        keys: AndroidPairingKeys,
        crypto: AndroidDeliveryCrypto,
    ): AndroidDeliveryEvents {
        val recipients = AndroidRecipientKeys(context, keys, crypto)
        val queue = LocalDeliveryQueue()
        val upload = AndroidSmsUpload(context, AndroidSmsOutbox(context), crypto, keys, queue)
        return AndroidDeliveryEvents(crypto, keys, recipients, AndroidDeliveryStore(context), inbox, queue, upload)
    }

    // Keeps the base64 envelope well-formed but flips one ciphertext byte after the 12-byte GCM nonce.
    private fun tamperProtectedEvent(inbox: AndroidSmsInbox) {
        val query = "SELECT protected_event FROM sms_receipt"
        val sealed = DatabaseUtils.stringForQuery(inbox.readableDatabase, query, null)
        val bytes = Base64.getDecoder().decode(sealed)
        bytes[FIRST_CIPHERTEXT_BYTE] = (bytes[FIRST_CIPHERTEXT_BYTE].toInt() xor 0x01).toByte()
        inbox.writableDatabase.execSQL(
            "UPDATE sms_receipt SET protected_event = ?",
            arrayOf(Base64.getEncoder().encodeToString(bytes)),
        )
    }

    private fun event(): SmsEvent =
        SmsEvent(
            SmsEvent.VERSION,
            SmsSim(0, "00000000-0000-0000-0000-000000003581"),
            "+12025550191",
            SmsDirection.Incoming,
            Clock.System.now() - 1.days,
            "tamper fixture body",
        )
}

private const val CHALLENGE_ID = "00000000-0000-0000-0000-000000003591"
private const val SOURCE_ID = "00000000-0000-0000-0000-000000003592"
private const val MESSAGE_ID = "00000000-0000-0000-0000-000000003593"
private const val FINGERPRINT = "mirrorline-sms-tamper-fixture"
private const val FIRST_CIPHERTEXT_BYTE = 12
