package io.github.yildizib.mirrorline.server.pairing.infrastructure

import io.github.yildizib.mirrorline.pairing.domain.PairingEncoding
import io.github.yildizib.mirrorline.pairing.domain.PrimaryTransferContext
import io.github.yildizib.mirrorline.pairing.domain.SignedPrimaryTransfer
import io.github.yildizib.mirrorline.server.account.infrastructure.PrimaryPairingAccess
import org.springframework.stereotype.Service
import org.springframework.transaction.annotation.Transactional
import java.time.Clock
import java.time.Duration
import java.util.UUID
import kotlin.time.toJavaInstant

private val transferLifetime = Duration.ofMinutes(3)

@Service
internal class PrimaryTransferTransactions(
    private val primaries: PairingPrimaryRows,
    private val transfers: PrimaryTransferRows,
    private val sources: PairedSourceRows,
    private val access: PrimaryPairingAccess,
    private val clock: Clock,
) {
    @Transactional
    fun context(
        token: String,
        signingKey: String,
    ): PrimaryTransferContext? {
        val owner = access.lock(token) ?: return null
        return primaries.findOrProvision(owner, signingKey)?.let(::context)
    }

    @Transactional
    fun approve(
        token: String,
        proof: SignedPrimaryTransfer,
        possession: String,
    ): Boolean {
        val owner = access.lock(token)
        val primary = owner?.let { primaries.findByAccountId(it.accountId) }
        if (owner == null || primary == null || !primary.isOwnedBy(owner)) return false
        val record = approvedRecord(primary, proof, possession)
        return if (record != null) {
            transfers.save(record)
            access.movePrimarySession(owner, record.installationId)
            primary.installationId = record.installationId
            primary.signingKey = record.publicKey
            primary.transferSequence = record.sequence
            true
        } else {
            false
        }
    }

    private fun context(primary: PairingPrimaryRow): PrimaryTransferContext {
        val transitions =
            sources
                .findByPrimaryIdOrderByRevision(primary.id)
                .mapNotNull { source ->
                    source.lifecycleSignature?.let { source.challengeId.toString() to it }
                }.toMap()
        return PrimaryTransferContext(
            primary.accountPublicId.toString(),
            primary.devicePublicId.toString(),
            primary.signingKey,
            primary.transferSequence + 1,
            transitions,
        )
    }

    private fun approvedRecord(
        primary: PairingPrimaryRow,
        proof: SignedPrimaryTransfer,
        possession: String,
    ): PrimaryTransferRow? {
        val transfer = proof.transfer
        val incoming = transfer.incoming
        val destination = UUID.fromString(incoming.installationId)
        val expiry = incoming.expiresAt.toJavaInstant()
        val now = clock.instant()
        val deadlineValid = expiry > now && expiry <= now.plus(transferLifetime) && expiry.nano % 1_000_000 == 0
        val currentContext = transfer.context == context(primary)
        val freshDestination = destination != primary.installationId && deadlineValid
        return if (freshDestination && currentContext && verifiesKeys(primary, proof, possession)) {
            val frozen =
                transfer.context.frozenTransitions.entries
                    .joinToString("\n") { "${it.key} ${it.value}" }
            PrimaryTransferRow(
                primary.id,
                transfer.context.sequence,
                UUID.fromString(incoming.requestId),
                destination,
                incoming.publicKey,
                primary.signingKey,
                expiry,
                frozen,
                proof.approval,
            )
        } else {
            null
        }
    }

    private fun verifiesKeys(
        primary: PairingPrimaryRow,
        proof: SignedPrimaryTransfer,
        possession: String,
    ): Boolean {
        val incoming = proof.transfer.incoming
        val new = PairingPublicKey.parse(incoming.publicKey)
        val old = checkNotNull(PairingPublicKey.parse(primary.signingKey))
        val previouslyUsed =
            transfers.findByPrimaryIdOrderBySequence(primary.id).any {
                incoming.publicKey == it.previousKey || incoming.publicKey == it.publicKey
            }
        return !previouslyUsed && new != null && new.id != old.id &&
            new.verifies(PairingEncoding.incomingPrimary(incoming), possession) &&
            old.verifies(PairingEncoding.primaryTransfer(proof.transfer), proof.approval)
    }
}
