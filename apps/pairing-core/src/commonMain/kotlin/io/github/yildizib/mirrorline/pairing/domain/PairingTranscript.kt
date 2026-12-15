package io.github.yildizib.mirrorline.pairing.domain

import kotlin.time.Instant

data class PairingOffer(
    val challengeId: String,
    val sourceKeyId: String,
    val expiresAt: Instant,
)

data class PairingParty(
    val deviceId: String,
    val keyId: String,
)

data class PairingTranscript(
    val offer: PairingOffer,
    val accountId: String,
    val source: PairingParty,
    val primary: PairingParty,
) {
    fun isConsistentWith(scanned: PairingOffer): Boolean =
        offer == scanned && source.keyId == scanned.sourceKeyId &&
            source.deviceId != primary.deviceId && source.keyId != primary.keyId
}

enum class PairingPurpose(
    internal val label: String,
) {
    Comparison("comparison"),
    SourceConfirmation("source-confirmation"),
    PrimaryApproval("primary-approval"),
    DeviceAuthorization("device-authorization"),
}
