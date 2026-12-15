package io.github.yildizib.mirrorline.sms.application

import io.github.yildizib.mirrorline.delivery.domain.DeliveryHeader
import io.github.yildizib.mirrorline.delivery.domain.DeliveryPurpose
import io.github.yildizib.mirrorline.pairing.domain.DeviceRole
import io.github.yildizib.mirrorline.pairing.domain.LinkStatus
import io.github.yildizib.mirrorline.pairing.domain.PermissionAuthority
import io.github.yildizib.mirrorline.pairing.domain.SourceConsent
import io.github.yildizib.mirrorline.sms.domain.SmsAction
import io.github.yildizib.mirrorline.sms.domain.SmsActionScope
import io.github.yildizib.mirrorline.sms.domain.SmsActionStatus
import io.github.yildizib.mirrorline.sms.domain.SmsConversationKey
import io.github.yildizib.mirrorline.sms.domain.SmsDestination
import io.github.yildizib.mirrorline.sms.domain.SmsOperation
import io.github.yildizib.mirrorline.sms.domain.SmsPermission
import io.github.yildizib.mirrorline.sms.domain.SmsSim
import io.github.yildizib.mirrorline.sms.domain.SmsSlotConsent
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFailsWith
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue
import kotlin.time.Duration.Companion.minutes
import kotlin.time.Instant

class SmsSourceActionsTest {
    @Test
    fun replyUsesTheOriginalSourceRecipientAndSimAndCanBeRecoveredWithoutSendingAgain() {
        val fixture = SourceFixture(SmsPermission.Reply)
        val reply = fixture.reply()
        val header = fixture.header(reply.operation)

        assertEquals(SmsActionStatus.Unknown, fixture.source.status(header, reply.operation))
        assertEquals(SmsActionStatus.Sent, fixture.source.submit(header, reply))
        assertEquals(SmsActionStatus.Sent, fixture.source.submit(header, reply))
        fixture.access = fixture.access.copy(activeSim = fixture.sim.copy(activationId = id(9)))
        assertEquals(SmsActionStatus.Sent, fixture.source.status(header, reply.operation))
        assertEquals(listOf(Triple(fixture.sim, "+12025550193", "Reply body")), fixture.sends)
        assertEquals(listOf(reply.operation), fixture.dispatchedOperations)
    }

    @Test
    fun replyAndSendAreAuthorizedSeparatelyAtBothTheLinkAndTheSlot() {
        val fixture = SourceFixture(SmsPermission.Reply)
        val send = fixture.newSms()
        val header = fixture.header(send.operation)
        assertEquals(SmsActionStatus.Rejected, fixture.source.submit(header, send))
        fixture.access = fixture.access.copy(consent = fixture.access.consent.copy(permissions = smsPermissions))
        assertEquals(SmsActionStatus.Rejected, fixture.source.submit(header, send))
        fixture.access = fixture.access.copy(slotConsent = SmsSlotConsent(fixture.sim.slot, setOf(SmsPermission.Send)))
        val reply = fixture.reply()
        assertEquals(SmsActionStatus.Rejected, fixture.source.submit(fixture.header(reply.operation), reply))
        assertEquals(SmsActionStatus.Sent, fixture.source.submit(header, send))
        assertEquals(listOf(Triple(fixture.sim, "+12025550194", "New SMS")), fixture.sends)
    }

    @Test
    fun sendSlotDiscoveryRequiresCurrentSendConsentAndDoesNotClaimOrDispatch() {
        val fixture = SourceFixture(SmsPermission.Send)
        val operation = fixture.newSms().operation
        val header = fixture.header(operation)
        val stale = fixture.sim.copy(activationId = id(8))
        val candidates = { listOf(fixture.sim, stale) }
        assertEquals(listOf(fixture.sim), fixture.source.sendSlots(header, operation, candidates))
        fixture.access = fixture.access.copy(slotConsent = SmsSlotConsent(0, setOf(SmsPermission.Reply)))
        assertEquals(emptyList(), fixture.source.sendSlots(header, operation, candidates))
        fixture.access = fixture.access.copy(consent = fixture.access.consent.copy(permissions = emptySet()))
        assertNull(fixture.source.sendSlots(header, operation) { error("Denied requests may not read SIMs.") })
        assertEquals(SmsActionStatus.Unknown, fixture.store.status(operation))
        assertTrue(fixture.sends.isEmpty())
    }

    @Test
    fun sourceRejectsUnknownReplyOriginAndOtherSourceOrActivation() {
        val fixture = SourceFixture(SmsPermission.Reply)
        val reply = fixture.reply()
        val header = fixture.header(reply.operation)
        val origin = requireNotNull(fixture.origin)
        val ineligibleOrigins =
            listOf(
                null,
                origin.copy(sourceId = id(9)),
                origin.copy(sim = fixture.sim.copy(activationId = id(9))),
                origin.copy(peerAddress = "No callback address"),
            )
        for (ineligible in ineligibleOrigins) {
            fixture.origin = ineligible
            assertEquals(SmsActionStatus.Rejected, fixture.source.submit(header, reply))
        }
        val nonexistent = reply.copy(destination = SmsDestination.Reply(id(8)))
        assertEquals(SmsActionStatus.Rejected, fixture.source.submit(header, nonexistent))
        assertTrue(fixture.sends.isEmpty())
    }

    @Test
    fun sourceRechecksActiveSimAfterClaimingTheOperation() {
        val fixture = SourceFixture(SmsPermission.Send)
        val send = fixture.newSms()
        val header = fixture.header(send.operation)
        fixture.store.afterClaim = {
            fixture.access = fixture.access.copy(activeSim = fixture.sim.copy(activationId = id(9)))
        }
        assertEquals(SmsActionStatus.Rejected, fixture.source.submit(header, send))
        assertEquals(SmsActionStatus.Rejected, fixture.source.status(header, send.operation))
        fixture.access = fixture.access.copy(activeSim = fixture.sim)
        assertEquals(SmsActionStatus.Rejected, fixture.source.submit(header, send))
        assertTrue(fixture.sends.isEmpty())
    }

    @Test
    fun sourceRechecksConsentAfterClaimingTheOperation() {
        val fixture = SourceFixture(SmsPermission.Reply)
        val reply = fixture.reply()
        val header = fixture.header(reply.operation)
        fixture.store.afterClaim = {
            fixture.access = fixture.access.copy(consent = SourceConsent(2))
        }
        assertEquals(SmsActionStatus.Rejected, fixture.source.submit(header, reply))
        assertTrue(fixture.sends.isEmpty())
    }

    @Test
    fun sourceRejectsExpiredOrUnverifiedRequestsBeforeTheEffect() {
        val fixture = SourceFixture(SmsPermission.Send)
        val send = fixture.newSms()
        val header = fixture.header(send.operation)
        assertEquals(SmsActionStatus.Rejected, fixture.source.submit(header.copy(expiresAt = fixture.now), send))
        val pastGrant = header.copy(expiresAt = fixture.now + 6.minutes)
        assertEquals(SmsActionStatus.Rejected, fixture.source.submit(pastGrant, send))
        val access = fixture.access
        for (
        invalid in listOf(
            null,
            access.copy(scope = access.scope.copy(challengeId = id(9))),
            access.copy(authority = access.authority.copy(role = DeviceRole.Companion)),
            access.copy(authority = access.authority.copy(status = LinkStatus.Suspended)),
            access.copy(consent = access.consent.copy(revision = 2)),
        )
        ) {
            fixture.unavailableAccess = invalid == null
            fixture.access = invalid ?: access
            assertNull(fixture.source.status(header, send.operation))
            assertEquals(SmsActionStatus.Rejected, fixture.source.submit(header, send))
        }
        assertTrue(fixture.sends.isEmpty())
    }

    @Test
    fun categoryCannotReuseAnAlreadyClaimedOperationId() {
        val fixture = SourceFixture(SmsPermission.Reply)
        fixture.access =
            fixture.access.copy(
                consent = fixture.access.consent.copy(permissions = smsPermissions),
                slotConsent = SmsSlotConsent(0, setOf(SmsPermission.Reply, SmsPermission.Send)),
            )
        val reply = fixture.reply()
        assertEquals(SmsActionStatus.Sent, fixture.source.submit(fixture.header(reply.operation), reply))
        val newSms = fixture.newSms()
        val send = newSms.copy(operation = newSms.operation.copy(operationId = reply.operation.operationId))
        assertEquals(SmsActionStatus.Unknown, fixture.source.submit(fixture.header(send.operation), send))
        assertEquals(1, fixture.sends.size)
    }

    @Test
    fun signedHeadersBindRoutePurposeCategoryGenerationAndLifetime() {
        val fixture = SourceFixture(SmsPermission.Send)
        val operation = fixture.newSms().operation
        val header = fixture.header(operation)
        val result =
            header.copy(
                senderId = header.recipientId,
                recipientId = header.senderId,
                purpose = DeliveryPurpose.ActionResult,
            )
        assertTrue(operation.matches(header, DeliveryPurpose.Action, fixture.now))
        assertTrue(operation.matches(result, DeliveryPurpose.ActionResult, fixture.now))
        assertFalse(operation.matches(header, DeliveryPurpose.Event, fixture.now))
        assertFalse(operation.matches(header, DeliveryPurpose.ActionResult, fixture.now))
        assertFalse(operation.matches(result, DeliveryPurpose.Action, fixture.now))
        assertFalse(operation.copy(version = 2).matches(header, DeliveryPurpose.Action, fixture.now))
        assertFalse(operation.matches(header.copy(authorityGeneration = 2), DeliveryPurpose.Action, fixture.now))
        assertFalse(
            operation.matches(
                header.copy(permission = SmsPermission.Reply.sharingPermission),
                DeliveryPurpose.Action,
                fixture.now,
            ),
        )
    }

    @Test
    fun rejectsMalformedInputAndRecipientLists() {
        val fixture = SourceFixture(SmsPermission.Send)
        val send = fixture.newSms()
        assertFailsWith<IllegalArgumentException> { send.copy(body = "") }
        assertFailsWith<IllegalArgumentException> { send.copy(body = "i".repeat(256 * 1024)) }
        assertFailsWith<IllegalArgumentException> { send.copy(destination = SmsDestination.Reply(id(1))) }
        assertFailsWith<IllegalArgumentException> { SmsDestination.New("+12025550193,+12025550194") }
        assertFailsWith<IllegalArgumentException> { SmsDestination.Reply("invalid") }
        assertFailsWith<IllegalArgumentException> { send.operation.copy(operationId = "invalid") }
        assertFailsWith<IllegalArgumentException> { send.operation.copy(permission = SmsPermission.View) }
        assertFailsWith<IllegalArgumentException> { send.operation.scope.copy(primaryId = "invalid") }
        assertFailsWith<IllegalArgumentException> { send.operation.scope.copy(generation = -1) }
    }
}

private val smsPermissions = setOf(SmsPermission.Reply.sharingPermission, SmsPermission.Send.sharingPermission)

private class SourceFixture(
    permission: SmsPermission,
) {
    val now = Instant.parse("2026-12-15T11:00:00Z")
    val sim = SmsSim(0, id(1))
    private val scope = SmsActionScope(id(2), id(3), id(4), 1)
    var access =
        SmsActionAccess(
            scope,
            SourceConsent(1, setOf(permission.sharingPermission)),
            PermissionAuthority(DeviceRole.Primary, LinkStatus.Active, 1, now + 5.minutes),
            SmsSlotConsent(0, setOf(permission)),
            sim,
        )
    var unavailableAccess = false
    var origin: SmsConversationKey? = SmsConversationKey(scope.sourceId, sim, "+12025550193")
    val sends = mutableListOf<Triple<SmsSim, String, String>>()
    val dispatchedOperations = mutableListOf<SmsOperation>()
    val store = FixtureStore()
    val source =
        SmsSourceActions(
            store,
            { _, _ -> access.takeUnless { unavailableAccess } },
            { _, messageId -> origin.takeIf { messageId == id(5) } },
            { operation, sim, address, body ->
                dispatchedOperations.add(operation)
                sends.add(Triple(sim, address, body))
                SmsActionStatus.Sent
            },
            { now },
        )

    fun reply(): SmsAction =
        SmsAction(
            SmsOperation(scope, id(6), SmsPermission.Reply),
            sim,
            SmsDestination.Reply(id(5)),
            "Reply body",
        )

    fun newSms(): SmsAction =
        SmsAction(
            SmsOperation(scope, id(7), SmsPermission.Send),
            sim,
            SmsDestination.New("+12025550194"),
            "New SMS",
        )

    fun header(operation: SmsOperation): DeliveryHeader =
        DeliveryHeader(
            DeliveryHeader.VERSION,
            id(8),
            scope.primaryId,
            scope.sourceId,
            scope.generation,
            "a".repeat(64),
            now + 1.minutes,
            DeliveryPurpose.Action,
            operation.permission.sharingPermission,
        )
}

private class FixtureStore : SmsOperationStore {
    private val claims = mutableMapOf<SmsOperation, SmsActionStatus>()
    var afterClaim: () -> Unit = {}

    override fun claim(operation: SmsOperation): Boolean {
        if (claims.keys.any { it.scope == operation.scope && it.operationId == operation.operationId }) return false
        claims[operation] = SmsActionStatus.Pending
        afterClaim()
        return true
    }

    override fun status(operation: SmsOperation): SmsActionStatus = claims[operation] ?: SmsActionStatus.Unknown

    override fun record(
        operation: SmsOperation,
        status: SmsActionStatus,
    ) {
        check(operation in claims)
        claims[operation] = status
    }
}

private fun id(lastDigit: Int): String = "00000000-0000-4000-8000-00000000000$lastDigit"
