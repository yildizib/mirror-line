package io.github.yildizib.mirrorline.client.pairing.application

import io.github.yildizib.mirrorline.pairing.domain.LinkStatus
import io.github.yildizib.mirrorline.pairing.domain.LinkTransition
import io.github.yildizib.mirrorline.pairing.domain.PairingEncoding
import io.github.yildizib.mirrorline.pairing.domain.SourceDevice
import kotlin.time.Instant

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
    /** End of the link's approval validity. Null when the server sent none, which means the end is unknown. */
    val validUntil: Instant? = null,
    /** What the Source said about itself when it paired. Null when the server sent none. */
    val device: SourceDevice? = null,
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
