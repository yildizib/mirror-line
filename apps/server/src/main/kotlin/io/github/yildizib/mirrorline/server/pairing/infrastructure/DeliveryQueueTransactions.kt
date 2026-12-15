package io.github.yildizib.mirrorline.server.pairing.infrastructure

import io.github.yildizib.mirrorline.delivery.domain.DeliveryEnvelope
import io.github.yildizib.mirrorline.delivery.domain.DeliveryPurpose
import io.github.yildizib.mirrorline.pairing.domain.SharingPermission
import io.github.yildizib.mirrorline.server.pairing.application.DeliveryEnvelopeWire
import org.springframework.beans.factory.annotation.Value
import org.springframework.context.ApplicationEventPublisher
import org.springframework.jdbc.core.simple.JdbcClient
import org.springframework.scheduling.annotation.Scheduled
import org.springframework.stereotype.Service
import org.springframework.transaction.annotation.Transactional
import tools.jackson.databind.JsonNode
import tools.jackson.databind.json.JsonMapper
import java.security.MessageDigest
import java.time.Clock
import java.time.Duration
import java.time.Instant
import java.time.OffsetDateTime
import java.time.ZoneOffset
import java.util.Base64
import java.util.UUID
import kotlin.time.toJavaInstant
import kotlin.time.toKotlinInstant

private val eventPermissions =
    setOf(
        SharingPermission.ViewSms,
        SharingPermission.ViewCalls,
        SharingPermission.ViewNotifications,
        SharingPermission.ViewStatus,
    )

private const val VISIBLE_QUEUE_SCOPE = """
    challenge_id = :challenge and generation = :generation and recipient_key_id = :recipientKey
    and consent_revision = :consent and lifecycle_revision = :lifecycle
    and permission in (:permissions) and expires_at > :now
"""

@Service
internal class DeliveryQueueTransactions(
    private val directory: DeliveryRecipientDirectory,
    private val jdbc: JdbcClient,
    private val clock: Clock,
    @Value("\${mirrorline.delivery.retention-hours:72}") retentionHours: Long,
    private val events: ApplicationEventPublisher,
) {
    private val retention = Duration.ofHours(retentionHours).also { require(!it.isNegative && !it.isZero) }
    private val json = JsonMapper.shared()

    @Transactional
    fun enqueue(
        credential: String,
        challenge: UUID,
        request: DeliveryEnvelopeWire,
    ): Boolean {
        val event = request.decode()?.takeIf { it.isValidAt(clock.instant().toKotlinInstant()) } ?: return false
        val route = directory.eventRoute(credential, challenge, sending = true)
        return route?.let { current ->
            val accepted =
                isWithinRetention(event) && current.allows(event) &&
                    checkNotNull(PairingPublicKey.parse(current.source.sourceKey))
                        .verifies(event.signedBytes(), request.signature) && store(current, event, request)
            if (accepted) events.publishEvent(DeliveryWakeRequested(current.recipient.device))
            accepted
        } == true
    }

    @Transactional
    fun fetch(
        credential: String,
        challenge: UUID,
        after: Long,
        limit: Int,
    ): DeliveryPage? {
        val route = directory.eventRoute(credential, challenge, sending = false) ?: return null
        val allowed = route.allowedPermissions()
        val rows = if (allowed.isEmpty()) emptyList() else fetchRows(route, allowed, after, limit)
        return DeliveryPage(rows, rows.lastOrNull()?.cursor)
    }

    @Transactional
    fun acknowledge(
        credential: String,
        challenge: UUID,
        message: UUID,
    ): Boolean {
        val route = directory.eventRoute(credential, challenge, sending = false) ?: return false
        val allowed = route.allowedPermissions()
        return allowed.isNotEmpty() &&
            scope(
                """
                update delivery_queue set acknowledged_at = coalesce(acknowledged_at, :now)
                where $VISIBLE_QUEUE_SCOPE and message_id = :message
                """.trimIndent(),
                route,
            ).param("permissions", allowed)
                .param("now", databaseTime(clock.instant()))
                .param("message", message)
                .update() == 1
    }

    @Scheduled(fixedDelayString = "\${mirrorline.delivery.cleanup-delay:PT1H}", initialDelayString = "PT1H")
    fun purgeExpired(): Int =
        jdbc
            .sql("delete from delivery_queue where expires_at <= :now")
            .param("now", databaseTime(clock.instant()))
            .update()

    private fun fetchRows(
        route: EventDeliveryRoute,
        allowed: List<String>,
        after: Long,
        limit: Int,
    ): List<DeliveryQueueItem> =
        scope(
            """
            select id, envelope from delivery_queue
            where $VISIBLE_QUEUE_SCOPE and acknowledged_at is null and id > :after
            order by id limit :limit
            """.trimIndent(),
            route,
        ).param("permissions", allowed)
            .param("now", databaseTime(clock.instant()))
            .param("after", after)
            .param("limit", limit)
            .query { row, _ -> DeliveryQueueItem(row.getLong("id"), json.readTree(row.getString("envelope"))) }
            .list()

    private fun store(
        route: EventDeliveryRoute,
        event: DeliveryEnvelope,
        request: DeliveryEnvelopeWire,
    ): Boolean {
        val header = event.header
        val envelope = json.writeValueAsString(request)
        return scope(
            """
            insert into delivery_queue
                (challenge_id, generation, recipient_key_id, consent_revision, lifecycle_revision,
                 message_id, permission, expires_at, envelope)
            values (:challenge, :generation, :recipientKey, :consent, :lifecycle,
                    :message, :permission, :expires, :envelope)
            on conflict (challenge_id, message_id) do update set envelope = excluded.envelope
            where delivery_queue.envelope = excluded.envelope
              and delivery_queue.consent_revision = excluded.consent_revision
              and delivery_queue.lifecycle_revision = excluded.lifecycle_revision
            """.trimIndent(),
            route,
        ).param("message", UUID.fromString(header.messageId))
            .param("permission", header.permission.id)
            .param("expires", databaseTime(header.expiresAt.toJavaInstant()))
            .param("envelope", envelope)
            .update() == 1
    }

    private fun isWithinRetention(event: DeliveryEnvelope): Boolean {
        val now = clock.instant()
        // The signed expiry must prevent replay once the stored row has been purged.
        return event.isValidAt(now.toKotlinInstant()) && event.header.expiresAt.toJavaInstant() <= now.plus(retention)
    }

    private fun scope(
        sql: String,
        route: EventDeliveryRoute,
    ): JdbcClient.StatementSpec =
        jdbc
            .sql(sql)
            .param("challenge", route.source.challengeId)
            .param("generation", route.recipient.device.generation)
            .param("recipientKey", route.recipientFingerprint())
            .param("consent", route.source.consentRevision)
            .param("lifecycle", route.source.lifecycleRevision)
}

internal data class DeliveryPage(
    val items: List<DeliveryQueueItem>,
    val nextCursor: Long?,
)

internal data class DeliveryQueueItem(
    val cursor: Long,
    val envelope: JsonNode,
)

private fun EventDeliveryRoute.allows(event: DeliveryEnvelope): Boolean {
    val header = event.header
    val recipientMatches =
        header.recipientId == recipient.device.deviceId && header.recipientKeyId == recipientFingerprint()
    val senderMatches = header.senderId == source.sourceDeviceId.toString()
    val currentGeneration = header.authorityGeneration == recipient.device.generation
    val allowed = source.currentConsent().permissions.intersect(eventPermissions)
    val permitted = header.purpose == DeliveryPurpose.Event && header.permission in allowed
    return recipientMatches && senderMatches && currentGeneration && permitted
}

private fun EventDeliveryRoute.allowedPermissions(): List<String> =
    source
        .currentConsent()
        .permissions
        .intersect(eventPermissions)
        .map(SharingPermission::id)

private fun EventDeliveryRoute.recipientFingerprint(): String {
    val raw = Base64.getUrlDecoder().decode(recipient.publicKey)
    return MessageDigest.getInstance("SHA-256").digest(raw).toHexString()
}

private fun databaseTime(time: Instant): OffsetDateTime = time.atOffset(ZoneOffset.UTC)
