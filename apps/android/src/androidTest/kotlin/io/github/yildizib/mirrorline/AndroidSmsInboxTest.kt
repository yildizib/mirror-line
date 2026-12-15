package io.github.yildizib.mirrorline

import android.database.DatabaseUtils
import androidx.test.platform.app.InstrumentationRegistry
import io.github.yildizib.mirrorline.sms.domain.SmsDirection
import io.github.yildizib.mirrorline.sms.domain.SmsEvent
import io.github.yildizib.mirrorline.sms.domain.SmsSim
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Test
import java.security.GeneralSecurityException
import java.util.UUID
import kotlin.time.Instant

class AndroidSmsInboxTest {
    @Test
    fun smsBodyAndAddressAreProtectedAndOnlyOneReceiptSurvivesReplay() {
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        val keyName = "mirrorline-sms-inbox-test-${UUID.randomUUID()}"
        val protector = AndroidKeystoreBox(keyName)
        val databaseName = "$keyName.db"
        val scope = "one-account:primary:source"
        val id = UUID.randomUUID().toString()
        val fingerprint = "verified-signed-envelope"
        val event =
            SmsEvent(
                SmsEvent.VERSION,
                SmsSim(0, UUID.randomUUID().toString()),
                "+12025550143",
                SmsDirection.Incoming,
                Instant.parse("2026-12-15T11:00:00Z"),
                "SMS probe Türkçe 🙂",
            )
        try {
            AndroidSmsInbox(context, protector, databaseName).use { inbox ->
                assertTrue(inbox.commit(scope, id, fingerprint, event))
            }
            AndroidSmsInbox(context, protector, databaseName).use { reopened ->
                assertTrue(reopened.commit(scope, id, fingerprint, event))
                assertFalse(reopened.commit(scope, id, "conflicting-envelope", event.copy(body = "Other body")))
                val db = reopened.readableDatabase
                assertEquals(1L, DatabaseUtils.longForQuery(db, "SELECT count(*) FROM sms_receipt", null))
                val sealed = DatabaseUtils.stringForQuery(db, "SELECT protected_event FROM sms_receipt", null)
                assertFalse(sealed.contains(event.body))
                assertFalse(sealed.contains(checkNotNull(event.peerAddress)))
                val aad = smsReceiptContext(scope, id, fingerprint)
                assertArrayEquals(SmsEventJson.encode(event), protector.decrypt(sealed, aad))
                val wrongContext = smsReceiptContext("different-account", id, fingerprint)
                assertThrows(GeneralSecurityException::class.java) { protector.decrypt(sealed, wrongContext) }
            }
        } finally {
            context.deleteDatabase(databaseName)
            protector.clear()
        }
    }
}
