package io.github.yildizib.mirrorline

import android.content.Context
import androidx.test.platform.app.InstrumentationRegistry
import io.github.yildizib.mirrorline.client.pairing.application.SmsHistoryScope
import io.github.yildizib.mirrorline.client.pairing.application.SmsRecordPage
import io.github.yildizib.mirrorline.delivery.domain.DeliveryDevice
import io.github.yildizib.mirrorline.sms.domain.SmsDirection
import io.github.yildizib.mirrorline.sms.domain.SmsEvent
import io.github.yildizib.mirrorline.sms.domain.SmsHistoryRetention
import io.github.yildizib.mirrorline.sms.domain.SmsPrivacy
import io.github.yildizib.mirrorline.sms.domain.SmsReadState
import io.github.yildizib.mirrorline.sms.domain.SmsSim
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Test
import java.util.UUID
import kotlin.time.Clock
import kotlin.time.Duration.Companion.days
import kotlin.time.Duration.Companion.seconds
import kotlin.time.Instant

class AndroidSmsRecordReadTest {
    private val context: Context = InstrumentationRegistry.getInstrumentation().targetContext

    @Test
    fun messagesFromOnePeerReturnSeparateRecordsAndTwoSimsStayApart() {
        val fixture = RecordFixture(context)
        try {
            fixture.inbox().use { inbox ->
                val start = Clock.System.now() - 1.days
                fixture.commit(inbox, fixture.scope, "m1", sms(SIM_A, start))
                fixture.commit(inbox, fixture.scope, "m2", sms(SIM_A, start + 1.seconds))
                fixture.commit(inbox, fixture.scope, "m3", sms(SIM_A, start + 2.seconds))
                fixture.commit(inbox, fixture.scope, "m4", sms(SIM_B, start + 3.seconds))
                val page = inbox.records(fixture.scopes).asRecords()
                assertEquals(listOf("m4", "m3", "m2", "m1"), page.records.map { it.messageId })
                assertEquals(listOf(SIM_B, SIM_A, SIM_A, SIM_A), page.records.map { it.sim })
                assertEquals(listOf(PEER, PEER, PEER, PEER), page.records.map { it.peerAddress })
                assertTrue(page.records.all { it.scope == fixture.scope && it.isUnread })
                assertEquals(4, page.newSmsCount)
            }
        } finally {
            fixture.cleanup()
        }
    }

    @Test
    fun recordsFromUnrequestedScopesNeverAppear() {
        val fixture = RecordFixture(context)
        val requested = fixture.scope
        val otherChallenge = requested.copy(challengeId = "other-challenge")
        val otherSource = requested.copy(sourceId = "other-source")
        val foreignAccount = requested.copy(local = requested.local.copy(accountId = "other-account"))
        try {
            fixture.inbox().use { inbox ->
                val at = Clock.System.now() - 1.days
                fixture.commit(inbox, requested, "requested", sms(SIM_A, at))
                fixture.commit(inbox, otherChallenge, "other-challenge", sms(SIM_A, at))
                fixture.commit(inbox, otherSource, "other-source", sms(SIM_A, at))
                fixture.commit(inbox, foreignAccount, "foreign-account", sms(SIM_A, at))
                val page = inbox.records(listOf(requested, requested)).asRecords()
                assertEquals(listOf("requested"), page.records.map { it.messageId })
                assertEquals(listOf(requested), page.records.map { it.scope }.distinct())
                assertEquals(1, page.newSmsCount)
            }
        } finally {
            fixture.cleanup()
        }
    }

    @Test
    fun privacyModesDecideWhetherCountRecordsPeerOrBodyAreReturned() {
        val fixture = RecordFixture(context)
        try {
            fixture.inbox().use { inbox ->
                fixture.commit(inbox, fixture.scope, "m1", sms(SIM_A, Clock.System.now() - 1.days))
                inbox.setPrivacy(SmsPrivacy.NewSmsOnly)
                val countOnly = inbox.records(fixture.scopes)
                assertTrue(countOnly is SmsRecordPage.CountOnly)
                assertEquals(1, countOnly.newSmsCount)
                assertFalse(countOnly.toString().contains(PEER))
                assertFalse(countOnly.toString().contains(BODY))
                inbox.setPrivacy(SmsPrivacy.SenderOnly)
                val senderOnly = inbox.records(fixture.scopes).asRecords()
                assertEquals(SmsPrivacy.SenderOnly, senderOnly.privacy)
                assertEquals(PEER, senderOnly.records.single().peerAddress)
                assertNull(senderOnly.records.single().body)
                assertFalse(senderOnly.toString().contains(BODY))
                inbox.setPrivacy(SmsPrivacy.SenderAndContent)
                val withContent = inbox.records(fixture.scopes).asRecords()
                assertEquals(BODY, withContent.records.single().body)
            }
        } finally {
            fixture.cleanup()
        }
    }

    @Test
    fun expiredRecordsAreAbsentAndReplayingThemDoesNotRestoreThem() {
        val fixture = RecordFixture(context)
        val now = Clock.System.now()
        val recent = sms(SIM_A, now - 1.days)
        try {
            fixture.inbox { now }.use { inbox ->
                inbox.setRetention(SmsHistoryRetention.ThirtyDays)
                fixture.commit(inbox, fixture.scope, "old", sms(SIM_A, now - 40.days))
                fixture.commit(inbox, fixture.scope, "recent", recent)
                assertEquals(listOf("recent"), inbox.records(fixture.scopes).asRecords().messageIds())
                fixture.commit(inbox, fixture.scope, "old", sms(SIM_A, now - 40.days))
                assertEquals(listOf("recent"), inbox.records(fixture.scopes).asRecords().messageIds())
            }
            fixture.inbox { now + 31.days }.use { later ->
                assertEquals(emptyList<String>(), later.records(fixture.scopes).asRecords().messageIds())
                fixture.commit(later, fixture.scope, "recent", recent)
                assertEquals(emptyList<String>(), later.records(fixture.scopes).asRecords().messageIds())
            }
        } finally {
            fixture.cleanup()
        }
    }

    @Test
    fun multiScopeRecordsKeepExactOrderUnreadStateAndCountInEitherRequestOrder() {
        val fixture = RecordFixture(context)
        val sourceA = SmsHistoryScope(fixture.scope.local, CHALLENGE_ID, SOURCE_A_ID)
        val sourceB = sourceA.copy(sourceId = SOURCE_B_ID)
        val at = Clock.System.now() - 1.days
        val expectedOrder = listOf(sourceA to LOW_ID, sourceA to HIGH_ID, sourceB to HIGH_ID)
        try {
            fixture.inbox().use { inbox ->
                fixture.commit(inbox, sourceA, HIGH_ID, sms(SIM_A, at))
                fixture.commit(inbox, sourceA, LOW_ID, sms(SIM_A, at, SmsDirection.Outgoing))
                fixture.commit(inbox, sourceB, HIGH_ID, sms(SIM_B, at))
                assertTrue(inbox.applyReadState(sourceB, SmsReadState(CHALLENGE_ID, SOURCE_B_ID, HIGH_ID)))
                val forward = inbox.records(listOf(sourceA, sourceB)).asRecords()
                val reverse = inbox.records(listOf(sourceB, sourceA)).asRecords()
                assertEquals(expectedOrder, forward.records.map { it.scope to it.messageId })
                assertEquals(expectedOrder, reverse.records.map { it.scope to it.messageId })
                assertEquals(listOf(false, true, false), forward.records.map { it.isUnread })
                assertEquals(listOf(false, true, false), reverse.records.map { it.isUnread })
                assertEquals(2, forward.records.count { it.scope == sourceA })
                assertEquals(1, forward.records.count { it.scope == sourceB })
                inbox.setPrivacy(SmsPrivacy.NewSmsOnly)
                val count = inbox.records(listOf(sourceA, sourceB))
                assertEquals(1, count.newSmsCount)
                assertEquals(inbox.page(listOf(sourceA, sourceB)).newSmsCount, count.newSmsCount)
                assertEquals(inbox.page(listOf(sourceB, sourceA)).newSmsCount, count.newSmsCount)
            }
        } finally {
            fixture.cleanup()
        }
    }

    @Test
    fun recordsPageRejectsNewSmsOnlyBecauseCountOnlyCarriesNoRecords() {
        assertThrows(IllegalArgumentException::class.java) {
            SmsRecordPage.Records(SmsHistoryRetention.Default, 0, SmsPrivacy.NewSmsOnly, emptyList())
        }
    }

    private fun SmsRecordPage.asRecords(): SmsRecordPage.Records = this as SmsRecordPage.Records

    private fun SmsRecordPage.Records.messageIds(): List<String> = records.map { it.messageId }
}

private class RecordFixture(
    private val context: Context,
) {
    private val name = "mirrorline-sms-record-test-${UUID.randomUUID()}"
    private val database = "$name.db"
    private val protector = AndroidKeystoreBox(name)
    val scope = SmsHistoryScope(DeliveryDevice("account", "primary", 1, "key"), "challenge", "source")
    val scopes = listOf(scope)

    fun inbox(now: () -> Instant = Clock.System::now) = AndroidSmsInbox(context, protector, database, now)

    fun commit(
        inbox: AndroidSmsInbox,
        scope: SmsHistoryScope,
        messageId: String,
        event: SmsEvent,
    ): Boolean = inbox.commit(scope.storageKey, messageId, FINGERPRINT, event)

    fun cleanup() {
        context.deleteDatabase(database)
        context.deleteSharedPreferences("$database-settings")
        protector.clear()
    }
}

private fun sms(
    sim: SmsSim,
    occurredAt: Instant,
    direction: SmsDirection = SmsDirection.Incoming,
): SmsEvent = SmsEvent(SmsEvent.VERSION, sim, PEER, direction, occurredAt, BODY)

private val SIM_A = SmsSim(0, "00000000-0000-0000-0000-000000003491")
private val SIM_B = SmsSim(1, "00000000-0000-0000-0000-000000003492")
private const val PEER = "+12025550171"
private const val BODY = "Private record body"
private const val FINGERPRINT = "mirrorline-sms-record-fixture"
private const val CHALLENGE_ID = "00000000-0000-0000-0000-000000003541"
private const val SOURCE_A_ID = "00000000-0000-0000-0000-000000003551"
private const val SOURCE_B_ID = "00000000-0000-0000-0000-000000003552"
private const val LOW_ID = "00000000-0000-0000-0000-000000003561"
private const val HIGH_ID = "00000000-0000-0000-0000-000000003562"
