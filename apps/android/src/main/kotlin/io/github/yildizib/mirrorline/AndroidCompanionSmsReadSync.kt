package io.github.yildizib.mirrorline

import io.github.yildizib.mirrorline.client.pairing.application.PairingDeviceKeys
import io.github.yildizib.mirrorline.client.pairing.application.SmsHistoryScope
import io.github.yildizib.mirrorline.delivery.domain.DeliveryEnvelope
import io.github.yildizib.mirrorline.delivery.domain.DeliveryHeader
import io.github.yildizib.mirrorline.delivery.domain.DeliveryPurpose
import io.github.yildizib.mirrorline.delivery.domain.RecipientKeyBinding
import io.github.yildizib.mirrorline.pairing.domain.DeviceRole
import io.github.yildizib.mirrorline.pairing.domain.PermissionAuthority
import io.github.yildizib.mirrorline.pairing.domain.SourceConsent
import io.github.yildizib.mirrorline.sms.domain.SmsPermission
import io.github.yildizib.mirrorline.sms.domain.SmsReadState
import java.util.UUID
import kotlin.io.encoding.Base64
import kotlin.time.Clock
import kotlin.time.Instant

/** Both devices receive the route only after their account and recipient binding are verified. */
internal data class CompanionSmsReadRoute(
    val primaryScope: SmsHistoryScope,
    val companion: RecipientKeyBinding,
    val consent: SourceConsent,
    val grant: PermissionAuthority,
) {
    val primary get() = primaryScope.local
    val companionScope get() = primaryScope.copy(local = companion.device)

    fun permits(now: Instant): Boolean =
        grant.role == DeviceRole.Companion && grant.permits(SmsPermission.View.sharingPermission, consent, now) &&
            primary.accountId == companion.device.accountId && primary.generation == companion.device.generation &&
            primary.deviceId != companion.device.deviceId
}

internal class AndroidCompanionSmsReadSync(
    private val keys: PairingDeviceKeys,
    private val crypto: AndroidDeliveryCrypto,
    private val recipients: AndroidRecipientKeys,
    private val inbox: AndroidSmsInbox,
    private val now: () -> Instant = Clock.System::now,
) {
    suspend fun seal(
        route: CompanionSmsReadRoute,
        sourceMessageId: String,
    ): DeliveryEnvelope? {
        val checkedAt = now()
        val authorized = route.permits(checkedAt) && keys.fingerprint(keys.publicKey()) == route.primary.signingKeyId
        val receipt = if (authorized) inbox.receipt(route.primaryScope, sourceMessageId)?.takeIf { it.isRead } else null
        receipt ?: return null
        val state = SmsReadState(route.primaryScope.challengeId, route.primaryScope.sourceId, receipt.messageId)
        val key = Base64.UrlSafe.withPadding(Base64.PaddingOption.ABSENT).decode(route.companion.publicKey)
        val header =
            DeliveryHeader(
                DeliveryHeader.VERSION,
                UUID.randomUUID().toString(),
                route.primary.deviceId,
                route.companion.device.deviceId,
                route.primary.generation,
                keys.digest(key).toHexString(),
                route.grant.validUntil,
                DeliveryPurpose.Event,
                SmsPermission.View.sharingPermission,
            )
        return crypto.seal(header, key, SmsReadStateJson.encode(state), checkedAt)
    }

    suspend fun receive(
        route: CompanionSmsReadRoute,
        primarySigningKey: String,
        envelope: DeliveryEnvelope,
    ): Boolean {
        val checkedAt = now()
        if (!route.permits(checkedAt) || !matches(route, primarySigningKey, envelope.header)) return false
        val payload = crypto.open(envelope, primarySigningKey, recipients.key(route.companion.device), checkedAt)
        val state = payload?.let { SmsReadStateJson.decode(envelope.header, it) }
        return state != null && inbox.applyReadState(route.companionScope, state)
    }

    private suspend fun matches(
        route: CompanionSmsReadRoute,
        primarySigningKey: String,
        header: DeliveryHeader,
    ): Boolean =
        header.senderId == route.primary.deviceId && header.recipientId == route.companion.device.deviceId &&
            header.authorityGeneration == route.primary.generation && header.expiresAt <= route.grant.validUntil &&
            keys.fingerprint(primarySigningKey) == route.primary.signingKeyId &&
            keys.fingerprint(keys.publicKey()) == route.companion.device.signingKeyId
}
