package io.github.yildizib.mirrorline

import androidx.test.platform.app.InstrumentationRegistry
import io.github.yildizib.mirrorline.delivery.domain.DeliveryHeader
import io.github.yildizib.mirrorline.delivery.domain.DeliveryPurpose
import io.github.yildizib.mirrorline.pairing.domain.DeviceRole
import io.github.yildizib.mirrorline.pairing.domain.LinkStatus
import io.github.yildizib.mirrorline.pairing.domain.PermissionAuthority
import io.github.yildizib.mirrorline.pairing.domain.SourceConsent
import io.github.yildizib.mirrorline.sms.application.SmsActionAccess
import io.github.yildizib.mirrorline.sms.application.SmsSourceActions
import io.github.yildizib.mirrorline.sms.domain.SmsAction
import io.github.yildizib.mirrorline.sms.domain.SmsActionScope
import io.github.yildizib.mirrorline.sms.domain.SmsActionStatus
import io.github.yildizib.mirrorline.sms.domain.SmsDestination
import io.github.yildizib.mirrorline.sms.domain.SmsOperation
import io.github.yildizib.mirrorline.sms.domain.SmsPermission
import io.github.yildizib.mirrorline.sms.domain.SmsSim
import io.github.yildizib.mirrorline.sms.domain.SmsSlotConsent
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import kotlin.time.Duration.Companion.minutes
import kotlin.time.Instant

private const val FIXTURE_DATABASE = "sms-operations-instrumentation.db"

class AndroidSmsOperationStoreTest {
    private val context = InstrumentationRegistry.getInstrumentation().targetContext
    private val now = Instant.parse("2026-12-15T11:00:00Z")
    private val scope = SmsActionScope(id(1), id(2), id(3), 1)
    private val operation = SmsOperation(scope, id(4), SmsPermission.Send)
    private val sim = SmsSim(0, id(5))
    private val action = SmsAction(operation, sim, SmsDestination.New("+12025550194"), "Synthetic SMS")
    private val header =
        DeliveryHeader(
            DeliveryHeader.VERSION,
            id(6),
            scope.primaryId,
            scope.sourceId,
            scope.generation,
            "a".repeat(64),
            now + 1.minutes,
            DeliveryPurpose.Action,
            operation.permission.sharingPermission,
        )

    @Before
    @After
    fun clearFixtureDatabase() {
        context.deleteDatabase(FIXTURE_DATABASE)
    }

    @Test
    fun reopenedSourceRecoversItsStatusAndDoesNotDispatchAgain() {
        var submissions = 0
        AndroidSmsOperationStore(context, FIXTURE_DATABASE).use { store ->
            val source =
                source(store) {
                    submissions++
                    SmsActionStatus.Uncertain
                }
            assertEquals(SmsActionStatus.Uncertain, source.submit(header, action))
        }
        AndroidSmsOperationStore(context, FIXTURE_DATABASE).use { store ->
            val source = source(store) { error("Retry must never reach the platform sender") }
            assertEquals(SmsActionStatus.Uncertain, source.status(header, operation))
            assertEquals(SmsActionStatus.Uncertain, source.submit(header, action))
            store.record(operation, SmsActionStatus.Sent)
            store.record(operation, SmsActionStatus.Pending)
            store.record(operation, SmsActionStatus.Failed)
            assertEquals(SmsActionStatus.Sent, source.status(header, operation))
        }
        assertEquals(1, submissions)
    }

    @Test
    fun persistedClaimBlocksRepeatEvenIfSourceStoppedBeforeRecordingAnOutcome() {
        AndroidSmsOperationStore(context, FIXTURE_DATABASE).use { store ->
            assertTrue(store.claim(operation))
        }
        AndroidSmsOperationStore(context, FIXTURE_DATABASE).use { store ->
            val wrongCategory = operation.copy(permission = SmsPermission.Reply)
            assertFalse(store.claim(wrongCategory))
            assertEquals(SmsActionStatus.Unknown, store.status(wrongCategory))
            val source = source(store) { error("A persisted claim cannot be dispatched again") }
            assertEquals(SmsActionStatus.Pending, source.status(header, operation))
            assertEquals(SmsActionStatus.Pending, source.submit(header, action))
            val unrelated = operation.copy(scope = scope.copy(challengeId = id(7)))
            assertEquals(SmsActionStatus.Unknown, store.status(unrelated))
        }
    }

    private fun source(
        store: AndroidSmsOperationStore,
        send: () -> SmsActionStatus,
    ): SmsSourceActions {
        val consent = SourceConsent(1, setOf(operation.permission.sharingPermission))
        val authority = PermissionAuthority(DeviceRole.Primary, LinkStatus.Active, consent.revision, now + 5.minutes)
        val slot = SmsSlotConsent(sim.slot, setOf(operation.permission))
        val access = SmsActionAccess(scope, consent, authority, slot, sim)
        return SmsSourceActions(store, { _, _ -> access }, { _, _ -> null }, { _, _, _, _ -> send() }, { now })
    }

    @Test
    fun multipartSuccessRequiresAllDistinctCallbacksAcrossDatabaseReopen() {
        AndroidSmsOperationStore(context, FIXTURE_DATABASE).use { store ->
            assertFalse(store.prepareParts(operation, 3))
            assertTrue(store.claim(operation))
            assertTrue(store.prepareParts(operation, 3))
            assertFalse(store.prepareParts(operation, 3))
            store.recordPart(operation.callbackKey(), 0, true)
            store.recordPart(operation.callbackKey(), 0, false)
            store.recordPart(operation.callbackKey(), 2, true)
            assertEquals(SmsActionStatus.Pending, store.status(operation))
        }
        AndroidSmsOperationStore(context, FIXTURE_DATABASE).use { store ->
            store.recordPart(operation.callbackKey(), 1, true)
            assertEquals(SmsActionStatus.Sent, store.status(operation))
        }
    }

    @Test
    fun everyPartFailingIsAFailureWithNothingSent() {
        AndroidSmsOperationStore(context, FIXTURE_DATABASE).use { store ->
            assertTrue(store.claim(operation))
            assertTrue(store.prepareParts(operation, 2))
            store.recordPart(operation.callbackKey(), 0, false)
            store.recordPart(operation.callbackKey(), 1, false)
            assertEquals(SmsActionStatus.Failed, store.status(operation))
        }
    }

    @Test
    fun aFailedPartCannotBeOverwrittenByALaterDuplicateResult() {
        AndroidSmsOperationStore(context, FIXTURE_DATABASE).use { store ->
            assertTrue(store.claim(operation))
            assertTrue(store.prepareParts(operation, 2))
            store.recordPart(operation.callbackKey(), 0, false)
            store.recordPart(operation.callbackKey(), 1, true)
            store.recordPart(operation.callbackKey(), 0, true)
            assertEquals(SmsActionStatus.Uncertain, store.status(operation))
        }
    }
}

private fun id(lastDigit: Int): String = "00000000-0000-4000-8000-00000000000$lastDigit"
