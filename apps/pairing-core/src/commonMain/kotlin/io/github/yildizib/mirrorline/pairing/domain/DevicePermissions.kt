package io.github.yildizib.mirrorline.pairing.domain

import kotlin.time.Instant

enum class SharingPermission(
    val id: String,
) {
    ViewSms("view-sms"),
    ViewCalls("view-calls"),
    ViewNotifications("view-notifications"),
    ViewStatus("view-status"),
    ReplyToSms("reply-to-sms"),
    SendSms("send-sms"),
    DeclineCalls("decline-calls"),
    ReplyToNotifications("reply-to-notifications"),
}

enum class DeviceRole { Primary, Source, Companion }

enum class LinkStatus { Active, Suspended, Removed }

data class SourceConsent(
    val revision: Long = 0,
    val permissions: Set<SharingPermission> = emptySet(),
) {
    fun follows(current: SourceConsent): Boolean = revision > current.revision && revision - current.revision == 1L
}

data class PermissionAuthority(
    val role: DeviceRole,
    val status: LinkStatus,
    val consentRevision: Long,
    val validUntil: Instant,
    val grants: Set<SharingPermission> = emptySet(),
) {
    fun permits(
        permission: SharingPermission,
        source: SourceConsent,
        now: Instant,
    ): Boolean =
        status == LinkStatus.Active && consentRevision == source.revision && now < validUntil &&
            permission in source.permissions &&
            when (role) {
                DeviceRole.Primary -> true
                DeviceRole.Companion -> permission in grants
                DeviceRole.Source -> false
            }
}

data class PairingQuota(
    val sources: Int,
    val companions: Int,
) {
    init {
        require(sources >= 0 && companions >= 0)
    }

    fun allowsNewLink(
        role: DeviceRole,
        linkedCount: Long,
    ): Boolean =
        when (role) {
            DeviceRole.Source -> linkedCount < sources
            DeviceRole.Companion -> linkedCount < companions
            DeviceRole.Primary -> false
        }
}
