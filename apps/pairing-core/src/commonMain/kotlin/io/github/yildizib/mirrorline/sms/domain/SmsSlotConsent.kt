package io.github.yildizib.mirrorline.sms.domain

import io.github.yildizib.mirrorline.pairing.domain.PermissionAuthority
import io.github.yildizib.mirrorline.pairing.domain.SharingPermission
import io.github.yildizib.mirrorline.pairing.domain.SourceConsent
import kotlin.time.Instant

enum class SmsPermission(
    val sharingPermission: SharingPermission,
) {
    View(SharingPermission.ViewSms),
    Reply(SharingPermission.ReplyToSms),
    Send(SharingPermission.SendSms),
}

/** Consent belongs to the slot; a specific use also requires its current SIM activation. */
data class SmsSlotConsent(
    val slot: Int,
    val grants: Set<SmsPermission> = emptySet(),
) {
    init {
        require(slot >= 0)
    }

    fun permitsSource(
        permission: SmsPermission,
        requestedSim: SmsSim,
        activeSim: SmsSim?,
        source: SourceConsent,
    ): Boolean =
        requestedSim.slot == slot && requestedSim == activeSim &&
            permission in grants && permission.sharingPermission in source.permissions

    fun permitsRecipient(
        permission: SmsPermission,
        requestedSim: SmsSim,
        activeSim: SmsSim?,
        source: SourceConsent,
        authority: PermissionAuthority,
        now: Instant,
    ): Boolean =
        permitsSource(permission, requestedSim, activeSim, source) &&
            authority.permits(permission.sharingPermission, source, now)
}
