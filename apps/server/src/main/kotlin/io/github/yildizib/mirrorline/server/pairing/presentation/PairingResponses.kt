package io.github.yildizib.mirrorline.server.pairing.presentation

import io.github.yildizib.mirrorline.pairing.domain.DeviceRole
import io.github.yildizib.mirrorline.pairing.domain.LinkStatus
import io.github.yildizib.mirrorline.pairing.domain.PairingOffer
import io.github.yildizib.mirrorline.pairing.domain.SignedPrimaryTransfer
import io.github.yildizib.mirrorline.server.pairing.infrastructure.ClaimedExchange
import io.github.yildizib.mirrorline.server.pairing.infrastructure.PairingProgressView
import io.github.yildizib.mirrorline.server.pairing.infrastructure.currentConsent

internal class SourceOfferResponse(
    val offer: PairingOfferResponse,
    val credential: String,
    val manualCode: String,
)

internal class PairingOfferResponse(
    val id: String,
    val sourceKeyId: String,
    val expiresAt: String,
)

internal class PairingParticipantResponse(
    val deviceId: String,
    val publicKey: String,
)

internal class PairingExchangeResponse(
    val offer: PairingOfferResponse,
    val accountId: String,
    val source: PairingParticipantResponse,
    val primary: PairingParticipantResponse,
    val revision: Long,
    val sourceProof: String?,
    val sourceDevice: SourceDeviceResponse,
    val commitment: String?,
    val sourceNonce: String?,
    val primaryNonce: String?,
)

internal class SourceDeviceResponse(
    val model: String,
    val androidVersion: String,
)

internal class PairingLinkedResponse(
    val validUntil: String,
    val revision: Long,
    val authorizationSignature: String,
    val approvalSignature: String,
)

internal class PairingProgressResponse(
    val exchange: PairingExchangeResponse?,
    val linked: PairingLinkedResponse?,
    val consent: SourceConsentResponse?,
    val transition: LinkTransitionResponse?,
    val transfers: List<TransferProofResponse>,
)

internal class TransferProofResponse(
    val requestId: String,
    val installationId: String,
    val publicKey: String,
    val expiresAt: String,
    val accountId: String,
    val deviceId: String,
    val previousKey: String,
    val sequence: Long,
    val frozenTransitions: Map<String, String>,
    val approval: String,
)

private fun SignedPrimaryTransfer.publicView(): TransferProofResponse =
    TransferProofResponse(
        transfer.incoming.requestId,
        transfer.incoming.installationId,
        transfer.incoming.publicKey,
        transfer.incoming.expiresAt.toString(),
        transfer.context.accountId,
        transfer.context.deviceId,
        transfer.context.previousKey,
        transfer.context.sequence,
        transfer.context.frozenTransitions,
        approval,
    )

internal class LinkTransitionResponse(
    val status: LinkStatus,
    val revision: Long,
    val actor: DeviceRole,
    val signature: String,
)

internal class SourceConsentResponse(
    val revision: Long,
    val permissions: Set<String>,
    val signature: String,
)

internal fun PairingOffer.publicView(): PairingOfferResponse =
    PairingOfferResponse(
        challengeId,
        sourceKeyId,
        expiresAt.toString(),
    )

internal fun ClaimedExchange.publicView(): PairingExchangeResponse =
    PairingExchangeResponse(
        transcript.offer.publicView(),
        transcript.accountId,
        PairingParticipantResponse(transcript.source.deviceId, sourcePublicKey),
        PairingParticipantResponse(transcript.primary.deviceId, primaryPublicKey),
        nextRevision,
        sourceProof,
        SourceDeviceResponse(sourceDevice.model, sourceDevice.androidVersion),
        commitment,
        sourceNonce?.value,
        primaryNonce?.value,
    )

internal fun PairingProgressView.publicView(): PairingProgressResponse =
    PairingProgressResponse(
        exchange?.publicView(),
        linked?.let {
            PairingLinkedResponse(
                it.validUntil.toString(),
                it.revision,
                it.authorizationSignature,
                it.approvalSignature,
            )
        },
        linked?.let { source ->
            source.consentSignature?.let { signature ->
                val consent = source.currentConsent()
                SourceConsentResponse(consent.revision, consent.permissions.map { it.id }.toSet(), signature)
            }
        },
        linked?.let { source ->
            source.lifecycleSignature?.let {
                val actor = checkNotNull(source.lifecycleActor)
                LinkTransitionResponse(source.linkStatus, source.lifecycleRevision, actor, it)
            }
        },
        transfers.map { it.publicView() },
    )
