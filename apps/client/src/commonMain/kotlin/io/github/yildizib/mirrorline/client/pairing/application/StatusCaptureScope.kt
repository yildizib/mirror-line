package io.github.yildizib.mirrorline.client.pairing.application

data class StatusCaptureScope(
    val challengeId: String,
    val consentRevision: Long,
    val lifecycleRevision: Long,
) {
    val storageKey: String get() = "$challengeId:$consentRevision:$lifecycleRevision"
}
