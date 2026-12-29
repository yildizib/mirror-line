package io.github.yildizib.mirrorline

import android.content.Context
import android.database.DatabaseUtils
import androidx.test.platform.app.InstrumentationRegistry
import io.github.yildizib.mirrorline.calls.domain.CallSim
import io.github.yildizib.mirrorline.calls.domain.IncomingCallEvent
import io.github.yildizib.mirrorline.calls.domain.IncomingCallId
import io.github.yildizib.mirrorline.calls.domain.IncomingCallState
import io.github.yildizib.mirrorline.client.pairing.application.NotificationHistoryScope
import io.github.yildizib.mirrorline.client.pairing.application.SmsHistoryScope
import io.github.yildizib.mirrorline.client.pairing.application.SmsRecordPage
import io.github.yildizib.mirrorline.delivery.domain.DeliveryDevice
import io.github.yildizib.mirrorline.notifications.domain.MirroredNotification
import io.github.yildizib.mirrorline.notifications.domain.NotificationApp
import io.github.yildizib.mirrorline.notifications.domain.NotificationContent
import io.github.yildizib.mirrorline.notifications.domain.NotificationId
import io.github.yildizib.mirrorline.notifications.domain.NotificationMessage
import io.github.yildizib.mirrorline.sms.domain.SmsDirection
import io.github.yildizib.mirrorline.sms.domain.SmsEvent
import io.github.yildizib.mirrorline.sms.domain.SmsSim
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import java.util.UUID
import kotlin.time.Clock
import kotlin.time.Instant

/**
 * Evidence for UI-RESTORE #349. Each history row is keyed by account, device, authority generation,
 * challenge and Source. These tests observe what a second account, a new authority generation and a
 * reopened store can read from the same database file.
 */
class AccountIsolationStoreEvidenceTest {
    private val context: Context = InstrumentationRegistry.getInstrumentation().targetContext

    @Test
    fun smsRecordsReadBackOnlyForTheirAccountAndGenerationAfterReopen() {
        val names = EvidenceStoreNames(context, "evidence-sms")
        try {
            val owner = smsScope(device(ACCOUNT_A))
            AndroidSmsInbox(context, names.protector, names.database).use { inbox ->
                assertTrue(inbox.commit(owner.storageKey, uuid(), FINGERPRINT, sms(Clock.System.now())))
            }
            AndroidSmsInbox(context, names.protector, names.database).use { reopened ->
                assertEquals(1, reopened.recordCount(owner))
                assertEquals(0, reopened.recordCount(smsScope(device(ACCOUNT_B))))
                // Observed: a new generation hides the earlier rows from the same account.
                assertEquals(0, reopened.recordCount(smsScope(device(ACCOUNT_A, generation = 2))))
                assertEquals(1L, rowCount(reopened.readableDatabase, "sms_receipt"))
            }
        } finally {
            names.cleanup()
        }
    }

    @Test
    fun callHistoryReadBackOnlyForTheirAccountAfterReopen() {
        val names = EvidenceStoreNames(context, "evidence-calls")
        try {
            val owner = smsScope(device(ACCOUNT_A)).storageKey
            val other = smsScope(device(ACCOUNT_B)).storageKey
            val now = Clock.System.now()
            AndroidCallStore(context, names.database, names.protector).use { store ->
                store.commit(owner, uuid(), FINGERPRINT, incomingCall(now))
            }
            AndroidCallStore(context, names.database, names.protector).use { reopened ->
                assertEquals(1, reopened.history(owner, now).size)
                assertTrue(reopened.history(other, now).isEmpty())
            }
        } finally {
            context.deleteDatabase(names.database)
            names.protector.clear()
        }
    }

    @Test
    fun notificationHistoryReadBackOnlyForTheirAccountAfterReopen() {
        val file = "evidence-notifications-${uuid()}.db"
        val protection = AndroidKeystoreBox(file)
        val notification = mirroredNotification()
        try {
            val owner = NotificationHistoryScope(device(ACCOUNT_A), CHALLENGE_ID, notification.notification.sourceId)
            val other = owner.copy(local = device(ACCOUNT_B))
            AndroidNotificationHistory(context, file, protection).use { store ->
                val commit = store.applyEvent(owner.storageKey, uuid(), FINGERPRINT, notification)
                assertTrue(commit != NotificationCommit.Conflict)
            }
            AndroidNotificationHistory(context, file, protection).use { reopened ->
                assertEquals(1, reopened.history(listOf(owner)).items.size)
                assertTrue(reopened.history(listOf(other)).items.isEmpty())
            }
        } finally {
            context.deleteDatabase(file)
            protection.clear()
        }
    }

    private fun AndroidSmsInbox.recordCount(scope: SmsHistoryScope): Int = records(listOf(scope)).toRecords().size

    private fun SmsRecordPage.toRecords(): List<*> = (this as SmsRecordPage.Records).records

    private fun rowCount(
        database: android.database.sqlite.SQLiteDatabase,
        table: String,
    ): Long = DatabaseUtils.longForQuery(database, "SELECT count(*) FROM $table", null)
}

private class EvidenceStoreNames(
    private val context: Context,
    prefix: String,
) {
    val name = "$prefix-${uuid()}"
    val database = "$name.db"
    val protector = AndroidKeystoreBox(name)

    fun cleanup() {
        context.deleteDatabase(database)
        context.deleteSharedPreferences("$database-settings")
        protector.clear()
    }
}

private fun device(
    accountId: String,
    generation: Long = 1,
) = DeliveryDevice(accountId, PRIMARY_DEVICE_ID, generation, SIGNING_KEY_ID)

private fun smsScope(device: DeliveryDevice) = SmsHistoryScope(device, CHALLENGE_ID, SOURCE_ID)

private fun sms(at: Instant) = SmsEvent(SmsEvent.VERSION, SmsSim(0, uuid()), PEER, SmsDirection.Incoming, at, BODY)

private fun incomingCall(at: Instant) =
    IncomingCallEvent(
        IncomingCallId(SOURCE_ID, uuid(), CallSim(0, uuid())),
        1,
        at,
        IncomingCallState.Ringing,
        null,
    )

private fun mirroredNotification() =
    MirroredNotification(
        NotificationId(uuid(), NotificationApp("example.messages"), uuid()),
        0,
        Clock.System.now(),
        NotificationContent(
            "Example",
            null,
            null,
            listOf(NotificationMessage(uuid(), "Fixture Sender", BODY)),
            canReply = true,
        ),
    )

private fun uuid(): String = UUID.randomUUID().toString()

private const val ACCOUNT_A = "account-a"
private const val ACCOUNT_B = "account-b"
private const val PRIMARY_DEVICE_ID = "00000000-0000-0000-0000-000000004101"
private const val SIGNING_KEY_ID = "signing-key-evidence"
private const val CHALLENGE_ID = "00000000-0000-0000-0000-000000004201"
private const val SOURCE_ID = "00000000-0000-0000-0000-000000004301"
private const val PEER = "+12025550199"
private const val BODY = "Synthetic evidence body"
private const val FINGERPRINT = "mirrorline-account-isolation-evidence"
