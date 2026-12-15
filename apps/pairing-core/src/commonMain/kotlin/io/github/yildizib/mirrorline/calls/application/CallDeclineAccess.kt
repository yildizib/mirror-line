package io.github.yildizib.mirrorline.calls.application

import io.github.yildizib.mirrorline.calls.domain.IncomingCallEvent
import io.github.yildizib.mirrorline.calls.domain.IncomingCallId
import io.github.yildizib.mirrorline.calls.domain.IncomingCallState
import io.github.yildizib.mirrorline.delivery.domain.DeliveryHeader
import io.github.yildizib.mirrorline.delivery.domain.DeliveryPurpose
import io.github.yildizib.mirrorline.pairing.domain.DeviceRole
import io.github.yildizib.mirrorline.pairing.domain.PermissionAuthority
import io.github.yildizib.mirrorline.pairing.domain.SharingPermission
import io.github.yildizib.mirrorline.pairing.domain.SourceConsent
import kotlin.time.Instant

/** Access observed on Source immediately before invoking a call-specific platform control. */
data class CallDeclineAccess(
    val primaryId: String,
    val authorityGeneration: Long,
    val authority: PermissionAuthority,
    val consent: SourceConsent,
    val grantedSlots: Set<Int>,
    val target: IncomingCallEvent?,
) {
    fun permits(
        header: DeliveryHeader,
        call: IncomingCallId,
        now: Instant,
    ): Boolean =
        authority.role == DeviceRole.Primary && authority.permits(SharingPermission.DeclineCalls, consent, now) &&
            header.isValidAt(now) && header.expiresAt <= authority.validUntil &&
            matchesRoute(header, call.sourceId) && call.sim.slot in grantedSlots &&
            target?.call == call && target.state == IncomingCallState.Ringing

    private fun matchesRoute(
        header: DeliveryHeader,
        sourceId: String,
    ): Boolean =
        header.purpose == DeliveryPurpose.Action && header.permission == SharingPermission.DeclineCalls &&
            header.senderId == primaryId && header.recipientId == sourceId &&
            header.authorityGeneration == authorityGeneration
}
