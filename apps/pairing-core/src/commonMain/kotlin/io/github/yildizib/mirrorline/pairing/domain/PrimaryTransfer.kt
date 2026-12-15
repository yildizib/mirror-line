package io.github.yildizib.mirrorline.pairing.domain

import kotlin.time.Instant

data class IncomingPrimary(
    val requestId: String,
    val installationId: String,
    val publicKey: String,
    val expiresAt: Instant,
)

data class PrimaryTransferContext(
    val accountId: String,
    val deviceId: String,
    val previousKey: String,
    val sequence: Long,
    val frozenTransitions: Map<String, String>,
)

data class PrimaryTransfer(
    val incoming: IncomingPrimary,
    val context: PrimaryTransferContext,
)

class SignedPrimaryTransfer(
    val transfer: PrimaryTransfer,
    val approval: String,
)
