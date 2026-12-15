package io.github.yildizib.mirrorline.client.pairing.application

import io.github.yildizib.mirrorline.pairing.domain.LinkStatus
import io.github.yildizib.mirrorline.pairing.domain.LinkTransition
import io.github.yildizib.mirrorline.pairing.domain.PairingEncoding

interface LinkLifecycleGateway {
    suspend fun list(accessToken: String): PairingResult<List<SourceLink>>

    suspend fun changeAsPrimary(
        accessToken: String,
        link: SourceLink,
        change: SignedLinkTransition,
    ): PairingResult<Unit>

    suspend fun removeAsSource(
        offer: SourcePairingOffer,
        change: SignedLinkTransition,
    ): PairingResult<Unit>
}

data class SourceLink(
    val challengeId: String,
    val sourceDeviceId: String,
    val linkRevision: Long,
    val status: LinkStatus,
    val lifecycleRevision: Long,
) {
    fun signedBytes(change: LinkTransition): ByteArray =
        PairingEncoding.linkTransition(
            challengeId,
            sourceDeviceId,
            linkRevision,
            change,
        )
}

class SignedLinkTransition(
    val change: LinkTransition,
    val signature: String,
)
