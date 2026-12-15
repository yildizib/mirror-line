package io.github.yildizib.mirrorline.server.pairing.infrastructure

import io.github.yildizib.mirrorline.pairing.domain.DeviceRole
import io.github.yildizib.mirrorline.pairing.domain.LinkStatus
import io.github.yildizib.mirrorline.pairing.domain.LinkTransition
import io.github.yildizib.mirrorline.pairing.domain.PairingEncoding
import io.github.yildizib.mirrorline.server.account.infrastructure.OpaqueSessionTokens
import io.github.yildizib.mirrorline.server.account.infrastructure.PrimaryPairingAccess
import org.springframework.stereotype.Service
import org.springframework.transaction.annotation.Transactional
import java.util.UUID

@Service
internal class LinkLifecycleTransactions(
    private val challenges: PairingChallengeRows,
    private val primaries: PairingPrimaryRows,
    private val sources: PairedSourceRows,
    private val access: PrimaryPairingAccess,
    private val tokens: OpaqueSessionTokens,
) {
    @Transactional
    fun listPrimaryLinks(token: String): List<PairedSourceRow>? {
        val owner = access.lock(token) ?: return null
        val primary = primaries.findByAccountId(owner.accountId)?.takeIf { it.isOwnedBy(owner) }
        val links = primary?.let { sources.findByPrimaryIdOrderByRevision(it.id) }
        return links.orEmpty().filter { it.linkStatus != LinkStatus.Removed }
    }

    @Transactional
    fun changeAsPrimary(
        token: String,
        id: UUID,
        change: LinkTransition,
        signature: String,
    ): Boolean {
        val primary = authenticatedPrimary(token) ?: return false
        val source =
            sources.lockByChallengeId(id)?.takeIf { it.primaryId == primary.id && change.actor == DeviceRole.Primary }
        return source?.applyChange(primary.signingKey, change, signature) == true
    }

    @Transactional
    fun removeAsSource(
        credential: String,
        id: UUID,
        revision: Long,
        signature: String,
    ): Boolean {
        val challenge = challenges.readByPublicId(id)?.takeIf { it.sourceCredentialHash == tokens.hash(credential) }
        val primary = challenge?.primaryId?.let { primaries.findById(it).orElse(null) }
        val generation = primary?.let { access.lockCurrentGeneration(it.accountId, it.authorityGeneration) } == true
        if (!generation) return false
        val source = sources.lockByChallengeId(id)
        val change = LinkTransition(LinkStatus.Removed, revision, DeviceRole.Source)
        return source?.applyChange(source.sourceKey, change, signature) == true
    }

    private fun authenticatedPrimary(token: String): PairingPrimaryRow? {
        val owner = access.lock(token) ?: return null
        return primaries.findByAccountId(owner.accountId)?.takeIf { it.isOwnedBy(owner) }
    }
}

private fun PairedSourceRow.applyChange(
    publicKey: String,
    change: LinkTransition,
    signature: String,
): Boolean {
    val key = checkNotNull(PairingPublicKey.parse(publicKey))
    val bytes = PairingEncoding.linkTransition(challengeId.toString(), sourceDeviceId.toString(), revision, change)
    if (!key.verifies(bytes, signature)) return false
    return if (change.follows(linkStatus, lifecycleRevision)) {
        linkStatus = change.status
        lifecycleRevision = change.revision
        lifecycleActor = change.actor
        lifecycleSignature = signature
        true
    } else {
        lifecycleSignature == signature
    }
}
